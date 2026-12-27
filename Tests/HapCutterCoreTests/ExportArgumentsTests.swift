import Foundation
import Testing
@testable import HapCutterCore

@Suite struct ExportArgumentsTests {
    let source = URL(fileURLWithPath: "/footage/in.mp4")
    let output = URL(fileURLWithPath: "/out/.clip.mov.partial")

    func args(start: Double = 0, end: Double = 2, info: MediaInfo = .sample(),
              _ configure: (inout ExportSettings) -> Void = { _ in }) -> [String] {
        var settings = ExportSettings(outputDirectory: URL(fileURLWithPath: "/out"))
        configure(&settings)
        return Exporter.arguments(clip: ClipSpec(source: source, start: start, end: end),
                                  settings: settings, info: info, output: output)
    }

    @Test func seeksBeforeInputOnlyWhenNeeded() {
        #expect(!args(start: 0).contains("-ss"))
        let a = args(start: 1.5, end: 3)
        #expect(value(after: "-ss", in: a) == "1.500000")
        #expect(a.firstIndex(of: "-ss")! < a.firstIndex(of: "-i")!)
        #expect(value(after: "-i", in: a) == source.path)
        #expect(value(after: "-t", in: a) == "1.500000")
    }

    @Test(arguments: [
        (30.0, 0.0, 2.0, "60"),
        (30000.0 / 1001, 0.0, 10.0, "300"),    // 299.7 frames
        (24000.0 / 1001, 1.0, 2.0, "24"),      // 23.976
        (25.0, 5.0, 5.001, "1"),               // never zero frames
    ])
    func exactFrameCount(_ fps: Double, _ start: Double, _ end: Double, _ frames: String) {
        #expect(value(after: "-frames:v", in: args(start: start, end: end, info: .sample(fps: fps))) == frames)
    }

    @Test func unknownFrameRateOmitsFrameLimit() {
        #expect(!args(info: .sample(fps: 0)).contains("-frames:v"))
    }

    @Test func mapsTheProbedVideoStream() {
        #expect(value(after: "-map", in: args(info: .sample(stream: 2))) == "0:2")
    }

    @Test(arguments: HapFormat.allCases)
    func encoder(_ format: HapFormat) {
        let a = args { $0.format = format }
        #expect(value(after: "-c:v", in: a) == "hap")
        #expect(value(after: "-format", in: a) == format.rawValue)
        #expect(value(after: "-compressor", in: a) == "snappy")
    }

    @Test(arguments: [(0, "1"), (8, "8"), (64, "64"), (100, "64")])
    func chunksAreClamped(_ chunks: Int, _ expected: String) {
        #expect(value(after: "-chunks", in: args { $0.chunks = chunks }) == expected)
    }

    @Test func audio() {
        let with = args()
        #expect(with.contains("0:a:0"))
        #expect(value(after: "-c:a", in: with) == "pcm_s16le")
        #expect(!with.contains("-an"))

        let off = args { $0.includeAudio = false }
        #expect(off.contains("-an") && !off.contains("-c:a"))

        let none = args(info: .sample(audio: false))
        #expect(none.contains("-an") && !none.contains("-c:a"))
    }

    @Test func outputIsAMovWithoutExtraStreamsOrMetadata() {
        let a = args()
        #expect(a.suffix(3) == ["-f", "mov", output.path])
        #expect(a.contains("-sn") && a.contains("-dn"))
        #expect(value(after: "-map_metadata", in: a) == "-1")
        #expect(a.first == "-y")
    }

    @Test func sourceSizeAlignedNeedsNoFilter() {
        #expect(!args(info: .sample(width: 1920, height: 1080)).contains("-vf"))
    }

    @Test(arguments: [(1918, 1080), (1920, 1078), (321, 239)])
    func sourceSizeUnalignedIsCropped(_ w: Int, _ h: Int) {
        #expect(value(after: "-vf", in: args(info: .sample(width: w, height: h))) == "crop=trunc(iw/4)*4:trunc(ih/4)*4")
    }

    @Test func cropFillsTheFrame() {
        let a = args { $0.size = OutputSize(width: 1280, height: 720) }
        #expect(value(after: "-vf", in: a)
            == "scale=1280:720:force_original_aspect_ratio=increase:flags=bicubic,crop=1280:720,setsar=1")
    }

    @Test func stretchWithLanczos() {
        let a = args {
            $0.size = OutputSize(width: 1000, height: 1000)
            $0.scaleMode = .stretch
            $0.scaleAlgorithm = .lanczos
        }
        #expect(value(after: "-vf", in: a) == "scale=1000:1000:flags=lanczos,setsar=1")
    }

    @Test func chosenSizeIsRoundedToMultiplesOf4() {
        let a = args { $0.size = OutputSize(width: 1283, height: 721); $0.scaleMode = .stretch }
        #expect(value(after: "-vf", in: a) == "scale=1280:720:flags=bicubic,setsar=1")
    }
}
