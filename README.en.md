# PulseView for Apple Silicon (arm64)

[한국어](README.md) | **English**

The official sigrok macOS build is Intel (x86_64) only, so on M-series Macs it runs under Rosetta.
This repository is a **native arm64 build of PulseView + sigrok-cli** and the scripts that make it.
Libraries, Qt, Python, 132 protocol decoders and open-source firmware are all inside the app, so it runs without Homebrew.

| | |
|---|---|
| PulseView | git `af02198` (0.5.0-git), Qt 6.12 |
| libsigrok / libsigrokdecode | git `0bc2487` / git `71f4514` |
| sigrok-cli | git `f44dd91` |
| Tested on | macOS 27 (Apple Silicon), Saleae Logic16 |

## Install

1. Download `PulseView-arm64.dmg` from [Releases](../../releases)
2. Open it and drag `PulseView.app` to `Applications`
3. The app has no Apple developer signature, so the first launch shows an "unidentified developer" warning. Right-click → Open, or:
   ```bash
   xattr -dr com.apple.quarantine /Applications/PulseView.app
   ```

## Per-device setup

| Device | Driver | What to do |
|---|---|---|
| 8-channel 24 MHz logic analyzer (CY7C68013A, "Saleae Logic" clones, ...) | `fx2lafw` | Nothing. Firmware is inside the app |
| 16-channel FX2 board (sigrok-fx2-16ch) | `fx2lafw` | Nothing |
| Hantek 6022BE/BL, SainSmart DDS120 and other FX2 devices | `hantek-6xxx` / `fx2lafw` | Nothing |
| **Saleae Logic16** (16 ch, USB `21a9:1001`) | `saleae-logic16` | **Extract the firmware yourself** (below) |

### Extract the Logic16 firmware yourself

The Logic16 firmware is Saleae's copyright, so it is not in this repository or the DMG.
Instead, extract it **on your own Mac** from Saleae's official software (Logic 1.2.10, Linux 64-bit). You only do this once.

```bash
sh install-logic16-firmware.sh
```

What it does:
1. Downloads `Logic 1.2.10 (64-bit).zip` (Linux, about 12 MB) from Saleae's server
2. Checks the zip checksum (`07121e78…`; versions newer than 1.2.10 use a different firmware format and do not work)
3. Extracts `saleae-logic16-fx2.fw`, `saleae-logic16-fpga-18.bitstream` and `saleae-logic16-fpga-33.bitstream` with the sigrok extractor (`extract/`, GPL)
4. Checks the three files' checksums and copies them to `~/.local/share/sigrok-firmware/`

If the Saleae link stops working, get the Linux 64-bit 1.2.10 zip from the "Logic 1.x Download (Deprecated)" page on Saleae's site and run:
```bash
sh install-logic16-firmware.sh ~/Downloads/Logic+1.2.10+\(64-bit\).zip
```

By hand:
```bash
mkdir -p /tmp/l16 && cd /tmp/l16
unzip -q ~/Downloads/Logic+1.2.10+\(64-bit\).zip
python3 /path/to/this/repo/extract/sigrok-fwextract-saleae-logic16 "Logic 1.2.10 (64-bit)/Logic"
mkdir -p ~/.local/share/sigrok-firmware && cp saleae-logic16-* ~/.local/share/sigrok-firmware/
```

## Usage

1. Plug in the device (preferably a port on the Mac itself; hubs can drop out at high sample rates)
2. PulseView → Connect to Device → pick the driver → Scan for devices → select it
3. Inputs **0–5 V** only. Always connect GND to the circuit under test
4. Logic16 maximum sample rate depends on how many channels are enabled: 3 ch 100 MHz, 6 ch 50 MHz, 9 ch 32 MHz, 16 ch 16 MHz
5. Save as `.sr` (CSV export may come out with an empty time column)

The command-line tool (`sigrok-cli`) is included too:
```bash
SC=/Applications/PulseView.app/Contents/MacOS/sigrok-cli
$SC --scan
$SC -i capture.sr -P pwm:data=0 -A pwm=duty-cycle   # channels in a .sr may be named 0, not D0
```

## Build it yourself

Needs an Apple Silicon Mac, Xcode command line tools and Homebrew (`/opt/homebrew`). About 10 minutes.
```bash
sh scripts/build.sh            # work dir ~/pulseview-arm64, output ~/pulseview-arm64/dist/PulseView-arm64.dmg
```
- PulseView git needs a libsigrokdecode git feature (decoder logic output), so it uses `brew install --HEAD libsigrokdecode`.
- Homebrew's libsigrok 0.5.2 is too old, so libsigrok is built from git source.
- `scripts/fix_bundle.sh` rewrites every library path in the bundle to point inside the app and ad-hoc signs each file one by one.
  (`codesign --deep` alone skips Python's `lib-dynload/*.so`, and the app is SIGKILLed the moment a decoder loads one.)

## License

- PulseView, libsigrok, libsigrokdecode, sigrok-cli, extractor scripts: GPLv3+ (`COPYING`). Sources at the commits above are on [sigrokproject](https://github.com/sigrokproject).
- Qt 6: LGPLv3 (dynamically linked). Python: PSF License.
- Firmware inside the app: fx2lafw (GPLv2+, sigrok), asix-sigma / sysclk-lwla (as shipped in the official sigrok macOS build).
- Saleae Logic16 firmware is not included. Each user extracts it.
- This is a personal build, not affiliated with the sigrok project or Saleae. "Saleae" and "Logic16" are trademarks of Saleae.
