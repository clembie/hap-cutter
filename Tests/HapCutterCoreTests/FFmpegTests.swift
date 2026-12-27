import Foundation
import Testing
@testable import HapCutterCore

@Suite struct UserPathTests {
    @Test func directoryIsUsedAsIs() {
        let dir = TempDir()
        #expect(Tools.directory(fromUserPath: dir.url.path)?.standardizedFileURL == dir.url.standardizedFileURL)
    }

    @Test func binaryPathGivesItsDirectory() {
        let dir = TempDir()
        let ffmpeg = dir.touch("ffmpeg")
        #expect(Tools.directory(fromUserPath: "  \(ffmpeg.path) ")?.path == dir.url.path)
    }

    @Test func tildeExpands() {
        #expect(Tools.directory(fromUserPath: "~")?.path == NSHomeDirectory())
    }

    @Test(arguments: ["", "   ", "/no/such/place/ffmpeg"])
    func rejects(_ path: String) {
        #expect(Tools.directory(fromUserPath: path) == nil)
    }
}

/// Everything that reads or changes the global ffmpeg selection, run one at a time.
@Suite(.serialized) struct FFmpegTests {
    @Suite struct Lookup {
        @Test func customDirectoryIsTheOnlyPlaceSearched() throws {
            let dir = TempDir()
            let fake = dir.touch("ffmpeg", contents: "#!/bin/sh\nexit 0\n")
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)

            Tools.customDirectory = dir.url
            defer { Tools.customDirectory = nil }

