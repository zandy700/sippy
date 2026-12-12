import AppKit
import SippyCore
import SwiftUI

struct BottlesView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Group {
            if model.bottles.isEmpty {
                EmptyState(symbol: "shippingbox",
                           title: Text("No Bottles"),
                           message: Text("A bottle is a separate Windows environment with its own C: drive. Adding a store on Home creates one for it automatically.")) {
                    Button("Go to Home") { model.selectedSection = .stores }
                    Button("New Bottle…") { model.sheet = .newBottle }.disabled(model.busy)
                }
            } else {
                VStack(spacing: 0) {
                    table.frame(minHeight: 140)
                    Divider()
                    BottleDetail(bottle: model.bottles.first { $0.id == model.selectedBottle })
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .navigationTitle(Text("Bottles"))
        .onAppear {
            // Open with a bottle selected so its actions are visible straight away.
            if model.selectedBottle == nil || !model.bottles.contains(where: { $0.id == model.selectedBottle }) {
                model.selectedBottle = model.bottles.first?.id
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { model.sheet = .newBottle } label: {
                    Label("New Bottle…", systemImage: "plus")
                }
                .help(Text("Create an empty bottle"))
                .disabled(model.busy)
            }
        }
    }

    private var table: some View {
        Table(model.bottles, selection: $model.selectedBottle) {
            TableColumn("Name") { bottle in
                Label { Text(verbatim: bottle.name) } icon: { Image(systemName: "shippingbox").foregroundStyle(.secondary) }
            }
            .width(min: 160, ideal: 240)
            TableColumn("Status") { bottle in
                BottleStatusLabel(bottle: bottle)
            }
            .width(min: 90, ideal: 120)
            TableColumn("Last Program") { bottle in
                Text(verbatim: bottle.lastExecutable.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "—")
                    .foregroundStyle(bottle.lastExecutable == nil ? .tertiary : .primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .width(min: 120, ideal: 200)
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let bottle = bottle(ids) { BottleActions(bottle: bottle, style: .menu) }
        } primaryAction: { ids in
            guard let bottle = bottle(ids), bottle.state == .ready, let path = bottle.lastExecutable, !model.busy else { return }
            model.run(bottle, file: URL(fileURLWithPath: path), arguments: bottle.lastArguments ?? [])
        }
    }

    private func bottle(_ ids: Set<UUID>) -> Bottle? {
        guard let id = ids.first else { return nil }
        return model.bottles.first { $0.id == id }
    }
}

struct BottleStatusLabel: View {
    @EnvironmentObject var model: AppModel
    let bottle: Bottle

    var body: some View {
        if model.activeBottle?.id == bottle.id {
            Label { Text("Running") } icon: { Image(systemName: "circle.fill").foregroundStyle(.blue) }
                .imageScale(.small)
        } else {
            switch bottle.state {
            case .ready:
                Label { Text("Ready") } icon: { Image(systemName: "circle.fill").foregroundStyle(.green) }
                    .imageScale(.small)
            case .creating:
                Label { Text("Setting Up") } icon: { Image(systemName: "circle.dotted").foregroundStyle(.secondary) }
                    .imageScale(.small)
            case .failed:
                Label { Text("Needs Attention") } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                    .imageScale(.small)
            }
        }
    }
}

private struct BottleDetail: View {
    @EnvironmentObject var model: AppModel
    let bottle: Bottle?

    var body: some View {
        if let bottle {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: bottle.name).font(.title3.weight(.semibold))
                    BottleStatusLabel(bottle: bottle).foregroundStyle(.secondary)
                    Spacer()
                }
                BottleWineMenu(bottle: bottle)
                if let message = bottle.lastError {
                    Label {
                        Text(verbatim: AppModel.localizedMessage(message)).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    .font(.callout)
                }
                HStack {
                    BottleActions(bottle: bottle, style: .buttons)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(.background)
        } else {
            Text("Select a bottle to run a Windows program in it.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 80)
                .background(.background)
        }
    }
}

/// The bottle's Wine, with the other Wine builds Sippy knows about. Some games need a particular one,
/// for example a D3DMetal build for DirectX 12.
private struct BottleWineMenu: View {
    @EnvironmentObject var model: AppModel
    let bottle: Bottle

    var body: some View {
        let current = URL(fileURLWithPath: bottle.runtimePath)
        HStack(spacing: 6) {
            Text("Wine").foregroundStyle(.secondary)
            Menu {
                ForEach(model.knownRuntimes, id: \.path) { wine in
                    Button {
                        model.setRuntime(wine, for: bottle)
                    } label: {
                        if wine.path == current.path {
                            Label { Text(verbatim: WineRuntimeChoices.displayName(for: wine)) } icon: { Image(systemName: "checkmark") }
                        } else {
                            Text(verbatim: WineRuntimeChoices.displayName(for: wine))
                        }
                    }
                }
                Divider()
                Button("Choose…") { model.chooseRuntime(for: bottle) }
            } label: {
                Text(verbatim: WineRuntimeChoices.displayName(for: current))
            }
            .fixedSize()
            .disabled(model.activeBottle?.id == bottle.id || bottle.state == .creating)
            .help(Text(verbatim: bottle.runtimePath))
            if (try? WineRuntime(selection: current)) == nil {
                Label { Text("This Wine is missing. Choose another.") } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
        }
        .font(.callout)
    }
}

/// One set of bottle verbs, rendered as detail-pane buttons or as a context menu.
private struct BottleActions: View {
    enum Style { case buttons, menu }
    @EnvironmentObject var model: AppModel
    let bottle: Bottle
    let style: Style

    var body: some View {
        if bottle.state == .failed {
            Button("Retry Setup") { model.initialize(bottle) }.disabled(model.busy)
        }
        if bottle.state == .ready {
            if style == .buttons {
                Button("Run a Windows Program…") { chooseAndRun() }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.busy)
            } else {
                Button("Run a Windows Program…") { chooseAndRun() }.disabled(model.busy)
            }
            if let path = bottle.lastExecutable {
                Button("Run \(URL(fileURLWithPath: path).lastPathComponent) Again") {
                    model.run(bottle, file: URL(fileURLWithPath: path), arguments: bottle.lastArguments ?? [])
                }
                .disabled(model.busy)
            }
        }
        if style == .menu { Divider() }
        if style == .buttons { Spacer() }
        Button {
            NSWorkspace.shared.open(model.store.prefix(bottle.id))
        } label: {
            Label("Show Files in Finder", systemImage: "folder")
        }
        .help(Text("Open this bottle’s folder, including drive_c, in Finder"))
    }

    private func chooseAndRun() {
        model.chooseWindowsFile { file in model.run(bottle, file: file) }
    }
}
