import Foundation
import CSVCore

/// Display indices are never persisted as column identities. A drag only changes
/// this permutation. Stored rows and their original lengths remain untouched.
struct GridModel: Equatable, Sendable {
    var table: CSVTable
    private(set) var rowIDs: [UUID]
    private(set) var columnIDs: [UUID]
    private(set) var order: [Int]
    var configuration: CSVConfiguration
    var serialization: CSVSerialization

    init(table: CSVTable = CSVTable(rows: [Array(repeating: CSVCell(literal: ""), count: 3)]),
         configuration: CSVConfiguration = .init(), serialization: CSVSerialization = .init()) {
        self.table = table
        rowIDs = table.rows.map { _ in UUID() }
        let width = max(1, table.columnCount)
        columnIDs = (0..<width).map { _ in UUID() }
        order = Array(0..<width)
        self.configuration = configuration
        self.serialization = serialization
    }

    init(_ result: CSVReadResult) {
        self.init(table: result.table, configuration: result.configuration, serialization: result.serialization)
    }

    var headerOffset: Int { configuration.firstRowAsHeader && !table.rows.isEmpty ? 1 : 0 }
    var visibleRowCount: Int { table.rows.count - headerOffset }
    var width: Int { order.count }
    var columnOrder: [UUID] { order.map { columnIDs[$0] } }
    func rowID(_ row: Int) -> UUID? {
        let i = row + headerOffset
        return row >= 0 && rowIDs.indices.contains(i) ? rowIDs[i] : nil
    }
    func rowIndex(_ id: UUID) -> Int? {
        guard let index = rowIDs.firstIndex(of: id), index >= headerOffset else { return nil }
        return index - headerOffset
    }
    func literal(row: Int, column: Int) -> String {
        let r = row + headerOffset
        guard row >= 0, table.rows.indices.contains(r), order.indices.contains(column) else { return "" }
        let c = order[column]
        return table.rows[r].indices.contains(c) ? table.rows[r][c].literal : ""
    }
    static func columnName(_ i: Int) -> String {
        var n = i + 1
        var label = ""
        while n > 0 {
            n -= 1
            label.insert(Character(Unicode.Scalar(65 + n % 26)!), at: label.startIndex)
            n /= 26
        }
        return label
    }
    func header(column: Int) -> String {
        guard headerOffset == 1, order.indices.contains(column) else { return "" }
        let c = order[column]
        return table.rows[0].indices.contains(c) ? table.rows[0][c].literal : ""
    }
    func title(column: Int) -> String {
        let field = header(column: column)
        return field.isEmpty ? Self.columnName(column) : field
    }

