import Foundation

/// AVPlayer can't open everything ffmpeg can. For those files we play a preview copy
/// and still encode exports from the original.
public enum PreviewPlan: Sendable {
    case direct      // AVFoundation plays the original
    case remux       // codec is fine, container isn't: copy streams into .mov
    case transcode   // fast low-res H.264 proxy
}

public enum Preview {
    static let nativeCodecs: Set<String> = ["h264", "hevc", "prores", "mjpeg"]
    static let nativeContainers: Set<String> = ["mov", "mp4", "m4v"]

    public static func plan(for url: URL, info: MediaInfo) -> PreviewPlan {
        guard nativeCodecs.contains(info.videoCodec) else { return .transcode }
        return nativeContainers.contains(url.pathExtension.lowercased()) ? .direct : .remux
    }

    /// Stable cache location keyed on path, size and modification date.
    public static func cacheURL(for url: URL, plan: PreviewPlan) -> URL {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let mtime = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        // Swift's Hasher is seeded per launch, so use FNV-1a for a stable key.
        let key = fnv1a("\(url.path)|\(size)|\(mtime)|\(plan)")
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("HapCutter/previews", isDirectory: true)
        return dir.appendingPathComponent(String(format: "%016llx.mov", key))
    }

    public static func arguments(plan: PreviewPlan, source: URL, info: MediaInfo, output: URL) -> [String] {
        var args = ["-y", "-i", source.path, "-map", "0:\(info.videoStreamIndex)", "-map", "0:a:0?"]
        switch plan {
        case .direct:
            return []
        case .remux:
            args += ["-c:v", "copy"]
            if info.videoCodec == "hevc" { args += ["-tag:v", "hvc1"] }
        case .transcode:
            args += ["-vf", "scale=-2:'trunc(min(720,ih)/2)*2'", "-pix_fmt", "yuv420p",
                     "-c:v", "h264_videotoolbox", "-b:v", "8M", "-g", "12"]
        }
        args += ["-c:a", "aac", "-b:a", "192k", "-sn", "-dn", "-f", "mov", output.path]
        return args
    }

    private static func fnv1a(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return h
    }
}
