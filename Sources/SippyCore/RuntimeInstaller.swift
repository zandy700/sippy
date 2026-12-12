import CryptoKit
import Darwin
import Foundation

/// One pinned archive. Its checksum is verified before anything is unpacked, so every
/// source URL (upstream first, then mirrors) must serve exactly the same bytes.
public struct RuntimePackage: Sendable, Equatable {
    public let filename: String
    public let urls: [URL]
    public let sha256: String
    /// Exact size in bytes; downloads that grow past it are stopped.
    public let size: Int64
    public var url: URL { urls[0] }
    public init(filename: String, urls: [URL], sha256: String, size: Int64) {
        precondition(!urls.isEmpty, "A runtime package needs at least one source URL")
        self.filename = filename; self.urls = urls; self.sha256 = sha256.lowercased(); self.size = size
    }
    public init(filename: String, url: URL, sha256: String, size: Int64) {
        self.init(filename: filename, urls: [url], sha256: sha256, size: size)
    }

    public static let sikarugirEngine = RuntimePackage(
        filename: "WS12WineSikarugir10.0_8.tar.xz",
        url: URL(string: "https://github.com/Sikarugir-App/Engines/releases/download/v1.0/WS12WineSikarugir10.0_8.tar.xz")!,
        sha256: "2a6bcf2a3bf13cddf825599b6bc1e3659cbf71e1282c6d77141a92f6ac8d4c68", size: 166_321_980)
    public static let sikarugirTemplate = RuntimePackage(
        // Upstream replaced Template-1.0.11 with 1.0.30 in the same release; 1.0.11 now returns 404.
        filename: "Template-1.0.30.tar.xz",
        url: URL(string: "https://github.com/Sikarugir-App/Template/releases/download/v1.0/Template-1.0.30.tar.xz")!,
        sha256: "addfb59e7eebf19a8a5cd119f968c73c6ab81ef0b3f6b47d4ebc74383e920eca", size: 93_918_968)
}

public enum RuntimeInstallPhase: String, Sendable, Equatable {
    case preparing, downloading, verifying, extracting, finishing, installed, failed

    public var title: String {
        switch self {
        case .preparing: return String(localized: "Preparing to download Wine…")
        case .downloading: return String(localized: "Downloading Wine…")
        case .verifying: return String(localized: "Checking the download…")
        case .extracting: return String(localized: "Unpacking Wine…")
        case .finishing: return String(localized: "Finishing Wine setup…")
        case .installed: return String(localized: "Wine is ready.")
        case .failed: return String(localized: "Wine couldn’t be installed.")
        }
    }
}

public struct RuntimeInstallProgress: Sendable, Equatable {
    public let phase: RuntimeInstallPhase
    public let completedBytes: Int64
    public let totalBytes: Int64
    /// Overall download fraction while downloading; nil while a step has no measurable progress.
    public var fraction: Double? {
        switch phase {
        case .downloading: return totalBytes > 0 ? min(1, Double(completedBytes) / Double(totalBytes)) : nil
        case .installed: return 1
        default: return nil
        }
    }
}

/// What the app shows for an in-app Wine download. `error` is already localized.
public struct RuntimeInstallState: Sendable, Equatable {
    public var phase: RuntimeInstallPhase
    public var fraction: Double?
    public var error: String?
    public init(phase: RuntimeInstallPhase, fraction: Double? = nil, error: String? = nil) {
        self.phase = phase; self.fraction = fraction; self.error = error
    }
    public init(_ progress: RuntimeInstallProgress) { self.init(phase: progress.phase, fraction: progress.fraction) }
    public var isActive: Bool { ![.installed, .failed].contains(phase) }
}

public enum RuntimeInstallError: LocalizedError, Equatable {
    case rosettaMissing, alreadyInstalling, insecureDownload, downloadFailed, unexpectedSize
    case checksumMismatch(String), unsafeArchive(String), extractionFailed(String), missingComponent(String)

