import AppKit

@objc(TableToolApplication)
final class EditorApplication: NSApplication {
    override func terminate(_ sender: Any?) {
        // End field editors before the standard unsaved-documents review starts.
        for case let document as CSVDocument in NSDocumentController.shared.documents {
            if !document.commitPendingEditing() { return }
        }
        super.terminate(sender)
    }
}

@main
struct TabletoolApplication {
    @MainActor
    static func main() {
        let application = EditorApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { application.run() }
    }
}
