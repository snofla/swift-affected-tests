import SwiftSyntax

/// One blank line after the imports, two between top-level declarations,
/// one between members, and never more than two in a row. A namespace, an
/// enum without cases, separates the types it holds as the top level does.
struct BlankLines: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        let members = file.nodes(MemberBlockSyntax.self).flatMap { block in
            self.violations(between: Array(block.members), inNamespace: index.isNamespace(block, in: file), in: file)
        }
        return self.topLevelViolations(in: file) + members + self.runViolations(in: file)
    }

    func topLevelViolations(in file: SourceFile) -> [Violation] {
        let items = Array(file.tree.statements)
        return zip(items, items.dropFirst()).compactMap { previous, item in
            let kinds = (TopLevel(previous, inMain: file.isMain), TopLevel(item, inMain: file.isMain))
            let wanted: Int? = switch kinds {
            case (.import, .import), (.code, .code), (.declaration, .code):
                nil
            case (.import, _):
                1
            case (_, .declaration), (_, .import):
                2
            }
            return wanted.flatMap { wanted in
                self.violation(before: item, wanting: wanted, in: file)
            }
        }
    }

    func violation(before item: CodeBlockItemSyntax, wanting wanted: Int, in file: SourceFile) -> Violation? {
        guard item.leadingTrivia.blankLines != wanted else {
            return nil
        }
        let message = wanted == 1 ? "one blank line after the imports" : "two blank lines between top-level declarations"
        return self.violation(in: file, at: item.positionAfterSkippingLeadingTrivia, message)
    }

    /// One blank line between members, or none between members of the same
    /// kind that hold values, such as a type's stored properties or an
    /// enum's cases; two between the types of a namespace.
    func violations(between members: [MemberBlockItemSyntax], inNamespace: Bool, in file: SourceFile) -> [Violation] {
        zip(members, members.dropFirst()).compactMap { previous, member in
            let blankLines = member.leadingTrivia.blankLines
            let close = Self.isCompact(previous.decl) && Self.isCompact(member.decl) && previous.decl.kind == member.decl.kind
            let types = inNamespace && Self.isType(previous.decl) && Self.isType(member.decl)
            let message: String? = if types && blankLines != 2 {
                "two blank lines between the types of a namespace"
            } else if types {
                nil
            } else if blankLines > 1 {
                "one blank line between members"
            } else if blankLines == 0 && !close {
                "a blank line between members"
            } else {
                nil
            }
            return message.map { message in
                self.violation(in: file, at: member.positionAfterSkippingLeadingTrivia, message)
            }
        }
    }

    /// The third blank line of every run of them, outside string literals.
    func runViolations(in file: SourceFile) -> [Violation] {
        let blank = file.numberedLines.map { line in
            !file.literalLines.contains(line.number) && line.text.allSatisfy { $0 == " " }
        }
        return blank.indices.dropFirst(2).filter { index in
            blank[index] && blank[index - 1] && blank[index - 2] && (index == 2 || !blank[index - 3])
        }.map { index in
            self.violation(in: file, line: index + 1, column: 1, "never more than two blank lines")
        }
    }

    /// Whether the member may stand on the line after another of its kind:
    /// a stored property, a protocol's property, a case or a type alias.
    static func isCompact(_ declaration: DeclSyntax) -> Bool {
        let kinds: [SyntaxKind] = [.enumCaseDecl, .typeAliasDecl, .associatedTypeDecl]
        let stored = declaration.as(VariableDeclSyntax.self)?.bindings.allSatisfy { binding in
            binding.isStored || binding.isRequirement
        } ?? false
        return kinds.contains(declaration.kind) || stored
    }

    static func isType(_ declaration: DeclSyntax) -> Bool {
        let kinds: [SyntaxKind] = [.structDecl, .classDecl, .enumDecl, .actorDecl, .protocolDecl]
        return kinds.contains(declaration.kind)
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "Blank lines"
    }
}
