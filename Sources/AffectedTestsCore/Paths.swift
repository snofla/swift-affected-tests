import Foundation  

enum Paths {
    /// `relative` joined to `base` and normalized; an absolute `relative` is
    /// only normalized.
    static func resolve(_ relative: String, against base: String) -> String {
        let joined = Self.join(base, relative)
        return Self.normalize(joined)
    }

    static func join(_ base: String, _ relative: String) -> String {
        guard !relative.hasPrefix("/") else {
            return relative
        }
        let separator = base.hasSuffix("/") ? "" : "/"
        return base + separator + relative
    }

    /// Standardises a path and resolves symlinks, so that paths from git and
    /// from SwiftPM compare equal (e.g. /tmp vs /private/tmp on macOS).
    static func normalize(_ path: String) -> String {
        // Resolves symlinks in the longest prefix that exists, and appends the
        // rest unchanged.
        // - A deleted file keeps its path this way.
        var existing = URL(fileURLWithPath: path).standardizedFileURL
        var tail: [String] = []
        while !FileManager.default.fileExists(atPath: existing.path), existing.pathComponents.count > 1 {
            tail.insert(existing.lastPathComponent, at: 0)
            existing.deleteLastPathComponent()
        }
        let resolved = tail.reduce(existing.resolvingSymlinksInPath()) { url, component in
            url.appendingPathComponent(component)
        }
        // `path` has no trailing `/`: URL drops it.
        return resolved.path
    }

    /// The absolute `path` relative to the absolute `directory`, with `..`
    /// for each level of `directory` it lies outside: `README.md` inside it,
    /// `../AR.md` beside it, and `.` for `directory` itself (row 58).
    static func relative(_ path: String, to directory: String) -> String {
        let pathComponents = URL(fileURLWithPath: path).standardizedFileURL.pathComponents
        let directoryComponents = URL(fileURLWithPath: directory).standardizedFileURL.pathComponents
        let pairs = zip(pathComponents, directoryComponents).prefix { pair in
            pair.0 == pair.1
        }
        let up = Array(repeating: "..", count: directoryComponents.count - pairs.count)
        let components = up + pathComponents.dropFirst(pairs.count)
        return components.isEmpty ? "." : components.joined(separator: "/")
    }

    /// True when `path` is `directory` or lies inside it.
    static func isInside(_ path: String, _ directory: String) -> Bool {
        let prefix = directory.hasSuffix("/") ? directory : directory + "/"
        return path == directory || path.hasPrefix(prefix)
    }
}
