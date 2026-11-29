import XCTest
@testable import WorkspaceFeature

final class ByteTextTests: XCTestCase {
    func testZeroIsADigitNotAWord() {
        XCTAssertTrue(ByteText.string(0).contains("0"))
    }

    func testSizesStayReadable() {
        XCTAssertTrue(ByteText.string(936).contains("936"))
        XCTAssertTrue(ByteText.string(5_000).contains("5"))
        XCTAssertTrue(ByteText.string(2_500_000).contains("2"))
    }
}
