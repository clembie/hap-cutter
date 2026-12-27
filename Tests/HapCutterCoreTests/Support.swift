import Foundation
@testable import HapCutterCore

extension MediaInfo {
    static func sample(width: Int = 1920, height: Int = 1080, fps: Double = 30, codec: String = "h264",
                       pixelFormat: String = "yuv420p", stream: Int = 0, audio: Bool = true,
                       duration: Double = 10) -> MediaInfo {
        MediaInfo(duration: duration, width: width, height: height, frameRate: fps, videoCodec: codec,
                  pixelFormat: pixelFormat, videoStreamIndex: stream, hasAudio: audio)
    }
}

/// A fresh empty directory, deleted when the last reference goes away.
final class TempDir {
    let url: URL

    init() {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("HapCutterTests-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    func file(_ name: String) -> URL { url.appendingPathComponent(name) }

    @discardableResult
    func touch(_ name: String, contents: String = "") -> URL {
        let u = file(name)
        try! contents.write(to: u, atomically: true, encoding: .utf8)
        return u
    }

    /// Every entry, hidden ones included, sorted.
    var contents: [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).sorted()
    }
}

/// Splits ffmpeg-style arguments on whitespace (no quoting; test strings don't need it).
func words(_ s: String) -> [String] { s.split(separator: " ").map(String.init) }

/// The argument following `flag`, or nil.
func value(after flag: String, in args: [String]) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}
