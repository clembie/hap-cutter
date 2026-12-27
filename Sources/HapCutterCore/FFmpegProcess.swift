import Foundation

/// One ffmpeg invocation with progress reporting and cancellation.
public final class FFmpegProcess: @unchecked Sendable {
    private let process = Process()
    private let lock = NSLock()
    private var stderrTail = Data()
    private var lineBuffer = Data()
    private var cancelled = false

    public init() {}

    /// `args` should not include `-progress`; it's added here. `onProgress` (0...1) is called off the main thread.
    public func run(_ args: [String], duration: Double, onProgress: @escaping @Sendable (Double) -> Void) async throws {
        guard let ffmpeg = Tools.ffmpeg else { throw HapCutterError.toolNotFound("ffmpeg") }
        process.executableURL = ffmpeg
        process.arguments = ["-hide_banner", "-nostdin", "-v", "error", "-progress", "pipe:1", "-nostats"] + args
        process.standardInput = FileHandle.nullDevice
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err

        out.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if !data.isEmpty { self.consumeProgress(data, duration: duration, onProgress: onProgress) }
        }
        err.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            self.lock.lock()
            self.stderrTail.append(data)
            if self.stderrTail.count > 8192 { self.stderrTail = Data(self.stderrTail.suffix(8192)) }
            self.lock.unlock()
        }

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { p in
                out.fileHandleForReading.readabilityHandler = nil
                err.fileHandleForReading.readabilityHandler = nil
                self.lock.lock()
                let wasCancelled = self.cancelled
                let log = String(decoding: self.stderrTail, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                self.lock.unlock()
                if wasCancelled {
                    cont.resume(throwing: HapCutterError.cancelled)
                } else if p.terminationStatus == 0 {
                    cont.resume()
                } else {
                    cont.resume(throwing: HapCutterError.ffmpegFailed(status: p.terminationStatus, log: log))
                }
            }
            do { try process.run() } catch { cont.resume(throwing: error) }
        }
    }

    public func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
        if process.isRunning { process.terminate() }
    }

    private func consumeProgress(_ data: Data, duration: Double, onProgress: (Double) -> Void) {
        lock.lock()
        lineBuffer.append(data)
        var lines: [String] = []
        while let nl = lineBuffer.firstIndex(of: UInt8(ascii: "\n")) {
            lines.append(String(decoding: lineBuffer[lineBuffer.startIndex..<nl], as: UTF8.self))
            lineBuffer.removeSubrange(lineBuffer.startIndex...nl)
        }
        // ffmpeg still writes progress=end when stopped; a cancelled export isn't complete.
        let wasCancelled = cancelled
        lock.unlock()
        guard !wasCancelled else { return }

        for line in lines {
            if line.hasPrefix("out_time_us="), duration > 0,
               let us = Double(line.dropFirst("out_time_us=".count)) {
                onProgress(min(max(us / 1_000_000 / duration, 0), 1))
            } else if line == "progress=end" {
                onProgress(1)
            }
        }
    }
}
