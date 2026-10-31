import Foundation

/// Locates the ffmpeg/ffprobe binaries. This is the single place to change when
/// ffmpeg gets bundled into the app (drop binaries in Contents/Resources/bin).
public enum Tools {
    public static func url(for name: String) -> URL? {
        var dirs: [URL] = []
        if let resources = Bundle.main.resourceURL {
            dirs.append(resources.appendingPathComponent("bin"))
        }
        if let env = ProcessInfo.processInfo.environment["HAPCUTTER_FFMPEG_DIR"] {
            dirs.append(URL(fileURLWithPath: env))
        }
        dirs += ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"].map { URL(fileURLWithPath: $0) }
        return dirs
            .map { $0.appendingPathComponent(name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    public static var ffmpeg: URL? { url(for: "ffmpeg") }
    public static var ffprobe: URL? { url(for: "ffprobe") }
}

public enum HapCutterError: LocalizedError {
    case toolNotFound(String)
    case probeFailed(String)
    case noVideoStream
    case ffmpegFailed(status: Int32, log: String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .toolNotFound(let name):
            return "Couldn't find \(name). Install it with `brew install ffmpeg`."
        case .probeFailed(let log):
            return "Couldn't read this file: \(log)"
        case .noVideoStream:
            return "This file has no video stream."
        case .ffmpegFailed(let status, let log):
            return "ffmpeg failed (exit \(status)): \(log)"
        case .cancelled:
            return "Cancelled."
        }
    }
}
