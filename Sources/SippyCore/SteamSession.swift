import Darwin
import Foundation

public enum SteamSession {
    private enum QuitError: LocalizedError {
        case starting, stillRunning

        var errorDescription: String? {
            switch self {
            case .starting: return "Steam is still starting. Try Quit Steam again once the client opens."
            case .stillRunning: return "Steam is still open. Close any running Steam game and check for a confirmation in Steam, then try Quit Steam again."
            }
        }
    }

    private struct Processes {
        var client: [Int32] = []
        var helpers: [Int32] = []
        var isEmpty: Bool { client.isEmpty && helpers.isEmpty }
    }

    /// Requests a normal Steam exit, then verifies that this bottle's client and helpers are gone.
    public static func quit(runtime: WineRuntime, prefix: URL, client: URL, logURL: URL,
                            pendingLaunchLock: URL? = nil) async throws {
        let drive = prefix.appendingPathComponent("drive_c").resolvingSymlinksInPath().path
        let executable = client.resolvingSymlinksInPath()
        guard executable.lastPathComponent.lowercased() == "steam.exe", executable.path.hasPrefix(drive + "/") else {
            throw BottleError.invalidExecutable
        }
        var initial = try processes(in: drive, client: executable)
        if let pendingLaunchLock {
            let deadline = ContinuousClock.now.advanced(by: .seconds(8))
            while initial.client.isEmpty, try WineRunner.isOperationLocked(pendingLaunchLock) {
                guard ContinuousClock.now < deadline else { throw QuitError.starting }
                try await Task.sleep(for: .milliseconds(500))
                initial = try processes(in: drive, client: executable)
            }
        }
        guard !initial.isEmpty else { return }

        var shutdown: Process?
        if !initial.client.isEmpty {
            let invocation = try runtime.launch(prefix: prefix, file: client, arguments: ["-shutdown"])
            _ = FileManager.default.createFile(atPath: logURL.path, contents: nil)
            let log = try FileHandle(forWritingTo: logURL)
            defer { try? log.close() }
            let task = Process()
            task.executableURL = invocation.executable
            task.arguments = invocation.arguments
            task.environment = invocation.environment
            task.currentDirectoryURL = invocation.workingDirectory
            task.standardInput = FileHandle.nullDevice
            task.standardOutput = log
            task.standardError = log
            try task.run()
            shutdown = task
        }

        // Steam may still be saving or closing its web processes after accepting the request.
        let deadline = ContinuousClock.now.advanced(by: .seconds(45))
        var clientGoneSince: ContinuousClock.Instant?
        var requestedHelperExit = Set<Int32>()
        while ContinuousClock.now < deadline {
            let current = try processes(in: drive, client: executable)
            if current.client.isEmpty {
                let now = ContinuousClock.now
                let goneSince = clientGoneSince ?? now
                clientGoneSince = goneSince
                if current.isEmpty && now - goneSince >= .seconds(2) { return }
                if now - goneSince >= .seconds(5) {
                    // Only Steam helpers with an executable mapped from this bottle can reach here.
                    for pid in current.helpers where requestedHelperExit.insert(pid).inserted {
                        kill(pid, SIGTERM)
                    }
                }
            } else {
                clientGoneSince = nil
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        // The shutdown command is a separate process from the Steam client.
        if let shutdown, shutdown.isRunning {
            shutdown.terminate()
        }
        throw QuitError.stillRunning
    }

    private static func processes(in drive: String, client: URL) throws -> Processes {
        let table = try output("/bin/ps", ["-axo", "pid=,uid=,state=,comm="])
        let uid = String(getuid())
        var matches = Processes()
        for row in table.split(separator: "\n") {
            let fields = row.split(maxSplits: 3, whereSeparator: \.isWhitespace)
            guard fields.count == 4, fields[1] == uid, !fields[2].hasPrefix("Z"), let pid = Int32(fields[0]) else {
                continue
            }
            let name = fields[3].replacingOccurrences(of: "\\", with: "/").split(separator: "/").last?.lowercased()
            let isClient = name == "steam.exe"
            guard isClient || name == "steamwebhelper.exe" || name == "steamservice.exe"
                    || name == "gameoverlayui.exe", let name else { continue }

            let command = String(fields[3])
            let owned: Bool
            if isClient && command == client.path {
                owned = true
            } else {
                let files = try output("/usr/sbin/lsof", ["-nP", "-p", String(pid), "-Fn"], allowMissing: true)
                owned = files.split(separator: "\n").contains {
                    $0.hasPrefix("n" + drive + "/") && $0.lowercased().hasSuffix("/" + name)
                }
            }
            if owned {
                if isClient { matches.client.append(pid) }
                else { matches.helpers.append(pid) }
            }
        }
        return matches
    }

    private static func output(_ path: String, _ arguments: [String], allowMissing: Bool = false) throws -> String {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = arguments
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        try task.run()
        let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0 || (allowMissing && task.terminationStatus == 1) else {
            throw CocoaError(.fileReadUnknown)
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
