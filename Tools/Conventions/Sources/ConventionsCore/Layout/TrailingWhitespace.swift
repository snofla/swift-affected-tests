/// A line ends with its last character.
struct TrailingWhitespace: Rule {
    func findings(in file: SourceFile, index: Index) -> [Finding] {
        file.numberedLines.filter { line in
            line.text.last == " " || line.text.last == "\t"
        }.map { line in
            let kept = line.text.reversed().drop { character in character == " " || character == "\t" }
            return self.finding(in: file, line: line.number, column: kept.count + 1, "a line ends with its last character")
        }
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "Four spaces, no tabs, no trailing whitespace"
    }
}
