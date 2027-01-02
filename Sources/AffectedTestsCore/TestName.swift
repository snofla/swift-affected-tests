import Foundation

/// How a name is spelled in the facts the scanners give and in a test's ID
/// (row 34). As `swift test list` prints it, a raw identifier, such as
/// `` `adds two numbers` ``, keeps its backticks, and a name that needs none
/// loses them: `` `default` `` is `default`, `` `café` `` is `café`.
public enum TestName: Sendable {
    /// `name`, the text between any backticks, as a type's name is spelled:
    /// with backticks only when it isn't an identifier.
    public static func spelled(_ name: String) -> String {
        Self.isPlain(name) ? name : "`\(name)`"
    }

    /// `name` as a function's name is spelled in a test's ID: also with
    /// backticks for the names that mean something else after a dot.
    public static func spelledAsMember(_ name: String) -> String {
        Self.specialMembers.contains(name) ? "`\(name)`" : Self.spelled(name)
    }

    /// Whether `name` is an identifier without backticks: a letter or `_`,
    /// then letters, digits and `_`, but not `_` alone, the wildcard.
    public static func isPlain(_ name: String) -> Bool {
        guard let first = name.unicodeScalars.first,
              first == "_" || CharacterSet.letters.contains(first), name != "_"
        else {
            return false
        }
        return name.unicodeScalars.allSatisfy { scalar in
            scalar == "_" || CharacterSet.alphanumerics.contains(scalar)
        }
    }

    /// The parts of a test's name between `separator`s, skipping those
    /// inside backticks: `` Suite/`a/b`() `` is `Suite` and `` `a/b`() ``.
    public static func components(of name: String, separatedBy separator: Character) -> [String] {
        var parts: [String] = [""]
        var quoted = false
        for character in name {
            if character == "`" {
                quoted.toggle()
            }
            if character == separator && !quoted {
                parts.append("")
            } else {
                parts[parts.count - 1].append(character)
            }
        }
        return parts
    }

    /// A test function's name without its parameters, skipping parentheses
    /// inside backticks: `freeAdd` for `freeAdd()`, `` `f(x)` `` for
    /// `` `f(x)`(value:) ``.
    public static func baseName(of call: String) -> String {
        Self.components(of: call, separatedBy: "(")[0]
    }

    /// The names that mean something else after a dot, which a test
    /// function's name keeps the backticks of: `` CoreTests.Suite/`init`() ``.
    /// A type's name doesn't: `CoreTests.init/check()`. `_` keeps them
    /// wherever it is a name, since alone it is the wildcard.
    static let specialMembers: Set<String> = ["init", "self", "Self"]
}
