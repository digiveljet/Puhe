#!/bin/bash

pgrep -xq Puhu && osascript -e 'tell application "Puhu" to quit' 2>/dev/null || true

set -e

# Parse arguments
PRODUCTION_BUILD=false
NOTARIZE=false
CREATE_DMG=false
CLEAN_USER_DATA=false
CLEAN_MODELS=false
ALWAYS_ONBOARDING=false
NOTARY_PROFILE="notarytool-profile"

for arg in "$@"; do
    case $arg in
        --production|-p)
            PRODUCTION_BUILD=true
            shift
            ;;
        --notarize|-n)
            NOTARIZE=true
            shift
            ;;
        --dmg|-d)
            CREATE_DMG=true
            shift
            ;;
        --clean-user|-c)
            CLEAN_USER_DATA=true
            shift
            ;;
        --clean-models|-m)
            CLEAN_MODELS=true
            shift
            ;;
        --onboarding|-o)
            ALWAYS_ONBOARDING=true
            shift
            ;;
        --release|-r)
            PRODUCTION_BUILD=true
            NOTARIZE=true
            CREATE_DMG=true
            shift
            ;;
        --help|-h)
            echo "Usage: ./build.sh [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --production, -p  Release-configuration build signed for distribution"
            echo "  --notarize, -n    Notarize the app with Apple (requires Developer ID)"
            echo "  --dmg, -d         Create a DMG disk image"
            echo "  --clean-user, -c  Remove the downloaded model (simulate first run)"
            echo "  --clean-models,-m Remove the downloaded model (test model download)"
            echo "  --onboarding, -o  Dev build that shows onboarding on every launch"
            echo "  --release, -r     Full release (production + notarize + dmg)"
            echo "  --help, -h        Show this help message"
            echo ""
            echo "Default: Dev build (debug configuration, signed if you have an identity)"
            echo ""
            echo "First-time notarization setup:"
            echo "  xcrun notarytool store-credentials \"$NOTARY_PROFILE\" \\"
            echo "    --apple-id \"your@email.com\" \\"
            echo "    --team-id \"YOUR_TEAM_ID\" \\"
            echo "    --password \"app-specific-password\""
            exit 0
            ;;
    esac
done

SWIFT_FLAGS=()
if [ "$ALWAYS_ONBOARDING" = true ]; then
    if [ "$PRODUCTION_BUILD" = true ]; then
        echo "Error: --onboarding is for dev builds only"
        exit 1
    fi
    SWIFT_FLAGS=(-Xswiftc -DALWAYS_ONBOARDING)
    echo "Onboarding will show on every launch"
fi

if [ "$PRODUCTION_BUILD" = true ]; then
    echo "Building Puhu (PRODUCTION)..."
else
    echo "Building Puhu (dev build)..."
fi

# Configuration
APP_NAME="Puhu"
BUNDLE_ID="com.digiveljet.puhu"

if [ "$PRODUCTION_BUILD" = true ]; then
    BUILD_DIR="dist"
else
    BUILD_DIR="build"
fi

APP_DIR="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
INFO_PLIST="Resources/Info.plist"

# Auto-update version for release builds (format: year.month.increment)
if [ "$PRODUCTION_BUILD" = true ] && [ "$NOTARIZE" = true ] && [ "$CREATE_DMG" = true ]; then
    CURRENT_VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$INFO_PLIST")
    CURRENT_YEAR=$(date +%Y)
    CURRENT_MONTH=$(date +%-m)

    IFS='.' read -r VERSION_YEAR VERSION_MONTH VERSION_INCREMENT <<< "$CURRENT_VERSION"

    if [ "$VERSION_YEAR" = "$CURRENT_YEAR" ] && [ "$VERSION_MONTH" = "$CURRENT_MONTH" ]; then
        NEW_INCREMENT=$((VERSION_INCREMENT + 1))
    else
        NEW_INCREMENT=1
    fi

    NEW_VERSION="${CURRENT_YEAR}.${CURRENT_MONTH}.${NEW_INCREMENT}"
    /usr/libexec/PlistBuddy -c "Set CFBundleShortVersionString $NEW_VERSION" "$INFO_PLIST"
    echo "Version: $NEW_VERSION"
fi

# Auto-increment build number (production only)
if [ "$PRODUCTION_BUILD" = true ]; then
    CURRENT_BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$INFO_PLIST")
    NEW_BUILD=$((CURRENT_BUILD + 1))
    /usr/libexec/PlistBuddy -c "Set CFBundleVersion $NEW_BUILD" "$INFO_PLIST"
    echo "Build number: $NEW_BUILD"
fi

# Build using Swift Package Manager
echo "Compiling with Swift Package Manager..."
if [ "$PRODUCTION_BUILD" = true ]; then
    swift build -c release
    BUILD_CONFIG="release"
else
    swift build -c debug "${SWIFT_FLAGS[@]}"
    BUILD_CONFIG="debug"
