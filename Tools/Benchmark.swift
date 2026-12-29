import Foundation
import CSVCore

@main struct Benchmark {
    static func main() throws {
        let n = Int(CommandLine.arguments.dropFirst().first ?? "100000") ?? 100000
        var text = "id,城市,订单日期,单价,数量,备注\r\n"
        for i in 0..<n {
            let city = i % 5 == 0 ? "上海" : "杭州"
            text += "00\(i),\(city),2026-12-30,129.99,\(i % 97),\"汉字, abc 😀\"\r\n"
        }
        let bytes = Data(text.utf8)
        let t0 = CFAbsoluteTimeGetCurrent()
        var model = try GridModel(EditorReader.open(bytes))
        let t1 = CFAbsoluteTimeGetCurrent()
        let rows = model.filteredRows(matching: "上海")
        let t2 = CFAbsoluteTimeGetCurrent()
        let output = try model.encoded()
        let t3 = CFAbsoluteTimeGetCurrent()
        precondition(output == bytes && rows.count == (n + 4) / 5 && model.visibleRowCount == n)
        model.edit(row: n-1, column: 4, literal: "999")
        precondition(model.literal(row: n-1, column: 4) == "999")
        print("rows=\(n) bytes=\(bytes.count) matches=\(rows.count) strict byte round-trip OK")
        print(String(format:"Open %.3f s · filter %.3f s · encode %.3f s",t1-t0,t2-t1,t3-t2))
    }
}
