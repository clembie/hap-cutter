import AVKit
import HapCutterCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: AppModel
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            viewer
            ScrubBar(model: model)
                .frame(height: 36)
            TransportBar(model: model)
            Divider()
            // Drag the seam to give the settings (and their paths) more room.
            HSplitView {
                SettingsPanel(model: model)
                    .frame(minWidth: 350, idealWidth: 420, maxWidth: 900)
                QueuePanel(queue: model.queue)
                    .frame(minWidth: 280)
            }
            .frame(height: 340)
        }
        .navigationTitle(model.source?.lastPathComponent ?? "Hap Cutter")
        .navigationSubtitle(subtitle)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.open(url)
            return true
        } isTargeted: { isDropTargeted = $0 }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.accentColor, lineWidth: 4)
                    .allowsHitTesting(false)
            }
        }
    }

    private var subtitle: String {
        guard let info = model.info else { return "" }
        var parts = ["\(info.width)×\(info.height)", String(format: "%.2f", info.frameRate).replacingOccurrences(of: ".00", with: "") + " fps", info.videoCodec]
        if model.isUsingPreviewCopy { parts.append("preview copy") }
        return parts.joined(separator: " · ")
    }

    private var viewer: some View {
        ZStack {
            Color.black
            PlayerView(player: model.player)
            if model.source == nil {
                VStack(spacing: 8) {
                    Image(systemName: "film.stack")
                        .font(.system(size: 48))
                    Text("Drop a video here, or press ⌘O")
                        .font(.title3)
                }
                .foregroundStyle(.secondary)
            } else if let status = model.status {
                VStack(spacing: 10) {
                    Text(status)
                    if let p = model.statusProgress {
                        ProgressView(value: p).frame(width: 240)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            } else if let error = model.errorMessage {
                Text(error)
                    .foregroundStyle(.red)
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                    .padding()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {}
}

struct ScrubBar: View {
    var model: AppModel

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let duration = max(model.duration, 0.001)
            let x = { (t: Double) in CGFloat(t / duration) * width }

            ZStack(alignment: .leading) {
                Rectangle().fill(Color(white: 0.16))
                if model.hasRange {
                    Rectangle()
                        .fill(Color.accentColor.opacity(0.35))
                        .frame(width: max(x(model.rangeEnd) - x(model.rangeStart), 1))
                        .offset(x: x(model.rangeStart))
                }
                if let i = model.inPoint {
                    Rectangle().fill(Color.accentColor).frame(width: 2).offset(x: x(i))
                }
                if let o = model.outPoint {
                    Rectangle().fill(Color.accentColor).frame(width: 2).offset(x: x(o) - 2)
                }
                Rectangle()
                    .fill(.white)
                    .frame(width: 2)
                    .offset(x: x(model.currentTime) - 1)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    model.scrub(to: Double(value.location.x / width) * duration)
                }
            )
        }
    }
}

struct TransportBar: View {
    var model: AppModel

    var body: some View {
        HStack(spacing: 14) {
            Button { model.togglePlay() } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill").frame(width: 16)
            }
            .help("Play/Pause (Space) · J/K/L shuttle · ←/→ step (⇧ ×10)")

            Text(tc(model.currentTime)).modifier(Mono())
            Text("/ \(tc(model.duration))").modifier(Mono()).foregroundStyle(.secondary)

            Divider().frame(height: 18)

            Button("In") { model.markIn() }.help("Set in (I) · go to in (↑ or ⇧I)")
            Text(model.inPoint.map(tc) ?? "--:--:--:--").modifier(Mono())
            Button("Out") { model.markOut() }.help("Set out (O) · go to out (↓ or ⇧O)")
            Text(model.outPoint.map(tc) ?? "--:--:--:--").modifier(Mono())
            Text(String(format: "%.3f s · %d frames", model.rangeEnd - model.rangeStart, frameCount))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .fixedSize()
                .help("Clip duration")
            Button { model.clearRange() } label: { Image(systemName: "xmark.circle") }
                .buttonStyle(.borderless)
                .help("Clear in/out (X)")
            Toggle("Loop", isOn: Bindable(model).loopRange)
                .fixedSize()
                .help("Loop playback between in and out")

            Spacer(minLength: 0)

            Button("Export Clip") { model.exportClip() }
                .keyboardShortcut("e")
                .buttonStyle(.borderedProminent)
                .fixedSize()
                .disabled(model.info == nil)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .disabled(model.source == nil)
    }

    private var frameCount: Int {
        Int(((model.rangeEnd - model.rangeStart) * model.fps).rounded())
    }

    private func tc(_ t: Double) -> String { TimeFormat.timecode(t, fps: model.fps) }

}

private struct Mono: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(.body, design: .monospaced))
            .lineLimit(1)
            .fixedSize()
    }
}

