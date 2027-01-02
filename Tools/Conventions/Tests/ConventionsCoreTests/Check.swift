@testable import ConventionsCore

/// Runs one rule over a source, as the only file checked.
enum Check {
    /// The lines the rule finds something on.
    static func lines(of rule: some Rule, in source: String, path: String = "File.swift") -> [Int] {
        Self.violations(of: rule, in: source, path: path).map(\.line)
    }

    static func violations(of rule: some Rule, in source: String, path: String = "File.swift") -> [Violation] {
        let file = SourceFile(path: path, text: source)
        return rule.violations(in: file, index: Index(files: [file])).sorted()
    }
}