    private mutating func set(_ literal: String, at record: Int, column: Int) {
        guard table.rows.indices.contains(record), order.indices.contains(column) else { return }
        let c = order[column]
        while table.rows[record].count <= c { table.rows[record].append(CSVCell(literal: "")) }
        let previous = table.rows[record][c]
        table.rows[record][c] = CSVCell(literal: literal, wasQuoted: previous.wasQuoted)
    }
    mutating func edit(row: Int, column: Int, literal: String) {
        guard row >= 0, !self.literal(row: row, column: column).utf8.elementsEqual(literal.utf8) else { return }
        set(literal, at: row + headerOffset, column: column)
    }
    mutating func editHeader(column: Int, literal: String) {
        if headerOffset == 1 { set(literal, at: 0, column: column) }
    }
    mutating func insertRows(at index: Int, values: [[String]]? = nil) {
        let destination = min(max(0, index), visibleRowCount) + headerOffset
        let data = values ?? [Array(repeating: "", count: width)]
        let desired = data.reduce(0) { max($0, $1.count) }
        while width < desired { insertColumn(at: width) }
        let newRows = data.map { fields -> [CSVCell] in
            var cells = Array(repeating: CSVCell(literal: ""), count: width)
            for (c, value) in fields.enumerated() { cells[order[c]] = CSVCell(literal: value) }
            return cells
        }
        table.rows.insert(contentsOf: newRows, at: destination)
        rowIDs.insert(contentsOf: newRows.map { _ in UUID() }, at: destination)
    }
    mutating func paste(_ matrix: [[String]], row: Int, column: Int) {
        guard row >= 0, row <= visibleRowCount, column >= 0, column < width, !matrix.isEmpty else { return }
        let target = column + matrix.reduce(0) { max($0, $1.count) }
        while width < target { insertColumn(at: width) }
        if visibleRowCount < row + matrix.count {
            insertRows(at: visibleRowCount, values: Array(repeating: [], count: row + matrix.count - visibleRowCount))
        }
        for (r, fields) in matrix.enumerated() {
            for (c, string) in fields.enumerated() { set(string, at: row + headerOffset + r, column: column + c) }
        }
    }
    /// A pristine document has three placeholder columns. When a complete
    /// table is pasted into A1, use its actual shape, including short rows.
    mutating func pasteAtOrigin(_ input: CSVTable, pristine: Bool) {
        guard !input.rows.isEmpty else { return }
        if pristine, headerOffset == 0, visibleRowCount == 1,
           table.rows[0].allSatisfy({ $0.literal.isEmpty }),
           input.rows.count > 1 || input.columnCount > 1 {
            self = GridModel(table: input, configuration: configuration, serialization: serialization)
        } else {
            paste(input.rows.map { $0.map(\.literal) }, row: 0, column: 0)
        }
    }
    mutating func deleteRows(_ indexes: IndexSet) {
        let valid = indexes.intersection(IndexSet(integersIn: 0..<visibleRowCount))
        let offset = headerOffset
        for range in valid.rangeView.reversed() {
            let stored = (range.lowerBound + offset)..<(range.upperBound + offset)
            table.rows.removeSubrange(stored)
            rowIDs.removeSubrange(stored)
        }
    }
    mutating func insertColumn(at index: Int) {
        let previousWidth = width
        for r in table.rows.indices {
            while table.rows[r].count <= previousWidth { table.rows[r].append(CSVCell(literal: "")) }
        }
        columnIDs.append(UUID())
        order.insert(previousWidth, at: min(max(0, index), previousWidth))
    }
    mutating func deleteColumns(_ indexes: IndexSet) {
        let storage = IndexSet(indexes.compactMap { order.indices.contains($0) ? order[$0] : nil })
        guard !storage.isEmpty, storage.count < width else { return }
        for r in table.rows.indices {
            for c in storage.reversed() where table.rows[r].indices.contains(c) { table.rows[r].remove(at: c) }
            if table.rows[r].isEmpty { table.rows[r] = [CSVCell(literal: "")] }
        }
        for c in storage.reversed() { columnIDs.remove(at: c) }
        order = order.compactMap { storage.contains($0) ? nil : $0 - storage.count(in: 0..<$0) }
    }
    mutating func moveColumn(from: Int, to: Int) {
        guard order.indices.contains(from), order.indices.contains(to) else { return }
        let old = order.remove(at: from)
        order.insert(old, at: to)
    }
    mutating func moveRows(_ indexes: IndexSet, to: Int) {
        let valid = indexes.intersection(IndexSet(integersIn: 0..<visibleRowCount))
        guard !valid.isEmpty else { return }
        let rows = valid.map { table.rows[$0 + headerOffset] }
        let ids = valid.map { rowIDs[$0 + headerOffset] }
        let end = min(max(0, to), visibleRowCount)
        let destination = end - valid.count(in: 0..<end) + headerOffset
        deleteRows(valid)
        table.rows.insert(contentsOf: rows, at: destination)
        rowIDs.insert(contentsOf: ids, at: destination)
    }
    mutating func sort(column: Int, ascending: Bool) {
        guard order.indices.contains(column), visibleRowCount > 1 else { return }
        let c = order[column], start = headerOffset
        func value(_ row: Int) -> String { table.rows[row].indices.contains(c) ? table.rows[row][c].literal : "" }
        let sorted = (start..<table.rows.count).sorted { a, b in
            let left = value(a), right = value(b)
            if left.isEmpty != right.isEmpty { return right.isEmpty }
            let result = left.localizedStandardCompare(right)
            return ascending ? result == .orderedAscending : result == .orderedDescending
        }
        let records = Array(0..<start) + sorted
        table.rows = records.map { table.rows[$0] }
        rowIDs = records.map { rowIDs[$0] }
    }
    /// Filter is a view over storage. Saving never serializes only search results.
    func filteredRows(matching query: String) -> [Int] {
        filteredRows(matching: query, cancelled: { false }) ?? []
    }
    func filteredRows(matching query: String, cancelled: () -> Bool) -> [Int]? {
        guard !query.isEmpty else { return Array(0..<visibleRowCount) }
        let offset = headerOffset
        var result = [Int]()
        for row in 0..<visibleRowCount {
            if (row & 127) == 0 && cancelled() { return nil }
            if table.rows[row + offset].contains(where: { $0.literal.localizedStandardContains(query) }) { result.append(row) }
        }
        return result
    }
    func selectedTable(rows: IndexSet, columns: IndexSet, includeHeader: Bool = false) -> CSVTable {
        let natural = columns.isEmpty && order.elementsEqual(0..<width)
        let stored = columns.isEmpty ? order : columns.compactMap { order.indices.contains($0) ? order[$0] : nil }
        func selected(_ row: [CSVCell]) -> [CSVCell] {
            if natural { return row }
            return stored.map { row.indices.contains($0) ? row[$0] : CSVCell(literal: "") }
        }
        var result = [[CSVCell]]()
        result.reserveCapacity(rows.count + headerOffset)
        if includeHeader && headerOffset == 1 { result.append(selected(table.rows[0])) }
        for r in rows where r < visibleRowCount { result.append(selected(table.rows[r + headerOffset])) }
        return CSVTable(rows: result)
    }
    func encoded(as target: CSVConfiguration? = nil, format: CSVSerialization? = nil,
                 quoteStyle: CSVQuoteStyle = .preserve, convertNumbers: Bool = false) throws -> Data {
        let available = table.columnCount
        let options = CSVWriteOptions(serialization: format ?? serialization,
            columnOrder: order.filter { $0 < available },
            literalPolicy: convertNumbers ? .convertDecimalMark(from: configuration.decimalMark) : .preserve,
            quoteStyle: quoteStyle, padRaggedRows: false)
        return try CSVWriter().write(table, configuration: target ?? configuration, options: options)
    }
}
