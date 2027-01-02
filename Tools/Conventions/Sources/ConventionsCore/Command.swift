import Foundation

/// The `conventions` command: checks the Swift files under the paths it is
/// given, prints what it finds, and exits 1 when it finds anything.
public enum Command {
    /// Runs the command with its arguments, and returns its exit status: 0
    /// with no violations, 1 with violations, 2 when it can't run.
    public static func run(_ arguments: [String], output: FileHandle = .standardOutput, errors: FileHandle = .standardError) -> Int32 {
        guard !arguments.contains("--help") else {
            return Self.print(Self.usage, to: output)
        }
        guard !arguments.contains("--list") else {
            return Self.print(Self.list, to: output)
        }
        return Self.check(arguments, output: output, errors: errors)
    }

    static func check(_ arguments: [String], output: FileHandle, errors: FileHandle) -> Int32 {
        let only = arguments.filter { argument in
            argument.hasPrefix(Self.onlyOption)
        }.map { argument in
            String(argument.dropFirst(Self.onlyOption.count))
        }
        let paths = arguments.filter { argument in
            !argument.hasPrefix(Self.onlyOption)
        }
        let missing = (paths + only).filter { path in
            !FileManager.default.fileExists(atPath: path)
        }
        guard !paths.isEmpty else {
            return Self.fail("no paths to check\n\n\(Self.usage)", to: errors)
        }
        guard missing.isEmpty else {
            return Self.fail("no such file or directory: \(missing.joined(separator: ", "))", to: errors)
        }
        let files = paths.flatMap(Self.swiftFiles(at:)).compactMap(Self.read)
        let checked = only.isEmpty ? files : files.filter { file in Self.isInside(file.path, anyOf: only) }
        let violations = Checker().violations(in: files, checking: checked)
        let report = violations.map(\.description) + [Self.summary(violations: violations.count, files: checked.count)]
        Self.write(report.joined(separator: "\n"), to: output)
        return violations.isEmpty ? 0 : 1
    }

    /// Whether the path is one of the others, or inside one of them, once
    /// each is made absolute.
    static func isInside(_ path: String, anyOf others: [String]) -> Bool {
        let file = Self.absolute(path)
        return others.map(Self.absolute(_:)).contains { other in
            file == other || file.hasPrefix(other.hasSuffix("/") ? other : other + "/")
        }
    }

    static func absolute(_ path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.path
    }

    /// The Swift files at a path: the file itself, or those in its folder
    /// and its folders, leaving out hidden ones such as `.build`.
    static func swiftFiles(at path: String) -> [String] {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return [path]
        }
        let contents = FileManager.default.subpaths(atPath: path) ?? []
        let visible = contents.filter { relative in
            relative.hasSuffix(".swift") && !relative.split(separator: "/").contains { $0.hasPrefix(".") }
        }
        let prefix = path.hasSuffix("/") ? path : path + "/"
        return visible.sorted().map { relative in
            prefix + relative
        }
    }

    static func read(_ path: String) -> SourceFile? {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
            return nil
        }
        return SourceFile(path: path, text: text)
    }

    static func summary(violations: Int, files: Int) -> String {
        let checked = files == 1 ? "1 file" : "\(files) files"
        let found = switch violations {
        case 0:
            "no violations"
        case 1:
            "1 violation"
        default:
            "\(violations) violations"
        }
        return "conventions: \(found) in \(checked)"
    }

    static func print(_ text: String, to handle: FileHandle) -> Int32 {
        Self.write(text, to: handle)
        return 0
    }

    static func fail(_ message: String, to handle: FileHandle) -> Int32 {
        Self.write("conventions: \(message)", to: handle)
        return 2
    }

    static func write(_ text: String, to handle: FileHandle) {
        handle.write(Data((text + "\n").utf8))
    }

    static let usage = """
    USAGE: conventions [--only=<path> ...] <path> ...
           conventions --list

    Checks the Swift files at the paths, and in their folders, against the
    rules of CONVENTIONS.md that a program can check. Prints each violation as
    path:line:column: [Rule] message, and exits 1 when there are any.

    A comment on the line of a violation, or the line above it, allows it:
        // conventions:disable <Rule> -- <why the code breaks it>

    OPTIONS:
      --only=<path>  Checks only the files at the path, or in its folder, as
                     CI does for the files a change touches. The other paths'
                     files are still read, for what they declare: a change to
                     one file can break a rule in another, which only a run
                     without --only finds.
      --list         Lists the rules, with the section of CONVENTIONS.md each
                     checks.
      --help         Prints this text.
    """

    /// The option, with its `=`, that names a path to check only.
    static let onlyOption = "--only="

    /// The rules by group, each with the section of CONVENTIONS.md it checks.
    static var list: String {
        RuleGroup.allCases.map { group in
            let rules = Rules.all.filter { rule in
                rule.group == group
            }.map { rule in
                "  \(rule.name): \(rule.section)"
            }
            return ([group.rawValue] + rules).joined(separator: "\n")
        }.joined(separator: "\n\n")
    }
}
