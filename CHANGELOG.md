# Changelog

## 1.0.0

First public release.

- Panel indicator with an animation per state (sweep, bars that follow traffic, pulsing dot) and a minimal mode.
- Popup with the current connection (uptime, live speed, totals) and a server browser: search, country filter, All / Fastest / Favorites.
- Country flags as SVG, or code, name or nothing; icon, fonts and colors per state are configurable.
- Connects with OpenVPN through `pkexec`; disconnects without asking again.
- Untrusted relay configs are sanitized and OpenVPN runs with `--script-security 1`, so a hostile config cannot run programs as root.
- `install-backend.sh` installs a prebuilt, checksum-verified helper; `install.sh` builds it from source.
