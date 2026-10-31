import Foundation

/// Builds output filenames from a template such as "{source}_{in}-{out}" or "kick-{n}".
public enum OutputNaming {
    public static let defaultTemplate = "{source}_{in}-{out}"

    public static let tokens: [(token: String, description: String)] = [
        ("{source}", "Source file name"),
        ("{in}", "In point, e.g. 01m02s500"),
        ("{out}", "Out point"),
        ("{frames}", "Clip length in frames"),
        ("{seconds}", "Clip length in seconds, e.g. 4.75"),
        ("{format}", "hap, hap_alpha or hap_q"),
        ("{size}", "Output size, e.g. 1920x1080"),
        ("{n}", "Counter: 001, 002…"),
    ]

    /// First free name in the output directory. With `{n}` the counter is always filled in;
    /// otherwise "-001", "-002"… is appended only when the name is taken.
    /// `reserved` holds lowercased paths already claimed by queued exports.
    public static func url(for clip: ClipSpec, settings: ExportSettings, info: MediaInfo,
                           reserved: Set<String> = []) -> URL {
        let dir = settings.outputDirectory
        let base = expand(settings.nameTemplate, clip: clip, settings: settings, info: info)
        let url = { (name: String) in dir.appendingPathComponent(name + ".mov") }
        let taken = { (name: String) in
            let u = url(name)
            return reserved.contains(u.path.lowercased()) || FileManager.default.fileExists(atPath: u.path)
        }
        let numbered = { (n: Int) -> String in
            let counter = String(format: "%03d", n)
            return base.contains("{n}") ? base.replacingOccurrences(of: "{n}", with: counter) : "\(base)-\(counter)"
        }

        if !base.contains("{n}") && !taken(base) { return url(base) }
        var n = 1
        while taken(numbered(n)) { n += 1 }
        return url(numbered(n))
    }

    /// Expands every token except `{n}` and makes the result filesystem-safe.
    static func expand(_ template: String, clip: ClipSpec, settings: ExportSettings, info: MediaInfo) -> String {
        let trimmed = template.trimmingCharacters(in: .whitespaces)
        let size = settings.size?.hapSafe
            ?? OutputSize(width: info.width / 4 * 4, height: info.height / 4 * 4)
        let values = [
            "{source}": clip.source.deletingPathExtension().lastPathComponent,
            "{in}": stamp(clip.start),
            "{out}": stamp(clip.end),
            "{frames}": String(Int((clip.duration * info.frameRate).rounded())),
            "{seconds}": seconds(clip.duration),
            "{format}": settings.format.rawValue,
            "{size}": "\(size.width)x\(size.height)",
        ]
        var name = trimmed.isEmpty ? defaultTemplate : trimmed
        for (token, value) in values { name = name.replacingOccurrences(of: token, with: value) }
        name = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        while name.hasPrefix(".") { name.removeFirst() }  // no hidden files
        return name.isEmpty ? values["{source}"]! : name
    }

    /// Up to millisecond precision without trailing zeros: 4.75, 5, 0.033.
    static func seconds(_ t: Double) -> String {
        var s = String(format: "%.3f", t)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    static func stamp(_ t: Double) -> String {
        let ms = Int((t * 1000).rounded())
        return String(format: "%02dm%02ds%03d", ms / 60_000, (ms / 1000) % 60, ms % 1000)
    }
}
