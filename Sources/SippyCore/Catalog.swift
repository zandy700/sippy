import Foundation

public struct CatalogApp: Identifiable, Hashable, Sendable {
    public struct Installer: Hashable, Sendable {
        public let url: URL
        public let filename: String

        fileprivate init(_ url: String, _ filename: String) {
            self.url = URL(string: url)!
            self.filename = filename
        }
    }

    public let id: String
    public let name: String
    public let publisher: String
    public let monogram: String
    public let color: UInt
    public let summary: String
    public let downloadPage: URL
    public let installer: Installer?
    private let executablePaths: [String]
    /// Arguments every launch of this app needs, added after any arguments saved for the bottle.
    public private(set) var launchArguments: [String] = []
    public var isGameStore: Bool { id != "quicken" }

    public func arguments(adding saved: [String]) -> [String] {
        saved + launchArguments.filter { !saved.contains($0) }
    }
    public var suggestedBottleName: String { name.replacingOccurrences(of: ".", with: "") }

    public func installedExecutable(in prefix: URL, lastExecutable: String? = nil) -> URL? {
        let drive = prefix.appendingPathComponent("drive_c").resolvingSymlinksInPath()
        let candidates = executablePaths.map { drive.appendingPathComponent($0).standardizedFileURL }
        let last = lastExecutable.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
        // An app with required launch arguments must start the executable those arguments are for,
        // even if the bottle last ran another candidate.
        let preferred = launchArguments.isEmpty ? candidates.first { $0.path == last } : nil
        return ([preferred].compactMap { $0 } + candidates).first { candidate in
            let resolved = candidate.resolvingSymlinksInPath()
            return resolved.path.hasPrefix(drive.path + "/") && InstallerFile.resolve(resolved.path) != nil
        }
    }

    public static let popular: [CatalogApp] = [
        .init(id: "steam", name: "Steam", publisher: "Valve", monogram: "S", color: 0x33759E,
              summary: "Install and play games from your Steam library.",
              downloadPage: URL(string: "https://store.steampowered.com/about/")!,
              installer: .init("https://cdn.fastly.steamstatic.com/client/installer/SteamSetup.exe", "SteamSetup.exe"),
              executablePaths: ["Program Files (x86)/Steam/steam.exe", "Program Files/Steam/steam.exe"]),
        .init(id: "epic", name: "Epic Games Store", publisher: "Epic Games", monogram: "EP", color: 0x68758A,
              summary: "Epic’s Windows launcher. It can’t install games under Wine: use Epic Games Library instead.",
              downloadPage: URL(string: "https://www.epicgames.com/help/c-32735058/a18308251")!,
              installer: .init("https://launcher-public-service-prod06.ol.epicgames.com/launcher/api/installer/download/EpicGamesLauncherInstaller.msi", "EpicGamesLauncherInstaller.msi"),
              executablePaths: ["Program Files/Epic Games/Launcher/Portal/Binaries/Win64/EpicGamesLauncher.exe",
                                "Program Files/Epic Games/Launcher/Engine/Binaries/Win64/EpicGamesLauncher.exe",
                                "Program Files (x86)/Epic Games/Launcher/Portal/Binaries/Win32/EpicGamesLauncher.exe"]),
        .init(id: "battlenet", name: "Battle.net Desktop App", publisher: "Blizzard Entertainment", monogram: "B", color: 0x1689E8,
              summary: "Blizzard games, updates, and friends.",
              downloadPage: URL(string: "https://download.battle.net/en-us/desktop")!, installer: nil,
              executablePaths: ["Program Files (x86)/Battle.net/Battle.net Launcher.exe", "Program Files/Battle.net/Battle.net Launcher.exe"]),
        .init(id: "ea", name: "EA App", publisher: "Electronic Arts", monogram: "EA", color: 0xE96C32,
              summary: "Install and update games from your EA library.",
              downloadPage: URL(string: "https://www.ea.com/ea-app")!,
              installer: .init("https://origin-a.akamaihd.net/EA-Desktop-Client-Download/installer-releases/EAappInstaller.exe", "EAappInstaller.exe"),
              executablePaths: ["Program Files/Electronic Arts/EA Desktop/EA Desktop/EADesktop.exe"]),
        .init(id: "gog", name: "GOG Galaxy", publisher: "GOG", monogram: "G", color: 0x9C56D5,
              summary: "Install and organize games from your GOG library.",
              downloadPage: URL(string: "https://www.gog.com/galaxy")!, installer: nil,
              executablePaths: ["Program Files/GOG Galaxy/GalaxyClient.exe", "Program Files (x86)/GOG Galaxy/GalaxyClient.exe"]),
        .init(id: "rockstar", name: "Rockstar Games Launcher", publisher: "Rockstar Games", monogram: "R", color: 0xDAA52E,
              summary: "Install and manage your Rockstar titles.",
              downloadPage: URL(string: "https://socialclub.rockstargames.com/rockstar-games-launcher")!,
              installer: .init("https://gamedownloads.rockstargames.com/public/installer/Rockstar-Games-Launcher.exe", "Rockstar-Games-Launcher.exe"),
              executablePaths: ["Program Files/Rockstar Games/Launcher/Launcher.exe"]),
        .init(id: "ubisoft", name: "Ubisoft Connect", publisher: "Ubisoft", monogram: "U", color: 0x5D6FC8,
              summary: "Install and play games from your Ubisoft library.",
              downloadPage: URL(string: "https://www.ubisoft.com/en-us/ubisoft-connect")!,
              installer: .init("https://static3.cdn.ubi.com/orbit/launcher_installer/UbisoftConnectInstaller.exe", "UbisoftConnectInstaller.exe"),
              // upc.exe hosts Ubisoft Connect's embedded Chromium. Its compositor normally runs in a
              // separate GPU process, and under Wine that process can't draw into a window owned
              // by upc.exe, so the window stays blank white. --in-process-gpu keeps the compositor
              // in upc.exe. The UbisoftConnect.exe stub doesn't pass flags through, so start upc.exe.
              executablePaths: ["Program Files (x86)/Ubisoft/Ubisoft Game Launcher/upc.exe",
                                "Program Files (x86)/Ubisoft/Ubisoft Game Launcher/UbisoftConnect.exe",
                                "Program Files/Ubisoft/Ubisoft Game Launcher/UbisoftConnect.exe"],
              launchArguments: ["--in-process-gpu"]),
        .init(id: "quicken", name: "Quicken Classic", publisher: "Quicken", monogram: "Q", color: 0xCC395C,
              summary: "Personal finance for Windows. License required.",
              downloadPage: URL(string: "https://www.quicken.com/download")!, installer: nil,
              executablePaths: ["Program Files (x86)/Quicken/qw.exe", "Program Files/Quicken/qw.exe"]),
    ]
}
