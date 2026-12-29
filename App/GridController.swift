import AppKit
import CSVCore

@MainActor
final class GridViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate, NSMenuItemValidation, NSToolbarDelegate, NSToolbarItemValidation {
    let document: CSVDocument
    var model: GridModel { document.model }
    weak var inspector: InspectorController?
    weak var inspectorItem: NSSplitViewItem?
    let tableView = GridTableView()
    let scroll = NSScrollView()
    let counts = label("", size: 12, weight: .medium, color: .secondaryLabelColor)
    let formatLink = NSButton()
    let selectionInfo = label("", size: 12, color: .secondaryLabelColor)
    let searchItem = NSSearchToolbarItem(itemIdentifier: .filter)
    let hint = HintView()
    let hintSymbol = NSImageView()
    let hintTitle = label("", size: 18, weight: .semibold)
    let hintText = label("", size: 13, color: .secondaryLabelColor, wrap: true)
    let hintButton = NSButton()
    let dragType = NSPasteboard.PasteboardType("local.tabletool.modern.rows")
    let dragID = UUID().uuidString
    var query = ""
    var matches: [Int]?
    var searchWork: DispatchWorkItem?
    var filterWorker: Task<[Int]?, Never>?
    var filterGeneration = 0
    var goToFirstMatch = false
    // View-based NSTableView only supports row selection. Keep the column
    // selection in stable IDs, with custom drawing in the header and table.
    var wholeColumnIDs = Set<UUID>()
    var columnAnchor: UUID?
    var wholeColumns: IndexSet {
        if wholeColumnIDs.isEmpty { return [] }
        return IndexSet(model.columnOrder.enumerated().compactMap { wholeColumnIDs.contains($0.element) ? $0.offset : nil })
    }
    var focusColumn: Int?
    var editingViewRow: Int?
    var editingColumn: Int?
    var hasActiveEditor: Bool { editingViewRow != nil }
    var reloading = false
    var columnWidths = [NSUserInterfaceItemIdentifier: CGFloat]()
    var visibleCount: Int { matches?.count ?? model.visibleRowCount }
    var selectedRows: IndexSet { IndexSet(tableView.selectedRowIndexes.compactMap { sourceRow($0) }) }
    var selectedColumns: IndexSet {
        let cols = wholeColumns
        if !cols.isEmpty { return cols }
        if let c = focusColumn, c >= 0, c < model.width { return IndexSet(integer: c) }
        return []
    }
    var currentCell: (row: Int, column: Int)? {
        guard let c = focusColumn, c >= 0, c < model.width, tableView.numberOfSelectedRows == 1,
              let r = sourceRow(tableView.selectedRow) else { return nil }
        return (r, c)
    }
    var selectedColumn: Int? { selectedColumns.first }
    func sourceRow(_ index: Int) -> Int? {
        guard (0..<visibleCount).contains(index) else { return nil }
        let r = matches?[index] ?? index
        return r < model.visibleRowCount ? r : nil
    }

