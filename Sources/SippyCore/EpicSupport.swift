import Darwin
import Foundation

// Epic Games support through Legendary (https://github.com/legendary-gl/legendary, GPL-3.0).
// Epic's own Windows launcher can't install games under Wine, so Sippy asks Legendary to sign in,
// list, download and import games, and uses Wine only to run them. Legendary is a separate program
// that Sippy downloads on request; it is not bundled or linked.

public enum Legendary {
    public static let version = "0.21.1"
    /// Epic's sign-in page via Legendary's redirect. After signing in it shows JSON with "authorizationCode".
    public static let signInPage = URL(string: "https://legendary.gl/epiclogin")!
    public static let projectPage = URL(string: "https://github.com/legendary-gl/legendary")!

    /// Standalone macOS builds from the 0.21.1 release. Verified before they are made executable.
    public static let arm64 = RuntimePackage(
        filename: "legendary_macOS_arm64",
        url: URL(string: "https://github.com/legendary-gl/legendary/releases/download/0.21.1/legendary_macOS_arm64")!,
        sha256: "d87978321dba9cb731fab40c72f0a30bed55baca8b5341ab21024c5733cd837e", size: 15_275_984)
    public static let x64 = RuntimePackage(
        filename: "legendary_macOS_x64",
        url: URL(string: "https://github.com/legendary-gl/legendary/releases/download/0.21.1/legendary_macOS_x64")!,
        sha256: "3dfab50277284b5bb0104f8710e4ff1d9ff00c992e44f5843fd0c977c5cc99c4", size: 15_566_864)

    /// The build for this Mac's CPU. hw.optional.arm64 is also 1 when Sippy itself runs under Rosetta.
    public static var packageForThisMac: RuntimePackage {
        var arm64: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let isAppleSilicon = sysctlbyname("hw.optional.arm64", &arm64, &size, nil, 0) == 0 && arm64 == 1
        return isAppleSilicon ? Self.arm64 : Self.x64
    }
}

// MARK: - Download

public enum LegendaryInstallError: LocalizedError, Equatable {
    case alreadyInstalling, insecureDownload, downloadFailed, unexpectedSize, checksumMismatch

    public var errorDescription: String? {
        switch self {
        case .alreadyInstalling: return String(localized: "Epic Games support is already being set up. Wait for it to finish.")
        case .insecureDownload: return String(localized: "The Legendary download didn’t use a secure connection, so it was stopped.")
        case .downloadFailed: return String(localized: "Legendary couldn’t be downloaded. Check your internet connection and try again.")
        case .unexpectedSize: return String(localized: "The Legendary download was larger than expected, so it was stopped.")
        case .checksumMismatch: return String(localized: "The Legendary download didn’t match its expected checksum. Nothing was installed.")
        }
    }
}

/// Downloads the pinned Legendary build into `<dataRoot>/Tools/legendary-<version>/legendary`.
/// The file is checked against its pinned SHA-256 before it is made executable, and the
/// folder is moved into place in one rename, so a failed or cancelled download leaves nothing behind.
public struct LegendaryInstaller: Sendable {
    public let dataRoot: URL
    public let package: RuntimePackage
    private let fetch: RuntimeInstaller.Fetch

    public init(dataRoot: URL, package: RuntimePackage = Legendary.packageForThisMac,
                fetch: @escaping RuntimeInstaller.Fetch = RuntimeInstaller.httpsFetch) {
        self.dataRoot = dataRoot; self.package = package; self.fetch = fetch
    }

    public var toolsRoot: URL { dataRoot.appendingPathComponent("Tools", isDirectory: true) }
    public var directory: URL { toolsRoot.appendingPathComponent("legendary-\(Legendary.version)", isDirectory: true) }
    public var executableURL: URL { directory.appendingPathComponent("legendary") }

