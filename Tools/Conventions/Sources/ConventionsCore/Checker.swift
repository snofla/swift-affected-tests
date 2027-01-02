import Foundation

/// Checks files against rules, and keeps the violations an allowance doesn't
/// allow.
///
/// An allowance is a comment on the line of a violation, or on the line above
/// it, that names its rule and, after ` -- `, says why the code breaks it:
///
///     // conventions:disable ForceUnwrap -- the pattern is a literal that compiles.
///
/// It reads as SwiftLint's `swiftlint:disable`, but it covers only its own
/// line and the next, never the rest of the file. An allowance that names no rule, says no reason or allows nothing is a
/// violation itself.
struct Checker {
    init(rules: [any Rule] = Rules.all) {
        self.rules = rules
    }

    func violations(in files: [SourceFile]) -> [Violation] {
        self.violations(in: files, checking: files)
    }

    /// The violations in the files checked, with an index of every file:
    /// what the other files declare still counts for the checked ones.
    func violations(in files: [SourceFile], checking checked: [SourceFile]) -> [Violation] {
        let index = Index(files: files)
        return checked.flatMap { file in
            self.violations(in: file, index: index)
        }.sorted()
    }

    func violations(in file: SourceFile, index: Index) -> [Violation] {
        let found = self.rules.flatMap { rule in
            rule.violations(in: file, index: index)
        }
        let allowances = file.comments.compactMap { comment in
            Allowance(comment, in: file)
        }
        let kept = found.filter { violation in
            !allowances.contains { allowance in allowance.allows(violation) }
        }
        let names = Set(self.rules.map(\.name))
        let unexplained = allowances.compactMap { allowance in
            allowance.problem(among: found, names: names)
        }
        return kept + unexplained
    }

    let rules: [any Rule]
}


/// A comment that allows a rule's violation where it stands.
struct Allowance {
    init?(_ comment: SourceFile.Comment, in file: SourceFile) {
        guard !comment.isBlock, comment.text.hasPrefix(Self.prefix) else {
            return nil
        }
        let text = comment.text.dropFirst(Self.prefix.count)
        let separator = text.range(of: Self.separator)
        let location = file.location(of: comment.position)
        self.rule = text[..<(separator?.lowerBound ?? text.endIndex)].trimmingCharacters(in: .whitespaces)
        self.reason = text[(separator?.upperBound ?? text.endIndex)...].trimmingCharacters(in: .whitespaces)
        self.path = file.path
        self.line = location.line
        self.column = location.column
    }

    /// Whether the allowance allows the violation: it names its rule, says
    /// why, and stands on its line or the line above.
    func allows(_ violation: Violation) -> Bool {
        let near = violation.line == self.line || violation.line == self.line + 1
        return violation.rule == self.rule && !self.reason.isEmpty && near
    }

    /// The violation the allowance is itself, or nil when it names a rule,
    /// says why and allows a violation.
    func problem(among violations: [Violation], names: Set<String>) -> Violation? {
        let message: String? = if !names.contains(self.rule) {
            "an allowance names a rule: \"\(self.rule)\" is none"
        } else if self.reason.isEmpty {
            "an allowance says why the code breaks the rule"
        } else if !violations.contains(where: self.allows(_:)) {
            "the allowance allows nothing: remove it"
        } else {
            nil
        }
        return message.map { message in
            Violation(rule: Self.ruleName, path: self.path, line: self.line, column: self.column, message: message)
        }
    }

    static let prefix = "// conventions:disable "
    /// What stands between the rule and the reason.
    static let separator = " -- "
    /// The name of the violations about allowances.
    static let ruleName = "Allowance"

    let rule: String
    let reason: String
    let path: String
    let line: Int
    let column: Int
}
