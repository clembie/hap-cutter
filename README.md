# Hap Cutter

A small, fast Mac app for cutting clips out of video files and exporting them as **HAP**, the GPU-friendly codec used by VJ and real-time visuals software such as VDMX, TouchDesigner, Resolume and Ebosuite.

Drop in a video, mark an in point and an out point, and press ⌘E. The clip encodes in the background while you mark the next one.

**[⬇ Download the latest version](https://github.com/clembie/hap-cutter/releases/latest)**: get the **HapCutter-x.y.dmg** file under **Assets**. Free, for Apple Silicon Macs with macOS 14 or later. See [Installing](#installing).

![Hap Cutter](docs/screenshot.png)

## Features

- **Opens almost anything:** .mov, .mp4, .mkv, .avi, .mxf, .webm and other formats ffmpeg can read, including existing HAP files.
- **Frame-accurate trimming:** the exported clip is exactly the frames you marked.
- **Three HAP variants:** HAP, HAP Alpha and HAP Q.
- **Optional output resizing:** presets or a custom size, with crop or stretch fit and a choice of scaling algorithm.
- **Optional audio**, written as uncompressed PCM.
- **Flexible file naming:** templates with automatic numbering. Existing files are never overwritten.
- **Background export queue:** keep marking clips while earlier ones encode.
- **Keyboard-driven:** J/K/L shuttle, frame stepping, and I/O to mark points, the same keys as most video editors.

## Requirements

An Apple Silicon Mac (M1 or later) running macOS 14 Sonoma or later. That's all: Hap Cutter comes with its own copy of ffmpeg, the open-source tool it uses to read videos and encode HAP.

## Installing

1. Go to the [latest release](https://github.com/clembie/hap-cutter/releases/latest) and download **HapCutter-x.y.dmg** from the **Assets** list at the bottom. (The .zip holds the same app; the ffmpeg source file is only for developers.)
2. Open the .dmg and drag **Hap Cutter** onto the **Applications** shortcut.
3. Open Hap Cutter from your Applications folder. macOS asks once whether you want to open an app downloaded from the internet: click **Open**.

Release builds are signed and notarized by Apple, so there's no security warning beyond that one question. From version 0.2 on, Hap Cutter keeps itself up to date: you only need to download it once.

> **Built it yourself?** Local builds aren't notarized. If macOS refuses to open one that was copied from another Mac, go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to the Hap Cutter message. You only need to do this once.

To build it yourself instead, see [Building from source](#building-from-source).

## Quick start

1. **Open a video.** Drag it onto the window or the Dock icon, or press ⌘O.
2. **Find your start frame.** Press Space to play, drag along the timeline, or use ← / → to step one frame at a time.
3. **Press `I`** to set the in point.
4. **Find your end frame and press `O`** to set the out point. The out point includes the frame you're on.
5. **Press ⌘E** to export. The clip appears in the Exports list and is written to your output folder.

With **Loop** ticked, playback loops between the in and out points, so you can check how a loop looks before exporting it. The duration of the marked range is shown in seconds and frames next to the out point.

Your settings are remembered between launches. Drag the divider between the settings and the Exports list to give either side more room.

## Keyboard shortcuts

| Key | Action |
|---|---|
| Space | Play / pause |
| J / K / L | Play backwards / stop / play forwards. Press J or L again to go faster (up to 8×). |
| ← / → | Step back / forward one frame. Hold ⇧ to step 10 frames. |
| I / O | Set the in / out point |
| ↑ / ↓ or ⇧I / ⇧O | Jump to the in / out point |
| Home / End | Jump to the start / end of the file |
| X or Esc | Clear the in and out points |
| ⌘E | Export the marked clip |
| ⌘O | Open a file |
| ⇧⌘O | Choose the output folder |

While you're typing in a text field (Name or a custom size), keys type into the field. Press Return or Esc, or click anywhere else, to get the shortcuts back.

## Export settings

### Format

| Format | Use it for | Notes |
|---|---|---|
| **HAP** | Most clips | Smallest files and fastest playback. Good quality for most footage. |
| **HAP Alpha** | Clips with transparency | Keeps the alpha channel. Use it only if the source has alpha (e.g. ProRes 4444); the app warns you if it doesn't. |
| **HAP Q** | Gradients, fine detail, text | Noticeably better image quality, about twice the file size of HAP. |

### Size and fit

- **Size:** **Source** keeps the original resolution. You can also pick 1280×720, 1920×1080 or 3840×2160, or choose **Custom** to type any width and height.
- **Fit** (used only when resizing):
  - **Crop** scales the picture to fill the new frame without distortion, then trims whatever overflows, evenly from both sides.
  - **Stretch** scales to the exact size, squashing or stretching the picture if the shape differs.
- **Scaler:** **Bicubic** is the standard choice. **Lanczos** is sharper, especially when scaling up.

HAP requires the width and height to be multiples of 4. Custom sizes are rounded down to the nearest multiple of 4. At Source size, a frame with odd dimensions has its extra 1–3 pixels trimmed off.

### Audio

**Include (PCM)** copies the first audio track as uncompressed 16-bit audio, which VJ apps read reliably. Untick it if you don't need sound; the files will be slightly smaller.

### Chunks

HAP frames can be split into chunks so the playback app can decode each frame on several CPU cores at once. The default of **8** works well for modern Macs. Leave it unless your playback software recommends a different value.

### Name

The output filename is built from a template. Click the **{ }** button to insert tokens:

| Token | Becomes | Example |
|---|---|---|
| `{source}` | Source file name, without extension | `beach-drone` |
| `{in}` / `{out}` | In / out point | `01m02s500` |
| `{frames}` | Clip length in frames | `142` |
| `{seconds}` | Clip length in seconds | `4.75` |
| `{format}` | HAP variant | `hap_q` |
| `{size}` | Output size | `1920x1080` |
| `{n}` | Three-digit counter | `001` |

- The default template is `{source}_{in}-{out}`, which gives names like `beach-drone_01m02s500-01m08s000.mov`.
- **Numbered series:** put `{n}` in the template, e.g. `waves-{n}` gives `waves-001`, `waves-002`, `waves-003`…
- **Clashing names:** without `{n}`, a name that already exists gets `-001`, `-002`… added. Existing files are never overwritten.
- The line under the Name field shows the exact filename the next export will get.

### Output folder

Exports go to `~/Movies/Hap Cutter` unless you choose another folder with **Choose…**. The folder button opens it in Finder.

### ffmpeg

With **Built-in** ticked (the default), Hap Cutter uses the copy of ffmpeg that comes inside the app. To use a different ffmpeg instead, for example a newer one from Homebrew, untick **Built-in** and either type its path or click **Choose…**. You can give the path to the `ffmpeg` program itself (e.g. `/opt/homebrew/bin/ffmpeg`) or the folder that contains it; `ffprobe` must be in the same folder.

The line underneath shows which ffmpeg is in use and its version, or what's wrong: not found, no `ffprobe` alongside it, or an ffmpeg built without HAP support. Tick **Built-in** again at any time to switch back.

## Good to know

- **Exports always use the original file.** Some formats (.mkv, .avi, most .mxf, and HAP itself) can't be played directly by macOS. For these, Hap Cutter first makes a quick preview copy; it shows "preview copy" in the window title. The preview copy is only for viewing; your exports still encode from the original at full quality. Preview copies are cached in `~/Library/Caches/HapCutter/previews` and can be deleted at any time.
- **No half-written files.** Each export is written to a hidden temporary file and only appears under its real name when it's complete, so a playback app watching the folder never picks up a partial clip.
- **Updates:** from version 0.2, Hap Cutter updates itself. On its second launch it asks whether to check for updates automatically; you can also choose **Hap Cutter → Check for Updates…** at any time. Updates are signed, and the app only installs ones that come from its developer.
- **Exports run one at a time**, in the order you queued them. You can cancel a queued or running export with its ✕ button. If you quit while exports are still running, Hap Cutter asks first.

## Troubleshooting

| Problem | What to do |
|---|---|
| "Couldn't find ffmpeg" | If you've set your own ffmpeg, check the path or tick **Built-in** to switch back to the bundled copy. |
| macOS says the app can't be opened | Use a release build, or see the note under [Installing](#installing). |
| Keys like Space or I don't do anything | A text field probably has focus. Press Esc or click the timeline. |
| An export shows **Failed** | The error from ffmpeg is shown under the file name. Copy it and pass it along with the source file's format. |
| A file takes a while to appear after opening | It's building a preview copy (progress is shown). This happens once per file. |

## Command-line tool

The same export engine is available as a command-line tool, `hapcut`, useful for scripting:

```sh
swift run hapcut <input> <start> <end> [options]
```

Times can be in seconds (`83.5`), `m:ss` (`1:23.5`) or `h:mm:ss`.

| Option | Meaning |
|---|---|
| `--format hap\|hap_alpha\|hap_q` | HAP variant (default `hap`) |
| `--no-audio` | Leave out audio |
| `--chunks N` | Chunk count, 1–64 (default 8) |
| `--size WxH` | Resize, e.g. `1920x1080` |
| `--stretch` | Stretch instead of crop when resizing |
| `--lanczos` | Use the Lanczos scaler |
| `--name TEMPLATE` | Filename template (same tokens as the app) |
| `--out DIR` | Output folder (default: current folder) |

Example:

```sh
swift run hapcut ~/Footage/set.mkv 1:02.5 1:08 --format hap_q --size 1920x1080 --name "set-{n}" --out ~/Movies/Hap\ Cutter
```

## Building from source

Needs Xcode or the Xcode Command Line Tools (Swift 6, `xcode-select --install`) and `pkg-config` (`brew install pkg-config`).

```sh
./scripts/build-ffmpeg.sh          # once: builds the bundled ffmpeg into build/ffmpeg (≈10 min)
./scripts/build-app.sh             # builds build/Hap Cutter.app
./scripts/build-app.sh --install   # also copies it to /Applications
./scripts/build-app.sh --release   # Developer ID sign, notarize, staple → build/Hap Cutter <version>.dmg and .zip
```

`--release` needs a Developer ID Application certificate in your keychain and notarytool credentials stored under the profile name `hapcutter` (`xcrun notarytool store-credentials hapcutter …`). The version number comes from the `VERSION` file (or `HAPCUTTER_VERSION`). The app icon is `assets/AppIcon.png` (1024×1024); the script converts it to `.icns` automatically.
### Releasing

1. Set the new version in `VERSION` and add a section for it to `CHANGELOG.md`. That section becomes the release notes on GitHub and in the in-app update window.
2. Commit and push, then run `./scripts/build-app.sh --release`.
3. Run `./scripts/publish-release.sh`. It creates the GitHub release (the .dmg, the .zip and the FFmpeg source) and then updates the update feed, `docs/appcast.xml`, which GitHub Pages serves to the app. Add `--draft` to stop after creating a draft release; after publishing the draft on GitHub, run `./scripts/publish-release.sh --appcast` to update the feed.

Updates are delivered by [Sparkle](https://sparkle-project.org). Each update is signed with a private key kept in the login keychain under the account `hapcutter`. The app only accepts updates signed with that key, so **keep a backup of it**: `.build/artifacts/sparkle/Sparkle/bin/generate_keys --account hapcutter -x <file>`. Without it, no further updates can be shipped to existing installs.

### Project layout

| Path | Contents |
|---|---|
| `Sources/HapCutterCore/` | All the logic that doesn't involve the UI: reading file info with ffprobe, building ffmpeg commands, output naming, preview copies, running ffmpeg with progress |
| `Sources/HapCutter/` | The SwiftUI app: player, timeline, settings and export queue |
| `Sources/hapcut/` | The command-line tool |
| `scripts/build-ffmpeg.sh` | Downloads (checksum-verified) and builds the minimal bundled ffmpeg and ffprobe |
| `scripts/build-app.sh` | Builds and signs the `.app` bundle, including Sparkle and the bundled ffmpeg if it's been built |
| `scripts/publish-release.sh` | Publishes a GitHub release and updates the Sparkle feed |

The bundled ffmpeg is a minimal LGPL build: all of ffmpeg's built-in decoders and container formats, Snappy for the HAP encoder, and VideoToolbox for hardware H.264 previews. It has no GPL or non-free components, no network support, and links only against macOS system libraries. It isn't built with an external AV1 decoder, so AV1 sources may not open; point Hap Cutter at a Homebrew ffmpeg if you need them.

Without a user-chosen ffmpeg, ffmpeg and ffprobe are looked up in this order: inside the app bundle (`Contents/Helpers`), then the folder in the `HAPCUTTER_FFMPEG_DIR` environment variable, then Homebrew (`/opt/homebrew/bin`, `/usr/local/bin`). The fallbacks mean `swift run` and the CLI work without the bundle. See `Sources/HapCutterCore/Tools.swift`.

## Roadmap

- [x] App icon
- [x] Signed and notarized builds with a Developer ID, so no security warning on first launch
- [x] ffmpeg bundled inside the app, so Homebrew isn't needed
- [x] In-app updates (Sparkle)
- [ ] Universal build for Intel Macs

## Credits

Hap Cutter bundles [FFmpeg](https://ffmpeg.org), licensed under the GNU LGPL v2.1 or later, and [Snappy](https://github.com/google/snappy), BSD licence. In-app updates use [Sparkle](https://sparkle-project.org), MIT licence. The licence texts and source details are in `Hap Cutter.app/Contents/Resources/Licenses`, and `scripts/build-ffmpeg.sh` records exactly how the bundled copy was built.

The app icon is based on [razor blade artwork](https://www.vecteezy.com/vector-art/40259530-razor-blade-icon-vector-design-template) by ketanendog44379 on [Vecteezy.com](https://www.vecteezy.com).

## License

Hap Cutter's own code is released under the [MIT License](LICENSE). The bundled FFmpeg and Snappy keep their own licences (see [Credits](#credits)), and the razor blade artwork in the icon remains under Vecteezy's licence terms.
