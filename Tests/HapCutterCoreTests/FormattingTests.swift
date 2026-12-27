import Foundation
import Testing
@testable import HapCutterCore

@Suite struct OutputSizeTests {
    @Test(arguments: [
        (1920, 1080, 1920, 1080),
        (1921, 1083, 1920, 1080),
        (322, 238, 320, 236),
        (2, 3, 4, 4),     // never below one DXT block
        (0, 0, 4, 4),
    ])
    func hapSafe(_ w: Int, _ h: Int, _ ew: Int, _ eh: Int) {
        #expect(OutputSize(width: w, height: h).hapSafe == OutputSize(width: ew, height: eh))
    }
}

@Suite struct TimeFormatTests {
    @Test(arguments: [
        ("83.5", 83.5), ("1:23.5", 83.5), ("0:01:23.5", 83.5), ("1:00:00", 3600.0), ("0", 0.0), ("90", 90.0),
    ])
    func parses(_ s: String, _ expected: Double) {
        #expect(TimeFormat.parse(s) == expected)
    }

    @Test(arguments: ["", "abc", "1::2", "1:2a", ":"])
    func rejects(_ s: String) {
        #expect(TimeFormat.parse(s) == nil)
    }

    @Test(arguments: [
        (0.0, 30.0, "00:00:00:00"),
        (61.5, 30.0, "00:01:01:15"),
        (3661.0, 25.0, "01:01:01:00"),
        (-1.0, 30.0, "00:00:00:00"),
        (1.0, 30000.0 / 1001, "00:00:00:29"),
        (0.5, 0.0, "00:00:00:00"),
    ])
    func timecode(_ t: Double, _ fps: Double, _ expected: String) {
        #expect(TimeFormat.timecode(t, fps: fps) == expected)
    }
}

@Suite struct ProbeParsingTests {
    @Test func frameRates() {
        #expect(abs(Probe.parseRate("30000/1001")! - 29.97) < 0.001)
        #expect(Probe.parseRate("25/1") == 25)
        #expect(Probe.parseRate("0/0") == nil)
        #expect(Probe.parseRate("30") == nil)
        #expect(Probe.parseRate(nil) == nil)
    }

    @Test(arguments: [("yuva444p12le", true), ("rgba", true), ("gbrap", true), ("bgra", true),
                      ("yuv420p", false), ("rgb0", false), ("", false)])
    func alpha(_ pixelFormat: String, _ expected: Bool) {
        #expect(MediaInfo.sample(pixelFormat: pixelFormat).hasAlpha == expected)
    }
}
