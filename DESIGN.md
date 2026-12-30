---
name: Puhe
description: Dark, Linear-style macOS dictation utility whose only light is the particle orb.
colors:
  ground: "#08090A"
  panel: "#0F1011"
  raised: "#16171A"
  border: "rgba(255,255,255,0.07)"
  hairline: "rgba(255,255,255,0.05)"
  text: "#F7F8F8"
  text-secondary: "#8A8F98"
  accent: "#6E59FF"
  accent-text: "#A99BFF"
  success: "#4CB782"
  warning: "#F2994A"
  danger: "#EB5757"
typography:
  window-title:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "22px"
    fontWeight: 600
    letterSpacing: "-0.4px"
  header-title:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "17px"
    fontWeight: 600
    letterSpacing: "-0.3px"
  row-title:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "13px"
    fontWeight: 500
  body:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "12px"
    fontWeight: 400
  section-title:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "12px"
    fontWeight: 600
  key:
    fontFamily: "SF Pro, -apple-system, system-ui"
    fontSize: "11px"
    fontWeight: 500
rounded:
  key: "5px"
  control: "6px"
  panel: "10px"
  chip: "17px"
spacing:
  row-x: "14px"
  row-y: "11px"
  section-gap: "22px"
  window-x: "24px"
components:
  button-primary:
    backgroundColor: "{colors.accent}"
    textColor: "#FFFFFF"
    rounded: "{rounded.control}"
    height: "28px"
    padding: "0 12px"
  button-secondary:
    backgroundColor: "rgba(255,255,255,0.05)"
    textColor: "{colors.text}"
    rounded: "{rounded.control}"
    height: "28px"
    padding: "0 12px"
  menu-field:
    backgroundColor: "rgba(255,255,255,0.05)"
    textColor: "{colors.text}"
    rounded: "{rounded.control}"
    height: "28px"
    width: "196px"
  panel:
    backgroundColor: "{colors.panel}"
    rounded: "{rounded.panel}"
  key-cap:
    backgroundColor: "rgba(255,255,255,0.06)"
    textColor: "{colors.text}"
    typography: "{typography.key}"
    rounded: "{rounded.key}"
  overlay-chip:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.text}"
    rounded: "{rounded.chip}"
    height: "34px"
    padding: "8px 14px"
---

# Design System: Puhe

## Overview

**Creative North Star: "The orb is the only light"**

Puhe is a menu bar dictation app for Mac power users, styled after Linear: near-black grounds, hairline-bordered panels, compact controls and quiet secondary text. Everything is dark and still, so the one thing that glows, the particle orb that rises above the Dock while you speak, means exactly one thing: Puhe is listening.

The windows (onboarding and settings) are tools visited rarely, so they are dense, calm and native in behaviour. The overlay is seen dozens of times a day, so it is small, never takes focus, never covers the text you're typing into, and changes state in place rather than popping new things.

**Key Characteristics:**
- Always dark appearance (`preferredColorScheme(.dark)`, hidden title bar, dark-appearance overlay panel).
- One violet accent; green, amber and red only for state.
- Rows: title plus one-line reason on the left, one control on the right.
- Keys are drawn as keycaps wherever the UI names a key.
- Motion is short and settles without bounce; Reduce Motion freezes the orb.

## Colors

Restrained strategy: tinted near-black neutrals plus one violet accent.

- **Ground `#08090A`**: window background, with a faint violet radial light at the top (accent at 16%, 320 pt), the window's echo of the orb.
- **Panel `#0F1011`**: grouped rows and the overlay chip (94% opacity on the overlay).
- **Border white 7% / Hairline white 5%**: panel outlines and row dividers (dividers inset 14 pt from the leading edge).
- **Text `#F7F8F8` / Secondary `#8A8F98`**: secondary text measures about 5.7:1 on the panel.
- **Accent `#6E59FF`**: filled buttons, the current-step mark, the orb's glow. Never used for small text.
- **Accent text `#A99BFF`**: violet on dark when it must be read (links, the result check).
- **Success `#4CB782`, Warning `#F2994A`, Danger `#EB5757`**: status pill dots, "Allowed", warnings, the recording light. Only for state.

## Typography

System SF Pro throughout (the platform workhorse face). Titles tighten tracking (-0.4 at 22 pt, -0.3 at 17 pt). Rows use 13 pt medium for titles and 12 pt regular secondary for explanations; section titles are 12 pt semibold secondary. Numbers that change (timer, download size) use monospaced digits.

## Layout

Single-column windows 520 pt wide with 24 pt side margins. Sections are separated by 22 pt, a section title sits 8 pt above its panel. Rows pad 14 × 11 pt (13 pt in onboarding steps). The overlay panel is 560 × 240 pt, centred above the Dock on the screen with the pointer; the orb and chip sit 4 pt apart, 26 pt above the bottom.

## Elevation & Depth

Flat windows: panels are separated by a 1 px border, not shadows. Only floating things cast shadows: the overlay chip (black 40%, 16 pt blur, 8 pt down) and the app icon in onboarding (violet 35%, 18 pt blur, 6 pt down). The orb draws its own indigo nebula, plasma and per-particle glow; nothing else in the app glows.

## Shapes

Keycaps 5 pt, controls 6 pt, panels 10 pt (content clipped to the radius), overlay chip 17 pt, which reads as a capsule on one line and a soft pill when an error wraps to two.

