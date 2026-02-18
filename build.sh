#!/bin/bash

osascript -e 'tell application "Puhe" to quit' 2>/dev/null || true

set -e

# Parse arguments
PRODUCTION_BUILD=false
NOTARIZE=false
CREATE_DMG=false
CLEAN_USER_DATA=false
CLEAN_MODELS=false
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
            echo "  --production, -p  Build production version with bundled Python"
            echo "  --notarize, -n    Notarize the app with Apple (requires Developer ID)"
            echo "  --dmg, -d         Create a DMG disk image"
            echo "  --clean-user, -c  Remove models and venv (simulate new user)"
            echo "  --clean-models,-m Remove cached models (test model download)"
            echo "  --release, -r     Full release (production + notarize + dmg)"
            echo "  --help, -h        Show this help message"
            echo ""
            echo "Default: Dev build (no Python bundled, faster build)"
            echo ""
            echo "First-time setup:"
            echo "  ./scripts/download-python.sh    Download standalone Python runtime"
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

if [ "$PRODUCTION_BUILD" = true ]; then
    echo "Building Puhe (PRODUCTION with bundled Python)..."
else
    echo "Building Puhe (dev build)..."
fi

# Configuration
APP_NAME="Puhe"
BUNDLE_ID="com.digiveljet.puhe"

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
        NEW_INCREMENT=0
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
    swift build -c debug
    BUILD_CONFIG="debug"
fi

# Clean previous app bundle
rm -rf "$BUILD_DIR"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

echo "Creating app bundle..."

# Copy the executable from SPM build directory
cp .build/$BUILD_CONFIG/$APP_NAME "$MACOS_DIR/$APP_NAME"

echo "Copying resources..."

# Copy Info.plist
cp Resources/Info.plist "$CONTENTS_DIR/Info.plist"

# Compile Asset Catalog
echo "Compiling assets..."
xcrun actool Sources/Puhe/Assets.xcassets --compile "$RESOURCES_DIR" --platform macosx --minimum-deployment-target 14.0 --app-icon AppIcon --output-partial-info-plist "$BUILD_DIR/assetcatalog_generated_info.plist"

# Copy PythonScripts
echo "Bundling Python scripts..."
mkdir -p "$RESOURCES_DIR/PythonScripts"
cp PythonScripts/*.py "$RESOURCES_DIR/PythonScripts/"

# Bundle Python runtime for production builds
if [ "$PRODUCTION_BUILD" = true ]; then
    # Download Python if not present
    if [ ! -f "Resources/python/bin/python3" ]; then
        echo "Python runtime not found, downloading..."
        ./scripts/download-python.sh
    fi

    if [ -d "Resources/python" ]; then
        echo "Bundling Python runtime..."
        cp -R Resources/python "$RESOURCES_DIR/python"

        # Sign all Python binaries (.so, .dylib, python3)
        echo "  Signing Python binaries..."
        PYTHON_SIGN_COUNT=0
        while IFS= read -r -d '' binary; do
            codesign -s - -f "$binary" 2>/dev/null || true
            PYTHON_SIGN_COUNT=$((PYTHON_SIGN_COUNT + 1))
        done < <(find "$RESOURCES_DIR/python" \( -name "*.so" -o -name "*.dylib" -o -name "python3" -o -name "python3.*" \) -type f -print0)
        echo "  Signed $PYTHON_SIGN_COUNT Python binaries"

        PYTHON_SIZE=$(du -sh "$RESOURCES_DIR/python" | cut -f1)
        echo "  Python bundled ($PYTHON_SIZE)"
    else
        echo "  Error: Python runtime not found"
        echo "    Run: ./scripts/download-python.sh"
        exit 1
    fi
else
    echo "  Skipping Python bundling (dev build)"
fi

# Set proper permissions
chmod +x "$MACOS_DIR/$APP_NAME"

echo "Code signing app..."

ENTITLEMENTS="Resources/Puhe.entitlements"

if [ "$PRODUCTION_BUILD" = true ]; then
    # Production: full signing with identity lookup and verification
    find "$APP_DIR" -exec xattr -c {} \; 2>/dev/null || true

    # Find signing identity
    SIGNING_IDENTITY=$(security find-identity -v -p codesigning | grep "Developer ID Application: Digiveljet Oy" | head -1 | sed 's/.*"\(.*\)".*/\1/' || true)
    if [ -z "$SIGNING_IDENTITY" ]; then
        SIGNING_IDENTITY=$(security find-identity -v -p codesigning | grep "Developer ID Application" | head -1 | sed 's/.*"\(.*\)".*/\1/' || true)
    fi
    if [ -z "$SIGNING_IDENTITY" ]; then
        SIGNING_IDENTITY=$(security find-identity -v -p codesigning | grep "Apple Development" | head -1 | sed 's/.*"\(.*\)".*/\1/' || true)
    fi

    if [ -n "$SIGNING_IDENTITY" ]; then
        echo "  Using identity: $SIGNING_IDENTITY"

        # Sign Python binaries with the real identity
        if [ -d "$RESOURCES_DIR/python" ]; then
            echo "  Signing Python binaries with Developer ID..."
            find "$RESOURCES_DIR/python" \( -name "*.so" -o -name "*.dylib" -o -name "python3" -o -name "python3.*" \) -type f -exec \
                codesign -s "$SIGNING_IDENTITY" -f --options runtime {} \;
        fi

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
    # Dev build: fast ad-hoc signing
    echo "  Using ad-hoc signing (dev build)"
    codesign -s - -f --entitlements "$ENTITLEMENTS" "$APP_DIR" 2>/dev/null || echo "  Warning: Could not sign app"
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
    fi

    DMG_SIZE=$(du -h "$DMG_PATH" | cut -f1)
    echo "  DMG created: $DMG_PATH ($DMG_SIZE)"
fi

# Clean models only (test model loading)
if [ "$CLEAN_MODELS" = true ]; then
    echo ""
    echo "Cleaning cached models..."
    APP_SUPPORT_DIR="$HOME/Library/Application Support/Puhe"
    HF_CACHE="$HOME/.cache/huggingface/hub"

    if [ -d "$APP_SUPPORT_DIR/models" ]; then
        rm -rf "$APP_SUPPORT_DIR/models"
        echo "  Removed $APP_SUPPORT_DIR/models"
    fi

    for dir in "$HF_CACHE"/models--*parakeet-*; do
        if [ -d "$dir" ]; then
            rm -rf "$dir"
            echo "  Removed $(basename "$dir")"
        fi
    done

    echo "  Models will re-download on next setup"
fi

# Clean user data (simulate new user)
if [ "$CLEAN_USER_DATA" = true ]; then
    echo ""
    echo "Cleaning user data (new user simulation)..."
    APP_SUPPORT_DIR="$HOME/Library/Application Support/Puhe"

    if [ -d "$APP_SUPPORT_DIR/models" ]; then
        rm -rf "$APP_SUPPORT_DIR/models"
        echo "  Removed models"
    fi

    if [ -d "$APP_SUPPORT_DIR/venv" ]; then
        rm -rf "$APP_SUPPORT_DIR/venv"
        echo "  Removed Python venv"
    fi

    echo "  App will show first-run setup on next launch"
fi

# Final summary
echo ""
if [ "$PRODUCTION_BUILD" = true ] && [ "$NOTARIZE" = true ] && [ "$CREATE_DMG" = true ]; then
    FINAL_VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$INFO_PLIST")
    echo "Release build complete!"
    echo "  App: $APP_DIR"
    echo "  DMG: $BUILD_DIR/$APP_NAME-$FINAL_VERSION.dmg"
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
