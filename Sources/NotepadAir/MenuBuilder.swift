import AppKit

enum MenuBuilder {

    static func build() -> NSMenu {
        let main = NSMenu()
        main.addItem(submenu(appMenu(), title: "NotepadAir"))
        main.addItem(submenu(fileMenu(), title: "File"))
        main.addItem(submenu(editMenu(), title: "Edit"))
        main.addItem(submenu(formatMenu(), title: "Format"))

        let view = NSMenu(title: "View")
        view.addItem(item("Show Toolbar", #selector(NSWindow.toggleToolbarShown(_:)), "t", [.command, .option]))
        view.addItem(item("Customize Toolbar…", #selector(NSWindow.runToolbarCustomizationPalette(_:))))
        view.addItem(item("Show Tab Bar", #selector(NSWindow.toggleTabBar(_:))))
        main.addItem(submenu(view, title: "View"))

        let window = windowMenu()
        main.addItem(submenu(window, title: "Window"))
        NSApp.windowsMenu = window

        let help = NSMenu(title: "Help")
        main.addItem(submenu(help, title: "Help"))
        NSApp.helpMenu = help

        return main
    }

    private static func submenu(_ menu: NSMenu, title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    private static func item(_ title: String, _ action: Selector?, _ key: String = "",
                             _ modifiers: NSEvent.ModifierFlags = .command, tag: Int = 0) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.tag = tag
        return item
    }

    private static func appMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item("About Notepad Air", #selector(NSApplication.orderFrontStandardAboutPanel(_:))))
        menu.addItem(.separator())
        let login = item("Open at Login", #selector(AppDelegate.toggleOpenAtLogin(_:)))
        login.target = NSApp.delegate
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(item("Hide Notepad Air", #selector(NSApplication.hide(_:)), "h"))
        menu.addItem(item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]))
        menu.addItem(item("Show All", #selector(NSApplication.unhideAllApplications(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Quit Notepad Air", #selector(NSApplication.terminate(_:)), "q"))
        return menu
    }

    private static func fileMenu() -> NSMenu {
        let menu = NSMenu(title: "File")
        menu.addItem(item("New", #selector(NSDocumentController.newDocument(_:)), "n"))
        menu.addItem(item("Open…", #selector(NSDocumentController.openDocument(_:)), "o"))

        // System auto-populates "Open Recent" when it finds this exact shape.
        let recent = NSMenu(title: "Open Recent")
        recent.addItem(item("Clear Menu", #selector(NSDocumentController.clearRecentDocuments(_:)), "", []))
        menu.addItem(submenu(recent, title: "Open Recent"))

        let all = item("All Notes…", #selector(AppDelegate.showAllNotes(_:)), "o", [.command, .shift])
        all.target = NSApp.delegate
        menu.addItem(all)

        let notes = item("Open Notes Folder", #selector(AppDelegate.openNotesFolder(_:)))
        notes.target = NSApp.delegate
        menu.addItem(notes)

        menu.addItem(.separator())
        menu.addItem(item("Close", #selector(NSWindow.performClose(_:)), "w"))
        menu.addItem(item("Save", #selector(NSDocument.save(_:)), "s"))
        menu.addItem(item("Save As…", NSSelectorFromString("saveDocumentAs:"), "s", [.command, .shift]))
        menu.addItem(item("Rename…", NSSelectorFromString("renameDocument:")))
        menu.addItem(item("Move To…", NSSelectorFromString("moveDocument:")))
        menu.addItem(item("Show in Finder", #selector(EditorWindowController.showInFinder(_:))))
        menu.addItem(item("Revert to Saved", NSSelectorFromString("revertDocumentToSaved:"), "r"))
        menu.addItem(.separator())
        menu.addItem(item("Page Setup…", NSSelectorFromString("runPageLayout:"), "p", [.command, .shift]))
        menu.addItem(item("Print…", NSSelectorFromString("printDocument:"), "p"))
        return menu
    }

    private static func editMenu() -> NSMenu {
        let menu = NSMenu(title: "Edit")
        menu.addItem(item("Undo", NSSelectorFromString("undo:"), "z"))
        menu.addItem(item("Redo", NSSelectorFromString("redo:"), "z", [.command, .shift]))
        menu.addItem(.separator())
        menu.addItem(item("Cut", #selector(NSText.cut(_:)), "x"))
        menu.addItem(item("Copy", #selector(NSText.copy(_:)), "c"))
        menu.addItem(item("Paste", #selector(NSText.paste(_:)), "v"))
        menu.addItem(item("Delete", #selector(NSText.delete(_:))))
        menu.addItem(item("Select All", #selector(NSText.selectAll(_:)), "a"))
        menu.addItem(.separator())

        let find = NSMenu(title: "Find")
        let finder = #selector(NSTextView.performTextFinderAction(_:))
        find.addItem(item("Find…", finder, "f", .command, tag: NSTextFinder.Action.showFindInterface.rawValue))
        find.addItem(item("Find and Replace…", finder, "f", [.command, .option], tag: NSTextFinder.Action.showReplaceInterface.rawValue))
        find.addItem(item("Find Next", finder, "g", .command, tag: NSTextFinder.Action.nextMatch.rawValue))
        find.addItem(item("Find Previous", finder, "g", [.command, .shift], tag: NSTextFinder.Action.previousMatch.rawValue))
        find.addItem(item("Use Selection for Find", finder, "e", .command, tag: NSTextFinder.Action.setSearchString.rawValue))
        find.addItem(item("Jump to Selection", #selector(NSResponder.centerSelectionInVisibleArea(_:)), "j"))
        menu.addItem(submenu(find, title: "Find"))

        menu.addItem(.separator())
        menu.addItem(item("Clean Text", NSSelectorFromString("cleanText:"), "k", [.command, .shift]))
        menu.addItem(item("Insert Date & Time", NSSelectorFromString("insertDateTime:"), "d", [.command, .shift]))
        return menu
    }

    private static func formatMenu() -> NSMenu {
        let menu = NSMenu(title: "Format")
        menu.addItem(item("Word Wrap", NSSelectorFromString("toggleWordWrap:"), "l", [.command, .option]))
        menu.addItem(item("Monospaced Font", NSSelectorFromString("toggleMonospacedFont:")))
        menu.addItem(.separator())
        menu.addItem(item("Bigger Text", NSSelectorFromString("increaseFontSize:"), "+"))
        menu.addItem(item("Smaller Text", NSSelectorFromString("decreaseFontSize:"), "-"))
        menu.addItem(item("Actual Size", NSSelectorFromString("resetFontSize:"), "0"))
        return menu
    }

    private static func windowMenu() -> NSMenu {
        let menu = NSMenu(title: "Window")
        menu.addItem(item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"))
        menu.addItem(item("Zoom", #selector(NSWindow.performZoom(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Show Previous Tab", #selector(NSWindow.selectPreviousTab(_:))))
        menu.addItem(item("Show Next Tab", #selector(NSWindow.selectNextTab(_:))))
        menu.addItem(item("Merge All Windows", #selector(NSWindow.mergeAllWindows(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))))
        return menu
    }
}
