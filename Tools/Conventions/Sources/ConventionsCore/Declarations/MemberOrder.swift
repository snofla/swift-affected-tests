import SwiftSyntax

/// A type lays out its members in groups: an enum's cases, nested types,
/// initializers, methods, properties.
struct MemberOrder: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(MemberBlockSyntax.self).flatMap { block in
            self.violations(in: block, file: file)
        }
    }

    func violations(in block: MemberBlockSyntax, file: SourceFile) -> [Violation] {
        let ranked = Index.declarations(in: block).compactMap { declaration in
            Self.rank(of: declaration).map { rank in (declaration: declaration, rank: rank) }
        }
        return ranked.indices.compactMap { position in
            let member = ranked[position]
            let above = ranked[..<position].map(\.rank).max() ?? member.rank
            guard member.rank < above else {
                return nil
            }
            let message = "this \(Self.names[member.rank]) is below a \(Self.names[above]): members go cases, nested types, initializers, methods, properties"
            return self.violation(in: file, at: member.declaration.positionAfterSkippingLeadingTrivia, message)
        }
    }

    /// The member's group, as an index into `names`; nil for a member no
    /// group holds, such as a macro.
    static func rank(of declaration: DeclSyntax) -> Int? {
        switch declaration.kind {
        case .enumCaseDecl:
            0
        case .structDecl, .classDecl, .enumDecl, .actorDecl, .protocolDecl, .typeAliasDecl, .associatedTypeDecl:
            1
        case .initializerDecl, .deinitializerDecl:
            2
        case .functionDecl, .subscriptDecl:
            3
        case .variableDecl:
            4
        default:
            nil
        }
    }

    static let names = ["case", "nested type", "initializer", "method", "property"]

    var group: RuleGroup {
        .declarations
    }

    var section: String {
        "A type lays out its members in groups"
    }
}