struct SettingsPanel: View {
    @Bindable var model: AppModel
    @FocusState private var editingText: Bool

    private let labelWidth: CGFloat = 52

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 10) {
                row("Format") {
                    Picker("Format", selection: $model.format) {
                        ForEach(HapFormat.allCases) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                if model.format == .hapAlpha, let info = model.info, !info.hasAlpha {
                    hint("This source has no alpha channel.", color: .orange)
                }
                row("Size") {
                    Picker("Size", selection: $model.sizePreset) {
                        ForEach(SizePreset.allCases) { Text($0.displayName).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    if model.sizePreset == .custom {
                        dimensionField($model.customWidth)
                        Text("×").fixedSize()
                        dimensionField($model.customHeight)
                    }
                }
                row("Fit") {
                    Picker("Fit", selection: $model.scaleMode) {
                        ForEach(ScaleMode.allCases) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .help("Crop: fill the frame and trim the overflow. Stretch: squash to fit.")
                    Picker("Scaler", selection: $model.scaleAlgorithm) {
                        ForEach(ScaleAlgorithm.allCases) { Text($0.displayName).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    .padding(.leading, 10)
                    .help("Bicubic: default. Lanczos: sharper, especially when upscaling.")
                }
                .disabled(model.sizePreset == .source)
                row("Audio") {
                    Toggle("Include (PCM)", isOn: $model.includeAudio)
                    Text("Chunks").padding(.leading, 16)
                    Stepper("\(model.chunks)", value: $model.chunks, in: 1...64)
                        .help("Split frames into chunks so VJ apps can decode on multiple threads")
                }
                row("Name") {
                    TextField(OutputNaming.defaultTemplate, text: $model.nameTemplate)
                        .focused($editingText)
                        .onSubmit { editingText = false }
                        .help("Tokens are replaced when exporting. Without {n}, clashing names get -001, -002…")
                    Menu {
                        ForEach(OutputNaming.tokens, id: \.token) { item in
                            Button("\(item.token)  \(item.description)") { model.nameTemplate += item.token }
                        }
                        Divider()
                        Button("Reset to Default") { model.nameTemplate = OutputNaming.defaultTemplate }
                    } label: {
                        Image(systemName: "curlybraces")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Insert a token")
                }
                hint(model.nextOutputName.map { "→ \($0)" } ?? "→ load a video to preview the name")
                row("Output") {
                    Text(model.outputDirectory.path(percentEncoded: false)
                        .replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                        .lineLimit(1)
                        .truncationMode(.head)  // the end of a path is the informative part
                        .textSelection(.enabled)
                        .foregroundStyle(.secondary)
                        .help(model.outputDirectory.path)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Choose…") { model.chooseOutputDirectory() }
                    Button { model.revealOutputDirectory() } label: { Image(systemName: "folder") }
                        .help("Open in Finder")
                }
                row("ffmpeg") {
                    Toggle("Built-in", isOn: $model.useBuiltInFFmpeg)
                        .fixedSize()
                        .help("Use the ffmpeg bundled with Hap Cutter")
                    TextField("/opt/homebrew/bin/ffmpeg", text: $model.customFFmpegPath)
                        .truncationMode(.head)
                        .focused($editingText)
                        .onSubmit { editingText = false }
                        .disabled(model.useBuiltInFFmpeg)
                        .help(model.customFFmpegPath.isEmpty
                              ? "Path to an ffmpeg binary, or the folder containing ffmpeg and ffprobe"
                              : model.customFFmpegPath)
                    Button("Choose…") { model.chooseFFmpeg() }
                }
                hint(ffmpegStatus.text, color: ffmpegStatus.isError ? .red : .secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    /// A labelled settings row whose content stretches to the panel width.
    private func row<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Text(label).frame(width: labelWidth, alignment: .trailing)
            HStack(spacing: 6) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// A caption aligned under a row's content.
    private func hint(_ text: String, color: Color = .secondary) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(color)
            .lineLimit(1)
            .truncationMode(.middle)
            .help(text)
            .padding(.leading, labelWidth + 10)
    }

    private var ffmpegStatus: (text: String, isError: Bool) {
        guard let status = model.ffmpegStatus else { return ("Checking ffmpeg…", false) }
        guard let ffmpeg = status.ffmpeg else {
            return model.useBuiltInFFmpeg
                ? ("No ffmpeg found. Install it with `brew install ffmpeg`.", true)
                : ("No ffmpeg at that location.", true)
        }
        if !status.hasFFprobe { return ("ffprobe not found next to ffmpeg.", true) }
        if !status.hasHapEncoder { return ("This ffmpeg can't encode HAP (it was built without Snappy).", true) }
        let version = status.version.map { "ffmpeg \($0)" } ?? "ffmpeg"
        let dir = ffmpeg.deletingLastPathComponent().path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        if model.useBuiltInFFmpeg {
            return ffmpeg.path.hasPrefix(Tools.bundledDirectory.path)
                ? ("Built-in \(version)", false)
                : ("Using \(version) in \(dir) (this build has no built-in copy)", false)
        }
        return ("Using \(version) in \(dir)", false)
    }

    /// Return drops focus so the transport keys (Space, I, O…) work again.
    private func dimensionField(_ value: Binding<Int>) -> some View {
        TextField("", value: value, format: .number.grouping(.never))
            .frame(width: 56)
            .multilineTextAlignment(.trailing)
            .focused($editingText)
            .onSubmit { editingText = false }
            .help("Rounded down to a multiple of 4 (required by HAP)")
    }
}

struct QueuePanel: View {
    var queue: ExportQueue

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Exports").font(.headline)
                Spacer()
                Button("Clear Finished") { queue.clearFinished() }
                    .disabled(!queue.jobs.contains { !$0.isActive })
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            if queue.jobs.isEmpty {
                Text("Mark in (I) and out (O), then ⌘E to export.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(queue.jobs) { job in
                                JobRow(job: job, queue: queue)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .id(job.id)
                                Divider().padding(.leading, 12)
                            }
                        }
                    }
                    // New exports go on top; keep them in view.
                    .onChange(of: queue.jobs.first?.id) { _, id in
                        if let id { withAnimation { proxy.scrollTo(id, anchor: .top) } }
                    }
                }
            }
        }
    }
}

struct JobRow: View {
    var job: ExportJob
    var queue: ExportQueue

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(job.output.lastPathComponent).lineLimit(1).truncationMode(.middle)
                if case .failed(let message) = job.state {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                        .textSelection(.enabled)
                } else {
                    Text(job.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            switch job.state {
            case .queued:
                Text("Queued").foregroundStyle(.secondary)
            case .running(let p):
                ProgressView(value: p).frame(width: 120)
            case .done:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .failed(let message):
                Label("Failed", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .help(message)
            case .cancelled:
                Text("Cancelled").foregroundStyle(.secondary)
            }
            if job.isActive {
                Button { queue.cancel(job) } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless)
                    .help("Cancel")
            } else if job.state == .done {
                Button { NSWorkspace.shared.activateFileViewerSelecting([job.output]) } label: {
                    Image(systemName: "magnifyingglass")
                }
                .buttonStyle(.borderless)
                .help("Show in Finder")
            }
        }
    }
}
