#!/usr/bin/env bash
# =============================================================================
# install.sh — AutoMeet installer
# =============================================================================
# Supports: Ubuntu/Debian (apt) · Fedora/RHEL (dnf) · Arch/Manjaro (pacman)
#           openSUSE (zypper)
#
# Run as your normal user (NOT root). sudo is used only for package installs.
# =============================================================================

set -uo pipefail

# ── Colours ───────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GRN='\033[0;32m'; YLW='\033[0;33m'
BLU='\033[0;34m'; BOLD='\033[1m'; RST='\033[0m'

ok()   { printf "${GRN}  ✔${RST}  %s\n" "$*"; }
info() { printf "${BLU}  →${RST}  %s\n" "$*"; }
warn() { printf "${YLW}  ⚠${RST}  %s\n" "$*"; }
die()  { printf "\n${RED}  ✘  %s${RST}\n\n" "$*" >&2; exit 1; }
hdr()  { printf "\n${BOLD}%s${RST}\n" "$*"; }

# ── Banner ────────────────────────────────────────────────────────────────────
printf "\n${BOLD}AutoMeet — Automatic Meeting Recorder${RST}\n"
printf "══════════════════════════════════════\n\n"

# ── Root check ────────────────────────────────────────────────────────────────
[[ "$(id -u)" -eq 0 ]] && die "Run this as your normal user, not root."

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ -f "$SCRIPT_DIR/automeet-monitor" ]] || die "automeet-monitor not found in $SCRIPT_DIR"
[[ -f "$SCRIPT_DIR/automeet.service"  ]] || die "automeet.service not found in $SCRIPT_DIR"

# =============================================================================
# Step 1 — Detect package manager
# =============================================================================
hdr "Step 1 — Detect system"

PKG_MANAGER=""
if   command -v apt-get &>/dev/null; then PKG_MANAGER="apt"
elif command -v dnf     &>/dev/null; then PKG_MANAGER="dnf"
elif command -v pacman  &>/dev/null; then PKG_MANAGER="pacman"
elif command -v zypper  &>/dev/null; then PKG_MANAGER="zypper"
else
    die "No supported package manager found (apt / dnf / pacman / zypper).\nInstall dependencies manually: ffmpeg zenity xrandr libnotify pulseaudio-utils"
fi
ok "Package manager: $PKG_MANAGER"

# Package names differ across distros.
# Format: "package_name:command_to_test"
case "$PKG_MANAGER" in
    apt)
        DEPS=(
            "ffmpeg:ffmpeg"
            "zenity:zenity"
            "libnotify-bin:notify-send"
            "pulseaudio-utils:pactl"
            "x11-xserver-utils:xrandr"
        )
        INSTALL_CMD="sudo apt-get install -y"
        UPDATE_CMD="sudo apt-get update -qq"
        ;;
    dnf)
        DEPS=(
            "ffmpeg:ffmpeg"
            "zenity:zenity"
            "libnotify:notify-send"
            "pulseaudio-utils:pactl"
            "xrandr:xrandr"
        )
        INSTALL_CMD="sudo dnf install -y"
        UPDATE_CMD=""
        ;;
    pacman)
        DEPS=(
            "ffmpeg:ffmpeg"
            "zenity:zenity"
            "libnotify:notify-send"
            "libpulse:pactl"
            "xorg-xrandr:xrandr"
        )
        INSTALL_CMD="sudo pacman -S --noconfirm --needed"
        UPDATE_CMD="sudo pacman -Sy"
        ;;
    zypper)
        DEPS=(
            "ffmpeg:ffmpeg"
            "zenity:zenity"
            "libnotify-tools:notify-send"
            "pulseaudio-utils:pactl"
            "xrandr:xrandr"
        )
        INSTALL_CMD="sudo zypper install -y"
        UPDATE_CMD=""
        ;;
esac

# =============================================================================
# Step 2 — Detect audio backend
# =============================================================================
hdr "Step 2 — Detect audio backend"

if command -v pw-cli &>/dev/null && \
   systemctl --user is-active --quiet pipewire.service 2>/dev/null; then
    ok "PipeWire is running"
    if systemctl --user is-active --quiet pipewire-pulse.service 2>/dev/null; then
        ok "pipewire-pulse active — pactl will work"
    else
        warn "pipewire-pulse not active — trying to start it..."
        systemctl --user start pipewire-pulse.service 2>/dev/null || \
            warn "Could not start pipewire-pulse. You may need: sudo apt-get install pipewire-pulse"
    fi
elif command -v pulseaudio &>/dev/null && pulseaudio --check 2>/dev/null; then
    ok "PulseAudio is running"
elif pactl info &>/dev/null 2>&1; then
    ok "pactl responds (backend auto-detected)"
else
    warn "No audio server detected — continuing anyway. AutoMeet needs PipeWire or PulseAudio at runtime."
fi

# =============================================================================
# Step 3 — Install dependencies
# =============================================================================
hdr "Step 3 — Install dependencies"

MISSING=()
for entry in "${DEPS[@]}"; do
    pkg="${entry%%:*}"
    cmd="${entry##*:}"
    if command -v "$cmd" &>/dev/null; then
        ok "$cmd  ($pkg)"
    else
        MISSING+=("$pkg")
        info "Will install: $pkg"
    fi
done

