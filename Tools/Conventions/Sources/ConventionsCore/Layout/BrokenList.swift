import SwiftSyntax

/// A list of parameters or arguments that breaks puts each item on
/// a line of its own, indented four spaces from the line that opens the
/// list, and its closing parenthesis or bracket on a line of its own, at
/// that line's indentation. A list that breaks only inside an item, as a
/// call whose last argument is a closure or an array, doesn't break. An
/// array literal isn't such a list.
struct BrokenList: Rule {
    /// A list between its delimiters.
    struct List {
        init?(_ open: TokenSyntax?, _ items: some Collection<some SyntaxProtocol>, _ close: TokenSyntax?) {
            guard let open, let close, !items.isEmpty else {
                return nil
            }
            self.open = open
            self.items = items.map(Syntax.init)
            self.close = close
        }

        let open: TokenSyntax
        let items: [Syntax]
        let close: TokenSyntax
    }

    func violations(in file: SourceFile, index: Index) -> [Violation] {
        file.nodes.compactMap(Self.list(of:)).compactMap { list in
            self.violation(for: list, in: file)
        }
    }

    func violation(for list: List, in file: SourceFile) -> Violation? {
        let starts = list.items.map(\.startsLine) + [list.close.leadingTrivia.breaksLine]
        guard starts.contains(true) else {
            return nil
        }
        let indentation = file.indentation(ofLineAt: list.open.positionAfterSkippingLeadingTrivia)
        let inline = list.items.first { item in !item.startsLine }
        let misplaced = list.items.first { item in file.column(of: item) != indentation + 5 }
        if let inline {
            return self.violation(in: file, at: inline.positionAfterSkippingLeadingTrivia, "a list that breaks puts each item on a line of its own")
        } else if !list.close.leadingTrivia.breaksLine {
            return self.violation(in: file, at: list.close.positionAfterSkippingLeadingTrivia, "a list that breaks puts its closing \(list.close.text) on a line of its own")
        } else if let misplaced {
            return self.violation(in: file, at: misplaced.positionAfterSkippingLeadingTrivia, "indent an item four spaces from the line that opens its list")
        } else if file.column(of: list.close) != indentation + 1 {
            return self.violation(in: file, at: list.close.positionAfterSkippingLeadingTrivia, "indent a closing \(list.close.text) as the line that opens its list")
        }
        return nil
    }

    /// The list a node holds, if it is one of those the rule checks.
    static func list(of node: Syntax) -> List? {
        if let call = node.as(FunctionCallExprSyntax.self) {
            List(call.leftParen, call.arguments, call.rightParen)
        } else if let macro = node.as(MacroExpansionExprSyntax.self) {
            List(macro.leftParen, macro.arguments, macro.rightParen)
        } else if let subscriptCall = node.as(SubscriptCallExprSyntax.self) {
            List(subscriptCall.leftSquare, subscriptCall.arguments, subscriptCall.rightSquare)
        } else if let attribute = node.as(AttributeSyntax.self), case .argumentList(let arguments) = attribute.arguments {
            List(attribute.leftParen, arguments, attribute.rightParen)
        } else if let parameters = node.as(FunctionParameterClauseSyntax.self) {
            List(parameters.leftParen, parameters.parameters, parameters.rightParen)
        } else if let parameters = node.as(EnumCaseParameterClauseSyntax.self) {
            List(parameters.leftParen, parameters.parameters, parameters.rightParen)
        } else if let tuple = node.as(TupleExprSyntax.self) {
            List(tuple.leftParen, tuple.elements, tuple.rightParen)
        } else {
            nil
        }
    }

    var group: RuleGroup {
        .layout
    }

    var section: String {
        "A list that breaks puts one item on each line"
    }
}
