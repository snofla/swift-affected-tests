@testable import AffectedTestsCLI

extension Options.Request {
    /// The options of a run, or nil for any other request, for a test to
    /// unwrap with `#require`.
    var options: Options? {
        if case .run(let options) = self {
            options
        } else {
            nil
        }
    }
}
