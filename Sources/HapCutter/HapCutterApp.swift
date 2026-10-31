import AppKit
import SwiftUI

@main
struct HapCutterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        Window("Hap Cutter", id: "main") {
            ContentView(model: .shared)
                .frame(minWidth: 900, minHeight: 640)
        }
        .commands {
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

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var keyMonitor: Any?
    private var mouseMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare executable (swift run) rather than from the .app.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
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
