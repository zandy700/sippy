import Foundation

/// A game Steam lists as installed in one of a bottle's Steam libraries.
public struct SteamGame: Identifiable, Hashable, Sendable {
    public let appID: String
    public let name: String
    public let installDirectory: URL
    /// Steam has an update waiting for it (its StateFlags lack "fully installed" or carry "update required").
    public let needsUpdate: Bool
    public var id: String { appID }

    public init(appID: String, name: String, installDirectory: URL, needsUpdate: Bool) {
        self.appID = appID; self.name = name; self.installDirectory = installDirectory; self.needsUpdate = needsUpdate
    }
}

/// Reads the games of a bottle's Windows Steam from Steam's own files; no sign-in.
public enum SteamLibrary {
    /// Steamworks Common Redistributables: installed with games, not a game.
    static let notGames: Set<String> = ["228980"]

    public static func steamDirectory(prefix: URL) -> URL? {
        let fm = FileManager.default
        for path in ["Program Files (x86)/Steam", "Program Files/Steam"] {
            let folder = prefix.appendingPathComponent("drive_c").appendingPathComponent(path, isDirectory: true)
            if fm.fileExists(atPath: folder.appendingPathComponent("steam.exe").path) { return folder }
        }
        return nil
    }

    /// The `"key" "value"` pairs of a VDF/ACF text, at any depth, in order.
    static func pairs(_ text: String) -> [(String, String)] {
        var result: [(String, String)] = []
        var tokens: [String] = []
        var current = "", quoted = false, escaped = false
        for ch in text {
            if quoted {
                if escaped { current.append(ch); escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { tokens.append(current); current = ""; quoted = false }
                else { current.append(ch) }
            } else if ch == "\"" {
                quoted = true
            } else if ch == "{" || ch == "}" {
                tokens.append(String(ch))
            }
        }
        var i = 0
        while i + 1 < tokens.count {
            if tokens[i] != "{", tokens[i] != "}", tokens[i + 1] != "{", tokens[i + 1] != "}" {
                result.append((tokens[i], tokens[i + 1])); i += 2
            } else { i += 1 }
        }
        return result
    }

    /// A Windows path in the bottle as a Mac path: C:\… under drive_c, Z:\… from the Mac's root.
    static func macPath(_ windows: String, prefix: URL) -> URL? {
        let path = windows.replacingOccurrences(of: "\\", with: "/")
        guard path.count >= 2, path.dropFirst().first == ":" else { return nil }
        let rest = String(path.dropFirst(2)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        switch path.first?.lowercased() {
        case "c": return prefix.appendingPathComponent("drive_c").appendingPathComponent(rest, isDirectory: true)
        case "z": return URL(fileURLWithPath: "/" + rest, isDirectory: true)
        default:
            let drive = prefix.appendingPathComponent("dosdevices/\(path.first!.lowercased()):", isDirectory: true)
            return drive.resolvingSymlinksInPath().appendingPathComponent(rest, isDirectory: true)
        }
    }

    /// Steam's library folders in the bottle: its own and any listed in libraryfolders.vdf.
    public static func libraries(prefix: URL) -> [URL] {
        guard let steam = steamDirectory(prefix: prefix) else { return [] }
        var folders = [steam]
        let vdf = steam.appendingPathComponent("steamapps/libraryfolders.vdf")
        if let text = try? String(contentsOf: vdf, encoding: .utf8) {
            for (key, value) in pairs(text) where key == "path" {
                if let folder = macPath(value, prefix: prefix),
                   !folders.contains(where: { $0.standardizedFileURL.path == folder.standardizedFileURL.path }) {
                    folders.append(folder)
                }
            }
        }
        return folders
    }

    /// Installed games, sorted by name. A game whose folder is missing is left out.
    public static func installedGames(prefix: URL) -> [SteamGame] {
        let fm = FileManager.default
        var games: [String: SteamGame] = [:]
        for library in libraries(prefix: prefix) {
            let apps = library.appendingPathComponent("steamapps", isDirectory: true)
            let manifests = ((try? fm.contentsOfDirectory(atPath: apps.path)) ?? [])
                .filter { $0.hasPrefix("appmanifest_") && $0.hasSuffix(".acf") }
            for file in manifests {
                guard let text = try? String(contentsOf: apps.appendingPathComponent(file), encoding: .utf8) else { continue }
                var values: [String: String] = [:]
                for (key, value) in pairs(text) where values[key] == nil { values[key] = value }
                guard let appID = values["appid"], !appID.isEmpty, appID.allSatisfy(\.isNumber), !notGames.contains(appID),
                      let name = values["name"], let folderName = values["installdir"], !folderName.contains("/"),
                      folderName != "..", folderName != "." else { continue }
                let folder = apps.appendingPathComponent("common", isDirectory: true).appendingPathComponent(folderName, isDirectory: true)
                guard fm.fileExists(atPath: folder.path), games[appID] == nil else { continue }
                let flags = Int(values["StateFlags"] ?? "") ?? 0
                games[appID] = SteamGame(appID: appID, name: name, installDirectory: folder,
                                         needsUpdate: flags & 4 == 0 || flags & 2 != 0)
            }
        }
        return games.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The game's likely main program, for its icon: the largest .exe in its folder, or one level
    /// down, that isn't a crash reporter, installer or redistributable.
    public static func mainExecutable(of game: SteamGame) -> URL? {
        let fm = FileManager.default
        let skip = ["crash", "unins", "redist", "setup", "report", "helper", "vc_", "dxsetup", "dotnet", "eac", "battleye", "protocol"]
        func candidates(_ folder: URL) -> [(URL, Int)] {
            ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []).compactMap { url in
                let name = url.lastPathComponent.lowercased()
                guard name.hasSuffix(".exe"), !skip.contains(where: name.contains) else { return nil }
                return (url, (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
        }
        var found = candidates(game.installDirectory)
        if found.isEmpty {
            let subfolders = ((try? fm.contentsOfDirectory(at: game.installDirectory, includingPropertiesForKeys: [.isDirectoryKey])) ?? [])
                .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            for folder in subfolders { found += candidates(folder) }
        }
        return found.max { $0.1 < $1.1 }?.0
    }

    /// Steam's cached box art for the game (library_capsule.jpg, 300×450), if Steam has shown it.
    public static func capsuleImage(prefix: URL, appID: String) -> URL? {
        guard let steam = steamDirectory(prefix: prefix), appID.allSatisfy(\.isNumber) else { return nil }
        let cache = steam.appendingPathComponent("appcache/librarycache/\(appID)", isDirectory: true)
        let fm = FileManager.default
        guard let walker = fm.enumerator(at: cache, includingPropertiesForKeys: nil) else { return nil }
        for case let file as URL in walker where file.lastPathComponent == "library_capsule.jpg" { return file }
        let old = steam.appendingPathComponent("appcache/librarycache/\(appID)_library_600x900.jpg")
        return fm.fileExists(atPath: old.path) ? old : nil
    }
}
