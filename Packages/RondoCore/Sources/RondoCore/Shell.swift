import Foundation

public struct ShellError: LocalizedError {
    public let command: String
    public let status: Int32
    public let output: String
    public var errorDescription: String? {
        let tail = output.split(separator: "\n").suffix(4).joined(separator: "\n")
        return "\(command) failed (\(status)): \(tail)"
    }
}

public struct MissingToolError: LocalizedError {
    public let tool: String
    public var errorDescription: String? {
        "\(tool) is required for this conversion. Install it with: brew install \(tool == "cwebp" ? "webp" : tool)"
    }
}

public enum Shell {
    static let searchPaths = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin"]

    /// Finds an executable: bundled `Resources/bin` first, then common install locations.
    public static func which(_ name: String) -> String? {
        var dirs: [String] = []
        if let res = Bundle.main.resourceURL?.appendingPathComponent("bin").path { dirs.append(res) }
        dirs += searchPaths
        return dirs.map { "\($0)/\(name)" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    public static func require(_ name: String) throws -> String {
        guard let path = which(name) else { throw MissingToolError(tool: name) }
        return path
    }

    /// Why a watched process was stopped; written on the watch queue, read after the process ended.
    private final class Watch: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: Error?
        var failure: Error? {
            get { lock.withLock { stored } }
            set { lock.withLock { stored = newValue } }
        }
    }

    /// Runs a process to completion; throws with combined output on non-zero exit.
    /// `timeout` and a throwing `watching` (called ten times a second) stop it early.
    @discardableResult
    public static func run(
        _ executable: String, _ arguments: [String], cwd: URL? = nil,
        environment: [String: String]? = nil, timeout: TimeInterval? = nil,
        watching: (@Sendable () throws -> Void)? = nil
    ) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let cwd { process.currentDirectoryURL = cwd }
        if let environment { process.environment = environment }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let watch = Watch()
        let started = Date()
        let timer = DispatchSource.makeTimerSource(queue: .global())
        if timeout != nil || watching != nil {
            let name = (executable as NSString).lastPathComponent
            timer.setEventHandler { [process] in
                do {
                    if let timeout, Date().timeIntervalSince(started) > timeout { throw ConversionError("\(name) took too long") }
                    try watching?()
                } catch {
                    watch.failure = error
                    timer.cancel()
                    process.terminate()
                }
            }
            timer.schedule(deadline: .now() + 0.1, repeating: 0.1)
        }
        timer.activate()
        defer { timer.cancel() }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        if let failure = watch.failure { throw failure }
        let output = String(decoding: data, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            throw ShellError(command: (executable as NSString).lastPathComponent, status: process.terminationStatus, output: output)
        }
        return output
    }

    public static func ffmpeg(_ arguments: [String]) throws {
        try run(try require("ffmpeg"), ["-hide_banner", "-loglevel", "error", "-y"] + arguments)
    }

    public static func ffprobe(_ arguments: [String]) throws -> String {
        try run(try require("ffprobe"), ["-v", "error"] + arguments, timeout: 20)
    }

    public static func osascript(_ script: String) throws {
        try run("/usr/bin/osascript", ["-e", script])
    }
}

/// ImageIO and Quartz PDF contexts don't truncate existing files, so clear the target before writing.
func clearOutput(_ url: URL) {
    try? FileManager.default.removeItem(at: url)
}

public enum TempDir {
    public static func make() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rondo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Runs `body` with a fresh temp dir that is removed afterwards.
    public static func with<T>(_ body: (URL) throws -> T) throws -> T {
        let dir = try make()
        defer { try? FileManager.default.removeItem(at: dir) }
        return try body(dir)
    }
}
