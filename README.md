<div align="center">

<img src="docs/images/icon.png" width="128" height="128" alt="Puhe app icon: a glowing sphere of particles">

# Puhe

**Hold a key, speak, and your words appear wherever you're typing.**

Free, open-source dictation for the Mac menu bar.<br>
Speech recognition runs entirely on your Mac: no account, no cloud, no audio leaves your computer.

**[Try it on the website](https://puhe.kivivuori.fi)** · [Download](https://github.com/digiveljet/Puhe/releases/latest)

[![Build](https://github.com/digiveljet/Puhe/actions/workflows/build.yml/badge.svg)](https://github.com/digiveljet/Puhe/actions/workflows/build.yml) [![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE) ![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple) ![Swift 6.2](https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white)

<br>

<img src="docs/images/overlay.png" width="420" alt="The recording overlay: a glowing particle orb above a dark chip that shows a 0:08 timer and an esc key">

<sub><i>Puhe</i> is Finnish for "speech".</sub>

</div>

---

## Why Puhe

- **Private by design**  
  The speech model runs on your Mac. Puhe only goes online to download the model and, if you allow it, to check for updates.
- **Instant**  
  A sentence is ready in well under a tenth of a second on Apple silicon, on the Neural Engine.
- **Text you don't have to fix**  
  "Um", "uh" and false starts are left out, a pause starts a new paragraph, and your own dictionary spells names and jargon your way.
- **See it as you speak**  
  Your words appear above the Dock while you talk, so you know Puhe understood you.
- **25 languages, detected automatically**  
  English, Finnish, Swedish, German, French, Spanish, Italian, Dutch, Polish, Portuguese, Ukrainian, Russian and 13 more European languages. No language switch.
- **Works in every app**  
  Text is pasted straight into the app you're using, or copied to the clipboard. Your previous clipboard comes back after pasting.
- **Light**  
  About 300 MB of memory with the model loaded. No Python, no runtime to install.
- **Free and open**  
  MIT-licensed. No subscription, no tracking, no analytics.

## Install

With [Homebrew](https://brew.sh):

```bash
brew install --cask digiveljet/tap/puhe
```

Or by hand:

1. Download the latest `Puhe-<version>.dmg` from [Releases](https://github.com/digiveljet/Puhe/releases) and drag Puhe to Applications.
2. Open Puhe. A short welcome screen asks for **microphone** and **Accessibility** access (**System & App Protection Override** on macOS 27.3 and later) and downloads the speech model (about 630 MB, once).
3. Hold **Fn** and speak. Let go, and the text is pasted or copied.

Requires a Mac with Apple silicon (M1 or later) and macOS 14 or later.

## Using Puhe

| Action | How |
|---|---|
| Dictate | Hold **Fn**, speak, let go |
| Toggle mode | Press the key once to start, again to stop (Settings → Mode) |
| Cancel | **Esc** while recording or transcribing |
| Another key | Right Option, Right Command or Right Control (Settings → Shortcut) |
| Copy instead of paste, just this once | Press left **Shift** while holding the key |
| New paragraph | Finish a sentence and pause for about three seconds |
| Teach it a word | Settings → Dictionary → Add Word |
| Copy an earlier result | Menu bar icon → pick one of your last 10 transcriptions |

A key chord such as Fn + ← or Right ⌘ + C never starts a recording, and very short taps are ignored.

> [!TIP]
> If Fn also opens the emoji picker or Apple Dictation, set **System Settings → Keyboard → Press Globe key to** "Do Nothing". Puhe's Settings window links you there.

See [FEATURES.md](FEATURES.md) for everything Puhe does.

## Privacy

- Audio is recorded to a temporary file and deleted as soon as it is transcribed.
- Only the text is kept: your last 50 transcriptions, on your Mac, until you clear them from the menu. Your dictionary stays on your Mac too.
- Microphone access is for hearing you. Accessibility access is for noticing the key in other apps and pasting for you. Nothing else.
- Network access is used for two things only: downloading the model, and checking GitHub for a new version once a day if you allow it. An update check sends only Puhe's version number (and, like any web request, your IP address reaches GitHub), never audio or text.

The model and your history live in `~/Library/Application Support/Puhe/`; preferences are in `com.digiveljet.puhe`. To remove Puhe completely, delete the app, that folder and `defaults delete com.digiveljet.puhe`.

## How it works

```mermaid
flowchart LR
    K["Hold Fn"] --> R["AVAudioEngine<br>16 kHz mono WAV"]
    R --> T["FluidAudio<br>Parakeet Ultra<br>Core ML · Neural Engine"]
    T --> C2["Paragraphs, filler words,<br>your dictionary"]
    C2 --> O{"Output"}
    O -->|auto-paste| P["Active app"]
    O -->|copy| C["Clipboard"]
    C2 --> H["Local history"]
```

Puhe is a Swift/SwiftUI menu bar app. Speech recognition runs in-process with [FluidAudio](https://github.com/FluidInference/FluidAudio), which runs Moondream's Parakeet Ultra, a retrained version of NVIDIA's Parakeet TDT 0.6B v3, as Core ML on the Apple Neural Engine. There is no server and no helper process.

## Build from source

You need macOS 14+ and **Xcode 26** or later (Swift 6.2). Nothing else.

```bash
git clone https://github.com/digiveljet/Puhe.git
cd Puhe
./build.sh && open build/Puhe.app
```

| Command | What it does |
|---|---|
| `./build.sh` | Dev build (debug, ad-hoc signed) into `build/` |
| `./build.sh --onboarding` | Dev build that shows the welcome screen on every launch |
| `./build.sh --clean-user` | Delete the downloaded model to test first run |
| `./build.sh --production` | Release build into `dist/`, signed with your Developer ID if you have one |
| `./build.sh --release` | Production build, notarized, packed into a DMG (needs a Developer ID) |
| `swift test` | Unit tests |

> [!IMPORTANT]
> macOS ties Accessibility permission to the app's signature. An ad-hoc dev build gets a new signature on each build, so you may need to remove Puhe from **System Settings → Privacy & Security → Accessibility** (**System & App Protection Override** on macOS 27.3 and later) and allow it again after rebuilding.

### Project layout

```
Puhe/
├── Sources/Puhe/
│   ├── PuheApp.swift           App entry, menu bar, global key monitors
│   ├── Models/                 App state, recording state machine, hotkey logic
│   ├── Services/               Audio capture, speech engine, setup, overlay window
│   ├── Views/                  SwiftUI: onboarding, settings, particle orb, theme
│   └── Assets.xcassets/        App icon
├── Tests/PuheTests/            Unit tests (hotkey state machine)
├── Resources/                  Info.plist, entitlements, 1024 px icon
├── scripts/                    App icon renderer
├── docs/images/                README images
└── build.sh                    Builds the .app bundle, signs, notarizes, packs the DMG
```

The app is built with Swift Package Manager; `build.sh` assembles the `.app` bundle by hand, so there is no Xcode project.

## Contributing

Bug reports, fixes and ideas are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) to get started, and [SECURITY.md](SECURITY.md) to report a security or privacy problem.

## Credits and licences

- Puhe is released under the [MIT License](LICENSE). © 2026 Digiveljet Oy.
- Speech model: [Moondream Parakeet Ultra](https://huggingface.co/moondream/parakeet-ultra) (CC-BY-4.0), based on [NVIDIA Parakeet TDT 0.6B v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) (CC-BY-4.0), via FluidInference's [Core ML conversion](https://huggingface.co/FluidInference/parakeet-ultra-coreml).
- [FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache-2.0) runs the model.
- [Sparkle](https://sparkle-project.org) (MIT) installs updates.
