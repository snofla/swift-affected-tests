/// A line ends with its last character.
struct TrailingWhitespace: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.numberedLines.filter { line in
            line.text.last == " " || line.text.last == "\t"
        }.map { line in
            let kept = line.text.reversed().drop { character in character == " " || character == "\t" }
            return self.violation(in: file, line: line.number, column: kept.count + 1, "end a line with its last character, never a space or a tab")
        }
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "Four spaces, no tabs, no trailing whitespace"
    }
}
