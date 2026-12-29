import AppKit
import CSVCore

extension NSToolbarItem.Identifier {
    static let fileOpen = Self("Open")
    static let addRow = Self("Rows")
    static let addColumn = Self("Columns")
    static let removeSelection = Self("Delete")
    static let options = Self("Actions")
    static let exportCopy = Self("Convert")
    static let details = Self("Details")
    static let filter = Self("Filter")
}
extension GridViewController {
    func makeToolbar() -> NSToolbar {
        let toolbar = NSToolbar(identifier: "local.tabletool.editor")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = true
        toolbar.autosavesConfiguration = true
        return toolbar
    }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, .fileOpen, .space, .addRow, .addColumn, .options, .space, .exportCopy, .filter, .details]
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, .space, .fileOpen, .addRow, .addColumn, .options, .removeSelection, .exportCopy, .filter, .details]
    }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        func item(_ key: String, _ symbol: String, action: Selector?, target: AnyObject?, menu: NSMenu? = nil) -> NSToolbarItem {
            let button: NSToolbarItem
            if let menu {
                let control = NSMenuToolbarItem(itemIdentifier: id)
                control.menu = menu
                control.showsIndicator = action != nil
                button = control
            } else { button = NSToolbarItem(itemIdentifier: id) }
            button.label = tr(key)
            button.paletteLabel = tr(key)
            button.toolTip = tr(key)
            button.image = icon(symbol, tr(key))
            button.target = target
            button.action = action
            button.isBordered = true
            return button
        }
        switch id {
        case .fileOpen: return item("Open…", "folder", action: #selector(NSDocumentController.openDocument(_:)), target: NSDocumentController.shared)
        case .addRow:
            let m = NSMenu()
            m.action("Add Row Above", #selector(rowAbove(_:)), symbol: "arrow.up", target: self)
            m.action("Add Row Below", #selector(rowBelow(_:)), symbol: "arrow.down", target: self)
            m.divider()
            m.action("Delete Selected Rows", #selector(deleteRows(_:)), symbol: "trash", target: self)
            return item("Add Row Below", "rectangle.stack.badge.plus", action: #selector(rowBelow(_:)), target: self, menu: m)
        case .addColumn:
            let m = NSMenu()
            m.action("Add Column Left", #selector(columnLeft(_:)), symbol: "arrow.left", target: self)
            m.action("Add Column Right", #selector(columnRight(_:)), symbol: "arrow.right", target: self)
            m.divider()
            m.action("Delete Selected Columns", #selector(deleteColumns(_:)), symbol: "trash", target: self)
            return item("Add Column Right", "rectangle.split.3x1", action: #selector(columnRight(_:)), target: self, menu: m)
        case .removeSelection: return item("Delete", "trash", action: #selector(deleteSelection(_:)), target: self)
        case .exportCopy: return item("Convert Format and Export Copy…", "square.and.arrow.up", action: #selector(CSVDocument.convertFormat(_:)), target: document)
        case .options:
            let m = NSMenu()
            m.action("Use First Row as Header", #selector(toggleHeader(_:)), symbol: "rectangle.topthird.inset.filled", target: self)
            m.action("Edit Selected Column Header…", #selector(editHeader(_:)), symbol: "pencil", target: self)
            m.divider()
            m.action("Fit Columns to Contents", #selector(fitColumns(_:)), symbol: "arrow.left.and.right", target: self)
            m.action("Alternating Row Colors", #selector(toggleStripes(_:)), target: self)
            m.divider()
            m.action("Sort Ascending", #selector(sortAscending(_:)), symbol: "arrow.up", target: self)
            m.action("Sort Descending", #selector(sortDescending(_:)), symbol: "arrow.down", target: self)
            return item("Table Options", "ellipsis.circle", action: nil, target: nil, menu: m)
        case .details:
            let button = item("Toggle Inspector", "sidebar.right", action: #selector(toggleDetails(_:)), target: self)
            button.visibilityPriority = .high
            return button
        case .filter:
            searchItem.label = tr("Filter Rows…")
            searchItem.paletteLabel = searchItem.label
            searchItem.toolTip = tr("Filter Rows…")
            searchItem.searchField.placeholderString = tr("Filter rows")
            searchItem.searchField.delegate = self
            searchItem.searchField.target = self
            searchItem.searchField.action = #selector(searchChanged(_:))
            searchItem.searchField.sendsSearchStringImmediately = true
            searchItem.preferredWidthForSearchField = 222
            searchItem.visibilityPriority = .high
            return searchItem
        default: return nil
        }
    }
    func contextMenu(header: Bool) -> NSMenu {
        let m = NSMenu()
        if header {
            m.action("Edit Selected Column Header…", #selector(editHeader(_:)), symbol: "pencil", target: self)
        } else {
            m.action("Edit Cell…", #selector(editInSheet(_:)), symbol: "pencil", target: self)
            m.action("Cut", #selector(cut(_:)), target: self)
        }
        m.action("Copy", #selector(copy(_:)), target: self)
        if !header { m.action("Paste", #selector(paste(_:)), target: self) }
        m.divider()
        if !header {
            m.action("Add Row Above", #selector(rowAbove(_:)), target: self)
            m.action("Add Row Below", #selector(rowBelow(_:)), target: self)
            m.action("Delete Selected Rows", #selector(deleteRows(_:)), symbol: "trash", target: self)
            m.divider()
        }
        m.action("Add Column Left", #selector(columnLeft(_:)), target: self)
        m.action("Add Column Right", #selector(columnRight(_:)), target: self)
        m.action("Delete Selected Columns", #selector(deleteColumns(_:)), symbol: "trash", target: self)
        m.divider()
        m.action("Sort Ascending", #selector(sortAscending(_:)), symbol: "arrow.up", target: self)
        m.action("Sort Descending", #selector(sortDescending(_:)), symbol: "arrow.down", target: self)
        m.action("Fit Columns to Contents", #selector(fitColumns(_:)), target: self)
        return m
    }
    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        guard let action = item.action else { return true }
        return allowed(action)
    }
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let action = menuItem.action else { return true }
        return allowed(action, item: menuItem)
    }
    func allowed(_ action: Selector, item: NSMenuItem? = nil) -> Bool {
        switch action {
        case #selector(rowAbove(_:)), #selector(rowBelow(_:)): return query.isEmpty
        case #selector(editInSheet(_:)): return currentCell != nil
        case #selector(deleteRows(_:)): return tableView.numberOfSelectedRows > 0
        case #selector(deleteColumns(_:)): return canRemoveColumns
        case #selector(editHeader(_:)): return model.headerOffset == 1 && selectedColumns.count == 1
        case #selector(copy(_:)):
            return tableView.numberOfSelectedRows + wholeColumnIDs.count > 0
        case #selector(deleteSelection(_:)), #selector(cut(_:)), #selector(delete(_:)):
            return tableView.numberOfSelectedRows > 0 || (!wholeColumnIDs.isEmpty && canRemoveColumns)
        case #selector(paste(_:)):
            return NSPasteboard.general.availableType(from: [.string, .init("public.utf8-tab-separated-values-text")]) != nil
        case #selector(sortAscending(_:)), #selector(sortDescending(_:)):
            return query.isEmpty && selectedColumns.count == 1 && model.visibleRowCount > 1
        case #selector(toggleStripes(_:)):
            item?.state = tableView.usesAlternatingRowBackgroundColors ? .on : .off
            return true
        case #selector(toggleHeader(_:)):
            item?.state = model.headerOffset == 1 ? .on : .off
            return !model.table.rows.isEmpty
        case #selector(clearSearch(_:)): return !query.isEmpty
        case #selector(nextMatch(_:)), #selector(previousMatch(_:)): return !query.isEmpty && visibleCount > 0
        case #selector(zoomIn(_:)): return Defaults.fontSize < 24
        case #selector(zoomOut(_:)): return Defaults.fontSize > 10
        default: return true
        }
    }
    @objc func toggleDetails(_ sender: Any?) {
        guard let inspectorItem else { return }
        let close = !inspectorItem.isCollapsed
        UserDefaults.standard.set(close, forKey: "InspectorHidden")
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { inspectorItem.isCollapsed = close }
        else { inspectorItem.animator().isCollapsed = close }
        if !close { inspector?.update() }
    }
    @objc func fitColumns(_ sender: Any?) {
        guard document.commitPendingEditing() else { return }
        columnWidths.removeAll()
        refresh(forceColumns: true)
    }
    @objc func toggleStripes(_ sender: Any?) {
        UserDefaults.standard.set(!tableView.usesAlternatingRowBackgroundColors, forKey: "Stripes")
        Defaults.allGrids.forEach { $0.updateStyle(fit: false) }
    }
    private func zoom(_ size: CGFloat) {
        UserDefaults.standard.set(Int(min(24, max(10, size))), forKey: "FontSize")
        Defaults.allGrids.forEach { grid in
            if grid.document.commitPendingEditing() { grid.updateStyle(fit: true) }
        }
    }
    @objc func zoomIn(_ sender: Any?) { zoom(Defaults.fontSize + 1) }
    @objc func zoomOut(_ sender: Any?) { zoom(Defaults.fontSize - 1) }
    @objc func resetZoom(_ sender: Any?) { zoom(13) }

    @objc func find(_ sender: Any?) {
        guard document.commitPendingEditing(), let toolbar = view.window?.toolbar else { return }
        toolbar.isVisible = true
        if !toolbar.items.contains(where: { $0.itemIdentifier == .filter }) {
            toolbar.insertItem(withItemIdentifier: .filter, at: toolbar.items.count)
        }
        searchItem.beginSearchInteraction()
        searchItem.searchField.selectText(nil)
    }
    func scheduleFilter() {
        searchWork?.cancel()
        let value = searchItem.searchField.stringValue
        if value.isEmpty { applyFilter(""); return }
        let work = DispatchWorkItem { [weak self] in self?.applyFilter(value) }
        searchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }
    @objc func searchChanged(_ sender: Any?) {
        if let event = NSApp.currentEvent, event.type == .keyDown, event.keyCode == 36 {
            searchWork?.cancel()
            applyFilter(searchItem.searchField.stringValue)
            if filterWorker == nil { nextMatch(sender) } else { goToFirstMatch = true }
        } else { scheduleFilter() }
    }
    // The immutable value snapshot shares its storage with the document until an edit.
    // Generation checking also covers a reload, undo, or changed header while searching.
    func recomputeFilter() {
        filterWorker?.cancel()
        filterWorker = nil
        filterGeneration &+= 1
        goToFirstMatch = false
        guard !query.isEmpty else { matches = nil; return }
        guard model.visibleRowCount >= 8000 else { matches = model.filteredRows(matching: query); return }
        let revision = filterGeneration, value = query, snapshot = model
        matches = []
        let work = Task.detached(priority: .userInitiated) {
            snapshot.filteredRows(matching: value, cancelled: { Task.isCancelled })
        }
        filterWorker = work
        Task { @MainActor [weak self] in
            guard let result = await work.value, let self, revision == self.filterGeneration else { return }
            self.matches = result
            self.filterWorker = nil
            self.refresh(rebuildFilter: false)
            if self.goToFirstMatch { self.nextMatch(nil) }
            else if !result.isEmpty { self.tableView.scrollRowToVisible(0) }
        }
    }
    func applyFilter(_ value: String) {
        guard value != query, document.commitPendingEditing() else { return }
        query = value
        focusColumn = nil
        wholeColumnIDs.removeAll()
        tableView.deselectAll(nil)
        refresh()
        if visibleCount > 0 { tableView.scrollRowToVisible(0) }
    }
    @objc func clearSearch(_ sender: Any?) {
        guard document.commitPendingEditing() else { return }
        searchWork?.cancel()
        let source = sourceRow(tableView.selectedRow)
        let c = focusColumn
        searchItem.searchField.stringValue = ""
        searchItem.endSearchInteraction()
        applyFilter("")
        view.window?.makeFirstResponder(tableView)
        if let source, let c { focus(row: source, column: c) }
    }
    @objc func nextMatch(_ sender: Any?) { moveMatch(by: 1) }
    @objc func previousMatch(_ sender: Any?) { moveMatch(by: -1) }
    private func moveMatch(by delta: Int) {
        guard !query.isEmpty, visibleCount > 0, document.commitPendingEditing() else { return }
        let current = tableView.selectedRow
        let next = current < 0 ? (delta > 0 ? 0 : visibleCount - 1) : (current + delta + visibleCount) % visibleCount
        if let source = sourceRow(next) {
            let col = (0..<model.width).first { model.literal(row: source, column: $0).localizedStandardContains(query) } ?? 0
            focus(row: next, column: col)
        }
    }
}
