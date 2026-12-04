# ovpngate for KDE Plasma

A Plasma 6 widget to browse free [VPN Gate](https://www.vpngate.net) relays and connect to them with OpenVPN, without leaving the panel.

- **Animated panel indicator.** A sweep while connecting, bars that follow your real traffic once connected, a pulse on errors. Flag, country, state, tunnel IP and speed are all optional, and a minimal mode drops the background.
- **Popup.** The current connection (uptime, live speed, totals) and a server browser: search, country filter, All / Fastest / Favorites, star and connect buttons.
- **Yours to style.** Colors, animation and text per state, the font, the icon and the flags are all configurable.

## Requirements

- KDE Plasma 6
- `openvpn` and `polkit` (the widget asks for authorization with the standard system dialog)
- Go 1.22 or newer, only to build the small backend during install

## Install

```bash
git clone https://github.com/kurojs/ovpngate-plasmoid
cd ovpngate-plasmoid
./install.sh
```

Then right-click your panel, choose *Add Widgets* and search for **ovpngate**.
If the widget was already on your panel, reload it with `systemctl --user restart plasma-plasmashell`.

To remove it: `./install.sh --uninstall`. For development, `./install.sh --link` symlinks the widget so you can edit the QML in place.

### Optional: a nicer authorization prompt

```bash
sudo install -m644 polkit/com.github.kurojs.ovpngate.policy /usr/share/polkit-1/actions/
```

This gives the prompt a clear message and remembers the authorization for a few minutes, so reconnecting does not ask again.

## Use

Click the widget to open the popup, then press the plug button on a server. A system dialog asks for your password to start OpenVPN. Disconnecting never asks again. Middle-click the panel indicator to disconnect.

Servers come from VPN Gate's public list, which is cached for 10 minutes. The refresh button in the popup downloads it again.

## Settings

Right-click the widget and choose *Configure*.

- **Panel**: icon (always, only when no flag is shown, never; any theme icon or an SVG/PNG path; size), country as flag, flag and code, code, name or nothing, state text, tunnel IP, download and upload speed, flags in the server list.
- **Appearance**: colored background on or off (off is the minimal look), its strength, gap and corner radius, panel font, size and weight, and a master switch for animations. Per state (disconnected, connecting, connected, error): the text shown, the animation (none, sweep, bars that follow traffic, pulsing dot) and the colors of background, text, secondary text, icon and animation. To recolor the icon use a single-color one (names ending in `-symbolic`).

## How it works

```
plasmoid/com.github.kurojs.ovpngate/   the QML widget
cmd/ovpngate-ctl/                      backend the widget polls; prints JSON
internal/session/                      OpenVPN sessions: pkexec launch, management socket, cleanup
internal/openvpn/                      config sanitising, command line, log diagnostics
internal/vpngate/  internal/servercache/  internal/favstore/
polkit/                                optional polkit policy
```

There is no terminal to type a sudo password into, so OpenVPN is started with `pkexec`. OpenVPN also exposes a management socket that only your user can use. It provides the live state and traffic counters, and lets the widget disconnect without a second password prompt. Session files (config, log, pid, socket) live in `$XDG_RUNTIME_DIR/ovpngate` and are removed when the connection ends.

The widget only controls connections it started. A tunnel started elsewhere is shown as "Connected (started elsewhere)".

Favorites are stored in `~/.config/ovpngate/favorites.json`. If you also use the [ovpngate](https://github.com/kurojs/ovpngate) terminal app, both share the same favorites.

## Notes

- VPN Gate relays are run by volunteers. They are fine for getting around a regional block, not for anything that needs real privacy guarantees.
- The popup follows your system font. The font setting applies to the panel text.

## Credits and license

MIT, see [LICENSE](LICENSE). Flags are from [circle-flags](https://github.com/HatScripts/circle-flags) (MIT, see `plasmoid/com.github.kurojs.ovpngate/contents/flags/LICENSE.md`). Server data comes from the [VPN Gate Academic Experiment Project](https://www.vpngate.net).