## Components

- **Panel + SettingRow**: the unit of every window. Hover and selection are not used on rows; controls carry interaction.
- **PuheButtonStyle**: 28 pt compact buttons; secondary is white 5% with a border (9% on hover), primary is accent. One filled button per view: the current step's action, then Done.
- **MenuField**: pop-up choice as a white-5% field of fixed 196 pt width with the native menu behind it; the label uses primary text.
- **PuheTextField**: one-line text field in the MenuField box; the border turns accent text violet while editing, and the placeholder is drawn in secondary text because AppKit's own fails AA.
- **StatusPill**: dot plus short label in a hairline capsule; detail goes in its help tooltip.
- **KeyCap**: names a key (esc, Fn, Right ⌘).
- **Onboarding header**: the live `ParticleOrb` (level 0.2) above the title, the same orb as the overlay.
- **App icon and menu bar**: the icon is the orb rendered on a deep indigo tile (`./scripts/make-icon.sh`); the menu bar glyph is the orb at its most minimal: 46 template-image particles on a tilted sphere (front larger and solid, back smaller and fainter) around a faint inner light that brightens while recording.
- **StepMark**: onboarding status: empty ring, accent ring with a dot for the current step, filled accent check when done.
- **ParticleOrb**: an abstract `Canvas` cloud of ~840 particles (fine dust with a few larger motes) on a hazy shell, inner haze and a loose dust aura. Particles drift across the surface on their own axes; slow low-order lobes deform the shell. Motion is deliberately calm: loudness (`audioLevel`) is followed as a slow breath (about 0.7 s to rise, longer to settle), gently swelling it and deepening the lobes; brightness (`audioBrightness`, high for s/t/f, gated to speech) adds faint slow ripples and twinkle. Never syllable-by-syllable pulsing. Colour comes from each particle's current position on the icon gradient (cyan, blue, violet, magenta, coral), so colour regions flow with the surface. Transcribing draws it in and spins it faster. Behind the particles, plasma: thin arcs that curl, flare and die out over faint gas, in blue, violet and magenta. It flows about 4x faster while speaking, stays dimmer at the core, and never outshines the particles. Runs at 40 fps only while recording or transcribing, or in the onboarding header while that window is in front (about 25 to 40% of one core); paused otherwise and under Reduce Motion.
- **Overlay**: the particle orb above the Dock and a chip that morphs recording (red light, timer, live text, a violet "Paste" or "Copy" with a Shift glyph when this recording does the opposite of the setting, esc; the text is one line that grows to 320 pt, then slides left and fades out its oldest words) to transcribing (thin arc spinner) to result (check, snippet, Copied or Pasted) or error (warning, two lines max, names the recovery).

## Do's and Don'ts

- **Do** keep the orb the only glowing thing. Do keep state colours for state.
- **Do** regenerate the app icon with `./scripts/make-icon.sh` whenever the orb changes; the icon is the orb.
- **Do** say what to do next in overlay messages; the overlay can't be clicked. Put technical detail in Settings.
- **Do** use 120 to 300 ms ease-out or the 0.34 s no-bounce spring for state changes; exits faster than entrances.
- **Do** respect Reduce Motion: freeze the orb, drop scaling and the pulsing light.
- **Don't** add glows, gradients or coloured borders to panels or rows.
- **Don't** put more than one filled button in a view.
- **Don't** draw violet small text with `accent`; use `accent-text`.
- **Don't** load assets with `Bundle.module`; release bundles don't contain SwiftPM's resource bundle.
- **Don't** give the orb a solid or white centre; its core stays dark.
- **Don't** multiply absolute time by a speed that changes (e.g. with the voice): accumulate the phase per frame instead. Otherwise particles jump thousands of radians per frame and the orb buzzes like a beehive.
- **Do** make speech visibly livelier than rest, but smoothly (at normal speech, energy 0.4-0.6: drift, spin and shape changes run about 4x the resting pace). At rest the orb is compressed (0.78x, thin dense shell, dust held close); the voice opens it (about 1.3x at normal speech, 1.9x loud) and loosens the shell and dust. The overlay canvas is 260x240 pt with `sizeFraction` 0.375 so the open orb has room.

## Website

`site/` has its own look; the rules above are for the app. **Air first:** a black page (`#050506`), a few huge light words, and one picture that carries the colour.

- **Type:** Commissioner (self-hosted, OFL), weight 250, tracking -0.04em or tighter. The first and last headlines fill the width (17.4vw); statements are up to 7.5rem. Supporting text is small, dim and set far to the side. One statement per screen, 9 to 19rem apart.
- **The picture:** a black fn key on a coral field (`#FFB07A` to `#C33BD0`), modelled and rendered in Blender (`scripts/make-key.py`) and lit by the colours of the field. One solid shape seen from slightly in front: the base frames the top on all four sides. It is the demo: held, light leaks out from under it and the dictated words land in the headline. Never add a second field or a second picture.
- **Colour:** coral `#FF7A5F` for the caret, strike-throughs and corrected words. The orb's blue and violet appear only in the orb.
- **The orb:** drawn far bigger than the page and cropped by its edge, at the top and at the end. Both drift calmly while they are on the screen, and the top one comes alive while the key is held. They stop off the screen and with Reduce Motion.
- **Not here:** cards, icons with captions, labels above headings, gradient text, scroll animations.
