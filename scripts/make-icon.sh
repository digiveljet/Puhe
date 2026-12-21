#!/bin/bash
# Renders the app icon from the recording orb's own drawing code, then builds every size.
# Usage: ./scripts/make-icon.sh
set -e
MASTER="Resources/AppIcon-1024.png"
TOOL="$(mktemp -d)/make-orb-icon"
swiftc -O -parse-as-library -o "$TOOL" scripts/make-orb-icon.swift Sources/Puhe/Views/ParticleOrb.swift
"$TOOL" "$MASTER"
OUT="Sources/Puhe/Assets.xcassets/AppIcon.appiconset"
for points in 16 32 128 256 512; do
    for scale in 1 2; do
        px=$((points * scale))
        if [ "$scale" = 2 ]; then suffix="@2x"; else suffix=""; fi
        name="icon_${points}x${points}${suffix}.png"
        sips -z $px $px "$MASTER" --out "$OUT/$name" >/dev/null
    done
done
echo "Wrote icons to $OUT"
