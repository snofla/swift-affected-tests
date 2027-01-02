import SwiftSyntax

/// A struct with stored properties writes out its initializer, in its
/// declaration or an extension, unless it is only decoded.
struct WrittenInitializer: Rule {
    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes(StructDeclSyntax.self).filter { type in
            let name = index.key(of: type, in: file)
            let decoded = index.inherits(name) { conformance in
                conformance == "Codable" || conformance == "Decodable"
            }
            return Self.hasMemberwiseProperties(type) && !index.initialized.contains(name) && !decoded
        }.map { type in
            self.violation(in: file, at: type.name.positionAfterSkippingLeadingTrivia, "write out the initializer of \(type.name.text), even where Swift's memberwise one would do")
        }
    }

    /// Whether the struct stores a value that its memberwise initializer
    /// would take.
    static func hasMemberwiseProperties(_ type: StructDeclSyntax) -> Bool {
        Index.declarations(in: type.memberBlock).compactMap { declaration in
            declaration.as(VariableDeclSyntax.self)
        }.filter { variable in
            !variable.modifiers.isStatic
        }.flatMap(\.bindings).contains { binding in
            binding.isStored && binding.initializer == nil
        }
    }

    var group: RuleGroup {
        .declarations
    }

    var section: String {
        "A stored property is a `let`, set by an initializer the type writes out"
    }
}
