@testable import AffectedTestsCore

/// A scanner of a made-up language, one statement per line, that stands for
/// any scanner but `TokenScanner`: `uses Core` imports `Core`, `suite Name`
/// declares a suite, `test name` a free test and `helper name` a helper.
struct LineScanner: SourceScanning {
    init() {}

    static func parse(_ source: String) -> [[String]] {
        let lines = source.split(separator: "\n")
        return lines.map { line in
            line.split(separator: " ").map(String.init)
        }
    }

    static func imports(in source: [[String]]) -> Set<String> {
        Set(Self.names(after: "uses", in: source))
    }

    static func testDeclarations(in source: [[String]]) -> TestDeclarations {
        let suites = Self.names(after: "suite", in: source)
        let tests = Self.names(after: "test", in: source)
        let helpers = Self.names(after: "helper", in: source)
        return TestDeclarations(
            topLevelTypes: suites,
            freeTestFunctions: tests,
            declaresTests: !suites.isEmpty || !tests.isEmpty,
            declaresHelpers: !helpers.isEmpty
        )
    }

    /// The second word of every line whose first is `keyword`.
    static func names(after keyword: String, in lines: [[String]]) -> [String] {
        lines.compactMap { words in
            words.first == keyword && words.count > 1 ? words[1] : nil
        }
    }
}
