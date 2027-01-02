/// A line is indented by a multiple of four spaces, which is how a
/// continuation aligned under a parenthesis shows. The text of a multi-line
/// string literal and of a block comment is left alone.
struct Indentation: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.numberedLines.filter { line in
            let spaces = Self.spaces(of: line.text)
            return !file.literalLines.contains(line.number) && spaces < line.text.count && !spaces.isMultiple(of: 4)
        }.map { line in
            self.violation(in: file, line: line.number, column: 1, "indent by four spaces a level, never aligned under the line above")
        }
    }

    static func spaces(of line: String) -> Int {
        line.prefix { character in character == " " }.count
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "A list that breaks puts one item on each line"
    }
}
