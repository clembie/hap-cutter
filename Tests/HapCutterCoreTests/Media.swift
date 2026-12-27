import Foundation
@testable import HapCutterCore

/// Test clips made with ffmpeg's generators, plus ffprobe and hapcut helpers.
enum Media {
    /// The ffmpeg the tests export with: Homebrew's, or `HAPCUTTER_FFMPEG_DIR` (e.g. build/ffmpeg/bin).
    static let status = Tools.status()
    static var canExport: Bool { status.isUsable }

    static let packageRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The hapcut binary `swift test` built alongside the test bundle.
    static let hapcut: URL? = {
        let dirs = Bundle.allBundles.map { $0.bundleURL.deletingLastPathComponent() }
            + [packageRoot.appendingPathComponent(".build/debug")]
        return dirs.map { $0.appendingPathComponent("hapcut") }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }()

    /// An ffmpeg that has `encoder`, for making fixtures: the selected one, else Homebrew's.
    /// (The bundled LGPL build has no VP9 encoder, but it can decode VP9.)
    static func generator(for encoder: String) -> URL? {
        let candidates = [Tools.ffmpeg, URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")].compactMap { $0 }
        return candidates.first { ffmpeg in
            guard let r = try? Shell.capture(ffmpeg, ["-hide_banner", "-encoders"]) else { return false }
            return String(decoding: r.out, as: UTF8.self).contains(" \(encoder) ")
        }
    }

    struct Failure: Error, CustomStringConvertible {
        var description: String
    }

    /// Runs the generator ffmpeg with `args` (output path appended) and returns the file.
    static func make(_ name: String, in dir: TempDir, encoder: String, _ args: [String]) throws -> URL {
        guard let ffmpeg = generator(for: encoder) else { throw Failure(description: "no ffmpeg with \(encoder)") }
        let out = dir.file(name)
        let r = try Shell.capture(ffmpeg, ["-hide_banner", "-nostdin", "-v", "error", "-y"] + args + [out.path])
        guard r.status == 0 else {
            throw Failure(description: "making \(name) failed: \(String(decoding: r.err, as: UTF8.self))")
        }
        return out
    }

    /// `testsrc2` video (and optionally a `sine` tone) of the given size, rate and length.
    static func source(size: String, rate: String = "30", seconds: Double = 2, filter: String? = nil,
                       audio: Bool = false) -> [String] {
        var video = "testsrc2=size=\(size):rate=\(rate):duration=\(seconds)"
        if let filter { video += ",\(filter)" }
        var args = ["-f", "lavfi", "-i", video]
        if audio { args += ["-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=\(seconds)"] }
        return args
    }

    struct Probed {
        var codecTag: String
        var width: Int
        var height: Int
        var frames: Int
        var audioCodecs: [String]
        var audioDuration: Double?
    }

    /// Decodes every frame to count them exactly.
    static func probe(_ url: URL) throws -> Probed {
        guard let ffprobe = Tools.ffprobe else { throw Failure(description: "no ffprobe") }
        let r = try Shell.capture(ffprobe, [
            "-v", "error", "-count_frames", "-print_format", "json",
            "-show_entries", "stream=codec_type,codec_name,codec_tag_string,width,height,nb_read_frames,duration",
            url.path,
        ])
        guard r.status == 0 else { throw Failure(description: String(decoding: r.err, as: UTF8.self)) }

        struct Output: Decodable { var streams: [Stream] }
        struct Stream: Decodable {
            var codec_type: String
            var codec_name: String?
            var codec_tag_string: String?
            var width: Int?
            var height: Int?
            var nb_read_frames: String?
            var duration: String?
        }
        let streams = try JSONDecoder().decode(Output.self, from: r.out).streams
        guard let v = streams.first(where: { $0.codec_type == "video" }) else {
            throw Failure(description: "no video stream in \(url.lastPathComponent)")
        }
        let audio = streams.filter { $0.codec_type == "audio" }
        return Probed(codecTag: v.codec_tag_string ?? "", width: v.width ?? 0, height: v.height ?? 0,
                      frames: Int(v.nb_read_frames ?? "") ?? -1,
                      audioCodecs: audio.compactMap(\.codec_name),
                      audioDuration: audio.first?.duration.flatMap(Double.init))
    }

    /// Runs the hapcut CLI.
    static func hapcut(_ args: [String]) throws -> (status: Int32, output: String) {
        guard let hapcut else { throw Failure(description: "hapcut binary not found next to the test bundle") }
        let r = try Shell.capture(hapcut, args)
        return (r.status, String(decoding: r.out + r.err, as: UTF8.self))
    }
}
