import AppKit
import SwiftUI

struct ActivityView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Group {
            if model.events.isEmpty {
                EmptyState(symbol: "clock",
                           title: Text("No Activity Yet"),
                           message: Text("Installs, launches, and Wine messages from this session appear here. Full Wine output is saved in the logs folder.")) {
                    Button("Open Logs Folder") { NSWorkspace.shared.open(model.store.logsRoot) }
                }
            } else {
                Table(model.events) {
                    TableColumn("Time") { event in
                        Text(event.date, format: .dateTime.hour().minute().second())
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .width(min: 70, ideal: 80, max: 110)
                    TableColumn("Event") { event in
                        Text(verbatim: event.message)
                            .lineLimit(3)
                            .help(Text(verbatim: event.message))
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .navigationTitle(Text("Activity"))
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { model.showLog() } label: {
                    Label("Show Last Log", systemImage: "doc.text")
                }
                .help(Text("Open the Wine log from the most recent operation"))
                .disabled(model.lastLog == nil)
                Button { NSWorkspace.shared.open(model.store.logsRoot) } label: {
                    Label("Open Logs Folder", systemImage: "folder")
                }
                .help(Text("Open the folder with every Wine log in Finder"))
            }
        }
    }
}
