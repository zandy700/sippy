import AppKit
import SippyCore
import SwiftUI

struct RuntimeView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            Section {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: model.runtime == nil ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.title)
                        .foregroundStyle(model.runtime == nil ? Color.orange : Color.green)
                    VStack(alignment: .leading, spacing: 2) {
                        if model.runtime == nil {
                            Text("Wine isn’t installed").font(.headline)
                            Text("Sippy needs Wine to run Windows programs.").foregroundStyle(.secondary)
                        } else {
                            Text("Wine is installed and ready").font(.headline)
                            Text("New bottles use this copy of Wine.").foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                .padding(.vertical, 4)
                .help(Text(verbatim: model.runtimePath))
                WineInstallFailure()
                HStack {
                    if model.runtime != nil {
                        Button("Test with Notepad") { model.testRuntime() }
                            .disabled(model.busy)
                            .help(Text("Create a new bottle with this Wine and open Windows Notepad in it"))
                    }
                    Spacer()
                    WineActions(prominent: model.runtime == nil)
                }
            } footer: {
                Text("Test with Notepad makes a fresh bottle and opens Windows Notepad. Close Notepad when you’re done. Existing bottles keep the Wine they were created with.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section {
                LabeledContent {
                    Button("Show in Finder") { NSWorkspace.shared.open(model.store.root) }
                } label: {
                    Text("Bottles and logs")
                }
                LabeledContent {
                    Link(destination: URL(string: "https://github.com/Gcenx/macOS_Wine_builds/releases")!) {
                        Text("Open GitHub")
                    }
                } label: {
                    Text("Other Wine builds")
                }
            } header: {
                Text("More")
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text("Wine Settings"))
    }
}
