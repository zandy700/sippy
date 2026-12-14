import AppKit
import SippyCore
import SwiftUI

@main struct SippyApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            MainView()
                .environmentObject(model)
                .environmentObject(model.epic)
                .frame(minWidth: 820, minHeight: 520)
                .onOpenURL { model.open(link: $0) }
        }
        .defaultSize(width: 1040, height: 700)
        .commands { SippyCommands(model: model) }

        Window(Text("Sippy Tutorial"), id: "tutorial") {
            TutorialView()
        }
        .defaultSize(width: 700, height: 760)

        Settings {
            SettingsView().environmentObject(model)
        }
    }
}

struct SippyCommands: Commands {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Bottle…") { model.sheet = .newBottle }
                .keyboardShortcut("n")
                .disabled(model.busy)
            Button("Install a Windows Program…") { model.sheet = .installer(nil) }
                .keyboardShortcut("o")
                .disabled(model.busy)
        }
        CommandGroup(before: .sidebar) {
            ForEach(Array(SidebarItem.allCases.enumerated()), id: \.element) { index, item in
                Button(item.title) { model.selectedSection = item }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
            Divider()
        }
        CommandGroup(replacing: .help) {
            Button("Sippy Tutorial") { openWindow(id: "tutorial") }
                .keyboardShortcut("?", modifiers: .command)
        }
    }
}

extension SidebarItem {
    var title: LocalizedStringKey {
        switch self {
        case .stores: return "Home"
        case .epic: return "Epic Games"
        case .steam: return "Steam Games"
        case .bottles: return "Bottles"
        case .activity: return "Activity Log"
        case .runtime: return "Wine Settings"
        }
    }
    var symbol: String {
        switch self {
        case .stores: return "house"
        case .epic: return "gamecontroller"
        case .steam: return "gamecontroller.fill"
        case .bottles: return "shippingbox"
        case .activity: return "list.bullet.rectangle"
        case .runtime: return "wineglass"
        }
    }
}

extension Color {
    init(hex: UInt) {
        self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
    /// The berry pink of the drink in Sippy's icon. Used sparingly, only where the app speaks for itself.
    static let sippyBerry = Color(red: 0.86, green: 0.25, blue: 0.45)
}

extension CatalogApp {
    /// Catalog summaries are written in English in SippyCore; the English text is the localization key.
    var localizedSummary: String { AppModel.localizedMessage(summary) }
}