    public var errorDescription: String? {
        switch self {
        case .rosettaMissing:
            return String(localized: "Wine needs Rosetta on this Mac. Open Terminal, run “softwareupdate --install-rosetta”, then try again.")
        case .alreadyInstalling: return String(localized: "Wine is already being installed. Wait for it to finish.")
        case .insecureDownload: return String(localized: "The Wine download didn’t use a secure connection, so it was stopped.")
        case .downloadFailed: return String(localized: "Wine couldn’t be downloaded. Check your internet connection and try again.")
        case .unexpectedSize: return String(localized: "The Wine download was larger than expected, so it was stopped.")
        case .checksumMismatch: return String(localized: "The Wine download didn’t match its expected checksum. Nothing was installed.")
        case .unsafeArchive: return String(localized: "The Wine download contains unsafe file paths. Nothing was installed.")
        case .extractionFailed: return String(localized: "The Wine download couldn’t be unpacked. Nothing was installed.")
        case .missingComponent: return String(localized: "The Wine download is missing required files. Nothing was installed.")
        }
    }
}

/// Downloads, verifies and unpacks the pinned Sikarugir Wine engine plus the supporting
/// libraries from its template, then writes the plain `launch` adapter
/// (same layout as tools/fetch_sikarugir_runtime.py without options).
/// Nothing from either archive is executed during installation.
public struct RuntimeInstaller: Sendable {
    /// Downloads one source URL of `package` to `destination`, reporting bytes written.
    public typealias Fetch = @Sendable (_ source: URL, _ package: RuntimePackage, _ destination: URL,
                                        _ progress: @escaping @Sendable (Int64) -> Void) async throws -> Void

    public static let directoryName = "sikarugir-10.0_8"
    public static let templateFrameworks = "Template-1.0.30.app/Contents/Frameworks/"
    /// Vulkan driver manifests; their library_path is relative ("../../../Frameworks/libMVK.dylib").
    public static let templateVulkanDrivers = "Template-1.0.30.app/Contents/Resources/vulkan/icd.d/"

    public let dataRoot: URL
    public let engine: RuntimePackage
    public let template: RuntimePackage
    public let checksRosetta: Bool
    private let fetch: Fetch

    public init(dataRoot: URL, engine: RuntimePackage = .sikarugirEngine, template: RuntimePackage = .sikarugirTemplate,
                checksRosetta: Bool = true, fetch: @escaping Fetch = RuntimeInstaller.httpsFetch) {
        self.dataRoot = dataRoot; self.engine = engine; self.template = template
        self.checksRosetta = checksRosetta; self.fetch = fetch
    }

    public var runtimeRoot: URL { dataRoot.appendingPathComponent("runtime", isDirectory: true) }
    public var runtimeDirectory: URL { runtimeRoot.appendingPathComponent(Self.directoryName, isDirectory: true) }
    /// The adapter new bottles should use.
    public var adapterURL: URL { runtimeDirectory.appendingPathComponent("launch/wine") }

    /// The adapter of a completed installation, if one exists.
    public func installedAdapter() -> URL? {
        let fm = FileManager.default
        let engineWine = runtimeDirectory.appendingPathComponent("wswine.bundle/bin/wine")
        guard fm.isExecutableFile(atPath: adapterURL.path), fm.isExecutableFile(atPath: engineWine.path),
              (try? WineRuntime(selection: adapterURL)) != nil else { return nil }
        return adapterURL
    }

    // MARK: Rosetta

    /// True on Intel Macs, and on Apple silicon when Rosetta 2 can run x86_64 code.
    public static func isRosettaAvailable() -> Bool {
        var arm64: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("hw.optional.arm64", &arm64, &size, nil, 0) == 0, arm64 == 1 else { return true }
        let probe = Process()
        probe.executableURL = URL(fileURLWithPath: "/usr/bin/arch")
        probe.arguments = ["-x86_64", "/usr/bin/true"]
        probe.standardInput = FileHandle.nullDevice
        probe.standardOutput = FileHandle.nullDevice
        probe.standardError = FileHandle.nullDevice
        do { try probe.run() } catch { return false }
        probe.waitUntilExit()
        return probe.terminationReason == .exit && probe.terminationStatus == 0
    }

