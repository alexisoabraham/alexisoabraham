import Foundation

enum ShellError: Error, LocalizedError {
    case nonZeroExit(code: Int32, stderr: String)
    case notFound(String)

    var errorDescription: String? {
        switch self {
        case .nonZeroExit(let code, let stderr):
            return "Process exited with code \(code): \(stderr)"
        case .notFound(let name):
            return "Required executable not found: \(name). Install with `brew install smartmontools`."
        }
    }
}

/// Minimal `Process` wrapper.
enum Shell {
    static func run(_ launchPath: String, _ args: [String]) throws -> String {
        guard FileManager.default.isExecutableFile(atPath: launchPath) else {
            throw ShellError.notFound(launchPath)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = args

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        process.waitUntilExit()

        let outData = stdout.fileHandleForReading.readDataToEndOfFile()
        let errData = stderr.fileHandleForReading.readDataToEndOfFile()

        // smartctl uses exit-code bitfields; bits 0-1 are fatal, bits 2-7 are warnings.
        // Treat code <= 7 as "parseable output available".
        if process.terminationStatus > 7 {
            let errString = String(data: errData, encoding: .utf8) ?? ""
            throw ShellError.nonZeroExit(code: process.terminationStatus, stderr: errString)
        }

        return String(data: outData, encoding: .utf8) ?? ""
    }

    /// Search common install locations for a command-line tool.
    static func locate(_ name: String, extraPaths: [String] = []) -> String? {
        let candidates = extraPaths + [
            "/opt/homebrew/bin/\(name)",   // Apple Silicon Homebrew
            "/usr/local/bin/\(name)",       // Intel Homebrew
            "/opt/local/bin/\(name)",       // MacPorts
            "/usr/sbin/\(name)",
            "/usr/bin/\(name)",
            "/sbin/\(name)",
            "/bin/\(name)"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}
