import AppKit
import CSVCore

@MainActor
enum Defaults {
    static func register() {
        UserDefaults.standard.register(defaults: [
            "Stripes": true, "FontSize": 13, "SaveInPlace": false,
            "InspectorHidden": false, "RowNumbers": true
        ])
        updateAppearance()
    }
    static func updateAppearance() {
        switch UserDefaults.standard.integer(forKey: "InterfaceStyle") {
        case 1: NSApp.appearance = NSAppearance(named: .aqua)
        case 2: NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }
    static var fontSize: CGFloat { CGFloat(max(10, min(24, UserDefaults.standard.integer(forKey: "FontSize")))) }
    static var allGrids: [GridViewController] {
        NSDocumentController.shared.documents.compactMap { ($0 as? CSVDocument)?.gridController }
    }
}

@MainActor
func icon(_ name: String, _ label: String? = nil) -> NSImage {
    NSImage(systemSymbolName: name, accessibilityDescription: label) ??
        NSImage(systemSymbolName: "tablecells", accessibilityDescription: label)!
}
@MainActor
func label(_ title: String, size: CGFloat = 13, weight: NSFont.Weight = .regular,
           color: NSColor = .labelColor, wrap: Bool = false) -> NSTextField {
    let field = wrap ? NSTextField(wrappingLabelWithString: title) : NSTextField(labelWithString: title)
    field.font = .systemFont(ofSize: size, weight: weight)
    field.textColor = color
    field.alignment = .left
    if !wrap { field.lineBreakMode = .byTruncatingTail }
    field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return field
}
@MainActor
func stack(_ views: [NSView], vertical: Bool = true, spacing: CGFloat = 8, fill: Bool = true) -> NSStackView {
    let s = NSStackView(views: views)
    s.orientation = vertical ? .vertical : .horizontal
    s.alignment = vertical ? .leading : .centerY
    if vertical && fill {
        for view in views {
            let width = view.widthAnchor.constraint(equalTo: s.widthAnchor)
            width.priority = .init(998)
            width.isActive = true
        }
    }
    s.spacing = spacing
    s.detachesHiddenViews = true
    return s
}
@MainActor
func divider() -> NSBox {
    let box = NSBox()
    box.boxType = .separator
    return box
}
@MainActor
func pinView(_ view: NSView, to parent: NSView, insets: NSEdgeInsets = NSEdgeInsets(), safe: Bool = false) {
    parent.addSubview(view)
    view.translatesAutoresizingMaskIntoConstraints = false
    let guide = parent.safeAreaLayoutGuide
    NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: safe ? guide.leadingAnchor : parent.leadingAnchor, constant: insets.left),
        view.trailingAnchor.constraint(equalTo: safe ? guide.trailingAnchor : parent.trailingAnchor, constant: -insets.right),
        view.topAnchor.constraint(equalTo: safe ? guide.topAnchor : parent.topAnchor, constant: insets.top),
        view.bottomAnchor.constraint(equalTo: safe ? guide.bottomAnchor : parent.bottomAnchor, constant: -insets.bottom)
    ])
}

extension CSVConfiguration {
    var delimiterName: String {
        switch delimiter {
        case ",": return tr("Comma")
        case ";": return tr("Semicolon")
        case "\t": return tr("Tab")
        case "|": return tr("Pipe")
        default: return String(delimiter)
        }
    }
}
extension CSVLineEnding {
    var title: String {
        switch self { case .lf: "LF"; case .cr: "CR"; case .crlf: "CRLF" }
    }
}