    // MARK: Install

    /// Installs (or finds) the runtime and returns the adapter's `wine` path.
    /// Cancel the calling task to stop; partial files are removed on any failure.
    public func install(progress report: @escaping @Sendable (RuntimeInstallProgress) -> Void = { _ in }) async throws -> URL {
        if checksRosetta, !Self.isRosettaAvailable() { throw RuntimeInstallError.rosettaMissing }
        if let existing = installedAdapter() { return existing }
        let fm = FileManager.default
        try fm.createDirectory(at: runtimeRoot, withIntermediateDirectories: true)

        // Another Sippy window or process may be installing into the same data root.
        let lockFD = Darwin.open(runtimeRoot.appendingPathComponent(".install.lock").path, O_CREAT | O_RDWR, mode_t(0o600))
        guard lockFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(lockFD) }
        guard flock(lockFD, LOCK_EX | LOCK_NB) == 0 else { throw RuntimeInstallError.alreadyInstalling }
        defer { flock(lockFD, LOCK_UN) }
        if let existing = installedAdapter() { return existing }

        // Work inside the runtime folder so the final move is a same-volume rename.
        let work = runtimeRoot.appendingPathComponent(".install-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: work) }

        let packages = [engine, template]
        let total = packages.reduce(Int64(0)) { $0 + $1.size }
        let throttle = ProgressThrottle(report)
        throttle.send(RuntimeInstallProgress(phase: .preparing, completedBytes: 0, totalBytes: total), force: true)

        // Every archive is downloaded and checksum-verified before either is unpacked.
        // A source that fails or serves different bytes is skipped for the next one.
        var completed: Int64 = 0
        var archives: [URL] = []
        var sources: [URL] = []
        for package in packages {
            let archive = work.appendingPathComponent(package.filename)
            let base = completed
            var lastError: Error = RuntimeInstallError.downloadFailed
            var verifiedSource: URL?
            for source in package.urls {
                try? fm.removeItem(at: archive)
                do {
                    try await fetch(source, package, archive) { written in
                        throttle.send(RuntimeInstallProgress(phase: .downloading, completedBytes: base + min(written, package.size), totalBytes: total))
                    }
                    try Task.checkCancellation()
                    throttle.send(RuntimeInstallProgress(phase: .verifying, completedBytes: base + package.size, totalBytes: total), force: true)
                    guard try Self.sha256(of: archive) == package.sha256 else {
                        throw RuntimeInstallError.checksumMismatch(package.filename)
                    }
                    verifiedSource = source
                    break
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    try Task.checkCancellation()
                    lastError = error
                }
            }
            guard let verifiedSource else { try? fm.removeItem(at: archive); throw lastError }
            completed += package.size
            archives.append(archive)
            sources.append(verifiedSource)
        }

        throttle.send(RuntimeInstallProgress(phase: .extracting, completedBytes: total, totalBytes: total), force: true)
        let engineEntries = try await Self.listEntries(archives[0])
        let templateEntries = try await Self.listEntries(archives[1])
        try Self.validate(engineEntries, archive: engine.filename)
        try Self.validate(templateEntries, archive: template.filename)
        // Only the template's immediate supporting dylibs (including the Vulkan loader and MoltenVK)
        // and its Vulkan driver manifests: no launcher, no GStreamer, no D3DMetal/DXMT renderers.
        let selected = templateEntries.filter { name in
            if name.hasPrefix(Self.templateVulkanDrivers) {
                let rest = name.dropFirst(Self.templateVulkanDrivers.count)
                return !rest.contains("/") && rest.hasSuffix(".json")
            }
            guard name.hasPrefix(Self.templateFrameworks) else { return false }
            let rest = name.dropFirst(Self.templateFrameworks.count)
            return !rest.contains("/") && rest.hasSuffix(".dylib")
        }
        // tar treats member names as patterns; refuse anything that would match more than itself.
        guard !selected.isEmpty, !selected.contains(where: { $0.contains(where: { "*?[]\\".contains($0) }) }) else {
            throw RuntimeInstallError.unsafeArchive(template.filename)
        }

        let staging = work.appendingPathComponent("staging", isDirectory: true)
        let dependencyRoot = staging.appendingPathComponent("dependencies", isDirectory: true)
        try fm.createDirectory(at: dependencyRoot, withIntermediateDirectories: true)
        try await Self.extract(archives[0], into: staging, members: nil, work: work, name: engine.filename)
        try await Self.extract(archives[1], into: dependencyRoot, members: selected, work: work, name: template.filename)
        try Self.sanitize(staging, archive: engine.filename + ", " + template.filename)
        try Task.checkCancellation()

        throttle.send(RuntimeInstallProgress(phase: .finishing, completedBytes: total, totalBytes: total), force: true)
        let dependencies = dependencyRoot.appendingPathComponent(Self.templateFrameworks, isDirectory: true)
        for (relative, root) in [("wswine.bundle/bin/wine", staging), ("wswine.bundle/bin/wineserver", staging)]
            where !fm.isExecutableFile(atPath: root.appendingPathComponent(relative).path) {
            throw RuntimeInstallError.missingComponent(relative)
        }
        let drivers = dependencyRoot.appendingPathComponent(Self.templateVulkanDrivers, isDirectory: true)
        for file in ["libgnutls.30.dylib", "libinotify.0.dylib", "libvulkan.1.dylib", "libMVK.dylib"].map(dependencies.appendingPathComponent)
            + [drivers.appendingPathComponent("MoltenVK_icd.json")] where !fm.fileExists(atPath: file.path) {
            throw RuntimeInstallError.missingComponent(file.lastPathComponent)
        }

        // Adapters point at the final location, which the staging folder is renamed to below.
        let finalDependencies = runtimeDirectory.appendingPathComponent("dependencies", isDirectory: true)
            .appendingPathComponent(Self.templateFrameworks, isDirectory: true)
        let finalDriver = runtimeDirectory.appendingPathComponent("dependencies", isDirectory: true)
            .appendingPathComponent(Self.templateVulkanDrivers + "MoltenVK_icd.json")
        let launch = staging.appendingPathComponent("launch", isDirectory: true)
        try fm.createDirectory(at: launch, withIntermediateDirectories: false)
        for name in ["wine", "wineserver"] {
            let target = runtimeDirectory.appendingPathComponent("wswine.bundle/bin/\(name)")
            // The template's Vulkan loader finds MoltenVK through this manifest, as Sikarugir's launcher does.
            let script = "#!/bin/sh\nexport DYLD_FALLBACK_LIBRARY_PATH=" + Self.shellQuoted(Self.trimmedPath(finalDependencies))
                + "\nexport VK_DRIVER_FILES=" + Self.shellQuoted(finalDriver.path)
                + "\nexec " + Self.shellQuoted(target.path) + " \"$@\"\n"
            let file = launch.appendingPathComponent(name)
            try Data(script.utf8).write(to: file, options: .withoutOverwriting)
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        }
        let provenance = zip(packages, sources).map { ["archive": $0.filename, "url": $1.absoluteString, "sha256": $0.sha256] }
        let json = try JSONSerialization.data(withJSONObject: provenance, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try (json + Data("\n".utf8)).write(to: staging.appendingPathComponent("PROVENANCE.json"))
        try Task.checkCancellation()

        if fm.fileExists(atPath: runtimeDirectory.path) || (try? fm.destinationOfSymbolicLink(atPath: runtimeDirectory.path)) != nil {
            // An incomplete folder from elsewhere: keep it aside rather than deleting it.
            let aside = runtimeRoot.appendingPathComponent("\(Self.directoryName).previous-\(Int(Date().timeIntervalSince1970))")
            try fm.moveItem(at: runtimeDirectory, to: aside)
        }
        try fm.moveItem(at: staging, to: runtimeDirectory)
        throttle.send(RuntimeInstallProgress(phase: .installed, completedBytes: total, totalBytes: total), force: true)
        return adapterURL
    }

    // MARK: Download

    /// Default fetcher: HTTPS only (including redirects), stops at the pinned size.
    public static let httpsFetch: Fetch = { source, package, destination, progress in
        guard source.scheme?.lowercased() == "https" else { throw RuntimeInstallError.insecureDownload }
        try await RuntimeDownload(destination: destination, limit: package.size, progress: progress).run(source)
    }

    // MARK: Helpers

    static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try autoreleasepool { try handle.read(upToCount: 4 << 20) } ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func validate(_ entries: [String], archive: String) throws {
        for name in entries {
            let components = name.split(separator: "/", omittingEmptySubsequences: true)
            if name.isEmpty || name.hasPrefix("/") || name.hasPrefix("~") || name.contains("\0")
                || components.contains("..") { throw RuntimeInstallError.unsafeArchive(archive) }
        }
    }

    /// Checks every extracted item: only folders, regular files and symlinks that stay inside `root`.
    /// Clears setuid/setgid/sticky and group/other write bits, like Python's tarfile "data" filter.
    static func sanitize(_ root: URL, archive: String) throws {
        let fm = FileManager.default
        guard let walker = fm.enumerator(atPath: root.path) else { throw RuntimeInstallError.extractionFailed(archive) }
        while let relative = walker.nextObject() as? String {
            let path = root.appendingPathComponent(relative).path
            var info = stat()
            guard lstat(path, &info) == 0 else { throw RuntimeInstallError.extractionFailed(archive) }
            switch info.st_mode & S_IFMT {
            case S_IFDIR:
                guard chmod(path, (info.st_mode & 0o755) | 0o700) == 0 else { throw RuntimeInstallError.extractionFailed(archive) }
            case S_IFREG:
                // A hard link could share an inode with a file outside the runtime.
                guard info.st_nlink == 1 else { throw RuntimeInstallError.unsafeArchive(archive) }
                guard chmod(path, (info.st_mode & 0o755) | 0o600) == 0 else { throw RuntimeInstallError.extractionFailed(archive) }
            case S_IFLNK:
                let target = try fm.destinationOfSymbolicLink(atPath: path)
                guard staysInside(link: relative, target: target) else { throw RuntimeInstallError.unsafeArchive(archive) }
            default:
                throw RuntimeInstallError.unsafeArchive(archive)
            }
        }
    }

    /// Lexically resolves a relative symlink target against the link's folder.
    static func staysInside(link relative: String, target: String) -> Bool {
        guard !target.isEmpty, !target.hasPrefix("/") else { return false }
        var stack = relative.split(separator: "/").dropLast().map(String.init)
        for part in target.split(separator: "/") {
            switch part {
            case ".": continue
            case "..": if stack.isEmpty { return false } else { stack.removeLast() }
            default: stack.append(String(part))
            }
        }
        return true
    }

    static func listEntries(_ archive: URL) async throws -> [String] {
        let output = try await runTar(["-tf", archive.path], name: archive.lastPathComponent)
        guard let text = String(data: output, encoding: .utf8) else { throw RuntimeInstallError.unsafeArchive(archive.lastPathComponent) }
        return text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    }

    static func extract(_ archive: URL, into destination: URL, members: [String]?, work: URL, name: String) async throws {
        // bsdtar also refuses absolute paths, ".." and writes through symlinks by default (no -P).
        var arguments = ["-x", "-f", archive.path, "-C", destination.path, "--no-same-owner", "--no-xattrs", "--no-acls", "--no-fflags"]
        if let members {
            let list = work.appendingPathComponent("members-\(UUID().uuidString).txt")
            try Data((members.joined(separator: "\n") + "\n").utf8).write(to: list)
            arguments += ["-T", list.path]
        }
        _ = try await runTar(arguments, name: name)
    }

    private static func runTar(_ arguments: [String], name: String) async throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = arguments
        process.environment = ["PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8"]
        let output = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let box = ProcessBox(process)
        try Task.checkCancellation()
        // Read concurrently so a full pipe can't stall tar; termination is observed via its handler.
        let reader = Task.detached { output.fileHandleForReading.readDataToEndOfFile() }
        let status: Int32
        do {
            status = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, Error>) in
                    process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
                    do { try box.launch() } catch {
                        process.terminationHandler = nil
                        continuation.resume(throwing: error)
                    }
                }
            } onCancel: { box.terminate() }
        } catch {
            try? output.fileHandleForWriting.close()
            _ = await reader.value
            throw error
        }
        try? output.fileHandleForWriting.close()
        let result = (await reader.value, status)
        try Task.checkCancellation()
        guard result.1 == 0 else { throw RuntimeInstallError.extractionFailed(name) }
        return result.0
    }

    static func shellQuoted(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    private static func trimmedPath(_ url: URL) -> String {
        let path = url.path
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}

/// Lets a cancellation handler stop our own tar child safely, even before it has launched.
private final class ProcessBox: @unchecked Sendable {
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
    func terminate() {
        lock.withLock {
            cancelled = true
            if launched, process.isRunning { process.terminate() }
        }
    }
}

/// Limits progress callbacks to meaningful changes so the UI isn't flooded.
private final class ProgressThrottle: @unchecked Sendable {
    private let lock = NSLock()
    private let report: @Sendable (RuntimeInstallProgress) -> Void
    private var last: RuntimeInstallProgress?
    init(_ report: @escaping @Sendable (RuntimeInstallProgress) -> Void) { self.report = report }
    func send(_ progress: RuntimeInstallProgress, force: Bool = false) {
        let shouldSend: Bool = lock.withLock {
            if !force, let last, last.phase == progress.phase, progress.totalBytes > 0,
               Double(progress.completedBytes - last.completedBytes) / Double(progress.totalBytes) < 0.005 { return false }
            last = progress
            return true
        }
        if shouldSend { report(progress) }
    }
}

private final class RuntimeDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let limit: Int64
    private let progress: @Sendable (Int64) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var failure: Error?
    private var saved = false

    init(destination: URL, limit: Int64, progress: @escaping @Sendable (Int64) -> Void) {
        self.destination = destination; self.limit = limit; self.progress = progress
    }

    func run(_ url: URL) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 3 * 60 * 60
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let task = session.downloadTask(with: url)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                lock.withLock { self.continuation = continuation }
                task.resume()
            }
        } onCancel: { task.cancel() }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard request.url?.scheme?.lowercased() == "https" else {
            lock.withLock { failure = RuntimeInstallError.insecureDownload }
            task.cancel(); completionHandler(nil); return
        }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > limit {
            lock.withLock { failure = RuntimeInstallError.unexpectedSize }
            downloadTask.cancel(); return
        }
        progress(totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let response = downloadTask.response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            lock.withLock { if failure == nil { failure = RuntimeInstallError.downloadFailed } }; return
        }
        guard response.url?.scheme?.lowercased() == "https" else {
            lock.withLock { failure = RuntimeInstallError.insecureDownload }; return
        }
        // The system deletes `location` when this method returns, so move it now.
        do {
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
            lock.withLock { saved = true }
        } catch { lock.withLock { failure = error } }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let (continuation, failure, saved): (CheckedContinuation<Void, Error>?, Error?, Bool) = lock.withLock {
            defer { self.continuation = nil }
            return (self.continuation, self.failure, self.saved)
        }
        guard let continuation else { return }
        if let failure { continuation.resume(throwing: failure) }
        else if let error = error as? URLError, error.code == .cancelled { continuation.resume(throwing: CancellationError()) }
        else if error != nil || !saved { continuation.resume(throwing: RuntimeInstallError.downloadFailed) }
        else { continuation.resume() }
    }
}
