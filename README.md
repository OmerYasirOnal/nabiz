<p align="center"><img src="docs/images/icon.png" width="128" alt="Nabız icon"></p>

<h1 align="center">Nabız</h1>
<p align="center"><b>A free, open-source CPU, memory, GPU and network monitor for the macOS menu bar.</b><br>
Live graphs, two compact menu bar items, no data collection.</p>

<p align="center">
<a href="https://omeryasironal.github.io/nabiz/">Website</a> ·
<a href="README.tr.md">Türkçe</a> ·
<a href="docs/privacy.html">Privacy</a> ·
<a href="LICENSE">MIT License</a>
</p>

<p align="center"><img src="docs/images/en/hero.jpg" alt="Nabız system and network panels opened from the macOS menu bar"></p>

## Features

- **A plain answer first:** the panel opens with "Your Mac is doing fine", or what is wrong and what you can do about it. Processor, memory, graphics, heat, storage and the busiest apps follow, one easy line each.
- **Network panel:** download and upload on one graph, with traffic today, over the last 7 days and this month.
- **Optional history:** per-minute summaries kept for 14 days on your Mac, showing when it was under strain, why, and which apps were running.
- **Yours to arrange:** choose what the menu bar and the panel show, and a light, dark or automatic look. Technical values wait under Details.
- **Private:** fully sandboxed, no accounts, ads, analytics or network requests.
- **Native and light:** Swift and AppKit, no dependencies. Turkish and English interface.

| System | Network | History | Settings |
| --- | --- | --- | --- |
| <img src="docs/images/en/01.jpg" alt="Nabız system panel"> | <img src="docs/images/en/02.jpg" alt="Nabız network panel"> | <img src="docs/images/en/04.jpg" alt="Nabız history window"> | <img src="docs/images/en/05.jpg" alt="Nabız settings"> |

## Install

### Mac App Store

[**Download Nabız from the Mac App Store**](https://apps.apple.com/app/id6834947762). It is free and runs on macOS 13 Ventura or later, on Apple silicon and Intel.

### Build from source

The source build also reads CPU temperature and fan speed (see [Two flavors](#two-flavors)).

**Requirements:** macOS 13 Ventura or later (Apple silicon or Intel), Xcode command line tools and a code signing identity. Sandboxed apps need a stable signing identity, so ad-hoc signing is refused.

```bash
git clone https://github.com/OmerYasirOnal/nabiz.git
cd nabiz/app
NABIZ_SIGN_IDENTITY="Apple Development: Your Name (TEAMID)" ./build.zsh
open build/Nabiz.app
```

`security find-identity -v -p codesigning` lists the identities on your Mac. If you have exactly one *Developer ID Application* identity, `./build.zsh` picks it automatically.

### Two flavors

| | Built from source | Mac App Store |
| --- | --- | --- |
| CPU temperature and fan speed | Yes (temporary IOKit exception for the SMC) | No, shows macOS thermal state |
| Heat in history | High fan time | Thermal pressure time |
| Architectures | Apple silicon | Universal |

The App Store build is made with `NABIZ_APPSTORE=1 NABIZ_PROFILE=… ./build.zsh`.

## How it works

Nabız reads system statistics through public APIs only: `host_statistics`, `sysctl` process info, IOKit registry properties (GPU), `ProcessInfo.thermalState` and interface counters. Network totals and the optional history are stored in a small SQLite file inside the app's sandbox container. Nothing leaves your Mac.

| File | Role |
| --- | --- |
| `app/main.swift` | Sampling loop, status items, popovers |
| `app/MenuMeter.swift` | Menu bar item drawing |
| `app/Panels.swift` | System and network panels, shared UI |
| `app/Health.swift` | Turns measurements into the plain-language answer |
| `app/Theme.swift` | Light and dark colors, shared controls |
| `app/Welcome.swift` | First-run welcome |
| `app/History.swift` | History window |
| `app/Settings.swift` | Preferences, language helper `L(tr, en)` |
| `app/Ledger.swift` | Local SQLite storage |
| `app/Review.swift` | App Store rating prompt timing (App Store build only, system dialog) |
| `app/Metrics.c` | Low-level host, process and SMC reads |
| `app/check.zsh` | Signature, sandbox and live metric checks |

Run the self tests with `build/Nabiz.app/Contents/MacOS/Nabiz --self-test` or the full check with `./check.zsh`.

## Branches and releases

| Branch | What it is | What GitHub Actions does |
| --- | --- | --- |
| `develop` | Development. Pull requests go here. | Builds and self-tests every push and pull request, and uploads a **Nabız Dev** app for each push. |
| `main` | Production. Also serves the website from `docs/`. | A `vX.Y` tag on it makes a signed, notarized draft release (universal zip and SHA-256) after manual approval. |

**Nabız Dev** has its own name, bundle identifier and data, so it runs next to your installed Nabız (`NABIZ_DEV=1 ./build.zsh`). The copy from Actions is ad-hoc signed and not notarized: macOS asks you to allow it under System Settings → Privacy & Security, and may ask again after a new build. See [CHANGELOG.md](CHANGELOG.md) and [CONTRIBUTING.md](CONTRIBUTING.md).

## Contributing

Issues and pull requests are welcome. Please keep the app dependency-free, sandboxed and private: no network access, no telemetry.

## License

MIT © 2026 Ömer Yasir Önal
