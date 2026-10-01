import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {

    @objc func openNotesFolder(_ sender: Any?) {
        do {
            try FileManager.default.createDirectory(at: Document.quickSaveDir, withIntermediateDirectories: true)
            NSWorkspace.shared.open(Document.quickSaveDir)
        } catch {
            NSApp.presentError(error)
        }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Window persistence is ours (scratch notes + per-note frames), not
        // AppKit state restoration's — running both double-opens documents.
        UserDefaults.standard.register(defaults: ["ApplePersistenceIgnoreState": true])
        NSApp.setActivationPolicy(.regular)
        NSApp.mainMenu = MenuBuilder.build()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        openStartupWindows()
        return true
    }

    // Clicking the Dock icon with no windows open brings the scratch notes
    // back (or a fresh one), like Notepad always opening ready to type.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            openStartupWindows()
        }
        return true
    }

    // Scratch notes self-persist on a debounce timer; make sure the last
    // keystrokes hit disk on quit.
    func applicationWillTerminate(_ notification: Notification) {
        for case let doc as Document in NSDocumentController.shared.documents {
            doc.flushScratch()
        }
    }

    private func openStartupWindows() {
        if Document.restoreScratchNotes() == 0 {
            _ = try? NSDocumentController.shared.openUntitledDocumentAndDisplay(true)
        }
    }
}
