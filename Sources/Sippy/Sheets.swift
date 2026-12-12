import AppKit
import SippyCore
import SwiftUI

/// Adds a catalog store, or installs any Windows program from a file, in two plain steps:
/// get the installer, then install. Bottle choices are tucked under Options.
struct InstallSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    let app: CatalogApp?
    @State private var name = ""
    @State private var installerPath = ""
    @State private var destination = "new"
    @State private var downloadTask: Task<Void, Never>?
    @State private var downloadError: String?
    @State private var showOptions = false

    private var installer: URL? { InstallerFile.resolve(installerPath) }
    private var installerBottles: [Bottle] {
        model.bottles.filter { bottle in
            bottle.state == .ready || (bottle.state == .failed && app.map { $0.id == bottle.appID } == true)
        }
    }
    private var destinationBottle: Bottle? { installerBottles.first { $0.id.uuidString == destination } }
    private var nameError: String? {
        guard let valid = try? BottleStore.validateName(name) else { return AppModel.message(for: BottleError.invalidName) }
        let duplicate = model.bottles.contains { $0.name.compare(valid, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        return duplicate ? AppModel.message(for: BottleError.duplicateName) : nil
    }
    private var canInstall: Bool {
        guard installer != nil, !model.busy, downloadTask == nil else { return false }
        if destination != "new" { return destinationBottle != nil }
        return model.runtime != nil && nameError == nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 14) {
                step(1, title: Text("Get the installer")) { installerStep }
                step(2, title: Text("Install")) { installStep }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)

            Divider()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Install") { startInstaller() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canInstall)
            }
            .padding(16)
        }
        .frame(width: 540)
        .onAppear {
            guard let app else { return }
            name = app.suggestedBottleName
            if let existing = installerBottles.first(where: { $0.appID == app.id }) {
                destination = existing.id.uuidString
            }
            if let cached = model.cachedInstaller(for: app) { installerPath = cached.path }
        }
        .onDisappear { downloadTask?.cancel() }
        .onChange(of: installerPath) { _ in
            if app == nil, name.isEmpty, let installer {
                let stem = installer.deletingPathExtension().lastPathComponent
                name = String(stem.map { $0.isLetter || $0.isNumber || " _-".contains($0) ? $0 : " " }.prefix(60))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: app == nil ? "square.and.arrow.down" : (app!.isGameStore ? "gamecontroller.fill" : "app.fill"))
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(app.map { Color(hex: $0.color) } ?? Color.secondary))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Group {
                    if let app { Text("Add \(app.name)") } else { Text("Install a Windows Program") }
                }
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                Group {
                    if let app { Text(verbatim: app.localizedSummary) } else { Text("Use a Windows .exe or .msi installer you already have.") }
                }
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(24)
    }

    private func step<Content: View>(_ number: Int, title: Text, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(verbatim: "\(number)")
                .font(.callout.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.accentColor))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                title.font(.headline)
                content()
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(CardBackground())
    }

    @ViewBuilder private var installerStep: some View {
        if downloadTask != nil {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Downloading the installer…").foregroundStyle(.secondary)
            }
        } else if let installer {
            HStack {
                Label { Text("\(installer.lastPathComponent) is ready") } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                }
                Spacer()
                Button("Choose Another…") { model.chooseWindowsFile { installerPath = $0.path } }
                    .buttonStyle(.link)
            }
        } else {
            HStack(spacing: 10) {
                if let app, app.installer != nil {
                    Button("Download Installer") { download(app) }.buttonStyle(.borderedProminent)
                    Text("or").foregroundStyle(.secondary)
                    Button("Choose a File…") { model.chooseWindowsFile { installerPath = $0.path } }
                } else if let app {
                    Link(destination: app.downloadPage) { Text("Open the Download Page") }
                    Text("then").foregroundStyle(.secondary)
                    Button("Choose the File…") { model.chooseWindowsFile { installerPath = $0.path } }
                } else {
                    Button("Choose a File…") { model.chooseWindowsFile { installerPath = $0.path } }
                        .buttonStyle(.borderedProminent)
                }
            }
            if let app, app.installer == nil {
                Text("On the publisher’s site, pick the Windows download.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        if let downloadError { problem(downloadError) }
        if !installerPath.isEmpty && installer == nil {
            problem(String(localized: "Choose an existing Windows .exe or .msi file."))
        }
    }

    @ViewBuilder private var installStep: some View {
        if destination == "new" && model.runtime == nil {
            Text("Sippy needs Wine before it can install Windows programs.")
                .foregroundStyle(.secondary)
            HStack { WineActions(prominent: false) }
        } else {
            Group {
                if let bottle = destinationBottle {
                    Text("Sippy installs it in the “\(bottle.name)” bottle. When the Windows installer opens, follow its steps.")
                } else {
                    Text("Sippy makes a new bottle called “\(name)” for it. When the Windows installer opens, follow its steps.")
                }
            }
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        if destination == "new", installer != nil, let nameError { problem(nameError) }
        DisclosureGroup(isExpanded: $showOptions) {
            Form {
                Picker(selection: $destination) {
                    Text("New Bottle").tag("new")
                    if !installerBottles.isEmpty { Divider() }
                    ForEach(installerBottles) { bottle in
                        if bottle.state == .failed {
                            Text("\(bottle.name) (retry setup)").tag(bottle.id.uuidString)
                        } else {
                            Text(verbatim: bottle.name).tag(bottle.id.uuidString)
                        }
                    }
                } label: {
                    Text("Install in")
                }
                if destination == "new" {
                    TextField(text: $name, prompt: Text("Name")) { Text("Bottle name") }
                }
                TextField(text: $installerPath, prompt: Text("/path/to/setup.exe")) { Text("Installer path") }
                    .disabled(downloadTask != nil)
            }
            .padding(.top, 6)
        } label: {
            Text("Options").foregroundStyle(.secondary)
        }
    }

    private func problem(_ text: String) -> some View {
        Label { Text(verbatim: text).fixedSize(horizontal: false, vertical: true) } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        .font(.callout)
    }

    private func download(_ app: CatalogApp) {
        downloadError = nil
        downloadTask = Task { @MainActor in
            defer { downloadTask = nil }
            do {
                let file = try await model.downloadInstaller(for: app)
                if !Task.isCancelled { installerPath = file.path }
            } catch {
                if !Task.isCancelled { downloadError = AppModel.message(for: error) }
            }
        }
    }

    private func startInstaller() {
        guard canInstall, let installer else { return }
        if let bottle = destinationBottle {
            if bottle.state == .failed { model.initialize(bottle, installer: installer) }
            else { model.run(bottle, file: installer) }
        } else {
            model.create(name: name, appID: app?.id, installer: installer, showBottles: false)
        }
        dismiss()
    }
}

struct CreateBottleSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) var dismiss
    @State private var name = ""

    private var nameError: String? {
        guard !name.isEmpty else { return nil }
        guard let valid = try? BottleStore.validateName(name) else { return AppModel.message(for: BottleError.invalidName) }
        let duplicate = model.bottles.contains { $0.name.compare(valid, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        return duplicate ? AppModel.message(for: BottleError.duplicateName) : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("New Bottle").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("An empty Windows environment. Install any Windows app into it afterwards.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding([.horizontal, .top], 20)

            Form {
                TextField(text: $name, prompt: Text("Name")) { Text("Bottle name") }
                if let nameError {
                    Label { Text(verbatim: nameError).fixedSize(horizontal: false, vertical: true) } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
                if model.runtime == nil {
                    HStack(alignment: .firstTextBaseline) {
                        Text("A bottle needs Wine. Choose Wine to continue.").foregroundStyle(.secondary)
                        Spacer()
                        WineActions(prominent: false)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)

            Divider()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create Bottle") { model.create(name: name); dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.runtime == nil || model.busy || name.isEmpty || nameError != nil)
            }
            .padding(20)
        }
        .frame(width: 460)
    }
}
