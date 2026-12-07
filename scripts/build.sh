#!/bin/sh
# Build a self-contained Apple Silicon (arm64) PulseView.app (+ sigrok-cli) and a DMG.
# Needs: Apple Silicon Mac, Xcode command line tools, Homebrew in /opt/homebrew.
# Usage:  sh scripts/build.sh [workdir]     (default workdir: ~/pulseview-arm64)
set -e
REPO="$(cd "$(dirname "$0")/.." && pwd)"
W="${1:-$HOME/pulseview-arm64}"; PREFIX="$W/install"; NCPU=$(sysctl -n hw.ncpu)

# Pinned versions (tested 2026-12-07)
PULSEVIEW_REV=af02198741b4e57c9f9b796bd5e6c0f2ae9f2f2b
LIBSIGROK_REV=0bc2487778e660f4d3116729b6f4aee2b1996bb0
SIGROKCLI_REV=f44dd91347e7ac797cefc23162b9fcf0b7329f1f
FX2LAFW_URL=https://sigrok.org/download/binary/sigrok-firmware-fx2lafw/sigrok-firmware-fx2lafw-bin-0.1.7.tar.gz

# 1. Dependencies. PulseView git needs git libsigrokdecode (logic output API);
#    the Homebrew libsigrok bottle (0.5.2) is too old, so libsigrok is built below.
brew install cmake pkgconf qt boost glibmm@2.66 libusb libzip libftdi libserialport \
	hidapi nettle autoconf autoconf-archive automake libtool doxygen python@3.15 mpdecimal sqlite
brew list libsigrokdecode >/dev/null 2>&1 || brew install --HEAD libsigrokdecode
export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:$(brew --prefix glibmm@2.66)/lib/pkgconfig:$(brew --prefix libsigc++@2)/lib/pkgconfig:/opt/homebrew/lib/pkgconfig"

fetch() {  # github-repo local-dir rev
	[ -d "$W/$2" ] || git clone "https://github.com/sigrokproject/$1.git" "$W/$2"
	git -C "$W/$2" fetch --depth 1 origin "$3" 2>/dev/null || true
	git -C "$W/$2" checkout -q "$3"
}
mkdir -p "$W"

# 2. libsigrok (C + C++ bindings) and sigrok-cli
fetch libsigrok libsigrok $LIBSIGROK_REV
(cd "$W/libsigrok" && ./autogen.sh && mkdir -p build && cd build &&
	../configure --prefix="$PREFIX" --disable-python --disable-ruby --disable-java &&
	make -j"$NCPU" && make install)
fetch sigrok-cli sigrok-cli $SIGROKCLI_REV
(cd "$W/sigrok-cli" && ./autogen.sh && mkdir -p build && cd build &&
	../configure --prefix="$PREFIX" && make -j"$NCPU" && make install)

