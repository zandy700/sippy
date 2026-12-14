import AppKit
import SippyCore
import SwiftUI

/// Epic Games Library: set up Legendary, sign in, then install, import and play games.
struct EpicLibraryView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var epic: EpicLibrary
    @State private var query = ""
    @State private var confirmingSignOut = false
    @State private var uninstalling: EpicInstalledGame?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                switch epic.setup {
                case .checking:
                    ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                case .missing, .downloading:
                    EpicSetupCard()
                case .ready:
                    if epic.isSignedIn { library } else { EpicSignInCard() }
                }
                notes
            }
            .padding(28)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(Text("Epic Games"))
        .modifier(LibrarySearch(enabled: epic.setup == .ready && epic.isSignedIn, query: $query))
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if epic.setup == .ready && epic.isSignedIn {
                    Button { epic.reload() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                        .help(Text("Check Epic for your games again"))
                        .disabled(epic.loading)
                }
            }
        }
        .confirmationDialog(Text("Sign out of Epic Games?"), isPresented: $confirmingSignOut, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) { epic.signOut() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Installed games stay on this Mac. Sign in again to play them.")
        }
        .confirmationDialog(Text("Uninstall “\(uninstalling?.title ?? "")”?"),
                            isPresented: Binding(get: { uninstalling != nil }, set: { if !$0 { uninstalling = nil } }),
                            titleVisibility: .visible, presenting: uninstalling) { game in
            Button("Uninstall", role: .destructive) { epic.uninstall(game) }
            Button("Cancel", role: .cancel) {}
        } message: { game in
            Text("Sippy deletes the game’s files from \(game.installPath). The game stays in your Epic library, so you can install it again.")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            EpicArt(size: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text("Epic Games Library").font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
                Text("Sippy installs your Epic games with Legendary, a free and open-source Epic Games client, and runs them with Wine.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Library

    private func matches(_ title: String) -> Bool {
        query.isEmpty || title.localizedCaseInsensitiveContains(query.trimmingCharacters(in: .whitespaces))
    }

    @ViewBuilder private var library: some View {
        accountBar
        if let message = epic.libraryError { ProblemLabel(text: message) }
        if let operation = epic.operation, epic.installedGame(operation.appName) == nil,
           !epic.games.contains(where: { $0.appName == operation.appName }) {
            // An operation on something not listed (yet): still show its progress.
            EpicOperationRow(operation: operation).padding(14).background(CardBackground())
        }
        let installed = epic.playableGames.filter { matches($0.title) }
        let available = epic.notInstalledGames.filter { matches($0.title) }
        EpicSection(title: Text("Installed")) {
            if installed.isEmpty {
                Group {
                    if query.isEmpty {
                        Text("No Epic games are installed yet. Install one below, or import a game folder you already have.")
                    } else {
                        Text("No installed games match your search.")
                    }
                }
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(installed) { game in
                    EpicInstalledRow(game: game, uninstall: { uninstalling = game })
                    if game.id != installed.last?.id { Divider().padding(.leading, 66) }
                }
            }
        }
        EpicSection(title: Text("In Your Library"),
                    trailing: epic.loading ? AnyView(ProgressView().controlSize(.small)) : nil) {
            if available.isEmpty {
                Group {
                    if epic.loading {
                        Text("Getting your games from Epic…")
                    } else if query.isEmpty {
                        Text("Every game in your library is installed.")
                    } else {
                        Text("No games match your search.")
                    }
                }
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(available) { game in
                    EpicLibraryRow(game: game)
                    if game.id != available.last?.id { Divider().padding(.leading, 66) }
                }
            }
        }
    }

    private var accountBar: some View {
        HStack(spacing: 12) {
            Label {
                Text("Signed in as \(epic.account ?? "")")
            } icon: {
                Image(systemName: "person.crop.circle.fill").foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            EpicBottlePicker()
            Menu {
                Button("Sign Out…") { confirmingSignOut = true }.disabled(epic.operation != nil)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(Text("More actions"))
        }
        .font(.callout)
        .padding(12)
        .background(CardBackground())
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Games with anti-cheat, such as GTA Online or games that use BattlEye or Easy Anti-Cheat, usually don’t run under Wine. Single-player games have the best chance.")
            HStack(spacing: 4) {
                Text("Legendary is free software under the GNU GPL v3, made by its own developers.")
                Link(destination: Legendary.projectPage) { Text("About Legendary") }
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The search field, shown only once there is a library to search.
private struct LibrarySearch: ViewModifier {
    let enabled: Bool
    @Binding var query: String
    func body(content: Content) -> some View {
        if enabled { content.searchable(text: $query, prompt: Text("Search Your Games")) } else { content }
    }
}

/// Epic-ish slate color and a generic controller symbol. Not Epic's logo.
struct EpicArt: View {
    var size: CGFloat = 40
    var body: some View {
        Image(systemName: "gamecontroller.fill")
            .font(.system(size: size * 0.45))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous).fill(Color(hex: 0x2F3440)))
            .accessibilityHidden(true)
    }
}

struct EpicSection<Content: View>: View {
    let title: Text
    var trailing: AnyView?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                title.font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                if let trailing { trailing }
            }
            VStack(spacing: 0) { content }
                .background(CardBackground())
        }
    }
}

private struct ProblemLabel: View {
    let text: String
    var body: some View {
        Label { Text(verbatim: text).fixedSize(horizontal: false, vertical: true) } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        .font(.callout)
    }
}

// MARK: - Setup and sign-in

private struct EpicSetupCard: View {
    @EnvironmentObject var epic: EpicLibrary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Set up Epic Games").font(.title3.weight(.semibold))
            Text("Epic’s own Windows launcher can’t install games under Wine. Sippy uses Legendary instead: it signs in to your Epic account, downloads your games, and Sippy runs them with Wine. Legendary is a one-time download of about 15 MB.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let error = epic.setupError { ProblemLabel(text: error) }
            HStack(spacing: 12) {
                if case .downloading(let fraction) = epic.setup {
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: fraction).frame(width: 220)
                        Text("Downloading Legendary…").font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Cancel") { epic.cancelSetUp() }.controlSize(.small)
                } else {
                    Button("Set Up Epic Games") { epic.setUp() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .help(Text("Download Legendary (about 15 MB) from GitHub and check it before use"))
                }
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardBackground())
    }
}

private struct EpicSignInCard: View {
    @EnvironmentObject var epic: EpicLibrary
    @State private var pasted = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Sign in to Epic Games").font(.title3.weight(.semibold))
            step(1, Text("Open Epic’s sign-in page in your browser and sign in.")) {
                Button("Open Sign-In Page") { epic.openSignInPage() }
            }
            step(2, Text("The page then shows a short block of text. Copy the value after “authorizationCode” (or copy all of it) and paste it here.")) {
                HStack {
                    TextField(text: $pasted, prompt: Text("authorizationCode")) { Text("Code") }
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 360)
                        .disabled(epic.signingIn)
                        .onSubmit { signIn() }
                    if epic.signingIn {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Sign In") { signIn() }
                            .buttonStyle(.borderedProminent)
                            .disabled(pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            if let error = epic.signInError { ProblemLabel(text: error) }
            Text("Each code works once and expires after a few minutes. Sippy passes it to Legendary and doesn’t keep it; Legendary saves your sign-in on this Mac.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardBackground())
    }

    private func signIn() {
        epic.signIn(pasted: pasted)
    }

    private func step<Content: View>(_ number: Int, _ text: Text, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(verbatim: "\(number)")
                .font(.callout.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.accentColor))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                text.fixedSize(horizontal: false, vertical: true)
                content()
            }
        }
    }
}

/// Which bottle Epic games run in. Its Wine can be changed under Bottles.
private struct EpicBottlePicker: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let ready = model.bottles.filter { $0.state == .ready }
        HStack(spacing: 6) {
            Text("Games run in").foregroundStyle(.secondary)
            Menu {
                ForEach(ready) { bottle in
                    Button {
                        model.setEpicBottle(bottle)
                    } label: {
                        if bottle.id == model.epicBottle?.id {
                            Label { Text(verbatim: bottle.name) } icon: { Image(systemName: "checkmark") }
                        } else {
                            Text(verbatim: bottle.name)
                        }
                    }
                }
                if let bottle = model.epicBottle {
                    Divider()
                    Button("Show Bottle") { model.selectedBottle = bottle.id; model.selectedSection = .bottles }
                }
            } label: {
                if let bottle = model.epicBottle {
                    Text(verbatim: bottle.name)
                } else {
                    Text("New “\(EpicLibrary.bottleName)” bottle")
                }
            }
            .fixedSize()
            .disabled(model.busy)
            .help(Text("The bottle Epic games run in. Change its Wine under Bottles."))
        }
    }
}

