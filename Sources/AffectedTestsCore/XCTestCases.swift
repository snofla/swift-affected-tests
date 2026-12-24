/// The classes that a package names as XCTest test cases, in the
/// `xcTestCases` of `.affected-tests.json`, and the rule that every scanner
/// decides with whether a class or an extension is a test case (row 71).
///
/// XCTest runs a `func test…()` only in a subclass of `XCTestCase`, but a
/// file shows only the first type a class inherits, and not what an
/// extension extends. So a class is a test case when it inherits from
/// `XCTestCase`, from a test case in the same file, or from a class whose
/// name a pattern matches, or when its own name matches one; an extension
/// when it extends a test case in the same file, or a type whose name a
/// pattern matches. Any other class's or extension's `test…()` is a
/// helper's: a change to it runs its whole target, which misses no test.
public struct XCTestCases: Equatable, Sendable {
    /// - Parameter patterns: class names, where `*` matches any characters
    ///   and `?` one, as in `BaseTestCase` and `*Tests`.
    public init(_ patterns: [String] = []) {
        self.patterns = patterns
    }

    /// No names: only `XCTestCase`, and the test cases of the same file.
    public static let none = XCTestCases()

    /// The patterns, as the map gives them.
    public let patterns: [String]

    /// The first pattern that matches `name`, or nil.
    public func pattern(matching name: String) -> String? {
        self.patterns.first { pattern in
            PathPattern.matches(name: name, ArraySlice(pattern))
        }
    }

    /// The test cases among a file's classes, each by its name with the
    /// first type it inherits: following, within the file, a class's
    /// superclass to a test case.
    public func testCases(among classes: [String: String]) -> Set<String> {
        self.testCases(among: classes, given: [])
    }

    /// `found` and the classes that are test cases given them, until no
    /// more are.
    func testCases(among classes: [String: String], given found: Set<String>) -> Set<String> {
        let more = classes.filter { name, superclass in
            !found.contains(name) && self.isTestCase(named: name, inheriting: superclass, given: found)
        }
        guard !more.isEmpty else {
            return found
        }
        return self.testCases(among: classes, given: found.union(more.keys))
    }

    /// True when a class named `name`, which inherits `superclass` first,
    /// is a test case, given `testCases`, those of its file.
    public func isTestCase(named name: String, inheriting superclass: String, given testCases: Set<String>) -> Bool {
        let inherited = superclass == "XCTestCase" || testCases.contains(superclass)
        return inherited || self.pattern(matching: superclass) != nil || self.pattern(matching: name) != nil
    }

    /// True when an extension of `name` is one of a test case, given
    /// `testCases`, those of its file. `extension XCTestCase` is none: its
    /// members are helpers that every test case may call.
    public func isTestCase(extending name: String, given testCases: Set<String>) -> Bool {
        guard name != "XCTestCase" else {
            return false
        }
        return testCases.contains(name) || self.pattern(matching: name) != nil
    }
}


/// A top-level class that inherits a type, or a top-level extension, of a
/// file, as XCTest may run its methods: what `XCTestCases` decided about it
/// (row 71). Its `test…()` methods run as tests only when it is a test case.
public struct XCTestType: Equatable, Sendable {
    public init(name: String, superclass: String?, testMethods: Int, isTestCase: Bool) {
        self.name = name
        self.superclass = superclass
        self.testMethods = testMethods
        self.isTestCase = isTestCase
    }

    /// The type's name; for `extension A.B`, `A`.
    public let name: String
    /// The first type the class inherits; nil when the file only extends it.
    public let superclass: String?
    /// Its methods that XCTest runs in a test case: `test…()`, with no
    /// parameters, neither `static` nor `class`, in its declaration and its
    /// extensions in the file.
    public let testMethods: Int
    /// True when it is a test case, as `XCTestCases` decides.
    public let isTestCase: Bool
}
