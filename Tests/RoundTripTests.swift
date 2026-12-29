import Foundation
import CSVCore

final class RoundTripTests: XCTestCase {
    func testUnicodeAndEscapeMatrix() throws {
        let literals = ["日本語", "000000000000001", "-0.1200e+02", "a,b", "x;y", "半角|全角",
                        "\t", " ' ", "\"quotes\"", "\\file\\", "\r\n", "x\ny", "👩🏽‍💻", " \u{0301}", "e\u{0301}", "汉字，emoji 🌲", ""]
        let table = CSVTable(rows: [literals.map { CSVCell(literal: $0) }, literals.reversed().map { CSVCell(literal: $0) }])
        for delimiter: Character in [",",";","\t","|"] {
            for quoting: CSVQuoting in [.character("\"", escaping: .doubledQuote), .character("\"", escaping: .backslash),
                                        .character("'", escaping: .doubledQuote)] {
                let cfg = CSVConfiguration(delimiter: delimiter, quoting: quoting)
                for eol: CSVLineEnding in [.lf,.crlf,.cr] {
                    for style: CSVQuoteStyle in [.minimal,.all,.preserve] {
                        let opts = CSVWriteOptions(serialization: .init(lineEnding: eol, hasFinalLineEnding: true, hasByteOrderMark: true), quoteStyle: style)
                        let data = try CSVWriter().write(table, configuration: cfg, options: opts)
                        let result = try EditorReader.open(data, as: cfg)
                        XCTAssertEqual(result.table, table)
                        XCTAssertEqual(result.serialization, opts.serialization)
                        XCTAssertEqual(try GridModel(result).encoded(), data)
                    }
                }
            }
        }
    }
    func testCancellationAndSelection() throws {
        var model = GridModel()
        model.insertRows(at: 0, values: (0..<500).map { ["\($0)", $0 % 2 == 0 ? "SHANGHAI" : "Xiamen"] })
        XCTAssertNil(model.filteredRows(matching: "shanghai", cancelled: { true }))
        let matches = model.filteredRows(matching: "shanghai")
        XCTAssertEqual(matches.count, 250)
        XCTAssertEqual(model.selectedTable(rows: IndexSet(matches), columns: [0]).rows.last?.first?.literal, "498")
        XCTAssertEqual(model.visibleRowCount, 501)
    }
    func testEmptyFieldsAndFinalNewline() throws {
        for text in ["\n","\r\n","a,b,\r\n,,\r\n","a,b,\n\nz","a\n\n","a\n\"\"","\"\""," , ,  "] {
            let m = try GridModel(EditorReader.open(Data(text.utf8), as: .init()))
            XCTAssertEqual(try m.encoded(), Data(text.utf8), text)
        }
    }
    func testExplicitLegacySaveRejectsEmoji() throws {
        var model = try GridModel(EditorReader.open(Data("编号,备注\n001,纯文本".utf8)))
        let target = CSVConfiguration(encoding: .gbk)
        let before = try model.encoded(as: target)
        XCTAssertEqual(try EditorReader.open(before, as: target).table, model.table)
        model.edit(row: 0, column: 1, literal: "超出西欧字符集🚲")
        XCTAssertThrowsError(try model.encoded(as: .init(encoding: .windows1252)))
    }
    func testIdentitySameFileAndHardLinks() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let csv = dir.appendingPathComponent("table.csv")
        let alias = dir.appendingPathComponent("alias.csv")
        let link = dir.appendingPathComponent("hard.csv")
        let other = dir.appendingPathComponent("other.csv")
        try Data("原表".utf8).write(to: csv)
        try fm.createSymbolicLink(at: alias, withDestinationURL: csv)
        try fm.linkItem(at: csv, to: link)
        XCTAssertTrue(CSVFileSafety.isSameFile(csv, alias))
        XCTAssertTrue(CSVFileSafety.isSameFile(csv, link))
        XCTAssertFalse(CSVFileSafety.isSameFile(csv, other))
    }
    func testNeverSwallowInvalidBOM() throws {
        XCTAssertThrowsError(try EditorReader.open(Data([0xef, 0xbb, 0xbf, 0xff])))
        XCTAssertThrowsError(try EditorReader.open(Data([0xff, 0xfe, 0x61])))
        XCTAssertThrowsError(try EditorReader.open(Data("a,\"unterminated".utf8), as: .init()))
    }
    func testMoveAfterDeleteAndCopy() throws {
        var model = try GridModel(EditorReader.open(Data("编号,省,城市,附注\n01,安徽,合肥,一\n02,四川,成都,二\n03,广东,深圳,三".utf8)))
        let id = model.rowID(1)
        model.moveColumn(from: 2, to: 0)
        model.deleteColumns(IndexSet([2,3]))
        model.moveRows([1], to: 0)
        XCTAssertEqual(model.rowID(0), id)
        let copy = model.selectedTable(rows: [0,2], columns: [0], includeHeader: true)
        XCTAssertEqual(copy.rows.map { $0.map(\.literal) }, [["城市"],["成都"],["深圳"]])
        XCTAssertEqual(try model.encoded(), Data("城市,编号\n成都,02\n合肥,01\n深圳,03".utf8))
    }
}
