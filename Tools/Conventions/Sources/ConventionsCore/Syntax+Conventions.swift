import SwiftSyntax

extension Syntax {
    /// The node and every node under it, in the order of the file.
    var descendants: [Syntax] {
        var nodes: [Syntax] = []
        var stack = [self]
        while let node = stack.popLast() {
            nodes.append(node)
            stack.append(contentsOf: node.children(viewMode: .sourceAccurate).reversed())
        }
        return nodes
    }

    /// The node's parents, nearest first.
    var ancestors: [Syntax] {
        Array(sequence(first: self) { node in node.parent }.dropFirst())
    }
}


extension SyntaxProtocol {
    /// The names every identifier pattern under the node binds, as `let x`
    /// and `case .some(let x)` do.
    var boundNames: [String] {
        Syntax(self).descendants.compactMap { node in
            node.as(IdentifierPatternSyntax.self)?.identifier.text
        }
    }

    /// Whether the node starts a line of its own.
    var startsLine: Bool {
        self.firstToken(viewMode: .sourceAccurate)?.leadingTrivia.breaksLine ?? false
    }
}


extension TokenSyntax {
    /// Whether the token ends its line: the next token starts the next one.
    var endsLine: Bool {
        self.nextToken(viewMode: .sourceAccurate)?.leadingTrivia.breaksLine ?? true
    }
}


extension Trivia {
    /// Whether the trivia breaks the line.
    var breaksLine: Bool {
        self.pieces.contains(where: \.isNewline)
    }

    var hasComment: Bool {
        self.pieces.contains(where: \.isComment)
    }

    var hasSpaces: Bool {
        self.pieces.contains { piece in
            if case .spaces = piece {
                true
            } else {
                false
            }
        }
    }

    /// The blank lines before the trivia's first comment, or before its token
    /// when there is none.
    var blankLines: Int {
        let beforeComment = self.pieces.prefix { piece in
            !piece.isComment
        }
        let newlines = beforeComment.reduce(0) { count, piece in
            count + Self.newlines(in: piece)
        }
        return Swift.max(newlines - 1, 0)
    }
}


extension Trivia {
    static func newlines(in piece: TriviaPiece) -> Int {
        switch piece {
        case .newlines(let count), .carriageReturnLineFeeds(let count):
            count
        default:
            0
        }
    }
}


extension DeclModifierListSyntax {
    /// Whether one of the modifiers is one of the keywords.
    func contains(_ keywords: Keyword...) -> Bool {
        self.contains { modifier in
            keywords.contains { keyword in
                modifier.name.tokenKind == .keyword(keyword)
            }
        }
    }

    var isStatic: Bool {
        self.contains(.static, .class)
    }
}


extension TypeSyntax {
    /// Whether the type is a function type, optional or attributed or not.
    var isFunction: Bool {
        self.unwrapped.is(FunctionTypeSyntax.self)
    }

    /// Whether the type is a function type marked `@Sendable`.
    var isSendableFunction: Bool {
        Syntax(self).descendants.compactMap { node in
            node.as(AttributedTypeSyntax.self)
        }.contains { attributed in
            attributed.baseType.unwrapped.is(FunctionTypeSyntax.self) && attributed.attributes.contains { attribute in
                attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "Sendable"
            }
        }
    }

    /// The type under its optional, parentheses and attributes.
    var unwrapped: TypeSyntax {
        if let optional = self.as(OptionalTypeSyntax.self) {
            optional.wrappedType.unwrapped
        } else if let implicit = self.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            implicit.wrappedType.unwrapped
        } else if let attributed = self.as(AttributedTypeSyntax.self) {
            attributed.baseType.unwrapped
        } else if let tuple = self.as(TupleTypeSyntax.self), tuple.elements.count == 1, let element = tuple.elements.first {
            element.type.unwrapped
        } else {
            self
        }
    }
}


extension PatternBindingSyntax {
    /// Whether the binding stores its value: it has no accessors, or only
    /// `willSet` and `didSet`.
    var isStored: Bool {
        switch self.accessorBlock?.accessors {
        case nil:
            true
        case .getter:
            false
        case .accessors(let accessors):
            accessors.allSatisfy { accessor in
                [.keyword(.willSet), .keyword(.didSet)].contains(accessor.accessorSpecifier.tokenKind)
            }
        }
    }

    /// Whether the binding is a protocol's requirement, as `{ get }`, whose
    /// accessors have no bodies.
    var isRequirement: Bool {
        guard case .accessors(let accessors) = self.accessorBlock?.accessors else {
            return false
        }
        return accessors.allSatisfy { accessor in accessor.body == nil }
    }
}
