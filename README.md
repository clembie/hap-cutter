# Hap Cutter

Minimal Mac app for cutting clips out of videos and exporting them as HAP / HAP Alpha / HAP Q `.mov` files for VDMX, TouchDesigner, Ebosuite, etc.

Requires Homebrew ffmpeg (`brew install ffmpeg`) for now.

## Build

```sh
./scripts/build-app.sh            # -> build/Hap Cutter.app
./scripts/build-app.sh --install  # also copies to /Applications
```

CLI (same export engine): `swift run hapcut <input> <start> <end> [--format hap|hap_alpha|hap_q] [--no-audio] [--chunks N] [--size WxH [--stretch] [--lanczos]] [--name TEMPLATE] [--out DIR]`

## Keys

| Key | Action |
|---|---|
| Space | Play / pause |
| J / K / L | Reverse / stop / forward (repeat to speed up) |
| ← / → | Step one frame (⇧ = 10 frames) |
| I / O | Set in / out (out includes the current frame) |
| ↑ / ↓ or ⇧I / ⇧O | Go to in / out |
| X or Esc | Clear in / out (Esc in a text field leaves the field) |
| ⌘E | Export clip (queues in the background) |
| ⌘O | Open file |
| ⇧⌘O | Choose output folder |

Output size: Source (default), presets, or Custom (rounded down to a multiple of 4, which HAP requires). **Crop** scales to fill and trims the overflow evenly from both sides; **Stretch** scales to the exact size and ignores aspect ratio. Scaling uses bicubic by default; Lanczos is sharper, especially when upscaling.

Output name: a template using `{source}`, `{in}`, `{out}`, `{frames}`, `{seconds}`, `{format}`, `{size}` and `{n}` (default `{source}_{in}-{out}`). `{n}` is always filled with the first free 3-digit counter (`kick-{n}` → `kick-001`, `kick-002`…). Without `{n}`, a name that already exists gets `-001`, `-002`… appended. Existing files are never overwritten.

Files AVFoundation can't play (.mkv, .avi, most .mxf, HAP sources) get a preview copy cached in `~/Library/Caches/HapCutter/previews`. Exports always encode from the original.
