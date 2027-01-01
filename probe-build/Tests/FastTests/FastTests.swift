import Testing
import Fast
@Suite struct FastSuite {
    @Test func a() { #expect(fast() == 1) }
}