// MARK: - Rows

private struct EpicInstalledRow: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var epic: EpicLibrary
    let game: EpicInstalledGame
    let uninstall: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            ProgramIcon(executable: game.executableURL, size: 40) { EpicArt(size: 40) }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: game.title).font(.headline)
                if let operation = epic.operation, operation.appName == game.appName {
                    EpicOperationStatus(operation: operation)
                } else {
                    Group {
                        if epic.isRunning(game.appName) {
                            Text("Running")
                        } else if epic.preparingLaunch == game.appName {
                            Text("Signing in to Epic…")
                        } else if game.installSize > 0 {
                            Text("Installed · \(ByteCountFormatter.string(fromByteCount: game.installSize, countStyle: .file))")
                        } else {
                            Text("Installed")
                        }
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Menu {
                Button("Update") { epic.update(game) }.disabled(epic.operation != nil)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: game.installPath)]) }
                Button(model.hasShortcut(name: game.title, target: .epic(appName: game.appName)) ? LocalizedStringKey("Update Shortcut in Applications") : LocalizedStringKey("Add to Applications")) {
                    model.addShortcut(name: game.title, target: .epic(appName: game.appName),
                                      image: game.executableURL.flatMap { WindowsIcon.icoData(fromExecutable: $0) }.flatMap(NSImage.init(data:)))
                }
                Divider()
                Button("Uninstall…") { uninstall() }
                    .disabled(epic.operation != nil || epic.isRunning(game.appName))
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(Text("More actions"))
            .accessibilityLabel(Text("More actions for \(game.title)"))
            EpicPlayButton(game: game)
        }
        .padding(12)
    }
}

