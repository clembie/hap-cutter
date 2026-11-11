#!/bin/sh
# Publishes a GitHub release from the files made by `build-app.sh --release`.
#
#   ./scripts/publish-release.sh            tag v$HAPCUTTER_VERSION at HEAD, upload, publish
#   ./scripts/publish-release.sh --draft    same, but leave the release as an unpublished draft
#
# Uploads the .dmg (main download), the .zip, and the FFmpeg source tarball the bundled
# copy was built from (the LGPL asks for the source to be offered alongside the binary).
# Needs the GitHub CLI (`gh`), logged in with push access to the repo.
set -eu
cd "$(dirname "$0")/.."

DRAFT=""
for arg in "$@"; do
    case "$arg" in
        --draft) DRAFT="--draft" ;;
        *) echo "unknown option: $arg" >&2; exit 2 ;;
    esac
done

VERSION="${HAPCUTTER_VERSION:-0.1}"
TAG="v$VERSION"
DMG="build/Hap Cutter $VERSION.dmg"
ZIP="build/Hap Cutter $VERSION.zip"
FFMPEG_SRC="$(ls build/ffmpeg/download/ffmpeg-*.tar.xz 2>/dev/null | head -1)"

for f in "$DMG" "$ZIP" "$FFMPEG_SRC"; do
    if [ ! -f "$f" ]; then
        echo "error: missing ${f:-FFmpeg source tarball}. Run build-ffmpeg.sh and build-app.sh --release first." >&2
        exit 1
    fi
done
# Refuse to publish a .dmg that isn't notarized and stapled.
xcrun stapler validate "$DMG" >/dev/null || { echo "error: $DMG is not stapled" >&2; exit 1; }
if [ -n "$(git status --porcelain)" ]; then
    echo "error: uncommitted changes; commit them so the tag matches the build" >&2
    exit 1
fi

# GitHub turns spaces in asset names into dots; give the uploads clean names.
STAGE="build/release-assets"
rm -rf "$STAGE"
mkdir -p "$STAGE"
cp "$DMG" "$STAGE/HapCutter-$VERSION.dmg"
cp "$ZIP" "$STAGE/HapCutter-$VERSION.zip"
cp "$FFMPEG_SRC" "$STAGE/"

NOTES="$STAGE/notes.md"
cat > "$NOTES" <<EOF
**Download HapCutter-$VERSION.dmg**, open it and drag Hap Cutter onto Applications.

Requires an Apple Silicon Mac with macOS 14 or later. Signed and notarized by Apple; ffmpeg is built in, so nothing else needs installing.

The .zip contains the same app. $(basename "$FFMPEG_SRC") is the source of the bundled FFmpeg (LGPL); see the README for how it was built.
EOF

if ! gh api "repos/{owner}/{repo}/commits/$(git rev-parse HEAD)" --silent 2>/dev/null; then
    echo "error: HEAD isn't on GitHub yet; push it first" >&2
    exit 1
fi
gh release create "$TAG" $DRAFT --target "$(git rev-parse HEAD)" \
    --title "Hap Cutter $VERSION" --notes-file "$NOTES" "$STAGE"/*.dmg "$STAGE"/*.zip "$STAGE"/*.tar.xz
rm -rf "$STAGE"
