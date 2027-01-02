/// A place where a file breaks a rule.
struct Violation: Comparable, CustomStringConvertible, Sendable {
    init(rule: String, path: String, line: Int, column: Int, message: String) {
        self.rule = rule
        self.path = path
        self.line = line
        self.column = column
        self.message = message
    }

    static func < (lhs: Violation, rhs: Violation) -> Bool {
        (lhs.path, lhs.line, lhs.column, lhs.rule) < (rhs.path, rhs.line, rhs.column, rhs.rule)
    }

    /// The name of the rule it breaks.
    let rule: String
    let path: String
    let line: Int
    let column: Int
    let message: String

    /// `path:line:column: [Rule] message`, as a compiler writes a diagnostic.
    var description: String {
        "\(self.path):\(self.line):\(self.column): [\(self.rule)] \(self.message)"
    }
}
