import CryptoKit
import Foundation
import Darwin
import SippyCore

struct CheckFailure: Error, CustomStringConvertible { let description: String }
func expect(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
    if try !condition() { throw CheckFailure(description: message) }
}
func expectThrows(_ message: String, _ action: () throws -> Void) throws {
    do { try action() } catch { return }
    throw CheckFailure(description: message)
}

@main struct CoreChecks {
    static func main() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("SippyChecks-\(UUID())")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let executable = root.appendingPathComponent("wine")
        try "#!/bin/sh\nprintf '%s\\n' \"$@\"\nexit 7\n".write(to: executable, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)

        let apps = CatalogApp.popular
        try expect(Set(apps.map(\.id)) == Set(["battlenet", "ea", "epic", "gog", "quicken", "rockstar", "steam", "ubisoft"]) && apps.count == 8, "Catalog does not contain exactly the eight requested applications")
        try expect(apps.allSatisfy { $0.downloadPage.scheme == "https" && $0.downloadPage.host != nil }, "A catalog entry has no HTTPS publisher link")
        try expect(apps.compactMap(\.installer).allSatisfy { $0.url.scheme == "https" && ["exe", "msi"].contains(URL(fileURLWithPath: $0.filename).pathExtension) }, "A direct installer has an invalid URL or filename")
        for app in apps { _ = try BottleStore.validateName(app.suggestedBottleName) }
        print("PASS: all eight requested catalog entries and publisher URLs")

        let ubisoft = apps.first { $0.id == "ubisoft" }!
        try expect(ubisoft.arguments(adding: []) == ["--in-process-gpu"], "Ubisoft Connect no longer keeps its compositor in-process")
        try expect(ubisoft.arguments(adding: ["-x", "--in-process-gpu"]) == ["-x", "--in-process-gpu"], "Saved arguments were dropped or the flag was duplicated")
        try expect(apps.filter { $0.id != "ubisoft" }.allSatisfy { $0.arguments(adding: ["-a"]) == ["-a"] }, "Another app gained unexpected launch arguments")
        let ubiPrefix = root.appendingPathComponent("ubi-prefix")
        let ubiDir = ubiPrefix.appendingPathComponent("drive_c/Program Files (x86)/Ubisoft/Ubisoft Game Launcher")
        try fm.createDirectory(at: ubiDir, withIntermediateDirectories: true)
        for name in ["UbisoftConnect.exe", "upc.exe"] { try Data().write(to: ubiDir.appendingPathComponent(name)) }
        try expect(ubisoft.installedExecutable(in: ubiPrefix)?.lastPathComponent == "upc.exe", "Ubisoft Connect does not open upc.exe, so its launch flag would be lost")
        let lastStub = ubiDir.appendingPathComponent("UbisoftConnect.exe").path
        try expect(ubisoft.installedExecutable(in: ubiPrefix, lastExecutable: lastStub)?.lastPathComponent == "upc.exe", "A bottle that last ran UbisoftConnect.exe still opens the stub, which drops the launch flag")
        print("PASS: Ubisoft Connect opens upc.exe with an in-process compositor")

        for name in ["", "  ", "../Steam", "a/b", "a\\b", "$(touch x)", String(repeating: "a", count: 61)] {
            try expectThrows("Unsafe bottle name accepted: \(name)") { _ = try BottleStore.validateName(name) }
        }
        try expect(try BottleStore.validateName("  Steam library  ") == "Steam library", "Valid name was not trimmed")
        try expect(try BottleStore.validateName("游戏") == "游戏", "Unicode names rejected")
        print("PASS: valid names, Unicode, empty names and traversal counterexamples")

