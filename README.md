# Puhe

Push-to-talk speech transcription for macOS. Hold the **Fn key**, speak, and the transcribed text is copied to your clipboard.

Puhe runs entirely on-device using an ONNX-based speech recognition model — no cloud services, no API keys, no data leaves your Mac.

## How It Works

1. Puhe lives in your menu bar
2. Hold **Fn** to record
3. Release to transcribe
4. Text is copied to clipboard (optionally auto-pasted into the active app)

## Requirements

- macOS 14.0+
- Microphone permission
- ~700 MB disk space for the speech model (downloaded on first run)
- Python 3.12+ (dev builds use system Python; production builds bundle their own)

## Build

```bash
# Dev build
./build.sh
open build/Puhe.app

# Production build (bundles Python runtime)
./scripts/download-python.sh   # first time only
./build.sh --production
open dist/Puhe.app

# Full release (production + notarize + DMG)
./build.sh --release
```

## First Run

On first launch, Puhe will open a setup window that:

1. Creates a Python virtual environment
2. Installs the speech recognition dependencies
3. Downloads the model (~700 MB)

This only happens once. Subsequent launches start in a few seconds.

## Settings

Access settings from the menu bar icon:

- **Auto-paste** — automatically paste transcribed text into the active app (requires Accessibility permission)

## Tech Stack

- **Swift / SwiftUI** — macOS app built with Swift Package Manager
- **onnx-asr** — ONNX-based speech recognition (nemo-parakeet-tdt-0.6b, int8 quantized)
- **AVAudioEngine** — Audio capture at 16kHz mono PCM
- **Lottie** — Recording animation

## License

All rights reserved.