    init(document: CSVDocument) {
        self.document = document
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        view = NSView(frame: .init(x: 0, y: 0, width: 800, height: 640))
        tableView.grid = self
        tableView.delegate = self
        tableView.dataSource = self
        tableView.style = .fullWidth
        tableView.allowsMultipleSelection = true
        tableView.allowsColumnSelection = false
        tableView.allowsColumnReordering = true
        tableView.allowsColumnResizing = true
        tableView.allowsEmptySelection = true
        tableView.usesAutomaticRowHeights = false
        tableView.intercellSpacing = NSSize(width: 1, height: 1)
        tableView.gridStyleMask = [.solidHorizontalGridLineMask]
        tableView.gridColor = .separatorColor.withAlphaComponent(0.135)
        tableView.columnAutoresizingStyle = .noColumnAutoresizing
        tableView.registerForDraggedTypes([dragType, .fileURL])
        tableView.setDraggingSourceOperationMask(.move, forLocal: true)
        tableView.setDraggingSourceOperationMask(.copy, forLocal: false)
        tableView.setAccessibilityLabel(tr("Table"))
        let header = GridHeaderView(frame: NSRect(x: 0, y: 0, width: 800, height: 32))
        header.grid = self
        tableView.headerView = header
        scroll.hasHorizontalScroller = true
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.documentView = tableView
        scroll.automaticallyAdjustsContentInsets = false
        formatLink.isBordered = false
        formatLink.font = .systemFont(ofSize: 12)
        formatLink.contentTintColor = .secondaryLabelColor
        formatLink.imagePosition = .imageLeading
        formatLink.image = icon("slider.horizontal.3")
        formatLink.toolTip = tr("Toggle Inspector")
        formatLink.target = self
        formatLink.action = #selector(toggleDetails(_:))
        formatLink.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        counts.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        let bottom = stack([counts, selectionInfo, NSView(), formatLink], vertical: false, spacing: 14)
        bottom.edgeInsets = NSEdgeInsets(top: 7, left: 16, bottom: 8, right: 15)
        let body = stack([scroll, divider(), bottom], spacing: 0)
        bottom.setContentHuggingPriority(.required, for: .vertical)
        pinView(body, to: view, safe: true)

        hintSymbol.contentTintColor = .tertiaryLabelColor
        hintSymbol.symbolConfiguration = .init(pointSize: 39, weight: .regular)
        hintSymbol.imageScaling = .scaleProportionallyUpOrDown
        hintSymbol.heightAnchor.constraint(equalToConstant: 54).isActive = true
        hintTitle.alignment = .center
        hintText.alignment = .center
        hintButton.bezelStyle = .rounded
        hintButton.controlSize = .large
        hintButton.target = self
        hintButton.action = #selector(hintAction(_:))
        let prompt = stack([hintSymbol, hintTitle, hintText, hintButton], spacing: 10, fill: false)
        prompt.alignment = .centerX
        prompt.setCustomSpacing(17, after: hintText)
        prompt.setCustomSpacing(6, after: hintTitle)
        view.addSubview(hint)
        hint.translatesAutoresizingMaskIntoConstraints = false
        pinView(prompt, to: hint)
        NSLayoutConstraint.activate([
            hint.widthAnchor.constraint(lessThanOrEqualTo: scroll.widthAnchor, constant: -32),
            hint.widthAnchor.constraint(lessThanOrEqualToConstant: 415),
            hint.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            hint.centerYAnchor.constraint(equalTo: scroll.centerYAnchor, constant: 26),
            hintText.widthAnchor.constraint(lessThanOrEqualTo: hint.widthAnchor)
        ])
        updateStyle(fit: false)
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(tableView)
        resizeToFillIfNeeded()
        updateStatus()
    }
    override func viewDidLayout() {
        super.viewDidLayout()
        resizeToFillIfNeeded()
    }
    private var lastViewportWidth: CGFloat = -1
    private func resizeToFillIfNeeded() {
        let viewport = scroll.contentSize.width
        guard !reloading, viewport > 100, abs(lastViewportWidth - viewport) > 0.5,
              tableView.numberOfColumns == model.width + 1 else { return }
        lastViewportWidth = viewport
        if model.width <= 8 {
            let cols = tableView.tableColumns.dropFirst()
            let gutter = tableView.tableColumns[0]
            let need = viewport - (gutter.isHidden ? 0 : gutter.width + 1) - CGFloat(cols.count)
            let natural = cols.map { columnWidths[$0.identifier] ?? $0.width }
            let extra = max(0, need - natural.reduce(0, +)) / CGFloat(cols.count)
            reloading = true
            for (col, base) in zip(cols, natural) { col.width = floor(base + extra) }
            reloading = false
        }
    }
    func updateStyle(fit: Bool) {
        guard isViewLoaded else { return }
        if fit && !document.commitPendingEditing() { return }
        tableView.usesAlternatingRowBackgroundColors = UserDefaults.standard.bool(forKey: "Stripes")
        tableView.rowHeight = ceil(Defaults.fontSize * 1.54) + 7
        if fit { columnWidths.removeAll(); refresh(forceColumns: true) }
    }
    private func naturalWidth(column: Int) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: Defaults.fontSize)]
        var width = (String(model.title(column: column).prefix(100)) as NSString).size(withAttributes: attrs).width + 44
        for r in 0..<min(model.visibleRowCount, 64) {
            let field = String(model.literal(row: r, column: column).prefix(90))
            width = max(width, (field as NSString).size(withAttributes: attrs).width + 28)
            if width >= 350 { break }
        }
        return min(380, max(88, ceil(width)))
    }
    func refresh(forceColumns: Bool = false, rebuildFilter: Bool = true) {
        guard isViewLoaded else { return }
        reloading = true
        if rebuildFilter { recomputeFilter() }
        let ids = model.columnOrder.map { NSUserInterfaceItemIdentifier($0.uuidString) }
        let previous = tableView.tableColumns.dropFirst().map(\.identifier)
        let rows = tableView.selectedRowIndexes
        wholeColumnIDs.formIntersection(model.columnIDs)
        if forceColumns || previous != ids || tableView.numberOfColumns == 0 {
            for c in tableView.tableColumns { tableView.removeTableColumn(c) }
            let gutter = NSTableColumn(identifier: .init("gutter"))
            gutter.title = "#"
            gutter.headerCell.alignment = .center
            gutter.width = max(47, CGFloat(String(max(1, model.visibleRowCount)).count) * 9 + 23)
            gutter.resizingMask = []
            gutter.isHidden = !UserDefaults.standard.bool(forKey: "RowNumbers")
            tableView.addTableColumn(gutter)
            for (i, id) in ids.enumerated() {
                let col = NSTableColumn(identifier: id)
                col.minWidth = 48
                col.maxWidth = 2400
                col.width = columnWidths[id] ?? naturalWidth(column: i)
                columnWidths[id] = col.width
                col.resizingMask = .userResizingMask
                tableView.addTableColumn(col)
            }
            lastViewportWidth = -1
        }
        for (i, col) in tableView.tableColumns.dropFirst().enumerated() {
            col.title = model.title(column: i)
            col.headerToolTip = col.title
        }
        tableView.reloadData()
        if let c = focusColumn, c >= model.width { focusColumn = nil }
        if !rows.isEmpty {
            tableView.selectRowIndexes(rows.intersection(IndexSet(integersIn: 0..<visibleCount)), byExtendingSelection: false)

        }
        reloading = false
        resizeToFillIfNeeded()
        selectionChanged()
    }

    func resetSelectionAndRefresh() {
        focusColumn = nil
        wholeColumnIDs.removeAll()
        tableView.deselectAll(nil)
        refresh()
    }

    func updateStatus() {
        guard isViewLoaded else { return }
        let total = model.visibleRowCount
        let rows = total == 1 ? tr("1 row") : tr("%lld rows", total)
        let columns = model.width == 1 ? tr("1 column") : tr("%lld columns", model.width)
        let visible = matches == nil ? rows : tr("%lld of %@", visibleCount, rows)
        counts.stringValue = visible + " · " + columns
        if filterWorker != nil { counts.stringValue = tr("Filtering…") }
        let encoding = model.configuration.encoding.displayName
        let shortName = encoding.split(separator: "(").last.map { String($0).replacingOccurrences(of: ")", with: "") } ?? encoding
        formatLink.title = "  \(shortName)  ·  \(model.configuration.delimiterName)  ·  \(model.serialization.lineEnding.title)"
        formatLink.setAccessibilityLabel(tr("File Format") + " " + formatLink.title)
        if let cell = currentCell {
            selectionInfo.stringValue = GridModel.columnName(cell.column) + String(cell.row + model.headerOffset + 1)
        } else if tableView.numberOfSelectedRows > 0 {
            selectionInfo.stringValue = tr("%lld selected", tableView.numberOfSelectedRows)
        } else if wholeColumnIDs.count > 0 {
            selectionInfo.stringValue = tr("%lld selected", wholeColumnIDs.count)
        } else { selectionInfo.stringValue = "" }

        let blank = query.isEmpty && model.headerOffset == 0 && document.sourceData == nil && !document.changedSinceRead && model.visibleRowCount == 1 && currentCell == nil && tableView.numberOfSelectedRows + wholeColumnIDs.count == 0
        hint.isHidden = filterWorker != nil || !(blank || visibleCount == 0)
        if !hint.isHidden {
            let filtered = !query.isEmpty
            hintSymbol.image = icon(filtered ? "magnifyingglass" : "tablecells")
            hintTitle.stringValue = filtered ? tr("No Matching Rows") : blank ? tr("Open a Table") : tr("No Data Rows")
            hintText.stringValue = filtered ? tr("Try a different word or clear the filter.") :
                blank ? tr("Drop a CSV or TSV file here, or double-click a cell above to start typing.") : tr("Add a row to start editing.")
            hintButton.title = filtered ? tr("Clear Filter") : blank ? tr("Open File…") : tr("Add Row")
        }
        inspector?.update()
        view.window?.toolbar?.validateVisibleItems()
    }
    @objc func hintAction(_ sender: Any?) {
        if !query.isEmpty { clearSearch(sender) }
        else if visibleCount == 0 { rowBelow(sender) }
        else { NSDocumentController.shared.openDocument(sender) }
    }

    func selectionChanged() {
        guard !reloading else { return }
        if tableView.numberOfSelectedRows > 0 { wholeColumnIDs.removeAll() }
        tableView.headerView?.needsDisplay = true
        tableView.needsDisplay = true
        if tableView.numberOfSelectedRows != 1 || wholeColumnIDs.count > 0 { focusColumn = nil }
        tableView.enumerateAvailableRowViews { row, _ in row.needsDisplay = true }
        updateStatus()
    }
    func tableViewSelectionDidChange(_ notification: Notification) { selectionChanged() }
    func selectColumn(_ index: Int, modifiers: NSEvent.ModifierFlags = []) {
        guard model.order.indices.contains(index), document.commitPendingEditing() else { return }
        view.window?.makeFirstResponder(tableView)
        let order = model.columnOrder
        let id = order[index]
        focusColumn = nil
        tableView.deselectAll(nil)
        if modifiers.contains(.shift), let columnAnchor, let anchor = order.firstIndex(of: columnAnchor) {
            wholeColumnIDs = Set(order[min(index,anchor)...max(index,anchor)])
        } else if modifiers.contains(.command) {
            if !wholeColumnIDs.insert(id).inserted { wholeColumnIDs.remove(id) }
            self.columnAnchor = id
        } else {
            wholeColumnIDs = [id]
            columnAnchor = id
        }
        selectionChanged()
    }
    func tableView(_ tableView: NSTableView, didClick tableColumn: NSTableColumn) {
        let index = tableView.column(withIdentifier: tableColumn.identifier)
        if index == 0 { tableView.selectAll(nil); return }
        selectColumn(index - 1, modifiers: NSApp.currentEvent?.modifierFlags ?? [])
        if NSApp.currentEvent?.clickCount == 2 && model.headerOffset == 1 { editHeader(nil) }
    }
    func tableView(_ tableView: NSTableView, shouldReorderColumn columnIndex: Int, toColumn newColumnIndex: Int) -> Bool {
        columnIndex > 0 && newColumnIndex > 0 && !hasActiveEditor
    }
    func tableViewColumnDidMove(_ notification: Notification) {
        guard !reloading, let a = notification.userInfo?["NSOldColumn"] as? Int, let b = notification.userInfo?["NSNewColumn"] as? Int,
              a > 0, b > 0, a != b else { return }
        document.applyChange(tr("Move Column"), refresh: false) { $0.moveColumn(from: a - 1, to: b - 1) }
        focusColumn = nil
        for (i, column) in tableView.tableColumns.dropFirst().enumerated() {
            column.title = model.title(column: i)
            column.headerToolTip = column.title
        }
        updateStatus()
    }
    func tableViewColumnDidResize(_ notification: Notification) {
        guard !reloading, let c = notification.userInfo?["NSTableColumn"] as? NSTableColumn else { return }
        columnWidths[c.identifier] = c.width
    }
    func numberOfRows(in tableView: NSTableView) -> Int { visibleCount }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let id = NSUserInterfaceItemIdentifier("Row")
        let rowView = tableView.makeView(withIdentifier: id, owner: self) as? GridRow ?? GridRow()
        rowView.identifier = id
        rowView.grid = self
        return rowView
    }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let tableColumn, let r = sourceRow(row) else { return nil }
        let column = tableView.column(withIdentifier: tableColumn.identifier) - 1
        let id = NSUserInterfaceItemIdentifier(column < 0 ? "Number" : "Cell")
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? GridCell ?? GridCell(frame: .zero)
        cell.identifier = id
        let field = cell.field
        field.delegate = self
        field.isEditable = false
        field.isSelectable = false
        field.rowID = model.rowID(r)
        field.columnID = nil
        if column < 0 {
            field.stringValue = String(r + model.headerOffset + 1)
            field.textColor = .secondaryLabelColor
            field.font = .monospacedDigitSystemFont(ofSize: max(10, Defaults.fontSize - 2), weight: .medium)
            field.alignment = .right
            field.setAccessibilityLabel(tr("Row %lld", r + model.headerOffset + 1))
        } else if column < model.width {
            let raw = model.literal(row: r, column: column)
            field.columnID = model.columnIDs[model.order[column]]
            let numeric = EditorReader.matchesNumber(raw, mark: model.configuration.decimalMark)
            field.font = numeric ? .monospacedDigitSystemFont(ofSize: Defaults.fontSize, weight: .regular) : .systemFont(ofSize: Defaults.fontSize)
            field.alignment = numeric ? .right : .left
            field.textColor = .labelColor
            let text = raw.replacingOccurrences(of: "\r\n", with: " ↵ ").replacingOccurrences(of: "\n", with: " ↵ ").replacingOccurrences(of: "\r", with: " ↵ ")
            if !query.isEmpty, let range = text.localizedStandardRange(of: query) {
                let marked = NSMutableAttributedString(string: text, attributes: [.font: field.font!, .foregroundColor: NSColor.labelColor])
                marked.addAttribute(.backgroundColor, value: NSColor.systemYellow.withAlphaComponent(0.40), range: NSRange(range, in: text))
                field.attributedStringValue = marked
            } else { field.stringValue = text }
            field.toolTip = raw.isEmpty ? nil : String(raw.prefix(1500))
            field.setAccessibilityLabel(model.title(column: column) + ", " + tr("Row %lld", r + model.headerOffset + 1))
        }
        return cell
    }
}
