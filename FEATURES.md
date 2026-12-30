# Puhe features

Puhe turns your speech into text on your Mac. Hold a key, talk, let go, and the text is ready.

## Getting started

- Install with Homebrew (`brew install --cask digiveljet/tap/puhe`) or by dragging Puhe to Applications.
- A welcome screen walks you through four steps: allow the microphone, allow Accessibility (called System & App Protection Override on macOS 27.3 and later), download the speech model (about 630 MB, once) and try your first dictation. Each step ticks off as you finish it.
- You can cancel the model download and pick it up later.
- If setup fails, Puhe says what went wrong in plain words, with the full details one click away to copy into a bug report.
- Puhe lives in the menu bar and has no Dock icon. The menu bar shows a tiny particle orb that glows brighter while you record.

## Dictating

- Hold **Fn** to record and let go to transcribe.
- Or switch to toggle mode: press the key once to start and again to stop.
- Prefer another key? Choose Fn, Right Option, Right Command or Right Control.
- Press **Esc** to cancel a recording or a transcription.
- Using the key together with another key, like Fn + arrow or Right ⌘ + C, doesn't start a recording.
- If the Globe key also opens emoji or dictation, Settings shows how to turn that off.
- Optional soft sounds when recording starts and stops (off by default).
- Puhe can pause the music or video that's playing while you dictate and continue it when you stop (off by default). It never starts something that wasn't playing. Calls and game sounds are left alone. (next version)
- Choose which microphone to use, or follow the system default.
- Very short taps are ignored, so a stray key press doesn't start a transcription.
- A glowing orb of drifting particles rises above the Dock while you speak. It breathes calmly with your voice, with a timer under it, so you know Puhe hears you without it pulling your attention.
- Behind the particles, electric plasma in blue, violet and magenta curls and flares, and flows faster while you speak.
- The orb appears the moment you press the key. The red light and the timer start when Puhe is really listening, which is a blink later, or up to a second with a wireless headset.
- Your words appear next to the timer while you speak. The last word or two can still change; the finished text is made from the whole recording when you let go.
- When it's done, the orb fades and the start of your text appears, with whether it was copied or pasted.
- The orb never covers what you're typing into and ignores mouse clicks. It holds still with Reduce Motion.
- Puhe recognises 25 European languages, including English and Finnish, and detects the language automatically.

## Cleaner text

- Puhe leaves out hesitation sounds like "um", "uh", "öö" and "ääh", and fixes the commas and capital letters around them.
- A phrase you start twice in a row is written once: "I don't I don't know" becomes "I don't know".
- Words that can mean something stay: "oh", "hmm", "like", "niinku". So does "um" in languages where it's a real word, like German and Portuguese.
- It's instant, works offline and never rewrites your sentences. Turn it off in Settings if you want every sound written down.
- Finish a sentence and pause for about three seconds, and the next one starts a new paragraph. Pauses in the middle of a sentence change nothing. This has its own switch in Settings; turn it off if you paste into an older command line, where a line break acts as Enter.

## Your own words

- Add names, brands and jargon to your dictionary in Settings, and Puhe listens for them and spells them your way, capital letters included.
- If a word still comes out as something else, tell Puhe what to replace: "Supabase" instead of "superbase".
- Works for shortcuts too: say "my work email" and get the address.
- Ordinary words keep their capital at the start of a sentence, and short acronyms like IT never change the word "it".
- Works in every language Puhe understands. Only whole words are changed, so longer words that contain yours stay as they are.
- Your dictionary stays on your Mac.

## Getting the text out

- The text is pasted straight into the app you're using (needs Accessibility permission, called System & App Protection Override on macOS 27.3 and later). Until now this was off unless you turned it on. (next version)
- Prefer the clipboard? Choose it in Settings, and the text is only copied.
- Press left **Shift** while you hold the dictation key to do the opposite just this once: copy instead of paste (next version), or paste when you normally copy. The overlay shows "Copy" or "Paste" so you know, or "Can't paste" if macOS hasn't given Puhe permission. In toggle mode, hold Shift as you press the key to start or stop.
- Pasting puts back whatever you had copied before, so dictating never wipes your clipboard.
- The menu bar menu lists your last 10 transcriptions. Click one to copy it again.
- History is kept on your Mac between launches (up to 50 items) and can be cleared from the menu.
- The menu shows whether Puhe is ready and how to start dictating.

## Settings

- A calm, dark settings window in the style of modern pro apps: shortcut, mode, sounds, dictionary, microphone, where text goes, filler words and paragraphs, permissions and Open at Login, with live engine status.
- Permission status updates live, with a button to fix anything that's missing.
- See which speech model Puhe uses, how much space it takes and which version of the speech engine runs it. Remove the model to free the space, or download it again if something seems wrong with it: you can keep dictating until the new copy is ready.
- Without a speech model, Settings says so at the top, with a button to download it. A cancelled download picks up where it stopped.
- Open Puhe at login.

## Accuracy

- A new speech model, Parakeet Ultra: in our test with 100 Finnish recordings it got a third fewer words wrong than the model before it. English is as good as it was.
- If you already use Puhe, the new model (about 630 MB) downloads in the background after you update, and you can keep dictating meanwhile. The menu and Settings show how far it is. It pauses while you're offline, on a phone hotspot or in Low Data Mode, and the old model is deleted afterwards. If the new model can't run on your Mac, Puhe keeps the old one and tells you in Settings.

## Speed

- Speech recognition runs on your Mac's Neural Engine: a sentence is ready in well under a tenth of a second.
- Puhe uses a fraction of the memory it used to (about 300 MB instead of about 2 GB).
- No Python or other runtime to install.

## Reliability

- If the speech engine stops, Puhe restarts it and tells you.
- If the microphone is blocked, Puhe tells you instead of transcribing silence.
- Settings show whether the engine is ready, how much memory it uses, and a Restart button if it failed.

## Updates

- Puhe checks GitHub for a new version once a day, after asking you once whether it may.
- When there's a new version, Puhe downloads it, checks its signature, installs it and restarts itself, all with one click.
- A check that finds an update while you're working doesn't pop up a window: "Install Update…" appears in the menu bar menu instead.
- "Check for Updates…" in the menu bar menu, and a switch in Settings to turn automatic checks off.

## Privacy

- All speech recognition runs on your Mac. Audio never leaves your computer.
- Recordings are deleted as soon as they are transcribed. Only the text is kept, in your history, until you clear it.
- No account, no tracking, no analytics. An update check sends only Puhe's version number.

## Open source

- Free under the MIT License. Source code on GitHub.
