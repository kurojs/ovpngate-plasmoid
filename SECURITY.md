# Security

## What this widget does with privileges

Connecting starts `openvpn` **as root** through `pkexec`, so every connection asks you to authorize it with the standard system dialog. The widget itself and its helper (`ovpngate-ctl`) run as your user.

The OpenVPN configuration comes from VPN Gate, whose relays are run by volunteers. Treat it as untrusted input. The helper protects you in two ways:

- It removes directives that run programs, load libraries or touch the file system from the config before OpenVPN sees it (`up`, `down`, `script-security`, `plugin`, `engine`, `route-up`, `tls-verify`, `config`, `chroot` and others), including the spellings OpenVPN's parser also accepts (`--up`, quoted names). Certificate and key blocks are left untouched.
- It passes `--script-security 1` after the config, so whatever the file says, OpenVPN can only run its own `ip`/`route` calls and never a script.

Both layers are covered by tests, and were checked against a real OpenVPN with a hostile config.

## What it does not protect you from

- **The relay can see and alter your traffic.** That is how any VPN relay works, and VPN Gate relays are anonymous volunteers. Do not use them for anything that needs real privacy or for logging in to sensitive accounts without HTTPS.
- **Relays and the VPN Gate project may keep logs.** Read VPN Gate's own policy before relying on any anonymity.
- **Your own user.** The helper's session files live in `$XDG_RUNTIME_DIR/ovpngate` (only you can read it), and OpenVPN's management socket accepts connections from your user only. Another program running as you can use them, as it could use many other things you own.

## The helper download

`install-backend.sh` downloads a binary from the project's GitHub release and verifies it against the SHA-256 checksums published in the same release. That protects against a corrupted or truncated download, not against a compromised release. If you prefer, build it yourself with `./install.sh` (Go 1.22 or newer) and read the code, which is small.

## Reporting a vulnerability

Please do not open a public issue. Use GitHub's private vulnerability reporting on this repository (*Security → Report a vulnerability*). I will answer as soon as I can.
