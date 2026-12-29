import AppKit
import CSVCore

extension GridViewController {
    private func clipboardText(rows: IndexSet, columns: IndexSet, withHeader: Bool = false) throws -> String {
        let selected = model.selectedTable(rows: rows, columns: columns, includeHeader: withHeader)
        let data = try CSVWriter().write(selected, configuration: .init(delimiter: "\t"), options: .init(quoteStyle: .minimal))
        return String(decoding: data, as: UTF8.self)
    }
    @objc func copy(_ sender: Any?) { _ = copySelection() }
    @objc func cut(_ sender: Any?) {
        guard wholeColumnIDs.isEmpty || canRemoveColumns else { NSSound.beep(); return }
        if copySelection() { deleteSelection(sender) }
    }
    @discardableResult
    func copySelection() -> Bool {
        guard document.commitPendingEditing(), !selectedRows.isEmpty || !selectedColumns.isEmpty else { return false }
        let dataRows = selectedRows.isEmpty ? (matches.map(IndexSet.init) ?? IndexSet(integersIn: 0..<visibleCount)) : selectedRows
        do {
            let text = try clipboardText(rows: dataRows, columns: selectedColumns, withHeader: wholeColumnIDs.count > 0)
            let board = NSPasteboard.general
            board.clearContents()
            let entry = NSPasteboardItem()
            entry.setString(text, forType: .init("public.utf8-tab-separated-values-text"))
            if let currentCell {
                entry.setString(model.literal(row: currentCell.row, column: currentCell.column), forType: .string)
            } else { entry.setString(text, forType: .string) }
            return board.writeObjects([entry])
        } catch { show(error); return false }
    }
    @objc func paste(_ sender: Any?) {
        let board = NSPasteboard.general
        guard let text = board.string(forType: .init("public.utf8-tab-separated-values-text")) ?? board.string(forType: .string) else { return }
        pasteText(text)
    }
    func pasteText(_ text: String) {
        guard document.commitPendingEditing() else { return }
        do {
            let bytes = Data(text.utf8)
            let input = CSVReader(interpretsNumbers: false)
            let parse = try (try? input.read(bytes, configuration: .init(delimiter: "\t"))) ??
                input.read(bytes, configuration: .init(delimiter: "\t", quoting: .none))
            let inputTable = parse.table.rows.isEmpty ? CSVTable(rows: [[CSVCell(literal: "")]]) : parse.table
            let pos = currentCell
            guard query.isEmpty || (inputTable.rows.count == 1 && pos != nil) else {
                warn(tr("Clear the filter before pasting multiple rows.")); return
            }
            let start: Int
            let c = pos?.column ?? selectedColumn ?? 0
            let pristine = document.sourceData == nil && !document.changedSinceRead
            if pristine && model.visibleRowCount == 1 && (pos?.row ?? 0) == 0 && c == 0 {
                start = 0
                document.applyChange(tr("Paste Rows")) { $0.pasteAtOrigin(inputTable, pristine: true) }
            } else if let pos {
                start = pos.row
                document.applyChange(tr("Paste")) { $0.paste(inputTable.rows.map { $0.map(\.literal) }, row: pos.row, column: pos.column) }
            } else if pristine && model.visibleRowCount == 1 {
                start = 0
                document.applyChange(tr("Paste Rows")) { $0.paste(inputTable.rows.map { $0.map(\.literal) }, row: 0, column: c) }
            } else {
                start = selectedRows.first ?? model.visibleRowCount
                document.applyChange(tr("Paste Rows")) { $0.insertRows(at: start, values: inputTable.rows.map { $0.map(\.literal) }) }
            }
            if query.isEmpty { focus(row: start, column: c) }
        } catch { show(error) }
    }
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> (any NSPasteboardWriting)? {
        guard query.isEmpty, let source = sourceRow(row) else { return nil }
        let entry = NSPasteboardItem()
        entry.setPropertyList(["document": dragID, "row": source], forType: dragType)
        if let text = try? clipboardText(rows: IndexSet(integer: source), columns: []) { entry.setString(text, forType: .string) }
        return entry
    }
    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
        if info.draggingPasteboard.availableType(from: [.fileURL]) != nil {
            tableView.setDropRow(-1, dropOperation: .on)
            return .copy
        }
        guard query.isEmpty, (info.draggingSource as? NSTableView) === tableView, row >= 0 else { return [] }
        tableView.setDropRow(row, dropOperation: .above)
        return .move
    }
    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        if info.draggingPasteboard.availableType(from: [.fileURL]) != nil {
            let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly:true]) as? [URL] ?? []
            for url in urls {
                NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, error in
                    if let error { NSDocumentController.shared.presentError(error) }
                }
            }
            return !urls.isEmpty
        }
        guard query.isEmpty, row >= 0, (info.draggingSource as? NSTableView) === tableView, document.commitPendingEditing() else { return false }
        let indexes = IndexSet((info.draggingPasteboard.pasteboardItems ?? []).compactMap { item -> Int? in
            guard let object = item.propertyList(forType: dragType) as? [String: Any], object["document"] as? String == dragID else { return nil }
            return object["row"] as? Int
        })
        guard !indexes.isEmpty else { return false }
        document.applyChange(tr("Move Row")) { $0.moveRows(indexes, to: row) }
        let start = row - indexes.count(in: 0..<row)
        tableView.selectRowIndexes(IndexSet(integersIn: start..<(start + indexes.count)), byExtendingSelection: false)
        return true
    }
}
