import Foundation
import SippyCore

private actor Stops { var urls: [URL] = []; func add(_ url: URL) { urls.append(url) } }

private func writer(_ script: String, to log: URL) throws -> Process {
    let task = Process(), output = try WineLog.create(log)
    task.executableURL = URL(fileURLWithPath: "/bin/sh"); task.arguments = ["-c", script]
    task.standardInput = FileHandle.nullDevice; task.standardOutput = output; task.standardError = output
    try task.run(); try output.close()
    return task
}
private func eventually(_ seconds: Double, _ condition: () throws -> Bool) async throws -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        if try condition() { return true }
        try await Task.sleep(for: .milliseconds(100))
    }
    return try condition()
}

func wineLogChecks(root: URL) async throws {
    let fm = FileManager.default
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    let store = BottleStore(root: root); try store.prepare()
    func size(_ url: URL) -> Int { ((try? fm.attributesOfItem(atPath: url.path))?[.size] as? Int) ?? -1 }
    let lost = "01f4:err:sync:server_register_wait Failed to send server register wait: 0x10000003"

    // Shortening, with a program still writing.
    let long = store.logURL(for: UUID())
    let slow = try writer("echo FIRST; i=0; while [ $i -lt 60000 ]; do echo \"line $i of a long log\"; i=$((i+1)); done; echo LAST; read x < /dev/null; sleep 2; echo AFTER", to: long)
    defer { if slow.isRunning { slow.terminate() } }
    let done1 = try await eventually(20) { try String(contentsOf: long).contains("LAST") }
    try expect(done1, "The test program did not write its log")
    try expect(try !WineLog.shorten(long, limit: 50_000_000, keeping: 100_000), "A log under the limit was shortened")
    try expect(try WineLog.shorten(long, limit: 500_000, keeping: 100_000), "A log over the limit was not shortened")
    let finished = try await eventually(10) { !slow.isRunning }
    try expect(finished, "The test program did not finish")
    let text = try String(contentsOf: long)
    try expect(text.hasPrefix("FIRST\n") && text.contains("LAST\n") && text.hasSuffix("AFTER\n"), "Shortening lost the log's beginning, end or later lines")
    try expect(!text.contains("\0") && size(long) < 250_000, "A shortened log grew back to its old length")

    // The guard that works without Sippy.
    let unattended = store.logURL(for: UUID())
    let runaway = try writer("while :; do echo '\(lost)'; done", to: unattended)
    defer { if runaway.isRunning { runaway.terminate() } }
    WineLog.startGuard(for: unattended, limit: 2_000_000, interval: 1)
    let done2 = try await eventually(15) { size(unattended) > 2_000_000 }
    try expect(done2, "The test loop did not fill its log")
    let done3 = try await eventually(15) { size(unattended) < 2_000_000 && size(unattended) >= 0 }
    try expect(done3, "The guard did not empty a runaway log")
    runaway.terminate()

    // Old logs: only Sippy's own names, only closed ones.
    let folder = root.appendingPathComponent("Old"); try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    let named = (0..<5).map { _ in folder.appendingPathComponent("\(UUID().uuidString)-\(UUID().uuidString).log") }
    let other = folder.appendingPathComponent("my-notes.log")
    let holder = try writer("sleep 30", to: named[4])
    defer { if holder.isRunning { holder.terminate() } }
    for (index, url) in (named + [other]).enumerated() {
        if index != 4 { try Data("x".utf8).write(to: url) }
        try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -200_000 - Double(index))], ofItemAtPath: url.path)
    }
    WineLog.removeOld(in: folder, keeping: 2)
    try expect(named.map { fm.fileExists(atPath: $0.path) } == [true, true, false, false, true], "The wrong old logs were deleted")
    try expect(fm.fileExists(atPath: other.path), "A file that isn't Sippy's log was deleted")
    holder.terminate()

    // Stuck programs are stopped; busy ones and people reading the log are not.
    let stuckLog = store.logURL(for: UUID()), busyLog = store.logURL(for: UUID())
    let stuck = try writer("trap '' TERM; while :; do echo '\(lost)'; done", to: stuckLog)
    let busy = try writer("while :; do echo '01f4:err:sync:other Something else failed: 0x1'; done", to: busyLog)
    let reader = Process(); reader.executableURL = URL(fileURLWithPath: "/usr/bin/tail"); reader.arguments = ["-f", stuckLog.path]
    reader.standardOutput = FileHandle.nullDevice; try reader.run()
    defer { for task in [stuck, busy, reader] where task.isRunning { kill(task.processIdentifier, SIGKILL) } }
    let stops = Stops(), logs = store.logsRoot
    let watch = Task { await WineLog.watch(logs, interval: .milliseconds(300), limit: 5_000_000, keeping: 1_000_000,
                                           stopping: { _ in }, stopped: { await stops.add($0) }) }
    let done4 = try await eventually(20) { !stuck.isRunning }
    try expect(done4, "A program stuck without wineserver was not stopped")
    try await Task.sleep(for: .seconds(4))
    watch.cancel(); await watch.value
    let stopped = await stops.urls.map(\.lastPathComponent)
    try expect(stopped == [stuckLog.lastPathComponent], "Stuck programs were reported wrongly: \(stopped)")
    try expect(busy.isRunning && reader.isRunning, "A program that wasn't stuck, or a log reader, was stopped")
    try expect(size(busyLog) < 60_000_000, "A busy program's log was not kept short")
    print("PASS: Wine logs stay small with or without Sippy; old ones are removed; a program that lost wineserver is stopped")
}
