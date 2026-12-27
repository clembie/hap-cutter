# Hap Cutter User Guide

Hap Cutter turns parts of your videos into HAP clips that VJ software (VDMX, TouchDesigner, Resolume, Ebosuite and others) plays smoothly. It's built for doing that quickly, many times over: mark a clip, send it off to export, and carry on with the next one while it encodes.

This guide covers the everyday workflow. For every setting and shortcut in detail, see the [README](README.md).

## Cut your first clip

1. **Open a video.** Drag it onto the window or the Dock icon, or press ⌘O. The window title shows its size, frame rate and codec.
2. **Find the start.** Press Space to play, or drag along the timeline under the picture. Use ← and → to step one frame at a time.
3. **Press I** on the first frame you want.
4. **Find the end and press O** on the last frame you want. That frame is included.
5. **Press ⌘E.** The clip appears in the **Exports** list. When it shows a green tick, click the magnifying glass next to it to find the file in Finder.

Clips are saved to the **Movies → Hap Cutter** folder unless you choose a different **Output** folder.

## Cutting lots of clips

The rhythm is **I, O, ⌘E**, then move on to the next clip.

- **Don't wait for exports.** They queue up and run one at a time in the background, and you can keep marking clips or open another video meanwhile.
- **The same clip in another version:** your in and out points stay put after an export. Change the format or size and press ⌘E again. Each export keeps the settings it was queued with.
- **Numbered names:** set **Name** to something like `waves-{n}` to get `waves-001`, `waves-002` and so on. The line under the Name field shows the next filename. Hap Cutter never overwrites an existing file.
- **Converting a whole file:** with no in or out point set, ⌘E exports the entire video. With only an in point, the clip runs to the end; with only an out point, it starts from the beginning. Press X or Esc to clear both points.

## Getting loops right

- **Watch the loop before exporting.** With **Loop** ticked (it is by default), playback cycles between the in and out points, as your VJ app will play it.
- **Fine-tune:**
  - Step with ← and → (hold ⇧ to step 10 frames), then press I or O again to move a point.
  - Press ↑ or ↓ to jump to the in or out point.
- **Match the music:** the clip length is shown in seconds and frames next to the out point. One bar of 4/4 lasts 240 ÷ BPM seconds: 2 seconds at 120 BPM, which is 60 frames at 30 fps.
- **The clip is exactly the frames you marked,** with no extra frame at the end, so loops don't stutter.

## Choosing settings

Settings are remembered between launches.

| Setting | Recommendation |
|---|---|
| **Format** | **HAP** for most footage. **HAP Q** if gradients, fine detail or text look blocky (the files are about twice as big). **HAP Alpha** only for footage with transparency, such as ProRes 4444; an orange note appears if the video has none. |
| **Size** | Match your VJ project's resolution, e.g. 1920×1080. Smaller clips are quicker to play back, leaving room for more layers. **Source** keeps the original size. |
| **Fit** | **Crop** fills the frame and trims the edges if the shape differs. **Stretch** squashes the picture to fit exactly. |
| **Audio** | Untick **Include** for visual loops; keep it for clips where the sound matters. |
| **Chunks** | Leave it at 8 unless your VJ software suggests otherwise. |

## If something isn't right

| What you see | Why, and what to do |
|---|---|
| A video takes a while to open, with a progress bar | macOS can't play some formats (MKV, AVI, most MXF, HAP), so Hap Cutter makes a preview copy first. This happens once per file. Exports still use the original at full quality. |
| Space, I or O don't do anything | You're typing in a text field. Press Return or Esc, or click the timeline. |
| The clip is a few pixels smaller than the source | HAP needs a width and height divisible by 4, so 1–3 pixels are trimmed. For example, 1918×1078 becomes 1916×1076. |
| A HAP Alpha clip has no transparency | The original video has no alpha channel. Use HAP or HAP Q instead. |
| An export says **Failed** | The reason is shown in red under its name. Select the text to copy it, then report the problem (see below). |

## Help and updates

- **Help → Report a Problem…** opens a short form with your Hap Cutter and macOS versions already filled in. You'll need a free GitHub account to submit it.
- **Help → Suggest an Idea…** works the same way for ideas.
- Hap Cutter updates itself. To check right now, choose **Hap Cutter → Check for Updates…**.

## Shortcuts

| Key | Action |
|---|---|
| Space | Play / pause |
| J / K / L | Play backwards / stop / play forwards. Press J or L again to go faster. |
| ← / → | Step one frame (⇧ for 10) |
| I / O | Set the in / out point |
| ↑ / ↓ | Jump to the in / out point |
| X or Esc | Clear the in and out points |
| ⌘E | Export the clip |
| ⌘O | Open a video |
| ⇧⌘O | Choose the output folder |
