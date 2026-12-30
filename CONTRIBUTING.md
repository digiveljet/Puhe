# Contributing to Puhu

Thanks for helping out. Bug reports, fixes and ideas are all welcome. Please follow the [code of conduct](CODE_OF_CONDUCT.md).

## Getting started

1. macOS 14 or later and Xcode 26 or later (Swift 6.2; the package uses tools version 6.2).
2. `./build.sh && open build/Puhu.app`
3. The first launch walks you through setup and downloads the speech model (~630 MB).

Useful flags: `./build.sh --onboarding` shows the welcome screen on every launch, `./build.sh --clean-user` simulates a brand-new user, `./build.sh --clean-models` re-tests the model download.

## How the code is laid out

See [Project layout](README.md#project-layout) in the README. The recording state machine lives in `Sources/Puhu/Models/AppState.swift`, and the hotkey logic in `Models/Hotkey.swift` is unit-tested.

## Pull requests

- Keep each pull request to one change, and explain why in the description.
- Run `swift build` and `swift test` before you open it.
- If you change what the app does, update `FEATURES.md`.
- If you change the speech model or where it is stored, add a case to `SpeechModel` and make it `current`, so existing installs move to it in the background.

## Reporting bugs

Open an issue with your macOS version, Mac model, what you did and what happened. To see engine logs, quit Puhu and run `/Applications/Puhu.app/Contents/MacOS/Puhu` from Terminal.
