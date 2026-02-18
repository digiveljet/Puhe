# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What is Puhe

Puhe is a macOS menu bar app for push-to-talk speech transcription. The user holds the Fn key, speaks, and the transcribed text is copied to the clipboard (optionally auto-pasted). It uses a Python-based ONNX ASR engine (nemo-parakeet-tdt-0.6b) that runs as a long-lived subprocess communicating via JSON over stdin/stdout.

## Build & Run

```bash
# Dev build (fast, no bundled Python — uses system/Homebrew Python)
./build.sh

# Run the app
open build/Puhe.app

# Production build (bundles Python runtime, requires ./scripts/download-python.sh first)
./build.sh --production

# Full release (production + notarize + DMG)
./build.sh --release

# Clean cached models (test model download flow)
./build.sh --clean-models

# Clean all user data (simulate first-run)
./build.sh --clean-user
```

The build uses Swift Package Manager (`swift build`), then assembles a .app bundle manually (not Xcode). The `build/` directory contains dev builds; `dist/` contains production builds.

## Architecture

**Swift side** (SPM executable target, macOS 14+):
- `PuheApp.swift` — App entry point. Menu bar extra with settings window. `AppDelegate` installs global Fn key monitors (NSEvent flag monitors) and manages the recording overlay panel.
- `AppState` — Singleton (`AppState.shared`) that owns all app state: setup status, recording state machine, transcription history, user preferences. Uses `@Published` properties with `ObservableObject`.
- `TranscriptionService` — Singleton that manages the Python subprocess lifecycle. Sends JSON commands over stdin, reads JSON responses from stdout via `readabilityHandler`. Uses `CheckedContinuation` for async request/response.
- `AudioRecorderService` — Records via `AVAudioEngine`, converts to 16kHz mono 16-bit PCM WAV for the transcription model.
- `SetupService` — First-run setup: creates Python venv, installs `onnx-asr[cpu,hub]` + `soundfile`, downloads the model (~700MB). Tracks progress via `SetupPhase` enum.
- `RecordingOverlayPanel` — Borderless floating `NSPanel` shown in bottom-right corner during recording/transcription states.

**Python side** (`PythonScripts/transcription_server.py`):
- Long-running JSON-over-stdio server. Loads the ONNX model on startup, emits `{"status": "ready"}`, then processes `transcribe` commands.
- Model: `nemo-parakeet-tdt-0.6b-v3` with int8 quantization via `onnx_asr`.

**Recording state machine**: `idle` → `recording` → `transcribing` → `result` → (auto-hide after 2s) → `idle`

## Key Paths

- User data: `~/Library/Application Support/Puhe/` (venv, models)
- Model cache: `~/Library/Application Support/Puhe/models/` (via `HF_HOME` env var)
- Setup version marker: `venv/.puhe-setup-version` — bump `AppState.setupVersion` when Python deps change

## Dependencies

- **Lottie** (SPM) — Recording animation (`orb.json` in Resources)
- **onnx-asr** (Python, pip) — Speech recognition engine
- **soundfile** (Python, pip) — Audio file info

## Entitlements

Audio input, network client (model download), unsigned executable memory + disable library validation (required for Python runtime).
