import SippyCore
import SwiftUI

/// The buttons that give Sippy a Wine runtime, shared by the first-run notice, the Wine view, and setup sheets.
/// Download Wine is the primary path; Choose Wine… is for people who already have a Wine build.
struct WineActions: View {
    @EnvironmentObject var model: AppModel
    var prominent = true

    var body: some View {
        if let install = model.runtimeInstall, install.isActive {
            WineInstallProgress(state: install)
        } else {
            if prominent {
                Button("Download Wine") { model.installRecommendedRuntime() }
                    .buttonStyle(.borderedProminent)
                    .help(Text("Download a tested Wine build (about 260 MB) and use it for new bottles"))
            } else {
                Button("Download Wine") { model.installRecommendedRuntime() }
                    .help(Text("Download a tested Wine build (about 260 MB) and use it for new bottles"))
            }
            Button("Choose Wine…") { model.chooseRuntime() }.disabled(model.busy)
        }
    }
}

struct WineInstallProgress: View {
    @EnvironmentObject var model: AppModel
    let state: RuntimeInstallState

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                if let fraction = state.fraction {
                    ProgressView(value: fraction).frame(width: 180)
                } else {
                    ProgressView().progressViewStyle(.linear).frame(width: 180)
                }
                Text(verbatim: state.phase.title).font(.caption).foregroundStyle(.secondary)
            }
            Button("Cancel") { model.cancelRuntimeInstall() }.controlSize(.small)
        }
    }
}

/// The result of the last Wine download, when it failed.
struct WineInstallFailure: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if let install = model.runtimeInstall, install.phase == .failed {
            Label {
                Text(verbatim: install.error ?? install.phase.title).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            .font(.callout)
        }
    }
}
