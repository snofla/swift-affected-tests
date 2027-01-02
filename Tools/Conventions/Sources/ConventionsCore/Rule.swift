import SwiftSyntax

/// A rule of CONVENTIONS.md that the checker checks.
///
/// A rule is a type of its own, in the folder of its group, and `Rules.all`
/// lists it. README.md says how to add one.
protocol Rule: Sendable {
    /// Where the file breaks the rule. `index` holds what the other files
    /// declare, for a rule about a type whose extensions are elsewhere.
    func violations(in file: SourceFile, index: Index) -> [Violation]

    /// The group `--list` puts the rule in.
    var group: RuleGroup { get }
    /// The heading of the section of CONVENTIONS.md that the rule checks.
    var section: String { get }
}


extension Rule {
    /// The violation at a place in the file.
    func violation(in file: SourceFile, at position: AbsolutePosition, _ message: String) -> Violation {
        let location = file.location(of: position)
        return self.violation(in: file, line: location.line, column: location.column, message)
    }

    /// The violation at a line and column of the file, both counted from 1.
    func violation(in file: SourceFile, line: Int, column: Int, _ message: String) -> Violation {
        Violation(rule: self.name, path: file.path, line: line, column: column, message: message)
    }

    /// The rule's name, as a violation and an allowance write it: the name of
    /// its type.
    var name: String {
        String(describing: Self.self)
    }
}


/// The groups of rules, in the order of CONVENTIONS.md.
enum RuleGroup: String, CaseIterable, Sendable {
    case layout = "Layout"
    case declarations = "Declarations"
    case optionals = "Optionals"
    case guardsAndCases = "Guards and cases"
    case qualification = "Qualification"
}
