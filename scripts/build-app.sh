#!/bin/sh
# Builds Hap Cutter.app into ./build.
#
#   ./scripts/build-app.sh             ad-hoc signed, for this machine
#   ./scripts/build-app.sh --install   also copy to /Applications
#   ./scripts/build-app.sh --release   Developer ID sign, notarize, staple, zip
#
# Release settings (env vars):
#   HAPCUTTER_SIGN_IDENTITY   codesign identity (default: "Developer ID Application")
#   HAPCUTTER_NOTARY_PROFILE  notarytool keychain profile (default: hapcutter)
#   HAPCUTTER_VERSION         CFBundleShortVersionString (default: 0.1)
#
# Icon: put a 1024x1024 PNG at assets/AppIcon.png (or a ready-made assets/AppIcon.icns).
set -eu
cd "$(dirname "$0")/.."

INSTALL=0
RELEASE=0
for arg in "$@"; do
    case "$arg" in
        --install) INSTALL=1 ;;
        --release) RELEASE=1 ;;
        *) echo "unknown option: $arg" >&2; exit 2 ;;
    esac
done

VERSION="${HAPCUTTER_VERSION:-0.1}"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
IDENTITY="${HAPCUTTER_SIGN_IDENTITY:-Developer ID Application}"
NOTARY_PROFILE="${HAPCUTTER_NOTARY_PROFILE:-hapcutter}"

swift build -c release --product HapCutter
BIN="$(swift build -c release --show-bin-path)/HapCutter"

APP="build/Hap Cutter.app"
ZIP="build/Hap Cutter $VERSION.zip"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/HapCutter"
# Future: bundle ffmpeg/ffprobe into "$APP/Contents/Resources/bin" — Tools.swift already looks there first.

# App icon
ICON_KEY=""
if [ -f assets/AppIcon.icns ]; then
    cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
elif [ -f assets/AppIcon.png ]; then
    ICONSET="build/AppIcon.iconset"
    rm -rf "$ICONSET"
    mkdir -p "$ICONSET"
    for size in 16 32 128 256 512; do
        sips -z $size $size assets/AppIcon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
        double=$((size * 2))
        sips -z $double $double assets/AppIcon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
    rm -rf "$ICONSET"
fi
if [ -f "$APP/Contents/Resources/AppIcon.icns" ]; then
    ICON_KEY="<key>CFBundleIconFile</key><string>AppIcon</string>"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Hap Cutter</string>
    <key>CFBundleDisplayName</key><string>Hap Cutter</string>
    <key>CFBundleIdentifier</key><string>local.hapcutter</string>
    <key>CFBundleExecutable</key><string>HapCutter</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.video</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    $ICON_KEY
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key><string>Video</string>
            <key>CFBundleTypeRole</key><string>Viewer</string>
            <key>LSHandlerRank</key><string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>public.movie</string>
                <string>public.audiovisual-content</string>
                <string>org.matroska.mkv</string>
                <string>public.avi</string>
            </array>
        </dict>
        <dict>
            <key>CFBundleTypeName</key><string>Video (by extension)</string>
            <key>CFBundleTypeRole</key><string>Viewer</string>
            <key>LSHandlerRank</key><string>Alternate</string>
            <key>CFBundleTypeExtensions</key>
            <array><string>mkv</string><string>mxf</string><string>avi</string><string>webm</string></array>
        </dict>
    </array>
</dict>
</plist>
PLIST

if [ "$RELEASE" = 1 ]; then
    # Hardened runtime + secure timestamp are required for notarization.
    codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"
    codesign --verify --strict --verbose=2 "$APP"

    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    echo "Submitting to Apple notary service (usually a few minutes)…"
    xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP"

    # Re-zip so the download carries the stapled ticket (works offline on first launch).
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    spctl --assess --type execute --verbose=2 "$APP"
    echo "Built $ZIP (signed, notarized, stapled)"
else
    codesign --force --sign - "$APP"
    echo "Built $APP"
fi

if [ "$INSTALL" = 1 ]; then
    rm -rf "/Applications/Hap Cutter.app"
    cp -R "$APP" /Applications/
    echo "Installed to /Applications/Hap Cutter.app"
fi
