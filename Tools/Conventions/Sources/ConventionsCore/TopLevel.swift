import SwiftSyntax

/// What a file's top-level item is, as the rules about top-level code and
/// blank lines see it.
enum TopLevel: Equatable {
    case `import`
    /// A statement, or in `main.swift` a variable, which is the program's.
    case code
    case declaration

    init(_ item: CodeBlockItemSyntax, inMain: Bool) {
        self = switch item.item {
        case .decl(let declaration) where Self.isImport(declaration):
            .import
        case .decl(let declaration) where inMain && declaration.is(VariableDeclSyntax.self):
            .code
        case .decl:
            .declaration
        case .stmt, .expr:
            .code
        }
    }

    /// Whether the declaration is an import, or an `#if` that holds only
    /// imports.
    static func isImport(_ declaration: DeclSyntax) -> Bool {
        guard let conditional = declaration.as(IfConfigDeclSyntax.self) else {
            return declaration.is(ImportDeclSyntax.self)
        }
        return conditional.clauses.allSatisfy { clause in
            guard case .statements(let items) = clause.elements else {
                return false
            }
            return items.allSatisfy { item in item.item.is(ImportDeclSyntax.self) }
        }
    }
}
