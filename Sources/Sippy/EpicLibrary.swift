import AppKit
import Foundation
import SippyCore
import SwiftUI

/// Epic Games through Legendary: setup, sign-in, the library, installs, and launching games with Wine.
/// Legendary keeps its state (sign-in, installed games) in `<dataRoot>/Epic`.
@MainActor final class EpicLibrary: ObservableObject {
    static let bottleName = "Epic Games"
    static let bottleAppID = "epic-games"

    enum Setup: Equatable { case checking, missing, downloading(Double), ready }

    struct Operation: Equatable {
        enum Kind { case install, update, importing, uninstall }
        let kind: Kind
        let appName: String
        let title: String
        var progress = EpicInstallProgress()
        var cancelling = false
        /// Downloads stop cleanly and resume later; an import or uninstall runs to the end.
        var canCancel: Bool { (kind == .install || kind == .update) && !cancelling }
    }

    @Published private(set) var setup: Setup = .checking
    @Published var setupError: String?
    /// The Epic display name while signed in.
    @Published private(set) var account: String?
    @Published private(set) var games: [EpicGame] = []
    @Published private(set) var installed: [EpicInstalledGame] = []
    @Published private(set) var loading = false
    @Published var libraryError: String?
    @Published private(set) var operation: Operation?
    @Published private(set) var signingIn = false
    @Published var signInError: String?
    /// The game whose launch is being prepared (Legendary signs in to Epic for it first).
    @Published private(set) var preparingLaunch: String?

    let dataRoot: URL
    var configDirectory: URL { dataRoot.appendingPathComponent("Epic", isDirectory: true) }
    var gamesDirectory: URL { dataRoot.appendingPathComponent("Games", isDirectory: true) }
    private weak var app: AppModel?
    private var client: LegendaryClient?
    private var setupTask: Task<Void, Never>?
    private var operationTask: Task<Void, Never>?
    private var terminationObserver: NSObjectProtocol?
    /// Debug builds can show sample states for screenshots; nothing runs then.
    private(set) var isFixture = false

    init(dataRoot: URL) { self.dataRoot = dataRoot }

