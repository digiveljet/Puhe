---
version: 1
slug: "sources-puhe-views-contentview-swift"
primary_target: "Sources/Puhe/Views/ContentView.swift"
related_targets: ["Sources/Puhe/Views/OnboardingView.swift","Sources/Puhe/Views/RecordingOverlayView.swift"]
---

# Puhe app surfaces (onboarding, settings, recording overlay)

Mode: Operate. Users: Mac power users dictating into other apps. Constraints: native macOS controls, always dark, overlay never takes focus or covers text, Reduce Motion respected.

## Direction contract

THESIS: A Linear-grade dark utility whose only light source is the orb: violet glow marks "Puhe is listening" and nothing else glows. Refuses the stock grey grouped-Form settings and the generic floating HUD.

OWN-WORLD: Near-black ground #08090A, panels #0F1011 with 1px white-7% borders and white-5% hairline row dividers, 10px radii, text #F7F8F8 / #8A8F98, one violet accent (#6E59FF fills, #A99BFF on text), Linear green/amber/red for state only. SF Pro with tight tracking on titles, 13pt rows, keycap chips for keys, 28pt compact buttons.

STORY: The user understands in one glance what is ready, what is missing and which key to hold; they fix a missing step in one click and trust that audio stays local.

FIRST VIEWPORT: Onboarding: faint violet light at the top, the live particle orb turning calmly, "Set up Puhe", one panel of four step rows (status mark, title, one-line reason, action at right; current step lifted), footer with privacy line and Done. Settings: header row (icon, name, live status pill), then sectioned panels of title-plus-control rows. Overlay: glowing particle orb (icon palette, dark core) above the Dock, rippling with voice level, slim timer chip under it that morphs into "Transcribing" and then the result snippet.

FORM: Pinned by the user's brief (Linear.app style, always dark, orb plus timer above the Dock). A pinned direction beats the roll, so concept-seed was not run; mode-operate.md was read instead. seed: none (pinned brief, roll not run)

Motion: short ease-out state changes (120–300 ms), orb entrance 280 ms, chip morph spring without bounce, check marks that settle when a step completes; Reduce Motion freezes the orb and removes scaling.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