fi

# Clean previous app bundle
rm -rf "$BUILD_DIR"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

echo "Creating app bundle..."

# Copy the executable from SPM build directory
cp .build/$BUILD_CONFIG/$APP_NAME "$MACOS_DIR/$APP_NAME"

# Sparkle (auto-update); the binary's rpath points at Contents/Frameworks
SPARKLE_FW="$CONTENTS_DIR/Frameworks/Sparkle.framework"
mkdir -p "$CONTENTS_DIR/Frameworks"
ditto ".build/$BUILD_CONFIG/Sparkle.framework" "$SPARKLE_FW"
SPARKLE_BIN=".build/artifacts/sparkle/Sparkle/bin"

echo "Copying resources..."

# Copy Info.plist
cp Resources/Info.plist "$CONTENTS_DIR/Info.plist"

# Compile Asset Catalog
echo "Compiling assets..."
# Absolute paths: actool's shared helper resolves relative ones against the project that started it.
xcrun actool "$PWD/Sources/Puhu/Assets.xcassets" --compile "$PWD/$RESOURCES_DIR" --platform macosx --minimum-deployment-target 14.0 --app-icon AppIcon --output-partial-info-plist "$PWD/$BUILD_DIR/assetcatalog_generated_info.plist"

# Set proper permissions
chmod +x "$MACOS_DIR/$APP_NAME"

echo "Code signing app..."

ENTITLEMENTS="Resources/Puhu.entitlements"

# Find signing identity
SIGNING_IDENTITY=$(security find-identity -v -p codesigning | grep "Developer ID Application: Digiveljet Oy" | head -1 | sed 's/.*"\(.*\)".*/\1/' || true)
if [ -z "$SIGNING_IDENTITY" ]; then
    SIGNING_IDENTITY=$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | sed 's/.*"\(.*\)".*/\1/' || true)
fi
if [ -z "$SIGNING_IDENTITY" ]; then
    SIGNING_IDENTITY=$(security find-identity -v -p codesigning | grep "Apple Development" | head -1 | sed 's/.*"\(.*\)".*/\1/' || true)
fi

if [ "$PRODUCTION_BUILD" = true ]; then
    # Production: full signing with identity lookup and verification
    find "$APP_DIR" -exec xattr -c {} \; 2>/dev/null || true

    if [ -n "$SIGNING_IDENTITY" ]; then
        echo "  Using identity: $SIGNING_IDENTITY"

        # Hardened runtime only loads frameworks from the same team, so re-sign Sparkle inside out first.
        echo "  Signing Sparkle..."
        for item in XPCServices/Installer.xpc XPCServices/Downloader.xpc Autoupdate Updater.app; do
            codesign -s "$SIGNING_IDENTITY" -f --options runtime --preserve-metadata=entitlements "$SPARKLE_FW/Versions/B/$item"
        done
        codesign -s "$SIGNING_IDENTITY" -f --options runtime "$SPARKLE_FW"

        # Sign the main app with hardened runtime and entitlements
        echo "  Signing app bundle..."
        codesign -s "$SIGNING_IDENTITY" -f --options runtime --entitlements "$ENTITLEMENTS" "$APP_DIR"

        # Verify signature
        echo "  Verifying signature..."
        codesign -v --verbose=2 "$APP_DIR" 2>&1 | head -5
    else
        echo "  Warning: No signing identity found, using ad-hoc signing"
        codesign -s - -f --deep "$APP_DIR" 2>/dev/null || echo "  Warning: Could not sign app"
    fi
else
    # Same identity as the release if there is one: macOS ties permissions to it, and an ad-hoc signature is a new app
    # on every build, which silently loses the permission to paste.
    echo "  Signing dev build with: ${SIGNING_IDENTITY:-ad-hoc}"
    codesign -s "${SIGNING_IDENTITY:--}" -f --timestamp=none --entitlements "$ENTITLEMENTS" "$APP_DIR" 2>/dev/null || echo "  Warning: Could not sign app"
fi

# Notarization
if [ "$NOTARIZE" = true ]; then
    if [[ "$SIGNING_IDENTITY" != *"Developer ID"* ]]; then
        echo "Skipping notarization: requires Developer ID certificate"
        NOTARIZE=false
    else
        echo ""
        echo "Notarizing app..."

        ZIP_PATH="$BUILD_DIR/$APP_NAME-notarize.zip"
        echo "  Creating ZIP archive..."
        ditto -c -k --keepParent "$APP_DIR" "$ZIP_PATH"

        echo "  Submitting to Apple (this may take a few minutes)..."
        if xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$NOTARY_PROFILE" --wait; then
            echo "  Notarization successful"
            echo "  Stapling notarization ticket..."
            xcrun stapler staple "$APP_DIR"
            echo "  Ticket stapled"
        else
            echo "  Notarization failed"
            rm -f "$ZIP_PATH"
            exit 1
        fi

        rm -f "$ZIP_PATH"
    fi
