# AGENTS.md

Guidance for coding agents working in this repository.

## What is Puhu

Puhu is a macOS menu bar app for push-to-talk speech transcription. The user holds the Fn key, speaks, and the transcribed text is pasted into the active app (or only copied: UserDefaults key `autoPasteEnabled`, on by default). Speech recognition runs in-process with FluidAudio: Parakeet Ultra (a retrained Parakeet TDT 0.6B v3) as Core ML on the Apple Neural Engine. No Python.

## Build & Run

```bash
# Dev build
./build.sh

# Run the app
open build/Puhu.app

# Production build (release configuration, signed)
./build.sh --production

# Full release (production + notarize + DMG)
./build.sh --release

# Delete the downloaded model (test the download / first run; --clean-user does the same)
./build.sh --clean-models

# Dev build that shows onboarding on every launch (keeps the model)
./build.sh --onboarding

# Unit tests (hotkey state machine, live audio buffer, dictionary, filler words, paragraphs, setup error headlines, media pausing, taking over the old name's data)
swift test
```

The build uses Swift Package Manager (`swift build`), then assembles a .app bundle manually (not Xcode). Dev builds are signed with the Developer ID when it is in the keychain: macOS ties the paste and microphone permissions to the signature, and an ad-hoc build loses them on every rebuild. The `build/` directory contains dev builds; `dist/` contains production builds.

## Architecture

