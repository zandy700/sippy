import Darwin
import Foundation

public struct LegendaryResult: Sendable {
    public let exitCode: Int32
    public let stdout: Data
    /// stderr without PyInstaller noise.
    public let stderr: String
    public var stdoutText: String { String(decoding: stdout, as: UTF8.self) }
    public var problems: [String] { LegendaryOutput.problems(stdout: stdoutText, stderr: stderr) }
    public var error: LegendaryError? { LegendaryError.from(exitCode: exitCode, problems: problems) }
}

/// Runs Legendary with its state kept in `configDirectory` and a minimal environment.
/// Arguments are never logged by this type: `auth --code` carries a (single-use) sign-in code.
public struct LegendaryClient: Sendable {
    public let executable: URL
    public let configDirectory: URL

    public init(executable: URL, configDirectory: URL) {
        self.executable = executable; self.configDirectory = configDirectory
    }

    /// Only what Legendary needs; nothing else from Sippy's environment (tokens, loader paths) is passed on.
    public func environment(inherited: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var language = inherited["LANG"] ?? ""
        if language.isEmpty {
            // Legendary passes the language to games (-epiclocale). Its own messages are always English.
            let identifier = Locale.current.identifier.split(separator: "@").first.map(String.init) ?? "en_US"
            language = (identifier.contains("_") ? identifier : "en_US") + ".UTF-8"
        }
        return ["HOME": inherited["HOME"] ?? NSHomeDirectory(),
                "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
                "TMPDIR": inherited["TMPDIR"] ?? NSTemporaryDirectory(),
                "LANG": language,
                "LEGENDARY_CONFIG_PATH": configDirectory.path]
    }

    /// Runs one command. `onLine` receives each stderr line (Legendary logs progress there) as it arrives.
    /// Cancelling the task interrupts Legendary's whole process group, as Control-C would, so a download
    /// stops cleanly and can resume later.
    public func run(_ arguments: [String], onLine: (@Sendable (String) -> Void)? = nil) async throws -> LegendaryResult {
        guard FileManager.default.isExecutableFile(atPath: executable.path) else { throw LegendaryError.toolMissing }
        try FileManager.default.createDirectory(at: configDirectory, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment()
        process.currentDirectoryURL = configDirectory
        process.standardInput = FileHandle.nullDevice // a prompt fails instead of waiting forever
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        let collector = OutputCollector(onLine: onLine)
        out.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; collector.finish(stdout: true) } else { collector.append(stdout: data) }
        }
        err.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; collector.finish(stdout: false) } else { collector.append(stderr: data) }
        }
        let group = ProcessGroup(process)
        try Task.checkCancellation()
        let status: Int32 = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, Error>) in
                process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
                do { try group.launch() } catch {
                    process.terminationHandler = nil
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: { group.interrupt() }
        try? out.fileHandleForWriting.close(); try? err.fileHandleForWriting.close()
        // A stray child can hold the pipes open for a moment after Legendary exits; don't wait for it long.
        for _ in 0..<20 where !collector.isFinished { try? await Task.sleep(for: .milliseconds(50)) }
        out.fileHandleForReading.readabilityHandler = nil
        err.fileHandleForReading.readabilityHandler = nil
        let (stdout, stderr) = collector.take()
        if Task.isCancelled { throw CancellationError() }
        return LegendaryResult(exitCode: status, stdout: stdout, stderr: LegendaryOutput.clean(String(decoding: stderr, as: UTF8.self)))
    }

    private func checked(_ arguments: [String], onLine: (@Sendable (String) -> Void)? = nil) async throws -> LegendaryResult {
        let result = try await run(arguments, onLine: onLine)
        if let error = result.error { throw error }
        return result
    }

    // MARK: Commands

    /// Reads the saved sign-in without contacting Epic.
    public func status() async throws -> EpicAccountStatus {
        let result = try await run(["status", "--offline", "--json"])
        guard result.exitCode == 0 else { throw result.error ?? .unreadableOutput }
        return try LegendaryJSON.status(result.stdout)
    }

    /// The account's Windows games (contacts Epic).
    public func ownedGames() async throws -> [EpicGame] {
        try LegendaryJSON.games(try await checked(["list", "--json", "--platform", "Windows"]).stdout)
    }

    public func installedGames() async throws -> [EpicInstalledGame] {
        if let result = try? await run(["list-installed", "--json"]), result.exitCode == 0, result.error == nil,
           let games = try? LegendaryJSON.installedGames(result.stdout) {
            return games
        }
        // list-installed needs cached metadata; Legendary's own record is enough to show and launch games.
        let file = configDirectory.appendingPathComponent("installed.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try LegendaryJSON.installedGames(Data(contentsOf: file))
    }

    public func signIn(code: String) async throws {
        guard let code = EpicAuthCode.extract(code) else { throw LegendaryError.invalidCode }
        let result = try await run(["auth", "--code", code])
        if let error = result.error { throw error == .signedOut ? .signInRejected : error }
        guard try await status().isSignedIn else { throw LegendaryError.signInRejected }
    }

    public func signOut() async throws { _ = try await checked(["auth", "--delete"]) }

    /// Installs into `<basePath>/<game folder>`. Optional extras are skipped (only required data is downloaded).
    public func install(appName: String, basePath: URL,
                        progress: @escaping @Sendable (EpicInstallProgress) -> Void) async throws {
        try FileManager.default.createDirectory(at: basePath, withIntermediateDirectories: true)
        try await download(appName, ["-y", "install", appName, "--base-path", basePath.path, "--platform", "Windows", "--skip-sdl"],
                           progress: progress)
    }

    public func update(appName: String, progress: @escaping @Sendable (EpicInstallProgress) -> Void) async throws {
        try await download(appName, ["-y", "update", appName, "--skip-sdl"], progress: progress)
    }

    private func download(_ appName: String, _ arguments: [String],
                          progress: @escaping @Sendable (EpicInstallProgress) -> Void) async throws {
        let tracker = ProgressTracker(progress)
        let result = try await run(arguments) { tracker.consume($0) }
        // Legendary logs some recoverable problems as errors and exits 0 after some failures,
        // so the outcome is judged by its record of installed games.
        try await expect(result, installed: true, appName: appName, otherwise: .notInstalled)
    }

    /// Registers a game that is already on disk (for example one installed by Epic's launcher).
    public func importGame(appName: String, folder: URL) async throws {
        let result = try await run(["-y", "import", appName, folder.path, "--platform", "Windows"])
        try await expect(result, installed: true, appName: appName, otherwise: .noGameFiles)
    }

    /// Deletes the game's files.
    public func uninstall(appName: String) async throws {
        let result = try await run(["-y", "uninstall", appName])
        try await expect(result, installed: false, appName: appName, otherwise: .failed(String(localized: "exit code \(Int(result.exitCode))")))
    }

    private func expect(_ result: LegendaryResult, installed: Bool, appName: String, otherwise: LegendaryError) async throws {
        let isInstalled = try await installedGames().contains { $0.appName == appName }
        if result.exitCode == 0 && isInstalled == installed { return }
        throw result.error ?? otherwise
    }

    /// Signs in to Epic for the game and returns how to start it. Sippy runs it with Wine itself,
    /// because `legendary launch` starts the game and exits, which would leave nothing to track or stop.
    public func launchParameters(appName: String, wine: URL, prefix: URL) async throws -> EpicLaunchParameters {
        let result = try await run(["launch", appName, "--json", "--wine", wine.path, "--wine-prefix", prefix.path])
        guard result.exitCode == 0, let parameters = try? LegendaryJSON.launchParameters(result.stdout) else {
            throw result.error ?? .unreadableOutput
        }
        return parameters
    }
}

