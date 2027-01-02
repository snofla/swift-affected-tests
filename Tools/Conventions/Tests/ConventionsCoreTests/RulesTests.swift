@testable import ConventionsCore
import Foundation
import Testing

@Suite struct RulesTests {
    @Test func namesEveryRuleOnce() {
        let names = Rules.all.map(\.name)
        #expect(Set(names).count == names.count)
        #expect(!names.contains(Allowance.ruleName))
    }

    @Test func listsTheRulesOfEachGroupTogetherInTheOrderOfTheGroups() {
        let groups = Rules.all.map(\.group)
        let order = RuleGroup.allCases
        #expect(groups == groups.sorted { left, right in order.firstIndex(of: left) ?? 0 < order.firstIndex(of: right) ?? 0 })
        #expect(Set(groups) == Set(order))
    }

    /// A rule names the section of CONVENTIONS.md it checks, which the
    /// document must have, so that renaming a section shows here.
    @Test func namesASectionOfConventionsThatExists() throws {
        let conventions = try String(contentsOfFile: Self.conventions, encoding: .utf8)
        let headings = Set(conventions.split(separator: "\n").filter { line in line.hasPrefix("### ") }.map { line in String(line.dropFirst(4)) })
        let missing = Rules.all.filter { rule in !headings.contains(rule.section) }.map(\.name)
        #expect(missing.isEmpty)
    }

    /// CONVENTIONS.md, at the root of the repository the package is in.
    static let conventions = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("CONVENTIONS.md")
        .path
}
