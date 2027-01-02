@testable import ConventionsCore
import Testing

@Suite struct TopLevelCodeFirstTests {
    @Test func findsCodeAndAGlobalAfterADeclarationInMain() {
        let source = """
        import Foundation

        let options = parse(CommandLine.arguments)
        run(options)

        func parse(_ arguments: [String]) -> [String] {
            arguments
        }

        let usage = "USAGE"
        print(usage)
        """
        #expect(Check.lines(of: TopLevelCodeFirst(), in: source, path: "Sources/tool/main.swift") == [10, 11])
    }

    @Test func leavesAFileOtherThanMainAlone() {
        let source = "struct A {}\n\nlet shared = A()\n"
        #expect(Check.lines(of: TopLevelCodeFirst(), in: source, path: "Sources/Core/A.swift").isEmpty)
    }
}
