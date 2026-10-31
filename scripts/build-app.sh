#!/bin/sh
# Builds a release Hap Cutter.app into ./build (and optionally installs to /Applications with --install).
set -eu
cd "$(dirname "$0")/.."

swift build -c release --product HapCutter
BIN="$(swift build -c release --show-bin-path)/HapCutter"

APP="build/Hap Cutter.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/HapCutter"
# Future: bundle ffmpeg/ffprobe into "$APP/Contents/Resources/bin" — Tools.swift already looks there first.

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
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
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

codesign --force --sign - "$APP"
echo "Built $APP"

if [ "${1:-}" = "--install" ]; then
    rm -rf "/Applications/Hap Cutter.app"
    cp -R "$APP" /Applications/
    echo "Installed to /Applications/Hap Cutter.app"
fi
