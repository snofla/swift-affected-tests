import Testing
import XCTest
@testable import Core

@Test func `adds two numbers`() { #expect(one() == 1) }
@Test func `adds two numbers twice`() { #expect(one() == 1) }
@Test func plain() {}

@Suite struct `Output checks` {
    @Test func `hard case`() {}
    @Test func `hard case two`() {}
    @Test(arguments: [1]) func `with label`(value: Int) {}
    @Suite struct `Inner suite` {
        @Test func `deep one`() {}
    }
}

struct Named {
    @Test func `a/b`() {}
    @Test func `dots.in.name`() {}
}

final class LegacyTests: XCTestCase {
    func testPlain() {}
}
