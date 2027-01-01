import AffectedTestsCore
import Testing

/// The Swift Testing tags of a file's suites and tests (row 38), for each
/// scanner.
@Suite struct TagsTests {
    @Test(arguments: Scanner.allCases)
    func eachTaggedSuiteAndTestHasItsTags(scanner: Scanner) {
        let facts = scanner.scan("""
            import Testing
            @Suite(.serialized, .tags(.smoke, Tag.critical)) struct OutputTests {
                @Test(.tags(.readsFiles)) func golden() {}
                @Test func plain() {}
                @Test("Sized", .tags(.smoke), arguments: [1, 2]) func sized(value: Int) {}
                @Suite(.tags(Tag.Area.parsing)) struct Inner {
                    @Test func deep() {}
                }
            }
            extension OutputTests.Inner {
                @Test(.tags(.smoke, .smoke)) func extended() {}
            }
            @Test(.tags(.critical)) func freeCheck() {}
            @Test(.disabled()) func untagged() {}
            """)
        #expect(facts.tags == [
            "OutputTests": ["smoke", "critical"],
            "OutputTests/golden()": ["readsFiles"],
            "OutputTests/sized(value:)": ["smoke"],
            "OutputTests/Inner": ["Area.parsing"],
            "OutputTests/Inner/extended()": ["smoke"],
            "freeCheck()": ["critical"],
        ])
    }

    /// A tag that is no path of names, as a variable's value or a call, is
    /// left out.
    @Test(arguments: Scanner.allCases)
    func aTagThatIsNoNameIsLeftOut(scanner: Scanner) {
        let facts = scanner.scan("""
            import Testing
            @Suite(.tags(chosen, .make(), .smoke)) struct Chosen {
                @Test(.tags()) func empty() {}
            }
            """)
        #expect(facts.tags == ["Chosen": ["smoke"]])
    }

    /// In code that doesn't compile, an attribute that doesn't close at the
    /// file's end tags nothing, and one that a function follows tags it,
    /// in both scanners.
    @Test(arguments: Scanner.allCases)
    func anAttributeThatDoesNotCloseIsReadAsFarAsItGoes(scanner: Scanner) {
        #expect(scanner.scan("import Testing\n@Test(.tags(.smoke").tags.isEmpty)
        #expect(scanner.scan("import Testing\n@Test(.tags(.smoke) func a() {}").tags == ["a()": ["smoke"]])
    }

    /// `Tag` is left out only at the start of a path: `.Tag` names a tag
    /// named `Tag` nested in nothing.
    @Test(arguments: Scanner.allCases)
    func onlyALeadingTagIsLeftOut(scanner: Scanner) {
        let facts = scanner.scan("""
            import Testing
            @Test(.tags(.Tag)) func named() {}
            @Test(.tags(Tag.Kind.Tag)) func nested() {}
            """)
        #expect(facts.tags == ["named()": ["Tag"], "nested()": ["Kind.Tag"]])
    }
}
