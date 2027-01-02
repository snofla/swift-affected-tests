/// An opening brace ends the line that opens its block.
struct LoneBrace: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.numberedLines.filter { line in
            !file.literalLines.contains(line.number) && line.text.split(separator: " ") == ["{"]
        }.map { line in
            self.violation(in: file, line: line.number, column: line.text.count - line.text.drop { $0 == " " }.count + 1, "an opening brace ends the line that opens its block")
        }
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "Four spaces, no tabs, no trailing whitespace"
    }
}
