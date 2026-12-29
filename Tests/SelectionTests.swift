import Foundation
import CSVCore

final class SelectionTests: XCTestCase {
    func testFilteredCopyPreservesQuotesAndWidths() throws {
        let data = Data("\"ID\",城市,备注\r\n\"01\",厦门\r\n02,广州,普通\r\n03,厦门,\"\"\r\n".utf8)
        let model = try GridModel(EditorReader.open(data, as: .init(firstRowAsHeader: true)))
        let rows = model.filteredRows(matching: "厦门")
        let table = model.selectedTable(rows: IndexSet(rows), columns: [], includeHeader: true)
        let result = GridModel(table: table, configuration: model.configuration, serialization: model.serialization)
        XCTAssertEqual(try result.encoded(), Data("\"ID\",城市,备注\r\n\"01\",厦门\r\n03,厦门,\"\"\r\n".utf8))
        XCTAssertEqual(try model.encoded(), data)
    }
    func testFilteredCopyRespectsDisplayedOrder() throws {
        let data = Data("商品,\"数量\",城市\n\"咖啡\",1,杭州\n茶,2,广州".utf8)
        var model = try GridModel(EditorReader.open(data, as: .init(firstRowAsHeader: true)))
        model.moveColumn(from: 2, to: 0)
        let chosen = model.selectedTable(rows: [0], columns: [], includeHeader: true)
        let result = GridModel(table: chosen, configuration: model.configuration, serialization: model.serialization)
        XCTAssertEqual(try result.encoded(), Data("城市,商品,\"数量\"\n杭州,\"咖啡\",1".utf8))
        let selected = model.selectedTable(rows: [0], columns: [1], includeHeader: false)
        XCTAssertEqual(try GridModel(table: selected).encoded(), Data("\"咖啡\"".utf8))
    }
    func testFirstPasteUsesClipboardWidth() throws {
        var model = GridModel()
        let data = Data("编号\t名称\n0002\t桂花\n0003".utf8)
        let table = try EditorReader.open(data, as: .init(delimiter: "\t")).table
        model.pasteAtOrigin(table, pristine: true)
        XCTAssertEqual(model.width, 2)
        XCTAssertEqual(model.visibleRowCount, 3)
        XCTAssertEqual(try model.encoded(), Data("编号,名称\n0002,桂花\n0003".utf8))
    }
    func testPasteOverExistingTableKeepsOtherCells() throws {
        var model = try GridModel(EditorReader.open(Data("a,b,原有内容\n1,2,数据".utf8), as: .init()))
        let table = try EditorReader.open(Data("x,y".utf8), as: .init()).table
        model.pasteAtOrigin(table, pristine: false)
        XCTAssertEqual(try model.encoded(), Data("x,y,原有内容\n1,2,数据".utf8))
        var blank = GridModel()
        blank.pasteAtOrigin(CSVTable(rows: [[CSVCell(literal: "A")]]), pristine: true)
        XCTAssertEqual(blank.width, 3)
    }
}
