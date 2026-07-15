#!/bin/bash
set -e

APP_NAME="Snappy"
SWIFT_FILE="Snappy.swift"
ICON_FILE="Snappy.icns"

if [ ! -f "$SWIFT_FILE" ]; then
    echo "Error: $SWIFT_FILE not found. Run this script from the same folder as $SWIFT_FILE."
    exit 1
fi

echo "Compiling $APP_NAME..."
swiftc "$SWIFT_FILE" -o "$APP_NAME" -framework Cocoa -framework ApplicationServices -O

echo "Packaging as $APP_NAME.app..."
rm -rf "$APP_NAME.app"
mkdir -p "$APP_NAME.app/Contents/MacOS"
mkdir -p "$APP_NAME.app/Contents/Resources"
mv "$APP_NAME" "$APP_NAME.app/Contents/MacOS/"

if [ -f "$ICON_FILE" ]; then
    cp "$ICON_FILE" "$APP_NAME.app/Contents/Resources/"
else
    echo "Warning: $ICON_FILE not found — building without an icon."
fi

cat > "$APP_NAME.app/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.snappy</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>Snappy</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>NSAccessibilityUsageDescription</key>
    <string>Snappy needs Accessibility access to move and resize the frontmost window.</string>
</dict>
</plist>
PLIST

# Self-sign so macOS treats rebuilds as the "same" app for permission purposes
# as consistently as an unsigned/ad-hoc binary allows.
codesign --force --deep --sign - "$APP_NAME.app" 2>/dev/null || true

# --- Auto-commit & push this iteration to GitHub ---
if [ -d .git ]; then
    git add -A
    if ! git diff --cached --quiet; then
        BUILD_TIME=$(date "+%Y-%m-%d %H:%M")
        git commit -m "Build iteration: $BUILD_TIME"
        git push origin main && echo "Pushed this iteration to GitHub." \
            || echo "Commit saved locally, but push failed — check your connection/SSH key, then run: git push origin main"
    else
        echo "No source changes since last build — nothing new to commit."
    fi
else
    echo "(Not a git repo yet — run git init / remote add to enable auto-push.)"
fi

echo ""
echo "Done. $APP_NAME.app is ready in this folder."
echo "Next steps:"
echo "  1. Move $APP_NAME.app to /Applications and double-click to launch."
echo "  2. Grant Accessibility access when prompted (check the ⊞ menu's status line)."
echo "  3. Same shortcuts as before; quit with Cmd+Q, the menu, or killall Snappy."
