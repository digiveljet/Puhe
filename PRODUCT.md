# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos

Native macOS menu bar app (SwiftUI + AppKit, macOS 14+). Not one of impeccable's listed platform values; Apple's Human Interface Guidelines for macOS apply.

## Users

Mac power users: developers, writers and makers who type all day and want to dictate into whatever app they are in, keyboard-first, without leaving the flow. They are comfortable with menu bar utilities and system permissions, and judge tools by speed and polish (the kind of people who use Linear).

## Product Purpose

Hold a key, speak, and the words land in the app you are using. Puhu turns speech into text on the Mac itself and either pastes it or copies it to the clipboard. Success is dictation that feels instant and invisible: one key, no window switching, no cleanup.

## Positioning

Private, free and open. Speech recognition runs entirely on the user's Mac: no account, no cloud, no audio leaves the computer, and the source is MIT-licensed on GitHub. Apple Dictation, Superwhisper and Wispr Flow can't all claim that combination. Speed and the 25 auto-detected languages support the headline but are not it.

## Operating Context

- Lives in the menu bar (no Dock icon); used dozens of times a day in other apps: editors, chat, email, issue trackers.
- Triggered by holding a modifier key (Fn by default; Right Option, Right Command or Right Control selectable), or toggle mode. Esc cancels.
- While recording, an overlay floats above the Dock over whatever app is in front; it must never take focus or cover the text being typed into.
- Windows: a one-time onboarding (microphone, Accessibility, ~630 MB model download, try-it) and a settings window. Both are visited rarely; the overlay and the menu are seen constantly.

## Capabilities and Constraints

- Model: Moondream Parakeet Ultra (CC-BY-4.0), a retrained NVIDIA Parakeet TDT 0.6B v3, as Core ML, run in-process by FluidAudio on the Neural Engine. No Python. Parakeet is the only model (decided 2026-12-20: no other models, no Python ML).
- 25 European languages, detected automatically.
- Personal dictionary: words the model listens for and spells the user's way, with optional replacements. Inflected Finnish forms ("arkistoon") are recognised but keep the model's capitalisation.
- Filler words ("um", "öö") and repeated phrases are removed by rules, on by default. No AI rewriting: Apple's on-device model doesn't support Finnish (checked 2026-12-26).
- Live text in the overlay while speaking. It is never typed into the active app before the recording ends: the model still revises its last words.
- A pause of about three seconds after a finished sentence starts a new paragraph, on by default.
- Can pause the playing music or video while recording, off by default. Only media players macOS knows about; calls and games are left alone.
- Requires microphone and Accessibility permissions (Accessibility is needed for the global hotkey and for pasting).
- History of the last 50 transcriptions is kept locally; recordings are deleted after transcription.
- Released as a signed, notarized DMG on GitHub; installed copies update themselves with Sparkle.

## Brand Commitments

- Name: Puhu (Finnish for "speak", as in telling someone to). It was Puhe ("speech") up to 2026.12.8; the user wants no trace of the old name that people can see.
- The user has made Linear.app's visual style binding for the app's windows and overlay, always in dark appearance.
- The recording orb is a glowing sphere of particles in the app icon's colours (cyan, blue, violet, magenta, coral) over flowing plasma, with a dark core, no white centre; the user wants it mysterious. The recording timer must be visible next to it.
- App icon: the particle orb itself on a deep indigo tile, rendered from the overlay's drawing code (`./scripts/make-icon.sh`). The menu bar shows a very simple shaded orb. (The earlier gradient speech-bubble artwork is archived in Arkisto.)

## Evidence on Hand

- Real product copy in README.md and FEATURES.md.
- No testimonials, user counts, benchmarks or press exist; none may be invented. Measured on an M5 Pro (internal, not a published benchmark): native engine transcribes a 5–8 s clip in ~0.06 s; app uses ~300 MB with the model loaded. On 40 FLEURS Finnish clips Parakeet scored 14.4% WER (Whisper large-v3 turbo 7.8%, Finnish-NLP fine-tune 6.5%), a known trade-off of staying Parakeet-only. Parakeet Ultra (2026-12-28, 100 FLEURS Finnish and 60 English clips, own scorer, so not comparable with the line before): Finnish 15.3% to 10.1% WER, English 4.8% to 4.9%, same speed.

## Product Principles

1. Out of the way: the overlay informs without taking focus, covering text or demanding a click.
2. Trust is visible: say plainly what stays on the device and what each permission is for.
3. Keyboard first: every action has a key; the mouse is optional.
4. Fast to feel, not just fast to run: feedback appears instantly and motion is short and calm.
5. Honest states: never show success for nothing (empty audio, missing permission, stopped engine).

## Accessibility & Inclusion

Respect Reduce Motion (the orb and transitions calm down) and Increase Contrast; every state readable by VoiceOver; text contrast at least WCAG AA on the dark surfaces.
