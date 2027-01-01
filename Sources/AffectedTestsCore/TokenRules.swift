import Foundation

/// The words and scalars that `TokenScanner`'s rules read, kept in one place
/// so that a rule grows by adding to a list here, and nothing else changes.
/// Item 27 of TODOs-Archive.md.
///
/// The lists for regex literals follow Swift's own lexer: swift-syntax 602's
/// `isInRegexLiteralPosition()` and `tryScanOperatorAsRegexLiteral` in
/// `Sources/SwiftParser/Lexer/RegexLiteralLexer.swift`, and the keywords of
/// `Sources/SwiftParser/generated/IsLexerClassified.swift`. `RegexLiteralTests`
/// checks them against that lexer, so a list that falls behind it fails there.
enum TokenRules {
    // MARK: Words

    /// True for a scalar that a name or a number is made of.
    static func isNameScalar(_ c: Unicode.Scalar) -> Bool {
        c == "_" || CharacterSet.alphanumerics.contains(c)
    }

    /// The name or number that code ends with, given its scalars from the
    /// last, or "" when it ends in none.
    static func trailingWord(_ reversed: some Sequence<Unicode.Scalar>) -> String {
        let scalars = reversed.prefix(while: Self.isNameScalar).reversed()
        return String(String.UnicodeScalarView(scalars))
    }

    // MARK: Declarations

    /// The keywords that declare a type, or extend one.
    static let typeKeywords: Set<String> = ["struct", "class", "enum", "actor", "extension"]

    /// The keywords that begin a declaration at the top level of a file,
    /// which may declare a helper (row 60).
    static let declarationKeywords: Set<String> = Self.typeKeywords.union([
        "protocol", "func", "var", "let", "typealias", "operator", "precedencegroup", "import",
    ])

    /// The keywords that declare a member of a type by a name, which an
    /// extension's members are reached by (row 91).
    static let memberKeywords: Set<String> = [
        "struct", "class", "enum", "actor", "protocol", "func", "var", "let", "typealias",
    ]

    /// The modifiers that may come between an override and its member's
    /// keyword, as in `override public final func` (row 64).
    static let memberModifiers: Set<String> = Self.methodModifiers.union([
        "required", "convenience", "mutating", "nonmutating", "lazy", "weak", "unowned", "isolated",
    ])

    /// The words after `class` that make it a modifier, or after `actor` a
    /// name's use, rather than a type's declaration (row 64).
    static let typeHeaderStops: Set<String> = Self.declarationKeywords.union(Self.methodModifiers).union([
        "subscript", "init", "deinit", "mutating", "nonmutating", "required", "convenience", "where", "in",
    ])

    /// The punctuation no operator is spelled with: brackets, separators,
    /// and the sigils of attributes, macros, names and literals (row 64).
    static let nonOperatorPunctuation: Set<String> = [
        "(", ")", "{", "}", "[", "]", ",", ":", ";", "@", "#", "`", "\"", "'", "\\", "$",
    ]

    /// The keywords of the types whose methods XCTest runs: a test case is a
    /// class, and an extension may extend one (row 70).
    static let xcTestTypeKeywords: Set<String> = ["class", "extension"]

    /// The modifiers that may come before a method's `func`, which a scanner
    /// reads back over to find `static` or `class`.
    static let methodModifiers: Set<String> = Self.accessModifiers.union([
        "open", "final", "override", "nonisolated", "dynamic", "static", "class",
    ])

    /// The modifiers that make a method the type's own, which XCTest doesn't
    /// run.
    static let typeMethodModifiers: Set<String> = ["static", "class"]

    /// The modifiers that keep a declaration in its file.
    static let privateModifiers: Set<String> = ["private", "fileprivate"]

    /// The keywords whose declaration may inherit from a type, or extend it.
    static let inheritingKeywords: Set<String> = Self.typeKeywords.union(["protocol"])

    /// Keywords before which a list of types never goes back, as the `let`
    /// of `let XCTestCase = 1` and the `where` of `where Self: XCTestCase`.
    static let nonInheritingKeywords: Set<String> = [
        "let", "var", "func", "init", "subscript", "case", "where", "typealias", "return", "in",
    ]

