#!/usr/bin/env bash
# =============================================================================
# install.sh — AutoMeet installation and setup script
# =============================================================================
# Run as your normal user (NOT root).  sudo is used internally only where
# package installation requires it.
#
# What this script does:
#   1. Detects the audio backend (PipeWire vs PulseAudio).
#   2. Installs required packages.
#   3. Copies the daemon and service file into place.
#   4. Enables and starts the systemd user service.
#   5. Prints a quick smoke-test checklist.
# =============================================================================

set -euo pipefail

# ── Colours ───────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GRN='\033[0;32m'; YLW='\033[0;33m'
BLU='\033[0;34m'; BOLD='\033[1m'; RST='\033[0m'

ok()   { printf "${GRN}  ✔${RST}  %s\n"        "$*"; }
info() { printf "${BLU}  →${RST}  %s\n"        "$*"; }
warn() { printf "${YLW}  ⚠${RST}  %s\n"        "$*"; }
die()  { printf "${RED}  ✘  %s${RST}\n" "$*" >&2; exit 1; }
hdr()  { printf "\n${BOLD}%s${RST}\n" "$*"; }

# ── Sanity checks ─────────────────────────────────────────────────────────────
hdr "AutoMeet Installer"

[[ "$(id -u)" -eq 0 ]] && die "Run this script as your normal user, not root."

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ -f "$SCRIPT_DIR/automeet-monitor" ]] || \
    die "automeet-monitor not found in $SCRIPT_DIR"
[[ -f "$SCRIPT_DIR/automeet.service" ]] || \
    die "automeet.service not found in $SCRIPT_DIR"

# ── Step 1: Detect audio backend ──────────────────────────────────────────────
hdr "Step 1 — Detect audio backend"

BACKEND="unknown"
if command -v pw-cli &>/dev/null && \
   systemctl --user is-active --quiet pipewire.service 2>/dev/null; then
    BACKEND="pipewire"
    ok "PipeWire is running"
    if systemctl --user is-active --quiet pipewire-pulse.service 2>/dev/null; then
        ok "pipewire-pulse (PulseAudio compatibility) is active — pactl will work"
    else
        warn "pipewire-pulse is NOT active.  Attempting to start it..."
        systemctl --user start pipewire-pulse.service 2>/dev/null || \
            warn "Could not start pipewire-pulse.  You may need to install pipewire-pulse."
    fi
elif command -v pulseaudio &>/dev/null && pulseaudio --check 2>/dev/null; then
    BACKEND="pulseaudio"
    ok "PulseAudio is running"
elif pactl info &>/dev/null 2>&1; then
    BACKEND="pactl-available"
    ok "pactl responds (backend auto-detected)"
else
    warn "Could not detect a running audio server.  Continuing anyway."
fi

# ── Step 2: Install dependencies ──────────────────────────────────────────────
hdr "Step 2 — Install dependencies"

PKGS=()

check_pkg() {
    local pkg="$1" cmd="${2:-$1}"
    if command -v "$cmd" &>/dev/null; then
        ok "$cmd already installed"
    else
        PKGS+=("$pkg")
        info "$pkg will be installed"
    fi
}

# pactl — PulseAudio CLI (ships with pulseaudio-utils; also works with PipeWire)
if pactl info &>/dev/null 2>&1; then
    ok "pactl already available"
else
    PKGS+=(pulseaudio-utils)
    info "pulseaudio-utils will be installed (provides pactl)"
fi

check_pkg ffmpeg ffmpeg
check_pkg zenity zenity
check_pkg libnotify-bin notify-send   # desktop notifications (notify-send)

# For PipeWire setups, ensure pw-cli is available for diagnostics.
if [[ "$BACKEND" == "pipewire" ]]; then
    check_pkg pipewire-bin pw-cli 2>/dev/null || true
fi

