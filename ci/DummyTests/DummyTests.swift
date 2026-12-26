import XCTest
@testable import Dummy

final class DummyTests: XCTestCase {
    func testOK() {
        XCTAssertTrue(dummyOK())
    }
}
