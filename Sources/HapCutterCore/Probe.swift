import Foundation

public struct MediaInfo: Sendable {
    public var duration: Double
    public var width: Int
    public var height: Int
    public var frameRate: Double
    public var videoCodec: String
    public var pixelFormat: String
    public var videoStreamIndex: Int
    public var hasAudio: Bool

    public var hasAlpha: Bool {
        ["yuva", "gbrap", "ya", "rgba", "bgra", "argb", "abgr"].contains { pixelFormat.hasPrefix($0) }
    }
}

public enum Probe {
    public static func run(_ url: URL) throws -> MediaInfo {
        guard let ffprobe = Tools.ffprobe else { throw HapCutterError.toolNotFound("ffprobe") }
        let result = try Shell.capture(ffprobe, [
            "-v", "error", "-print_format", "json", "-show_format", "-show_streams", url.path,
        ])
        guard result.status == 0 else {
            throw HapCutterError.probeFailed(String(decoding: result.err, as: UTF8.self))
        }
        let parsed = try JSONDecoder().decode(Output.self, from: result.out)

        guard let video = parsed.streams.first(where: { $0.codec_type == "video" && $0.disposition?.attached_pic != 1 })
        else { throw HapCutterError.noVideoStream }

        let duration = Double(parsed.format?.duration ?? "") ?? Double(video.duration ?? "") ?? 0
        let fps = parseRate(video.avg_frame_rate) ?? parseRate(video.r_frame_rate) ?? 30
        return MediaInfo(
            duration: duration,
            width: video.width ?? 0,
            height: video.height ?? 0,
            frameRate: fps,
            videoCodec: video.codec_name ?? "unknown",
            pixelFormat: video.pix_fmt ?? "",
            videoStreamIndex: video.index,
            hasAudio: parsed.streams.contains { $0.codec_type == "audio" }
        )
    }

    /// "30000/1001" -> 29.97; nil for "0/0".
    static func parseRate(_ s: String?) -> Double? {
        guard let parts = s?.split(separator: "/"), parts.count == 2,
              let n = Double(parts[0]), let d = Double(parts[1]), n > 0, d > 0 else { return nil }
        return n / d
    }

    private struct Output: Decodable {
        var streams: [Stream]
        var format: Format?
    }
    private struct Stream: Decodable {
        var index: Int
        var codec_type: String?
        var codec_name: String?
        var width: Int?
        var height: Int?
        var pix_fmt: String?
        var avg_frame_rate: String?
        var r_frame_rate: String?
        var duration: String?
        var disposition: Disposition?
    }
    private struct Disposition: Decodable {
        var attached_pic: Int?
    }
    private struct Format: Decodable {
        var duration: String?
    }
}

enum Shell {
    static func capture(_ exe: URL, _ args: [String]) throws -> (status: Int32, out: Data, err: Data) {
        let p = Process()
        p.executableURL = exe
        p.arguments = args
        p.standardInput = FileHandle.nullDevice
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        try p.run()
        // Drain stderr concurrently so a chatty process can't deadlock on a full pipe.
        var errData = Data()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            errData = err.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        p.waitUntilExit()
        return (p.terminationStatus, outData, errData)
    }
}
