#!/bin/sh
# Saleae Logic16 firmware: download Saleae Logic 1.2.10 from Saleae, extract the
# 3 firmware files on THIS Mac, install them to ~/.local/share/sigrok-firmware.
# The firmware is Saleae's copyright, so it is never shipped in this repo or the DMG.
#
# Usage:  sh install-logic16-firmware.sh [path/to/Logic+1.2.10+(64-bit).zip]
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
URL='https://downloads.saleae.com/logic/1.2.10/Logic+1.2.10+(64-bit).zip'
ZIP_SHA=07121e7833a14cae929b5d84e0faa56e77f1e659381976b4f6f7b068dd157dea
DEST="$HOME/.local/share/sigrok-firmware"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

if [ -n "$1" ]; then
	cp "$1" "$WORK/logic.zip"
else
	echo "Downloading Saleae Logic 1.2.10 (Linux 64-bit, ~12MB) from Saleae..."
	curl -fL --retry 3 -o "$WORK/logic.zip" "$URL" || {
		echo "Download failed. Get 'Logic 1.2.10 (64-bit)' for Linux from the Saleae"
		echo "'Logic 1.x Download (Deprecated)' page and run: sh $0 path/to/zip"; exit 1; }
fi

echo "$ZIP_SHA  $WORK/logic.zip" | shasum -a 256 -c - >/dev/null || {
	echo "zip checksum mismatch: not the 1.2.10 Linux 64-bit build"; exit 1; }

cd "$WORK"
unzip -q logic.zip
python3 "$HERE/extract/sigrok-fwextract-saleae-logic16" "Logic 1.2.10 (64-bit)/Logic" >/dev/null

shasum -a 256 -c - <<'EOF'
ad86c11965ee55f6705ad7ac6a5d7b57bad3a2a5d815633f5ded2e2fa553000f  saleae-logic16-fpga-18.bitstream
0748da041cf56d2dba1165e1a2718f46f0525428c118f100f50905c9e0c9d7ac  saleae-logic16-fpga-33.bitstream
e3c87262a4a79ccb1cf5bd7848ce7183235d2914a9fc1774bd8f960ba411fdbc  saleae-logic16-fx2.fw
EOF

mkdir -p "$DEST"
cp saleae-logic16-fx2.fw saleae-logic16-fpga-18.bitstream saleae-logic16-fpga-33.bitstream "$DEST/"
echo "Installed to $DEST:"; ls -l "$DEST" | grep saleae-logic16
