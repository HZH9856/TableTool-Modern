import Foundation
import CSVCore

final class ModernTests: XCTestCase {
    func testMixedQuotesAndRaggedEdits() throws {
        let text = "编号,城市,备注\r\n001,\"北京\",\"含,分隔\"\r\n002,上海\r\n\r\n003,广州,\r\n"
        var model = try GridModel(EditorReader.open(Data(text.utf8)))
        XCTAssertEqual(model.width, 3)
        XCTAssertEqual(try model.encoded(), Data(text.utf8))
        model.configuration.firstRowAsHeader = true
        model.edit(row: 0, column: 1, literal: "南京")
        XCTAssertEqual(try model.encoded(), Data(text.replacingOccurrences(of: "北京", with: "南京").utf8))
    }
    func testWideUnicodeByteOrder() throws {
        for encoding in [CSVEncoding.utf8, .utf16LittleEndian, .utf16BigEndian, .utf32LittleEndian, .utf32BigEndian] {
            let text = "编号,商品\r\n001,花🌻\r\n002,茶\r\n"
            let config = CSVConfiguration(encoding: encoding)
            let parse = try EditorReader.open(Data(text.utf8))
            let output = try GridModel(parse).encoded(as: config, format: .init(lineEnding: .crlf, hasFinalLineEnding: true, hasByteOrderMark: true))
            let read = try EditorReader.open(output)
            XCTAssertEqual(read.configuration.encoding, encoding)
            XCTAssertEqual(read.table, parse.table)
            XCTAssertEqual(try GridModel(read).encoded(), output)
        }
    }
    func testPipesAndTabs() throws {
        for sep: Character in ["|", "\t", ";", ","] {
            let text = ["sku", "description", "time"].joined(separator: String(sep)) + "\n" + ["001", "\"Hello,\nthere\"", "09:00"].joined(separator: String(sep)) + "\n"
            let model = try GridModel(EditorReader.open(Data(text.utf8)))
            XCTAssertEqual(model.configuration.delimiter, sep)
            XCTAssertEqual(model.visibleRowCount, 1)
            XCTAssertEqual(model.literal(row: 0, column: 1), "Hello,\nthere")
            XCTAssertEqual(try model.encoded(), Data(text.utf8))
        }
    }
    func testOneRecordAndEmpty() throws {
        let model = try GridModel(EditorReader.open(Data("安,乙,丙".utf8)))
        XCTAssertEqual(model.visibleRowCount, 1)
        XCTAssertEqual(model.width, 3)
        var empty = try GridModel(EditorReader.open(Data()))
        XCTAssertEqual(empty.width, 1)
        XCTAssertEqual(try empty.encoded(), Data())
        empty.insertRows(at: 0)
        XCTAssertEqual(try empty.encoded(), Data("\"\"".utf8))
    }
    func testEditingWhileFiltered() throws {
        let data = Data("id,city\n001,武汉\n002,上海\n003,苏州\n004,上海\n".utf8)
        var model = try GridModel(EditorReader.open(data))
        XCTAssertEqual(model.filteredRows(matching: "上海"), [1,3])
        model.edit(row: 1, column: 1, literal: "南京")
        XCTAssertEqual(model.filteredRows(matching: "上海"), [3])
        XCTAssertEqual(try model.encoded(), Data("id,city\n001,武汉\n002,南京\n003,苏州\n004,上海\n".utf8))
    }
    func testReorderEditAndPaste() throws {
        var model = try GridModel(EditorReader.open(Data("id,name,balance\n001,李,1.00\n002,朱,2.00\n".utf8)))
        model.moveColumn(from: 2, to: 0)
        model.edit(row: 0, column: 0, literal: "1.05")
        model.paste([["张","你好"], ["钱","再见"]], row: 1, column: 2)
        model.editHeader(column: 3, literal: "备注")
        XCTAssertEqual(try model.encoded(), Data("balance,id,name,备注\n1.05,001,李,\n2.00,002,张,你好\n,,钱,再见\n".utf8))
        model.deleteColumns(IndexSet([0,2]))
        model.moveRows(IndexSet([0,2]), to: 3)
        XCTAssertEqual(try model.encoded(), Data("id,备注\n002,你好\n001,\n,再见\n".utf8))
        model.deleteColumns(IndexSet([0,1]))
        XCTAssertEqual(model.width, 2)
    }
    func testByteExactCellEdits() throws {
        var model = try GridModel(EditorReader.open(Data("café,000123\n".utf8)))
        model.edit(row: 0, column: 0, literal: "cafe\u{0301}")
        XCTAssertEqual(try model.encoded(), Data("cafe\u{0301},000123\n".utf8))
    }
    func testSafeExport() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("copy.csv")
        let original = Data("original".utf8)
        try original.write(to: url)
        let model = try GridModel(EditorReader.open(Data("id,city\n01,上海\n".utf8)))
        XCTAssertThrowsError(try CSVFileSafety.export(model.encoded(as: .init(encoding: .windows1252)), to: url))
        XCTAssertEqual(try Data(contentsOf: url), original)
        XCTAssertThrowsError(try CSVFileSafety.export(original, to: dir))
        try CSVFileSafety.export(model.encoded(), to: url)
        XCTAssertEqual(try Data(contentsOf: url), try model.encoded())
    }
    func testCRLFAndCombiningMarkCannotHideDelimiter() throws {
        var model = GridModel()
        model.edit(row: 0, column: 0, literal: "a\r\nb")
        model.edit(row: 0, column: 1, literal: ",\u{0301}")
        XCTAssertThrowsError(try model.encoded(as: .init(quoting: .none)))
        XCTAssertEqual(try EditorReader.open(model.encoded(), as: .init()).table, model.table)
    }
    func testManualEncodingAndExportGBK() throws {
        let text = "编号,商品,城市,备注\r\n001,红茶,北京,你好世界\r\n002,咖啡,广州,中文测试\r\n"
        let model = try GridModel(EditorReader.open(Data(text.utf8)))
        for format: CSVEncoding in [.gbk,.gb18030] {
            let bytes = try model.encoded(as: .init(encoding: format))
            let reopened = try GridModel(EditorReader.open(bytes))
            XCTAssertEqual(reopened.table, model.table)
            XCTAssertEqual(try reopened.encoded(), bytes)
            XCTAssertEqual(try EditorReader.open(bytes, as: .init(encoding: format)).table, model.table)
        }
    }
    func testSortKeepsHeadersAndIDs() throws {
        var model = GridModel(try EditorReader.open(Data("item,id\nSample 12,002\nSample 2,001\nSample 16,003".utf8)))
        let id = model.rowID(0)
        model.sort(column: 0, ascending: true)
        XCTAssertEqual(model.rowID(1), id)
        XCTAssertEqual(model.title(column: 0), "item")
        XCTAssertEqual(model.literal(row: 0, column: 1), "001")
        XCTAssertEqual(GridModel.columnName(702), "AAA")
    }
    func testNumericConversionIsOptIn() throws {
        let model = try GridModel(EditorReader.open(Data("id;price;memo\n001;001,2300;line.2\n002;250,10;ok".utf8)))
        let target = CSVConfiguration(delimiter: ";", decimalMark: .point)
        XCTAssertEqual(try model.encoded(as: target), Data("id;price;memo\n001;001,2300;line.2\n002;250,10;ok".utf8))
        XCTAssertEqual(try model.encoded(as: target, convertNumbers: true), Data("id;price;memo\n001;001.2300;line.2\n002;250.10;ok".utf8))
    }
}