// MARK: - Process plumbing

private final class OutputCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var stdout = Data(), stderr = Data(), partial = Data()
    private var finishedOut = false, finishedErr = false
    private let onLine: (@Sendable (String) -> Void)?
    init(onLine: (@Sendable (String) -> Void)?) { self.onLine = onLine }

    func append(stdout data: Data) { lock.withLock { stdout.append(data) } }
    func append(stderr data: Data) {
        let lines: [String] = lock.withLock {
            stderr.append(data)
            guard onLine != nil else { return [] }
            partial.append(data)
            var lines: [String] = []
            // Progress lines end in "\n"; carriage returns are treated as line ends too.
            while let end = partial.firstIndex(where: { $0 == 0x0A || $0 == 0x0D }) {
                lines.append(String(decoding: partial[partial.startIndex..<end], as: UTF8.self))
                partial.removeSubrange(partial.startIndex...end)
            }
            return lines
        }
        if let onLine { lines.filter { !$0.isEmpty }.forEach(onLine) }
    }
    func finish(stdout isStdout: Bool) { lock.withLock { if isStdout { finishedOut = true } else { finishedErr = true } } }
    var isFinished: Bool { lock.withLock { finishedOut && finishedErr } }
    func take() -> (Data, Data) { lock.withLock { (stdout, stderr) } }
}

private final class ProgressTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var progress = EpicInstallProgress()
    private let report: @Sendable (EpicInstallProgress) -> Void
    init(_ report: @escaping @Sendable (EpicInstallProgress) -> Void) { self.report = report }
    func consume(_ line: String) {
        let changed: EpicInstallProgress? = lock.withLock { progress.consume(line) ? progress : nil }
        if let changed { report(changed) }
    }
}

/// Foundation starts each child in its own process group (pgid == pid), which lets Sippy signal
/// Legendary together with its download workers.
private final class ProcessGroup: @unchecked Sendable {
    private let process: Process
    private let lock = NSLock()
    private var launched = false, cancelled = false
    init(_ process: Process) { self.process = process }

    func launch() throws {
        try lock.withLock {
            if cancelled { throw CancellationError() }
            try process.run(); launched = true
        }
    }

    /// SIGINT first (Legendary saves its resume data), then SIGTERM and SIGKILL if it doesn't stop.
    func interrupt() {
        let pid: pid_t? = lock.withLock {
            cancelled = true
            return launched && process.isRunning ? process.processIdentifier : nil
        }
        guard let pid, pid > 0 else { return }
        Self.signalGroup(pid, SIGINT)
        DispatchQueue.global().asyncAfter(deadline: .now() + 10) { [process] in
            if process.isRunning { Self.signalGroup(pid, SIGTERM) }
            DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
                if process.isRunning { Self.signalGroup(pid, SIGKILL) }
            }
        }
    }

    private static func signalGroup(_ pid: pid_t, _ signal: Int32) {
        // Only signal the group if Legendary still leads it, so an unrelated group is never hit.
        if getpgid(pid) == pid { kill(-pid, signal) } else { kill(pid, signal) }
    }
}
