@testable import ConventionsCore
import SwiftSyntax
import Testing

@Suite struct ScopeTests {
    @Test(arguments: [
        ("func f() {\n    guard a else {\n        return\n    }\n}\n", Scope.function),
        ("var x: Int {\n    guard a else {\n        return 0\n    }\n    return 1\n}\n", Scope.function),
        ("let f = {\n    guard a else {\n        return\n    }\n}\n", Scope.closure),
        ("for x in xs {\n    guard a else {\n        continue\n    }\n}\n", Scope.loop),
        ("if b {\n    guard a else {\n        return\n    }\n}\n", Scope.conditional("an if")),
        ("guard b else {\n    guard a else {\n        return\n    }\n    return\n}\n", Scope.conditional("another guard's else")),
        ("switch b {\ncase 1:\n    guard a else {\n        return\n    }\ndefault:\n    break\n}\n", Scope.conditional("a case")),
    ])
    func findsTheNearestScopeAroundAGuard(source: String, scope: Scope) {
        let file = SourceFile(path: "File.swift", text: source)
        let guards = file.nodes(GuardStmtSyntax.self)
        #expect(guards.last.map { guardStatement in Scope(around: guardStatement) } == scope)
    }
}