        let store = BottleStore(root: root.appendingPathComponent("Data"))
        var bottle = try store.create(name: "Steam", appID: "steam", runtime: executable)
        try expect(bottle.state == .creating, "A new bottle was incorrectly marked ready")
        try expect(store.prefix(bottle.id).path.hasPrefix(store.bottlesRoot.path + "/"), "Prefix escaped the bottle root")
        try expectThrows("Case-insensitive duplicate name was accepted") { _ = try store.create(name: " steam ", appID: nil, runtime: executable) }
        bottle.state = .ready; try store.save(bottle)
        try expect(try store.load().first?.state == .ready, "Bottle state did not survive reload")
        bottle.lastExecutable = "client.exe"
        bottle.lastArguments = ["--disable-gpu", "one two", "$(touch never)"]
        try store.save(bottle)
        try expect(try store.load().first?.lastArguments == bottle.lastArguments, "Saved launcher arguments changed on reload")
        let encoded = try JSONEncoder().encode(bottle)
        var legacy = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        legacy.removeValue(forKey: "lastArguments")
        let oldBottle = try JSONDecoder().decode(Bottle.self, from: JSONSerialization.data(withJSONObject: legacy))
        try expect(oldBottle.lastArguments == nil && oldBottle.lastExecutable == "client.exe", "Existing bottles without launcher arguments no longer load")
        let steam = apps.first { $0.id == "steam" }!
        let prefix = store.prefix(bottle.id)
        let client = prefix.appendingPathComponent("drive_c/Program Files (x86)/Steam/steam.exe").standardizedFileURL
        let installer = root.appendingPathComponent("SteamSetup.exe")
        try Data().write(to: installer)
        try expect(steam.installedExecutable(in: prefix, lastExecutable: installer.path) == nil, "A previously run installer was mistaken for Steam")
        try fm.createDirectory(at: client.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: client)
        try expect(steam.installedExecutable(in: prefix, lastExecutable: installer.path)?.path == client.resolvingSymlinksInPath().path, "The installed launcher could not be found after running its installer")
        try fm.removeItem(at: client)
        try fm.createSymbolicLink(at: client, withDestinationURL: installer)
        try expect(steam.installedExecutable(in: prefix) == nil, "A launcher symlink outside its bottle was accepted")
        print("PASS: isolated prefix, duplicate rejection, persistent bottle state")

        let runtime = try WineRuntime(selection: executable)
        let outsideSteam = root.appendingPathComponent("steam.exe")
        try Data().write(to: outsideSteam)
        let shutdownLog = root.appendingPathComponent("shutdown.log")
        do {
            try await SteamSession.quit(runtime: runtime, prefix: store.prefix(bottle.id), client: outsideSteam, logURL: shutdownLog)
            throw CheckFailure(description: "Accepted a Steam executable outside the selected bottle")
        } catch BottleError.invalidExecutable {}
        try expect(!fm.fileExists(atPath: shutdownLog.path), "Out-of-bottle Steam shutdown started a process")
        let args = ["sample.exe", "$(touch never)", "one two", "--x; echo nope"]
        let call = runtime.invocation(prefix: store.prefix(bottle.id), arguments: args,
                                      inherited: ["CX_BOTTLE": "private", "WINEPREFIX": "/other", "WINEDLLPATH": "bad", "DYLD_LIBRARY_PATH": "bad", "PYTHONPATH": "bad", "HOME": root.path,
                                                  "AI_GATEWAY_API_KEY": "test-only-secret", "CUSTOM_AUTH_SECRET": "test-only-secret", "SSH_AUTH_SOCK": "/private/test-agent.sock", "LANG": "en_US.UTF-8", "LC_CTYPE": "UTF-8", "PATH": "/test/bin"])
        try expect(call.arguments == args, "Command arguments were changed")
        try expect(call.environment["WINEPREFIX"] == store.prefix(bottle.id).path, "An inherited prefix overrode the bottle")
        for key in ["CX_BOTTLE", "WINEDLLPATH", "DYLD_LIBRARY_PATH", "PYTHONPATH", "AI_GATEWAY_API_KEY", "CUSTOM_AUTH_SECRET", "SSH_AUTH_SOCK"] { try expect(call.environment[key] == nil, "Unrelated host variable reached Wine: \(key)") }
        try expect(call.environment["HOME"] == root.path && call.environment["LANG"] == "en_US.UTF-8" && call.environment["LC_CTYPE"] == "UTF-8", "Required user or locale settings were lost")
        try expect(call.environment["PATH"] == executable.deletingLastPathComponent().path + ":/test/bin", "Runtime PATH did not preserve the inherited search path")
        let file = root.appendingPathComponent("Installer with spaces.msi"); try Data().write(to: file)
        try expect(try runtime.launch(prefix: root, file: file).arguments == ["msiexec", "/i", file.path], "MSI command is incorrect")
        try expectThrows("Missing Windows executable accepted") { _ = try runtime.launch(prefix: root, file: root.appendingPathComponent("missing.exe")) }
        try expectThrows("Missing runtime accepted") { _ = try WineRuntime(selection: root.appendingPathComponent("missing")) }
        try expectThrows("Unrelated executable accepted as Wine") { _ = try WineRuntime(selection: URL(fileURLWithPath: "/bin/sh")) }
        print("PASS: runtime validation, MSI routing, literal arguments and environment isolation")

