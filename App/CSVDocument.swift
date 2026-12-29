import AppKit
import CSVCore
import UniformTypeIdentifiers

@objc(CSVDocument)
final class CSVDocument: NSDocument {
    private(set) var model = GridModel()
    private(set) var sourceData: Data?
    private var revision: UUID?
    private var savedRevision: UUID?
    var changedSinceRead: Bool { revision != savedRevision }
    private var preparedWriteData: Data?
    private(set) weak var gridController: GridViewController?
    var configuration: CSVConfiguration { model.configuration }
    var serialization: CSVSerialization { model.serialization }
    var canReinterpret: Bool { sourceData == nil || !changedSinceRead }
    var needsEncodingCheck: Bool { sourceData != nil && !configuration.encoding.supportsBOM }

    override init() {
        super.init()
        undoManager = UndoManager()
        undoManager?.levelsOfUndo = 100
        // NSDocument normally receives the edit notification at the end of the
        // current event. Close and Save must see it in this event, so scope each
        // programmatic mutation as an explicit undo group.
        undoManager?.groupsByEvent = false
    }
    // CSV files often feed other programs. Use a separate recovery draft by default.
    // This is a launch-time preference so document policy stays stable through a save.
    private nonisolated static let inPlace = UserDefaults.standard.bool(forKey: "SaveInPlace")
    override class var autosavesInPlace: Bool { inPlace }
    override class func canConcurrentlyReadDocuments(ofType typeName: String) -> Bool { false }