    /// The tokens that a list of types holds besides names, as in
    /// `Base<T>, Testing.Suite & Sendable`.
    static let typeListPunctuation: Set<String> = [".", ",", ":", "<", ">", "&"]

    // MARK: Imports

    /// The kinds of a single-declaration import, as the `struct` of
    /// `import struct Models.User`.
    static let importKinds: Set<String> = ["typealias", "struct", "class", "enum", "protocol", "let", "var", "func", "actor"]

    static let accessModifiers: Set<String> = ["public", "package", "internal", "fileprivate", "private"]

    // MARK: Regex literals

    /// The keywords that Swift's lexer reads as keywords, not names. Any of
    /// them but the `valueKeywords` may come before an expression.
    static let reservedKeywords: Set<String> = [
        "Any", "as", "associatedtype", "break", "case", "catch", "class", "continue", "default", "defer",
        "deinit", "do", "else", "enum", "extension", "fallthrough", "false", "fileprivate", "for", "func",
        "guard", "if", "import", "in", "init", "inout", "internal", "is", "let", "nil", "operator",
        "precedencegroup", "private", "protocol", "public", "repeat", "rethrows", "return", "self", "Self",
        "static", "struct", "subscript", "super", "switch", "throw", "throws", "true", "try", "typealias",
        "var", "where", "while",
    ]

    /// The words that the scanner reads as keywords in some place, which a
    /// name in backticks keeps its backticks as a token for, so that
    /// `` struct `class` `` declares a type named `class` (row 95).
    static let escapedKeywords: Set<String> = Self.reservedKeywords
        .union(Self.declarationKeywords)
        .union(Self.memberModifiers)
        .union(Self.typeHeaderStops)
        .union(Self.nonInheritingKeywords)
        .union(Self.importKinds)

    /// The reserved keywords that are values, after which a `/` divides.
    static let valueKeywords: Set<String> = ["Any", "false", "nil", "self", "Self", "super", "true"]

    /// The keywords after which a `/` free on both sides starts a regex
    /// literal: the reserved keywords that are no values.
    static let keywordsBeforeARegex: Set<String> = Self.reservedKeywords.subtracting(Self.valueKeywords)

    /// The keywords after which a `/` names an operator, as in
    /// `static func /(lhs: Self, rhs: Self) -> Self`, and starts no regex.
    static let keywordsBeforeAnOperator: Set<String> = ["func", "operator"]

    /// The scalars that operators are made of.
    static let operatorScalars: Set<Unicode.Scalar> = ["/", "=", "-", "+", "!", "*", "%", "<", ">", "&", "|", "^", "~", "?"]

    /// The scalars before an operator that leave it unbound on its left, so
    /// that a `/` in it may be a prefix: whitespace, an opening bracket, and
    /// separators.
    static let separatorsBefore: Set<Unicode.Scalar> = [" ", "\t", "\n", "\r", "(", "[", "{", ",", ";", ":"]

    /// The scalars after an operator that leave it unbound on its right:
    /// whitespace, a closing bracket, and separators.
    static let separatorsAfter: Set<Unicode.Scalar> = [" ", "\t", "\n", "\r", ")", "]", "}", ",", ";", ":"]

    /// The scalars that end a token after which no expression starts, so
    /// that a `/` free on both sides divides: a closing bracket, a backtick,
    /// the end of a literal, postfix `!` and `?`, and punctuation that starts
    /// no expression.
    static let scalarsBeforeNoRegex: Set<Unicode.Scalar> = [")", "]", "}", "`", "\"", "'", "!", "?", ".", "@", "\\"]

    /// The scalars that end a token after which a `/` free on both sides may
    /// be an operator passed as a value, as in `reduce(1, /)`, so that a
    /// regex literal there is only possible.
    static let scalarsBeforeAPossibleRegex: Set<Unicode.Scalar> = ["(", "[", ",", ":"]
}
