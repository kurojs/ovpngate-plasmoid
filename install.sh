#!/bin/sh
# Installs the ovpngate Plasma widget and its backend for the current user.
#   ./install.sh              build the backend and install (or upgrade) the widget
#   ./install.sh --link       symlink the widget instead of copying it (for development)
#   ./install.sh --uninstall  remove both
set -eu

ID=com.github.kurojs.ovpngate
ROOT=$(cd "$(dirname "$0")" && pwd)
BIN=${PREFIX:-$HOME/.local}/bin
DEST=$HOME/.local/share/plasma/plasmoids/$ID

if [ "${1:-}" = "--uninstall" ]; then
    kpackagetool6 --type Plasma/Applet --remove "$ID" 2>/dev/null || rm -rf "$DEST"
    rm -f "$BIN/ovpngate-ctl"
    echo "removed $ID and $BIN/ovpngate-ctl"
    exit 0
fi

missing=""
for tool in go kpackagetool6; do
    command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
done
if [ -n "$missing" ]; then
    echo "missing required tools:$missing" >&2
    echo "  go: needed to build the backend (https://go.dev/dl/)" >&2
    echo "  kpackagetool6: part of KDE Plasma 6 (kf6/plasma-sdk packages on most distributions)" >&2
    exit 1
fi
for tool in openvpn pkexec; do
    command -v "$tool" >/dev/null 2>&1 || echo "warning: '$tool' not found; the widget needs it to connect (openvpn, polkit)" >&2
done

VERSION=$(cd "$ROOT" && git describe --tags --always 2>/dev/null || echo dev)
mkdir -p "$BIN"
(cd "$ROOT" && go build -ldflags="-s -w -X main.Version=$VERSION" -o "$BIN/ovpngate-ctl" ./cmd/ovpngate-ctl)
echo "backend: $BIN/ovpngate-ctl ($VERSION)"

if [ "${1:-}" = "--link" ]; then
    mkdir -p "$(dirname "$DEST")"
    rm -rf "$DEST"
    ln -s "$ROOT/plasmoid/$ID" "$DEST"
    echo "widget linked: $DEST"
elif kpackagetool6 --type Plasma/Applet --list 2>/dev/null | grep -q "$ID"; then
    kpackagetool6 --type Plasma/Applet --upgrade "$ROOT/plasmoid/$ID"
else
    kpackagetool6 --type Plasma/Applet --install "$ROOT/plasmoid/$ID"
fi

case ":$PATH:" in
    *":$BIN:"*) ;;
    *) echo "note: $BIN is not in your PATH; the widget finds ovpngate-ctl there anyway" ;;
esac

cat <<EOF

Done. Right-click your panel > Add Widgets and search for "ovpngate".
If the widget was already on your panel, reload it with:
  systemctl --user restart plasma-plasmashell

Optional: a clearer authorization prompt that remembers it for a few minutes:
  sudo install -m644 $ROOT/polkit/$ID.policy /usr/share/polkit-1/actions/
EOF
