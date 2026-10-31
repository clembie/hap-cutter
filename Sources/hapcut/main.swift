import Foundation
import HapCutterCore

let usage = """
usage: hapcut <input> <start> <end> [--format hap|hap_alpha|hap_q] [--no-audio] [--chunks N] [--size WxH [--stretch] [--lanczos]] [--name TEMPLATE] [--out DIR]
       times: seconds (83.5) or m:ss (1:23.5) or h:mm:ss
"""

var positional: [String] = []
var settings = ExportSettings(outputDirectory: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
var args = CommandLine.arguments.dropFirst().makeIterator()
while let a = args.next() {
    switch a {
    case "--format":
        guard let v = args.next(), let f = HapFormat(rawValue: v) else { print(usage); exit(2) }
        settings.format = f
    case "--no-audio": settings.includeAudio = false
    case "--chunks": settings.chunks = Int(args.next() ?? "") ?? settings.chunks
    case "--size":
        let dims = (args.next() ?? "").split(separator: "x").compactMap { Int($0) }
        guard dims.count == 2 else { print(usage); exit(2) }
        settings.size = OutputSize(width: dims[0], height: dims[1])
    case "--stretch": settings.scaleMode = .stretch
    case "--lanczos": settings.scaleAlgorithm = .lanczos
    case "--name": settings.nameTemplate = args.next() ?? ""
    case "--out": settings.outputDirectory = URL(fileURLWithPath: args.next() ?? ".")
    default: positional.append(a)
    }
}
guard positional.count == 3,
      let start = TimeFormat.parse(positional[1]), let end = TimeFormat.parse(positional[2]), end > start
else { print(usage); exit(2) }

let source = URL(fileURLWithPath: positional[0])
do {
    let info = try Probe.run(source)
    print("\(info.width)x\(info.height) \(String(format: "%.3f", info.frameRate))fps \(info.videoCodec)/\(info.pixelFormat) audio=\(info.hasAudio) preview=\(Preview.plan(for: source, info: info))")
    let clip = ClipSpec(source: source, start: start, end: end)
    let output = OutputNaming.url(for: clip, settings: settings, info: info)
    let began = Date()
    try await Exporter.export(clip: clip, settings: settings, info: info, output: output, process: FFmpegProcess()) { p in
        FileHandle.standardError.write(String(format: "\r%5.1f%%", p * 100).data(using: .utf8)!)
    }
    print(String(format: "\nwrote %@ in %.1fs", output.path, Date().timeIntervalSince(began)))
} catch {
    print("\nerror: \(error.localizedDescription)")
    exit(1)
}
