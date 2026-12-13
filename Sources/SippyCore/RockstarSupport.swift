import Foundation

/// Unix path → the same file through Wine's `Z:` drive, which maps `/`.
public enum WindowsPath {
    public static func zDrive(_ url: URL) -> String {
        "Z:" + url.standardizedFileURL.path.replacingOccurrences(of: "/", with: "\\")
    }
}

/// Epic's own launcher starts every game itself, and some games check for that: Rockstar's
/// launcher looks for an `EpicGamesLauncher.exe` parent and otherwise tries to "relaunch from the
/// third-party platform" and fails. Sippy ships a tiny stand-in (tools/epic-parent) that starts the
/// game as its child and waits for it.
public enum EpicParent {
    public static let windowsPath = "C:\\windows\\command\\EpicGamesLauncher.exe"

    /// Copies the stand-in into the bottle (when missing or different) and returns its Windows path.
    @discardableResult
    public static func install(_ stub: URL, into prefix: URL) throws -> String {
        let fm = FileManager.default
        let folder = prefix.appendingPathComponent("drive_c/windows/command", isDirectory: true)
        let target = folder.appendingPathComponent("EpicGamesLauncher.exe")
        let data = try Data(contentsOf: stub)
        if (try? Data(contentsOf: target)) != data {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
        }
        return windowsPath
    }
}

/// What Rockstar games bought on Epic need beyond the game itself.
public enum RockstarSupport {
    /// GTA V Enhanced on Epic.
    public static let gtaVEnhanced = "8769e24080ea413b8ebca3f1b8c50951"
    public static let gtaFixURL = URL(string: "https://github.com/vnahornyi/GameHub-MacOS-Game-Fixes/tree/main/GTA-V-Enhanced-Epic")!

