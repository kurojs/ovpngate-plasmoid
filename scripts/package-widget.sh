#!/bin/sh
# Packs the widget into dist/ovpngate-<version>.plasmoid, the file the KDE Store
# and "Install from file" in Plasma accept. The version comes from metadata.json.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PKG="$ROOT/plasmoid/com.github.kurojs.ovpngate"
VERSION=$(sed -n 's/.*"Version": *"\([^"]*\)".*/\1/p' "$PKG/metadata.json")
[ -n "$VERSION" ] || { echo "no Version in metadata.json" >&2; exit 1; }

mkdir -p "$ROOT/dist"
OUT="$ROOT/dist/ovpngate-$VERSION.plasmoid"
rm -f "$OUT"
(cd "$PKG" && zip -qr -X "$OUT" . -x '*.orig' '*.rej' '*~' '.DS_Store')
echo "$OUT"