@MainActor
final class SettingsController: NSWindowController {
    private let language = NSPopUpButton()
    private let style = NSPopUpButton()
    private let automatic = NSButton(checkboxWithTitle: tr("Automatically save changes to the original file"), target: nil, action: nil)
    private let stripes = NSButton(checkboxWithTitle: tr("Alternating Row Colors"), target: nil, action: nil)
    private let numbers = NSButton(checkboxWithTitle: tr("Show Row Numbers"), target: nil, action: nil)
    private let size = NSPopUpButton()
    private let languages = ["", "zh-Hans", "en"]
    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 445, height: 372), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = tr("Settings")
        window.isReleasedWhenClosed = false
        super.init(window: window)
        let d = UserDefaults.standard
        style.addItems(withTitles: [tr("Automatic"), tr("Light"), tr("Dark")])
        style.selectItem(at: d.integer(forKey: "InterfaceStyle"))
        language.addItems(withTitles: [tr("System Language"),"简体中文","English"])
        language.selectItem(at: languages.firstIndex(of: d.string(forKey: "AppLocale") ?? "") ?? 0)
        for n in 10...24 { size.addItem(withTitle: "\(n) pt") }
        automatic.state = d.bool(forKey: "SaveInPlace") ? .on : .off
        for c: NSControl in [style, language, automatic, stripes, numbers, size] { c.target = self; c.action = #selector(change(_:)) }
        let details = label(tr("With this off, press ⌘S to save. The app keeps a separate recovery draft. Changes to saving and language take effect after reopening the app."),
                            size: 12, color: .secondaryLabelColor, wrap: true)
        let content = stack([
            label(tr("Appearance"), weight: .semibold),
            stack([label(tr("Window Appearance")), NSView(), style], vertical: false),
            stack([label(tr("Language")), NSView(), language], vertical: false),
            stack([label(tr("Table Text Size")), NSView(), size], vertical: false),
            stripes, numbers, divider(), label(tr("Saving"), weight: .semibold), automatic, details
        ], spacing: 13)
        pinView(content, to: window.contentView!, insets: .init(top: 20, left: 26, bottom: 24, right: 26))
        window.setContentSize(NSSize(width: 445, height: content.fittingSize.height + 44))
        window.center()
    }
    required init?(coder: NSCoder) { fatalError() }
    override func showWindow(_ sender: Any?) {
        size.selectItem(at: Int(Defaults.fontSize) - 10)
        stripes.state = UserDefaults.standard.bool(forKey: "Stripes") ? .on : .off
        numbers.state = UserDefaults.standard.bool(forKey: "RowNumbers") ? .on : .off
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(sender)
    }
    @objc private func change(_ sender: NSControl) {
        let d = UserDefaults.standard
        if sender === style {
            d.set(style.indexOfSelectedItem, forKey: "InterfaceStyle")
            Defaults.updateAppearance()
        } else if sender === language {
            let selected = languages[language.indexOfSelectedItem]
            d.set(selected, forKey: "AppLocale")
            if selected.isEmpty { d.removeObject(forKey: "AppleLanguages") }
            else { d.set([selected], forKey: "AppleLanguages") }
        } else if sender === automatic {
            d.set(automatic.state == .on, forKey: "SaveInPlace")
        } else {
            d.set(size.indexOfSelectedItem + 10, forKey: "FontSize")
            d.set(stripes.state == .on, forKey: "Stripes")
            d.set(numbers.state == .on, forKey: "RowNumbers")
            for grid in Defaults.allGrids { grid.updateStyle(fit: true) }
        }
    }
}

@MainActor
final class HelpController: NSWindowController {
    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 485, height: 432), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = tr("Table Tool Help")
        window.isReleasedWhenClosed = false
        super.init(window: window)
        let topics = [
            ("Editing", "Double-click a cell or press Return to edit. Tab moves to the next column. Press ⌘Return for a larger editor with multiple lines."),
            ("Selecting Data", "Click a row number or a column heading to select it. Drag to reorder. Right-click for more commands. Use Control–Return to add a row."),
            ("Filtering", "Press ⌘F to filter rows. ⌘G moves to the next result. Saving always includes hidden rows. Export lets you copy just the filtered results."),
            ("File Format", "Press ⌥⌘I to check the encoding and delimiter. Changing the header only affects the view. Press ⇧⌘E to convert a copy for Excel or other apps.")
        ]
        var views = [NSView]()
        for (title, details) in topics {
            views.append(stack([label(tr(title), size: 14, weight: .semibold),
                                label(tr(details), size: 13, color: .secondaryLabelColor, wrap: true)], spacing: 5))
        }
        let body = stack(views, spacing: 20)
        pinView(body, to: window.contentView!, insets: .init(top: 24, left: 28, bottom: 26, right: 28))
        window.setContentSize(.init(width: 485, height: body.fittingSize.height + 50))
        window.center()
    }
    required init?(coder: NSCoder) { fatalError() }
}
