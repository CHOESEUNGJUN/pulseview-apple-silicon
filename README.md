# PulseView for Apple Silicon (arm64)

sigrok 공식 macOS 빌드는 Intel(x86_64) 전용이라 M 시리즈 맥에서는 Rosetta 로 돈다.
이 저장소는 **PulseView + sigrok-cli 를 arm64 네이티브로 빌드한 것**과 그 빌드 스크립트다.
라이브러리, Qt, Python, 프로토콜 디코더 132개, 오픈소스 펌웨어가 앱 안에 다 들어 있어서 Homebrew 없이 그냥 실행된다.

| | |
|---|---|
| PulseView | git `af02198` (0.5.0-git), Qt 6.12 |
| libsigrok / libsigrokdecode | git `0bc2487` / git `71f4514` |
| sigrok-cli | git `f44dd91` |
| 확인한 환경 | macOS 27 (Apple Silicon), Saleae Logic16 |

## 설치

1. [Releases](../../releases) 에서 `PulseView-arm64.dmg` 받기
2. 열어서 `PulseView.app` 을 `Applications` 로 드래그
3. 개발자 서명이 없어서 처음엔 "확인되지 않은 개발자" 경고가 뜬다. 우클릭 → 열기, 또는 :
   ```bash
   xattr -dr com.apple.quarantine /Applications/PulseView.app
   ```

## 장치별 준비

| 장치 | 드라이버 | 할 일 |
|---|---|---|
| 8채널 24MHz 로직 애널라이저 (CY7C68013A, "Saleae Logic" 클론 등) | `fx2lafw` | 없음. 펌웨어가 앱에 들어 있음 |
| 16채널 FX2 보드 (sigrok-fx2-16ch) | `fx2lafw` | 없음 |
| Hantek 6022BE/BL, SainSmart DDS120 등 FX2 계열 | `hantek-6xxx` / `fx2lafw` | 없음 |
| **Saleae Logic16** (USB `21a9:1001`) | `saleae-logic16` | **펌웨어 직접 추출** (아래) |

### Logic16 펌웨어 직접 추출

Logic16 펌웨어는 Saleae 저작물이라 이 저장소와 DMG 에 넣지 않는다.
대신 Saleae 공식 프로그램(Logic 1.2.10, Linux 64-bit)에서 **자기 맥에서 직접** 뽑는다. 한 번만 하면 된다.

```bash
sh install-logic16-firmware.sh
```

하는 일 :
1. Saleae 서버에서 `Logic 1.2.10 (64-bit).zip` (Linux, 약 12MB) 다운로드
2. zip 체크섬 확인 (`07121e78…`, 1.2.10 보다 새 버전은 펌웨어 형식이 달라 안 됨)
3. sigrok 추출 스크립트(`extract/`, GPL)로 `saleae-logic16-fx2.fw`, `saleae-logic16-fpga-18.bitstream`, `saleae-logic16-fpga-33.bitstream` 추출
4. 세 파일 체크섬 확인 후 `~/.local/share/sigrok-firmware/` 에 복사

Saleae 링크가 막히면 Saleae 사이트의 "Logic 1.x Download (Deprecated)" 에서 Linux 64-bit 1.2.10 zip 을 직접 받아서 :
```bash
sh install-logic16-firmware.sh ~/Downloads/Logic+1.2.10+\(64-bit\).zip
```

손으로 하려면 :
```bash
mkdir -p /tmp/l16 && cd /tmp/l16
unzip -q ~/Downloads/Logic+1.2.10+\(64-bit\).zip
python3 /path/to/this/repo/extract/sigrok-fwextract-saleae-logic16 "Logic 1.2.10 (64-bit)/Logic"
mkdir -p ~/.local/share/sigrok-firmware && cp saleae-logic16-* ~/.local/share/sigrok-firmware/
```

## 쓰는 법

1. 장치 꽂기 (가능하면 맥 본체 포트. 허브는 고속 샘플링에서 끊길 수 있음)
2. PulseView → Connect to Device → 드라이버 선택 → Scan for devices → 선택
3. 입력은 **0~5V** 만. GND 는 꼭 측정 대상과 연결
4. Logic16 최대 샘플레이트는 켠 채널 수에 따라 : 3채널 100MHz, 6채널 50MHz, 9채널 32MHz, 16채널 16MHz
5. 저장은 `.sr` 로 (CSV 내보내기는 시간 열이 비어 나올 수 있음)

명령줄 (`sigrok-cli`) 도 같이 들어 있다 :
```bash
SC=/Applications/PulseView.app/Contents/MacOS/sigrok-cli
$SC --scan
$SC -i capture.sr -P pwm:data=0 -A pwm=duty-cycle   # .sr 의 채널 이름은 D0 가 아니라 0 일 수 있음
```

## 직접 빌드

Apple Silicon 맥 + Xcode command line tools + Homebrew(`/opt/homebrew`) 필요. 약 10분.
```bash
sh scripts/build.sh            # 작업 폴더 ~/pulseview-arm64, 결과 ~/pulseview-arm64/dist/PulseView-arm64.dmg
```
- PulseView git 이 libsigrokdecode git 기능(디코더 논리 출력)을 요구해서 `brew install --HEAD libsigrokdecode` 를 쓴다.
- Homebrew 의 libsigrok 0.5.2 는 너무 오래돼서 libsigrok 은 git 소스로 빌드한다.
- `scripts/fix_bundle.sh` 가 번들 안 모든 바이너리의 라이브러리 경로를 앱 내부로 바꾸고, 파일 하나하나 ad-hoc 서명한다.
  (`codesign --deep` 만 하면 Python `lib-dynload/*.so` 가 빠져서 디코더를 불러오는 순간 SIGKILL 로 죽는다.)

## 라이선스

- PulseView, libsigrok, libsigrokdecode, sigrok-cli, 추출 스크립트 : GPLv3+ (`COPYING`). 소스는 위 커밋 그대로 [sigrokproject](https://github.com/sigrokproject) 에 있다.
- Qt 6 : LGPLv3 (동적 링크), Python : PSF License.
- 앱에 들어 있는 펌웨어 : fx2lafw (GPLv2+, sigrok), asix-sigma / sysclk-lwla (sigrok 공식 macOS 빌드에 포함된 것).
- Saleae Logic16 펌웨어는 Saleae 저작물이라 포함하지 않는다. 사용자가 각자 추출한다.
- 이 저장소는 sigrok 프로젝트, Saleae 와 관계없는 개인 빌드다. "Saleae", "Logic16" 은 Saleae 의 상표다.

---

### English

Native arm64 build of sigrok PulseView + sigrok-cli for Apple Silicon Macs (the official macOS build is x86_64 only).
Self-contained: Qt 6, Python, 132 protocol decoders and open-source firmware (fx2lafw etc.) are inside the app.
Download the DMG from Releases, drag to Applications, run `xattr -dr com.apple.quarantine /Applications/PulseView.app` once.
Saleae Logic16 firmware is not redistributed: run `sh install-logic16-firmware.sh` to download Saleae Logic 1.2.10 from Saleae and extract it locally.
Build it yourself with `sh scripts/build.sh`. GPLv3+ (see `COPYING`).