        let log = root.appendingPathComponent("run.log")
        let lock = root.appendingPathComponent("operation.lock")
        let result = try await WineRunner.run(runtime.invocation(prefix: root, arguments: ["one two", "$(touch never)"]), logURL: log, lockURL: lock)
        try expect(result.exitCode == 7, "Nonzero exit status was hidden")
        try expect(try String(contentsOf: log) == "one two\n$(touch never)\n", "Captured process output differs")
        try expect(!fm.fileExists(atPath: root.appendingPathComponent("never").path), "Host shell substitution occurred")
        print("PASS: real subprocess output, failure code and command-injection counterexample")

        let fd = Darwin.open(lock.path, O_RDWR)
        guard fd >= 0 else { throw CheckFailure(description: "Could not open test lock") }
        defer { flock(fd, LOCK_UN); Darwin.close(fd) }
        try expect(flock(fd, LOCK_EX | LOCK_NB) == 0, "Could not acquire test lock")
        try expect(try WineRunner.isOperationLocked(lock), "Live operation was incorrectly classified as interrupted")
        do {
            _ = try await WineRunner.run(call, logURL: root.appendingPathComponent("blocked.log"), lockURL: lock)
            throw CheckFailure(description: "Concurrent bottle operation was allowed")
        } catch BottleError.busy { }
        try expect(!fm.fileExists(atPath: root.appendingPathComponent("blocked.log").path), "A locked operation launched anyway")
        flock(fd, LOCK_UN)
        try expect(try !WineRunner.isOperationLocked(lock), "An idle bottle was incorrectly classified as busy")
        print("PASS: overlapping operation refused before launching a child")

        try expect(InstallerFile.resolve(file.path) == file, "An installer path with spaces was rejected")
        try expect(InstallerFile.resolve(file.absoluteString) == file, "A local file URL was rejected")
        let directory = root.appendingPathComponent("Not a file.exe")
        try fm.createDirectory(at: directory, withIntermediateDirectories: false)
        for invalid in ["", "relative.exe", "https://example.com/installer.exe", directory.path, root.appendingPathComponent("missing.exe").path, log.path] {
            try expect(InstallerFile.resolve(invalid) == nil, "Invalid installer input was accepted: \(invalid)")
        }
        try Data("<html>".utf8).write(to: installer)
        try expect(try !InstallerFile.matchesWindowsFormat(installer, filename: "SteamSetup.exe"), "An HTML response was accepted as an installer")
        try Data([0x4D, 0x5A, 0, 0, 0, 0, 0, 0]).write(to: installer)
        try expect(try InstallerFile.matchesWindowsFormat(installer, filename: "SteamSetup.exe"), "The Windows executable format was not recognized")
        try expect(try !InstallerFile.matchesWindowsFormat(installer, filename: "setup.msi"), "An executable header was accepted as an MSI")
        try Data([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]).write(to: file)
        try expect(try InstallerFile.matchesWindowsFormat(file, filename: "setup.msi"), "The MSI container format was not recognized")
        print("PASS: installer path and file URL, with remote/missing/directory counterexamples")

