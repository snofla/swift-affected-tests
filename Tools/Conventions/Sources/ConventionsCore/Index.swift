import SwiftSyntax

/// What the checked files declare about each type, across all of them: a
/// type's extensions can be in other files than the type.
struct Index {
    /// The names of a type's members.
    struct Members {
        init(instance: Set<String>, statics: Set<String>) {
            self.instance = instance
            self.statics = statics
        }

        func merging(_ other: Members) -> Members {
            Members(instance: self.instance.union(other.instance), statics: self.statics.union(other.statics))
        }

        /// Properties and methods, written with `self.`.
        let instance: Set<String>
        /// Static properties and methods, written with `Self.`.
        let statics: Set<String>
    }

    init(files: [SourceFile]) {
        let groups = files.flatMap { file in
            file.nodes.compactMap { node in
                node.asProtocol((any DeclGroupSyntax).self)
            }
        }
        self.members = groups.reduce(into: [:]) { members, group in
            let found = Self.members(of: group)
            members[Self.name(of: group)] = members[Self.name(of: group)]?.merging(found) ?? found
        }
        self.conformances = groups.reduce(into: [:]) { conformances, group in
            let names = group.inheritanceClause?.inheritedTypes.map(\.type.trimmedDescription) ?? []
            conformances[Self.name(of: group), default: []].formUnion(names)
        }
        self.namespaces = Set(groups.compactMap { group in
            group.as(EnumDeclSyntax.self)
        }.filter { type in
            !Self.declarations(in: type.memberBlock).contains { declaration in declaration.is(EnumCaseDeclSyntax.self) }
        }.map(Self.name(of:)))
        self.initialized = Set(groups.filter { group in
            Self.declarations(in: group.memberBlock).contains { declaration in
                declaration.is(InitializerDeclSyntax.self)
            }
        }.map(Self.name(of:)))
    }

    /// Whether a type, or a type it inherits that the index knows, inherits
    /// a type whose name, as written, matches.
    func inherits(_ type: String, where matches: (String) -> Bool, visited: Set<String> = []) -> Bool {
        let direct = self.conformances[type] ?? []
        guard !visited.contains(type) else {
            return false
        }
        let known = direct.compactMap { name in
            self.resolve(name, from: type)
        }
        return direct.contains(where: matches) || known.contains { inherited in
            self.inherits(inherited, where: matches, visited: visited.union([type]))
        }
    }

    /// The index's name for a type named in another type's declaration,
    /// looked up from that type outwards, as Swift looks names up.
    func resolve(_ name: String, from type: String) -> String? {
        let parts = type.split(separator: ".").map(String.init)
        let candidates = (0...parts.count).reversed().map { count in
            (parts.prefix(count) + [name]).joined(separator: ".")
        }
        return candidates.first { candidate in
            candidate != type && self.conformances[candidate] != nil
        }
    }

    /// Whether a member block is a namespace's: an enum without cases, or
    /// an extension of one.
    func isNamespace(_ block: MemberBlockSyntax) -> Bool {
        let group = block.parent?.asProtocol((any DeclGroupSyntax).self)
        return group.map { group in self.namespaces.contains(Self.name(of: group)) } ?? false
    }

    /// The name of the type a group declares or extends, with the types it
    /// is nested in: `Selector.Changes`.
    static func name(of group: any DeclGroupSyntax) -> String {
        let names = ([Syntax(group)] + Syntax(group).ancestors).compactMap(Self.typeName(of:))
        return names.reversed().joined(separator: ".")
    }

    /// A member block's declarations, with those inside `#if` in place.
    static func declarations(in block: MemberBlockSyntax) -> [DeclSyntax] {
        block.members.flatMap { item in
            Self.flattened(item.decl)
        }
    }

    static func flattened(_ declaration: DeclSyntax) -> [DeclSyntax] {
        guard let conditional = declaration.as(IfConfigDeclSyntax.self) else {
            return [declaration]
        }
        return conditional.clauses.flatMap { clause in
            Self.declarations(in: clause)
        }
    }

    static func declarations(in clause: IfConfigClauseSyntax) -> [DeclSyntax] {
        guard case .decls(let items) = clause.elements else {
            return []
        }
        return items.flatMap { item in
            Self.flattened(item.decl)
        }
    }

    static func typeName(of node: Syntax) -> String? {
        if let type = node.as(StructDeclSyntax.self) {
            type.name.text
        } else if let type = node.as(ClassDeclSyntax.self) {
            type.name.text
        } else if let type = node.as(EnumDeclSyntax.self) {
            type.name.text
        } else if let type = node.as(ActorDeclSyntax.self) {
            type.name.text
        } else if let type = node.as(ProtocolDeclSyntax.self) {
            type.name.text
        } else {
            node.as(ExtensionDeclSyntax.self)?.extendedType.trimmedDescription
        }
    }

    static func members(of group: any DeclGroupSyntax) -> Members {
        let declarations = Self.declarations(in: group.memberBlock)
        let instance = declarations.filter { declaration in
            !Self.isStatic(declaration)
        }.flatMap(Self.memberNames(of:))
        let statics = declarations.filter(Self.isStatic).flatMap(Self.memberNames(of:))
        return Members(instance: Set(instance), statics: Set(statics))
    }

    static func isStatic(_ declaration: DeclSyntax) -> Bool {
        declaration.asProtocol((any WithModifiersSyntax).self)?.modifiers.isStatic ?? false
    }

    /// The names of a property or a method, which a member of its type
    /// writes with `self.` or `Self.`.
    static func memberNames(of declaration: DeclSyntax) -> [String] {
        if let variable = declaration.as(VariableDeclSyntax.self) {
            variable.bindings.flatMap { binding in
                binding.pattern.boundNames
            }
        } else if let function = declaration.as(FunctionDeclSyntax.self) {
            [function.name.text]
        } else {
            []
        }
    }

    /// Every type's members, by the name `name(of:)` gives it.
    let members: [String: Members]
    /// Every type's inherited types, as written, from its declaration and
    /// its extensions.
    let conformances: [String: Set<String>]
    /// The enums without cases, which hold other declarations.
    let namespaces: Set<String>
    /// The types whose declaration or one of whose extensions writes an
    /// initializer.
    let initialized: Set<String>
}
