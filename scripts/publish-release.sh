#!/bin/sh
# Publishes a release from the files made by `build-app.sh --release`: a GitHub release, then
# the Sparkle update feed (docs/appcast.xml, served by GitHub Pages) that points the app at it.
#
#   ./scripts/publish-release.sh            release v$VERSION at HEAD, then update the feed
#   ./scripts/publish-release.sh --draft    create the release as a draft only; the feed is left alone
#   ./scripts/publish-release.sh --appcast  only update the feed (e.g. after publishing a draft)
#
# The GitHub release gets the .dmg (main download), the .zip, and the FFmpeg source tarball the
# bundled copy was built from (the LGPL asks for the source to be offered alongside the binary).
# Release notes come from this version's section of CHANGELOG.md.
#
# The feed points Sparkle at the .zip, signed with the EdDSA key stored in the login keychain
# under the account "hapcutter" (created with Sparkle's generate_keys; back it up with
# `generate_keys --account hapcutter -x <file>`: without it, no further updates can be shipped).
#
# Needs the GitHub CLI (`gh`), logged in with push access to the repo, and `swift package resolve`
# having fetched Sparkle (for its sign_update tool).
set -eu
cd "$(dirname "$0")/.."

MODE=release
for arg in "$@"; do
    case "$arg" in
        --draft) MODE=draft ;;
        --appcast) MODE=appcast ;;
        *) echo "unknown option: $arg" >&2; exit 2 ;;
    esac
done

VERSION="${HAPCUTTER_VERSION:-$(cat VERSION)}"
TAG="v$VERSION"
APP="build/Hap Cutter.app"
DMG="build/Hap Cutter $VERSION.dmg"
ZIP="build/Hap Cutter $VERSION.zip"
FFMPEG_SRC="$(ls build/ffmpeg/download/ffmpeg-*.tar.xz 2>/dev/null | head -1)"
SIGN_UPDATE=".build/artifacts/sparkle/Sparkle/bin/sign_update"
SPARKLE_ACCOUNT="hapcutter"
REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
APPCAST="docs/appcast.xml"

for f in "$DMG" "$ZIP" "$FFMPEG_SRC" "$SIGN_UPDATE"; do
    if [ ! -f "$f" ]; then
        echo "error: missing ${f:-FFmpeg source tarball}. Run build-ffmpeg.sh and build-app.sh --release first." >&2
        exit 1
    fi
done
# Refuse to publish files that aren't notarized and stapled, or don't match VERSION.
xcrun stapler validate "$DMG" >/dev/null || { echo "error: $DMG is not stapled" >&2; exit 1; }
BUILT_VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
BUILD_NUMBER="$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$APP/Contents/Info.plist")"
if [ "$BUILT_VERSION" != "$VERSION" ]; then
    echo "error: $APP is version $BUILT_VERSION, expected $VERSION" >&2
    exit 1
fi
if [ -n "$(git status --porcelain)" ]; then
    echo "error: uncommitted changes; commit them so the tag matches the build" >&2
    exit 1
fi

# This version's section of CHANGELOG.md: the lines after "## <version>" up to the next "## ".
CHANGES="$(awk -v v="## $VERSION" '$0 == v {on=1; next} /^## / {on=0} on' CHANGELOG.md | sed '/./,$!d')"
if [ -z "$CHANGES" ]; then
    echo "error: CHANGELOG.md has no \"## $VERSION\" section" >&2
    exit 1
fi

update_appcast() {
    ZIP_URL="https://github.com/$REPO/releases/download/$TAG/HapCutter-$VERSION.zip"
    if ! curl -fsIL -o /dev/null "$ZIP_URL"; then
        echo "error: $ZIP_URL isn't downloadable yet (is the release published, and the repo public?)" >&2
        exit 1
    fi
    # Prints: sparkle:edSignature="…" length="…"
    SIGNATURE="$("$SIGN_UPDATE" --account "$SPARKLE_ACCOUNT" "$ZIP")"
    # Release notes as simple HTML: **bold** and `code` spans, "- " lines become a list,
    # other lines paragraphs.
    NOTES_HTML="$(printf '%s\n' "$CHANGES" \
        | sed -E -e 's#\*\*([^*]+)\*\*#<b>\1</b>#g' -e 's#`([^`]+)`#<code>\1</code>#g' | awk '
        /^- / { if (!list) { print "<ul>"; list=1 } sub(/^- /, ""); print "<li>" $0 "</li>"; next }
        { if (list) { print "</ul>"; list=0 } if (length($0)) print "<p>" $0 "</p>" }
        END { if (list) print "</ul>" }')"
    mkdir -p docs
    cat > "$APPCAST" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Hap Cutter</title>
    <link>https://github.com/$REPO</link>
    <item>
      <title>Version $VERSION</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$BUILD_NUMBER</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/$REPO/releases/tag/$TAG</sparkle:fullReleaseNotesLink>
      <description><![CDATA[
$NOTES_HTML
      ]]></description>
      <enclosure url="$ZIP_URL" $SIGNATURE type="application/octet-stream"/>
    </item>
  </channel>
</rss>
EOF
    git add "$APPCAST"
    git commit -q -m "Appcast: Hap Cutter $VERSION"
    git push
    echo "Updated $APPCAST for $VERSION (build $BUILD_NUMBER)"
}

if [ "$MODE" = appcast ]; then
    update_appcast
    exit 0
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
$CHANGES

---

**Download HapCutter-$VERSION.dmg**, open it and drag Hap Cutter onto Applications. If you already have Hap Cutter 0.2 or later, it will offer this update itself.

Requires an Apple Silicon Mac with macOS 14 or later. Signed and notarized by Apple; ffmpeg is built in, so nothing else needs installing.

The .zip contains the same app. $(basename "$FFMPEG_SRC") is the source of the bundled FFmpeg (LGPL); see the README for how it was built.
EOF

if ! gh api "repos/{owner}/{repo}/commits/$(git rev-parse HEAD)" --silent 2>/dev/null; then
    echo "error: HEAD isn't on GitHub yet; push it first" >&2
    exit 1
fi
DRAFT=""
[ "$MODE" = draft ] && DRAFT="--draft"
gh release create "$TAG" $DRAFT --target "$(git rev-parse HEAD)" \
    --title "Hap Cutter $VERSION" --notes-file "$NOTES" "$STAGE"/*.dmg "$STAGE"/*.zip "$STAGE"/*.tar.xz
rm -rf "$STAGE"

if [ "$MODE" = draft ]; then
    echo "Draft created. After publishing it on GitHub, run: ./scripts/publish-release.sh --appcast"
else
    update_appcast
fi
