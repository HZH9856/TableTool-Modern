// Standalone assertion functions for the CLT-only runner. Xcode's swift test uses XCTest directly.
import Foundation

class XCTestCase {}
enum CheckError: Error { case missingValue }
var failures = 0
var casesRun = 0

func XCTFail(_ message: String, file: StaticString = #filePath, line: UInt = #line) {
    failures += 1
    print("FAIL \(file):\(line) \(message)")
}
func XCTAssertEqual<T: Equatable>(_ lhs: @autoclosure () throws -> T, _ rhs: @autoclosure () throws -> T, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
    do {
        let a = try lhs(), b = try rhs()
        if a != b { XCTFail("\(message) \(String(describing: a).prefix(180)) ≠ \(String(describing: b).prefix(180))", file: file, line: line) }
    } catch { XCTFail("\(error)", file: file, line: line) }
}
func XCTAssertGreaterThan<T: Comparable>(_ lhs: T, _ rhs: T, file: StaticString = #filePath, line: UInt = #line) {
    if lhs <= rhs { XCTFail("Expected \(lhs) > \(rhs)", file: file, line: line) }
}
func XCTAssertTrue(_ expr: @autoclosure () throws -> Bool, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(try expr(), true, why, file: file, line: line)
}
func XCTAssertFalse(_ expr: @autoclosure () throws -> Bool, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(try expr(), false, why, file: file, line: line)
}
func XCTAssertNil<T>(_ value: T?, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(value == nil, why, file: file, line: line)
}
func XCTAssertNotNil<T>(_ value: T?, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(value != nil, why, file: file, line: line)
}
func XCTUnwrap<T>(_ x: T?, _ why: String = "", file: StaticString = #filePath, line: UInt = #line) throws -> T {
    guard let x else { XCTFail("nil \(why)", file: file, line: line); throw CheckError.missingValue }
    return x
}
func XCTAssertThrowsError<T>(_ f: @autoclosure () throws -> T, file: StaticString = #filePath, line: UInt = #line, _ validate: (Error) -> Void = { _ in }) {
    do { _ = try f(); XCTFail("Expected throw", file: file, line: line) } catch { validate(error) }
}
func runTest(_ name: String, _ run: () throws -> Void) {
    casesRun += 1
    let before = failures
    do { try run() } catch { XCTFail("\(name): \(error)") }
    if failures != before { print("in \(name)") }
}
