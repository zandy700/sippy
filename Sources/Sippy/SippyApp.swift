import AppKit
import SippyCore
import SwiftUI

/// Receives sippy:// links from game shortcuts itself, through its own Apple Event handler, so a
/// link never opens a window of its own and reaches Sippy whether it is starting or already running.
/// One that arrives while Sippy is still starting waits for the model.
@MainActor final class SippyAppDelegate: NSObject, NSApplicationDelegate {
    private static weak var model: AppModel?
    private static var waiting: [URL] = []

    // SwiftUI installs its own URL handler while launching; ours goes in after it, and again once
    // launching is done, so it is the one macOS calls.
    func applicationWillFinishLaunching(_ notification: Notification) { installURLHandler() }
    func applicationDidFinishLaunching(_ notification: Notification) { installURLHandler() }

    private func installURLHandler() {
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:withReply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass),
                                                     andEventID: AEEventID(kAEGetURL))
    }

    @objc private func handleURL(_ event: NSAppleEventDescriptor, withReply reply: NSAppleEventDescriptor) {
        guard let text = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue, let url = URL(string: text) else { return }
        Self.receive(url)
    }

    func application(_ application: NSApplication, open urls: [URL]) { urls.forEach(Self.receive) }

    private static func receive(_ url: URL) {
        guard GameShortcut.target(from: url) != nil else { return }
        if let model { model.open(link: url) } else { waiting.append(url) }
        NSApp.activate(ignoringOtherApps: true)
        // Sippy may be running with its window closed: reopening the app shows it again.
        if !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) {
            NSWorkspace.shared.open(Bundle.main.bundleURL)
        }
    }

    static func attach(_ model: AppModel) {
        self.model = model
        let urls = waiting
        waiting = []
        urls.forEach(model.open(link:))
    }
}

@main struct SippyApp: App {
    @NSApplicationDelegateAdaptor(SippyAppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            MainView()
                .environmentObject(model)
                .environmentObject(model.epic)
                .frame(minWidth: 820, minHeight: 520)
                .onAppear { SippyAppDelegate.attach(model) }
        }
        .defaultSize(width: 1040, height: 700)
        // Links are handled by SippyAppDelegate; none opens a window.
        .handlesExternalEvents(matching: [])
        .commands { SippyCommands(model: model) }

        Window(Text("Sippy Tutorial"), id: "tutorial") {
            TutorialView()
        }
        .defaultSize(width: 700, height: 760)
        .handlesExternalEvents(matching: [])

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