    /// Rockstar titles carry `title.rgl` and the Rockstar Games Launcher installer.
    public static func isRockstarTitle(gameDirectory: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: gameDirectory.appendingPathComponent("title.rgl").path)
            || fm.fileExists(atPath: gameDirectory.appendingPathComponent("Redistributables/Rockstar-Games-Launcher.exe").path)
    }

    /// Silent installers that come with the game, in install order. A fresh bottle needs both: the
    /// game's PlayGTAV.exe only installs the launcher, and the launcher can't start without the
    /// Social Club SDK, which it would otherwise only fetch after a successful start. Social Club
    /// goes first; the launcher installer gets PlayGTAV's own `/S /t`, without which it starts the
    /// launcher as soon as it finishes. On its first start the launcher updates itself and may quit.
    public struct Installer: Sendable, Equatable {
        public let file: URL
        public let arguments: [String]
        public let name: String
    }

    public static func missingInstallers(gameDirectory: URL, prefix: URL) -> [Installer] {
        let fm = FileManager.default
        let rockstar = prefix.appendingPathComponent("drive_c/Program Files/Rockstar Games", isDirectory: true)
        let redist = gameDirectory.appendingPathComponent("Redistributables", isDirectory: true)
        var needed: [Installer] = []
        let socialClub = redist.appendingPathComponent("Social-Club-Setup.exe")
        if !fm.fileExists(atPath: rockstar.appendingPathComponent("Social Club/socialclub.dll").path), fm.fileExists(atPath: socialClub.path) {
            needed.append(Installer(file: socialClub, arguments: ["/silent"], name: "Rockstar Games Social Club"))
        }
        let launcher = redist.appendingPathComponent("Rockstar-Games-Launcher.exe")
        if !fm.fileExists(atPath: rockstar.appendingPathComponent("Launcher/Launcher.exe").path), fm.fileExists(atPath: launcher.path) {
            needed.append(Installer(file: launcher, arguments: ["/S", "/t"], name: "Rockstar Games Launcher"))
        }
        return needed
    }

    /// Sippy normally logs Wine's warnings too; with that much logging Rockstar's launcher stalls
    /// right after connecting to its service and never updates or starts. Rockstar launches log errors only.
    public static let quietLogging = ["WINEDEBUG": "-all,err+all", "MVK_CONFIG_LOG_LEVEL": "0"]

    /// Started by a game (Epic's "min mode"), a launcher that has never finished its first run
    /// crashes before showing anything. Its marker is an empty `firstrun.dat`; with it, the launcher
    /// downloads its interface itself and goes on to sign-in. Returns how many markers were added.
    @discardableResult
    public static func markLauncherFirstRun(prefix: URL) throws -> Int {
        let fm = FileManager.default
        let users = prefix.appendingPathComponent("drive_c/users", isDirectory: true)
        var added = 0
        for user in (try? fm.contentsOfDirectory(at: users, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        where user.lastPathComponent != "Public" && (try? user.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            let folder = user.appendingPathComponent("AppData/Local/Rockstar Games/Launcher", isDirectory: true)
            let marker = folder.appendingPathComponent("firstrun.dat")
            if fm.fileExists(atPath: marker.path) { continue }
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data().write(to: marker, options: .withoutOverwriting)
            added += 1
        }
        return added
    }

    /// The launcher a game's installer puts in is often out of date, and started by a game it quits
    /// instead of updating. Started on its own once, it updates itself, restarts and loads its
    /// interface; after that, games can start it. Sippy notes that in this file.
    static func warmUpMarker(prefix: URL) -> URL {
        prefix.appendingPathComponent("drive_c/ProgramData/Rockstar Games/Launcher/sippy-first-start.done")
    }
    public static func launcherExecutable(prefix: URL) -> URL {
        prefix.appendingPathComponent("drive_c/Program Files/Rockstar Games/Launcher/Launcher.exe")
    }
    public static func needsWarmUp(prefix: URL) -> Bool {
        FileManager.default.fileExists(atPath: launcherExecutable(prefix: prefix).path)
            && !FileManager.default.fileExists(atPath: warmUpMarker(prefix: prefix).path)
    }
    public static func markWarmedUp(prefix: URL) throws {
        let marker = warmUpMarker(prefix: prefix)
        try FileManager.default.createDirectory(at: marker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: marker, options: .atomic)
    }
    /// Whether a launcher log written since `date` says its interface has loaded.
    public static func launcherInterfaceStarted(prefix: URL, since date: Date) -> Bool {
        let fm = FileManager.default
        let users = prefix.appendingPathComponent("drive_c/users", isDirectory: true)
        for user in (try? fm.contentsOfDirectory(at: users, includingPropertiesForKeys: nil)) ?? [] {
            let folder = user.appendingPathComponent("Documents/Rockstar Games/Launcher", isDirectory: true)
            for log in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            where log.lastPathComponent.hasPrefix("launcher") && log.pathExtension == "log" {
                guard let modified = try? log.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                      modified >= date, let text = try? String(contentsOf: log, encoding: .utf8) else { continue }
                if text.contains("Social Club UI has started") { return true }
            }
        }
        return false
    }

    /// Rockstar's launcher and its sign-in browser (Chromium) don't start with D3DMetal; GameHub
    /// gives those two programs its DXMT build for Chromium instead, and only the game gets GPTK.
    /// Wine builds that read `WINE_PROCESS_ENV_DIR` apply `<program>.env` to that program. Writes
    /// the folder and returns it.
    @discardableResult
    public static func writeLauncherEnvironment(dxmt: URL, into folder: URL) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let line = Data("WINEDLLPATH=\(dxmt.appendingPathComponent("wine").path)\n".utf8)
        for program in ["Launcher.exe", "SocialClubHelper.exe"] {
            try GameHubComponents.writeIfChanged(line, to: folder.appendingPathComponent("\(program).env"))
        }
        return folder
    }

    /// The settings from the GTA V Enhanced fix that are plain configuration: AMD AGS and the Epic
    /// overlay off, the game's own d3d12.dll wrapper first. A `.reg` file for `regedit /S`.
    public static let gtaRegistry = """
    Windows Registry Editor Version 5.00\r
    \r
    [HKEY_CURRENT_USER\\Software\\Wine\\AppDefaults\\GTA5_Enhanced.exe\\DllOverrides]\r
    "amd_ags_x64"=""\r
    "d3d12"="native,builtin"\r
    "EOSOVH-Win64-Shipping"=""\r

    """

    /// Whether the bottle already has those settings (`user.reg` is Wine's HKEY_CURRENT_USER).
    public static func hasGTARegistry(prefix: URL) -> Bool {
        guard let text = try? String(contentsOf: prefix.appendingPathComponent("user.reg"), encoding: .utf8) else { return false }
        return text.contains("[Software\\\\Wine\\\\AppDefaults\\\\GTA5_Enhanced.exe\\\\DllOverrides]")
    }

    /// The graphics wrapper from the GTA V Enhanced fix. Sippy can't include it (the fix has no
    /// license), so it only checks for it.
    public static func hasGTAGraphicsFix(gameDirectory: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: gameDirectory.appendingPathComponent("d3d12.dll").path)
            && fm.fileExists(atPath: gameDirectory.appendingPathComponent("gptkfix/D3D12Core.dll").path)
    }

    /// GTA V picks the display's size below the notch (for example 1800 × 1125 on a display that is
    /// 1800 × 1169 with the notch). In exclusive fullscreen Wine then puts the window below the
    /// notch, so the bottom of the picture is off screen. Using the display's full height fills the
    /// whole screen. Only changes a settings file whose size is exactly the size below the notch;
    /// returns how many it changed.
    @discardableResult
    public static func fitGTAToScreen(prefix: URL, width: Int, fullHeight: Int, belowNotchHeight: Int) throws -> Int {
        guard fullHeight > belowNotchHeight else { return 0 }
        let users = prefix.appendingPathComponent("drive_c/users")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: users.path)) ?? []
        var changed = 0
        for name in names.sorted() {
            let file = users.appendingPathComponent(name).appendingPathComponent("Documents/Rockstar Games/GTAV Enhanced/settings.xml")
            guard let text = try? String(contentsOf: file, encoding: .utf8),
                  text.contains("<ScreenWidth value=\"\(width)\" />") else { continue }
            let old = "<ScreenHeight value=\"\(belowNotchHeight)\" />"
            guard text.contains(old) else { continue }
            let fixed = text.replacingOccurrences(of: old, with: "<ScreenHeight value=\"\(fullHeight)\" />")
            try Data(fixed.utf8).write(to: file, options: .atomic)
            changed += 1
        }
        return changed
    }

    /// Without `-disableSpatialAudioClient` GTA V Enhanced mixes for surround and dialogue is silent
    /// on stereo output. The Rockstar launcher passes `commandline.txt` to the game. Leaves an
    /// existing file alone; returns whether it wrote one.
    @discardableResult
    public static func writeGTACommandLine(gameDirectory: URL) throws -> Bool {
        let file = gameDirectory.appendingPathComponent("commandline.txt")
        guard !FileManager.default.fileExists(atPath: file.path) else { return false }
        try Data("-disableSpatialAudioClient\n".utf8).write(to: file, options: .withoutOverwriting)
        return true
    }
}