**Swift side** (SPM executable target, macOS 14+):
- `PuhuApp.swift` — App entry point. Menu bar extra (status, recent history) and settings window. `AppDelegate` installs global + local `flagsChanged`/`keyDown` monitors and feeds them to `HotkeyTracker` (`Models/Hotkey.swift`, pure and unit-tested). Global key monitors need Accessibility trust, so they are reinstalled when trust is granted. Permissions are polled every 1.5 s.
- `Views/OnboardingView.swift` — first-run steps (mic, Accessibility, model download, try it); `onboardingComplete` in UserDefaults. `Views/ContentView.swift` — routing plus the grouped `SettingsView`.
- `AppState` — Singleton (`AppState.shared`) that owns all app state: setup status, recording state machine, transcription history, user preferences. Uses `@Published` properties with `ObservableObject`.
- `UpdaterService` — Sparkle 2 (`SPUStandardUpdaterController`). Feed: `SUFeedURL` = `releases/latest/download/appcast.xml` on GitHub, so each release must carry `appcast.xml`. Scheduled checks that find an update while the app isn't in focus don't open a window; they set `pendingVersion`, which adds "Install Update…" to the menu bar menu.
- `TranscriptionService` — Singleton around FluidAudio's `AsrManager` (an actor): `downloadModel(progress:)`, `start()` (load; first load compiles for the Neural Engine), `transcribe(audioPath:dictionary:removeFillers:splitParagraphs:)`. Text passes through `Paragraphs` → `FillerWords` → dictionary, then paragraphs are joined with a blank line, `shutdown()`. `Models/SpeechModel.swift` lists the shipped models and where they live.
- `Models/DictionaryEntry.swift` — the user's dictionary (UserDefaults key `dictionary`, edited in Settings). Used twice per transcription: `words` biases FluidAudio's decoder (`setCustomVocabulary`: no extra model, any language), then `apply(to:)` replaces the "instead of" text and restores exact case. Pure and unit-tested.
- Live text — while recording, `AppState.startLiveText()` runs `TranscriptionService.liveText` about twice a second on `RecentAudio` (the last 12 s, one model pass, about 50 ms) and shows it in the overlay. The pasted text always comes from the full recording; the live task is awaited first so the two never overlap. FluidAudio's `BatchWindowReuseContext` would not help: a dictionary disables it.
- `Models/Paragraphs.swift` — starts a paragraph when a finished sentence is followed by `pause` (2.5 s) of silence (UserDefaults key `splitParagraphs`, on by default). Silence is measured from the last token with a letter or digit: the model times the full stop just before the next word, so gaps between word timings read as zero.
- `Models/FillerWords.swift` — drops hesitation sounds and repeated phrases with regexes, before the dictionary runs (UserDefaults key `removeFillers`, on by default). Language-dependent rules use `NLLanguageRecognizer`: "um" is a word in German, Portuguese, Croatian, Slovak, Czech and Slovenian; "öö" is a word in Estonian, which macOS reports as Finnish, so it is removed only when the Mac's languages include Finnish or Finland. Test inputs are real model output; add new ones the same way.
- `AudioRecorderService` — Records via `AVAudioEngine`, converts to 16kHz mono 16-bit PCM WAV for the transcription model. Everything slow runs on its own queue, and a connected but silent microphone is kept ready (50 ms to start instead of 110–170), only for built-in and USB inputs. The overlay doesn't wait for it, but its red light, timer and sound do (`recordingStartTime` is set when the microphone is on).
- `MediaPauser` — pauses the playing music or video while recording (UserDefaults key `pauseMedia`, off by default). `AppState.show()` ends the pause, so every way out of `recording` does. It uses the private MediaRemote framework through `/usr/bin/osascript`, because since macOS 15.4 only Apple's own programs may read what is playing. An open audio stream (Core Audio's `IsRunningOutput`) doesn't mean playing: some players keep it open while paused. Muting the output isn't an alternative: many USB interfaces have no mute.
- `AudioMeter` — the voice level for the orb, 47 times a second. Never put anything that changes this often in `AppState`: every view that watches it redraws, the hidden Settings window included, and the main thread falls behind. For the same reason view bodies must not ask the system for things (`SMAppService`, disk).
- Timings: `log show --last 5m --info --predicate 'subsystem == "com.digiveljet.puhu"'` shows "Microphone on after … ms" and "Text … ms after letting go". In zsh use `/usr/bin/log`.
- `Views/SpeechModelSection.swift` — Settings section with the model's name, size, engine version, Remove and Download Again. Downloads from here and from the welcome screen both go through `AppState.downloadModel()`, so only one runs at a time. A download lands in `engine/.download/` and replaces the installed model only when complete. `SpeechModel.engineVersion` must match the pinned FluidAudio (a test checks it).
- `FormerName` — takes over the settings, model and history of Puhe, the app's name up to 2026.12.8 (bundle ID `com.digiveljet.puhe`), after quitting it, and puts the old app in the Trash. Open at Login can't be carried over: macOS keeps it per bundle ID. Must run before `AppState.shared` exists, and never from the tests. Those old installs can't update by themselves: the appcast marks the update as informational for builds before 10, so they get a link.
- `SetupService` — One download run: downloads the model with progress (cancellable), writes the setup marker, starts the engine. `AppState.markSetupComplete()` also deletes the old Python engine's `venv/` and `models/` folders.
- `RecordingOverlayPanel` + `RecordingOverlayView` — Click-through dark-appearance `NSPanel` above the Dock on the screen with the mouse: the `ParticleOrb` (`Views/ParticleOrb.swift`: abstract Canvas particle cloud in the icon's colours; reacts to `audioLevel` (loudness) and `audioBrightness` (high-band share, from `AudioRecorderService.features(of:)`); animates only while recording/transcribing) and a chip under it with timer, live text and esc, then transcribing, result snippet or error (wraps to two lines). Appears after 50 ms so stray taps don't flash. Reduce Motion freezes the orb. After hiding, the lingering content is cleared so no animation keeps running.
- `Views/Theme.swift` — the Linear-style dark design system: colours, `Panel`, `SettingRow`, `SectionTitle`, `KeyCap`, `PuhuButtonStyle` (`.puhu` / `.puhuPrimary`), `StatusPill`, `WindowGround`. Windows are always dark (`preferredColorScheme(.dark)`, hidden title bar). Design context: `PRODUCT.md`, `DESIGN.md`, `.impeccable/surfaces/`.
- `Views/Brand.swift` — `Color.puhuAccent` and the template menu bar glyph. App icon: `./scripts/make-icon.sh` renders the particle orb (`scripts/make-orb-icon.swift` compiled with `ParticleOrb.swift`) to `Resources/AppIcon-1024.png` and builds every size; rerun it after changing the orb. Menu bar glyph (`Views/Brand.swift`): minimal particle sphere template image; the inner light brightens and particles grow while recording.

**Shift does the opposite**: left Shift while the hotkey is down calls `AppState.swapDestination()`, so that recording is pasted if text is normally copied and copied if it is normally pasted (`willPaste`, read when the transcription is ready). Shift alone doesn't count, because in toggle mode people type capitals elsewhere while recording. Before pasting, the app stays in `transcribing` until Shift, Option and Control are released (⌘V could become ⇧⌘V, and in toggle mode the hotkey itself may still be down; a ⌘V during a new recording would cancel it as a key chord) and copies instead after a second. Without the Accessibility permission the hotkey can still work (seen on macOS 27.3) while pasting can't, so the overlay says "Can't paste" and names the fix.

**Recording state machine**: `idle` → `recording` → `transcribing` → `result` → (auto-hide after 2s) → `idle`. Esc or a key chord calls `cancelRecording()`; a cancelled transcription's result is dropped via `transcriptionGeneration`. No new recording starts while transcribing.

## Key Paths

- User data: `~/Library/Application Support/Puhu/` (`engine/` model, `history.json` — last 50 transcriptions)
- Setup marker: `engine/.puhu-setup-version` holds the `SpeechModel` that is installed and is written last. To change the model, add a case and make it `current`: `AppState.upgradeModel()` moves existing installs in the background while the old model keeps working, then deletes it. Never change an existing raw value.

## Landing page

`site/` is the public page (plain HTML, CSS and JS, no build step; the only outside request is our own Umami visit counter at `imamu.aikoa.app`, which counts only on the real domain and is mentioned in the footer). Preview: `python3 -m http.server -d site`. Its look is described under "Website" in `DESIGN.md`. `demo.js` ports `ParticleOrb.swift` to a canvas; change both together. The fonts are self-hosted, split by alphabet. The key is `site/key.webp`: `Blender -b --factory-startup -P scripts/make-key.py -- key.png`, cropped to its edges, then `cwebp -q 90`; its size is also the `aspect-ratio` of `.key`. Download buttons link to `releases/latest`, so a release needs no change here. Cloudflare caches the JS and images for a few hours, so purge it after changing them. Never put the product's microphone or real dictation on the page: the demo is scripted and says so.

It is hosted at `https://puhu.kivivuori.fi` from a clone of this repo on the home M1 Mac, behind Cloudflare. **On that Mac, this repo is only for hosting:** serve the `site/` folder and nothing else (never the repo root, which holds `.git`), update with `git pull`, and don't build the app, edit files or commit there.

## Docs

- `FEATURES.md` — every user-facing feature; update it in the same branch as any feature change.
- `README.md` (images in `docs/images/`), `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, `LICENSE` (MIT). Issue and PR templates in `.github/`. CI (`.github/workflows/build.yml`) runs `swift build` and `swift test`.

## Dependencies

- **FluidAudio** (SPM, pinned `exact: 0.18.7`; update `SpeechModel.engineVersion` with it, `traits: []` = ASR only) — speech recognition. Needs swift-tools 6.2; the package keeps Swift 5 language mode. SwiftPM's resource bundle is never copied into the .app, so don't use `Bundle.module`; copy assets in `build.sh` and load from `Bundle.main`.

- **Sparkle** (SPM, pinned `exact: 2.11.0`) — updates. `build.sh` copies `Sparkle.framework` into `Contents/Frameworks` (rpath set in `Package.swift`) and, for production, re-signs its XPC services, `Autoupdate`, `Updater.app` and the framework with the Developer ID before the app. Updates are EdDSA-signed with the key in the login keychain under account `puhu` (`generate_keys --account puhe`); its public half is `SUPublicEDKey` in `Info.plist`. Losing that key means existing installs can't update: back it up with `generate_keys --account puhe -x <file>`.

## Releasing

1. On `main`: `./build.sh --release` (bumps the version, signs, notarizes the app and DMG, writes `dist/appcast.xml`).
2. Commit `Resources/Info.plist`, tag `v<version>` (annotated), push `main` and the tag.
3. `gh release create v<version> dist/Puhu-<version>.dmg dist/appcast.xml` — the appcast must be on the latest release or installed apps won't see the update.
4. Update the Homebrew tap (`digiveljet/homebrew-tap`), which only new installs use: `brew bump-cask-pr --write-only --no-audit --version <version> digiveljet/tap/puhu`, then in `$(brew --repo digiveljet/tap)`: `git commit -am "Puhu <version>" && git push`. The official Homebrew list needs 75 stars, 30 forks or 30 watchers (three times that if we submit it ourselves). Never test `brew uninstall --zap` on a Mac in use: it deletes the model, history and settings.

## Entitlements

Audio input and network client (model download, update checks) only. Not sandboxed.
