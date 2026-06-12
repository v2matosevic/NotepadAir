import AppKit

final class Document: NSDocument {

    var content = ""

    override class var autosavesInPlace: Bool { true }

    override func makeWindowControllers() {
        addWindowController(EditorWindowController(document: self))
    }

    private var editorController: EditorWindowController? {
        windowControllers.first as? EditorWindowController
    }

    override func data(ofType typeName: String) throws -> Data {
        if let editor = editorController {
            content = editor.textView.string
        }
        return Data(content.utf8)
    }

    override func read(from data: Data, ofType typeName: String) throws {
        // Strict UTF-8 first; lossy fallback so legacy files still open
        // instead of throwing the user an error dialog.
        content = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
        if let editor = editorController {
            editor.textView.string = content
            editor.refreshStatus()
        }
    }

    override func printOperation(withSettings printSettings: [NSPrintInfo.AttributeKey: Any]) throws -> NSPrintOperation {
        let info = NSPrintInfo(dictionary: printSettings)
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        guard let editor = editorController else {
            throw NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
        }
        return NSPrintOperation(view: editor.textView, printInfo: info)
    }
}
