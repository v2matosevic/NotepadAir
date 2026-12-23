import AppKit
import Carbon.HIToolbox
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var hotKey: HotKey?
    private lazy var notesPanel: NotesPanel = {
        let panel = NotesPanel()
        panel.onOpen = { [weak self] in self?.open($0) }
        panel.onTrash = { [weak self] in self?.trash($0) }
        return panel
    }()

    // MARK: - All Notes

    @objc func showAllNotes(_ sender: Any?) {
        flushScratchNotes()  // so the list has what was just typed
        notesPanel.present()
    }

    private func open(_ entry: NoteEntry) {
        if let doc = Document.open(for: entry.url) {
            doc.showWindows()
        } else if entry.isScratch {
            Document.openScratch(at: entry.url)
        } else {
            NSDocumentController.shared.openDocument(withContentsOf: entry.url, display: true) { _, _, error in
                if let error { NSApp.presentError(error) }
            }
        }
    }

    private func trash(_ entry: NoteEntry) {
        do {
            try FileManager.default.trashItem(at: entry.url, resultingItemURL: nil)
            Document.open(for: entry.url)?.closeDiscarding()
        } catch {
            NSApp.presentError(error)
        }
    }

    // MARK: - From anywhere

    /// ⇧⌥N brings the notes forward, and puts them away when they're in front.
    private func toggleFromAnywhere() {
        if NSApp.isActive, NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) {
            NSApp.hide(nil)
            return
        }
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        if NSDocumentController.shared.documents.isEmpty { openStartupWindows() }
    }

    /// `notepadair://new` starts a note; WinHub's notch uses it.
    @objc private func handleURL(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
        guard let text = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              URL(string: text)?.host == "new" else { return }
        NSApp.activate(ignoringOtherApps: true)
        NSDocumentController.shared.newDocument(nil)
    }

    @objc func toggleOpenAtLogin(_ sender: Any?) {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.presentError(error)
        }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(toggleOpenAtLogin(_:)) {
            menuItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        }
        return true
    }

    /// Started by macOS at login: wait for the shortcut without opening a window.
    private var launchedAtLogin: Bool {
        NSAppleEventManager.shared().currentAppleEvent?
            .paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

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
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleURL(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKey = HotKey(keyCode: kVK_ANSI_N, modifiers: shiftKey | optionKey) { [weak self] in
            self?.toggleFromAnywhere()
        }
        if !launchedAtLogin { NSApp.activate(ignoringOtherApps: true) }
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        !launchedAtLogin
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
        flushScratchNotes()
    }

    private func flushScratchNotes() {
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
