@testable import ConventionsCore
import Testing

@Suite struct StructuredConcurrencyTests {
    @Test func findsUnstructuredTasksQueuesAndAssertedSafety() {
        let source = """
        @preconcurrency import Dispatch
        final class C: @unchecked Sendable {
            nonisolated(unsafe) static let shared = 1
            func f() {
                Task { await g() }
                Task.detached { await g() }
                DispatchQueue.main.async {}
            }
        }
        """
        #expect(Check.lines(of: StructuredConcurrency(), in: source) == [1, 2, 3, 5, 6, 7])
    }

    @Test func leavesStructuredConcurrencyAndStringsAlone() {
        let source = """
        func f() async {
            async let a = g()
            let text = "Task { } and DispatchQueue"
            await withTaskGroup(of: Void.self) { group in }
        }
        """
        #expect(Check.lines(of: StructuredConcurrency(), in: source).isEmpty)
    }
}
