import AppKit
import SippyCore
import SwiftUI

/// Games installed in each bottle's Windows Steam, read from Steam's own files (no sign-in), with
/// Play and Add to Applications. Steam itself still installs, updates and runs them.
struct SteamGamesView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .center, spacing: 16) {
                    Image(systemName: "gamecontroller.fill").font(.system(size: 30)).foregroundStyle(.secondary)
                        .frame(width: 56, height: 56).background(CardBackground())
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Steam Games").font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
                        Text("Games installed in your bottles’ Windows Steam. Play starts Steam and the game; install and update games in Steam.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if model.steamLibraries.isEmpty {
                    Text("No Steam games are installed yet. Install Steam from Home, then install games in it.")
                        .foregroundStyle(.secondary)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(CardBackground())
                }
                ForEach(model.steamLibraries) { library in
                    EpicSection(title: Text(verbatim: library.bottle.name)) {
                        ForEach(library.games) { game in
                            SteamGameRow(game: game, bottle: library.bottle)
                            if game.id != library.games.last?.id { Divider().padding(.leading, 66) }
                        }
                    }
                }
                Text("Games with anti-cheat, such as those using BattlEye or Easy Anti-Cheat, usually don’t run under Wine.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(28)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(Text("Steam Games"))
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { model.reloadSteamGames() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                    .help(Text("Look for installed Steam games again"))
            }
        }
        .task { model.reloadSteamGames() }
    }
}

private struct SteamGameRow: View {
    @EnvironmentObject var model: AppModel
    let game: SteamGame
    let bottle: Bottle

    var body: some View {
        HStack(spacing: 14) {
            ProgramIcon(executable: SteamLibrary.mainExecutable(of: game), size: 40) {
                Image(systemName: "gamecontroller").font(.title2).foregroundStyle(.secondary).frame(width: 40, height: 40)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: game.name).font(.headline)
                Group {
                    if game.needsUpdate { Text("Steam has an update for it") } else { Text("Installed") }
                }
                .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Menu {
                Button(model.hasShortcut(name: game.name, target: .steam(bottle: bottle.id, appID: game.appID))
                       ? LocalizedStringKey("Update Shortcut in Applications") : LocalizedStringKey("Add to Applications")) {
                    model.addShortcut(name: game.name, target: .steam(bottle: bottle.id, appID: game.appID),
                                      image: model.steamGameImage(game, in: bottle))
                }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([game.installDirectory]) }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(Text("More actions"))
            .accessibilityLabel(Text("More actions for \(game.name)"))
            Button("Play") { model.playSteam(game, in: bottle) }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canQuitSteam(in: bottle))  // the same rule: free, or Steam running in this bottle
                .help(Text("Play \(game.name)"))
                .accessibilityLabel(Text("Play \(game.name)"))
        }
        .padding(12)
    }
}
