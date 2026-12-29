import Foundation

public struct CSVWriter: CSVWriting {
    public init() {}

    public func write(_ table: CSVTable, configuration: CSVConfiguration,
                      options: CSVWriteOptions = CSVWriteOptions()) throws -> Data {
        try configuration.validate()
        let width = table.columnCount
        let order = options.columnOrder ?? Array(0..<width)
        guard order.count == width, Set(order) == Set(0..<width) else { throw CSVError.invalidColumnOrder }
        let preserveWidths = !options.padRaggedRows && order.elementsEqual(0..<width)
        let separator = configuration.delimiter.unicodeScalars.first!
        let newline = options.serialization.lineEnding.rawValue
        let quote: Unicode.Scalar?
        let backslash: Bool
        switch configuration.quoting {
        case .none: quote = nil; backslash = false
        case .character(let c, let escape): quote = c.unicodeScalars.first; backslash = escape == .backslash
        }
        var text = ""
        for (r, row) in table.rows.enumerated() {
            let count = preserveWidths ? row.count : width
            guard count > 0 else { throw CSVError.invalidConfiguration("A zero-field row has no lossless CSV representation") }
            if r > 0 { text += newline }
            for c in 0..<count {
                if c > 0 { text.unicodeScalars.append(separator) }
                let pos = order[c]
                let cell = pos < row.count ? row[pos] : CSVCell(literal: "")
                var value = cell.literal
                if case .convertDecimalMark(let source) = options.literalPolicy, !(configuration.firstRowAsHeader && r == 0) {
                    value = CSVNumber.convert(value, from: source, to: configuration.decimalMark)
                }
                let emptyFinalRecord = count == 1 && value.isEmpty && r + 1 == table.rows.count && !options.serialization.hasFinalLineEnding
                let conflict = value.unicodeScalars.contains { $0 == separator || $0 == "\r" || $0 == "\n" || $0 == quote }
                // A literal U+FEFF at byte zero must not turn into a BOM on the next read.
                let ambiguousMark = r == 0 && c == 0 && value.unicodeScalars.first == "\u{feff}" && !options.serialization.hasByteOrderMark
                let required = conflict || emptyFinalRecord || ambiguousMark
                if let quote {
                    let quoted = required || options.quoteStyle == .all || (options.quoteStyle == .preserve && cell.wasQuoted)
                    if quoted {
                        text.unicodeScalars.append(quote)
                        for ch in value.unicodeScalars {
                            if ch == quote || (backslash && ch == "\\") { text.unicodeScalars.append(backslash ? "\\" : quote) }
                            text.unicodeScalars.append(ch)
                        }
                        text.unicodeScalars.append(quote)
                    } else { text += value }
                } else {
                    guard !required else {
                        throw CSVError.malformedField(.init(line: r + 1, column: c + 1), reason: "Field cannot be represented without quoting")
                    }
                    text += value
                }
            }
        }
        if !table.rows.isEmpty && options.serialization.hasFinalLineEnding { text += newline }
        // Validate the whole output first. Only locate the offending field on failure.
        do { return try CSVCodec.encode(text, encoding: configuration.encoding, bom: options.serialization.hasByteOrderMark) }
        catch CSVError.encodingFailed {
            for (r, row) in table.rows.enumerated() {
                for (c, pos) in order.enumerated() where row.indices.contains(pos) {
                    if (try? CSVCodec.encode(row[pos].literal, encoding: configuration.encoding, bom: false)) == nil {
                        throw CSVError.encodingFailed(configuration.encoding, row: r + 1, column: c + 1)
                    }
                }
            }
            throw CSVError.encodingFailed(configuration.encoding, row: nil, column: nil)
        }
    }
}