fi

# Create DMG
if [ "$CREATE_DMG" = true ]; then
    echo ""
    echo "Creating DMG..."

    APP_VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$INFO_PLIST")
    DMG_PATH="$BUILD_DIR/$APP_NAME-$APP_VERSION.dmg"

    if [ -d "/Volumes/$APP_NAME" ]; then
        echo "  Unmounting existing $APP_NAME volume..."
        hdiutil detach "/Volumes/$APP_NAME" -force 2>/dev/null || true
    fi

    rm -f "$DMG_PATH"

    DMG_STAGING="$BUILD_DIR/dmg-staging"
    rm -rf "$DMG_STAGING"
    mkdir -p "$DMG_STAGING"

    cp -R "$APP_DIR" "$DMG_STAGING/"
    ln -s /Applications "$DMG_STAGING/Applications"

    echo "  Creating disk image..."
    hdiutil create -volname "$APP_NAME" -srcfolder "$DMG_STAGING" \
        -ov -format UDBZ "$DMG_PATH"

    rm -rf "$DMG_STAGING"

    if [[ "$SIGNING_IDENTITY" == *"Developer ID"* ]]; then
        echo "  Signing DMG..."
        codesign -s "$SIGNING_IDENTITY" --timestamp "$DMG_PATH"
    fi

    # Notarize DMG
    if [ "$NOTARIZE" = true ] && [[ "$SIGNING_IDENTITY" == *"Developer ID"* ]]; then
        echo "  Notarizing DMG..."
        if xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait; then
            echo "  DMG notarization successful"
            xcrun stapler staple "$DMG_PATH"
            echo "  DMG ticket stapled"
        else
            echo "  DMG notarization failed"
            exit 1
        fi

        # The app reads appcast.xml from the latest GitHub release (SUFeedURL), so upload it with the DMG.
        # Builds before 10 were called Puhe and can't install an app with another name and bundle ID: they get the link.
        echo "  Generating appcast..."
        APPCAST_DIR="$BUILD_DIR/appcast"
        rm -rf "$APPCAST_DIR"
        mkdir -p "$APPCAST_DIR"
        cp "$DMG_PATH" "$APPCAST_DIR/"
        "$SPARKLE_BIN/generate_appcast" --account puhe \
            --download-url-prefix "https://github.com/digiveljet/Puhu/releases/download/v$APP_VERSION/" \
            --link "https://puhu.kivivuori.fi" \
            --informational-update-versions "<10" "$APPCAST_DIR"
        mv "$APPCAST_DIR/appcast.xml" "$BUILD_DIR/appcast.xml"
        rm -rf "$APPCAST_DIR"
        echo "  Appcast: $BUILD_DIR/appcast.xml"
    fi

    DMG_SIZE=$(du -h "$DMG_PATH" | cut -f1)
    echo "  DMG created: $DMG_PATH ($DMG_SIZE)"
fi

# Clean the downloaded model (test the model download)
if [ "$CLEAN_MODELS" = true ] || [ "$CLEAN_USER_DATA" = true ]; then
    echo ""
    APP_SUPPORT_DIR="$HOME/Library/Application Support/Puhu"
    # engine/ is the native model; venv/ and models/ are left over from the old Python engine.
    for dir in engine venv models; do
        if [ -d "$APP_SUPPORT_DIR/$dir" ]; then
            rm -rf "$APP_SUPPORT_DIR/$dir"
            echo "  Removed $APP_SUPPORT_DIR/$dir"
        fi
    done
    echo "  The model downloads again in setup on next launch"
fi

# Final summary
echo ""
if [ "$PRODUCTION_BUILD" = true ] && [ "$NOTARIZE" = true ] && [ "$CREATE_DMG" = true ]; then
    FINAL_VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$INFO_PLIST")
    echo "Release build complete!"
    echo "  App: $APP_DIR"
    echo "  DMG: $BUILD_DIR/$APP_NAME-$FINAL_VERSION.dmg"
    echo ""
    echo "Publish (after committing Info.plist and tagging v$FINAL_VERSION):"
    echo "  gh release create v$FINAL_VERSION $BUILD_DIR/$APP_NAME-$FINAL_VERSION.dmg $BUILD_DIR/appcast.xml"
elif [ "$PRODUCTION_BUILD" = true ]; then
    echo "Production build complete!"
    echo "  App: $APP_DIR"
    if [ "$CREATE_DMG" = true ]; then
        PROD_VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$INFO_PLIST")
        echo "  DMG: $BUILD_DIR/$APP_NAME-$PROD_VERSION.dmg"
    fi
else
    echo "Dev build complete!"
    echo "  App: $APP_DIR"
    echo ""
    echo "To run the app:"
    echo "  open $APP_DIR"
fi
