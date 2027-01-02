import SwiftSyntax

/// A rule of CONVENTIONS.md that the checker checks.
///
/// A rule is a type of its own, in the folder of its group, and `Rules.all`
/// lists it. README.md says how to add one.
protocol Rule: Sendable {
    /// Where the file breaks the rule. `index` holds what the other files
    /// declare, for a rule about a type whose extensions are elsewhere.
    func findings(in file: SourceFile, index: Index) -> [Finding]

    /// The group `--list` puts the rule in.
    var group: RuleGroup { get }
    /// The heading of the section of CONVENTIONS.md that the rule checks.
    var section: String { get }
}


extension Rule {
    /// The finding at a place in the file.
    func finding(in file: SourceFile, at position: AbsolutePosition, _ message: String) -> Finding {
        let location = file.location(of: position)
        return self.finding(in: file, line: location.line, column: location.column, message)
    }

    /// The finding at a line and column of the file, both counted from 1.
    func finding(in file: SourceFile, line: Int, column: Int, _ message: String) -> Finding {
        Finding(rule: self.name, path: file.path, line: line, column: column, message: message)
    }

    /// The rule's name, as a finding and an allowance write it: the name of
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
