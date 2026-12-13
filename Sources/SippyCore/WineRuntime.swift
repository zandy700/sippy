import Foundation
import Darwin

public struct WineInvocation: Sendable {
    public let executable: URL
    public let arguments: [String]
    public let environment: [String: String]
    public let workingDirectory: URL?

    /// The same invocation with `extra` added to its environment (`extra` wins).
    public func adding(environment extra: [String: String]) -> WineInvocation {
        WineInvocation(executable: executable, arguments: arguments,
                       environment: environment.merging(extra) { _, new in new }, workingDirectory: workingDirectory)
    }
}

public struct WineRuntime: Sendable {
    public let executable: URL
    public init(selection: URL) throws {
        let fm = FileManager.default
        let options = [selection, selection.appendingPathComponent("Contents/Resources/wine/bin/wine"),
                       selection.appendingPathComponent("bin/wine"), selection.appendingPathComponent("wine")]
        guard let candidate = options.first(where: { url in
            var dir: ObjCBool = false
            return ["wine", "wine64"].contains(url.lastPathComponent) && fm.fileExists(atPath: url.path, isDirectory: &dir) && !dir.boolValue && fm.isExecutableFile(atPath: url.path)
        }) else { throw BottleError.invalidRuntime }
        executable = candidate.resolvingSymlinksInPath()
    }
    public func invocation(prefix: URL, arguments: [String], workingDirectory: URL? = nil,
                           inherited: [String: String] = ProcessInfo.processInfo.environment) -> WineInvocation {
        // Windows programs need user, locale, and display settings, not host credentials
        // or another wrapper's loader and bottle selection. Unknown keys stay on the host.
        let allowed = Set(["HOME", "USER", "LOGNAME", "TMPDIR", "PATH", "LANG", "LANGUAGE", "TZ",
                           "DISPLAY", "XAUTHORITY", "__CF_USER_TEXT_ENCODING"])
        var env = inherited.filter { allowed.contains($0.key) || $0.key.hasPrefix("LC_") }
        env["WINEPREFIX"] = prefix.path
        env["WINEARCH"] = "win64"
        env["WINEDEBUG"] = "-all,err+all,warn+all"
        env["MVK_CONFIG_LOG_LEVEL"] = "1"
        let parent = executable.deletingLastPathComponent().path
        env["PATH"] = parent + ":" + (env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
        return WineInvocation(executable: executable, arguments: arguments, environment: env, workingDirectory: workingDirectory)
    }
    public func launch(prefix: URL, file: URL, arguments: [String] = []) throws -> WineInvocation {
        guard FileManager.default.fileExists(atPath: file.path), ["exe", "msi"].contains(file.pathExtension.lowercased()) else {
            throw BottleError.invalidExecutable
        }
        let args = file.pathExtension.lowercased() == "msi" ? ["msiexec", "/i", file.path] + arguments : [file.path] + arguments
        return invocation(prefix: prefix, arguments: args, workingDirectory: file.deletingLastPathComponent())
    }
}

public struct ProcessResult: Sendable {
    public let exitCode: Int32
    public let logURL: URL
}

public enum WineRunner {
    public static func isOperationLocked(_ url: URL) throws -> Bool {
        let fd = Darwin.open(url.path, O_CREAT | O_RDWR, mode_t(0o600))
        guard fd >= 0 else { throw CocoaError(.fileReadNoPermission) }
        defer { Darwin.close(fd) }
        if flock(fd, LOCK_EX | LOCK_NB) != 0 { return true }
        flock(fd, LOCK_UN)
        return false
    }

    /// Holds the lock through the process and any requested prefix readiness check.
    public static func run(_ invocation: WineInvocation, logURL: URL, lockURL: URL,
                           readinessPrefix: URL? = nil, readinessTimeout: TimeInterval = 10) async throws -> ProcessResult {
        let fd = Darwin.open(lockURL.path, O_CREAT | O_RDWR, mode_t(0o600))
        guard fd >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { Darwin.close(fd); throw BottleError.busy }
        defer { flock(fd, LOCK_UN); Darwin.close(fd) }
        _ = FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let output = try FileHandle(forWritingTo: logURL)
        defer { try? output.close() }
        let task = Process()
        task.executableURL = invocation.executable
        task.arguments = invocation.arguments
        task.environment = invocation.environment
        task.currentDirectoryURL = invocation.workingDirectory
        task.standardOutput = output; task.standardError = output
        let code: Int32 = try await withCheckedThrowingContinuation { continuation in
            task.terminationHandler = { child in continuation.resume(returning: child.terminationStatus) }
            do { try task.run() } catch { task.terminationHandler = nil; continuation.resume(throwing: error) }
        }
        if code == 0, let prefix = readinessPrefix {
            let deadline = ContinuousClock.now.advanced(by: .seconds(max(0, readinessTimeout)))
            while !isPrefixReady(prefix), ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(100))
            }
            guard isPrefixReady(prefix) else { throw BottleError.uninitialized }
        }
        return ProcessResult(exitCode: code, logURL: logURL)
    }

    private static func isPrefixReady(_ prefix: URL) -> Bool {
        let fm = FileManager.default
        var registryIsDirectory: ObjCBool = false
        var driveIsDirectory: ObjCBool = false
        return fm.fileExists(atPath: prefix.appendingPathComponent("system.reg").path, isDirectory: &registryIsDirectory)
            && !registryIsDirectory.boolValue
            && fm.fileExists(atPath: prefix.appendingPathComponent("drive_c").path, isDirectory: &driveIsDirectory)
            && driveIsDirectory.boolValue
    }
}
