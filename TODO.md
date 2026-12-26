# TODO

Ideas for future work.

- [ ] Create a short User Guide
- [ ] Add a test suite (there is none yet; the app was built against a tight deadline)
  - Unit tests for HapCutterCore's pure logic: `OutputNaming` (tokens, collisions, `{n}`, reserved paths), `Exporter.arguments` and the video filter (sizes, crop/stretch, scaler, audio on/off), `OutputSize.hapSafe`, `TimeFormat` parse/format, `PreviewPlan` choices, `Tools.directory(fromUserPath:)`.
  - CLI integration tests for `hapcut`: generate short test clips with ffmpeg's `testsrc`/`sine` sources (odd sizes, alpha, no audio, several containers), export them, and check the results with ffprobe: codec tag (Hap1/Hap5/HapY), exact frame count, dimensions, audio present or absent, no `.partial` files left, no overwrites.
  - Run them with `swift test`, and before every release.