/// Play, or Stop… while it runs. Shared by the library and Home.
struct EpicPlayButton: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var epic: EpicLibrary
    let game: EpicInstalledGame

    var body: some View {
        if let operation = epic.operation, operation.appName == game.appName {
            Button("Cancel") { epic.cancelOperation() }.disabled(!operation.canCancel)
        } else if epic.isRunning(game.appName) {
            Button("Stop…") { model.confirmingStop = true }
        } else if epic.preparingLaunch == game.appName {
            ProgressView().controlSize(.small)
        } else {
            Button("Play") { epic.play(game) }
                .buttonStyle(.borderedProminent)
                .disabled(model.busy || epic.preparingLaunch != nil)
                .help(model.busy ? Text("Wait for the program that’s running to finish") : Text("Play \(game.title)"))
                .accessibilityLabel(Text("Play \(game.title)"))
        }
    }
}

private struct EpicLibraryRow: View {
    @EnvironmentObject var epic: EpicLibrary
    let game: EpicGame

    var body: some View {
        HStack(spacing: 14) {
            EpicArt(size: 40).opacity(0.75)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: game.title).font(.headline)
                if let operation = epic.operation, operation.appName == game.appName {
                    EpicOperationStatus(operation: operation)
                } else if let store = game.thirdPartyStore {
                    Text("Installed through \(store), not Epic").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("Not installed").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let operation = epic.operation, operation.appName == game.appName {
                Button("Cancel") { epic.cancelOperation() }.disabled(!operation.canCancel)
            } else if game.thirdPartyStore == nil {
                Menu {
                    Button("Import Existing Folder…") { epic.chooseImportFolder(for: game) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .disabled(epic.operation != nil)
                .help(Text("More actions"))
                .accessibilityLabel(Text("More actions for \(game.title)"))
                Button("Install…") { epic.chooseInstallFolder(for: game) }
                    .disabled(epic.operation != nil)
                    .help(epic.operation != nil ? Text("Wait for the current download to finish") : Text("Install \(game.title)"))
            }
        }
        .padding(12)
    }
}

/// An install, update, import or uninstall that isn't attached to a listed game.
private struct EpicOperationRow: View {
    @EnvironmentObject var epic: EpicLibrary
    let operation: EpicLibrary.Operation

    var body: some View {
        HStack(spacing: 14) {
            EpicArt(size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: operation.title).font(.headline)
                EpicOperationStatus(operation: operation)
            }
            Spacer()
            Button("Cancel") { epic.cancelOperation() }.disabled(!operation.canCancel)
        }
    }
}

struct EpicOperationStatus: View {
    let operation: EpicLibrary.Operation

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let fraction = operation.progress.fraction {
                ProgressView(value: fraction).frame(maxWidth: 280)
            } else {
                ProgressView().progressViewStyle(.linear).frame(maxWidth: 280)
            }
            Text(verbatim: detail).font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private var detail: String {
        if operation.cancelling { return String(localized: "Stopping…") }
        let progress = operation.progress
        switch operation.kind {
        case .importing: return String(localized: "Importing…")
        case .uninstall: return String(localized: "Uninstalling…")
        case .install, .update:
            guard let fraction = progress.fraction else { return String(localized: "Preparing download…") }
            let percent = fraction.formatted(.percent.precision(.fractionLength(0)))
            if let downloaded = progress.downloadedMiB, let total = progress.downloadSizeMiB, total > 0 {
                let done = ByteCountFormatter.string(fromByteCount: Int64(downloaded * 1_048_576), countStyle: .file)
                let all = ByteCountFormatter.string(fromByteCount: Int64(total * 1_048_576), countStyle: .file)
                if let eta = progress.eta, fraction > 0 { return String(localized: "\(percent) · \(done) of \(all) · \(eta) left") }
                return String(localized: "\(percent) · \(done) of \(all)")
            }
            if let eta = progress.eta, fraction > 0 { return String(localized: "\(percent) · \(eta) left") }
            return String(localized: "Downloading… \(percent)")
        }
    }
}

// MARK: - Home

/// The Epic Games entry on Home: setup, sign-in or a summary of the library.
struct EpicHomeCard: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var epic: EpicLibrary

