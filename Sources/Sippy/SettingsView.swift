import AppKit
import SwiftUI

/// Interface language choice. Stored as AppleLanguages in Sippy's own defaults domain, which macOS reads at launch.
enum InterfaceLanguage: String, CaseIterable, Identifiable {
    case system = "", english = "en", simplifiedChinese = "zh-Hans"
    var id: String { rawValue }

    static var current: InterfaceLanguage {
        guard let identifier = Bundle.main.bundleIdentifier,
              let languages = UserDefaults.standard.persistentDomain(forName: identifier)?["AppleLanguages"] as? [String],
              let first = languages.first else { return .system }
        if first.hasPrefix("zh") { return .simplifiedChinese }
        if first.hasPrefix("en") { return .english }
        return .system
    }

    func apply() {
        if self == .system {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([rawValue], forKey: "AppleLanguages")
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var language = InterfaceLanguage.current
    @State private var launchLanguage = InterfaceLanguage.current
    @State private var askToRelaunch = false

    var body: some View {
        Form {
            Section {
                Picker(selection: $language) {
                    Text("System Default").tag(InterfaceLanguage.system)
                    Divider()
                    Text(verbatim: "English").tag(InterfaceLanguage.english)
                    Text(verbatim: "简体中文").tag(InterfaceLanguage.simplifiedChinese)
                } label: {
                    Text("Language")
                }
                .onChange(of: language) { newValue in
                    newValue.apply()
                    if newValue != launchLanguage { askToRelaunch = true }
                }
                if language != launchLanguage {
                    HStack(alignment: .firstTextBaseline) {
                        Text("The new language takes effect after Sippy restarts.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Restart Now") { relaunch() }.disabled(model.busy)
                    }
                }
            } footer: {
                Text("Store and app names always appear as their publishers write them.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .alert(Text("Restart Sippy now?"), isPresented: $askToRelaunch) {
            Button("Restart Now") { relaunch() }.disabled(model.busy)
            Button("Later", role: .cancel) {}
        } message: {
            if model.busy {
                Text("A Windows program is running. Sippy will use the new language the next time it opens.")
            } else {
                Text("Sippy shows the new language after it restarts. Windows programs and bottles are not affected.")
            }
        }
    }

    private func relaunch() {
        guard !model.busy else { return }
        // Wait for this process to exit, then open the same app bundle again. Nothing is signalled.
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$0\"",
                          Bundle.main.bundlePath, String(ProcessInfo.processInfo.processIdentifier)]
        do {
            try task.run()
            NSApp.terminate(nil)
        } catch {
            model.error = AppModel.message(for: error)
        }
    }
}
