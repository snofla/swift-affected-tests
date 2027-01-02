@testable import ConventionsCore
import Testing

@Suite struct NestedSwitchTests {
    /// The triggering examples of SwiftLint's `unnest_switches_using_tuple`
    /// (realm/SwiftLint#6081): the violation is at the outer switch.
    @Test func findsSwiftLintsTriggeringExamples() {
        let source = """
        func f() {
            switch a {
            case 1:
                switch b {
                case 1:
                    break
                case 2:
                    break
                }
            case 2:
                switch b {
                case 1:
                    break
                case 2:
                    break
                }
            }
            switch a {
            case 1:
                switch b {
                case 1:
                    break
                case 2:
                    break
                }
            default:
                switch b {
                case 1:
                    break
                case 2:
                    break
                }
            }
        }
        """
        let violations = Check.violations(of: NestedSwitch(), in: source)
        #expect(violations.map(\.line) == [2, 18])
        #expect(violations.first?.message == "switch once, on (a, b), rather than on b in every case")
    }

    /// Its non-triggering examples: a case that declares the name before
    /// the inner switch, an inner switch inside an `if`, and tuples.
    @Test func leavesSwiftLintsNonTriggeringExamples() {
        let source = """
        func f() {
            switch a {
            case 1:
                switch b {
                case 1:
                    break
                case 2:
                    break
                }
            case 2:
                let b = 5
                switch b {
                case 1:
                    break
                case 2:
                    break
                }
            }
            switch a {
            case 1:
                if (d) {
                    switch b {
                    case 1:
                        break
                    case 2:
                        break
                    }
                }
            case 2:
                switch b {
                case 1:
                    break
                case 2:
                    break
                }
            }
            switch (a, b) {
            case (1, 1):
                break
            case (1, 2):
                break
            case (2, 1):
                break
            case (2, 2):
                break
            }
            switch (a, b) {
            case (1, 1):
                break
            case (1, 2):
                break
            case (2, _):
                break
            }
        }
        """
        #expect(Check.lines(of: NestedSwitch(), in: source).isEmpty)
    }

    /// A name the case's pattern binds is a value of the case's own.
    @Test func leavesACaseThatBindsTheNameInItsPattern() {
        let source = """
        func f() {
            switch a {
            case .some(let b):
                switch b {
                case 1:
                    break
                default:
                    break
                }
            case .none:
                switch b {
                case 1:
                    break
                default:
                    break
                }
            }
        }
        """
        #expect(Check.lines(of: NestedSwitch(), in: source).isEmpty)
    }

    /// A member is a value too, as `self.kind`, and other statements may
    /// stand beside the inner switch.
    @Test func findsAMemberBesideOtherStatements() {
        let source = """
        func f() {
            switch self.mode {
            case .fast:
                g()
                switch self.kind {
                case .a:
                    break
                case .b:
                    break
                }
            case .slow:
                switch self.kind {
                case .a:
                    break
                case .b:
                    break
                }
                h()
            }
        }
        """
        let violations = Check.violations(of: NestedSwitch(), in: source)
        #expect(violations.map(\.line) == [2])
        #expect(violations.first?.message == "switch once, on (self.mode, self.kind), rather than on self.kind in every case")
    }

    /// Switches on different values, on an expression that is no name, or
    /// two in one case, don't make one tuple.
    @Test func leavesOtherValuesExpressionsAndTwoSwitchesInACase() {
        let source = """
        func f() {
            switch a {
            case 1:
                switch b {
                default:
                    break
                }
            case 2:
                switch c {
                default:
                    break
                }
            }
            switch a {
            case 1:
                switch g() {
                default:
                    break
                }
            case 2:
                switch g() {
                default:
                    break
                }
            }
            switch a {
            case 1:
                switch b {
                default:
                    break
                }
                switch b {
                default:
                    break
                }
            case 2:
                switch b {
                default:
                    break
                }
            }
        }
        """
        #expect(Check.lines(of: NestedSwitch(), in: source).isEmpty)
    }

    /// Switches that nest again are found at each level.
    @Test func findsEachLevelOfSwitchesThatNestAgain() {
        let source = """
        func f() {
            switch a {
            case 1:
                switch b {
                case 1:
                    switch c {
                    default:
                        break
                    }
                default:
                    switch c {
                    default:
                        break
                    }
                }
            default:
                switch b {
                default:
                    break
                }
            }
        }
        """
        #expect(Check.lines(of: NestedSwitch(), in: source) == [2, 4])
    }
}
