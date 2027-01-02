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

    /// A manifest whose target `Core` uses the product `Kit` of swift-kit,
    /// a package from a URL, with `tests` before its targets.
    public static func remoteManifest(tests: String = "") -> String {
        """
        // swift-tools-version:5.9
        import PackageDescription

        let package = Package(
            name: "Remote",
            dependencies: [.package(url: "https://example.com/team/swift-kit.git", from: "1.0.0")],
            targets: [\(tests).target(name: "Core", dependencies: [.product(name: "Kit", package: "swift-kit")])]
        )
        """
    }
}
