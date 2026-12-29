import AppKit
import CSVCore

extension GridViewController {
    func focus(row: Int, column: Int) {
        guard visibleCount > 0, model.width > 0 else { return }
        let r = min(max(0, row), visibleCount - 1)
        let c = min(max(0, column), model.width - 1)
        tableView.selectRowIndexes(IndexSet(integer: r), byExtendingSelection: false)
        focusColumn = c
        tableView.scrollRowToVisible(r)
        tableView.scrollColumnToVisible(c + 1)
        selectionChanged()
    }
    func step(horizontal dx: Int, vertical dy: Int, wrap: Bool = false) {
        guard visibleCount > 0 else { return }
        var row = tableView.selectedRow
        var column = selectedColumn ?? 0
        if row < 0 { row = 0 }
        else { row += dy; column += dx }
        if wrap && column >= model.width { column = 0; row += 1 }
        if wrap && column < 0 { column = model.width - 1; row -= 1 }
        if row == visibleCount && query.isEmpty && wrap {
            document.applyChange(tr("Add Row")) { $0.insertRows(at: $0.visibleRowCount) }
        }
        focus(row: row, column: column)
    }

    func beginEditing(replacingWith event: NSEvent? = nil) {
        guard !hasActiveEditor else { return }
        if visibleCount == 0 && query.isEmpty { rowBelow(nil) }
        guard visibleCount > 0 else { return }
        if currentCell == nil { focus(row: max(0, tableView.selectedRow), column: selectedColumn ?? 0) }
        guard let pos = currentCell else { return }
        let raw = model.literal(row: pos.row, column: pos.column)
        if raw.unicodeScalars.contains(where: { $0 == "\r" || $0 == "\n" }) && event == nil {
            editInSheet(nil)
            return
        }
        let row = tableView.selectedRow
        guard let view = tableView.view(atColumn: pos.column + 1, row: row, makeIfNecessary: true) as? GridCell else { return }
        let field = view.field
        field.isEditable = true
        field.isSelectable = true
        field.stringValue = raw
        field.lineBreakMode = .byClipping
        field.cell?.isScrollable = true
        editingColumn = pos.column
        editingViewRow = row
        guard field.window?.makeFirstResponder(field) == true else {
            field.isEditable = false; field.isSelectable = false
            editingViewRow = nil; editingColumn = nil
            return
        }
        // Calling selectText after makeFirstResponder would restart AppKit's
        // shared field editor and prematurely emit an end-editing notification.
        if let editor = field.currentEditor() {
            editor.selectedRange = NSRange(location: 0, length: (raw as NSString).length)
            if let event { editor.keyDown(with: event) }
        }
    }
    func controlTextDidChange(_ obj: Notification) {
        if let field = obj.object as? NSSearchField, field === searchItem.searchField { scheduleFilter() }
    }
    func controlTextDidEndEditing(_ obj: Notification) {
        guard hasActiveEditor, let field = obj.object as? CellField, let rowID = field.rowID, let colID = field.columnID else { return }
        let movement = (obj.userInfo?["NSTextMovement"] as? NSNumber)?.intValue ?? 0
        let original = editingViewRow
        let col = editingColumn
        editingViewRow = nil
        editingColumn = nil
        field.isEditable = false
        field.isSelectable = false
        field.lineBreakMode = .byTruncatingTail
        let cancel = movement == NSTextMovement.cancel.rawValue
        let record = model.rowIndex(rowID)
        if let r = record, let c = model.columnOrder.firstIndex(of: colID), !cancel {
            document.editCell(row: r, column: c, text: field.stringValue)
        }
        let advance = movement == NSTextMovement.tab.rawValue || movement == NSTextMovement.backtab.rawValue || movement == NSTextMovement.return.rawValue
        // Let the field editor finish releasing its first-responder status before reusing views.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.hasActiveEditor else { return }
            if let record, let original, let col, self.model.rowID(record) == rowID {
                self.redisplayEdit(row: record, viewRow: original, column: col)
            }
            if advance || cancel {
                self.view.window?.makeFirstResponder(self.tableView)
                if movement == NSTextMovement.return.rawValue {
                    self.step(horizontal: 0, vertical: 1)
                } else if advance { self.step(horizontal: movement == NSTextMovement.tab.rawValue ? 1 : -1, vertical: 0, wrap: true) }
            }
        }
    }

    /// Only one visible record can leave the results after an in-place edit.
    /// Preserve the row selection and never start a new whole-file scan here.
    func redisplayEdit(row: Int, viewRow: Int, column: Int) {
        guard viewRow >= 0, viewRow < visibleCount, sourceRow(viewRow) == row,
              model.order.indices.contains(column) else { updateStatus(); return }
        if !query.isEmpty && !model.table.rows[row + model.headerOffset].contains(where: { $0.literal.localizedStandardContains(query) }) {
            matches?.remove(at: viewRow)
            refresh(rebuildFilter: false)
            return
        }
        if viewRow < tableView.numberOfRows, column + 1 < tableView.numberOfColumns {
            tableView.reloadData(forRowIndexes: IndexSet(integer: viewRow), columnIndexes: IndexSet(integer: column + 1))
        }
        updateStatus()
    }

    @objc func editInSheet(_ sender: Any?) {
        guard document.commitPendingEditing(), let window = view.window, let cell = currentCell,
              let id = model.rowID(cell.row) else { return }
        let columnID = model.columnOrder[cell.column]
        let title = "\(model.title(column: cell.column))  ·  " + tr("Row %lld", cell.row + model.headerOffset + 1)
        let value = model.literal(row: cell.row, column: cell.column)
        let editor = NSTextView(frame: NSRect(x: 0, y: 0, width: 426, height: 190))
        editor.isRichText = false
        editor.font = .systemFont(ofSize: 14)
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.textContainerInset = NSSize(width: 6, height: 8)
        editor.autoresizingMask = [.width]
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.textContainer?.widthTracksTextView = true
        editor.allowsUndo = true
        editor.string = value
        let scroller = NSScrollView(frame: NSRect(x: 0, y: 0, width: 430, height: 192))
        scroller.hasVerticalScroller = true
        scroller.borderType = .bezelBorder
        scroller.documentView = editor
        let alert = NSAlert()
        alert.messageText = title
        alert.accessoryView = scroller
        alert.addButton(withTitle: tr("Done")).keyEquivalentModifierMask = [.command]
        alert.addButton(withTitle: tr("Cancel"))
        alert.window.initialFirstResponder = editor
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn, let r = self.model.rowIndex(id),
                  let c = self.model.columnOrder.firstIndex(of: columnID) else { return }
            self.document.editCell(row: r, column: c, text: editor.string)
            self.redisplayEdit(row: r, viewRow: self.tableView.selectedRow, column: c)
            window.makeFirstResponder(self.tableView)
        }
    }
    @objc func editHeader(_ sender: Any?) {
        guard document.commitPendingEditing(), let c = selectedColumn, model.headerOffset == 1, let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = tr("Edit Header")
        let input = NSTextField(string: model.header(column: c))
        input.frame.size = NSSize(width: 310, height: 26)
        alert.accessoryView = input
        alert.addButton(withTitle: tr("Done"))
        alert.addButton(withTitle: tr("Cancel"))
        alert.window.initialFirstResponder = input
        alert.beginSheetModal(for: window) { [weak self] result in
            if result == .alertFirstButtonReturn {
                self?.document.applyChange(tr("Edit Header")) { $0.editHeader(column: c, literal: input.stringValue) }
            }
        }
    }
    @objc func toggleHeader(_ sender: Any?) { document.useHeader(!model.configuration.firstRowAsHeader) }

    func show(_ error: Error) {
        if let window = view.window { window.presentError(error) }
        else { NSApp.presentError(error) }
    }
    func warn(_ message: String) {
        guard let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = message
        alert.beginSheetModal(for: window)
    }
    private func insertRow(above: Bool) {
        guard query.isEmpty, document.commitPendingEditing() else { return }
        let index = above ? (selectedRows.first ?? 0) : ((selectedRows.last.map { $0 + 1 }) ?? model.visibleRowCount)
        let c = selectedColumn ?? 0
        document.applyChange(tr("Insert Row")) { $0.insertRows(at: index) }
        view.window?.makeFirstResponder(tableView)
        focus(row: index, column: c)
    }
    @objc func rowAbove(_ sender: Any?) { insertRow(above: true) }
    @objc func rowBelow(_ sender: Any?) { insertRow(above: false) }
    @objc func deleteRows(_ sender: Any?) {
        guard document.commitPendingEditing(), !selectedRows.isEmpty else { return }
        let rows = selectedRows
        let r = max(0, tableView.selectedRow), c = selectedColumn ?? 0
        document.applyChange(tr("Delete Rows")) { $0.deleteRows(rows) }
        if visibleCount > 0 { focus(row: r, column: c) }
    }
    private func insertColumn(left: Bool) {
        guard document.commitPendingEditing() else { return }
        let i = left ? selectedColumns.first ?? 0 : (selectedColumns.last.map { $0 + 1 } ?? model.width)
        let r = max(0, tableView.selectedRow)
        document.applyChange(tr("Insert Column")) { $0.insertColumn(at: i) }
        view.window?.makeFirstResponder(tableView)
        if visibleCount > 0 { focus(row: r, column: i) }
        else { selectColumn(i) }
    }
    @objc func columnLeft(_ sender: Any?) { insertColumn(left: true) }
    @objc func columnRight(_ sender: Any?) { insertColumn(left: false) }
    var canRemoveColumns: Bool {
        query.isEmpty && !selectedColumns.isEmpty && selectedColumns.count < model.width
    }
    @objc func deleteColumns(_ sender: Any?) {
        guard document.commitPendingEditing() else { return }
        guard query.isEmpty else { warn(tr("Clear the filter before deleting entire columns.")); return }
        let columns = selectedColumns
        guard let c = columns.first, columns.count < model.width else { NSSound.beep(); return }
        let r = max(0, tableView.selectedRow)
        document.applyChange(tr("Delete Columns")) { $0.deleteColumns(columns) }
        if visibleCount > 0 { focus(row: r, column: min(c, model.width - 1)) }
    }
    @objc func deleteSelection(_ sender: Any?) {
        guard document.commitPendingEditing() else { return }
        if let cell = currentCell {
            document.editCell(row: cell.row, column: cell.column, text: "")
            redisplayEdit(row: cell.row, viewRow: tableView.selectedRow, column: cell.column)
        } else if wholeColumnIDs.count > 0 { deleteColumns(sender) }
        else { deleteRows(sender) }
    }
    @objc func delete(_ sender: Any?) { deleteSelection(sender) }
    @objc func sortAscending(_ sender: Any?) { sort(ascending: true) }
    @objc func sortDescending(_ sender: Any?) { sort(ascending: false) }
    private func sort(ascending: Bool) {
        guard document.commitPendingEditing(), query.isEmpty, let column = selectedColumn else { return }
        let id = currentCell.flatMap { model.rowID($0.row) }
        document.applyChange(tr(ascending ? "Sort Ascending" : "Sort Descending")) { $0.sort(column: column, ascending: ascending) }
        if let id, let row = model.rowIndex(id) { focus(row: row, column: column) }
    }
}
