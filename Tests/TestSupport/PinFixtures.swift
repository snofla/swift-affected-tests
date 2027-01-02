import Foundation

/// What the tests of a changed `Package.resolved` read (row 33).
public enum PinFixtures {
    /// A `Package.resolved` of `version` with `pins`, each a package's
    /// identity and version.
    public static func resolved(_ pins: [(String, String)], version: Int = 3, originHash: String = "hash") -> String {
        let entries = pins.map { identity, version in
            """
            {"identity": "\(identity)", "kind": "remoteSourceControl", "location": "https://example.com/\(identity)",
             "state": {"revision": "r-\(version)", "version": "\(version)"}}
            """
        }
        return #"{"originHash": "\#(originHash)", "pins": [\#(entries.joined(separator: ", "))], "version": \#(version)}"#
    }
}
