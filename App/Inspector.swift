import AppKit
import CSVCore

@MainActor
final class FormatFields: NSObject {
    let encoding = NSPopUpButton()
    let separator = NSPopUpButton()
    let quote = NSPopUpButton()
    let decimal = NSPopUpButton()
    let separators: [Character] = [",", ";", "\t", "|"]
    let encodings: [CSVEncoding] = {
        let first: [CSVEncoding] = [.utf8, .gbk, .gb18030, .utf16LittleEndian, .utf16BigEndian, .windows1252]
        return first + CSVEncoding.allCases.filter { !first.contains($0) }
    }()
    let quoting: [CSVQuoting] = [.character("\"", escaping: .doubledQuote), .character("\"", escaping: .backslash),
                                .character("'", escaping: .doubledQuote), .none]
    var controls: [NSPopUpButton] { [encoding, separator, quote, decimal] }
    var titles: [String] { [tr("Encoding"),tr("Separator"),tr("Quote"),tr("Decimal Mark")] }
    override init() {
        super.init()
        encoding.addItems(withTitles: encodings.map(\.displayName))
        separator.addItems(withTitles: [tr("Comma") + "  ( , )", tr("Semicolon") + "  ( ; )", tr("Tab") + "  ( ⇥ )", tr("Pipe") + "  ( | )"])
        quote.addItems(withTitles: [tr("Double quote"),tr("Double quote / backslash"),tr("Single quote"),tr("No quoting")])
        decimal.addItems(withTitles: [tr("Decimal point ."), tr("Decimal comma ,")])
        for (i, control) in controls.enumerated() {
            control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            control.setAccessibilityLabel(titles[i])
            control.toolTip = titles[i]
        }
    }
    func load(_ config: CSVConfiguration) {
        encoding.selectItem(at: encodings.firstIndex(of: config.encoding) ?? 0)
        separator.selectItem(at: separators.firstIndex(of: config.delimiter) ?? 0)
        quote.selectItem(at: quoting.firstIndex(of: config.quoting) ?? 0)
        decimal.selectItem(at: config.decimalMark == .point ? 0 : 1)
    }
    func configuration(header: Bool) -> CSVConfiguration {
        CSVConfiguration(encoding: encodings[encoding.indexOfSelectedItem], delimiter: separators[separator.indexOfSelectedItem],
                         quoting: quoting[quote.indexOfSelectedItem], decimalMark: decimal.indexOfSelectedItem == 0 ? .point : .comma,
                         firstRowAsHeader: header)
    }
}

@MainActor
final class FlippedView: NSView { override var isFlipped: Bool { true } }

