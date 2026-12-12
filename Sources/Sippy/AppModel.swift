import AppKit
import Foundation
import SippyCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class AppModel: ObservableObject {
    @Published var bottles: [Bottle] = []
    @Published var runtimePath = ""
    @Published private var runningOperation = false
    @Published private(set) var quittingSteam = false
    var busy: Bool { runningOperation || quittingSteam }
    /// The most recent activity message, shown compactly at the bottom of the sidebar.
    @Published var status = ""
    @Published var error: String?
    @Published var events: [ActivityEvent] = []
    @Published var selectedSection: SidebarItem = SidebarItem(rawValue: UserDefaults.standard.string(forKey: "selectedSection") ?? "") ?? .stores {
        didSet { UserDefaults.standard.set(selectedSection.rawValue, forKey: "selectedSection") }
    }
    @Published var sheet: ActiveSheet?
    /// Set to ask for confirmation before stopping every Windows program in the active bottle.
    @Published var confirmingStop = false
    @Published var selectedBottle: UUID?
    @Published var lastLog: URL?
    @Published var activeBottle: Bottle?
    let store: BottleStore
    private var settingsURL: URL { store.root.appendingPathComponent("settings.json") }

    init() {
        let info = Bundle.main.infoDictionary ?? [:]
        let root = (info["OBWorkspaceDataRoot"] as? String).map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Sippy")
        store = BottleStore(root: root)
        do {
            try store.prepare()
            bottles = try store.load()
            if FileManager.default.fileExists(atPath: settingsURL.path) {
                let values = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: settingsURL))
                runtimePath = values["runtime"] ?? ""
            } else if let candidate = info["OBDevelopmentRuntime"] as? String,
                      let runtime = try? WineRuntime(selection: URL(fileURLWithPath: candidate)) {
                runtimePath = runtime.executable.path
            }
            // A crashed/quit initialization never becomes a ready bottle on restart.
            for index in bottles.indices where bottles[index].state == .creating {
                if try WineRunner.isOperationLocked(store.directory(bottles[index].id).appendingPathComponent("operation.lock")) { continue }
                bottles[index].state = .failed
                // Saved in English and translated when shown, so it follows later language changes.
                bottles[index].lastError = "Initialization was interrupted. Retry to finish setting up this bottle."
                try store.save(bottles[index])
            }
        } catch { self.error = Self.message(for: error) }
    }
    var runtime: WineRuntime? { runtimePath.isEmpty ? nil : try? WineRuntime(selection: URL(fileURLWithPath: runtimePath)) }
    func refresh() { do { bottles = try store.load() } catch { self.error = Self.message(for: error) } }

    /// Errors from SippyCore carry English text. Their English text is the key in Localizable.strings.
    nonisolated static func message(for error: Error) -> String { localizedMessage(error.localizedDescription) }
    nonisolated static func localizedMessage(_ english: String) -> String {
        Bundle.main.localizedString(forKey: english, value: english, table: nil)
    }

    func installedApp(_ app: CatalogApp, in bottle: Bottle) -> URL? {
        guard bottle.state == .ready else { return nil }
        return app.installedExecutable(in: store.prefix(bottle.id), lastExecutable: bottle.lastExecutable)
    }
    func bottle(for app: CatalogApp) -> Bottle? {
        bottles.first { $0.appID == app.id && installedApp(app, in: $0) != nil }
            ?? bottles.first { $0.appID != app.id && installedApp(app, in: $0) != nil }
    }
    func open(_ app: CatalogApp, in bottle: Bottle) {
        guard let file = installedApp(app, in: bottle) else {
            error = String(localized: "Sippy couldn’t find \(app.name) in its bottle. Add it again from Home to reinstall it.")
            refresh()
            return
        }
        let saved = bottle.lastExecutable.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
        let previous = saved == file.resolvingSymlinksInPath().path ? bottle.lastArguments ?? [] : []
        run(bottle, file: file, arguments: app.arguments(adding: previous))
    }
    func canQuitSteam(in bottle: Bottle) -> Bool {
        !quittingSteam && (!runningOperation || activeBottle?.id == bottle.id)
    }
    func quitSteam(_ app: CatalogApp, in bottle: Bottle) {
        guard app.id == "steam", canQuitSteam(in: bottle), let client = installedApp(app, in: bottle) else { return }
        let prefix = store.prefix(bottle.id)
        let log = store.logURL(for: bottle.id)
        let pendingLaunch = runningOperation ? store.directory(bottle.id).appendingPathComponent("operation.lock") : nil
        quittingSteam = true
        record(String(localized: "Quitting Windows Steam…"))
        Task {
            defer { quittingSteam = false }
            do {
                let runtime = try WineRuntime(selection: URL(fileURLWithPath: bottle.runtimePath))
                try await Task.detached {
                    try await SteamSession.quit(runtime: runtime, prefix: prefix, client: client, logURL: log,
                                                pendingLaunchLock: pendingLaunch)
                }.value
                record(String(localized: "Windows Steam is closed."))
            } catch {
                self.error = Self.message(for: error)
                record(Self.message(for: error))
            }
            if FileManager.default.fileExists(atPath: log.path) { lastLog = log }
        }
    }
    func cachedInstaller(for app: CatalogApp) -> URL? {
        guard let source = app.installer else { return nil }
        let file = installerDirectory(for: app).appendingPathComponent(source.filename)
        guard (try? InstallerFile.matchesWindowsFormat(file, filename: source.filename)) == true else { return nil }
        return file
    }
    private func installerDirectory(for app: CatalogApp) -> URL {
        store.root.appendingPathComponent("Downloads", isDirectory: true).appendingPathComponent(app.id, isDirectory: true)
    }
    func downloadInstaller(for app: CatalogApp) async throws -> URL {
        guard let source = app.installer else { throw InstallerDownloadError.unavailable }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = 300
        let session = URLSession(configuration: configuration, delegate: HTTPSInstallerRedirects(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (temporaryFile, response) = try await session.download(from: source.url)
        defer { try? FileManager.default.removeItem(at: temporaryFile) }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              http.url?.scheme == "https" else { throw InstallerDownloadError.unavailable }
        guard try InstallerFile.matchesWindowsFormat(temporaryFile, filename: source.filename) else {
            throw InstallerDownloadError.invalidFormat
        }
        let fm = FileManager.default
        let directory = installerDirectory(for: app)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(source.filename)
        if fm.fileExists(atPath: destination.path) {
            _ = try fm.replaceItemAt(destination, withItemAt: temporaryFile)
        } else {
            try fm.moveItem(at: temporaryFile, to: destination)
        }
        record(String(localized: "\(source.filename) downloaded. Run the installer to continue."))
        return destination
    }
    func record(_ text: String) {
        status = text
        events.insert(ActivityEvent(date: Date(), message: text), at: 0)
    }
    func chooseRuntime() {
        let panel = NSOpenPanel(); panel.title = String(localized: "Choose Wine")
        panel.message = String(localized: "Select a Wine app, runtime folder, or wine executable.")
        panel.prompt = String(localized: "Choose")
        panel.canChooseDirectories = true; panel.canChooseFiles = true; panel.allowsMultipleSelection = false
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    let selected = try WineRuntime(selection: url)
                    try JSONEncoder().encode(["runtime": selected.executable.path]).write(to: self.settingsURL, options: .atomic)
                    self.runtimePath = selected.executable.path
                    self.record(String(localized: "Wine selected. New bottles will use this runtime."))
                } catch { self.error = Self.message(for: error) }
            }
        }
    }
    // MARK: In-app Wine download (SippyCore.RuntimeInstaller)
    /// nil when idle; `error` is set (already localized) when the last attempt failed.
    @Published var runtimeInstall: RuntimeInstallState?
    private var runtimeInstallTask: Task<Void, Never>?
    /// Downloads the pinned Sikarugir Wine into this data root and selects it for new bottles.
    func installRecommendedRuntime() {
        guard runtimeInstallTask == nil else { return }
        runtimeInstall = RuntimeInstallState(phase: .preparing)
        let installer = RuntimeInstaller(dataRoot: store.root)
        runtimeInstallTask = Task {
            do {
                let wine = try await installer.install { progress in
                    Task { @MainActor in
                        // Drop updates that arrive after the install finished or was cancelled.
                        guard self.runtimeInstallTask != nil, self.runtimeInstall?.isActive == true else { return }
                        self.runtimeInstall = RuntimeInstallState(progress)
                    }
                }
                let selected = try WineRuntime(selection: wine)
                try JSONEncoder().encode(["runtime": selected.executable.path]).write(to: settingsURL, options: .atomic)
                runtimePath = selected.executable.path
                runtimeInstall = RuntimeInstallState(phase: .installed, fraction: 1)
                record(String(localized: "Wine selected. New bottles will use this runtime."))
            } catch is CancellationError {
                runtimeInstall = nil
            } catch {
                runtimeInstall = RuntimeInstallState(phase: .failed, error: Self.message(for: error))
            }
            runtimeInstallTask = nil
        }
    }
    func cancelRuntimeInstall() { runtimeInstallTask?.cancel() }
    func chooseWindowsFile(_ completion: @escaping (URL) -> Void) {
        let panel = NSOpenPanel(); panel.title = String(localized: "Choose a Windows file")
        panel.message = String(localized: "Choose a Windows .exe or .msi file.")
        panel.prompt = String(localized: "Choose")
        panel.canChooseFiles = true; panel.canChooseDirectories = false; panel.allowsMultipleSelection = false
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        // Validate the extension after selection: third-party UTI registrations vary.
        panel.allowedContentTypes = [.item]
        panel.allowsOtherFileTypes = true
        panel.treatsFilePackagesAsDirectories = false
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor [weak self] in
                guard ["exe", "msi"].contains(url.pathExtension.lowercased()) else {
                    self?.error = Self.message(for: BottleError.invalidExecutable); return
                }
                completion(url)
            }
        }
    }
    func create(name: String, appID: String? = nil, installer: URL? = nil, showBottles: Bool = true) {
        guard !busy else { return }
        guard let runtime else { error = String(localized: "Choose a Wine runtime in Wine settings before creating a bottle."); return }
        do {
            let bottle = try store.create(name: name, appID: appID, runtime: runtime.executable)
            refresh(); selectedBottle = bottle.id
            if showBottles { selectedSection = .bottles }
            initialize(bottle, installer: installer)
        } catch { self.error = Self.message(for: error) }
    }
    func initialize(_ initial: Bottle, installer: URL? = nil, launchNotepad: Bool = false) {
        guard !busy else { return }
        runningOperation = true; activeBottle = initial; record(String(localized: "Setting up \(initial.name)…"))
        Task {
            var bottle = initial
            do {
                let runtime = try WineRuntime(selection: URL(fileURLWithPath: bottle.runtimePath))
                bottle.state = .creating; bottle.lastError = nil; try store.save(bottle); refresh()
                let initializationLog = store.logURL(for: bottle.id)
                lastLog = initializationLog
                let result = try await WineRunner.run(runtime.invocation(prefix: store.prefix(bottle.id), arguments: ["wineboot.exe", "-i"]),
                                                      logURL: initializationLog, lockURL: store.directory(bottle.id).appendingPathComponent("operation.lock"),
                                                      readinessPrefix: store.prefix(bottle.id))
                guard result.exitCode == 0 else {
                    throw NSError(domain: "Sippy", code: Int(result.exitCode), userInfo: [NSLocalizedDescriptionKey: String(localized: "Wine initialization did not finish (exit \(Int(result.exitCode))). Open the log for details.")])
                }
                bottle.state = .ready; try store.save(bottle); refresh()
                record(String(localized: "\(bottle.name) is ready."))
                if let installer { try await execute(bottle, file: installer) }
                if launchNotepad {
                    let notepadLog = store.logURL(for: bottle.id)
                    lastLog = notepadLog
                    let result = try await WineRunner.run(runtime.invocation(prefix: store.prefix(bottle.id), arguments: ["notepad.exe"]),
                                                          logURL: notepadLog, lockURL: store.directory(bottle.id).appendingPathComponent("operation.lock"))
                    record(String(localized: "Notepad exited with code \(Int(result.exitCode))."))
                }
            } catch {
                if bottle.state != .ready { bottle.state = .failed; bottle.lastError = error.localizedDescription; try? store.save(bottle) }
                let message = Self.message(for: error)
                self.error = message; record("\(bottle.name): \(message)"); refresh()
            }
            runningOperation = false; activeBottle = nil
        }
    }
    private func execute(_ bottle: Bottle, file: URL, arguments: [String] = []) async throws {
        let runtime = try WineRuntime(selection: URL(fileURLWithPath: bottle.runtimePath))
        let invocation = try runtime.launch(prefix: store.prefix(bottle.id), file: file, arguments: arguments)
        record(String(localized: "Running \(file.lastPathComponent) in \(bottle.name)…"))
        var saved = bottle; saved.lastExecutable = file.path; saved.lastArguments = arguments; try store.save(saved); refresh()
        let executionLog = store.logURL(for: bottle.id)
        lastLog = executionLog
        let result = try await WineRunner.run(invocation, logURL: executionLog, lockURL: store.directory(bottle.id).appendingPathComponent("operation.lock"))
        guard result.exitCode == 0 else {
            throw NSError(domain: "Sippy", code: Int(result.exitCode), userInfo: [NSLocalizedDescriptionKey: String(localized: "\(file.lastPathComponent) exited with code \(Int(result.exitCode)). Open the log for details.")])
        }
        refresh()
        if !quittingSteam {
            record(String(localized: "\(file.lastPathComponent) finished. Check the Windows app for its result."))
        }
    }
    func run(_ bottle: Bottle, file: URL, arguments: [String] = []) {
        guard !busy, bottle.state == .ready else { return }
        runningOperation = true; activeBottle = bottle
        Task {
            do { try await execute(bottle, file: file, arguments: arguments) }
            catch { self.error = Self.message(for: error); record(Self.message(for: error)) }
            runningOperation = false; activeBottle = nil
        }
    }
    func testRuntime() {
        guard !busy, let runtime else { return }
        do {
            let bottle = try store.create(name: String(localized: "Wine check \(Int(Date().timeIntervalSince1970))"), appID: nil, runtime: runtime.executable)
            refresh(); selectedBottle = bottle.id; selectedSection = .bottles
            initialize(bottle, launchNotepad: true)
        } catch { self.error = Self.message(for: error) }
    }
    func showLog() { if let lastLog { NSWorkspace.shared.open(lastLog) } }
    func stopOperation() {
        guard let bottle = activeBottle else { return }
        do {
            let runtime = try WineRuntime(selection: URL(fileURLWithPath: bottle.runtimePath))
            let server = runtime.executable.deletingLastPathComponent().appendingPathComponent("wineserver")
            guard FileManager.default.isExecutableFile(atPath: server.path) else { throw BottleError.invalidRuntime }
            let task = Process(); task.executableURL = server; task.arguments = ["-k"]
            task.environment = runtime.invocation(prefix: store.prefix(bottle.id), arguments: []).environment
            task.standardOutput = FileHandle.nullDevice; task.standardError = FileHandle.nullDevice
            try task.run()
            record(String(localized: "Stopping Windows programs in \(bottle.name)…"))
        } catch { self.error = Self.message(for: error) }
    }
}

enum SidebarItem: String, CaseIterable, Identifiable {
    case stores, bottles, activity, runtime
    var id: Self { self }
}

enum ActiveSheet: Identifiable {
    case installer(CatalogApp?)
    case newBottle
    var id: String {
        switch self {
        case .installer(let app): return "installer-" + (app?.id ?? "any")
        case .newBottle: return "new-bottle"
        }
    }
}

struct ActivityEvent: Identifiable {
    let id = UUID()
    let date: Date
    let message: String
}

private enum InstallerDownloadError: LocalizedError {
    case unavailable, invalidFormat

    var errorDescription: String? {
        switch self {
        case .unavailable: return "The publisher’s download is unavailable. Open the official download page and choose the Windows installer."
        case .invalidFormat: return "The publisher returned a file that couldn’t be opened as a Windows installer. Try the official download page."
        }
    }
}

private final class HTTPSInstallerRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(request.url?.scheme == "https" ? request : nil)
    }
}