if [[ ${#MISSING[@]} -gt 0 ]]; then
    info "Running package install..."
    [[ -n "$UPDATE_CMD" ]] && $UPDATE_CMD
    $INSTALL_CMD "${MISSING[@]}" || die "Package installation failed. Check the errors above."
    ok "Packages installed"
else
    ok "All dependencies already present"
fi

# Verify everything is now available.
MISSING_BIN=()
for entry in "${DEPS[@]}"; do
    cmd="${entry##*:}"
    command -v "$cmd" &>/dev/null || MISSING_BIN+=("$cmd")
done
if [[ ${#MISSING_BIN[@]} -gt 0 ]]; then
    die "These commands are still missing after install: ${MISSING_BIN[*]}\nTry installing them manually."
fi
ok "All dependencies verified"

# =============================================================================
# Step 4 — Verify ffmpeg capabilities
# =============================================================================
hdr "Step 4 — Verify ffmpeg"

# Detect snap ffmpeg (lacks pulse + x11grab support).
FFMPEG_PATH="$(command -v ffmpeg)"
if [[ "$FFMPEG_PATH" == /snap/* ]]; then
    warn "Detected snap ffmpeg at $FFMPEG_PATH — snap builds often lack pulse/x11grab support."
    warn "Replacing with the distro package..."
    $INSTALL_CMD ffmpeg || true
    hash -r
fi

# Check PulseAudio input (required for mic/system audio capture).
if ffmpeg -devices 2>/dev/null | grep -q pulse; then
    ok "ffmpeg: PulseAudio (pulse) input available"
else
    die "ffmpeg is missing PulseAudio support.\nInstall the standard package: sudo apt-get install ffmpeg\n(Make sure it is NOT the snap version.)"
fi

# Check x11grab (required for screen recording).
if ffmpeg -devices 2>/dev/null | grep -q x11grab; then
    ok "ffmpeg: x11grab (screen capture) available"
else
    warn "ffmpeg: x11grab not available — screen recording will be disabled (audio-only mode)"
fi

# Check Opus codec (preferred audio codec).
if ffmpeg -codecs 2>&1 | grep -q libopus; then
    ok "ffmpeg: libopus codec available"
else
    warn "ffmpeg: libopus not found — will fall back to AAC audio"
fi

# =============================================================================
# Step 5 — Install AutoMeet files
# =============================================================================
hdr "Step 5 — Install AutoMeet"

BIN_DIR="$HOME/.local/bin"
SVC_DIR="$HOME/.config/systemd/user"
MEETINGS_DIR="$HOME/meetings"

mkdir -p "$BIN_DIR" "$SVC_DIR" "$MEETINGS_DIR"

cp "$SCRIPT_DIR/automeet-monitor" "$BIN_DIR/automeet-monitor"
chmod 755 "$BIN_DIR/automeet-monitor"
ok "Daemon installed:  $BIN_DIR/automeet-monitor"

cp "$SCRIPT_DIR/automeet.service" "$SVC_DIR/automeet.service"
ok "Service installed: $SVC_DIR/automeet.service"

ok "Recordings dir:    $MEETINGS_DIR"

# Warn if ~/.local/bin is not in PATH (common on fresh systems).
if [[ ":$PATH:" != *":$BIN_DIR:"* ]]; then
    warn "$BIN_DIR is not in PATH."
    warn "Add this line to your ~/.bashrc or ~/.profile:"
    warn '  export PATH="$HOME/.local/bin:$PATH"'
fi

# =============================================================================
# Step 6 — Enable and start the systemd service
# =============================================================================
hdr "Step 6 — Enable service"

systemctl --user daemon-reload
ok "systemd daemon reloaded"

systemctl --user enable automeet.service 2>/dev/null
ok "automeet.service enabled (auto-starts on login)"

# Pass display environment into the service so GUI works immediately.
for var in DISPLAY WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS; do
    [[ -n "${!var:-}" ]] && systemctl --user import-environment "$var" 2>/dev/null || true
done

systemctl --user restart automeet.service
sleep 1

if systemctl --user is-active --quiet automeet.service; then
    ok "automeet.service is running"
else
    warn "Service did not start cleanly. Check logs:"
    warn "  journalctl --user -u automeet -n 40"
    systemctl --user status automeet.service --no-pager 2>/dev/null || true
fi

# =============================================================================
# Done
# =============================================================================
printf "\n${GRN}${BOLD}Installation complete!${RST}\n\n"

printf "${BOLD}What happens next:${RST}\n"
printf "  • AutoMeet runs silently in the background\n"
printf "  • When your mic activates (call/meeting), a popup will appear\n"
printf "  • Click 'Start Recording' — it captures your screen + audio\n"
printf "  • Recording stops automatically when the meeting ends\n"
printf "  • Files are saved to: ${BOLD}$MEETINGS_DIR/${RST}\n"

printf "\n${BOLD}Useful commands:${RST}\n"
printf "  %-45s %s\n" "systemctl --user status automeet"     "# check if running"
printf "  %-45s %s\n" "journalctl --user -u automeet -f"     "# live logs"
printf "  %-45s %s\n" "systemctl --user stop automeet"       "# stop"
printf "  %-45s %s\n" "ls -lh ~/meetings/"                   "# find recordings"

printf "\n${BOLD}Optional settings${RST} (edit ~/.config/systemd/user/automeet.service):\n"
printf "  %-40s %s\n" "AUTOMEET_VIDEO_FPS=30"                "# smoother video (uses more CPU)"
printf "  %-40s %s\n" "AUTOMEET_MEETINGS_DIR=~/Videos"       "# change save location"
printf "  %-40s %s\n" "AUTOMEET_DEBOUNCE_SECS=5"             "# wait longer before popup"
printf "\n"
