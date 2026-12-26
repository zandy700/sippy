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
    /// Epic Games through Legendary (EpicLibrary.swift).
    let epic: EpicLibrary
    /// settings.json: "runtime" (Wine for new bottles) and "epicBottle" (the bottle Epic games run in).
    @Published private(set) var settings: [String: String] = [:]
    private var settingsURL: URL { store.root.appendingPathComponent("settings.json") }

    init() {
        let info = Bundle.main.infoDictionary ?? [:]
        let root = (info["OBWorkspaceDataRoot"] as? String).map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Sippy")
        store = BottleStore(root: root)
        epic = EpicLibrary(dataRoot: root.standardizedFileURL)
        do {
            try store.prepare()
            bottles = try store.load()
            if FileManager.default.fileExists(atPath: settingsURL.path) {
                settings = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: settingsURL))
            }
            // settings.json may hold only other settings (such as the Epic bottle) and no Wine choice yet.
            if let saved = settings["runtime"] {
                runtimePath = saved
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
        // GameHub's Wine builds become choices in Wine settings when GameHub is installed.
        _ = try? GameHubComponents.discover().writeAdapters(into: root.appendingPathComponent("runtime", isDirectory: true))
        epic.attach(to: self)
        watchLogs()
    }
    /// Logs of programs Sippy stopped because they were stuck, so their exit isn't reported as another error.
    private var stuckLogs: Set<URL> = []
    static var stuckMessage: String {
        String(localized: "A Windows program lost its connection to Wine and got stuck, so Sippy stopped it. Open it again to continue.")
    }
    private func willStopStuckProgram(_ log: URL) { stuckLogs.insert(log.standardizedFileURL) }
    private func didStopStuckProgram() { error = Self.stuckMessage; record(Self.stuckMessage) }
    private func watchLogs() {
        let folder = store.logsRoot
        Task.detached(priority: .utility) { [weak self] in
            await WineLog.watch(folder, stopping: { [weak self] log in
                await self?.willStopStuckProgram(log)
            }, stopped: { [weak self] _ in
                await self?.didStopStuckProgram()
            })
        }
    }
    /// Merges one value into settings.json, keeping the others.
    func saveSetting(_ key: String, _ value: String?) throws {
        var updated = settings
        updated[key] = value
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(updated).write(to: settingsURL, options: .atomic)
        settings = updated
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
                    try self.saveSetting("runtime", selected.executable.path)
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
                try saveSetting("runtime", selected.executable.path)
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
    func create(name: String, appID: String? = nil, installer: URL? = nil, showBottles: Bool = true,
                then: (@MainActor (Bottle) -> Void)? = nil) {
        guard !busy else { return }
        guard let runtime else { error = String(localized: "Choose a Wine runtime in Wine settings before creating a bottle."); return }
        do {
            let bottle = try store.create(name: name, appID: appID, runtime: runtime.executable)
            refresh(); selectedBottle = bottle.id
            if showBottles { selectedSection = .bottles }
            initialize(bottle, installer: installer, then: then)
        } catch { self.error = Self.message(for: error) }
    }
    /// `then` runs after the bottle is ready and the operation has finished, so it can start another one.
    func initialize(_ initial: Bottle, installer: URL? = nil, launchNotepad: Bool = false,
                    then: (@MainActor (Bottle) -> Void)? = nil) {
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
                installFonts(in: bottle, runtime: runtime)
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
            if bottle.state == .ready, self.error == nil { then?(bottle) }
        }
    }
    /// Copies the Wine build's own fonts into the bottle when it lacks them (see `BottleFonts`).
    private func installFonts(in bottle: Bottle, runtime: WineRuntime) {
        guard let fonts = runtime.fontsDirectory else { return }
        do {
            let copied = try BottleFonts.install(from: fonts, into: store.prefix(bottle.id))
            if copied > 0 { record(String(localized: "Added \(copied) fonts to \(bottle.name).")) }
        } catch { record(String(localized: "Couldn't add fonts to \(bottle.name): \(Self.message(for: error))")) }
    }
    private func execute(_ bottle: Bottle, file: URL, arguments: [String] = [], remember: Bool = true) async throws {
        let runtime = try WineRuntime(selection: URL(fileURLWithPath: bottle.runtimePath))
        installFonts(in: bottle, runtime: runtime)
        if GameHubComponents.isAdapter(runtime.executable), (try? ProtonUserProfile.link(prefix: store.prefix(bottle.id))) == true {
            record(String(localized: "Linked the Windows user “steamuser” to this bottle’s user, so programs keep their settings."))
        }
        try await prepareForza(bottle, runtime: runtime)
        var invocation = try runtime.launch(prefix: store.prefix(bottle.id), file: file, arguments: arguments)
        let environmentFolder = store.directory(bottle.id).appendingPathComponent("process-env", isDirectory: true)
        if GameHubComponents.isAdapter(runtime.executable), FileManager.default.fileExists(atPath: environmentFolder.path) {
            invocation = invocation.adding(environment: ["WINE_PROCESS_ENV_DIR": environmentFolder.path])
        }
        record(String(localized: "Running \(file.lastPathComponent) in \(bottle.name)…"))
        activeProgram = file.lastPathComponent
        if remember { var saved = bottle; saved.lastExecutable = file.path; saved.lastArguments = arguments; try store.save(saved); refresh() }
        let executionLog = store.logURL(for: bottle.id)
        lastLog = executionLog
        let result = try await WineRunner.run(invocation, logURL: executionLog, lockURL: store.directory(bottle.id).appendingPathComponent("operation.lock"))
        guard result.exitCode == 0 || stuckLogs.contains(executionLog.standardizedFileURL) else {
            throw NSError(domain: "Sippy", code: Int(result.exitCode), userInfo: [NSLocalizedDescriptionKey: String(localized: "\(file.lastPathComponent) exited with code \(Int(result.exitCode)). Open the log for details.")])
        }
        refresh()
        if !quittingSteam, !stuckLogs.contains(executionLog.standardizedFileURL) {
            record(String(localized: "\(file.lastPathComponent) finished. Check the Windows app for its result."))
        }
    }
    func run(_ bottle: Bottle, file: URL, arguments: [String] = [], remember: Bool = true) {
        guard !busy, bottle.state == .ready else { return }
        runningOperation = true; activeBottle = bottle
        Task {
            do { try await execute(bottle, file: file, arguments: arguments, remember: remember) }
            catch { self.error = Self.message(for: error); record(Self.message(for: error)) }
            runningOperation = false; activeBottle = nil; activeProgram = nil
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
    // MARK: Epic games and per-bottle Wine

    /// The name of the Epic game running now, if any (its bottle is `activeBottle`).
    @Published private(set) var runningEpicApp: String?

    /// Runs an Epic game with the bottle's Wine under the bottle's operation lock, like any program
    /// Sippy opens, so Stop and the Running state work. Its arguments include a short-lived Epic code,
    /// so they are not saved in bottle.json or written to the log.
    func runEpicGame(_ bottle: Bottle, plan: EpicLaunchPlan, appName: String, title: String) {
        guard !busy, bottle.state == .ready else { return }
        runningOperation = true; activeBottle = bottle; runningEpicApp = appName; activeProgram = title
        record(String(localized: "Starting \(title) in \(bottle.name)…"))
        Task {
            do {
                let runtime = try WineRuntime(selection: URL(fileURLWithPath: bottle.runtimePath))
                let prefix = store.prefix(bottle.id)
                installFonts(in: bottle, runtime: runtime)
                // Games start as children of an Epic launcher stand-in, as they do under Epic's launcher.
                let parent = Bundle.main.url(forResource: "EpicGamesLauncher", withExtension: "exe")
                    .flatMap { try? EpicParent.install($0, into: prefix) }
                var extra: [String: String] = [:]
                let gameDirectory = plan.executable.deletingLastPathComponent()
                if RockstarSupport.isRockstarTitle(gameDirectory: gameDirectory) {
                    extra = try await prepareRockstar(bottle, runtime: runtime, appName: appName, gameDirectory: gameDirectory)
                }
                let log = store.logURL(for: bottle.id)
                lastLog = log
                let result = try await WineRunner.run(plan.invocation(runtime: runtime, prefix: prefix, parent: parent, extra: extra), logURL: log,
                                                      lockURL: store.directory(bottle.id).appendingPathComponent("operation.lock"))
                // Launchers often start the game and exit; stay "Running" until the bottle is idle.
                await WineRunner.waitUntilIdle(runtime: runtime, prefix: prefix)
                if stuckLogs.contains(log.standardizedFileURL) {
                    // Already reported when Sippy stopped it.
                } else if result.exitCode == 0 {
                    record(String(localized: "\(title) closed."))
                } else {
                    let message = String(localized: "\(title) exited with code \(Int(result.exitCode)). Open the log for details.")
                    self.error = message; record(message)
                }
            } catch { self.error = Self.message(for: error); record(Self.message(for: error)) }
            runningOperation = false; activeBottle = nil; runningEpicApp = nil; activeProgram = nil
        }
    }

    /// Gets a bottle ready for a Rockstar game. Rockstar's launcher and its sign-in browser need
    /// GameHub's Wine and its DXMT build for Chromium; GTA V Enhanced also needs the settings from
    /// the community fix. Returns environment for the launch.
    private func prepareRockstar(_ bottle: Bottle, runtime: WineRuntime, appName: String, gameDirectory: URL) async throws -> [String: String] {
        let prefix = store.prefix(bottle.id)
        var extra = RockstarSupport.quietLogging
        let gameHub = GameHubComponents.discover()
        if !GameHubComponents.isAdapter(runtime.executable) {
            record(String(localized: "Rockstar games need GameHub's Wine. If GameHub is installed, choose a “gamehub-…” Wine for \(bottle.name) in Bottles."))
        }
        for installer in RockstarSupport.missingInstallers(gameDirectory: gameDirectory, prefix: prefix) {
            record(String(localized: "Installing \(installer.name) in \(bottle.name)…"))
            let log = store.logURL(for: bottle.id)
            lastLog = log
            _ = try await WineRunner.run(try runtime.launch(prefix: prefix, file: installer.file, arguments: installer.arguments),
                                         logURL: log, lockURL: store.directory(bottle.id).appendingPathComponent("operation.lock"))
            await WineRunner.waitUntilIdle(runtime: runtime, prefix: prefix)
        }
        if let still = RockstarSupport.missingInstallers(gameDirectory: gameDirectory, prefix: prefix).first {
            record(String(localized: "\(still.name) didn't install in \(bottle.name). Open the log for details."))
        }
        try RockstarSupport.markLauncherFirstRun(prefix: prefix)
        if let dxmt = gameHub.dxmtForCEF {
            let folder = try RockstarSupport.writeLauncherEnvironment(dxmt: dxmt.directory,
                                                                     into: store.directory(bottle.id).appendingPathComponent("process-env", isDirectory: true))
            extra["WINE_PROCESS_ENV_DIR"] = folder.path
        }
        if RockstarSupport.needsWarmUp(prefix: prefix) {
            record(String(localized: "Starting the Rockstar Games Launcher once so it can update itself. This takes about a minute…"))
            let invocation = try runtime.launch(prefix: prefix, file: RockstarSupport.launcherExecutable(prefix: prefix))
                .adding(environment: extra)
            let log = store.logURL(for: bottle.id), lock = store.directory(bottle.id).appendingPathComponent("operation.lock")
            lastLog = log
            let started = Date()
            // The first Launcher.exe exits when it restarts itself to update, so the log is what's watched.
            let run = Task { _ = try? await WineRunner.run(invocation, logURL: log, lockURL: lock) }
            var ready = false
            for _ in 0..<150 {
                try await Task.sleep(for: .seconds(2))
                if RockstarSupport.launcherInterfaceStarted(prefix: prefix, since: started) { ready = true; break }
            }
            await WineRunner.stopAll(runtime: runtime, prefix: prefix)
            _ = await run.value
            await WineRunner.waitUntilIdle(runtime: runtime, prefix: prefix)
            if ready {
                try RockstarSupport.markWarmedUp(prefix: prefix)
                record(String(localized: "The Rockstar Games Launcher is up to date."))
            } else {
                record(String(localized: "The Rockstar Games Launcher didn't finish starting. Open the log for details."))
            }
        }
        guard appName == RockstarSupport.gtaVEnhanced else { return extra }
        if !RockstarSupport.hasGTARegistry(prefix: prefix) {
            let reg = prefix.appendingPathComponent("drive_c/sippy-gta5.reg")
            try Data(RockstarSupport.gtaRegistry.utf8).write(to: reg, options: .atomic)
            defer { try? FileManager.default.removeItem(at: reg) }
            let result = try await WineRunner.run(runtime.invocation(prefix: prefix, arguments: ["regedit.exe", "/S", "C:\\sippy-gta5.reg"]),
                                                  logURL: store.logURL(for: bottle.id),
                                                  lockURL: store.directory(bottle.id).appendingPathComponent("operation.lock"))
            await WineRunner.waitUntilIdle(runtime: runtime, prefix: prefix)
            if result.exitCode == 0 { record(String(localized: "Applied the GTA V settings to \(bottle.name).")) }
        }
        if let screen = NSScreen.screens.first, screen.safeAreaInsets.top > 0 {
            let frame = screen.frame
            let fitted = (try? RockstarSupport.fitGTAToScreen(prefix: prefix, width: Int(frame.width), fullHeight: Int(frame.height),
                                                             belowNotchHeight: Int(frame.height - screen.safeAreaInsets.top))) ?? 0
            if fitted > 0 { record(String(localized: "Set GTA V to fill the whole screen, including the area beside the notch.")) }
        }
        if (try? RockstarSupport.writeGTACommandLine(gameDirectory: gameDirectory)) == true {
            record(String(localized: "Turned on stereo sound for GTA V (commandline.txt)."))
        }
        if !RockstarSupport.hasGTAGraphicsFix(gameDirectory: gameDirectory) {
            record(String(localized: "GTA V needs a graphics fix that Sippy can't include. Install it from \(RockstarSupport.gtaFixURL.absoluteString), then play again."))
        }
        return extra
    }

    /// Sets up Forza Horizon 6 when the bottle's Steam library has it (see `ForzaSupport`): the D3D12
    /// proxy beside the game, D3DMetal under the proxy's name for it, the game's own environment and its
    /// DLL override. Needs GameHub's Wine with GPTK 4; with another Wine it only says so.
    private func prepareForza(_ bottle: Bottle, runtime: WineRuntime) async throws {
        let prefix = store.prefix(bottle.id)
        guard ForzaSupport.gameDirectory(prefix: prefix) != nil else { return }
        guard let gptk = ForzaSupport.gptkWineDirectory(runtime: runtime.executable) else {
            record(String(localized: "Forza Horizon 6 needs GameHub’s Wine with GPTK 4 in this bottle. Choose “gamehub-wine-proton-11.0 (gptk-4.0-2)” as the bottle’s Wine."))
            return
        }
        guard let proxy = Bundle.main.url(forResource: "d3d12-fh6", withExtension: "dll"),
              let hooks = Bundle.main.url(forResource: "sippy-wine-hooks", withExtension: "dylib") else {
            record(String(localized: "This copy of Sippy is missing its Forza Horizon 6 files."))
            return
        }
        do {
            try ForzaSupport.prepare(prefix: prefix, bottleDirectory: store.directory(bottle.id), gptkWine: gptk,
                                     resources: .init(proxy: proxy, hooks: hooks))
        } catch {
            record(String(localized: "Couldn't set up Forza Horizon 6 in \(bottle.name): \(Self.message(for: error))"))
            return
        }
        guard !ForzaSupport.hasRegistry(prefix: prefix) else { return }
        let reg = prefix.appendingPathComponent("drive_c/sippy-forza.reg")
        try Data(ForzaSupport.registry.utf8).write(to: reg, options: .atomic)
        defer { try? FileManager.default.removeItem(at: reg) }
        let result = try await WineRunner.run(runtime.invocation(prefix: prefix, arguments: ["regedit.exe", "/S", "C:\\sippy-forza.reg"]),
                                              logURL: store.logURL(for: bottle.id),
                                              lockURL: store.directory(bottle.id).appendingPathComponent("operation.lock"))
        await WineRunner.waitUntilIdle(runtime: runtime, prefix: prefix)
        if result.exitCode == 0 { record(String(localized: "Set up Forza Horizon 6 in \(bottle.name).")) }
    }

    // MARK: Steam games and game shortcuts

    struct SteamBottleGames: Identifiable {
        let bottle: Bottle
        let games: [SteamGame]
        var id: UUID { bottle.id }
    }
    /// The games installed in each ready bottle's Windows Steam, read from Steam's own files.
    @Published private(set) var steamLibraries: [SteamBottleGames] = []
    func reloadSteamGames() {
        steamLibraries = bottles.filter { $0.state == .ready }.compactMap { bottle in
            let games = SteamLibrary.installedGames(prefix: store.prefix(bottle.id))
            return games.isEmpty ? nil : SteamBottleGames(bottle: bottle, games: games)
        }
    }

    /// Starts a Steam game: Windows Steam with -applaunch, or, when Steam already runs in the bottle,
    /// a second steam.exe that hands the request to it and exits. Not saved as the bottle's last program.
    func playSteam(_ game: SteamGame, in bottle: Bottle) {
        guard bottle.state == .ready, let steam = SteamLibrary.steamDirectory(prefix: store.prefix(bottle.id))?.appendingPathComponent("steam.exe") else {
            error = String(localized: "Sippy couldn’t find Steam in \(bottle.name).")
            return
        }
        let base = CatalogApp.popular.first { $0.id == "steam" }?.arguments(adding: []) ?? []
        record(String(localized: "Starting \(game.name) in \(bottle.name)…"))
        if !busy {
            run(bottle, file: steam, arguments: base + ["-applaunch", game.appID], remember: false)
        } else if runningOperation, activeBottle?.id == bottle.id, !quittingSteam {
            Task {
                do { try await handOff(bottle, file: steam, arguments: base + ["-applaunch", game.appID]) }
                catch { self.error = Self.message(for: error); record(Self.message(for: error)) }
            }
        } else {
            pendingLaunch = PendingLaunch(title: game.name, target: .steam(bottle: bottle.id, appID: game.appID))
        }
    }

    /// Runs a program in a bottle where something already runs, outside the bottle's operation lock:
    /// a second steam.exe passes its arguments to the running Steam and exits.
    private func handOff(_ bottle: Bottle, file: URL, arguments: [String]) async throws {
        let runtime = try WineRuntime(selection: URL(fileURLWithPath: bottle.runtimePath))
        let prefix = store.prefix(bottle.id)
        if ForzaSupport.gameDirectory(prefix: prefix) != nil, let gptk = ForzaSupport.gptkWineDirectory(runtime: runtime.executable),
           let proxy = Bundle.main.url(forResource: "d3d12-fh6", withExtension: "dll"),
           let hooks = Bundle.main.url(forResource: "sippy-wine-hooks", withExtension: "dylib") {
            _ = try? ForzaSupport.prepare(prefix: prefix, bottleDirectory: store.directory(bottle.id), gptkWine: gptk,
                                      resources: .init(proxy: proxy, hooks: hooks))
        }
        var invocation = try runtime.launch(prefix: prefix, file: file, arguments: arguments)
        let environmentFolder = store.directory(bottle.id).appendingPathComponent("process-env", isDirectory: true)
        if GameHubComponents.isAdapter(runtime.executable), FileManager.default.fileExists(atPath: environmentFolder.path) {
            invocation = invocation.adding(environment: ["WINE_PROCESS_ENV_DIR": environmentFolder.path])
        }
        let task = Process()
        task.executableURL = invocation.executable
        task.arguments = invocation.arguments
        task.environment = invocation.environment
        task.currentDirectoryURL = invocation.workingDirectory
        task.standardInput = FileHandle.nullDevice; task.standardOutput = FileHandle.nullDevice; task.standardError = FileHandle.nullDevice
        try task.run()
    }

    /// The icon for a game's shortcut: its program's icon, else Steam's box art.
    func steamGameImage(_ game: SteamGame, in bottle: Bottle) -> NSImage? {
        if let exe = SteamLibrary.mainExecutable(of: game), let ico = WindowsIcon.icoData(fromExecutable: exe), let image = NSImage(data: ico) {
            return image
        }
        return SteamLibrary.capsuleImage(prefix: store.prefix(bottle.id), appID: game.appID).flatMap(NSImage.init(contentsOf:))
    }

    static var applicationsFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
    }
    func hasShortcut(name: String, target: GameShortcut.Target) -> Bool {
        GameShortcut.existing(for: target, name: name, in: Self.applicationsFolder) != nil
    }

    /// Puts `<name>.app` in ~/Applications; opening it starts the game through Sippy.
    func addShortcut(name: String, target: GameShortcut.Target, image: NSImage?) {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("sippy-shortcut-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: work) }
        var icon: URL?
        if let image, let png = Self.squarePNG(image, side: 512) {
            try? FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            let source = work.appendingPathComponent("source.png")
            if (try? png.write(to: source)) != nil { icon = GameShortcut.makeIcon(from: source, into: work.appendingPathComponent("icon", isDirectory: true)) }
        }
        do {
            let app = try GameShortcut.create(name: name, target: target, icon: icon, in: Self.applicationsFolder)
            record(String(localized: "Added \(name) to Applications. Search for it in Spotlight or Launchpad to start it."))
            NSWorkspace.shared.activateFileViewerSelecting([app])
            objectWillChange.send()
        } catch { self.error = Self.message(for: error) }
    }

    /// The image drawn into a transparent square, aspect kept, as PNG.
    static func squarePNG(_ image: NSImage, side: Int) -> Data? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        // Prefer the largest representation an .ico has.
        let best = image.representations.max { $0.pixelsWide * $0.pixelsHigh < $1.pixelsWide * $1.pixelsHigh }
        let size = best.map { NSSize(width: max($0.pixelsWide, 1), height: max($0.pixelsHigh, 1)) } ?? image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = CGFloat(side) / max(size.width, size.height)
        let drawn = NSSize(width: size.width * scale, height: size.height * scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        let rect = NSRect(x: (CGFloat(side) - drawn.width) / 2, y: (CGFloat(side) - drawn.height) / 2, width: drawn.width, height: drawn.height)
        if let best { best.draw(in: rect) } else { image.draw(in: rect) }
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    /// A `sippy://play` link from a game's shortcut.
    func open(link url: URL) {
        guard let target = GameShortcut.target(from: url) else { return }
        switch target {
        case let .steam(bottleID, appID):
            refresh()
            guard let bottle = bottles.first(where: { $0.id == bottleID }),
                  let game = SteamLibrary.installedGames(prefix: store.prefix(bottle.id)).first(where: { $0.appID == appID }) else {
                error = String(localized: "This game’s bottle or install is gone. Add the shortcut again from Steam Games.")
                return
            }
            selectedSection = .steam
            playSteam(game, in: bottle)
        case let .epic(appName):
            selectedSection = .epic
            Task {
                // Right after Sippy starts, the Epic library is still loading: wait for it (up to a minute).
                for _ in 0..<120 {
                    if epic.installed.contains(where: { $0.appName == appName }) { break }
                    if epic.setup != .checking, !epic.loading, epic.setup != .ready || epic.isSignedIn { break }
                    try? await Task.sleep(for: .milliseconds(500))
                }
                if !epic.installed.contains(where: { $0.appName == appName }), epic.setup == .ready { await epic.refresh() }
                guard let game = epic.installed.first(where: { $0.appName == appName }) else {
                    error = String(localized: "This Epic game isn’t installed anymore. Add the shortcut again from Epic Games.")
                    return
                }
                playEpic(game)
            }
        }
    }

    /// Plays an Epic game, or, while something else runs, asks to close it first.
    func playEpic(_ game: EpicInstalledGame) {
        if busy { pendingLaunch = PendingLaunch(title: game.title, target: .epic(appName: game.appName)) }
        else { epic.play(game) }
    }

    // MARK: Starting a game while something else runs

    struct PendingLaunch: Identifiable, Equatable {
        let title: String
        let target: GameShortcut.Target
        var id: String { title }
    }
    /// A game waiting for the program that runs now to close (asked in MainView).
    @Published var pendingLaunch: PendingLaunch?
    /// The file name of the program Sippy runs now, or the Epic game's title.
    @Published private(set) var activeProgram: String?
    var runningSteam: Bool { activeProgram?.lowercased() == "steam.exe" }
    /// What runs, as a person would name it: "Steam" rather than steam.exe.
    var activeProgramName: String? { runningSteam ? "Steam" : activeProgram }

    /// Closes what runs (Steam the normal way, anything else as Stop does), waits until Sippy is
    /// free, then starts the waiting game.
    func closeRunningAndStart() {
        guard let pending = pendingLaunch else { return }
        pendingLaunch = nil
        if quittingSteam {
            // Already closing; just wait below.
        } else if runningSteam, let bottle = activeBottle, let steam = CatalogApp.popular.first(where: { $0.id == "steam" }) {
            quitSteam(steam, in: bottle)
        } else {
            stopOperation()
        }
        record(String(localized: "Starting \(pending.title) when the program that’s running has closed…"))
        Task {
            for _ in 0..<240 where busy { try? await Task.sleep(for: .milliseconds(500)) }
            guard !busy else {
                error = String(localized: "The program that’s running didn’t close. Close it, then start \(pending.title) again.")
                return
            }
            open(link: GameShortcut.url(for: pending.target))
        }
    }


    /// Wine builds a bottle can switch to: the default, the ones bottles use, their sibling adapters
    /// (such as D3DMetal or DXMT variants) and runtimes in Sippy's data folder.
    var knownRuntimes: [URL] {
        var seeds = [runtimePath].filter { !$0.isEmpty } + bottles.map(\.runtimePath)
        if let development = Bundle.main.infoDictionary?["OBDevelopmentRuntime"] as? String { seeds.append(development) }
        return WineRuntimeChoices.known(seeds: seeds.map { URL(fileURLWithPath: $0) },
                                        runtimeRoots: [store.root.appendingPathComponent("runtime", isDirectory: true)])
    }
    func setRuntime(_ wine: URL, for bottle: Bottle) {
        guard activeBottle?.id != bottle.id else { error = Self.message(for: BottleError.busy); return }
        do {
            let updated = try store.setRuntime(wine, for: bottle.id)
            refresh()
            record(String(localized: "\(updated.name) now uses \(WineRuntimeChoices.displayName(for: URL(fileURLWithPath: updated.runtimePath)))."))
        } catch { self.error = Self.message(for: error) }
    }
    func chooseRuntime(for bottle: Bottle) {
        let panel = NSOpenPanel(); panel.title = String(localized: "Choose Wine")
        panel.message = String(localized: "Select a Wine app, runtime folder, or wine executable.")
        panel.prompt = String(localized: "Choose")
        panel.canChooseDirectories = true; panel.canChooseFiles = true; panel.allowsMultipleSelection = false
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor [weak self] in self?.setRuntime(url, for: bottle) }
        }
    }

    /// The bottle Epic games run in: the one chosen in the Epic library, else a bottle made for it,
    /// else the bottle of Epic's Windows launcher (games imported from it may need software installed
    /// there), else none yet (Play creates "Epic Games").
    var epicBottle: Bottle? {
        if let id = settings["epicBottle"], let chosen = bottles.first(where: { $0.id.uuidString == id }) { return chosen }
        return bottles.first { $0.appID == EpicLibrary.bottleAppID }
            ?? bottles.first { $0.name.compare(EpicLibrary.bottleName, options: [.caseInsensitive]) == .orderedSame }
            ?? bottles.first { $0.appID == "epic" && $0.state == .ready }
    }
    func setEpicBottle(_ bottle: Bottle) {
        do { try saveSetting("epicBottle", bottle.id.uuidString) } catch { self.error = Self.message(for: error) }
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
    case stores, epic, steam, bottles, activity, runtime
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
