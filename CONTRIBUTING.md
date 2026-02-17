# Contributing to AutoMeet

Thanks for your interest in contributing. AutoMeet is a small focused tool — contributions that keep it simple and reliable are most welcome.

## Ways to Contribute

- **Bug reports** — open an issue describing what happened, what you expected, and the output of `journalctl --user -u automeet -n 50`
- **Bug fixes** — fork, fix, open a pull request
- **New features** — open an issue first to discuss before writing code
- **Documentation** — improvements to the README, inline comments, or troubleshooting tips

## Development Setup

No build step required — it's a bash script.

```bash
git clone https://github.com/AhmedSheded/AutoMeet.git
cd AutoMeet
```

To test changes without reinstalling:

```bash
# Copy the updated daemon directly and restart
cp automeet-monitor ~/.local/bin/automeet-monitor
systemctl --user restart automeet

# Watch live logs
journalctl --user -u automeet -f
```

## Code Style

- Pure bash — no Python, no Node, no external interpreters
- Avoid gawk-specific features; use POSIX awk or bash builtins (the system `awk` may be `mawk`)
- Keep functions small and single-purpose
- Add a comment when the logic isn't immediately obvious
- Test on both PipeWire and PulseAudio if possible

## Pull Request Guidelines

1. Fork the repo and create a branch from `main`
2. Keep the change focused — one fix or feature per PR
3. Test that install, start, recording, and stop all work
4. Describe what the PR does and why in the description

## Reporting Bugs

Please include:

- OS and version (`lsb_release -a`)
- Audio backend (`pactl info | grep "Server Name"`)
- Display server (`echo $DISPLAY $WAYLAND_DISPLAY`)
- Recent logs (`journalctl --user -u automeet -n 80 --no-pager`)
- Steps to reproduce

## License

By contributing you agree that your contributions will be licensed under the [MIT License](LICENSE).