            #expect(Tools.ffmpeg == fake)
            // No ffprobe there: it must not fall back to Homebrew's.
            #expect(Tools.ffprobe == nil)
            #expect(!Tools.status().isUsable)
            #expect(HapCutterError.toolNotFound("ffprobe").errorDescription?.contains(dir.url.path) == true)
        }
    }

    @Suite(.enabled(if: Media.canExport, "needs an ffmpeg with the HAP encoder"))
    struct Exports {
        struct Case: Sendable, CustomTestStringConvertible {
            var name: String
            var file: String
            var encoder: String
            var make: [String]
            var cut: (start: Double, end: Double)
            var options: [String] = []
            var tag: String
            var size: (Int, Int)
            var frames: Int
            var audio: Bool

            var testDescription: String { name }
        }

        static let allCases: [Case] = [
            Case(name: "H.264 MP4, size not a multiple of 4", file: "odd.mp4", encoder: "h264_videotoolbox",
                 make: Media.source(size: "322x238", audio: true)
                    + ["-c:v", "h264_videotoolbox", "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest"],
                 cut: (0.5, 1.5), tag: "Hap1", size: (320, 236), frames: 30, audio: true),
            Case(name: "FFV1 MKV, odd size", file: "odd.mkv", encoder: "ffv1",
                 make: Media.source(size: "321x239") + ["-c:v", "ffv1"],
                 cut: (0, 1), options: ["--format", "hap_q"], tag: "HapY", size: (320, 236), frames: 30, audio: false),
            Case(name: "VP9 MKV", file: "clip.mkv", encoder: "libvpx-vp9",
                 make: Media.source(size: "320x240") + ["-c:v", "libvpx-vp9", "-deadline", "realtime"],
                 cut: (0.4, 1.4), tag: "Hap1", size: (320, 240), frames: 30, audio: false),
            Case(name: "ProRes 4444 with alpha", file: "alpha.mov", encoder: "prores_ks",
                 make: Media.source(size: "320x240", rate: "25", filter: "format=yuva444p10le")
                    + ["-c:v", "prores_ks", "-profile:v", "4444", "-pix_fmt", "yuva444p10le"],
                 cut: (0, 1), options: ["--format", "hap_alpha"], tag: "Hap5", size: (320, 240), frames: 25, audio: false),
            Case(name: "AVI, audio off", file: "clip.avi", encoder: "mpeg4",
                 make: Media.source(size: "320x240", audio: true) + ["-c:v", "mpeg4", "-c:a", "pcm_s16le", "-shortest"],
                 cut: (0.2, 1.2), options: ["--format", "hap_q", "--no-audio"], tag: "HapY", size: (320, 240),
                 frames: 30, audio: false),
            Case(name: "MPEG-2 MXF, scaled and cropped", file: "clip.mxf", encoder: "mpeg2video",
                 make: Media.source(size: "1920x1080", rate: "25", audio: true)
                    + ["-c:v", "mpeg2video", "-b:v", "20M", "-c:a", "pcm_s16le", "-shortest"],
                 cut: (0.5, 1.5), options: ["--size", "641x361"], tag: "Hap1", size: (640, 360), frames: 25, audio: true),
            Case(name: "DNxHR, stretched with Lanczos", file: "dnx.mov", encoder: "dnxhd",
                 make: Media.source(size: "1280x720") + ["-c:v", "dnxhd", "-profile:v", "dnxhr_lb", "-pix_fmt", "yuv422p"],
                 cut: (0, 1), options: ["--size", "500x500", "--stretch", "--lanczos"], tag: "Hap1", size: (500, 500),
                 frames: 30, audio: false),
            Case(name: "Existing HAP Q file", file: "hap.mov", encoder: "hap",
                 make: Media.source(size: "320x240") + ["-c:v", "hap", "-format", "hap_q"],
                 cut: (1, 2), tag: "Hap1", size: (320, 240), frames: 30, audio: false),
            Case(name: "29.97 fps", file: "ntsc.mov", encoder: "mpeg4",
                 make: Media.source(size: "320x240", rate: "30000/1001", seconds: 3, audio: true)
                    + ["-c:v", "mpeg4", "-c:a", "pcm_s16le", "-shortest"],
                 cut: (0, 2), tag: "Hap1", size: (320, 240), frames: 60, audio: true),   // 59.94 frames
            // 30.3 frames long: -t alone would also emit the frame that starts at 1.5 s.
            Case(name: "Out point just past a frame", file: "between.mov", encoder: "mpeg4",
                 make: Media.source(size: "320x240") + ["-c:v", "mpeg4"],
                 cut: (0.5, 1.51), tag: "Hap1", size: (320, 240), frames: 30, audio: false),
        ]
        /// Cases whose fixture this machine can make (VP9 needs Homebrew's ffmpeg).
        static let cases = allCases.filter { Media.generator(for: $0.encoder) != nil }

        @Test(arguments: cases)
        func export(_ c: Case) throws {
            let src = TempDir(), out = TempDir()
            let input = try Media.make(c.file, in: src, encoder: c.encoder, c.make)

            let run = try Media.hapcut([input.path, String(c.cut.start), String(c.cut.end), "--out", out.url.path]
                                       + c.options)
            try #require(run.status == 0, "\(run.output)")

            // Exactly one finished file: no .partial left behind.
            let files = out.contents
            try #require(files.count == 1, "\(files)")
            #expect(files[0].hasSuffix(".mov") && !files[0].hasPrefix("."))

            let p = try Media.probe(out.file(files[0]))
            #expect(p.codecTag == c.tag)
            #expect(p.width == c.size.0 && p.height == c.size.1)
            #expect(p.frames == c.frames)
            if c.audio {
                #expect(p.audioCodecs == ["pcm_s16le"])
                let duration = c.cut.end - c.cut.start
                #expect(abs((p.audioDuration ?? 0) - duration) < 0.05, "audio \(p.audioDuration ?? 0)s")
            } else {
                #expect(p.audioCodecs.isEmpty)
            }
        }

        @Test func probeReadsSourceDetails() throws {
            let dir = TempDir()
            let odd = try Media.make("odd.mp4", in: dir, encoder: "h264_videotoolbox",
                                     Media.source(size: "322x238", audio: true)
                                        + ["-c:v", "h264_videotoolbox", "-c:a", "aac", "-shortest"])
            let info = try Probe.run(odd)
            #expect(info.width == 322 && info.height == 238)
            #expect(info.videoCodec == "h264" && info.hasAudio && !info.hasAlpha)
            #expect(abs(info.frameRate - 30) < 0.001)
            #expect(abs(info.duration - 2) < 0.1)

            let alpha = try Media.make("alpha.mov", in: dir, encoder: "prores_ks",
                                       Media.source(size: "64x64", filter: "format=yuva444p10le")
                                        + ["-c:v", "prores_ks", "-profile:v", "4444", "-pix_fmt", "yuva444p10le"])
            #expect(try Probe.run(alpha).hasAlpha)

            let ntsc = try Media.make("ntsc.mov", in: dir, encoder: "mpeg4",
                                      Media.source(size: "64x64", rate: "30000/1001") + ["-c:v", "mpeg4"])
            #expect(abs(try Probe.run(ntsc).frameRate - 29.97) < 0.001)
        }

        @Test func probeRejectsFilesWithoutVideo() throws {
            let dir = TempDir()
            let wav = try Media.make("tone.wav", in: dir, encoder: "pcm_s16le",
                                     ["-f", "lavfi", "-i", "sine=duration=1"])
            #expect { try Probe.run(wav) } throws: { error in
                if case HapCutterError.noVideoStream = error { return true }
                return false
            }
            let text = dir.touch("notes.mp4", contents: "not a video")
            #expect { try Probe.run(text) } throws: { error in
                if case HapCutterError.probeFailed = error { return true }
                return false
            }
        }

        @Test func repeatedExportsNeverOverwrite() throws {
            let src = TempDir(), out = TempDir()
            let input = try Media.make("clip.mov", in: src, encoder: "mpeg4",
                                       Media.source(size: "320x240") + ["-c:v", "mpeg4"])
            for _ in 0..<2 {
                let run = try Media.hapcut([input.path, "0", "0.5", "--out", out.url.path])
                try #require(run.status == 0, "\(run.output)")
            }
            for _ in 0..<2 {
                let run = try Media.hapcut([input.path, "0", "0.5", "--out", out.url.path, "--name", "kick-{n}"])
                try #require(run.status == 0, "\(run.output)")
            }
            #expect(out.contents == [
                "clip_00m00s000-00m00s500-001.mov", "clip_00m00s000-00m00s500.mov", "kick-001.mov", "kick-002.mov",
            ])
        }

        @Test func failedExportLeavesNothingBehind() async throws {
            let src = TempDir(), out = TempDir()
            let broken = src.touch("broken.mp4", contents: "not a video")
            let clip = ClipSpec(source: broken, start: 0, end: 1)
            let settings = ExportSettings(outputDirectory: out.url)
            await #expect {
                try await Exporter.export(clip: clip, settings: settings, info: .sample(), output: out.file("x.mov"),
                                          process: FFmpegProcess()) { _ in }
            } throws: { error in
                if case HapCutterError.ffmpegFailed = error { return true }
                return false
            }
            #expect(out.contents.isEmpty)
        }

        @Test func cancelledExportLeavesNothingBehind() async throws {
            let src = TempDir(), out = TempDir()
            // A second of 1080p repeated for a minute: several seconds of encoding, from a small fixture.
            let second = try Media.make("one.mov", in: src, encoder: "mpeg4",
                                        Media.source(size: "1920x1080", seconds: 1) + ["-c:v", "mpeg4", "-q:v", "5"])
            let input = src.touch("long.ffconcat",
                                  contents: "ffconcat version 1.0\n" + String(repeating: "file one.mov\n", count: 60))
            let info = try Probe.run(second)
            let clip = ClipSpec(source: input, start: 0, end: 60)
            let settings = ExportSettings(format: .hapQ, outputDirectory: out.url)
            let process = FFmpegProcess()
            let progress = Progress()

            let export = Task {
                try await Exporter.export(clip: clip, settings: settings, info: info, output: out.file("x.mov"),
                                          process: process) { p in progress.update(p) }
            }
            // Cancel once encoding is under way.
            for _ in 0..<200 where progress.value == 0 { try await Task.sleep(for: .milliseconds(20)) }
            process.cancel()

            await #expect {
                try await export.value
            } throws: { error in
                if case HapCutterError.cancelled = error { return true }
                return false
            }
            #expect(progress.value < 1)
            #expect(out.contents.isEmpty)
        }

        @Test(arguments: [
            [String](),
            ["in.mov", "2", "1"],                       // out before in
            ["in.mov", "0", "1", "--format", "dxt9"],
            ["in.mov", "0", "1", "--size", "big"],
            ["in.mov", "zero", "1"],
        ])
        func cliRejectsBadArguments(_ args: [String]) throws {
            let run = try Media.hapcut(args)
            #expect(run.status == 2)
            #expect(run.output.contains("usage: hapcut"))
        }

        @Test func cliReportsUnreadableInput() throws {
            let dir = TempDir()
            let text = dir.touch("notes.mp4", contents: "not a video")
            let run = try Media.hapcut([text.path, "0", "1", "--out", dir.url.path])
            #expect(run.status == 1)
            #expect(run.output.contains("error:"))
            #expect(dir.contents == ["notes.mp4"])
        }
    }
}

/// Latest progress value, written from ffmpeg's reader thread.
final class Progress: @unchecked Sendable {
    private let lock = NSLock()
    private var _value = 0.0
    var value: Double { lock.withLock { _value } }
    func update(_ v: Double) { lock.withLock { _value = v } }
}
