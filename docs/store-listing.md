# KDE Store listing

The text and files for the store page at store.kde.org. Keep this in sync with the page on each release.

| Field | Value |
| --- | --- |
| Product name | ovpngate |
| Category | Plasma 6 Applets |
| License | MIT |
| Version | the `Version` in `plasmoid/com.github.kurojs.ovpngate/metadata.json` |
| Source code / website | https://github.com/kurojs/ovpngate-plasmoid |
| Tags | plasma6, vpn, openvpn, vpngate, network, panel |
| File to upload | `ovpngate-<version>.plasmoid` from the GitHub release (or `scripts/package-widget.sh`) |
| Screenshots | the panel states, the popup while connected and the server list; `docs/screenshots/` has the popup and the Appearance settings |

## Summary

Browse free VPN Gate relays and connect with OpenVPN, from an animated panel indicator and a popup.

## Description

IMPORTANT: this widget needs a small helper program, ovpngate-ctl, which the Store cannot install. After adding the widget, run this once in a terminal (the widget also shows the command with a copy button):

curl -fsSL https://raw.githubusercontent.com/kurojs/ovpngate-plasmoid/main/install-backend.sh | sh

It downloads a prebuilt binary and verifies its SHA-256 checksum. You also need openvpn and polkit installed.

ovpngate lets you browse the public VPN Gate relay list and connect to one with OpenVPN without leaving the panel.

* Panel indicator with an animation per state: a sweep while connecting, bars that follow your real traffic once connected, a pulse on errors. Optional flag, country, state, tunnel IP and speed. A minimal mode drops the background.
* Popup with the current connection (uptime, live speed, totals) and a server browser: search, country filter, All / Fastest / Favorites.
* Country flags as SVG, or code, name or nothing.
* Colors, animation, text, font and icon are configurable, per state.
* Connecting asks for authorization with the standard system dialog. Disconnecting never asks again.
* Relay configs are untrusted, so they are sanitized and OpenVPN runs with script execution disabled.

VPN Gate relays are run by volunteers: fine for getting around a regional block, not for strong privacy. Not affiliated with the VPN Gate project.

Requirements: KDE Plasma 6 (tested on 6.8), openvpn, polkit, Linux x86_64 or aarch64.

Source, issues and full documentation: https://github.com/kurojs/ovpngate-plasmoid

## Uploading a new version

1. Raise `Version` in `metadata.json` and `CHANGELOG.md`, commit, and push a tag `vX.Y.Z`. The Release workflow builds the helper binaries, the checksums and the `.plasmoid`.
2. On the product page, open the files section and upload the new `.plasmoid` from the release.
3. Users receive it through Discover and the widget browser.
