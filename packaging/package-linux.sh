#!/usr/bin/env bash
# Package the release `graft` binary into a Linux tarball.
#
# Layout (everything under one versioned directory):
#   graft-<version>-linux-<arch>/
#     graft            the binary (arm64 on mars/Omarchy, x86_64 elsewhere)
#     graft.png        app icon, extracted from apps/desktop/assets/graft.ico
#                      (largest embedded PNG, 256x256)
#     graft.desktop    desktop entry (Icon name `graft` — install the png
#                      to ~/.local/share/icons/hicolor/256x256/apps/ for
#                      it to resolve, see README.linux.txt)
#     README.linux.txt manual-install snippet
#
# Usage: packaging/package-linux.sh <binary> <version> <arch> <out-tarball>
#   <version> is the bare cask version, e.g. 0.1.0-77fe9586 (no leading v).
#   <arch> is arm64 or x86_64.
set -euo pipefail

BIN="${1:?usage: package-linux.sh <binary> <version> <arch> <out-tarball>}"
VERSION="${2:?usage: package-linux.sh <binary> <version> <arch> <out-tarball>}"
ARCH="${3:?usage: package-linux.sh <binary> <version> <arch> <out-tarball>}"
OUT="${4:?usage: package-linux.sh <binary> <version> <arch> <out-tarball>}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ICO="$ROOT/apps/desktop/assets/graft.ico"

test -f "$BIN"
test -f "$ICO"
case "$ARCH" in
  arm64|x86_64) ;;
  *) echo "::error::arch must be arm64 or x86_64 (got $ARCH)" >&2; exit 1 ;;
esac

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
DIR="$WORK/graft-$VERSION-linux-$ARCH"
mkdir -p "$DIR"
cp "$BIN" "$DIR/graft"
chmod +x "$DIR/graft"

# Icon: pull the largest PNG payload out of graft.ico.
python3 - "$ICO" "$DIR/graft.png" <<'PY'
import struct, sys
data = open(sys.argv[1], "rb").read()
_, _, count = struct.unpack("<HHH", data[:6])
best = None
for i in range(count):
    w, h, _c, _r, _p, _bpp, size, off = struct.unpack(
        "<BBBBHHII", data[6 + i * 16 : 6 + (i + 1) * 16])
    if best is None or (w or 256) > best[0]:
        best = ((w or 256), data[off : off + size])
open(sys.argv[2], "wb").write(best[1])
PY

cat > "$DIR/graft.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Graft
GenericName=GitHub Desktop clone
Comment=GitHub Desktop rebuilt 1:1 in Rust with Rune
Exec=graft
Icon=graft
Terminal=false
Categories=Development;RevisionControl;
StartupWMClass=ly.anoma.graft
EOF

cat > "$DIR/README.linux.txt" <<EOF
Graft $VERSION (linux-$ARCH) — unofficial build from the remusa/graft fork.

Manual install (per-user):
  tar xzf Graft-$VERSION-linux-$ARCH.tar.gz
  cd graft-$VERSION-linux-$ARCH
  install -Dm755 graft ~/.local/bin/graft
  install -Dm644 graft.png ~/.local/share/icons/hicolor/256x256/apps/graft.png
  install -Dm644 graft.desktop ~/.local/share/applications/graft.desktop

Requires a running X11 or Wayland session and the system libraries
upstream lists for Linux builds (gtk3, dbus, fontconfig, xkbcommon +
xkbcommon-x11, alsa, udev). Upstream: https://github.com/anomalyco/graft
EOF

mkdir -p "$(dirname "$OUT")"
tar -czf "$OUT" -C "$WORK" "graft-$VERSION-linux-$ARCH"
echo "packaged: $OUT"
