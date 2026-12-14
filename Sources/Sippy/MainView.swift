import AppKit
import SippyCore
import SwiftUI

struct MainView: View {
    @EnvironmentObject var model: AppModel

    private var sidebarSelection: Binding<SidebarItem?> {
        Binding(get: { model.selectedSection }, set: { if let item = $0 { model.selectedSection = item } })
    }

    var body: some View {
        NavigationSplitView {
            List(selection: sidebarSelection) {
                Label(SidebarItem.stores.title, systemImage: SidebarItem.stores.symbol)
                    .tag(SidebarItem.stores)
                Label(SidebarItem.epic.title, systemImage: SidebarItem.epic.symbol)
                    .tag(SidebarItem.epic)
                Label(SidebarItem.steam.title, systemImage: SidebarItem.steam.symbol)
                    .tag(SidebarItem.steam)
                // Everyday use happens on Home. The rest is for troubleshooting and power users.
                Section {
                    ForEach([SidebarItem.bottles, .activity, .runtime]) { item in
                        Label(item.title, systemImage: item.symbol).tag(item)
                    }
                } header: {
                    Text("Advanced")
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 260)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    EpicSidebarStatus()
                    SidebarStatus()
                }
            }
        } detail: {
            Group {
                switch model.selectedSection {
                case .stores: HomeView()
                case .epic: EpicLibraryView()
                case .steam: SteamGamesView()
                case .bottles: BottlesView()
                case .activity: ActivityView()
                case .runtime: RuntimeView()
                }
            }
            .frame(minWidth: 560)
            // A game asked for while something else runs (a shortcut or Play): close it and play?
            .alert(Text("\(model.activeProgramName ?? String(localized: "Another program")) is running"),
                   isPresented: Binding(get: { model.pendingLaunch != nil }, set: { if !$0 { model.pendingLaunch = nil } }),
                   presenting: model.pendingLaunch) { pending in
                if model.runningSteam {
                    Button("Quit Steam and Play \(pending.title)") { model.closeRunningAndStart() }
                } else {
                    Button("Stop It and Play \(pending.title)", role: .destructive) { model.closeRunningAndStart() }
                }
                Button("Cancel", role: .cancel) { model.pendingLaunch = nil }
            } message: { pending in
                if model.runningSteam {
                    Text("Sippy runs one program at a time. It closes Steam the normal way, then starts \(pending.title).")
                } else {
                    Text("Sippy runs one program at a time. Every Windows program in “\(model.activeBottle?.name ?? "")” closes right away, and unsaved work in them is lost. Save first.")
                }
            }
        }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .installer(let app): InstallSheet(app: app).environmentObject(model).environmentObject(model.epic)
            case .newBottle: CreateBottleSheet().environmentObject(model).environmentObject(model.epic)
            }
        }
        .confirmationDialog(Text("Stop Windows programs in “\(model.activeBottle?.name ?? "")”?"),
                            isPresented: $model.confirmingStop, titleVisibility: .visible) {
            Button("Stop Programs", role: .destructive) { model.stopOperation() }
            Button("Keep Running", role: .cancel) {}
        } message: {
            Text("Every Windows program in this bottle closes right away, and unsaved work in them is lost. Save your game first.")
        }
        .alert(Text("Something Went Wrong"), isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
            if model.lastLog != nil { Button("Show Log") { model.showLog(); model.error = nil } }
        } message: { Text(verbatim: model.error ?? "") }
        #if DEBUG
        .modifier(ScreenshotLaunchOptions())
        #endif
    }
}

#if DEBUG
/// Debug builds only: launch arguments that open a sheet or window, so documentation
/// screenshots can be taken without driving the mouse. Release builds don't contain this.
private struct ScreenshotLaunchOptions: ViewModifier {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            let defaults = UserDefaults.standard
            if let sheet = defaults.string(forKey: "SippyDebugSheet") {
                model.sheet = sheet == "new" ? .newBottle : .installer(CatalogApp.popular.first { $0.id == sheet })
            }
            if defaults.bool(forKey: "SippyDebugTutorial") { openWindow(id: "tutorial") }
            if defaults.bool(forKey: "SippyDebugSettings") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                }
            }
            if let status = defaults.string(forKey: "SippyDebugStatus") { model.record(status) }
        }
    }
}
#endif

/// Compact activity line at the bottom of the sidebar, in the place Mail and Xcode report progress.
private struct SidebarStatus: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        // Only shown while something is happening; idle history lives in the Activity Log.
        if model.busy {
            VStack(spacing: 0) {
                Divider()
                HStack(alignment: .center, spacing: 8) {
                    ProgressView().controlSize(.small)
                    Button {
                        model.selectedSection = .activity
                    } label: {
                        Text(verbatim: statusText)
                            .font(.callout)
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(Text(verbatim: model.status))
                    if model.activeBottle != nil && !model.quittingSteam {
                        Button { model.confirmingStop = true } label: {
                            Image(systemName: "stop.circle.fill").font(.title3)
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help(Text("Stop Windows programs in this bottle"))
                        .accessibilityLabel(Text("Stop…"))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
        }
    }

    private var statusText: String { model.status }
}

/// A macOS 13 counterpart to ContentUnavailableView: one symbol, a title, a sentence, and the action that fixes it.
struct EmptyState<Actions: View>: View {
    let symbol: String
    let title: Text
    let message: Text
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.tertiary)
                .padding(.bottom, 4)
            title.font(.title2.weight(.semibold))
            message
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
                .fixedSize(horizontal: false, vertical: true)
            HStack { actions }.padding(.top, 8)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension EmptyState where Actions == EmptyView {
    init(symbol: String, title: Text, message: Text) {
        self.init(symbol: symbol, title: title, message: message) { EmptyView() }
    }
}