    /// The installed binary, if it exists, is executable and still has the pinned checksum.
    public func installedExecutable() -> URL? {
        let fm = FileManager.default
        guard let attributes = try? fm.attributesOfItem(atPath: executableURL.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              (attributes[.size] as? NSNumber)?.int64Value == package.size,
              fm.isExecutableFile(atPath: executableURL.path),
              (try? RuntimeInstaller.sha256(of: executableURL)) == package.sha256 else { return nil }
        return executableURL
    }

    /// Cancel the calling task to stop. `progress` receives the downloaded fraction.
    public func install(progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> URL {
        if let existing = installedExecutable() { return existing }
        let fm = FileManager.default
        try fm.createDirectory(at: toolsRoot, withIntermediateDirectories: true)
        let lockFD = Darwin.open(toolsRoot.appendingPathComponent(".legendary-install.lock").path, O_CREAT | O_RDWR, mode_t(0o600))
        guard lockFD >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        defer { Darwin.close(lockFD) }
        guard flock(lockFD, LOCK_EX | LOCK_NB) == 0 else { throw LegendaryInstallError.alreadyInstalling }
        defer { flock(lockFD, LOCK_UN) }
        if let existing = installedExecutable() { return existing }

        let work = toolsRoot.appendingPathComponent(".install-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: work) }
        let download = work.appendingPathComponent(package.filename)
        var lastError: Error = LegendaryInstallError.downloadFailed
        var verified = false
        for source in package.urls {
            try? fm.removeItem(at: download)
            do {
                let size = package.size
                try await fetch(source, package, download) { written in progress(min(1, Double(written) / Double(max(size, 1)))) }
                try Task.checkCancellation()
                guard try RuntimeInstaller.sha256(of: download) == package.sha256 else { throw LegendaryInstallError.checksumMismatch }
                verified = true
                break
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try Task.checkCancellation()
                lastError = Self.translate(error)
            }
        }
        guard verified else { throw lastError }

        // Only verified bytes become executable.
        let staging = work.appendingPathComponent(directory.lastPathComponent, isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        let binary = staging.appendingPathComponent(executableURL.lastPathComponent)
        try fm.moveItem(at: download, to: binary)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        _ = removexattr(binary.path, "com.apple.quarantine", XATTR_NOFOLLOW)
        try Task.checkCancellation()
        // An existing folder here failed the checks above (incomplete or altered): replace it.
        if fm.fileExists(atPath: directory.path) || (try? fm.destinationOfSymbolicLink(atPath: directory.path)) != nil {
            try fm.removeItem(at: directory)
        }
        try fm.moveItem(at: staging, to: directory)
        progress(1)
        return executableURL
    }

    /// The shared HTTPS fetcher reports Wine-specific errors; say "Legendary" instead.
    static func translate(_ error: Error) -> Error {
        switch error as? RuntimeInstallError {
        case .insecureDownload?: return LegendaryInstallError.insecureDownload
        case .unexpectedSize?: return LegendaryInstallError.unexpectedSize
        case .downloadFailed?: return LegendaryInstallError.downloadFailed
        default: return error is URLError ? LegendaryInstallError.downloadFailed : error
        }
    }
}

// MARK: - Library data

/// A game the signed-in account owns, from `legendary list --json`.
public struct EpicGame: Identifiable, Hashable, Sendable {
    public let appName: String
    public let title: String
    /// Set for games that another store (such as the EA app or Ubisoft Connect) installs and runs.
    public let thirdPartyStore: String?
    public let dlcCount: Int
    public var id: String { appName }
    public init(appName: String, title: String, thirdPartyStore: String? = nil, dlcCount: Int = 0) {
        self.appName = appName; self.title = title; self.thirdPartyStore = thirdPartyStore; self.dlcCount = dlcCount
    }
}

/// A game Legendary has installed or imported, from `legendary list-installed --json`.
public struct EpicInstalledGame: Identifiable, Hashable, Sendable {
    public let appName: String
    public let title: String
    public let installPath: String
    /// Relative to `installPath`, as Legendary stores it (may use backslashes).
    public let executable: String
    public let installSize: Int64
    public let version: String
    public let isDLC: Bool
    public let platform: String
    public let needsVerification: Bool
    public var id: String { appName }
    public init(appName: String, title: String, installPath: String, executable: String, installSize: Int64 = 0,
                version: String = "", isDLC: Bool = false, platform: String = "Windows", needsVerification: Bool = false) {
        self.appName = appName; self.title = title; self.installPath = installPath; self.executable = executable
        self.installSize = installSize; self.version = version; self.isDLC = isDLC; self.platform = platform
        self.needsVerification = needsVerification
    }
    /// The game's .exe on this Mac, used for its icon. nil if it would point outside the install folder.
    public var executableURL: URL? {
        let relative = executable.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !installPath.isEmpty, !relative.isEmpty else { return nil }
        let root = URL(fileURLWithPath: installPath, isDirectory: true).standardizedFileURL
        let file = root.appendingPathComponent(relative).standardizedFileURL
        return file.path.hasPrefix(root.path + "/") ? file : nil
    }
}

public struct EpicAccountStatus: Sendable, Equatable {
    /// The Epic display name, or nil when signed out.
    public let account: String?
    public let gamesAvailable: Int
    public let gamesInstalled: Int
    public var isSignedIn: Bool { account != nil }
}

/// What `legendary launch --json` prints. `eglParameters` carries a short-lived Epic login code:
/// pass it to the game only, never to logs or saved settings.
public struct EpicLaunchParameters: Sendable {
    public let gameExecutable: String
    public let gameDirectory: String
    public let workingDirectory: String
    public let gameParameters: [String]
    public let userParameters: [String]
    public let eglParameters: [String]
    public let environment: [String: String]
    public let preLaunchCommand: String
}

public enum LegendaryJSON {
    public static func games(_ data: Data) throws -> [EpicGame] {
        guard let list = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { throw LegendaryError.unreadableOutput }
        return list.compactMap { item in
            guard let appName = item["app_name"] as? String, !appName.isEmpty else { return nil }
            let metadata = item["metadata"] as? [String: Any] ?? [:]
            if metadata["mainGameItem"] != nil { return nil } // DLC listed on its own
            let attributes = metadata["customAttributes"] as? [String: Any] ?? [:]
            func attribute(_ key: String) -> String? {
                ((attributes[key] as? [String: Any])?["value"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            }
            let title = (item["app_title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (metadata["title"] as? String) ?? appName
            return EpicGame(appName: appName, title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            thirdPartyStore: attribute("ThirdPartyManagedApp") ?? attribute("ThirdPartyManagedProvider"),
                            dlcCount: (item["dlcs"] as? [Any])?.count ?? 0)
        }
    }

    /// Accepts the `list-installed --json` array or the `installed.json` dictionary keyed by app name.
    public static func installedGames(_ data: Data) throws -> [EpicInstalledGame] {
        let object = try JSONSerialization.jsonObject(with: data)
        let items: [[String: Any]]
        if let list = object as? [[String: Any]] { items = list }
        else if let map = object as? [String: [String: Any]] { items = Array(map.values) }
        else { throw LegendaryError.unreadableOutput }
        return items.compactMap { item in
            guard let appName = item["app_name"] as? String, !appName.isEmpty,
                  let path = item["install_path"] as? String else { return nil }
            return EpicInstalledGame(appName: appName, title: (item["title"] as? String) ?? appName, installPath: path,
                                     executable: (item["executable"] as? String) ?? "",
                                     installSize: (item["install_size"] as? NSNumber)?.int64Value ?? 0,
                                     version: (item["version"] as? String) ?? "", isDLC: (item["is_dlc"] as? Bool) ?? false,
                                     platform: (item["platform"] as? String) ?? "Windows",
                                     needsVerification: (item["needs_verification"] as? Bool) ?? false)
        }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    public static func status(_ data: Data) throws -> EpicAccountStatus {
        guard let item = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw LegendaryError.unreadableOutput }
        let account = (item["account"] as? String).flatMap { $0.isEmpty || $0 == "<not logged in>" ? nil : $0 }
        return EpicAccountStatus(account: account, gamesAvailable: (item["games_available"] as? Int) ?? 0,
                                 gamesInstalled: (item["games_installed"] as? Int) ?? 0)
    }

    public static func launchParameters(_ data: Data) throws -> EpicLaunchParameters {
        guard let item = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let executable = item["game_executable"] as? String, let directory = item["game_directory"] as? String else {
            throw LegendaryError.unreadableOutput
        }
        func strings(_ key: String) -> [String] { (item[key] as? [Any])?.compactMap { $0 as? String } ?? [] }
        return EpicLaunchParameters(gameExecutable: executable, gameDirectory: directory,
                                    workingDirectory: (item["working_directory"] as? String) ?? "",
                                    gameParameters: strings("game_parameters"), userParameters: strings("user_parameters"),
                                    eglParameters: strings("egl_parameters"),
                                    environment: (item["environment"] as? [String: Any])?.compactMapValues { $0 as? String } ?? [:],
                                    preLaunchCommand: (item["pre_launch_command"] as? String) ?? "")
    }
}

// MARK: - Sign-in code

public enum EpicAuthCode {
    /// Accepts the code itself, the whole JSON the sign-in page shows, a fragment of it, or the
    /// redirect URL with `?code=`. Returns nil unless the result looks like an Epic authorization code,
    /// so nothing that could be read as a command-line option is passed on.
    public static func extract(_ pasted: String) -> String? {
        let text = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        var candidate: String?
        if text.hasPrefix("{"), let data = text.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            candidate = object["authorizationCode"] as? String
        } else if let value = firstMatch(#""authorizationCode"\s*:\s*"([^"]*)""#, in: text) {
            candidate = value
        } else if let value = firstMatch(#"[?&]code=([A-Za-z0-9]+)"#, in: text) {
            candidate = value
        } else {
            candidate = text.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
        }
        guard let code = candidate, (8...128).contains(code.count),
              code.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) && $0.isASCII }) else { return nil }
        return code
    }

    static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }
}

// MARK: - Output

/// Legendary's progress while it downloads a game, read from its log lines.
public struct EpicInstallProgress: Sendable, Equatable {
    public var fraction: Double?
    public var downloadedMiB: Double?
    public var downloadSizeMiB: Double?
    public var installSizeMiB: Double?
    /// "HH:MM:SS" as Legendary prints it.
    public var eta: String?
    public init() {}

    /// Updates from one line of Legendary's output. Returns true if anything changed.
    @discardableResult
    public mutating func consume(_ line: String) -> Bool {
        let before = self
        if let percent = EpicAuthCode.firstMatch(#"= Progress: ([0-9]+(?:\.[0-9]+)?)%"#, in: line).flatMap(Double.init) {
            fraction = min(1, max(0, percent / 100))
            eta = EpicAuthCode.firstMatch(#"ETA: ([0-9]{2,}:[0-9]{2}:[0-9]{2})"#, in: line)
        } else if let value = EpicAuthCode.firstMatch(#"- Downloaded: ([0-9]+(?:\.[0-9]+)?) MiB"#, in: line).flatMap(Double.init) {
            downloadedMiB = value
        } else if let value = EpicAuthCode.firstMatch(#"Download size: ([0-9]+(?:\.[0-9]+)?) MiB"#, in: line).flatMap(Double.init) {
            downloadSizeMiB = value
        } else if let value = EpicAuthCode.firstMatch(#"Install size: ([0-9]+(?:\.[0-9]+)?) MiB"#, in: line).flatMap(Double.init) {
            installSizeMiB = value
        }
        return self != before
    }
}

public enum LegendaryOutput {
    /// Removes the PyInstaller bootloader noise that a stray child of the standalone build sometimes
    /// prints after a command has finished ("Failed to execute script 'pyi_rth_…'", base_library.zip).
    /// Tracebacks from Legendary itself are kept.
    public static func clean(_ text: String) -> String {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        func isNoise(_ line: String) -> Bool { line.contains("pyi_rth_") || line.contains("base_library.zip") }
        var kept: [String] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            if line.hasPrefix("Traceback (most recent call last):") {
                // Frames are indented; then one exception line, then an optional "[PYI-…]" line.
                var end = index + 1
                while end < lines.count, lines[end].hasPrefix(" ") { end += 1 }
                if end < lines.count { end += 1 }
                if end < lines.count, lines[end].hasPrefix("[PYI-") { end += 1 }
                let block = lines[index..<end]
                if !block.contains(where: isNoise) { kept.append(contentsOf: block) }
                index = end
                continue
            }
            if !isNoise(line) { kept.append(line) }
            index += 1
        }
        while let last = kept.last, last.trimmingCharacters(in: .whitespaces).isEmpty { kept.removeLast() }
        return kept.joined(separator: "\n")
    }

    /// Error messages in Legendary's output: logged errors, requirement failures and unhandled exceptions.
    public static func problems(stdout: String = "", stderr: String) -> [String] {
        var found: [String] = []
        let lines = clean(stderr).split(separator: "\n").map(String.init)
        for (index, line) in lines.enumerated() {
            if let message = EpicAuthCode.firstMatch(#"^\[[^\]]+\] (?:ERROR|CRITICAL|FATAL): (.+)$"#, in: line) {
                found.append(message)
            } else if line.hasPrefix("Traceback (most recent call last):") {
                if let exception = lines[(index + 1)...].first(where: { !$0.hasPrefix(" ") && !$0.hasPrefix("[PYI-") }) {
                    found.append(exception)
                }
            }
        }
        for line in stdout.split(separator: "\n") where line.hasPrefix(" ! Failure:") {
            found.append(String(line.dropFirst(" ! Failure:".count)).trimmingCharacters(in: .whitespaces))
        }
        return found
    }
}

// MARK: - Errors

public enum LegendaryError: LocalizedError, Equatable {
    case toolMissing, signedOut, invalidCode, signInRejected, busy, outOfDate, notInstalled, alreadyInstalled
    case installFolderMissing, noGameFiles, wrongFolder, thirdPartyStore, notOwned, notEnoughSpace
    case gameFileMissing, unreadableOutput
    /// Legendary's own (English) message for anything Sippy doesn't recognize.
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .toolMissing: return String(localized: "Set up Epic Games support first.")
        case .signedOut: return String(localized: "Sign in to Epic Games first. If you already did, your sign-in has expired: sign in again.")
        case .invalidCode: return String(localized: "Paste the authorizationCode from the Epic sign-in page, or the whole text the page shows.")
        case .signInRejected: return String(localized: "Epic didn’t accept that code. Each code works once and expires after a few minutes. Open the sign-in page again and paste the new code.")
        case .busy: return String(localized: "Legendary is busy with another install or import. Wait for it to finish.")
        case .outOfDate: return String(localized: "This game has an update. Choose Update, then play.")
        case .notInstalled: return String(localized: "This game isn’t installed.")
        case .alreadyInstalled: return String(localized: "This game is already installed.")
        case .installFolderMissing: return String(localized: "The game’s folder is missing. Reinstall the game, or import its folder again.")
        case .noGameFiles: return String(localized: "That folder doesn’t contain this game’s files. Choose the folder the game is installed in.")
        case .wrongFolder: return String(localized: "The game’s program wasn’t found in that folder. Choose the folder the game is installed in.")
        case .thirdPartyStore: return String(localized: "This game is installed through another store, which Sippy can’t do from Epic.")
        case .notOwned: return String(localized: "This game isn’t in your Epic library.")
        case .notEnoughSpace: return String(localized: "There isn’t enough free disk space for this game. Free up space or choose another folder.")
        case .gameFileMissing: return String(localized: "The game’s program file is missing. Reinstall the game.")
        case .unreadableOutput: return String(localized: "Legendary returned something Sippy couldn’t read.")
        case .failed(let message): return String(localized: "Legendary reported an error: \(message)")
        }
    }

    /// Maps Legendary's messages to an error. nil when there's nothing to report.
    public static func from(exitCode: Int32, problems: [String]) -> LegendaryError? {
        let patterns: [(String, LegendaryError)] = [
            ("No saved credentials", .signedOut), ("Login failed", .signedOut), ("Log in failed", .signedOut),
            ("InvalidCredentialsError", .signedOut), ("credentials were found but were no longer valid", .signedOut),
            ("Login attempt failed", .signInRejected), ("Logging in failed", .signInRejected),
            ("Failed to acquire installed data lock", .busy), ("out of date", .outOfDate),
            ("is not currently installed", .notInstalled), ("not installed, cannot uninstall", .notInstalled),
            ("but app not installed", .notInstalled), ("Game is already installed", .alreadyInstalled),
            ("appears to be deleted", .installFolderMissing), ("No files belonging to", .noGameFiles),
            ("executable could not be found", .wrongFolder), ("third-party store", .thirdPartyStore),
            ("requires installation via Uplay", .thirdPartyStore), ("Did not find game", .notOwned),
            ("in list of available games", .notOwned), ("not enough available disk space", .notEnoughSpace),
            ("Executable path is invalid", .gameFileMissing),
        ]
        for problem in problems {
            if let match = patterns.first(where: { problem.range(of: $0.0, options: .caseInsensitive) != nil }) { return match.1 }
        }
        if let first = problems.first { return .failed(String(first.prefix(300))) }
        return exitCode == 0 ? nil : .failed(String(localized: "exit code \(Int(exitCode))"))
    }
}

// MARK: - Launching with Wine

/// A game launch built from `legendary launch --json`, run with Sippy's Wine instead of by Legendary.
public struct EpicLaunchPlan: Sendable {
    public let executable: URL
    public let arguments: [String]
    public let workingDirectory: URL
    public let environment: [String: String]

