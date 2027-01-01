import Foundation

/// How long each test took in a recorded run, as `swift test --xunit-output`
/// writes it (row 84): Swift Testing in `<name>-swift-testing.xml`, and
/// XCTest in `<name>.xml`, which on Linux only a `--parallel` run writes.
/// Each `<testcase>` names its test by a `classname`, the module and the
/// type the test is in (`CoreTests.AddTests`, `CoreTests.AddTests.Nested`),
/// or the module alone for a free test, and a `name`, with its `time` in
/// seconds. A parameterized test has one entry for all its arguments.
///
/// A parallel run's times include the time a test waited for others, so
/// their sum exceeds the run's; a run with `--no-parallel` gives times that
/// add up to it.
public struct TestTimings: Equatable, Sendable {
    /// One test's time.
    public struct Case: Equatable, Sendable {
        public init(classname: String, name: String, seconds: Double) {
            self.classname = classname
            self.name = name
            self.seconds = seconds
        }

        public let classname: String
        public let name: String
        public let seconds: Double

        /// The module the test is in: the classname's first component.
        public var module: String {
            String(self.classname.prefix { $0 != "." })
        }

        /// The top-level type the test is in, or nil for a free test.
        public var topLevelType: String? {
            let components = TestName.components(of: self.classname, separatedBy: ".")
            return components.count > 1 ? components[1] : nil
        }

        /// The test's name within its module, as `swift test list` names
        /// it: the classname's components after the module, then the name,
        /// `OutputTests/Inner/deep()` for `CoreTests.OutputTests.Inner` and
        /// `deep()` (row 66). A component in backticks is one, dots and all
        /// (row 34).
        public var testName: String {
            let components = TestName.components(of: self.classname, separatedBy: ".").dropFirst()
            return (components + [self.name]).joined(separator: "/")
        }

        /// The name of the function, without its parameters: `freeAdd` for
        /// `freeAdd()`, as `TestName.baseName(of:)` gives it.
        public var function: String {
            TestName.baseName(of: self.name)
        }
    }

    public init(cases: [Case]) {
        self.cases = cases
    }

    /// The `<testcase>` elements of `xUnit`, a file `swift test
    /// --xunit-output` writes. Throws when it holds none with a classname,
    /// a name and a time, which a file of another kind doesn't.
    public init(xUnit: String) throws {
        let elements = xUnit.components(separatedBy: "<testcase").dropFirst()
        let cases = elements.compactMap { element -> Case? in
            let tag = element.prefix { $0 != ">" }
            let attributes = Self.attributes(of: String(tag))
            guard let classname = attributes["classname"], let name = attributes["name"],
                let time = attributes["time"], let seconds = Double(time), seconds >= 0
            else {
                return nil
            }
            return Case(classname: classname, name: name, seconds: seconds)
        }
        guard !cases.isEmpty else {
            throw TestTimingsError()
        }
        self.cases = cases
    }

    public let cases: [Case]

    /// The timings of both, as one.
    public func adding(_ other: TestTimings) -> TestTimings {
        TestTimings(cases: self.cases + other.cases)
    }

    /// The attributes of a tag, `name="value"` or `name='value'`, with the
    /// five entities of XML unescaped.
    static func attributes(of tag: String) -> [String: String] {
        var attributes: [String: String] = [:]
        var rest = Substring(tag)
        while let equals = rest.firstIndex(of: "=") {
            let name = rest[..<equals].split(whereSeparator: \.isWhitespace).last.map(String.init)
            let afterEquals = rest[rest.index(after: equals)...].drop { $0.isWhitespace }
            guard let quote = afterEquals.first, quote == "\"" || quote == "'" else {
                break
            }
            let valueStart = afterEquals.index(after: afterEquals.startIndex)
            guard let valueEnd = afterEquals[valueStart...].firstIndex(of: quote) else {
                break
            }
            // A value with no name before its `=` is skipped.
            if let name {
                attributes[name] = Self.unescaped(String(afterEquals[valueStart..<valueEnd]))
            }
            rest = afterEquals[afterEquals.index(after: valueEnd)...]
        }
        return attributes
    }

    /// `text` with XML's five entities replaced by their characters; `&amp;`
    /// last, so that `&amp;lt;` stays `&lt;`.
    static func unescaped(_ text: String) -> String {
        let entities = [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&amp;", "&")]
        return entities.reduce(text) { text, entity in
            text.replacingOccurrences(of: entity.0, with: entity.1)
        }
    }
}


/// A file given as timings that holds no test's time.
public struct TestTimingsError: Error, Equatable, Sendable {
    public init() {}
}
