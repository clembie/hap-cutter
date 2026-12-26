# Changelog

Each version's section becomes its GitHub release notes and the notes shown in the in-app update window (see `scripts/publish-release.sh`). Lines starting with "- " become a list.

## 0.2.1

- Hap Cutter has a new internal app identifier (`com.seethrusound.hapcutter`). Your settings carry over automatically.

## 0.2

- Hap Cutter now updates itself. It checks for new versions in the background (after asking once), and **Hap Cutter → Check for Updates…** checks on demand.

## 0.1

- First release: trim clips from almost any video file and export them as HAP, HAP Alpha or HAP Q, with optional resizing, PCM audio and flexible file naming.
- ffmpeg is built in; signed and notarized by Apple.
