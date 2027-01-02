import Foundation

/// Checks files against rules, and keeps the findings an allowance doesn't
/// allow.
///
/// An allowance is a comment on the line of a finding, or on the line above
/// it, that names its rule and says why the code breaks it:
///
///     // conventions: allow ForceUnwrap: the pattern is a literal that compiles.
///
/// An allowance that names no rule, says no reason or allows nothing is a
/// finding itself.
struct Checker {
    init(rules: [any Rule] = Rules.all) {
        self.rules = rules
    }

    func findings(in files: [SourceFile]) -> [Finding] {
        let index = Index(files: files)
        return files.flatMap { file in
            self.findings(in: file, index: index)
        }.sorted()
    }

    func findings(in file: SourceFile, index: Index) -> [Finding] {
        let found = self.rules.flatMap { rule in
            rule.findings(in: file, index: index)
        }
        let allowances = file.comments.compactMap { comment in
            Allowance(comment, in: file)
        }
        let kept = found.filter { finding in
            !allowances.contains { allowance in allowance.allows(finding) }
        }
        let names = Set(self.rules.map(\.name))
        let unexplained = allowances.compactMap { allowance in
            allowance.problem(among: found, names: names)
        }
        return kept + unexplained
    }

    let rules: [any Rule]
}


/// A comment that allows a rule's finding where it stands.
struct Allowance {
    init?(_ comment: SourceFile.Comment, in file: SourceFile) {
        guard !comment.isBlock, comment.text.hasPrefix(Self.prefix) else {
            return nil
        }
        let text = comment.text.dropFirst(Self.prefix.count)
        let parts = text.split(separator: ":", maxSplits: 1)
        let location = file.location(of: comment.position)
        self.rule = parts.first.map(String.init) ?? ""
        self.reason = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        self.path = file.path
        self.line = location.line
        self.column = location.column
    }

    /// Whether the allowance allows the finding: it names its rule, says
    /// why, and stands on its line or the line above.
    func allows(_ finding: Finding) -> Bool {
        let near = finding.line == self.line || finding.line == self.line + 1
        return finding.rule == self.rule && !self.reason.isEmpty && near
    }

    /// The finding the allowance is itself, or nil when it names a rule,
    /// says why and allows a finding.
    func problem(among findings: [Finding], names: Set<String>) -> Finding? {
        let message: String? = if !names.contains(self.rule) {
            "an allowance names a rule: \"\(self.rule)\" is none"
        } else if self.reason.isEmpty {
            "an allowance says why the code breaks the rule"
        } else if !findings.contains(where: self.allows(_:)) {
            "the allowance allows nothing: remove it"
        } else {
            nil
        }
        return message.map { message in
            Finding(rule: Self.ruleName, path: self.path, line: self.line, column: self.column, message: message)
        }
    }

    static let prefix = "// conventions: allow "
    /// The name of the findings about allowances.
    static let ruleName = "Allowance"

    let rule: String
    let reason: String
    let path: String
    let line: Int
    let column: Int
}
