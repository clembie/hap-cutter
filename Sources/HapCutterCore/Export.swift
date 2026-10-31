import Foundation

public enum HapFormat: String, CaseIterable, Codable, Sendable, Identifiable {
    case hap
    case hapAlpha = "hap_alpha"
    case hapQ = "hap_q"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .hap: return "HAP"
        case .hapAlpha: return "HAP Alpha"
        case .hapQ: return "HAP Q"
        }
    }
}

/// How the source fills a fixed output size.
public enum ScaleMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case crop      // scale to cover, trim the overflow (centered)
    case stretch   // scale to exactly the output size, ignoring aspect

    public var id: String { rawValue }
    public var displayName: String { self == .crop ? "Crop" : "Stretch" }
}

/// ffmpeg scaler used when resizing.
public enum ScaleAlgorithm: String, CaseIterable, Codable, Sendable, Identifiable {
    case bicubic
    case lanczos   // sharper, slightly slower

    public var id: String { rawValue }
    public var displayName: String { self == .bicubic ? "Bicubic" : "Lanczos" }
}

public struct OutputSize: Codable, Sendable, Hashable {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    /// DXT textures need dimensions divisible by 4.
    public var hapSafe: OutputSize {
        OutputSize(width: max(width / 4 * 4, 4), height: max(height / 4 * 4, 4))
    }
}

public struct ExportSettings: Codable, Sendable {
    public var format: HapFormat = .hap
    public var includeAudio: Bool = true
    public var chunks: Int = 8
    /// nil keeps the source resolution.
    public var size: OutputSize?
    public var scaleMode: ScaleMode = .crop
    public var scaleAlgorithm: ScaleAlgorithm = .bicubic
    public var outputDirectory: URL

    public init(format: HapFormat = .hap, includeAudio: Bool = true, chunks: Int = 8,
                size: OutputSize? = nil, scaleMode: ScaleMode = .crop,
                scaleAlgorithm: ScaleAlgorithm = .bicubic, outputDirectory: URL) {
        self.format = format
        self.includeAudio = includeAudio
        self.chunks = chunks
        self.size = size
        self.scaleMode = scaleMode
        self.scaleAlgorithm = scaleAlgorithm
        self.outputDirectory = outputDirectory
    }
}

/// A region of a source file, in seconds from the start of the file.
public struct ClipSpec: Sendable {
    public var source: URL
    public var start: Double
    public var end: Double

    public init(source: URL, start: Double, end: Double) {
        self.source = source
        self.start = start
        self.end = end
    }

    public var duration: Double { max(end - start, 0) }
}

public enum Exporter {
    /// ffmpeg arguments (minus progress/logging flags) for a HAP export.
    public static func arguments(clip: ClipSpec, settings: ExportSettings, info: MediaInfo, output: URL) -> [String] {
        var args = ["-y"]
        if clip.start > 0 { args += ["-ss", seconds(clip.start)] }
        args += ["-i", clip.source.path, "-t", seconds(clip.duration)]
        args += ["-map", "0:\(info.videoStreamIndex)"]
        // Exact frame count so loops are the length you marked, not one partial frame longer.
        if info.frameRate > 0 {
            args += ["-frames:v", String(max(Int((clip.duration * info.frameRate).rounded()), 1))]
        }

        if let filter = videoFilter(settings: settings, info: info) {
            args += ["-vf", filter]
        }
        args += ["-c:v", "hap", "-format", settings.format.rawValue,
                 "-chunks", String(min(max(settings.chunks, 1), 64)), "-compressor", "snappy"]

        if settings.includeAudio && info.hasAudio {
            args += ["-map", "0:a:0", "-c:a", "pcm_s16le"]
        } else {
            args += ["-an"]
        }
        args += ["-sn", "-dn", "-map_metadata", "-1", "-f", "mov", output.path]
        return args
    }

    static func videoFilter(settings: ExportSettings, info: MediaInfo) -> String? {
        guard let size = settings.size?.hapSafe else {
            // Source size: DXT needs multiples of 4, so trim the odd pixels rather than scale.
            let aligned = info.width % 4 == 0 && info.height % 4 == 0
            return aligned ? nil : "crop=trunc(iw/4)*4:trunc(ih/4)*4"
        }
        let (w, h) = (size.width, size.height)
        let flags = "flags=\(settings.scaleAlgorithm.rawValue)"
        switch settings.scaleMode {
        case .stretch:
            return "scale=\(w):\(h):\(flags),setsar=1"
        case .crop:
            return "scale=\(w):\(h):force_original_aspect_ratio=increase:\(flags),crop=\(w):\(h),setsar=1"
        }
    }

    /// e.g. "clip_01m02s500-01m08s000.mov", de-duplicated within `directory`.
    public static func outputURL(for clip: ClipSpec, in directory: URL) -> URL {
        let base = clip.source.deletingPathExtension().lastPathComponent
        let stem = "\(base)_\(stamp(clip.start))-\(stamp(clip.end))"
        var url = directory.appendingPathComponent(stem + ".mov")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(stem)_\(n).mov")
            n += 1
        }
        return url
    }

    /// Encodes to a hidden temp file next to the destination, then renames it into place,
    /// so watch folders / VJ apps never see a half-written clip.
    public static func export(
        clip: ClipSpec, settings: ExportSettings, info: MediaInfo, output: URL,
        process: FFmpegProcess, onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        let temp = output.deletingLastPathComponent().appendingPathComponent(".\(output.lastPathComponent).partial")
        defer { try? fm.removeItem(at: temp) }
        let args = arguments(clip: clip, settings: settings, info: info, output: temp)
        try await process.run(args, duration: clip.duration, onProgress: onProgress)
        if fm.fileExists(atPath: output.path) { try fm.removeItem(at: output) }
        try fm.moveItem(at: temp, to: output)
    }

    static func seconds(_ t: Double) -> String { String(format: "%.6f", t) }

    static func stamp(_ t: Double) -> String {
        let ms = Int((t * 1000).rounded())
        return String(format: "%02dm%02ds%03d", ms / 60_000, (ms / 1000) % 60, ms % 1000)
    }
}

public enum TimeFormat {
    /// HH:MM:SS:FF at the given frame rate.
    public static func timecode(_ t: Double, fps: Double) -> String {
        let rate = max(Int(fps.rounded()), 1)
        let frames = Int((max(t, 0) * fps).rounded(.down))
        let totalSeconds = frames / rate
        return String(format: "%02d:%02d:%02d:%02d",
                      totalSeconds / 3600, (totalSeconds / 60) % 60, totalSeconds % 60, frames % rate)
    }

    /// Parses "83.5", "1:23.5" or "0:01:23.5" into seconds.
    public static func parse(_ s: String) -> Double? {
        var total = 0.0
        for part in s.split(separator: ":", omittingEmptySubsequences: false) {
            guard let v = Double(part) else { return nil }
            total = total * 60 + v
        }
        return total
    }
}
