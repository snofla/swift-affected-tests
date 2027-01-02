@testable import AffectedTestsCore
import Foundation
import TestSupport
import Testing

/// The pins of a `Package.resolved`, and which of them a change moved (row
/// 33).
@Suite struct ResolvedPinsTests {
    /// Versions 2 and 3 name each pin by its identity.
    @Test(arguments: [2, 3])
    func eachPinIsNamedByItsIdentity(version: Int) throws {
        let pins = try ResolvedPins(json: Self.file([("swift-kit", "1.0.0"), ("swift-log", "1.5.0")], version: version))
        #expect(pins.states.keys.sorted() == ["swift-kit", "swift-log"])
        #expect(pins.states["swift-kit"] == ["revision": "r-1.0.0", "version": "1.0.0"])
    }

    /// Version 1 names each pin by its URL, whose last name is the identity.
    @Test func aPinOfVersion1IsNamedByItsURL() throws {
        let json = """
            {"object": {"pins": [
              {"package": "Kit", "repositoryURL": "https://example.com/team/Swift-Kit.git",
               "state": {"branch": null, "revision": "r-1", "version": "1.0.0"}}
            ]}, "version": 1}
            """
        let pins = try ResolvedPins(json: Data(json.utf8))
        let state: [String: String?] = ["branch": nil, "revision": "r-1", "version": "1.0.0"]
        #expect(pins.states == ["swift-kit": state])
    }

    /// A package that two pins name, which SwiftPM doesn't write, is at
    /// the state of the last.
    @Test func aPackageThatTwoPinsNameIsAtTheLast() throws {
        let pins = try ResolvedPins(json: Self.file([("swift-kit", "1.0.0"), ("swift-kit", "1.1.0")]))
        #expect(pins.states["swift-kit"]?["version"] == "1.1.0")
    }

    @Test(arguments: [
        ("https://example.com/team/Swift-Kit.git", "swift-kit"),
        ("https://example.com/team/kit/", "kit"),
        ("git@example.com:team/kit.git", "kit"),
        ("kit", "kit"),
    ])
    func theIdentityOfAURLIsItsLastNameInLowerCase(url: String, identity: String) {
        #expect(ResolvedPins.identity(ofURL: url) == identity)
    }

    /// A pin that is added, removed or moved changed; one that keeps its
    /// state didn't, whatever else the file changes, such as `originHash`.
    @Test func theAddedRemovedAndMovedPinsChanged() throws {
        let old = try ResolvedPins(json: Self.file([("kept", "1.0.0"), ("moved", "1.0.0"), ("removed", "1.0.0")]))
        let new = try ResolvedPins(json: Self.file([("added", "1.0.0"), ("kept", "1.0.0"), ("moved", "1.1.0")], originHash: "other"))
        #expect(old.changedPackages(to: new) == ["added", "moved", "removed"])
        #expect(old.changedPackages(to: old) == [])
        #expect(ResolvedPins.none.changedPackages(to: old) == ["kept", "moved", "removed"])
    }

    @Test(arguments: [
        ("not JSON", "it holds no pins that can be read"),
        (#"{"version": 4, "pins": []}"#, "its version 4 isn't one that can be read"),
        (#"{"version": 1, "pins": []}"#, "its version 1 isn't one that can be read"),
        (#"{"version": 3, "pins": [{"state": {"revision": "r"}}]}"#, "a pin in it names no package"),
    ])
    func aFileWhosePinsCantBeReadIsAnError(json: String, message: String) {
        #expect(throws: ResolvedPins.Error(message)) {
            try ResolvedPins(json: Data(json.utf8))
        }
    }

    /// `PinFixtures.resolved(_:version:originHash:)` as data.
    static func file(_ pins: [(String, String)], version: Int = 3, originHash: String = "hash") -> Data {
        Data(PinFixtures.resolved(pins, version: version, originHash: originHash).utf8)
    }
}
