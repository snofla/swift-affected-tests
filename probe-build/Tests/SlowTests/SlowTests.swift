import Testing
import Slow
@Suite struct SlowSuite {
    @Test func b() { #expect(slow0_0(1) > 0) }
}