        let setup = root.appendingPathComponent("Setup")
        try fm.createDirectory(at: setup, withIntermediateDirectories: false)
        let setupWine = setup.appendingPathComponent("wine")
        try "#!/bin/sh\nexit 0\n".write(to: setupWine, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: setupWine.path)
        let setupRuntime = try WineRuntime(selection: setupWine)
        let setupPrefix = setup.appendingPathComponent("prefix")
        let setupLock = setup.appendingPathComponent("operation.lock")
        let writer = Task {
            try await Task.sleep(for: .milliseconds(200))
            try expect(try WineRunner.isOperationLocked(setupLock), "Prefix readiness wait released the operation lock")
            try fm.createDirectory(at: setupPrefix.appendingPathComponent("drive_c"), withIntermediateDirectories: true)
            try Data().write(to: setupPrefix.appendingPathComponent("system.reg"))
        }
        let setupResult = try await WineRunner.run(setupRuntime.invocation(prefix: setupPrefix, arguments: []),
                                                  logURL: setup.appendingPathComponent("setup.log"), lockURL: setupLock,
                                                  readinessPrefix: setupPrefix, readinessTimeout: 2)
        try await writer.value
        try expect(setupResult.exitCode == 0, "Delayed prefix initialization failed")
        try expect(try !WineRunner.isOperationLocked(setupLock), "Completed prefix initialization retained its lock")
        let malformedPrefix = setup.appendingPathComponent("malformed")
        try fm.createDirectory(at: malformedPrefix.appendingPathComponent("system.reg"), withIntermediateDirectories: true)
        try Data().write(to: malformedPrefix.appendingPathComponent("drive_c"))
        for invalidPrefix in [setup.appendingPathComponent("missing"), malformedPrefix] {
            do {
                _ = try await WineRunner.run(setupRuntime.invocation(prefix: invalidPrefix, arguments: []),
                                             logURL: setup.appendingPathComponent("invalid.log"), lockURL: setupLock,
                                             readinessPrefix: invalidPrefix, readinessTimeout: 0)
                throw CheckFailure(description: "An incomplete prefix was marked ready")
            } catch BottleError.uninitialized { }
        }
        print("PASS: delayed prefix readiness retains its lock; missing prefixes remain unready")
        try await runtimeInstallerChecks(root: root.appendingPathComponent("RuntimeInstaller"))
        print("All 13 core verification groups passed.")
    }
}

// MARK: - In-app Wine download (no network: fixture archives and an injected fetcher)

/// Minimal ustar writer so fixtures can contain entries `tar -c` would refuse to create.
func tarEntry(_ name: String, type: Character = "0", body: Data = Data(), link: String = "", mode: Int = 0o755) -> Data {
    var header = [UInt8](repeating: 0, count: 512)
    func put(_ text: String, _ offset: Int, _ length: Int) {
        for (index, byte) in Array(text.utf8).prefix(length).enumerated() { header[offset + index] = byte }
    }
    func octal(_ value: Int, _ offset: Int, _ length: Int) { put(String(value, radix: 8).leftPadded(to: length - 1), offset, length - 1) }
    put(name, 0, 100); octal(mode, 100, 8); octal(0, 108, 8); octal(0, 116, 8)
    octal(body.count, 124, 12); octal(1_700_000_000, 136, 12)
    for index in 148..<156 { header[index] = 0x20 }
    header[156] = type.asciiValue!; put(link, 157, 100); put("ustar", 257, 6); put("00", 263, 2)
    put(String(header.reduce(0) { $0 + Int($1) }, radix: 8).leftPadded(to: 6), 148, 6)
    header[154] = 0; header[155] = 0x20
    var data = Data(header) + body
    if body.count % 512 != 0 { data += Data(count: 512 - body.count % 512) }
    return data
}
extension String {
    func leftPadded(to length: Int) -> String { String(repeating: "0", count: max(0, length - count)) + self }
}
func tarArchive(_ entries: [Data]) -> Data { entries.reduce(Data(), +) + Data(count: 1024) }
func sha256Hex(_ file: URL) throws -> String { SHA256.hash(data: try Data(contentsOf: file)).map { String(format: "%02x", $0) }.joined() }