    var body: some View {
        HStack(spacing: 14) {
            EpicArt(size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text("Epic Games Library").font(.headline)
                Group {
                    if let operation = epic.operation {
                        Text(verbatim: operation.title + " · ") + Text(verbatim: EpicOperationStatusText(operation: operation).text)
                    } else if epic.setup != .ready {
                        Text("Install and play your Epic games. Sippy uses Legendary because Epic’s launcher can’t install games under Wine.")
                    } else if !epic.isSignedIn {
                        Text("Sign in to Epic Games to see your library.")
                    } else {
                        Text("\(epic.games.count) games in your library · \(epic.playableGames.count) installed")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: false)
            }
            Spacer(minLength: 8)
            Button {
                model.selectedSection = .epic
            } label: {
                if epic.setup != .ready { Text("Set Up…") } else if !epic.isSignedIn { Text("Sign In…") } else { Text("Open Library") }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardBackground())
    }
}

/// One-line operation text for places without room for a progress bar.
struct EpicOperationStatusText {
    let operation: EpicLibrary.Operation
    var text: String {
        switch operation.kind {
        case .importing: return String(localized: "Importing…")
        case .uninstall: return String(localized: "Uninstalling…")
        case .install, .update:
            guard let fraction = operation.progress.fraction else { return String(localized: "Preparing download…") }
            return String(localized: "Downloading… \(fraction.formatted(.percent.precision(.fractionLength(0))))")
        }
    }
}

/// An installed Epic game on Home, beside the stores.
struct EpicGameTile: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var epic: EpicLibrary
    let game: EpicInstalledGame

    var body: some View {
        let running = epic.isRunning(game.appName)
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                ZStack { Color(hex: 0x2F3440); Color.black.opacity(0.12) }
                ProgramIcon(executable: game.executableURL, size: 44) {
                    Image(systemName: "gamecontroller.fill").font(.title2).foregroundStyle(.white.opacity(0.75))
                }
                .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: game.title).font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(verbatim: "Epic Games").font(.subheadline).opacity(0.85)
                }
                .foregroundStyle(.white)
                .padding(14)
            }
            .frame(height: 112)
            HStack(spacing: 8) {
                if running {
                    Label { Text("Running") } icon: { Image(systemName: "circle.fill").foregroundStyle(.green) }
                        .imageScale(.small).foregroundStyle(.secondary)
                } else if let operation = epic.operation, operation.appName == game.appName {
                    Text(verbatim: EpicOperationStatusText(operation: operation).text).foregroundStyle(.secondary)
                } else {
                    Text("Ready to play").foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Menu {
                    Button("Show in Epic Games Library") { model.selectedSection = .epic }
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: game.installPath)]) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(Text("More actions"))
                .accessibilityLabel(Text("More actions for \(game.title)"))
                EpicPlayButton(game: game)
            }
            .font(.callout)
            .padding(12)
        }
        .background(CardBackground())
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Epic download progress at the bottom of the sidebar, so it stays visible on other screens.
struct EpicSidebarStatus: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var epic: EpicLibrary

    var body: some View {
        if let operation = epic.operation {
            VStack(spacing: 0) {
                Divider()
                Button {
                    model.selectedSection = .epic
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: operation.title).font(.callout).lineLimit(1)
                        if let fraction = operation.progress.fraction {
                            ProgressView(value: fraction).controlSize(.small)
                        } else {
                            ProgressView().progressViewStyle(.linear).controlSize(.small)
                        }
                        Text(verbatim: EpicOperationStatusText(operation: operation).text)
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
        }
    }
}
