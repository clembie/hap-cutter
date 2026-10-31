import AppKit
import HapCutterCore
import Observation

@MainActor @Observable
final class ExportJob: Identifiable {
    enum State: Equatable {
        case queued
        case running(Double)
        case done
        case failed(String)
        case cancelled
    }

    let id = UUID()
    let clip: ClipSpec
    let settings: ExportSettings
    let info: MediaInfo
    let output: URL
    var state: State = .queued
    @ObservationIgnored let process = FFmpegProcess()

    init(clip: ClipSpec, settings: ExportSettings, info: MediaInfo, output: URL) {
        self.clip = clip
        self.settings = settings
        self.info = info
        self.output = output
    }

    var summary: String {
        var parts = [settings.format.displayName]
        if let size = settings.size?.hapSafe {
            parts.append("\(size.width)×\(size.height) \(settings.scaleMode.displayName.lowercased()), \(settings.scaleAlgorithm.rawValue)")
        }
        if settings.includeAudio && info.hasAudio { parts.append("audio") }
        return parts.joined(separator: " · ")
    }

    var isActive: Bool {
        switch state {
        case .queued, .running: return true
        default: return false
        }
    }
}

/// Runs exports one at a time in the background (the HAP encoder is already multithreaded).
@MainActor @Observable
final class ExportQueue {
    var jobs: [ExportJob] = []
    @ObservationIgnored private var isRunning = false

    var hasActiveJobs: Bool { jobs.contains { $0.isActive } }

    func enqueue(_ clip: ClipSpec, settings: ExportSettings, info: MediaInfo) {
        let pending = Set(jobs.filter(\.isActive).map(\.output))
        var output = Exporter.outputURL(for: clip, in: settings.outputDirectory)
        var n = 2
        let stem = output.deletingPathExtension().lastPathComponent
        while pending.contains(output) {
            output = settings.outputDirectory.appendingPathComponent("\(stem)_\(n).mov")
            n += 1
        }
        jobs.insert(ExportJob(clip: clip, settings: settings, info: info, output: output), at: 0)
        runNext()
    }

    func cancel(_ job: ExportJob) {
        switch job.state {
        case .queued: job.state = .cancelled
        case .running: job.process.cancel()
        default: break
        }
    }

    func cancelAll() { jobs.forEach(cancel) }

    func clearFinished() { jobs.removeAll { !$0.isActive } }

    private func runNext() {
        guard !isRunning, let job = jobs.last(where: { $0.state == .queued }) else { return }
        isRunning = true
        job.state = .running(0)
        Task {
            do {
                try await Exporter.export(clip: job.clip, settings: job.settings, info: job.info,
                                          output: job.output, process: job.process) { p in
                    Task { @MainActor in
                        if case .running = job.state { job.state = .running(p) }
                    }
                }
                job.state = .done
            } catch HapCutterError.cancelled {
                job.state = .cancelled
            } catch {
                job.state = .failed(error.localizedDescription)
            }
            isRunning = false
            runNext()
        }
    }
}