# 3. PulseView (Qt 6)
fetch pulseview src $PULSEVIEW_REV
mkdir -p "$W/build" && (cd "$W/build" &&
	cmake ../src -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$(brew --prefix qt);/opt/homebrew" \
		-DCMAKE_INSTALL_PREFIX="$PREFIX" && make -j"$NCPU" pulseview && make install)

# 4. Bundle
D="$W/dist"; APP="$D/PulseView.app"; C="$APP/Contents"
rm -rf "$APP"; mkdir -p "$C/MacOS" "$C/Resources" "$C/share/sigrok-firmware" "$C/share/libsigrokdecode"
cp "$PREFIX/bin/pulseview" "$C/MacOS/PulseView"
cp "$PREFIX/bin/sigrok-cli" "$C/MacOS/sigrok-cli.real"
cp "$REPO/scripts/pulseview.icns" "$C/Resources/"
cat > "$C/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>PulseView</string>
<key>CFBundleDisplayName</key><string>PulseView</string>
<key>CFBundleExecutable</key><string>PulseView</string>
<key>CFBundleIdentifier</key><string>org.sigrok.pulseview.arm64</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.5.0-git-af02198</string>
<key>CFBundleIconFile</key><string>pulseview.icns</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOF
(cd "$D" && macdeployqt PulseView.app -executable=PulseView.app/Contents/MacOS/sigrok-cli.real) || true
# Plugins PulseView never uses; they drag in QtPdf / QML / VirtualKeyboard.
rm -rf "$C/PlugIns/imageformats/libqpdf.dylib" "$C/PlugIns/platforminputcontexts"
for n in Qml QmlMeta QmlModels QmlWorkerScript Quick OpenGL Network; do rm -rf "$C/Frameworks/Qt$n.framework"; done

# Launchers: point libsigrok, libsigrokdecode and Python at files inside the bundle.
# Logic16 firmware is not bundled; libsigrok also searches ~/.local/share/sigrok-firmware.
mv "$C/MacOS/PulseView" "$C/MacOS/pulseview.real"
for n in PulseView:pulseview.real sigrok-cli:sigrok-cli.real; do
	cat > "$C/MacOS/${n%%:*}" <<EOF
#!/bin/sh
DIR="\$(cd "\$(dirname "\$0")" && pwd)"
export PYTHONHOME="\$DIR/../Frameworks/Python.framework/Versions/3.15"
export PYTHONDONTWRITEBYTECODE=1
export SIGROK_FIRMWARE_DIR="\$DIR/../share/sigrok-firmware"
export SIGROKDECODE_DIR="\$DIR/../share/libsigrokdecode/decoders"
exec "\$DIR/${n#*:}" "\$@"
EOF
	chmod +x "$C/MacOS/${n%%:*}"
done

# Python runtime for protocol decoders (stdlib only)
P=/opt/homebrew/opt/python@3.15/Frameworks/Python.framework/Versions/3.15
PF="$C/Frameworks/Python.framework"; PV="$PF/Versions/3.15"
mkdir -p "$PV/lib" "$PV/Resources"
cp "$P/Python" "$PV/Python"; cp "$P/Resources/Info.plist" "$PV/Resources/"
rsync -a --exclude test --exclude tests --exclude idlelib --exclude tkinter --exclude turtledemo \
	--exclude ensurepip --exclude 'config-3.15*' --exclude site-packages --exclude __pycache__ \
	--exclude '_tkinter*' "$P/lib/python3.15" "$PV/lib/"
mkdir -p "$PV/lib/python3.15/site-packages"
ln -sfn 3.15 "$PF/Versions/Current"; ln -sfn Versions/Current/Python "$PF/Python"
ln -sfn Versions/Current/Resources "$PF/Resources"
cp /opt/homebrew/opt/mpdecimal/lib/libmpdec.4.dylib /opt/homebrew/opt/sqlite/lib/libsqlite3.dylib "$C/Frameworks/"

# Decoders + open-source firmware (fx2lafw: 8ch/16ch FX2 analyzers, Hantek 6022, ...)
rsync -a --exclude __pycache__ /opt/homebrew/share/libsigrokdecode/decoders "$C/share/libsigrokdecode/"
curl -fsSL "$FX2LAFW_URL" | tar -xz -C "$W"
cp "$W"/sigrok-firmware-fx2lafw-bin-*/*.fw "$C/share/sigrok-firmware/"
# Optional: asix-sigma / sysclk-lwla firmware as shipped in the official sigrok macOS build
if [ -d /Applications/PulseView.app/Contents/share/sigrok-firmware ]; then
	cp -n /Applications/PulseView.app/Contents/share/sigrok-firmware/* "$C/share/sigrok-firmware/" || true
fi

sh "$REPO/scripts/fix_bundle.sh" "$APP"

# 5. DMG: app + Applications link + Logic16 firmware installer + license
S="$W/dmg"; rm -rf "$S"; mkdir -p "$S"
cp -R "$APP" "$S/"; ln -s /Applications "$S/Applications"
cp -R "$REPO/install-logic16-firmware.sh" "$REPO/extract" "$REPO/COPYING" "$REPO/README.md" "$S/"
rm -f "$D/PulseView-arm64.dmg"
hdiutil create -volname "PulseView arm64" -srcfolder "$S" -format UDZO -ov "$D/PulseView-arm64.dmg"
shasum -a 256 "$D/PulseView-arm64.dmg"
