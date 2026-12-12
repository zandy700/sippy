import AppKit
import SippyCore
import SwiftUI

/// The everyday screen: the stores you have, one click to open them, and the stores you can add.
struct HomeView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var epic: EpicLibrary
    @Environment(\.openWindow) private var openWindow

    /// Bottles made from an installer file (not from the store catalog) that have run something.
    private var programBottles: [Bottle] {
        model.bottles.filter { $0.appID == nil && $0.state == .ready && $0.lastExecutable != nil }
    }

    var body: some View {
        let installed = CatalogApp.popular.filter { model.bottle(for: $0) != nil }
        let available = CatalogApp.popular.filter { model.bottle(for: $0) == nil }
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                if model.runtime == nil { WelcomeCard() }

                if !installed.isEmpty || !epic.playableGames.isEmpty {
                    HomeSection(title: Text("Installed")) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 340), spacing: 16)],
                                  alignment: .leading, spacing: 16) {
                            ForEach(installed) { InstalledTile(app: $0) }
                            ForEach(epic.playableGames) { EpicGameTile(game: $0) }
                        }
                    }
                }

                HomeSection(title: Text("Epic Games")) {
                    EpicHomeCard()
                }

                if !available.isEmpty {
                    HomeSection(title: Text("Available to Add"),
                                subtitle: Text("Sippy downloads the store’s Windows version and sets it up for you.")) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)],
                                  alignment: .leading, spacing: 12) {
                            ForEach(available) { AvailableCard(app: $0) }
                        }
                    }
                }

                HomeSection(title: Text("Other Windows Programs")) {
                    ForEach(programBottles) { ProgramRow(bottle: $0) }
                    HStack(spacing: 14) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                            .frame(width: 40)
                        Text("Have an installer for something else? Sippy can install any Windows .exe or .msi program.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 12)
                        Button("Install from File…") { model.sheet = .installer(nil) }
                            .disabled(model.busy)
                    }
                    .padding(14)
                    .background(CardBackground())
                }

                Text("Each store downloads and updates its own games. Compatibility varies by game, and games with anti-cheat often don’t work.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(28)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(Text("Home"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { openWindow(id: "tutorial") } label: {
                    Label("Help", systemImage: "questionmark.circle")
                }
                .help(Text("Open the Sippy tutorial"))
            }
        }
    }
}

private struct HomeSection<Content: View>: View {
    let title: Text
    var subtitle: Text?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                title.font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                if let subtitle { subtitle.foregroundStyle(.secondary) }
            }
            content
        }
    }
}

/// White (or dark) card surface with a hairline border, used for every card on Home.
struct CardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color(nsColor: .controlBackgroundColor))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator))
            .shadow(color: .black.opacity(0.05), radius: 3, y: 1)
    }
}

/// A store's color and a generic symbol. Not the publisher's logo.
private struct StoreArt: View {
    let app: CatalogApp
    var body: some View {
        ZStack {
            Color(hex: app.color)
            Color.black.opacity(0.12)
        }
    }
}

private extension CatalogApp {
    var symbol: String { isGameStore ? "gamecontroller.fill" : "app.fill" }
}

private struct InstalledTile: View {
    @EnvironmentObject var model: AppModel
    let app: CatalogApp

    var body: some View {
        if let bottle = model.bottle(for: app) {
            let running = model.activeBottle?.id == bottle.id
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    StoreArt(app: app)
                    ProgramIcon(executable: model.installedApp(app, in: bottle), size: 44) {
                        Image(systemName: app.symbol)
                            .font(.title2)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(12)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: app.name).font(.title3.weight(.bold))
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Text(verbatim: app.publisher).font(.subheadline).opacity(0.85)
                    }
                    .foregroundStyle(.white)
                    .padding(14)
                }
                .frame(height: 112)

                HStack(spacing: 8) {
                    if running {
                        Label { Text("Running") } icon: { Image(systemName: "circle.fill").foregroundStyle(.green) }
                            .imageScale(.small)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Ready to open").foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Menu {
                        CatalogActions(app: app)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help(Text("More actions"))
                    .accessibilityLabel(Text("More actions for \(app.name)"))
                    if running && app.id == "steam" {
                        Button("Quit Steam") { model.quitSteam(app, in: bottle) }
                            .disabled(!model.canQuitSteam(in: bottle))
                    } else if running {
                        Button("Stop…") { model.confirmingStop = true }
                    } else {
                        Button("Open") { model.open(app, in: bottle) }
                            .buttonStyle(.borderedProminent)
                            .disabled(model.busy)
                            .help(model.busy ? Text("Wait for the program that’s running to finish") : Text("Open \(app.name)"))
                            .accessibilityLabel(Text("Open \(app.name)"))
                    }
                }
                .font(.callout)
                .padding(12)
            }
            .background(CardBackground())
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contextMenu { CatalogActions(app: app) }
        }
    }
}

