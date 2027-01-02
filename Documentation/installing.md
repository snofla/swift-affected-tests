# Installing affected-tests

The plugin from swift-affected-tests-plugin, as [the
README](https://github.com/snofla/swift-affected-tests#add-it-to-your-package)
adds it, is the quick way. This file holds the others: building the tool from
this package's source, a release's prebuilt binaries, and the tool on its own.

## Two packages

Two packages offer the plugin, with the same verb and the same options:

- **[swift-affected-tests-plugin](https://github.com/snofla/swift-affected-tests-plugin)**,
  which [the
  README](https://github.com/snofla/swift-affected-tests#add-it-to-your-package)
  adds, holds only the plugin and the tool prebuilt, from a release's artifact
  bundle. Its first run downloads the bundle, which SwiftPM checks against the
  checksum in its manifest, and builds nothing; SwiftPM doesn't fetch
  swift-syntax at all. Its version is the version of the tool it holds.
- **This package** builds the tool from source. Use it to run a branch or a
  local copy of the tool, or to build the tool instead of downloading it.

Both need Swift 6.2 or later, the tools version of their manifests. The package
that uses them may stay on an older tools version.

## Building from source

Add this package as a dependency, from a release, a path or a branch:

```swift
dependencies: [
    .package(url: "https://github.com/snofla/swift-affected-tests.git", from: "0.6.0"),
    // or .package(path: "../affected-tests"), or .package(url: "…", branch: "main")
],
```

The tool depends on [swift-syntax](https://github.com/swiftlang/swift-syntax),
which SwiftPM fetches from GitHub and builds with it, so the plugin's first run
takes longer; later runs reuse the build. The package's default trait,
`SyntaxScanner`, brings it in. Turn the trait off, which needs tools version 6.1
or later in the package that uses it, and the tool is built without swift-syntax
and without its default scanner, so every run then needs `--scanner token`.
SwiftPM still fetches swift-syntax, but doesn't build it:

```swift
dependencies: [
    .package(path: "../affected-tests", traits: []),
],
```

## From a release

Each release on GitHub carries the tool prebuilt, so that CI can run it without
building swift-syntax:
- one universal binary for macOS, arm64 and x86_64;
- one for Linux on x86_64 and one on aarch64, linked statically, so that they
  run on any distribution.

All are stripped. Each archive holds the binary and the license. `SHA256SUMS`
lists their checksums, and each has a build provenance attestation that `gh
attestation verify` checks:

```sh
VERSION=0.6.0
ARCHIVE=affected-tests-$VERSION-linux-x86_64.tar.gz   # or -linux-aarch64, -macos
gh release download "$VERSION" --repo snofla/swift-affected-tests \
  --pattern "$ARCHIVE" --pattern SHA256SUMS
grep " $ARCHIVE\$" SHA256SUMS | shasum -a 256 -c -
gh attestation verify "$ARCHIVE" --repo snofla/swift-affected-tests
tar -xzf "$ARCHIVE" affected-tests
./affected-tests --version
```

Without `gh`, the same files are at
`https://github.com/snofla/swift-affected-tests/releases/download/$VERSION/$ARCHIVE`.
The binary still runs `swift package describe`, so it needs a Swift toolchain on
the machine. The releases are built and tested with Swift 6.2.

## As a standalone tool

```sh
swift build -c release --package-path path/to/affected-tests
AT=path/to/affected-tests/.build/release/affected-tests

$AT --package-path . --base origin/main --explain
```

Add `--disable-default-traits` to the build for a tool without swift-syntax, and
pass `--scanner token` on every run. The standalone tool reads the package with
`swift package describe --type json`, and each package it depends on by path the
same way.
