import Testing
import XCTest

@Test func `default`() {}
@Test func `needless`() {}
@Test func `café`() {}
@Test func `1st`() {}
@Suite struct `Type` {
    @Test func `init`() {}
}
struct `Plainly` {
    @Test func inside() {}
}
extension `Output checks` {
    @Test func `in extension`() {}
}
final class LegacyCases: XCTestCase {
    func testSpaced() {}
    func testRegular() {}
}