    func attach(to app: AppModel) {
        self.app = app
        #if DEBUG
        if let fixture = UserDefaults.standard.string(forKey: "SippyDebugEpic") { applyFixture(fixture); return }
        #endif
        // A download keeps running in Legendary if Sippy quits; stop it so it can resume next time.
        terminationObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                                                     object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.operationTask?.cancel() }
        }
        Task { await checkSetup() }
    }

    var isSignedIn: Bool { account != nil }
    var playableGames: [EpicInstalledGame] { installed.filter { !$0.isDLC } }
    func installedGame(_ appName: String) -> EpicInstalledGame? { installed.first { $0.appName == appName } }
    func isRunning(_ appName: String) -> Bool { app?.runningEpicApp == appName }
    /// Library games that aren't installed yet.
    var notInstalledGames: [EpicGame] { games.filter { installedGame($0.appName) == nil } }

    // MARK: Setup

    private func checkSetup() async {
        let installer = LegendaryInstaller(dataRoot: dataRoot)
        if let executable = await Task.detached(operation: { installer.installedExecutable() }).value {
            client = LegendaryClient(executable: executable, configDirectory: configDirectory)
            setup = .ready
            await refresh()
        } else {
            setup = .missing
        }
    }

    /// Downloads Legendary (about 15 MB) and checks it against its pinned checksum.
    func setUp() {
        guard setupTask == nil, !isFixture else { return }
        setupError = nil
        setup = .downloading(0)
        let installer = LegendaryInstaller(dataRoot: dataRoot)
        setupTask = Task {
            do {
                let executable = try await installer.install { fraction in
                    Task { @MainActor in
                        guard self.setupTask != nil, case .downloading = self.setup else { return }
                        self.setup = .downloading(fraction)
                    }
                }
                client = LegendaryClient(executable: executable, configDirectory: configDirectory)
                setup = .ready
                app?.record(String(localized: "Epic Games support is ready. Sign in to see your games."))
                setupTask = nil
                await refresh()
            } catch is CancellationError {
                setup = .missing; setupTask = nil
            } catch {
                setup = .missing; setupTask = nil
                setupError = AppModel.message(for: error)
            }
        }
    }
    func cancelSetUp() { setupTask?.cancel() }

    // MARK: Account and library

    func reload() { Task { await refresh() } }

    /// Reloads sign-in state and both game lists. A request during a reload runs once it finishes.
    func refresh() async {
        guard let client, !isFixture else { return }
        if loading { refreshAgain = true; return }
        loading = true
        repeat {
            refreshAgain = false
            await load(client)
        } while refreshAgain
        loading = false
    }
    private var refreshAgain = false

    private func load(_ client: LegendaryClient) async {
        do {
            let status = try await client.status()
            account = status.account
            installed = try await client.installedGames()
            games = status.isSignedIn ? try await client.ownedGames() : []
            libraryError = nil
        } catch LegendaryError.signedOut {
            // Saved sign-in expired: show the sign-in step again. Installed games stay listed.
            account = nil; games = []
            libraryError = nil
        } catch {
            libraryError = AppModel.message(for: error)
        }
    }

    func openSignInPage() { NSWorkspace.shared.open(Legendary.signInPage) }

    /// `pasted` may be the code or the whole JSON the sign-in page shows. The code is never logged.
    func signIn(pasted: String) {
        guard let client, !signingIn, !isFixture else { return }
        guard let code = EpicAuthCode.extract(pasted) else {
            signInError = AppModel.message(for: LegendaryError.invalidCode); return
        }
        signInError = nil
        signingIn = true
        Task {
            do {
                try await client.signIn(code: code)
                await refresh()
                if let account { app?.record(String(localized: "Signed in to Epic Games as \(account).")) }
            } catch {
                signInError = AppModel.message(for: error)
            }
            signingIn = false
        }
    }

    func signOut() {
        guard let client, operation == nil, !isFixture else { return }
        Task {
            do {
                try await client.signOut()
                account = nil; games = []
                app?.record(String(localized: "Signed out of Epic Games."))
            } catch { app?.error = AppModel.message(for: error) }
        }
    }

    // MARK: Installing

    func chooseInstallFolder(for game: EpicGame) {
        guard operation == nil else { return }
        try? FileManager.default.createDirectory(at: gamesDirectory, withIntermediateDirectories: true)
        let panel = NSOpenPanel()
        panel.title = String(localized: "Install \(game.title)")
        panel.message = String(localized: "Choose where to install \(game.title). Sippy makes a folder for the game inside the one you choose.")
        panel.prompt = String(localized: "Install Here")
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = gamesDirectory
        panel.begin { [weak self] response in
            guard response == .OK, let folder = panel.url else { return }
            Task { @MainActor in self?.install(game, into: folder) }
        }
    }

    func install(_ game: EpicGame, into folder: URL) {
        start(Operation(kind: .install, appName: game.appName, title: game.title),
              done: String(localized: "\(game.title) is installed.")) { client, progress in
            try await client.install(appName: game.appName, basePath: folder, progress: progress)
        }
    }

    func update(_ game: EpicInstalledGame) {
        start(Operation(kind: .update, appName: game.appName, title: game.title),
              done: String(localized: "\(game.title) is up to date.")) { client, progress in
            try await client.update(appName: game.appName, progress: progress)
        }
    }

    func chooseImportFolder(for game: EpicGame) {
        guard operation == nil else { return }
        let panel = NSOpenPanel()
        panel.title = String(localized: "Import \(game.title)")
        panel.message = String(localized: "Choose the folder \(game.title) is installed in, for example one the Epic Games Launcher made.")
        panel.prompt = String(localized: "Import")
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = false
        panel.begin { [weak self] response in
            guard response == .OK, let folder = panel.url else { return }
            Task { @MainActor in
                self?.start(Operation(kind: .importing, appName: game.appName, title: game.title),
                            done: String(localized: "\(game.title) was imported.")) { client, _ in
                    try await client.importGame(appName: game.appName, folder: folder)
                }
            }
        }
    }

    func uninstall(_ game: EpicInstalledGame) {
        start(Operation(kind: .uninstall, appName: game.appName, title: game.title),
              done: String(localized: "\(game.title) was uninstalled.")) { client, _ in
            try await client.uninstall(appName: game.appName)
        }
    }

    /// Cancelling interrupts Legendary like Control-C; a download resumes when installed again.
    func cancelOperation() {
        guard operation?.canCancel == true else { return }
        operation?.cancelling = true
        operationTask?.cancel()
    }

    private func start(_ initial: Operation, done: String,
                       _ work: @escaping (LegendaryClient, @escaping @Sendable (EpicInstallProgress) -> Void) async throws -> Void) {
        guard let client, operation == nil, !isFixture else { return }
        operation = initial
        operationTask = Task {
            do {
                try await work(client) { progress in
                    Task { @MainActor in
                        guard self.operation?.appName == initial.appName else { return }
                        self.operation?.progress = progress
                    }
                }
                app?.record(done)
            } catch is CancellationError {
                app?.record(initial.kind == .install || initial.kind == .update
                            ? String(localized: "Stopped downloading \(initial.title). Install it again to continue where it left off.")
                            : String(localized: "Stopped: \(initial.title)."))
            } catch {
                let message = AppModel.message(for: error)
                app?.error = message
                app?.record("\(initial.title): \(message)")
            }
            operation = nil
            operationTask = nil
            await refresh()
        }
    }

    // MARK: Playing

    /// Gets launch details from Legendary (which signs in to Epic for the game), then runs the game
    /// with the Epic bottle's Wine. Creates the "Epic Games" bottle first if there is none.
    func play(_ game: EpicInstalledGame) {
        guard let app, !app.busy, preparingLaunch == nil, !isFixture else { return }
        if let bottle = app.epicBottle {
            if bottle.state == .ready {
                launch(game, in: bottle)
            } else {
                app.initialize(bottle) { [weak self] ready in self?.launch(game, in: ready) }
            }
            return
        }
        guard app.runtime != nil else {
            app.error = String(localized: "Choose a Wine runtime in Wine settings before creating a bottle."); return
        }
        app.record(String(localized: "Making the “\(Self.bottleName)” bottle for Epic games…"))
        app.create(name: Self.bottleName, appID: Self.bottleAppID, showBottles: false) { [weak self, weak app] bottle in
            app?.setEpicBottle(bottle)
            self?.launch(game, in: bottle)
        }
    }

    private func launch(_ game: EpicInstalledGame, in bottle: Bottle) {
        guard let app, let client, !app.busy else { return }
        preparingLaunch = game.appName
        app.record(String(localized: "Signing in to Epic for \(game.title)…"))
        Task {
            defer { preparingLaunch = nil }
            do {
                let runtime = try WineRuntime(selection: URL(fileURLWithPath: bottle.runtimePath))
                let parameters = try await client.launchParameters(appName: game.appName, wine: runtime.executable,
                                                                   prefix: app.store.prefix(bottle.id))
                let plan = try EpicLaunchPlan(parameters: parameters)
                app.runEpicGame(bottle, plan: plan, appName: game.appName, title: game.title)
            } catch {
                if case LegendaryError.signedOut = error { account = nil; games = [] }
                app.error = AppModel.message(for: error)
                app.record("\(game.title): \(AppModel.message(for: error))")
            }
        }
    }

    // MARK: Debug fixture

    #if DEBUG
    /// `-SippyDebugEpic missing|downloading|signedOut|library`: sample states for documentation
    /// screenshots. Sample titles are made up; nothing is downloaded or run.
    private func applyFixture(_ name: String) {
        isFixture = true
        switch name {
        case "missing": setup = .missing
        case "downloading": setup = .downloading(0.42)
        case "signedOut": setup = .ready
        default:
            setup = .ready
            account = "Sippy Tester"
            games = [EpicGame(appName: "Aurora", title: "Aurora Drift"),
                     EpicGame(appName: "Basalt", title: "Basalt Kingdoms", dlcCount: 2),
                     EpicGame(appName: "Cinder", title: "Cinder & Sail"),
                     EpicGame(appName: "Lumen", title: "Lumen Tactics"),
                     EpicGame(appName: "Orbit", title: "Orbit Racers", thirdPartyStore: "The EA app"),
                     EpicGame(appName: "Tidal", title: "Tidal Garden")]
            installed = [EpicInstalledGame(appName: "Aurora", title: "Aurora Drift", installPath: "/nonexistent/Aurora",
                                           executable: "Aurora.exe", installSize: 48_318_382_080, version: "1.0"),
                         EpicInstalledGame(appName: "Cinder", title: "Cinder & Sail", installPath: "/nonexistent/Cinder",
                                           executable: "Cinder.exe", installSize: 7_516_192_768, version: "2.3")]
            var progress = EpicInstallProgress()
            progress.fraction = 0.37; progress.eta = "00:41:10"; progress.downloadedMiB = 9_830; progress.downloadSizeMiB = 26_570
            operation = Operation(kind: .install, appName: "Lumen", title: "Lumen Tactics", progress: progress)
        }
    }
    #endif
}
