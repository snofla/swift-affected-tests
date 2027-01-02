/// `main.swift` starts with its top-level code, after its imports: no code,
/// and no global variable, after the first declaration.
struct TopLevelCodeFirst: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        guard file.isMain else {
            return []
        }
        let items = Array(file.tree.statements)
        let first = items.firstIndex { item in
            TopLevel(item, inMain: true) == .declaration
        }
        return items[(first ?? items.endIndex)...].filter { item in
            TopLevel(item, inMain: true) == .code
        }.map { item in
            self.violation(in: file, at: item.positionAfterSkippingLeadingTrivia, "top-level code comes first, before the declarations it uses")
        }
    }

    var group: RuleGroup {
        .declarations
    }

    var section: String {
        "A file's top-level code comes first"
    }
}
