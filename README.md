# AutoMeet

**Automatic meeting recorder for Linux.**

AutoMeet runs quietly in the background. The moment your microphone activates (a call, meeting, or voice chat), it asks if you want to record. Click yes — it captures your screen and audio. When the meeting ends and the mic goes silent, the recording stops and saves automatically.

No manual start/stop. No missed meetings.

---

## Features

- **Auto-detects meetings** — watches for microphone activity via PipeWire/PulseAudio
- **Screen + audio recording** — captures your screen, mic, and system audio together
- **Multi-monitor support** — picks the right screen if you have more than one
- **Smart debounce** — ignores brief mic blips, only triggers on real activity
- **Runs as a system service** — starts on login, works silently in the background
- **Desktop notifications** — tells you when recording starts and stops
- **Works with any meeting app** — Zoom, Google Meet, Teams, Discord, anything

---

## Requirements

| Requirement | Notes |
|---|---|
| Linux | Ubuntu 22.04+ recommended |
| PipeWire or PulseAudio | Most modern distros use PipeWire |
| X11 or XWayland | For screen capture |
| `ffmpeg` | For recording |
| `zenity` | For the popup dialogs |
| `xrandr` | For screen detection |

---

## Install

```bash
git clone https://github.com/AhmedSheded/AutoMeet.git
cd AutoMeet
bash install.sh
```

Run as your **normal user**, not root. The script handles everything:

- Installs missing packages (`ffmpeg`, `zenity`, `xrandr`, etc.)
- Copies the daemon to `~/.local/bin/`
- Installs and starts the systemd user service
- Creates `~/meetings/` for your recordings

---

## How It Works

```
Mic activates
    └─► wait 3 seconds (debounce)
            └─► popup: "Start recording?"
                    └─► YES: screen picker (if multiple monitors)
                                └─► recording starts (video + audio)
                                        └─► mic goes silent → recording stops → file saved
```

Recordings are saved to `~/meetings/meeting_YYYY-MM-DD_HH-MM-SS.mp4`.

---

## Managing the Service

```bash
# Check if it's running
systemctl --user status automeet

# Watch live logs
journalctl --user -u automeet -f

# Stop / start
systemctl --user stop automeet
systemctl --user start automeet

# Disable / enable auto-start on login
systemctl --user disable automeet
systemctl --user enable automeet
```

---

## Configuration

All settings are environment variables. To change them, edit the service file:

```bash
nano ~/.config/systemd/user/automeet.service
```

Add or uncomment `Environment=` lines in the `[Service]` section, then reload:

```bash
systemctl --user daemon-reload && systemctl --user restart automeet
```

| Variable | Default | Description |
|---|---|---|
| `AUTOMEET_MEETINGS_DIR` | `~/meetings` | Where recordings are saved |
| `AUTOMEET_DEBOUNCE_SECS` | `3` | Seconds to wait before showing the popup |
| `AUTOMEET_POPUP_TIMEOUT` | `30` | Seconds before the popup auto-dismisses |
| `AUTOMEET_VIDEO_FORMAT` | `mp4` | Video container: `mp4` or `mkv` |
| `AUTOMEET_VIDEO_FPS` | `15` | Frame rate (15 is smooth enough and light on CPU) |
| `AUTOMEET_FORMAT` | `ogg` | Audio-only fallback format: `ogg`, `mp3`, `flac` |
| `AUTOMEET_BITRATE` | `128k` | Audio bitrate |

**Example — higher quality recording:**
```ini
[Service]
Environment=AUTOMEET_VIDEO_FPS=30
Environment=AUTOMEET_BITRATE=192k
Environment=AUTOMEET_MEETINGS_DIR=/home/you/Videos/meetings
```

---

## Troubleshooting

**Popup never appears**
- Check the service is running: `systemctl --user status automeet`
- Check logs: `journalctl --user -u automeet -n 50`
- Ensure a display is available: `echo $DISPLAY`

**Recording has no video / audio is only**
- Confirm X11/XWayland: `echo $DISPLAY` should print `:0` or similar
- Check ffmpeg has x11grab: `ffmpeg -devices 2>&1 | grep x11`

**Video plays at wrong speed**
- Lower the frame rate: set `AUTOMEET_VIDEO_FPS=10` in the service file

**Recording doesn't stop after meeting ends**
- Check logs for `source-output REMOVED` events
- Restart the service: `systemctl --user restart automeet`

---

## Project Structure

```
AutoMeet/
├── automeet-monitor    # The daemon (bash script, ~550 lines)
├── automeet.service    # systemd user service unit
├── install.sh          # One-command installer
└── README.md
```

---

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines.

---

## License

[MIT](LICENSE) — free to use, modify, and distribute.
