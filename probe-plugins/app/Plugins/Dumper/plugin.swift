import Foundation
import PackagePlugin
// Runs `swift package` with the arguments given, from inside a command plugin,
// and says whether it worked and how long it took.
@main struct Dumper: CommandPlugin {
    func performCommand(context: PluginContext, arguments: [String]) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift", "package"] + arguments.map { $0 == "TMP" ? NSTemporaryDirectory() + "dump" : $0 }
        process.currentDirectoryURL = context.package.directoryURL
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        let start = Date()
        try process.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        let error = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        print("status \(process.terminationStatus), \(data.count) bytes, \(Int(Date().timeIntervalSince(start) * 1000)) ms")
        print(String(decoding: error.suffix(400), as: UTF8.self))
    }
}
