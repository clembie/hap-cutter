import Foundation
import Testing
@testable import HapCutterCore

@Suite struct OutputNamingTests {
    let dir = TempDir()
    let info = MediaInfo.sample(width: 1918, height: 1078, fps: 30)

    func settings(_ template: String, format: HapFormat = .hap, size: OutputSize? = nil) -> ExportSettings {
        ExportSettings(format: format, size: size, nameTemplate: template, outputDirectory: dir.url)
    }

    func clip(_ start: Double = 62.5, _ end: Double = 67.25) -> ClipSpec {
        ClipSpec(source: URL(fileURLWithPath: "/footage/My Clip.mp4"), start: start, end: end)
    }

    func name(_ template: String, clip: ClipSpec? = nil, format: HapFormat = .hap, size: OutputSize? = nil,
              reserved: Set<String> = []) -> String {
        OutputNaming.url(for: clip ?? self.clip(), settings: settings(template, format: format, size: size),
                         info: info, reserved: reserved).lastPathComponent
    }

    @Test func defaultTemplate() {
        #expect(name(OutputNaming.defaultTemplate) == "My Clip_01m02s500-01m07s250.mov")
    }

    @Test func blankTemplateFallsBackToDefault() {
        #expect(name("   ") == "My Clip_01m02s500-01m07s250.mov")
    }

    @Test func tokens() {
        // 4.75 s at 30 fps is 142.5 frames, which rounds to 143.
        #expect(name("{frames} {seconds} {format}", format: .hapQ) == "143 4.75 hap_q.mov")
    }

    @Test func sizeTokenIsHapSafe() {
        // Source size is rounded down to multiples of 4, as the export crops it.
        #expect(name("{size}") == "1916x1076.mov")
        #expect(name("{size}", size: OutputSize(width: 1281, height: 723)) == "1280x720.mov")
    }

    @Test func unsafeCharactersAreReplaced() {
        #expect(name("a/b:c") == "a-b-c.mov")
        #expect(name("..{source}") == "My Clip.mov")
        #expect(name("...") == "My Clip.mov")
    }

    @Test(arguments: [(5.0, "5"), (4.75, "4.75"), (1 / 30.0, "0.033"), (0.5, "0.5"), (10.1, "10.1")])
    func seconds(_ t: Double, _ expected: String) {
        #expect(OutputNaming.seconds(t) == expected)
    }

    @Test(arguments: [(0.0, "00m00s000"), (61.001, "01m01s001"), (59.9996, "01m00s000"), (3723.25, "62m03s250")])
    func stamp(_ t: Double, _ expected: String) {
        #expect(OutputNaming.stamp(t) == expected)
    }

    @Test func collisionAppendsCounter() {
        dir.touch("take.mov")
        #expect(name("take") == "take-001.mov")
        dir.touch("take-001.mov")
        #expect(name("take") == "take-002.mov")
    }

    @Test func counterTokenIsAlwaysFilled() {
        #expect(name("kick-{n}") == "kick-001.mov")
    }

    @Test func counterTokenFillsFirstGap() {
        dir.touch("kick-001.mov")
        dir.touch("kick-003.mov")
        #expect(name("kick-{n}") == "kick-002.mov")
    }

    @Test func reservedPathsCountAsTaken() {
        // Queued exports reserve lowercased paths; APFS is case-insensitive.
        let reserved: Set = [dir.file("take.mov").path.lowercased(), dir.file("take-001.mov").path.lowercased()]
        #expect(name("Take", reserved: reserved) == "Take-002.mov")
    }

    @Test func existingFilesAreNeverChosen() {
        for template in ["take", "kick-{n}", OutputNaming.defaultTemplate] {
            for _ in 0..<3 {
                let url = OutputNaming.url(for: clip(), settings: settings(template), info: info)
                #expect(!FileManager.default.fileExists(atPath: url.path))
                dir.touch(url.lastPathComponent)
            }
        }
        #expect(dir.contents.count == 9)
    }
}
