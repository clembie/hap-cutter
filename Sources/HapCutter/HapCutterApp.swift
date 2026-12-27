import AppKit
import SwiftUI

@main
struct HapCutterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    init() {
        // Before AppModel reads any settings.
        migrateLegacyDefaults()
    }

    var body: some Scene {
        Window("Hap Cutter", id: "main") {
            ContentView(model: .shared)
                .frame(minWidth: 900, minHeight: 640)
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Hap Cutter") { showAboutPanel() }
                CheckForUpdatesButton(updater: .shared)
            }
            CommandGroup(replacing: .help) {
                Button("Hap Cutter Help") { openURL(helpURL) }
                Button("Report a Problem…") { openURL(reportProblemURL()) }
                Button("Suggest an Idea…") { openURL(URL(string: "\(repoURL)/issues/new?template=idea.yml")!) }
            }
            CommandGroup(replacing: .newItem) {
                Button("Open…") { AppModel.shared.showOpenPanel() }
                    .keyboardShortcut("o")
            }
            CommandMenu("Clip") {
                Button("Export Clip") { AppModel.shared.exportClip() }
                    .keyboardShortcut("e")
                Button("Choose Output Folder…") { AppModel.shared.chooseOutputDirectory() }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
            }
        }
    }
}

private let repoURL = "https://github.com/clembie/hap-cutter"
/// Always the latest guide on main, so fixes reach every installed version.
private let helpURL = URL(string: "\(repoURL)/blob/main/USER_GUIDE.md")!

/// New bug report on GitHub, with the version fields of the issue form filled in.
private func reportProblemURL() -> URL {
    let info = Bundle.main.infoDictionary ?? [:]
    let version = [info["CFBundleShortVersionString"], info["CFBundleVersion"].map { "(\($0))" }]
        .compactMap { $0.map { "\($0)" } }.joined(separator: " ")
    var components = URLComponents(string: "\(repoURL)/issues/new")!
    components.queryItems = [
        URLQueryItem(name: "template", value: "bug_report.yml"),
        URLQueryItem(name: "version", value: version.isEmpty ? "development build" : version),
        URLQueryItem(name: "macos", value: ProcessInfo.processInfo.operatingSystemVersionString),
    ]
    return components.url!
}

private func openURL(_ url: URL) {
    NSWorkspace.shared.open(url)
}

/// Up to 0.2 the bundle ID (and so the preferences domain) was `local.hapcutter`. Copies those
/// settings, including Sparkle's, into the current domain once. The old domain is left alone.
private func migrateLegacyDefaults() {
    let defaults = UserDefaults.standard
    let doneKey = "migratedLegacyDefaults"
    guard Bundle.main.bundleIdentifier != "local.hapcutter", !defaults.bool(forKey: doneKey) else { return }
    defaults.set(true, forKey: doneKey)
    guard let legacy = defaults.persistentDomain(forName: "local.hapcutter") else { return }
    for (key, value) in legacy where defaults.object(forKey: key) == nil {
        defaults.set(value, forKey: key)
    }
}

/// Standard About panel with credits for the bundled ffmpeg/Snappy and the icon artwork.
@MainActor private func showAboutPanel() {
    let body: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
        .foregroundColor: NSColor.labelColor,
    ]
    let credits = NSMutableAttributedString()
    func add(_ text: String, link: String? = nil) {
        var attrs = body
        if let link, let url = URL(string: link) { attrs[.link] = url }
        credits.append(NSAttributedString(string: text, attributes: attrs))
    }
    add("Icon based on ")
    add("razor blade artwork", link: "https://www.vecteezy.com/vector-art/40259530-razor-blade-icon-vector-design-template")
    add(" by ketanendog44379 on ")
    add("Vecteezy.com", link: "https://www.vecteezy.com")
    add(".\n\nIncludes ")
    add("FFmpeg", link: "https://ffmpeg.org")
    add(" (LGPL 2.1 or later) and ")
    add("Snappy", link: "https://github.com/google/snappy")
    add(" (BSD). Licence texts are in Contents/Resources/Licenses inside the app.")
    let centered = NSMutableParagraphStyle()
    centered.alignment = .center
    credits.addAttribute(.paragraphStyle, value: centered, range: NSRange(location: 0, length: credits.length))

    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    NSApp.activate(ignoringOtherApps: true)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var keyMonitor: Any?
    private var mouseMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare executable (swift run) rather than from the .app.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        MainActor.assumeIsolated { _ = Updater.shared }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { AppModel.shared.handleKey(event) } ? nil : event
        }
        // Clicking anywhere outside the text field being edited ends editing,
        // so typing doesn't swallow the transport keys.
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            guard let window = event.window,
                  let editor = window.firstResponder as? NSTextView, editor.isFieldEditor else { return event }
            let hit = window.contentView?.hitTest(event.locationInWindow)
            let field = editor.delegate as? NSView
            if let hit, hit === editor || field.map(hit.isDescendant(of:)) == true { return event }
            window.makeFirstResponder(nil)
            return event
        }
    }

    // Files dropped on the Dock icon or opened from Finder.
    func application(_ application: NSApplication, open urls: [URL]) {
        if let url = urls.first { MainActor.assumeIsolated { AppModel.shared.open(url) } }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            let queue = AppModel.shared.queue
            guard queue.hasActiveJobs else { return .terminateNow }
            let alert = NSAlert()
            alert.messageText = "Exports are still running."
            alert.informativeText = "Quitting will cancel them."
            alert.addButton(withTitle: "Keep Running")
            alert.addButton(withTitle: "Quit")
            guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
            queue.cancelAll()
            return .terminateNow
        }
    }
}
