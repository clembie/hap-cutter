import Foundation

/// Locates the ffmpeg/ffprobe binaries.
///
/// By default: the copies bundled in Contents/Helpers, then HAPCUTTER_FFMPEG_DIR, then Homebrew
/// (the fallbacks matter for `swift run` and the CLI, which have no bundle). If the user picks
/// their own install via `customDirectory`, only that directory is used, so a bad path fails
/// loudly instead of silently using a different ffmpeg.
public enum Tools {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _customDirectory: URL?

    /// Directory holding a user-chosen ffmpeg and ffprobe; nil means built-in.
    public static var customDirectory: URL? {
        get { lock.withLock { _customDirectory } }
        set { lock.withLock { _customDirectory = newValue } }
    }

    public static var bundledDirectory: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers", isDirectory: true)
    }

    public static func url(for name: String) -> URL? {
        let dirs: [URL]
        if let custom = customDirectory {
            dirs = [custom]
        } else {
            var defaults = [bundledDirectory]
            if let env = ProcessInfo.processInfo.environment["HAPCUTTER_FFMPEG_DIR"] {
                defaults.append(URL(fileURLWithPath: env))
            }
            dirs = defaults + ["/opt/homebrew/bin", "/usr/local/bin"].map { URL(fileURLWithPath: $0) }
        }
        return dirs
            .map { $0.appendingPathComponent(name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    public static var ffmpeg: URL? { url(for: "ffmpeg") }
    public static var ffprobe: URL? { url(for: "ffprobe") }

    /// Accepts either a directory or a path to the ffmpeg binary itself; returns the directory.
    public static func directory(fromUserPath path: String) -> URL? {
        let trimmed = (path.trimmingCharacters(in: .whitespaces) as NSString).expandingTildeInPath
        guard !trimmed.isEmpty else { return nil }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: trimmed, isDirectory: &isDir) else { return nil }
        let url = URL(fileURLWithPath: trimmed)
        return isDir.boolValue ? url : url.deletingLastPathComponent()
    }

    public struct Status: Sendable {
        public var ffmpeg: URL?
        public var version: String?
        public var hasFFprobe: Bool
        public var hasHapEncoder: Bool

        public var isUsable: Bool { ffmpeg != nil && hasFFprobe && hasHapEncoder }
    }

    /// Checks the currently selected ffmpeg: present, version, ffprobe alongside, HAP encoder built in.
    public static func status() -> Status {
        guard let ffmpeg else { return Status(ffmpeg: nil, version: nil, hasFFprobe: ffprobe != nil, hasHapEncoder: false) }
        let version = (try? Shell.capture(ffmpeg, ["-hide_banner", "-version"]))
            .flatMap { String(decoding: $0.out, as: UTF8.self).split(separator: "\n").first }
            .map { $0.replacingOccurrences(of: "ffmpeg version ", with: "").split(separator: " ").first.map(String.init) ?? "" }
        let hap = (try? Shell.capture(ffmpeg, ["-hide_banner", "-encoders"]))
            .map { String(decoding: $0.out, as: UTF8.self).contains(" hap ") } ?? false
        return Status(ffmpeg: ffmpeg, version: version, hasFFprobe: ffprobe != nil, hasHapEncoder: hap)
    }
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
            if let dir = Tools.customDirectory {
                return "Couldn't find \(name) in \(dir.path). Check the ffmpeg setting, or switch back to the built-in copy."
            }
            return "Couldn't find \(name). Install it with `brew install ffmpeg`, or set an ffmpeg location."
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
