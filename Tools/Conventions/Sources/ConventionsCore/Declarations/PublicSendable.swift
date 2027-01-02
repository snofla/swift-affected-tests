import SwiftSyntax

/// A public struct, and a public enum with cases, states `Sendable`, and a
/// public closure it holds is `@Sendable`. An `Error` is `Sendable` already.
struct PublicSendable: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        let structs = file.nodes(StructDeclSyntax.self).filter(Self.isPublic).filter { type in
            !Self.statesSendable(index.key(of: type, in: file), index: index)
        }.map { type in
            self.violation(in: file, at: type.name.positionAfterSkippingLeadingTrivia, "a public struct states Sendable")
        }
        let enums = file.nodes(EnumDeclSyntax.self).filter(Self.isPublic).filter { type in
            Self.hasCases(type) && !Self.statesSendable(index.key(of: type, in: file), index: index)
        }.map { type in
            self.violation(in: file, at: type.name.positionAfterSkippingLeadingTrivia, "a public enum with cases states Sendable")
        }
        let closures = file.nodes(VariableDeclSyntax.self).filter(Self.isPublic).flatMap(\.bindings).filter { binding in
            let type = binding.typeAnnotation?.type
            return type?.isFunction == true && type?.isSendableFunction == false
        }.map { binding in
            self.violation(in: file, at: binding.positionAfterSkippingLeadingTrivia, "a public closure is @Sendable")
        }
        return structs + enums + closures
    }

    /// Whether the declaration is public: by its modifiers, or, when it has
    /// no access modifier, by those of the extension it is a member of.
    static func isPublic(_ declaration: some WithModifiersSyntax) -> Bool {
        let levels: [Keyword] = [.public, .open, .internal, .package, .fileprivate, .private]
        let group = Syntax(declaration).ancestors.lazy.compactMap { node in
            node.asProtocol((any DeclGroupSyntax).self)
        }.first
        let extensionModifiers = group?.as(ExtensionDeclSyntax.self)?.modifiers
        let inherited = !declaration.modifiers.contains { modifier in
            levels.contains { level in modifier.name.tokenKind == .keyword(level) }
        } && extensionModifiers?.contains(.public) == true
        return declaration.modifiers.contains(.public, .open) || inherited
    }

    /// Whether the type states `Sendable`, or `Error`, or inherits a
    /// protocol that does.
    static func statesSendable(_ name: String, index: Index) -> Bool {
        index.inherits(name) { conformance in
            conformance.contains("Sendable") || conformance.hasSuffix("Error")
        }
    }

    static func hasCases(_ type: EnumDeclSyntax) -> Bool {
        Index.declarations(in: type.memberBlock).contains { declaration in
            declaration.is(EnumCaseDeclSyntax.self)
        }
    }

    var group: RuleGroup {
        .declarations
    }

    var section: String {
        "A public type that holds values states `Sendable`"
    }
}
