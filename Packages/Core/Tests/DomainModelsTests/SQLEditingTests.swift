import XCTest
@testable import DomainModels

final class SQLEditingTests: XCTestCase {
    private func kinds(_ text: String) -> [SQLTokenKind] { SQLEditing.tokens(in: text).map(\.kind) }

    func testTokensCoverKeywordsStringsNumbersAndComments() {
        XCTAssertEqual(kinds("select 1 -- note"), [.keyword, .number, .comment])
        XCTAssertEqual(kinds("name = 'it''s'"), [.plain, .string])
        XCTAssertEqual(kinds("\"my col\" /* x */"), [.identifier, .comment])
        XCTAssertEqual(kinds("COUNT(*)"), [.keyword])
    }

    func testStatementsSplitOnSemicolonsOutsideStringsAndComments() {
        let sql = "SELECT 'a;b' FROM t; -- keep; this\nSELECT 2;\n\n  SELECT 3"
        XCTAssertEqual(SQLEditing.statements(in: sql).map(\.text), ["SELECT 'a;b' FROM t", "-- keep; this\nSELECT 2", "SELECT 3"])
    }

    func testSelectionWinsOverTheCaret() {
        let sql = "SELECT 1;\nSELECT 2;"
        XCTAssertEqual(SQLEditing.target(in: sql, selectionLocation: 10, selectionLength: 9), .statement("SELECT 2"))
        XCTAssertEqual(SQLEditing.target(in: sql, selectionLocation: 0, selectionLength: 19), .several)
        XCTAssertEqual(SQLEditing.target(in: sql, selectionLocation: 0, selectionLength: 1), .statement("S"))
    }

    func testWithoutASelectionTheStatementAtTheCursorRuns() {
        let sql = "SELECT 1;\nSELECT 2;\nSELECT 3"
        XCTAssertEqual(SQLEditing.target(in: sql, selectionLocation: 3, selectionLength: 0), .statement("SELECT 1"))
        XCTAssertEqual(SQLEditing.target(in: sql, selectionLocation: 14, selectionLength: 0), .statement("SELECT 2"))
        XCTAssertEqual(SQLEditing.target(in: sql, selectionLocation: sql.utf16.count, selectionLength: 0), .statement("SELECT 3"))
    }

    func testCursorInTheGapAfterASemicolonUsesThePreviousStatement() {
        let sql = "SELECT 1;   \n"
        XCTAssertEqual(SQLEditing.target(in: sql, selectionLocation: 12, selectionLength: 0), .statement("SELECT 1"))
    }

    func testEmptyOrBlankTextHasNothingToRun() {
        XCTAssertEqual(SQLEditing.target(in: "", selectionLocation: 0, selectionLength: 0), .nothing)
        XCTAssertEqual(SQLEditing.target(in: "  \n ;; ", selectionLocation: 2, selectionLength: 0), .nothing)
        XCTAssertEqual(SQLEditing.target(in: "SELECT 1", selectionLocation: 0, selectionLength: 0), .statement("SELECT 1"))
    }

    func testUnicodeOffsetsAreInUTF16Units() {
        let sql = "SELECT '😀';\nSELECT 2"
        let second = (sql as NSString).range(of: "SELECT 2")
        XCTAssertEqual(SQLEditing.target(in: sql, selectionLocation: second.location + 2, selectionLength: 0), .statement("SELECT 2"))
    }

    func testErrorsDoNotMentionTheCommandLine() {
        XCTAssertEqual(SQLiteQuery.cleanError("Parse error in 5th command line argument: no such table: users"), "no such table: users")
        XCTAssertEqual(SQLiteQuery.cleanError("Parse error near line 1: near \"FORM\": syntax error"), "near \"FORM\": syntax error")
        XCTAssertEqual(SQLiteQuery.cleanError("Error: in prepare, no such column: x"), "no such column: x")
        XCTAssertEqual(SQLiteQuery.cleanError("database is locked"), "database is locked")
        XCTAssertEqual(SQLiteQuery.cleanError("Parse error in 2nd command line argument: "), "Parse error in 2nd command line argument:")
    }
}