    /// Keys Sippy controls or that only make sense to Legendary's own launcher (CrossOver, its config).
    static let reservedEnvironment: Set<String> = [
        "WINEPREFIX", "WINEARCH", "WINEDEBUG", "WINESERVER", "WINELOADER", "WINEDLLPATH", "CX_BOTTLE",
        "PATH", "HOME", "USER", "LOGNAME", "TMPDIR", "SHELL", "LEGENDARY_CONFIG_PATH", "LEGENDARY_WRAPPER_EXE",
    ]

    public init(parameters: EpicLaunchParameters) throws {
        let root = URL(fileURLWithPath: parameters.gameDirectory, isDirectory: true).standardizedFileURL
        let relative = parameters.gameExecutable.replacingOccurrences(of: "\\", with: "/")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let file = root.appendingPathComponent(relative).standardizedFileURL
        var isDirectory: ObjCBool = false
        guard !parameters.gameDirectory.isEmpty, !relative.isEmpty, file.path.hasPrefix(root.path + "/") else {
            throw LegendaryError.gameFileMissing
        }
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw LegendaryError.installFolderMissing
        }
        guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isDirectory), !isDirectory.boolValue,
              file.pathExtension.lowercased() == "exe" else { throw LegendaryError.gameFileMissing }
        executable = file
        arguments = parameters.gameParameters + parameters.userParameters + parameters.eglParameters
        let working = parameters.workingDirectory.isEmpty ? file.deletingLastPathComponent()
            : URL(fileURLWithPath: parameters.workingDirectory, isDirectory: true).standardizedFileURL
        workingDirectory = FileManager.default.fileExists(atPath: working.path) ? working : file.deletingLastPathComponent()
        environment = parameters.environment.filter { key, _ in
            !Self.reservedEnvironment.contains(key) && !key.hasPrefix("DYLD_") && !key.hasPrefix("LD_")
                && key.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil
        }
    }

    /// `parent` is the Windows path of the Epic launcher stand-in (see `EpicParent`): the game is then
    /// started as its child, the way Epic's launcher starts games. `extra` is set by Sippy and wins
    /// over Legendary's environment.
    public func invocation(runtime: WineRuntime, prefix: URL, parent: String? = nil, extra: [String: String] = [:],
                           inherited: [String: String] = ProcessInfo.processInfo.environment) -> WineInvocation {
        let program = parent.map { [$0, WindowsPath.zDrive(executable)] } ?? [executable.path]
        let base = runtime.invocation(prefix: prefix, arguments: program + arguments,
                                      workingDirectory: workingDirectory, inherited: inherited)
        return WineInvocation(executable: base.executable, arguments: base.arguments,
                              environment: base.environment.merging(environment) { sippy, _ in sippy }.merging(extra) { _, new in new },
                              workingDirectory: base.workingDirectory)
    }
}
