import Foundation

public enum Git {
    /// Files changed between the merge base of `base` and HEAD, optionally plus
    /// uncommitted and untracked files. Returns absolute paths.
    public static func changedFiles(in directory: String, base: String, includeUncommitted: Bool) throws -> [String] {
        let git = ["git", "--no-optional-locks"]
        let top = try Self.topLevel(of: directory)
        // Asks for names ending in NUL.
        // - Otherwise git quotes a name with a non-ASCII character or a
        //   double quote, and escapes those characters.
        let committed = ["diff", "--name-only", "-z", "--no-renames", "\(base)...HEAD"]
        let uncommitted = ["diff", "--name-only", "-z", "--no-renames", "HEAD"]
        let untracked = ["ls-files", "-z", "--others", "--exclude-standard"]
        let queries = includeUncommitted ? [committed, uncommitted, untracked] : [committed]
        let outputs = try queries.map { query in
            try Shell.run(git + query, in: top)
        }
        let paths = outputs.flatMap(Self.names).map { path in
            Paths.join(top, path)
        }
        var seen: Set<String> = []
        return paths.filter { path in
            seen.insert(path).inserted
        }
    }

    /// The top level of the git working tree that holds `directory`. Throws
    /// when `directory` is in none.
    public static func topLevel(of directory: String) throws -> String {
        let output = try Shell.run(["git", "--no-optional-locks", "rev-parse", "--show-toplevel"], in: directory)
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The files git tracks in the working tree whose top level is `top`,
    /// relative to it, as git lists them: what the map's paths are checked
    /// against (row 77). One `git ls-files`, which listed 60,000 files in
    /// 95 ms, where walking them on disk took 2.8 s.
    public static func trackedFiles(inTopLevel top: String) throws -> [String] {
        let output = try Shell.run(["git", "--no-optional-locks", "ls-files", "-z"], in: top)
        return Self.names(output)
    }

    /// The merge base of `base` and HEAD in the working tree whose top level
    /// is `top`: what HEAD's changes are compared with (row 62).
    public static func mergeBase(of base: String, inTopLevel top: String) throws -> String {
        let output = try Shell.run(["git", "--no-optional-locks", "merge-base", base, "HEAD"], in: top)
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The contents of the file at the absolute `path` in `revision`, of the
    /// working tree whose top level is `top`, or nil when it has none there,
    /// as a file added since, or lies outside the working tree (row 62).
    /// Both paths are normalized, as the selector's are: on macOS a
    /// normalized path is under /var, where git's top level is under
    /// /private/var.
    public static func contents(of path: String, at revision: String, inTopLevel top: String) -> String? {
        let file = Paths.normalize(path)
        let base = Paths.normalize(top)
        guard Paths.isInside(file, base) else {
            return nil
        }
        let relative = Paths.relative(file, to: base)
        let output = try? Shell.execute(["git", "--no-optional-locks", "cat-file", "blob", "\(revision):\(relative)"], in: top)
        guard let output, output.status == 0 else {
            return nil
        }
        return String(decoding: output.stdout, as: UTF8.self)
    }

    /// The names in the output of a git command run with `-z`.
    static func names(_ s: String) -> [String] {
        // Splits the bytes, not the characters, which is many times faster
        // for the 60,000 names of a large repository (row 77).
        s.utf8.split(separator: 0).map { name in
            String(decoding: name, as: UTF8.self)
        }
    }
}


enum Shell {
    /// Runs a program found on PATH and returns its standard output.
    static func run(_ arguments: [String], in directory: String) throws -> String {
        let output = try Self.execute(arguments, in: directory)
        guard output.status == 0 else {
            throw ShellError(arguments: arguments, output: output)
        }
        return String(decoding: output.stdout, as: UTF8.self)
    }

    /// Runs a program found on PATH to its end, and returns its exit status
    /// and output.
    static func execute(_ arguments: [String], in directory: String) throws -> Output {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = arguments
        process.currentDirectoryURL = URL(fileURLWithPath: directory)
        // Standard error goes to a file, and only standard output to a pipe.
        // - A program blocks when a pipe it writes to is full. With two
        //   pipes, read one after the other, a program that fills the second
        //   while the first is read waits forever, and so does this.
        let errorURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("affected-tests-\(UUID().uuidString).stderr")
        try Data().write(to: errorURL)
        defer {
            try? FileManager.default.removeItem(at: errorURL)
        }
        let err = try FileHandle(forWritingTo: errorURL)
        let out = Pipe()
        process.standardOutput = out
        process.standardError = err
        try process.run()
        let stdout = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        try err.close()
        let stderr = try Data(contentsOf: errorURL)
        return Output(status: process.terminationStatus, stdout: stdout, stderr: stderr)
    }
}


extension Shell {
    /// What a finished program left behind.
    struct Output {
        init(status: Int32, stdout: Data, stderr: Data) {
            self.status = status
            self.stdout = stdout
            self.stderr = stderr
        }

        let status: Int32
        let stdout: Data
        let stderr: Data
    }
}


public struct ShellError: Error, CustomStringConvertible {
    init(arguments: [String], output: Shell.Output) {
        self.command = arguments.joined(separator: " ")
        self.status = output.status
        self.stderr = String(decoding: output.stderr, as: UTF8.self)
    }

    public let command: String
    public let status: Int32
    public let stderr: String

    public var description: String {
        let message = self.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        return "`\(self.command)` failed (exit \(self.status)): \(message)"
    }
}
