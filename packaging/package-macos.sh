#!/usr/bin/env bash
# Package the release `graft` binary into Graft.app and a versioned zip.
#
# Upstream ships no bundle: `cargo build --release` yields a bare Mach-O.
# This script (kept in the repo so it is testable outside CI) assembles:
#   Graft.app/Contents/MacOS/graft
#   Graft.app/Contents/Info.plist   (CFBundleIdentifier from rune::set_app_id
#                                    in apps/desktop/src/main.rs: ly.anoma.graft)
#   Graft.app/Contents/Resources/Graft.icns
#                                    converted from apps/desktop/assets/graft.ico
#                                    (the icon salvaged from frangcisneros/graft
#                                    9d03376 — that commit itself does not build:
#                                    it references a graft-icon.png that was
#                                    never committed, hidden by upstream's
#                                    `*.png` gitignore rule. Only the .ico,
#                                    whose largest image is 256x256, is used;
#                                    the 512 slots are an upscale of it.)
# then ad-hoc signs (`codesign -s -`): there is no Developer ID, so the
# build is NOT notarized. The homelab darwin hosts strip
# com.apple.quarantine for every declared cask, so Gatekeeper is not in
# the way there; a manual download still needs `xattr -dr` or right-click
# Open on first launch — the release notes say so.
#
# Usage: packaging/package-macos.sh <binary> <version> <out-zip>
#   <version> is the bare cask version, e.g. 0.1.0-b4514343 (no leading v).
set -euo pipefail

BIN="${1:?usage: package-macos.sh <binary> <version> <out-zip>}"
VERSION="${2:?usage: package-macos.sh <binary> <version> <out-zip>}"
OUT="${3:?usage: package-macos.sh <binary> <version> <out-zip>}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ICO="$ROOT/apps/desktop/assets/graft.ico"

test -f "$BIN"
test -f "$ICO"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/Graft.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/graft"
chmod +x "$APP/Contents/MacOS/graft"

# --- Info.plist -----------------------------------------------------------
# CFBundleShortVersionString carries the marketing version (0.1.0);
# CFBundleVersion carries the full cask version (0.1.0-<shortsha>) so the
# two never disagree about which build this is.
SHORTVER="${VERSION%%-*}"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleExecutable</key>
	<string>graft</string>
	<key>CFBundleIdentifier</key>
	<string>ly.anoma.graft</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>Graft</string>
	<key>CFBundleDisplayName</key>
	<string>Graft</string>
	<key>CFBundleIconFile</key>
	<string>Graft</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>$SHORTVER</string>
	<key>CFBundleVersion</key>
	<string>$VERSION</string>
	<key>LSMinimumSystemVersion</key>
	<string>11.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
</dict>
</plist>
EOF

# --- Icon: graft.ico (PNG payloads) -> Graft.icns -------------------------
# Extract each PNG payload from the ICO directory, name it by the slot
# iconutil expects, upscale the 256px image into the 512 slots (the ICO
# has nothing larger), and compile. iconutil refuses mismatched pixel
# dimensions, so every named file must be exactly its slot's size.
python3 - "$ICO" "$WORK/icon.iconset" "$WORK/big.png" <<'PY'
import struct, sys, os
ico_path, iconset, big_png = sys.argv[1], sys.argv[2], sys.argv[3]
data = open(ico_path, "rb").read()
_, _, count = struct.unpack("<HHH", data[:6])
os.makedirs(iconset, exist_ok=True)
by_size = {}
for i in range(count):
    w, h, _c, _r, _p, _bpp, size, off = struct.unpack(
        "<BBBBHHII", data[6 + i * 16 : 6 + (i + 1) * 16])
    by_size[w or 256] = data[off : off + size]
# Exact-size slots taken straight from the ICO.
exact = {16: "icon_16x16.png", 32: "icon_16x16@2x.png",
         64: "icon_32x32@2x.png", 128: "icon_128x128.png",
         256: "icon_128x128@2x.png"}
for size, name in exact.items():
    open(os.path.join(iconset, name), "wb").write(by_size[size])
open(big_png, "wb").write(by_size[256])
PY
# Slots the ICO cannot fill exactly: derive from the 256px image.
sips -z 32 32   "$WORK/big.png" --out "$WORK/icon.iconset/icon_32x32.png"     >/dev/null
sips -z 256 256 "$WORK/big.png" --out "$WORK/icon.iconset/icon_256x256.png"   >/dev/null
sips -z 512 512 "$WORK/big.png" --out "$WORK/icon.iconset/icon_512x512.png"   >/dev/null
sips -z 512 512 "$WORK/big.png" --out "$WORK/icon.iconset/icon_256x256@2x.png" >/dev/null
iconutil -c icns "$WORK/icon.iconset" -o "$APP/Contents/Resources/Graft.icns"

# --- Sign (ad-hoc) and zip -------------------------------------------------
codesign --force --deep -s - "$APP"
codesign --verify --deep --strict "$APP"

mkdir -p "$(dirname "$OUT")"
# ditto, not zip: preserves the bundle structure and resource-fork xattrs
# that `zip` mangles; the cask unpacks it with ditto semantics.
ditto -c -k --sequesterRsrc --keepParent "$APP" "$OUT"
echo "packaged: $OUT"
