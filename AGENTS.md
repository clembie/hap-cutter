# AGENTS.md

Guidance for coding agents working in this repository. `CLAUDE.md` is a symlink to this file.

## What this is

Hap Cutter is a small macOS app for trimming video clips and exporting them as HAP, HAP Alpha or HAP Q for VJ software (VDMX, TouchDesigner, Resolume, Ebosuite). The priority is a fast workflow: open a file, mark in and out points, press ⌘E, and keep going while exports run in the background. It's Mac-only: Apple Silicon, macOS 14 or later.

User docs are in `USER_GUIDE.md` (a short task-based guide, opened by Help → Hap Cutter Help) and `README.md` (the full reference), the maintainer release process in `RELEASING.md`, and ideas for later in `TODO.md`.

## Layout

| Path | Contents |
|---|---|
| `Sources/HapCutterCore/` | UI-free logic. `Tools` finds ffmpeg, `Probe` runs ffprobe, `Export` builds ffmpeg arguments, `OutputNaming` handles name templates and collisions, `Preview` makes playable proxy copies, and `FFmpegProcess` runs ffmpeg and reports progress. |
| `Sources/HapCutter/` | The SwiftUI app. `AppModel` holds settings, playback and keyboard handling; `ExportQueue` is the serial export queue; `ContentView` is all the UI; `Updater` wraps Sparkle; `HapCutterApp` has the menus, About panel and app delegate. |
| `Sources/hapcut/` | The command-line front end to the same export engine. |
| `Tests/HapCutterCoreTests/` | `swift test`: unit tests for the core, and integration tests that make clips with ffmpeg's generators, export them through `hapcut` and check the results with ffprobe. |
| `scripts/build-ffmpeg.sh` | Builds the minimal LGPL ffmpeg and ffprobe that get bundled (sources pinned and checksum-verified). |
| `scripts/build-app.sh` | Assembles, signs and (with `--release`) notarizes `build/Hap Cutter.app`, plus the .dmg and .zip. |
| `scripts/publish-release.sh` | Creates the GitHub release and writes the Sparkle feed `docs/appcast.xml`. |
| `assets/AppIcon.png` | The 1024×1024 app icon. |
| `docs/` | Served by GitHub Pages: `appcast.xml` (the update feed) and the README screenshot. |

## Build and check

```sh
swift build                                   # debug build of everything
swift run HapCutter                           # run the app without a bundle (no Sparkle; uses Homebrew ffmpeg if no bundled one)
./scripts/build-app.sh                        # ad-hoc signed build/Hap Cutter.app (bundles ffmpeg if build/ffmpeg exists)
swift run hapcut <input> <start> <end> [--format hap_q] [--size 1920x1080] [--out DIR]
swift test                                    # all tests (≈10 s), using Homebrew's ffmpeg
HAPCUTTER_FFMPEG_DIR=build/ffmpeg/bin swift test   # the same against the bundled ffmpeg
```

Run `swift test` after any change to HapCutterCore or `hapcut`, with both ffmpegs if you touched export arguments or `build-ffmpeg.sh`. The integration tests are skipped if no ffmpeg with the HAP encoder is found. They share a serialized suite with the test that changes `Tools.customDirectory`, because that setting is global; keep any new test that reads or sets it in `FFmpegTests`.

Add an integration case to `FFmpegTests.Exports.allCases` for any new kind of source that breaks. For files you can't recreate with ffmpeg's generators, check by hand: run `hapcut` and inspect the output with `ffprobe` (codec tag, frame count, dimensions, audio). The suite covers the formats that have caught bugs before:
- odd-sized H.264 MP4
- VP9 MKV
- ProRes 4444 with alpha
- AVI
- MPEG-2 MXF
- DNxHR
- existing HAP files

## Code conventions

