/// No tab anywhere in a file.
struct Tabs: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.numberedLines.filter { line in
            line.text.contains("\t")
        }.map { line in
            self.violation(in: file, line: line.number, column: Self.column(of: line.text), "indent with four spaces, never a tab")
        }
    }

    static func column(of line: String) -> Int {
        line.prefix { character in character != "\t" }.utf8.count + 1
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "Four spaces, no tabs, no trailing whitespace"
    }
}
