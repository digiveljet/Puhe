#!/bin/bash
set -e

# Downloads python-build-standalone for bundling in the app
# https://github.com/indygreg/python-build-standalone

PYTHON_VERSION="3.11.11"
RELEASE_TAG="20250205"
ARCH="aarch64"
PLATFORM="apple-darwin"
VARIANT="install_only_stripped"

DOWNLOAD_URL="https://github.com/indygreg/python-build-standalone/releases/download/${RELEASE_TAG}/cpython-${PYTHON_VERSION}+${RELEASE_TAG}-${ARCH}-${PLATFORM}-${VARIANT}.tar.gz"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
DEST_DIR="$PROJECT_DIR/Resources/python"

if [ -d "$DEST_DIR" ] && [ -f "$DEST_DIR/bin/python3" ]; then
    echo "Python already downloaded at $DEST_DIR"
    echo "  Version: $($DEST_DIR/bin/python3 --version 2>&1)"
    exit 0
fi

echo "Downloading Python $PYTHON_VERSION (standalone build)..."
echo "  URL: $DOWNLOAD_URL"

TEMP_DIR=$(mktemp -d)
ARCHIVE="$TEMP_DIR/python.tar.gz"

curl -L -o "$ARCHIVE" "$DOWNLOAD_URL"

echo "Extracting..."
tar -xzf "$ARCHIVE" -C "$TEMP_DIR"

# The archive extracts to a "python" directory
rm -rf "$DEST_DIR"
mv "$TEMP_DIR/python" "$DEST_DIR"

# Strip unnecessary files to reduce size
echo "Stripping unnecessary files..."
rm -rf "$DEST_DIR/share"
rm -rf "$DEST_DIR/lib/python${PYTHON_VERSION%.*}/test"
rm -rf "$DEST_DIR/lib/python${PYTHON_VERSION%.*}/unittest"
rm -rf "$DEST_DIR/lib/python${PYTHON_VERSION%.*}/idlelib"
rm -rf "$DEST_DIR/lib/python${PYTHON_VERSION%.*}/tkinter"
rm -rf "$DEST_DIR/lib/python${PYTHON_VERSION%.*}/turtledemo"
rm -rf "$DEST_DIR/lib/python${PYTHON_VERSION%.*}/ensurepip"
rm -rf "$DEST_DIR/include"

# Clean up
rm -rf "$TEMP_DIR"

echo "Python installed at $DEST_DIR"
echo "  Version: $($DEST_DIR/bin/python3 --version 2>&1)"
echo "  Size: $(du -sh "$DEST_DIR" | cut -f1)"