    override func makeWindowControllers() {
        let grid = GridViewController(document: self)
        gridController = grid
        let inspector = InspectorController(grid: grid)
        let split = NSSplitViewController()
        split.splitView.isVertical = true
        split.splitView.dividerStyle = .thin
        let main = NSSplitViewItem(viewController: grid)
        main.minimumThickness = 360
        let side = NSSplitViewItem(inspectorWithViewController: inspector)
        side.canCollapse = true
        side.minimumThickness = 262
        side.maximumThickness = 370
        side.preferredThicknessFraction = 0.255
        side.collapseBehavior = .preferResizingSiblingsWithFixedSplitView
        side.canCollapseFromWindowResize = true
        side.isCollapsed = UserDefaults.standard.bool(forKey: "InspectorHidden")
        grid.inspector = inspector
        grid.inspectorItem = side
        split.addSplitViewItem(main)
        split.addSplitViewItem(side)
        let available = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1300, height: 860)
        let size = NSSize(width: min(1140, max(720, available.width - 80)), height: min(720, max(460, available.height - 95)))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.tabbingIdentifier = "local.tabletool.document"
        window.tabbingMode = .automatic
        window.isReleasedWhenClosed = false
        window.contentViewController = split
        window.toolbarStyle = .unified
        window.toolbar = grid.makeToolbar()
        window.setContentSize(size)
        window.contentMinSize = NSSize(width: 580, height: 385)
        window.center()
        let controller = TableWindowController(window: window)
        controller.windowFrameAutosaveName = "TableToolDocument"
        addWindowController(controller)
        grid.refresh()
    }

    @discardableResult func commitPendingEditing() -> Bool {
        guard let gridController, let window = gridController.view.window, gridController.hasActiveEditor else { return true }
        return window.makeFirstResponder(gridController.tableView)
    }

    /// Structural changes use copy-on-write row arrays. Ordinary cell edits only
    /// retain one row per undo step, even when editing a very large table.
    func applyChange(_ title: String, refresh: Bool = true, _ change: (inout GridModel) -> Void) {
        let before = model
        change(&model)
        guard before != model else { return }
        let oldRevision = revision
        revision = UUID()
        undoManager?.beginUndoGrouping()
        defer { undoManager?.endUndoGrouping() }
        undoManager?.registerUndo(withTarget: self) { $0.restore(before, revision: oldRevision, title: title) }
        undoManager?.setActionName(title)
        if refresh { gridController?.refresh() }
    }
    private func restore(_ snapshot: GridModel, revision newRevision: UUID?, title: String) {
        let previous = model
        let oldRevision = revision
        undoManager?.registerUndo(withTarget: self) { $0.restore(previous, revision: oldRevision, title: title) }
        undoManager?.setActionName(title)
        model = snapshot
        revision = newRevision
        gridController?.refresh()
    }
    func editCell(row: Int, column: Int, text: String) {
        let r = row + model.headerOffset
        guard row >= 0, model.table.rows.indices.contains(r), model.order.indices.contains(column),
              !model.literal(row: row, column: column).utf8.elementsEqual(text.utf8) else { return }
        let old = model.table.rows[r]
        model.edit(row: row, column: column, literal: text)
        let oldRevision = revision
        revision = UUID()
        undoManager?.beginUndoGrouping()
        defer { undoManager?.endUndoGrouping() }
        undoManager?.registerUndo(withTarget: self) { $0.restoreRow(r, old, revision: oldRevision) }
        undoManager?.setActionName(tr("Edit Cell"))
    }
    private func restoreRow(_ index: Int, _ cells: [CSVCell], revision newRevision: UUID?) {
        guard model.table.rows.indices.contains(index) else { return }
        let current = model.table.rows[index]
        let oldRevision = revision
        undoManager?.registerUndo(withTarget: self) { $0.restoreRow(index, current, revision: oldRevision) }
        undoManager?.setActionName(tr("Edit Cell"))
        model.table.rows[index] = cells
        revision = newRevision
        gridController?.refresh()
    }

    func useHeader(_ flag: Bool) {
        guard commitPendingEditing(), !model.table.rows.isEmpty else { return }
        // A header is a presentation choice. Never move or discard the first record.
        model.configuration.firstRowAsHeader = flag
        gridController?.resetSelectionAndRefresh()
    }
    func reinterpret(_ config: CSVConfiguration) throws {
        guard commitPendingEditing(), canReinterpret else {
            throw CSVError.invalidConfiguration(tr("Save your edits first, or export a converted copy."))
        }
        try config.validate()
        if let sourceData {
            let parsed = try EditorReader.open(sourceData, as: config)
            model = GridModel(parsed)
            undoManager?.removeAllActions()
            gridController?.resetSelectionAndRefresh()
        } else {
            applyChange(tr("Input Format")) { $0.configuration = config }
        }
    }
    override func read(from data: Data, ofType typeName: String) throws {
        var parsed = try GridModel(EditorReader.open(data))
        if typeName == UTType.tabSeparatedText.identifier && parsed.width == 1 { parsed.configuration.delimiter = "\t" }
        // AppKit calls this override synchronously on the main thread because
        // canConcurrentlyReadDocuments(ofType:) returns false.
        MainActor.assumeIsolated {
            model = parsed
            sourceData = data
            revision = nil
            savedRevision = nil
            undoManager?.removeAllActions()
            gridController?.resetSelectionAndRefresh()
        }
    }
    override func data(ofType typeName: String) throws -> Data {
        if let preparedWriteData { return preparedWriteData }
        if !changedSinceRead, let sourceData { return sourceData }
        return try model.encoded()
    }
    override func save(_ sender: Any?) {
        guard commitPendingEditing() else { return }
        super.save(sender)
    }
    override func canClose(withDelegate delegate: Any, shouldClose shouldCloseSelector: Selector?, contextInfo: UnsafeMutableRawPointer?) {
        commitPendingEditing()
        #if DEVELOPMENT
        NSLog("close: edited=%d, changed=%d, undoLevel=%ld", isDocumentEdited ? 1 : 0, changedSinceRead ? 1 : 0, undoManager?.groupingLevel ?? -1)
        #endif
        super.canClose(withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
    }
    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(save(_:)) && gridController?.hasActiveEditor == true { return true }
        return super.validateUserInterfaceItem(item)
    }
    override func save(to url: URL, ofType typeName: String, for operation: NSDocument.SaveOperationType,
                       completionHandler: @escaping (Error?) -> Void) {
        if operation != .autosaveElsewhereOperation && operation != .autosaveInPlaceOperation && !commitPendingEditing() {
            completionHandler(CSVError.invalidConfiguration(tr("Please finish editing the current cell."))); return
        }
        super.save(to: url, ofType: typeName, for: operation, completionHandler: completionHandler)
    }
    override func canAsynchronouslyWrite(to url: URL, ofType typeName: String,
                                         for saveOperation: NSDocument.SaveOperationType) -> Bool { false }
    override func writeSafely(to url: URL, ofType typeName: String, for operation: NSDocument.SaveOperationType) throws {
        guard Thread.isMainThread else { throw CSVError.invalidConfiguration(tr("Saving must run on the document's main thread.")) }
        try MainActor.assumeIsolated {
            let bytes = try data(ofType: typeName)
            try CSVFileSafety.validateDestination(url)
            preparedWriteData = bytes
            defer { preparedWriteData = nil }
            try super.writeSafely(to: url, ofType: typeName, for: operation)
            if operation != .saveToOperation && operation != .autosaveElsewhereOperation {
                sourceData = bytes
                savedRevision = revision
                DispatchQueue.main.async { [weak self] in self?.gridController?.updateStatus() }
            }
        }
    }
    @available(macOS 15.0, *)
    override var savePanelShowsFileFormatsControl: Bool { false }
    override func writableTypes(for saveOperation: NSDocument.SaveOperationType) -> [String] {
        if fileURL == nil && Thread.isMainThread {
            return MainActor.assumeIsolated {
                [configuration.delimiter == "\t" ? UTType.tabSeparatedText.identifier : UTType.commaSeparatedText.identifier]
            }
        }
        return [fileType ?? UTType.commaSeparatedText.identifier]
    }
    override func prepareSavePanel(_ savePanel: NSSavePanel) -> Bool {
        guard super.prepareSavePanel(savePanel) else { return false }
        // NSDocument represents CSV, TSV and plain text. Do not advertise formats
        // that disagree with the delimiter in a new file.
        if fileURL == nil {
            savePanel.allowedContentTypes = [configuration.delimiter == "\t" ? .tabSeparatedText : .commaSeparatedText]
            savePanel.allowsOtherFileTypes = true
        }
        return true
    }
    @discardableResult
    func exportConverted(to destination: URL?, configuration target: CSVConfiguration, serialization format: CSVSerialization,
                         quoteStyle: CSVQuoteStyle, convertNumbers: Bool, filteredRows: [Int]? = nil) throws -> Bool {
        guard let destination else { return false }
        if let fileURL, CSVFileSafety.isSameFile(fileURL, destination) {
            throw CSVError.invalidConfiguration(tr("Choose a different file for the conversion so the current document is kept."))
        }
        guard commitPendingEditing() else { throw CSVError.invalidConfiguration(tr("Please finish editing the current cell.")) }
        let output: GridModel
        if let filteredRows {
            let selected = model.selectedTable(rows: IndexSet(filteredRows), columns: [], includeHeader: true)
            output = GridModel(table: selected, configuration: configuration, serialization: serialization)
        } else { output = model }
        let bytes = try output.encoded(as: target, format: format, quoteStyle: quoteStyle, convertNumbers: convertNumbers)
        try CSVFileSafety.export(bytes, to: destination)
        return true
    }
}

@MainActor
final class TableWindowController: NSWindowController {
    override func newWindowForTab(_ sender: Any?) {
        guard let window else { return }
        do {
            let document = try NSDocumentController.shared.openUntitledDocumentAndDisplay(false)
            if document.windowControllers.isEmpty { document.makeWindowControllers() }
            if let other = document.windowControllers.first?.window {
                window.addTabbedWindow(other, ordered: .above)
                other.makeKeyAndOrderFront(nil)
            } else { document.showWindows() }
        } catch { NSDocumentController.shared.presentError(error) }
    }
}
