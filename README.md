# ovpngate for KDE Plasma

A Plasma 6 widget to browse free [VPN Gate](https://www.vpngate.net) relays and connect to them with OpenVPN, without leaving the panel.

- **Animated panel indicator.** A sweep while connecting, bars that follow your real traffic once connected, a pulse on errors. Flag, country, state, tunnel IP and speed are all optional, and a minimal mode drops the background.
- **Popup.** The current connection (uptime, live speed, totals) and a server browser: search, country filter, All / Fastest / Favorites, star and connect buttons.
- **Yours to style.** Colors, animation and text per state, the font, the icon and the flags are all configurable.

## Screenshots

<div align="center">
  <table>
    <tr>
      <td><img src="https://i.imgur.com/oEi8uUh.png" width="320" alt="ovpngate popup with the server list"/></td>
      <td><img src="https://i.imgur.com/aK3ukfM.png" width="560" alt="ovpngate Appearance settings"/></td>
    </tr>
    <tr>
      <td align="center"><em>The panel indicator (disconnected) and the popup: search, country filter, All / Fastest / Favorites, and a star and connect button per server</em></td>
      <td align="center"><em>Appearance settings: panel background, font, animations and colors per state</em></td>
    </tr>
  </table>
</div>

## Requirements

- KDE Plasma 6 (developed and tested on 6.8)
- `openvpn` and `polkit` (the widget asks for authorization with the standard system dialog)
- Linux, x86_64 or aarch64

## Install

The widget has two parts: the widget itself, and a small helper program, `ovpngate-ctl`, that talks to OpenVPN. Install both.

### From the KDE Store (or a downloaded `.plasmoid`)

1. Right-click the panel, choose *Add Widgets*, then *Get New Widgets* and search for **ovpngate**. Or download `ovpngate-<version>.plasmoid` from the [releases](https://github.com/kurojs/ovpngate-plasmoid/releases) and use *Install Widget From Local File*.
2. Install the helper:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/kurojs/ovpngate-plasmoid/main/install-backend.sh | sh
   ```

   It downloads a prebuilt binary and checks it against the release's SHA-256 checksums. If you add the widget before this step, it shows the same command with a button to copy it.

### From source

```bash
git clone https://github.com/kurojs/ovpngate-plasmoid
cd ovpngate-plasmoid
./install.sh
```

This builds the helper (Go 1.22 or newer) and installs the widget. `./install.sh --link` symlinks the widget so you can edit the QML in place, and `./install.sh --uninstall` removes everything.

Then add **ovpngate** to your panel. If it was already there, reload it with `systemctl --user restart plasma-plasmashell`.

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

## Troubleshooting

**The widget says to install the helper.** Run the command shown, or set the path to `ovpngate-ctl` in *Configure → General*.

**Nothing happens after pressing connect.** The authorization dialog needs a polkit agent, which a normal Plasma session already runs. Check that `pkexec true` shows a password dialog.

**"openvpn not found".** Install the `openvpn` package.

**It stays on "Connecting" and then fails.** VPN Gate relays are run by volunteers and many are offline or slow. Try another one; the *Fastest* tab is a good start. The popup shows the reason when OpenVPN reports one.

**A tunnel is up but the widget says "started elsewhere".** It only controls connections it started. Disconnect the other one where it was started.

## How it works

```
plasmoid/com.github.kurojs.ovpngate/   the QML widget
cmd/ovpngate-ctl/                      the helper the widget polls; prints JSON
internal/session/                      OpenVPN sessions: pkexec launch, management socket, cleanup
internal/openvpn/                      config sanitising, command line, log diagnostics
internal/vpngate/  internal/servercache/  internal/favstore/
polkit/                                optional polkit policy
```

There is no terminal to type a sudo password into, so OpenVPN is started with `pkexec`. OpenVPN also exposes a management socket that only your user can use. It provides the live state and traffic counters, and lets the widget disconnect without a second password prompt. Session files (config, log, pid, socket) live in `$XDG_RUNTIME_DIR/ovpngate` and are removed when the connection ends. See [SECURITY.md](SECURITY.md) for what this means for your system.

Favorites are stored in `~/.config/ovpngate/favorites.json`. If you also use the [ovpngate](https://github.com/kurojs/ovpngate) terminal app, both share the same favorites.

## Notes

- VPN Gate relays are run by volunteers. They are fine for getting around a regional block, not for anything that needs real privacy guarantees.
- This project is not affiliated with the VPN Gate Academic Experiment Project.
- The popup follows your system font. The font setting applies to the panel text.

## Contributing

Issues and pull requests are welcome. `go test ./...` runs the backend tests; `./install.sh --link` is the quickest way to iterate on the QML.

## Credits and license

MIT, see [LICENSE](LICENSE). Flags are from [circle-flags](https://github.com/HatScripts/circle-flags) (MIT, see `plasmoid/com.github.kurojs.ovpngate/contents/flags/LICENSE.md`). Server data comes from the [VPN Gate Academic Experiment Project](https://www.vpngate.net).
