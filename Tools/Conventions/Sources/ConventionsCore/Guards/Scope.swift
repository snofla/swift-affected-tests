import SwiftSyntax

/// What a statement stands in, as the rules about guards see it: the
/// nearest function, closure, loop or conditional around it.
enum Scope: Equatable {
    /// A function's body, a local function's or an accessor's, or a file's
    /// top-level code.
    case function
    /// A closure, a small function of its own, which the rules leave alone.
    case closure
    case loop
    /// An `if`, another guard's else or a `case`, as the message names it.
    case conditional(String)

    init(around node: some SyntaxProtocol) {
        self = Syntax(node).ancestors.lazy.compactMap(Self.scope(of:)).first ?? .function
    }

    static func scope(of node: Syntax) -> Scope? {
        switch node.kind {
        case .functionDecl, .initializerDecl, .deinitializerDecl, .accessorDecl, .accessorBlock, .subscriptDecl, .sourceFile:
            .function
        case .closureExpr:
            .closure
        case .forStmt, .whileStmt, .repeatStmt:
            .loop
        case .ifExpr:
            .conditional("an if")
        case .guardStmt:
            .conditional("another guard's else")
        case .switchCase:
            .conditional("a case")
        default:
            nil
        }
    }
}
