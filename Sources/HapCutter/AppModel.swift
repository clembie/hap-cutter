import AppKit
import AVFoundation
import HapCutterCore
import Observation
import UniformTypeIdentifiers

enum SizePreset: String, CaseIterable, Identifiable {
    case source, hd720, hd1080, uhd4k, custom

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .source: return "Source"
        case .hd720: return "1280×720"
        case .hd1080: return "1920×1080"
        case .uhd4k: return "3840×2160"
        case .custom: return "Custom"
        }
    }
}

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    // Source
    var source: URL?
    var info: MediaInfo?
    var isUsingPreviewCopy = false
    var status: String?
    var statusProgress: Double?
    var errorMessage: String?

    // Playback (times are seconds in the source file)
    let player = AVPlayer()
    var currentTime: Double = 0
    var rate: Float = 0
    var inPoint: Double?
    var outPoint: Double?
    var loopRange = true

    // Export settings, persisted
    var format: HapFormat { didSet { defaults.set(format.rawValue, forKey: "format") } }
    var includeAudio: Bool { didSet { defaults.set(includeAudio, forKey: "includeAudio") } }
    var chunks: Int { didSet { defaults.set(chunks, forKey: "chunks") } }
    var outputDirectory: URL { didSet { defaults.set(outputDirectory.path, forKey: "outputDirectory") } }
    var sizePreset: SizePreset { didSet { defaults.set(sizePreset.rawValue, forKey: "sizePreset") } }
    var customWidth: Int { didSet { defaults.set(customWidth, forKey: "customWidth") } }
    var customHeight: Int { didSet { defaults.set(customHeight, forKey: "customHeight") } }
    var scaleMode: ScaleMode { didSet { defaults.set(scaleMode.rawValue, forKey: "scaleMode") } }
    var useBuiltInFFmpeg: Bool {
        didSet { defaults.set(useBuiltInFFmpeg, forKey: "useBuiltInFFmpeg"); applyFFmpegSetting() }
    }
    var customFFmpegPath: String {
        didSet { defaults.set(customFFmpegPath, forKey: "customFFmpegPath"); applyFFmpegSetting() }
    }
    /// Result of checking the selected ffmpeg; nil while checking.
    var ffmpegStatus: Tools.Status?
    var nameTemplate: String { didSet { defaults.set(nameTemplate, forKey: "nameTemplate") } }
    var scaleAlgorithm: ScaleAlgorithm { didSet { defaults.set(scaleAlgorithm.rawValue, forKey: "scaleAlgorithm") } }

    /// nil means keep the source resolution.
    var outputSize: OutputSize? {
        switch sizePreset {
        case .source: return nil
        case .hd720: return OutputSize(width: 1280, height: 720)
        case .hd1080: return OutputSize(width: 1920, height: 1080)
        case .uhd4k: return OutputSize(width: 3840, height: 2160)
        case .custom: return OutputSize(width: customWidth, height: customHeight).hapSafe
        }
    }

    let queue = ExportQueue()

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var ffmpegCheckTask: Task<Void, Never>?
    @ObservationIgnored private var previewProcess: FFmpegProcess?
    @ObservationIgnored private var itemStatusObservation: NSKeyValueObservation?
    @ObservationIgnored private var rateObservation: NSKeyValueObservation?
    @ObservationIgnored private var seekTarget: CMTime?
    @ObservationIgnored private var isSeeking = false

    var duration: Double { info?.duration ?? 0 }
    var fps: Double { info?.frameRate ?? 30 }
    var frameDuration: Double { 1 / fps }
    var rangeStart: Double { inPoint ?? 0 }
    var rangeEnd: Double { outPoint ?? duration }
    var hasRange: Bool { inPoint != nil || outPoint != nil }
    var isPlaying: Bool { rate != 0 }

    init() {
        format = HapFormat(rawValue: defaults.string(forKey: "format") ?? "") ?? .hap
        includeAudio = defaults.object(forKey: "includeAudio") as? Bool ?? true
        chunks = defaults.object(forKey: "chunks") as? Int ?? 8
        let moviesDir = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0]
        outputDirectory = defaults.string(forKey: "outputDirectory").map { URL(fileURLWithPath: $0) }
            ?? moviesDir.appendingPathComponent("Hap Cutter", isDirectory: true)
        sizePreset = SizePreset(rawValue: defaults.string(forKey: "sizePreset") ?? "") ?? .source
        customWidth = defaults.object(forKey: "customWidth") as? Int ?? 1920
        customHeight = defaults.object(forKey: "customHeight") as? Int ?? 1080
        scaleMode = ScaleMode(rawValue: defaults.string(forKey: "scaleMode") ?? "") ?? .crop
        scaleAlgorithm = ScaleAlgorithm(rawValue: defaults.string(forKey: "scaleAlgorithm") ?? "") ?? .bicubic
        nameTemplate = defaults.string(forKey: "nameTemplate") ?? OutputNaming.defaultTemplate
        useBuiltInFFmpeg = defaults.object(forKey: "useBuiltInFFmpeg") as? Bool ?? true
        customFFmpegPath = defaults.string(forKey: "customFFmpegPath") ?? ""
        applyFFmpegSetting()

        player.actionAtItemEnd = .pause
        player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 60), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.playerTimeChanged(time.seconds) }
        }
        rateObservation = player.observe(\.rate) { [weak self] player, _ in
            let rate = player.rate
            Task { @MainActor in self?.rate = rate }
        }
    }

    // MARK: Loading

    func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .audiovisualContent]
            + ["mkv", "mxf", "avi", "webm"].compactMap { UTType(filenameExtension: $0) }
        panel.allowsOtherFileTypes = true
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }

    func open(_ url: URL) {
        loadTask?.cancel()
        previewProcess?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        itemStatusObservation = nil
        source = url
        info = nil
        inPoint = nil
        outPoint = nil
        currentTime = 0
        errorMessage = nil
        isUsingPreviewCopy = false
        setStatus("Reading file…")

        loadTask = Task {
            do {
                let info = try await Task.detached { try Probe.run(url) }.value
                guard source == url else { return }
                self.info = info
                let plan = Preview.plan(for: url, info: info)
                if case .direct = plan {
                    play(url, fallbackOnFailure: true)
                } else {
                    play(try await makePreview(plan), fallbackOnFailure: false)
                }
            } catch HapCutterError.cancelled {
            } catch {
                guard source == url else { return }
                setStatus(nil)
                errorMessage = error.localizedDescription
            }
        }
    }

    private func play(_ url: URL, fallbackOnFailure: Bool) {
        setStatus(nil)
        isUsingPreviewCopy = url != source
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        seek(to: 0)
        // Some .mov/.mp4 files claim a native codec but AVFoundation still can't decode them.
        itemStatusObservation = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in self?.playbackFailed(item, fallback: fallbackOnFailure) }
        }
    }

    private func playbackFailed(_ item: AVPlayerItem, fallback: Bool) {
        guard player.currentItem === item, let source else { return }
        guard fallback else {
            errorMessage = item.error?.localizedDescription ?? "Couldn't play preview."
            return
        }
        loadTask = Task {
            do {
                play(try await makePreview(.transcode), fallbackOnFailure: false)
            } catch HapCutterError.cancelled {
            } catch {
                guard self.source == source else { return }
                setStatus(nil)
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Builds (or reuses) a cached preview copy, falling back from remux to transcode.
    private func makePreview(_ plan: PreviewPlan) async throws -> URL {
        guard let source, let info else { throw HapCutterError.cancelled }
        let cache = Preview.cacheURL(for: source, plan: plan)
        if FileManager.default.fileExists(atPath: cache.path) { return cache }
        try FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
        let temp = cache.appendingPathExtension("partial")
        defer { try? FileManager.default.removeItem(at: temp) }

        setStatus(plan == .remux ? "Preparing preview…" : "Building preview copy…", progress: 0)
        let process = FFmpegProcess()
        previewProcess = process
        do {
            try await process.run(Preview.arguments(plan: plan, source: source, info: info, output: temp),
                                  duration: info.duration) { p in
                Task { @MainActor in self.statusProgress = p }
            }
        } catch HapCutterError.ffmpegFailed where plan == .remux {
            return try await makePreview(.transcode)
        }
        try FileManager.default.moveItem(at: temp, to: cache)
        return cache
    }

    private func setStatus(_ text: String?, progress: Double? = nil) {
        status = text
        statusProgress = progress
    }

    // MARK: Transport

    private func playerTimeChanged(_ t: Double) {
        guard t.isFinite, !isSeeking else { return }
        let previous = currentTime
        currentTime = t
        if loopRange, hasRange, rate > 0, previous >= rangeStart, previous < rangeEnd, t >= rangeEnd {
            seek(to: rangeStart)
        }
    }

    /// Frame-accurate seek that coalesces rapid requests (scrubbing) instead of queueing them.
    func seek(to t: Double) {
        let clamped = min(max(t, 0), max(duration - frameDuration, 0))
        currentTime = clamped
        seekTarget = CMTime(seconds: clamped, preferredTimescale: 90_000)
        if !isSeeking { performPendingSeek() }
    }

    private func performPendingSeek() {
        guard let target = seekTarget else { return }
        seekTarget = nil
        isSeeking = true
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                self?.isSeeking = false
                self?.performPendingSeek()
            }
        }
    }

    func scrub(to t: Double) {
        if isPlaying { player.pause() }
        seek(to: t)
    }

    var currentFrame: Int { Int((currentTime * fps).rounded()) }

    func step(_ frames: Int) {
        player.pause()
        seek(to: Double(currentFrame + frames) / fps)
    }

    func togglePlay() {
        if isPlaying {
            player.pause()
        } else {
            if currentTime >= duration - frameDuration * 1.5 || (loopRange && hasRange && currentTime >= rangeEnd) {
                seek(to: rangeStart)
            }
            player.rate = 1
        }
    }

    /// J/K/L shuttle: repeated J or L doubles speed up to 8x.
    func shuttle(_ direction: Int) {
        guard player.currentItem != nil else { return }
        if direction == 0 { player.pause(); return }
        if direction < 0, player.currentItem?.canPlayReverse == false { step(-1); return }
        let current = player.rate
        let sameDirection = (direction > 0 && current > 0) || (direction < 0 && current < 0)
        player.rate = sameDirection ? max(min(current * 2, 8), -8) : Float(direction)
    }

    // MARK: In / out

    func markIn() {
        let t = Double(currentFrame) / fps
        inPoint = t
        if let out = outPoint, out <= t { outPoint = nil }
    }

    /// Out is inclusive of the frame under the playhead.
    func markOut() {
        let t = min(Double(currentFrame + 1) / fps, duration)
        outPoint = t
        if let i = inPoint, i >= t { inPoint = nil }
    }

    func goToIn() { player.pause(); seek(to: rangeStart) }
    func goToOut() { player.pause(); seek(to: rangeEnd - frameDuration) }

    func clearRange() {
        inPoint = nil
        outPoint = nil
    }

    // MARK: Export

    private var exportSettings: ExportSettings {
        ExportSettings(format: format, includeAudio: includeAudio, chunks: chunks,
                       size: outputSize, scaleMode: scaleMode, scaleAlgorithm: scaleAlgorithm,
                       nameTemplate: nameTemplate, outputDirectory: outputDirectory)
    }

    private var currentClip: ClipSpec? {
        guard let source, rangeEnd - rangeStart >= frameDuration / 2 else { return nil }
        return ClipSpec(source: source, start: rangeStart, end: rangeEnd)
    }

    /// The filename the next export would get, for the preview under the Name field.
    var nextOutputName: String? {
        guard let clip = currentClip, let info else { return nil }
        return OutputNaming.url(for: clip, settings: exportSettings, info: info, reserved: queue.reservedPaths)
            .lastPathComponent
    }

    func exportClip() {
        guard let clip = currentClip, let info else { NSSound.beep(); return }
        queue.enqueue(clip, settings: exportSettings, info: info)
    }

    func chooseOutputDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use Folder"
        panel.directoryURL = outputDirectory
        if panel.runModal() == .OK, let url = panel.url { outputDirectory = url }
    }

    // MARK: ffmpeg location

    private func applyFFmpegSetting() {
        if useBuiltInFFmpeg {
            Tools.customDirectory = nil
        } else {
            // An unresolvable path still counts as a custom choice, so it fails visibly.
            Tools.customDirectory = Tools.directory(fromUserPath: customFFmpegPath)
                ?? URL(fileURLWithPath: (customFFmpegPath as NSString).expandingTildeInPath)
        }
        ffmpegStatus = nil
        ffmpegCheckTask?.cancel()
        ffmpegCheckTask = Task {
            try? await Task.sleep(for: .milliseconds(300))  // debounce typing
            guard !Task.isCancelled else { return }
            let status = await Task.detached { Tools.status() }.value
            guard !Task.isCancelled else { return }
            ffmpegStatus = status
        }
    }

    func chooseFFmpeg() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.treatsFilePackagesAsDirectories = true
        panel.showsHiddenFiles = true
        panel.prompt = "Use ffmpeg"
        panel.message = "Choose an ffmpeg binary, or the folder containing ffmpeg and ffprobe."
        panel.directoryURL = Tools.directory(fromUserPath: customFFmpegPath)
            ?? URL(fileURLWithPath: "/opt/homebrew/bin")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        customFFmpegPath = url.path
        useBuiltInFFmpeg = false
    }

    func revealOutputDirectory() {
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        NSWorkspace.shared.open(outputDirectory)
    }

    // MARK: Keys

    /// Returns true if the key was handled. Ignored while typing in a text field.
    func handleKey(_ event: NSEvent) -> Bool {
        if event.window?.firstResponder is NSText {
            // Esc leaves the text field; everything else is typing.
            guard event.keyCode == 53 else { return false }
            event.window?.makeFirstResponder(nil)
            return true
        }
        let mods = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard mods.isSubset(of: [.shift]) else { return false }
        let shift = mods.contains(.shift)

        switch event.keyCode {
        case 49: togglePlay()                     // space
        case 123: step(shift ? -10 : -1)          // left
        case 124: step(shift ? 10 : 1)            // right
        case 126: goToIn()                        // up
        case 125: goToOut()                       // down
        case 115: player.pause(); seek(to: 0)     // home
        case 119: player.pause(); seek(to: duration) // end
        case 53: clearRange()                     // esc
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "i": shift ? goToIn() : markIn()
            case "o": shift ? goToOut() : markOut()
            case "j": shuttle(-1)
            case "k": shuttle(0)
            case "l": shuttle(1)
            case "x": clearRange()
            default: return false
            }
        }
        return true
    }
}
