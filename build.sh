#!/bin/bash
# Builds "Solenoid Keys.app" from Swift sources under Sources/, signed with the
# hardened runtime (blocks code injection into the app).
#
# Usage:   ./build.sh
#          SIGN_ID="Developer ID Application: Your Name (TEAMID)" ./build.sh
# Without SIGN_ID the app is ad-hoc signed, which is fine on your own Mac.
#
# Optional icons, picked up if they sit next to this script:
#   AppIcon.png            1024x1024, app icon (Finder, System Settings, alerts)
#   MenuBarIcon.png        18x18, menu bar icon (black on transparent)
#   MenuBarIcon@2x.png     36x36, same for Retina screens
set -euo pipefail
cd "$(dirname "$0")"

APP="Solenoid Keys.app"
EXE="SolenoidKeys"
BUNDLE_ID="local.SolenoidKeys"
MIN_MACOS="11.0"
ARCH="$(uname -m)"

echo "This Mac: macOS $(sw_vers -productVersion), $ARCH. Building for macOS $MIN_MACOS and later."

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "[1/4] Compiling (can take a minute or two, longer the first time)..."
SECONDS=0
SWIFT_FILES=()
while IFS= read -r f; do
    SWIFT_FILES+=("$f")
done < <(find Sources -name '*.swift' | sort)
if [[ ${#SWIFT_FILES[@]} -eq 0 ]]; then
    echo "Error: no Swift source files found under Sources/" >&2
    exit 1
fi
swiftc -O -whole-module-optimization -target "$ARCH-apple-macos$MIN_MACOS" "${SWIFT_FILES[@]}" -o "$APP/Contents/MacOS/$EXE"
echo "      done in ${SECONDS}s"

echo "[2/4] Adding icons..."
ICON_PLIST=""
if [[ -f AppIcon.png ]]; then
    ICONSET="$(mktemp -d)/AppIcon.iconset"
    mkdir -p "$ICONSET"
    for s in 16 32 128 256 512; do
        sips -z "$s" "$s" AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
        d=$((s * 2))
        sips -z "$d" "$d" AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
    rm -rf "$(dirname "$ICONSET")"
    ICON_PLIST="<key>CFBundleIconFile</key> <string>AppIcon</string>"
    echo "      app icon: AppIcon.png"
else
    echo "      no AppIcon.png, using the default app icon"
fi
for f in MenuBarIcon.png MenuBarIcon@2x.png; do
    if [[ -f "$f" ]]; then
        cp "$f" "$APP/Contents/Resources/"
        echo "      menu bar icon: $f"
    fi
done

echo "[3/4] Writing Info.plist..."
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>         <string>$BUNDLE_ID</string>
    <key>CFBundleName</key>               <string>Solenoid Keys</string>
    <key>CFBundleExecutable</key>         <string>$EXE</string>
    <key>CFBundlePackageType</key>        <string>APPL</string>
    <key>CFBundleShortVersionString</key> <string>1.0</string>
    <key>CFBundleVersion</key>            <string>1</string>
    <key>LSMinimumSystemVersion</key>     <string>$MIN_MACOS</string>
    <key>LSUIElement</key>                <true/>
    $ICON_PLIST
</dict>
</plist>
PLIST

echo "[4/4] Signing..."
codesign --force --options runtime --sign "${SIGN_ID:--}" "$APP"
codesign --verify --strict --verbose=1 "$APP"
touch "$APP"   # nudge Finder to pick up the new icon

echo
echo "Built: $APP"
echo "Next:  move it to /Applications and open it. Allow it under"
echo "       System Settings > Privacy & Security > Input Monitoring."
echo
echo "After a rebuild, macOS treats it as a new app. If clicks stop working, run:"
echo "       tccutil reset ListenEvent $BUNDLE_ID"
echo "then open the app again and re-allow it."