if [[ ${#PKGS[@]} -gt 0 ]]; then
    info "Running: sudo apt-get install -y ${PKGS[*]}"
    sudo apt-get update -qq
    sudo apt-get install -y "${PKGS[@]}"
    ok "Packages installed"
else
    ok "All dependencies already satisfied"
fi

# Verify critical binaries after install.
for bin in pactl ffmpeg zenity; do
    command -v "$bin" &>/dev/null || die "$bin not found after install — check apt errors above"
done
ok "Dependency check passed"

# ── Step 3: Verify ffmpeg has Opus support ────────────────────────────────────
hdr "Step 3 — Verify ffmpeg codec support"

if ffmpeg -codecs 2>/dev/null | grep -q libopus || ffmpeg -codecs 2>&1 | grep -q libopus; then
    ok "libopus codec available"
else
    warn "libopus not found in ffmpeg — install ffmpeg from the Ubuntu repos (not a snap)."
fi

# pulse is a device, not a format — check -devices instead of -formats
if ffmpeg -devices 2>/dev/null | grep -q pulse; then
    ok "ffmpeg PulseAudio (pulse) input device available"
else
    die "ffmpeg was built without PulseAudio support.  Install the standard Ubuntu package: sudo apt-get install ffmpeg"
fi

# ── Step 4: Install files ─────────────────────────────────────────────────────
hdr "Step 4 — Install files"

BIN_DIR="$HOME/.local/bin"
SVC_DIR="$HOME/.config/systemd/user"
MEETINGS_DIR="$HOME/meetings"

mkdir -p "$BIN_DIR" "$SVC_DIR" "$MEETINGS_DIR"

cp "$SCRIPT_DIR/automeet-monitor" "$BIN_DIR/automeet-monitor"
chmod 755 "$BIN_DIR/automeet-monitor"
ok "Installed: $BIN_DIR/automeet-monitor"

cp "$SCRIPT_DIR/automeet.service" "$SVC_DIR/automeet.service"
ok "Installed: $SVC_DIR/automeet.service"

# Ensure ~/.local/bin is on PATH (may not be if freshly created).
if [[ ":$PATH:" != *":$BIN_DIR:"* ]]; then
    warn "$BIN_DIR is not in PATH.  Add to ~/.bashrc or ~/.profile:"
    warn "  export PATH=\"\$HOME/.local/bin:\$PATH\""
fi

# ── Step 5: Enable and start the systemd user service ─────────────────────────
hdr "Step 5 — Enable and start automeet service"

systemctl --user daemon-reload
ok "systemd user daemon reloaded"

systemctl --user enable automeet.service
ok "automeet.service enabled (will start at next login)"

# Export display variables so the service can find them right now
# (normally done by gnome-session/KDE session on login).
if [[ -n "${DISPLAY:-}" ]]; then
    systemctl --user import-environment DISPLAY 2>/dev/null || true
fi
if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
    systemctl --user import-environment WAYLAND_DISPLAY 2>/dev/null || true
fi
if [[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
    systemctl --user import-environment DBUS_SESSION_BUS_ADDRESS 2>/dev/null || true
fi

systemctl --user restart automeet.service
sleep 1   # give it a moment to start

if systemctl --user is-active --quiet automeet.service; then
    ok "automeet.service is ACTIVE"
else
    warn "automeet.service did not start cleanly.  Check:"
    warn "  journalctl --user -u automeet -n 40"
    systemctl --user status automeet.service --no-pager || true
fi

# ── Step 6: Smoke test checklist ──────────────────────────────────────────────
hdr "Step 6 — Smoke test"

printf "\n${BOLD}Quick verification steps:${RST}\n\n"
cat <<'EOF'
  1.  Check service status:
        systemctl --user status automeet

  2.  Tail live logs:
        journalctl --user -u automeet -f

  3.  Trigger a test popup:
        # Open a program that grabs the mic (e.g. arecord):
        arecord -d 5 /dev/null &
        # Wait 3 seconds (debounce) — a popup should appear.
        # Click "Start Recording".
        # The popup will say "Recording started".
        # After arecord finishes, the recording stops automatically.

  4.  Find your recordings:
        ls -lh ~/meetings/

  5.  Play a recording:
        ffplay ~/meetings/meeting_*.ogg

  6.  Stop the service:
        systemctl --user stop automeet

  7.  Disable (remove from autostart):
        systemctl --user disable automeet
EOF

printf "\n${BOLD}Useful environment overrides (add to service or shell):${RST}\n\n"
cat <<'EOF'
  AUTOMEET_MEETINGS_DIR=~/recordings   # save here instead of ~/meetings
  AUTOMEET_DEBOUNCE_SECS=5             # wait 5 s before showing popup
  AUTOMEET_POPUP_TIMEOUT=60            # auto-dismiss popup after 60 s
  AUTOMEET_FORMAT=mp3                  # record as MP3 instead of Ogg/Opus
  AUTOMEET_BITRATE=192k                # higher bitrate
EOF

printf "\n${GRN}${BOLD}Installation complete.${RST}\n\n"