@MainActor
final class InspectorController: NSViewController {
    weak var grid: GridViewController?
    let fields = FormatFields()
    let header = NSButton(checkboxWithTitle: tr("Use First Row as Header"), target: nil, action: nil)
    let notice = label("", size: 12, color: .secondaryLabelColor, wrap: true)
    let format = label("", size: 12, color: .secondaryLabelColor)
    let selectionTitle = label("", size: 13, weight: .semibold)
    let preview = label("", size: 13, color: .secondaryLabelColor, wrap: true)
    let edit = NSButton(title: tr("Edit Cell…"), target: nil, action: nil)
    let export = NSButton(title: tr("Export Copy…"), target: nil, action: nil)
    init(grid: GridViewController) {
        self.grid = grid
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func loadView() {
        view = NSView(frame: .init(x: 0, y: 0, width: 288, height: 650))
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.automaticallyAdjustsContentInsets = false
        pinView(scroll, to: view, safe: true)
        let content = FlippedView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = content
        let clip = scroll.contentView
        NSLayoutConstraint.activate([content.topAnchor.constraint(equalTo: clip.topAnchor),
            content.leadingAnchor.constraint(equalTo: clip.leadingAnchor), content.widthAnchor.constraint(equalTo: clip.widthAnchor)])
        let heading = label(tr("File Format"), size: 16, weight: .semibold)
        header.target = self
        header.action = #selector(headerChanged(_:))
        header.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        var items: [NSView] = [heading, header]
        for (i, control) in fields.controls.enumerated() {
            control.target = self
            control.action = #selector(formatChanged(_:))
            items.append(stack([label(fields.titles[i], size: 12, weight: .medium, color: .secondaryLabelColor), control], spacing: 4))
        }
        notice.maximumNumberOfLines = 4
        preview.maximumNumberOfLines = 5
        preview.lineBreakMode = .byTruncatingTail
        preview.isSelectable = true
        edit.target = grid
        edit.action = #selector(GridViewController.editInSheet(_:))
        edit.bezelStyle = .rounded
        edit.image = icon("pencil")
        edit.imagePosition = .imageLeading
        export.target = grid?.document
        export.action = #selector(CSVDocument.convertFormat(_:))
        export.bezelStyle = .rounded
        export.image = icon("square.and.arrow.up")
        export.imagePosition = .imageLeading
        export.controlSize = .large
        let row = stack([selectionTitle, NSView(), edit], vertical: false)
        items += [format, notice, export, divider(), row, preview]
        let layout = stack(items, spacing: 14)
        layout.setCustomSpacing(9, after: format)
        layout.setCustomSpacing(4, after: row)
        layout.setCustomSpacing(18, after: export)
        pinView(layout, to: content, insets: .init(top: 17, left: 19, bottom: 25, right: 19))
        update()
    }
    override func viewDidAppear() { super.viewDidAppear(); update() }
    func update() {
        guard isViewLoaded, let grid else { return }
        let doc = grid.document
        let config = doc.configuration
        fields.load(config)
        header.state = config.firstRowAsHeader ? .on : .off
        header.isEnabled = !doc.model.table.rows.isEmpty
        for control in fields.controls { control.isEnabled = doc.canReinterpret }
        let bom = doc.serialization.hasByteOrderMark ? "  ·  BOM" : ""
        format.stringValue = tr("Line ending") + "  ·  \(doc.serialization.lineEnding.title)" + bom
        if !doc.canReinterpret { notice.stringValue = tr("Save before changing the input format. You can export a copy at any time.") }
        else if doc.needsEncodingCheck { notice.stringValue = tr("Encoding was estimated. Check the text before editing.") }
        else if config.quoting == .none { notice.stringValue = tr("Quotes are literal. Check the columns before editing.") }
        else { notice.stringValue = "" }
        notice.isHidden = notice.stringValue.isEmpty
        if let cell = grid.currentCell {
            selectionTitle.stringValue = GridModel.columnName(cell.column) + String(cell.row + grid.model.headerOffset + 1)
            let value = grid.model.literal(row: cell.row, column: cell.column)
            preview.stringValue = value.isEmpty ? tr("Empty cell") : String(value.prefix(1024))
            preview.textColor = value.isEmpty ? .secondaryLabelColor : .labelColor
            edit.isHidden = false
        } else {
            selectionTitle.stringValue = tr("Selection")
            if grid.tableView.numberOfSelectedRows > 0 {
                let count = grid.tableView.numberOfSelectedRows
                preview.stringValue = count == 1 ? tr("1 row selected") : tr("%lld rows selected", count)
            } else if grid.wholeColumnIDs.count > 0 {
                let count = grid.wholeColumnIDs.count
                preview.stringValue = count == 1 ? tr("1 column selected") : tr("%lld columns selected", count)
            } else { preview.stringValue = tr("Select a cell to see its full value.") }
            preview.textColor = .secondaryLabelColor
            edit.isHidden = true
        }
    }
    @objc private func headerChanged(_ sender: Any?) { grid?.document.useHeader(header.state == .on) }
    @objc private func formatChanged(_ sender: Any?) {
        guard let grid else { return }
        let config = fields.configuration(header: header.state == .on)
        do { try grid.document.reinterpret(config) }
        catch { update(); grid.show(error) }
    }
}