private struct AvailableCard: View {
    @EnvironmentObject var model: AppModel
    let app: CatalogApp

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: app.symbol)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(StoreArt(app: app).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: app.name).font(.headline)
                Text(verbatim: app.localizedSummary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            Spacer(minLength: 8)
            Button("Add…") { model.sheet = .installer(app) }
                .disabled(model.busy)
                .accessibilityLabel(Text("Add \(app.name)"))
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(CardBackground())
        .contextMenu { CatalogActions(app: app) }
    }
}

/// Menu actions for a store; the same verbs as its tile.
struct CatalogActions: View {
    @EnvironmentObject var model: AppModel
    let app: CatalogApp

    var body: some View {
        if let bottle = model.bottle(for: app) {
            Button("Open") { model.open(app, in: bottle) }.disabled(model.busy)
            if app.id == "steam" {
                Button("Quit Steam") { model.quitSteam(app, in: bottle) }.disabled(!model.canQuitSteam(in: bottle))
            }
            if model.activeBottle?.id == bottle.id {
                Button("Stop…") { model.confirmingStop = true }
            }
            Divider()
            Button("Show Bottle") { model.selectedBottle = bottle.id; model.selectedSection = .bottles }
            Button("Show Files in Finder") { NSWorkspace.shared.open(model.store.prefix(bottle.id)) }
        } else {
            Button("Add…") { model.sheet = .installer(app) }.disabled(model.busy)
        }
        Divider()
        Link(destination: app.downloadPage) { Text("Publisher Website") }
    }
}

/// First-run welcome, shown on Home until Sippy has Wine.
private struct WelcomeCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(alignment: .center, spacing: 22) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 88, height: 88)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text("Welcome to Sippy").font(.title.weight(.bold))
                Text("Sippy runs Windows game stores on your Mac. First it needs Wine, the free component that runs Windows programs. It’s a one-time download of about 260 MB.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                WineInstallFailure()
                HStack(spacing: 14) {
                    if let install = model.runtimeInstall, install.isActive {
                        WineInstallProgress(state: install)
                    } else {
                        Button { model.installRecommendedRuntime() } label: {
                            Text("Download Wine").padding(.horizontal, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        Button("I already have Wine…") { model.chooseRuntime() }
                            .buttonStyle(.link)
                            .disabled(model.busy)
                    }
                }
                .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.sippyBerry.opacity(0.07))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.sippyBerry.opacity(0.18)))
        )
    }
}

/// A program installed from a file. Open runs the program it ran last; the menu picks another one.
private struct ProgramRow: View {
    @EnvironmentObject var model: AppModel
    let bottle: Bottle

    var body: some View {
        let last = bottle.lastExecutable.map { URL(fileURLWithPath: $0) }
        let running = model.activeBottle?.id == bottle.id
        HStack(spacing: 14) {
            ProgramIcon(executable: last, size: 40) {
                Image(systemName: "app.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.secondary))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: bottle.name).font(.headline)
                if let last {
                    Text(verbatim: last.lastPathComponent).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Menu {
                Button("Run a Different Program…") {
                    model.chooseWindowsFile { file in model.run(bottle, file: file) }
                }
                .disabled(model.busy)
                Divider()
                Button("Show Bottle") { model.selectedBottle = bottle.id; model.selectedSection = .bottles }
                Button("Show Files in Finder") { NSWorkspace.shared.open(model.store.prefix(bottle.id)) }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(Text("More actions"))
            if running {
                Button("Stop…") { model.confirmingStop = true }
            } else if let last {
                Button("Open") { model.run(bottle, file: last, arguments: bottle.lastArguments ?? []) }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.busy)
                    .help(Text("Run \(last.lastPathComponent) again"))
            }
        }
        .padding(12)
        .background(CardBackground())
    }
}

/// The icon stored inside an installed Windows program (read from the .exe on this Mac), or
/// `fallback` while it loads or if the program has none.
struct ProgramIcon<Fallback: View>: View {
    let executable: URL?
    let size: CGFloat
    @ViewBuilder let fallback: () -> Fallback
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
            } else {
                fallback()
            }
        }
        .accessibilityHidden(true)
        .task(id: executable?.path) { image = await ProgramIconCache.shared.icon(for: executable) }
    }
}

/// Program icons by file, so each .exe is read once per change.
@MainActor final class ProgramIconCache {
    static let shared = ProgramIconCache()
    private var cache: [String: NSImage?] = [:]

    func icon(for executable: URL?) async -> NSImage? {
        guard let executable else { return nil }
        let modified = (try? executable.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        let key = "\(executable.path)|\(modified?.timeIntervalSince1970 ?? 0)"
        if let known = cache[key] { return known }
        let image = await Task.detached(priority: .utility) { () -> NSImage? in
            WindowsIcon.icoData(fromExecutable: executable).flatMap(NSImage.init(data:))
        }.value
        cache[key] = image
        return image
    }
}
