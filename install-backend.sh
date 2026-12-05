#!/bin/sh
# Installs the ovpngate-ctl backend (the helper the Plasma widget talks to) from a
# GitHub release. No Go toolchain needed. The download is checked against the
# release's checksums.txt before it is installed.
#
#   curl -fsSL https://raw.githubusercontent.com/kurojs/ovpngate-plasmoid/main/install-backend.sh | sh
#
# Environment: PREFIX (default ~/.local), OVPNGATE_VERSION (default: latest, e.g. v1.0.0)
# and OVPNGATE_BASE_URL (a mirror serving the release files; default: GitHub).
set -eu

REPO=kurojs/ovpngate-plasmoid
BIN=${PREFIX:-$HOME/.local}/bin
VERSION=${OVPNGATE_VERSION:-latest}

[ "$(uname -s)" = "Linux" ] || { echo "ovpngate runs on Linux only" >&2; exit 1; }
case "$(uname -m)" in
    x86_64|amd64) ARCH=amd64 ;;
    aarch64|arm64) ARCH=arm64 ;;
    *) echo "unsupported architecture: $(uname -m) (build from source with ./install.sh)" >&2; exit 1 ;;
esac

if [ -n "${OVPNGATE_BASE_URL:-}" ]; then
    BASE=$OVPNGATE_BASE_URL
elif [ "$VERSION" = "latest" ]; then
    BASE="https://github.com/$REPO/releases/latest/download"
else
    BASE="https://github.com/$REPO/releases/download/$VERSION"
fi
NAME="ovpngate-ctl_linux_$ARCH"

fetch() { # url dest
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL -o "$2" "$1"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$2" "$1"
    else
        echo "need curl or wget" >&2
        exit 1
    fi
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "downloading $NAME ($VERSION)"
fetch "$BASE/$NAME" "$TMP/$NAME"
fetch "$BASE/checksums.txt" "$TMP/checksums.txt"

(cd "$TMP" && grep " $NAME\$" checksums.txt | sha256sum -c -) || {
    echo "checksum verification failed, nothing was installed" >&2
    exit 1
}

mkdir -p "$BIN"
install -m755 "$TMP/$NAME" "$BIN/ovpngate-ctl"
echo "installed $BIN/ovpngate-ctl ($("$BIN/ovpngate-ctl" version))"

for tool in openvpn pkexec; do
    command -v "$tool" >/dev/null 2>&1 || echo "warning: '$tool' not found; the widget needs it to connect (packages: openvpn, polkit)" >&2
done
echo "done. If the widget is open, it picks the helper up within a few seconds."