final class FetchCounter: @unchecked Sendable {
    private let lock = NSLock(); private var value = 0
    func increment() { lock.withLock { value += 1 } }
    var count: Int { lock.withLock { value } }
}

func runtimeInstallerChecks(root: URL) async throws {
    let fm = FileManager.default
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    let fixtures = root.appendingPathComponent("fixtures")
    try fm.createDirectory(at: fixtures, withIntermediateDirectories: true)
    let frameworks = RuntimeInstaller.templateFrameworks
    let wineScript = Data("#!/bin/sh\nprintf 'fixture:%s\\n' \"$@\"\n".utf8)
    let engineEntries = [tarEntry("wswine.bundle/", type: "5", mode: 0o777),
                         tarEntry("wswine.bundle/bin/", type: "5", mode: 0o777),
                         tarEntry("wswine.bundle/bin/wine", body: wineScript, mode: 0o4777),
                         tarEntry("wswine.bundle/bin/wineserver", body: Data("#!/bin/sh\nexit 0\n".utf8), mode: 0o777),
                         tarEntry("wswine.bundle/lib/libwine.1.dylib", body: Data("lib".utf8), mode: 0o644),
                         tarEntry("wswine.bundle/lib/libwine.dylib", type: "2", link: "libwine.1.dylib")]
    let drivers = RuntimeInstaller.templateVulkanDrivers
    let templateEntries = [tarEntry("Template-1.0.30.app/Contents/MacOS/Sikarugir", body: Data("#!/bin/sh\n".utf8)),
                           tarEntry(frameworks + "libgnutls.30.dylib", body: Data("gnutls".utf8)),
                           tarEntry(frameworks + "libinotify.0.dylib", body: Data("inotify".utf8)),
                           tarEntry(frameworks + "libz.1.dylib", body: Data("z".utf8)),
                           tarEntry(frameworks + "libz.dylib", type: "2", link: "libz.1.dylib"),
                           tarEntry(frameworks + "libvulkan.1.4.363.dylib", body: Data("loader".utf8)),
                           tarEntry(frameworks + "libvulkan.1.dylib", type: "2", link: "libvulkan.1.4.363.dylib"),
                           tarEntry(frameworks + "libMVK.dylib", body: Data("mvk".utf8)),
                           tarEntry(frameworks + "GStreamer.framework/Versions/1.0/lib/libgstvulkan-1.0.dylib", body: Data("gst".utf8)),
                           tarEntry(drivers + "MoltenVK_icd.json", body: Data("{\"ICD\":{\"library_path\":\"../../../Frameworks/libMVK.dylib\"}}".utf8)),
                           tarEntry("Template-1.0.30.app/Contents/SharedSupport/renderer/d3dmetal/external/libd3dshared.dylib", body: Data("d3d".utf8))]
    // The engine fixture is xz-compressed like the real archive; tar re-reads the raw ustar fixture.
    let rawEngine = fixtures.appendingPathComponent("engine-raw.tar")
    try tarArchive(engineEntries).write(to: rawEngine)
    let engineArchive = fixtures.appendingPathComponent("engine.tar.xz")
    let compress = Process()
    compress.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
    compress.arguments = ["-cJf", engineArchive.path, "@" + rawEngine.path]
    try compress.run(); compress.waitUntilExit()
    try expect(compress.terminationStatus == 0, "Could not build the xz engine fixture")
    let templateArchive = fixtures.appendingPathComponent("template.tar")
    try tarArchive(templateEntries).write(to: templateArchive)

    let fetches = FetchCounter()
    func package(_ file: URL, sha: String? = nil) throws -> RuntimePackage {
        RuntimePackage(filename: file.lastPathComponent, url: URL(string: "https://fixture.invalid/" + file.lastPathComponent)!,
                       sha256: try sha ?? sha256Hex(file), size: Int64(try Data(contentsOf: file).count))
    }
    func localFetch(_ sources: [String: URL]) -> RuntimeInstaller.Fetch {
        return { _, package, destination, progress in
            fetches.increment()
            let source = sources[package.filename]!
            try FileManager.default.copyItem(at: source, to: destination)
            progress(package.size)
        }
    }
    let sources = [engineArchive.lastPathComponent: engineArchive, templateArchive.lastPathComponent: templateArchive]
    func leftovers(_ installer: RuntimeInstaller) -> [String] {
        ((try? fm.contentsOfDirectory(atPath: installer.runtimeRoot.path)) ?? []).filter { $0 != ".install.lock" }
    }

    // Checksum mismatch: nothing is unpacked and the temporary download is removed.
    let mismatch = RuntimeInstaller(dataRoot: root.appendingPathComponent("mismatch"),
                                    engine: try package(engineArchive, sha: String(repeating: "0", count: 64)),
                                    template: try package(templateArchive), checksRosetta: false, fetch: localFetch(sources))
    do { _ = try await mismatch.install(); throw CheckFailure(description: "A checksum mismatch was installed") }
    catch RuntimeInstallError.checksumMismatch(let name) { try expect(name == engineArchive.lastPathComponent, "The wrong archive was blamed") }
    try expect(leftovers(mismatch).isEmpty, "A checksum mismatch left files behind: \(leftovers(mismatch))")
    // A mirror serving different bytes is skipped; the next source with the pinned bytes is used.
    let mirrored = RuntimeInstaller(dataRoot: root.appendingPathComponent("mirrors"),
        engine: RuntimePackage(filename: engineArchive.lastPathComponent,
                               urls: [URL(string: "https://bad.invalid/e")!, URL(string: "https://missing.invalid/e")!, URL(string: "https://good.invalid/e")!],
                               sha256: try sha256Hex(engineArchive), size: Int64(try Data(contentsOf: engineArchive).count)),
        template: try package(templateArchive), checksRosetta: false, fetch: { source, package, destination, progress in
            switch source.host {
            case "bad.invalid": try Data(repeating: 1, count: 16).write(to: destination)
            case "missing.invalid": throw RuntimeInstallError.downloadFailed
            default: try FileManager.default.copyItem(at: sources[package.filename]!, to: destination)
            }
        })
    let mirroredAdapter = try await mirrored.install()
    let provenanceText = try String(contentsOf: mirrored.runtimeDirectory.appendingPathComponent("PROVENANCE.json"), encoding: .utf8)
    try expect(fm.isExecutableFile(atPath: mirroredAdapter.path) && provenanceText.contains("good.invalid") && !provenanceText.contains("bad.invalid"), "Mirror fallback did not record the verified source")
    let plain = RuntimeInstaller(dataRoot: root.appendingPathComponent("plain"),
                                 engine: RuntimePackage(filename: "e.tar.xz", url: URL(string: "http://example.com/e.tar.xz")!, sha256: "", size: 1),
                                 template: try package(templateArchive), checksRosetta: false)
    do { _ = try await plain.install(); throw CheckFailure(description: "A plain HTTP runtime download was accepted") }
    catch RuntimeInstallError.insecureDownload {}
    try expect(leftovers(plain).isEmpty, "A refused download left files behind")
    print("PASS: Wine download checksum mismatch and plain HTTP are refused before anything is unpacked; mismatching mirrors are skipped")

    // Path traversal and escaping links in either archive: refused, nothing installed or written outside.
    let hostile: [(String, Data)] = [
        ("dotdot", tarArchive(engineEntries + [tarEntry("../escape.txt", body: Data("x".utf8))])),
        ("nested-dotdot", tarArchive(engineEntries + [tarEntry("wswine.bundle/../../escape.txt", body: Data("x".utf8))])),
        ("absolute", tarArchive(engineEntries + [tarEntry("/tmp/sippy-escape-\(UUID().uuidString).txt", body: Data("x".utf8))])),
        ("absolute-link", tarArchive(engineEntries + [tarEntry("wswine.bundle/lib/etc", type: "2", link: "/etc")])),
        ("relative-link", tarArchive(engineEntries + [tarEntry("wswine.bundle/lib/up", type: "2", link: "../../../../escape")])),
        ("hard-link", tarArchive(engineEntries + [tarEntry("wswine.bundle/lib/hard", type: "1", link: "../../escape.txt")])),
    ]
    for (label, data) in hostile {
        let archive = fixtures.appendingPathComponent("hostile-\(label).tar")
        try data.write(to: archive)
        let dataRoot = root.appendingPathComponent("hostile-\(label)/data")
        let installer = RuntimeInstaller(dataRoot: dataRoot, engine: try package(archive), template: try package(templateArchive),
                                         checksRosetta: false, fetch: localFetch([archive.lastPathComponent: archive, templateArchive.lastPathComponent: templateArchive]))
        do { _ = try await installer.install(); throw CheckFailure(description: "Unsafe archive entry accepted: \(label)") }
        catch RuntimeInstallError.unsafeArchive {} catch RuntimeInstallError.extractionFailed {}
        try expect(!fm.fileExists(atPath: installer.runtimeDirectory.path) && leftovers(installer).isEmpty, "Unsafe archive left files: \(label)")
        for escaped in [dataRoot.appendingPathComponent("escape.txt"), dataRoot.appendingPathComponent("runtime/escape.txt"),
                        dataRoot.deletingLastPathComponent().appendingPathComponent("escape.txt")] {
            try expect(!fm.fileExists(atPath: escaped.path), "Archive entry escaped the runtime folder: \(label)")
        }
    }
    let globTemplate = fixtures.appendingPathComponent("glob-template.tar")
    try tarArchive(templateEntries + [tarEntry(frameworks + "lib*.dylib", body: Data())]).write(to: globTemplate)
    let glob = RuntimeInstaller(dataRoot: root.appendingPathComponent("glob"), engine: try package(engineArchive), template: try package(globTemplate),
                                checksRosetta: false, fetch: localFetch([engineArchive.lastPathComponent: engineArchive, globTemplate.lastPathComponent: globTemplate]))
    do { _ = try await glob.install(); throw CheckFailure(description: "A wildcard member name was passed to tar") } catch RuntimeInstallError.unsafeArchive {}
    print("PASS: Wine archives with .., absolute, hard-link, wildcard or escaping symlink entries are refused")

    // Success from local fixtures, into a data root whose path needs shell quoting.
    let dataRoot = root.appendingPathComponent("Data Root's $(touch never)")
    let installer = RuntimeInstaller(dataRoot: dataRoot, engine: try package(engineArchive), template: try package(templateArchive),
                                     checksRosetta: false, fetch: localFetch(sources))
    let phases = PhaseRecorder()
    let before = fetches.count
    let adapter = try await installer.install { phases.add($0) }
    try expect(fetches.count == before + 2, "The installer did not fetch both archives once")
    try expect(adapter == installer.adapterURL && adapter.path.hasSuffix("runtime/sikarugir-10.0_8/launch/wine"), "Unexpected adapter path \(adapter.path)")
    try expect(fm.isExecutableFile(atPath: adapter.path) && fm.isExecutableFile(atPath: adapter.deletingLastPathComponent().appendingPathComponent("wineserver").path), "The adapter is not executable")
    try expect(try WineRuntime(selection: adapter).executable.path == adapter.resolvingSymlinksInPath().path, "The adapter is not a valid Wine selection")
    let deps = installer.runtimeDirectory.appendingPathComponent("dependencies/" + frameworks)
    let driver = installer.runtimeDirectory.appendingPathComponent("dependencies/" + drivers + "MoltenVK_icd.json")
    try expect(fm.fileExists(atPath: deps.appendingPathComponent("libvulkan.1.dylib").path) && fm.fileExists(atPath: deps.appendingPathComponent("libMVK.dylib").path), "The Vulkan loader or MoltenVK was not unpacked")
    // The manifest's relative library_path must land on the unpacked MoltenVK.
    try expect(driver.deletingLastPathComponent().appendingPathComponent("../../../Frameworks/libMVK.dylib").standardizedFileURL.path == deps.appendingPathComponent("libMVK.dylib").path && fm.fileExists(atPath: driver.path), "The MoltenVK driver manifest is missing or misplaced")
    try expect(fm.fileExists(atPath: deps.appendingPathComponent("libz.dylib").path), "Template dylib symlinks were not kept")
    for unwanted in ["SharedSupport", "MacOS", "Frameworks/GStreamer.framework"] {
        try expect(!fm.fileExists(atPath: installer.runtimeDirectory.appendingPathComponent("dependencies/Template-1.0.30.app/Contents/" + unwanted).path), "Unneeded template content was unpacked: \(unwanted)")
    }
    let mode = try fm.attributesOfItem(atPath: installer.runtimeDirectory.appendingPathComponent("wswine.bundle/bin/wine").path)[.posixPermissions] as! Int
    try expect(mode & 0o7022 == 0, "Unpacked files kept setuid or group/world write bits: \(String(mode, radix: 8))")
    try expect(fm.fileExists(atPath: installer.runtimeDirectory.appendingPathComponent("PROVENANCE.json").path), "Provenance was not recorded")
    try expect(leftovers(installer) == [RuntimeInstaller.directoryName], "Temporary install files were left: \(leftovers(installer))")
    try expect(!fm.fileExists(atPath: root.appendingPathComponent("never").path) && !fm.fileExists(atPath: "never"), "Data root path was evaluated by a shell")
    // Executing the fixture (never the real runtime) proves the adapter's quoting and library path.
    let probe = Process(); let pipe = Pipe()
    probe.executableURL = adapter; probe.arguments = ["one two", "$(touch never)"]; probe.standardOutput = pipe
    try probe.run(); let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""; probe.waitUntilExit()
    // macOS strips DYLD_* when starting /bin/sh, so the shell fixture can't echo it; check the adapter text instead.
    try expect(output.hasPrefix("fixture:one two\nfixture:$(touch never)\n"), "Adapter output differs: \(output)")
    let adapterText = try String(contentsOf: adapter, encoding: .utf8)
    let quotedDeps = "'" + deps.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    let quotedDriver = "'" + driver.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    try expect(adapterText.contains("export DYLD_FALLBACK_LIBRARY_PATH=" + quotedDeps + "\n") && adapterText.contains("export VK_DRIVER_FILES=" + quotedDriver + "\n") && adapterText.contains("/wswine.bundle/bin/wine' \"$@\""), "Adapter script differs: \(adapterText)")
    let seen = phases.phases
    try expect(seen.first == .preparing && seen.contains(.downloading) && seen.contains(.verifying) && seen.contains(.extracting) && seen.last == .installed, "Progress phases were \(seen)")
    let again = try await installer.install()
    try expect(again == adapter && fetches.count == before + 2, "An installed runtime was downloaded again")
    print("PASS: Wine installs from verified fixtures into a quoted path with an executable adapter and no D3DMetal")

    // Cancelling during the download removes partial files.
    let slow = RuntimeInstaller(dataRoot: root.appendingPathComponent("cancel"), engine: try package(engineArchive), template: try package(templateArchive),
                                checksRosetta: false, fetch: { _, _, destination, _ in
                                    try Data("partial".utf8).write(to: destination)
                                    try await Task.sleep(for: .seconds(30))
                                })
    let pending = Task { try await slow.install() }
    try await Task.sleep(for: .milliseconds(200))
    pending.cancel()
    do { _ = try await pending.value; throw CheckFailure(description: "A cancelled Wine download completed") } catch is CancellationError {}
    try expect(leftovers(slow).isEmpty && !fm.fileExists(atPath: slow.runtimeDirectory.path), "A cancelled Wine download left files: \(leftovers(slow))")
    print("PASS: cancelling a Wine download removes its partial files")
}

final class PhaseRecorder: @unchecked Sendable {
    private let lock = NSLock(); private var values: [RuntimeInstallPhase] = []
    func add(_ progress: RuntimeInstallProgress) { lock.withLock { if values.last != progress.phase { values.append(progress.phase) } } }
    var phases: [RuntimeInstallPhase] { lock.withLock { values } }
}