- **Swift setup:** swift-tools 6.0 with `swiftLanguageModes: [.v5]`, targeting macOS 14.
- **App state:** `@Observable` and `@MainActor` (the one exception is `Updater`, an `ObservableObject` because Sparkle exposes Combine publishers). Settings persist in `UserDefaults`.
- **UI-free logic belongs in HapCutterCore** so the CLI can use it too. The app target should stay thin.
- **Match the surrounding style:** short doc comments on types and non-obvious functions, and no comment noise.
- **Keyboard handling** goes through one `NSEvent` monitor (`AppModel.handleKey`). While a text field is being edited, only Esc is handled. Clicking outside the field ends editing (see the app delegate's mouse monitor).

## Behaviour that must not regress

- **Frame-exact exports.** Outputs use `-frames:v round(duration × fps)`. Using `-t` alone produces a partial extra frame.
- **HAP needs width and height that are multiples of 4.** Sizes are rounded down, and Source size crops off the extra 1–3 pixels.
- **No half-written files.** Exports write to a hidden `.name.partial` file, then rename it.
- **Existing files are never overwritten.** Naming appends `-001`… on a collision, or fills the first free `{n}`. It also counts paths already reserved by queued jobs.
- **Exports always read the original file.** Preview proxies (a remux, or a VideoToolbox H.264 copy) are only for playback, and are cached in `~/Library/Caches/HapCutter/previews`.
- **ffmpeg lookup** (`Tools.swift`): with Built-in selected, the order is `Contents/Helpers` in the bundle, then `HAPCUTTER_FFMPEG_DIR`, then Homebrew. A user-chosen directory is the *only* place searched, so a bad path fails visibly instead of silently using a different ffmpeg.
- **The bundled ffmpeg stays LGPL.** Never add `--enable-gpl`, `--enable-nonfree` or GPL libraries to `build-ffmpeg.sh`. It must link only against macOS system libraries; the script checks this with `otool`.

## Rules for agents

- **Commit messages and PRs have no AI attribution:** no `Co-Authored-By: Claude…` and no "🤖 Generated with" lines. This is company policy, and `.githooks/commit-msg` strips them (`core.hooksPath` is `.githooks`).
- **Never commit `design/Design Files/`** (it's gitignored). It contains third-party Vecteezy stock files whose licence forbids redistributing the source.
- **Don't release unless asked.** `build-app.sh --release` notarizes with Apple, and `publish-release.sh` publishes a public release and pushes the update feed every installed copy reads. Run either only when the maintainer asks for it.
- **Never handle Apple credentials or the Sparkle private key.** Notarization uses the keychain profile `hapcutter`, and Sparkle signing uses the keychain account `hapcutter`. Refer to them by name only. Don't export the private key.
- **Preferences:**
  - Back up and restore exactly. If you change the app's preferences (`com.seethrusound.hapcutter`; before 0.2.1 it was `local.hapcutter`) for a test or screenshot, back them up with `defaults export` and restore them exactly afterwards.
  - `defaults import` merges keys rather than replacing the domain, so delete any keys you added.
  - Launching a Sparkle-enabled build adds `SU*` keys.
- **Screenshots:** capture only the Hap Cutter window (`screencapture -l <windowID>`), never the full screen.
- **UI automation may not be available.** Without Accessibility permission, AppleScript keystrokes and clicks don't work. Say which interactive behaviour you couldn't verify rather than claiming it works.
- **Pushing:** the agent shell may not be able to use the maintainer's SSH key. If `git push` fails with "Permission denied (publickey)", push over HTTPS through the GitHub CLI instead:
  ```sh
  git -c credential.helper= -c credential.helper='!gh auth git-credential' push https://github.com/clembie/hap-cutter.git main
  ```
- **Docs:**
  - If you change the workflow, a setting or a shortcut, update `USER_GUIDE.md` as well as `README.md`. The Help menu opens the guide on `main`, so it should describe the latest release.
  - Keep `README.md` for users and people trying the code; release and signing details go in `RELEASING.md`.
  - Add user-visible changes to the top section of `CHANGELOG.md`. Each section becomes the release notes in the update window, so write for users.
- **Dependencies:** pin exact versions at least two weeks old (Sparkle is pinned with `exact:` in `Package.swift`).
