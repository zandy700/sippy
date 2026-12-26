import Darwin
import Foundation

/// Keeps Wine's logs from filling the disk. A program that loses wineserver can repeat one error
/// without pause: one such log reached 139 GB in a day.
public enum WineLog {
    public static let limit = 50_000_000
    public static let keptAtEachEnd = 10_000_000
    public static let keptLogs = 20

    /// Opens a new log for a child process. Appending matters: after the file is shortened, a running
    /// program carries on at the new end instead of its old offset.
    public static func create(_ url: URL) throws -> FileHandle {
        let fd = Darwin.open(url.path, O_WRONLY | O_CREAT | O_TRUNC | O_APPEND | O_CLOEXEC, mode_t(0o644))
        guard fd >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        return FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    // MARK: Size

    /// Shortens a log over `limit` to its beginning and its most recent part. Lines written during
    /// the moment this takes may be lost.
    @discardableResult
    public static func shorten(_ url: URL, limit: Int = limit, keeping kept: Int = keptAtEachEnd) throws -> Bool {
        let fd = Darwin.open(url.path, O_RDWR | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw CocoaError(.fileReadNoPermission) }
        defer { Darwin.close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0 else { throw CocoaError(.fileReadUnknown) }
        // Space on disk, not length: a log from an older Sippy can be long but mostly empty.
        guard Int(info.st_blocks) * 512 > limit, Int(info.st_size) > kept * 2 else { return false }
        var head = read(fd, at: 0, count: kept)
        if let end = head.lastIndex(of: 0x0A) { head = head.prefix(through: end) }
        var tail = read(fd, at: Int(info.st_size) - kept, count: kept)
        if let start = tail.firstIndex(of: 0x0A) { tail = tail.suffix(from: tail.index(after: start)) }
        guard ftruncate(fd, off_t(head.count)) == 0 else { throw CocoaError(.fileWriteUnknown) }
        let output = Darwin.open(url.path, O_WRONLY | O_APPEND | O_NOFOLLOW | O_CLOEXEC)
        guard output >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        let handle = FileHandle(fileDescriptor: output, closeOnDealloc: true)
        try handle.write(contentsOf: Data("\n[Sippy removed the middle of this log to save disk space]\n\n".utf8) + tail)
        return true
    }

    private static func read(_ fd: Int32, at offset: Int, count: Int) -> Data {
        var data = Data(count: count)
        let length = data.withUnsafeMutableBytes { pread(fd, $0.baseAddress, count, off_t(offset)) }
        return Data(data.prefix(max(0, length)))
    }

    /// Programs can outlive Sippy, so each log also gets a small shell process that empties it if it
    /// passes twice the limit, and exits once nothing has the log open.
    public static func startGuard(for url: URL, limit: Int = limit * 2, interval: Int = 5) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", """
        n=0
        while sleep "$3" && [ -f "$1" ]; do
          if [ $((n % 12)) -eq 0 ]; then /usr/sbin/lsof -t -- "$1" >/dev/null 2>&1 || exit 0; fi
          n=$((n + 1))
          blocks=$(/usr/bin/stat -f %b "$1") || exit 0
          if [ $((blocks * 512)) -gt "$2" ]; then
            echo "[Sippy emptied this log to save disk space]" > "$1"
          fi
        done
        """, "sippy-log-guard", url.path, String(limit), String(interval)]
        task.environment = ["PATH": "/usr/bin:/bin"]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
    }

    // MARK: Old logs

    /// Logs with the names `BottleStore.logURL` gives them, newest first. Other files are left alone.
    public static func logs(in folder: URL) -> [URL] {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        return files.compactMap { url -> (URL, Date)? in
            let name = url.deletingPathExtension().lastPathComponent
            guard url.pathExtension == "log", name.count == 73, UUID(uuidString: String(name.prefix(36))) != nil,
                  UUID(uuidString: String(name.suffix(36))) != nil,
                  let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
                  let date = values.contentModificationDate else { return nil }
            return (url, date)
        }.sorted { $0.1 > $1.1 }.map(\.0)
    }

    /// Deletes all but the newest logs. One that changed in the last day or is still open stays:
    /// deleting an open log would hide it while it keeps using space.
    public static func removeOld(in folder: URL, keeping count: Int = keptLogs, now: Date = Date()) {
        for url in logs(in: folder).dropFirst(count) {
            guard let changed = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date,
                  now.timeIntervalSince(changed) > 86_400, writers(of: url)?.isEmpty == true else { continue }
            try? FileManager.default.removeItem(at: url)
        }
    }

    // MARK: Stuck programs

    /// Whether the log's end is only Wine's "wineserver is gone" error (Mach's invalid destination port).
    public static func showsLostServer(_ url: URL) -> Bool {
        let fd = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0 else { return false }
        let count = min(65_536, Int(info.st_size))
        let lines = String(decoding: read(fd, at: Int(info.st_size) - count, count: count), as: UTF8.self)
            .split(separator: "\n").dropFirst().dropLast()
        let lost = lines.filter { $0.contains(":err:sync:server_") && $0.contains("Failed to send server") && $0.hasSuffix("0x10000003") }
        return lines.count >= 200 && lost.count * 100 >= lines.count * 95
    }

    /// Processes other than Sippy that have the log open for writing, or nil if that can't be checked.
    public static func writers(of url: URL) -> [Int32]? {
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        task.arguments = ["-nP", "-Fpa", "--", url.path]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        // Not waitUntilExit(): called from async code, it can miss the exit and never return.
        let exited = DispatchSemaphore(value: 0)
        task.terminationHandler = { _ in exited.signal() }
        do { try task.run() } catch { return nil }
        let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
        guard exited.wait(timeout: .now() + 10) == .success else { return nil }
        // lsof exits with 1 when nothing has the file open.
        guard task.terminationReason == .exit, [0, 1].contains(task.terminationStatus) else { return nil }
        var found: [Int32] = [], pid: Int32 = 0
        for line in String(decoding: bytes, as: UTF8.self).split(separator: "\n") {
            if line.hasPrefix("p") { pid = Int32(line.dropFirst()) ?? 0 }
            if line == "aw" || line == "au", pid > 1, pid != getpid(), !found.contains(pid) { found.append(pid) }
        }
        return found
    }

    /// Stops the programs writing to a log. `wineserver -k` can't: the server they need is gone.
    public static func stopWriters(of url: URL, grace: Duration = .seconds(3)) async {
        for pid in writers(of: url) ?? [] { kill(pid, SIGTERM) }
        try? await Task.sleep(for: grace)
        for pid in writers(of: url) ?? [] { kill(pid, SIGKILL) }
    }

    // MARK: Watching

    /// Looks after a log folder until cancelled. `stopped` is called after a stuck program was stopped.
    public static func watch(_ folder: URL, interval: Duration = .seconds(3), limit: Int = limit,
                             keeping kept: Int = keptAtEachEnd, stopping: @Sendable (URL) async -> Void,
                             stopped: @Sendable (URL) async -> Void) async {
        var sizes: [URL: Int] = [:], suspects: Set<URL> = []
        removeOld(in: folder)
        while !Task.isCancelled {
            var current: [URL: Int] = [:], stillSuspect: Set<URL> = []
            for url in logs(in: folder) {
                let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int) ?? 0
                current[url] = size
                // Only a log that keeps growing, with nothing but that error at two checks in a row.
                if let before = sizes[url], before != size, showsLostServer(url) {
                    if suspects.contains(url) {
                        await stopping(url)
                        await stopWriters(of: url)
                        await stopped(url)
                    } else { stillSuspect.insert(url) }
                }
                if (try? shorten(url, limit: limit, keeping: kept)) == true { current[url] = 0 }
            }
            sizes = current; suspects = stillSuspect
            try? await Task.sleep(for: interval)
        }
    }
}
