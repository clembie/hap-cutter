import Foundation
import Testing
@testable import HapCutterCore

@Suite struct PreviewTests {
    @Test(arguments: [
        ("a.mov", "h264", PreviewPlan.direct),
        ("a.MP4", "hevc", .direct),
        ("a.m4v", "prores", .direct),
        ("a.mkv", "h264", .remux),
        ("a.avi", "mjpeg", .remux),
        ("a.mkv", "vp9", .transcode),
        ("a.mov", "hap", .transcode),
        ("a.mxf", "mpeg2video", .transcode),
        ("a.mov", "dnxhd", .transcode),
    ])
    func plan(_ file: String, _ codec: String, _ expected: PreviewPlan) {
        #expect(Preview.plan(for: URL(fileURLWithPath: "/x/\(file)"), info: .sample(codec: codec)) == expected)
    }

    @Test func directNeedsNoArguments() {
        #expect(Preview.arguments(plan: .direct, source: URL(fileURLWithPath: "/a.mov"), info: .sample(),
                                  output: URL(fileURLWithPath: "/p.mov")).isEmpty)
    }

    @Test func remuxCopiesVideoAndTagsHEVC() {
        let out = URL(fileURLWithPath: "/p.mov")
        let h264 = Preview.arguments(plan: .remux, source: URL(fileURLWithPath: "/a.mkv"), info: .sample(), output: out)
        #expect(value(after: "-c:v", in: h264) == "copy")
        #expect(!h264.contains("-tag:v"))
        let hevc = Preview.arguments(plan: .remux, source: URL(fileURLWithPath: "/a.mkv"),
                                     info: .sample(codec: "hevc"), output: out)
        #expect(value(after: "-tag:v", in: hevc) == "hvc1")
        #expect(hevc.last == out.path)
    }

    @Test func transcodeMakesAnH264Proxy() {
        let a = Preview.arguments(plan: .transcode, source: URL(fileURLWithPath: "/a.mkv"),
                                  info: .sample(codec: "vp9", stream: 1), output: URL(fileURLWithPath: "/p.mov"))
        #expect(value(after: "-c:v", in: a) == "h264_videotoolbox")
        #expect(a.contains("0:1"))
        #expect(a.contains("0:a:0?"))   // audio is optional
    }

    @Test func cacheKeyTracksTheFile() throws {
        let dir = TempDir()
        let src = dir.touch("clip.mkv", contents: "one")
        let first = Preview.cacheURL(for: src, plan: .remux)
        #expect(first == Preview.cacheURL(for: src, plan: .remux))
        #expect(first != Preview.cacheURL(for: src, plan: .transcode))
        #expect(first.path.hasSuffix(".mov"))
        #expect(first.deletingLastPathComponent().path.hasSuffix("Caches/HapCutter/previews"))

        try "a longer file".write(to: src, atomically: true, encoding: .utf8)
        #expect(Preview.cacheURL(for: src, plan: .remux) != first)
    }
}
