import Foundation
import SippyCore

/// GameHub's Wine as a bottle runtime, Wine fonts in bottles, the Epic launcher stand-in and the
/// Rockstar preparation. No GameHub install is needed: a fake one is built under `root`.
func gameHubChecks(root: URL) throws {
    let fm = FileManager.default
    // An apostrophe and a space in the path exercise the adapters' shell quoting.
    let gameHub = root.appendingPathComponent("Game'Hub Data/wine-engine", isDirectory: true)
    func write(_ text: String, _ path: String, executable: Bool = false) throws {
        let file = gameHub.appendingPathComponent(path)
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        if executable { try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path) }
    }
    let wineDir = "containers/wine_installations/10000073"
    let fakeWine = "#!/bin/sh\nprintf '%s|%s|%s|%s\\n' \"$WINEMSYNC\" \"$WINEDLLPATH\" \"$WINE_NTDLL_SONAME\" \"$1\"\n"
    try write(fakeWine, "\(wineDir)/bin/wine", executable: true)
    try write(fakeWine, "\(wineDir)/bin/wineserver", executable: true)
    try write(#"{"id": "wine-proton-11.0", "name": "Wine Proton 11.0", "environment": {"WINE_NTDLL_SONAME": "${WINE_PATH}/lib/ntdll.so", "DYLD_INSERT_LIBRARIES": "/evil.dylib", "BAD KEY": "x", "WINEPREFIX": "/elsewhere"}}"#,
              "\(wineDir)/manifest.json")
    try write("font", "\(wineDir)/share/wine/fonts/arial.ttf")
    try write("font", "\(wineDir)/share/wine/fonts/tahoma.ttf")
    try write("not a font", "\(wineDir)/share/wine/fonts/README")
    try write(#"{"id": "../escape"}"#, "containers/wine_installations/99/manifest.json")
    try write(fakeWine, "containers/wine_installations/99/bin/wine", executable: true)
    try write(#"{"id": "gptk-4.0-2"}"#, "downloads/gptk-4.0-2/manifest.json")
    try write("", "downloads/gptk-4.0-2/external/libd3dshared.dylib")
    try write("MZ", "downloads/gptk-4.0-2/wine/x86_64-windows/d3d12.dll")
    try write(#"{"id": "dxmt-v0.74-for-cef"}"#, "downloads/dxmt-v0.74-for-cef/manifest.json")
    try write("MZ", "downloads/dxmt-v0.74-for-cef/wine/x86_64-windows/d3d11.dll")
    try write(#"{"id": "dxmt-v0.80"}"#, "downloads/dxmt-v0.80/manifest.json")
    try write("MZ", "downloads/dxmt-v0.80/wine/x86_64-windows/d3d11.dll")

    let found = GameHubComponents.discover(root: gameHub)
    try expect(found.wines.map(\.id) == ["wine-proton-11.0"] && found.gptk.map(\.id) == ["gptk-4.0-2"]
               && found.dxmtForCEF?.id == "dxmt-v0.74-for-cef", "GameHub components were not found as expected: \(found)")
    let wineRoot = found.wines[0].directory, gptkRoot = found.gptk[0].directory
    try expect(found.wines[0].environment == ["WINE_NTDLL_SONAME": wineRoot.appendingPathComponent("lib/ntdll.so").path],
               "GameHub's Wine environment was not filtered and expanded: \(found.wines[0].environment)")

    let runtimes = root.appendingPathComponent("runtime", isDirectory: true)
    try fm.createDirectory(at: runtimes.appendingPathComponent("gamehub-old"), withIntermediateDirectories: true)
    try Data().write(to: runtimes.appendingPathComponent("gamehub-old/.sippy-gamehub"))
    try fm.createDirectory(at: runtimes.appendingPathComponent("gamehub-wine-proton-9.0"), withIntermediateDirectories: true)
    let adapters = try found.writeAdapters(into: runtimes)
    try expect(adapters.map { $0.deletingLastPathComponent().lastPathComponent } == ["launch", "launch-gptk-4.0-2"],
               "Unexpected GameHub adapters: \(adapters)")
    try expect(!fm.fileExists(atPath: runtimes.appendingPathComponent("gamehub-old").path)
               && fm.fileExists(atPath: runtimes.appendingPathComponent("gamehub-wine-proton-9.0").path),
               "Only Sippy's own stale GameHub folders may be removed")
    try expect(try found.writeAdapters(into: runtimes) == adapters, "Writing the adapters again changed them")
    let gptkAdapter = adapters[1]
    try expect(GameHubComponents.isAdapter(gptkAdapter) && !GameHubComponents.isAdapter(root.appendingPathComponent("wine")),
               "GameHub adapters are not recognized")
    try expect(WineRuntimeChoices.displayName(for: gptkAdapter) == "gamehub-wine-proton-11.0 (gptk-4.0-2)",
               "Unexpected adapter name: \(WineRuntimeChoices.displayName(for: gptkAdapter))")
    let script = try String(contentsOf: gptkAdapter, encoding: .utf8)
    try expect(!script.contains("evil") && !script.contains("/elsewhere") && !script.contains("BAD KEY"), "Unsafe manifest entries reached the adapter")
    let run = Process(); let pipe = Pipe()
    run.executableURL = gptkAdapter; run.arguments = ["hello"]; run.standardOutput = pipe
    run.environment = ["PATH": "/usr/bin:/bin"]
    try run.run(); run.waitUntilExit()
    let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    try expect(output == "1|\(gptkRoot.path)/wine|\(wineRoot.path)/lib/ntdll.so|hello\n",
               "The GPTK adapter did not set up GameHub's Wine: \(output)")
    let runtime = try WineRuntime(selection: gptkAdapter)
    try expect(runtime.installRoot?.resolvingSymlinksInPath() == wineRoot.resolvingSymlinksInPath(),
               "The adapter's Wine build was not found: \(String(describing: runtime.installRoot))")
    print("PASS: GameHub's Wine and GPTK become quoted, filtered bottle runtimes; stale ones of Sippy's own are removed")

    // A Sikarugir-style chain: unquoted exec → quoted exec → the build's bin/wine.
    let bundle = root.appendingPathComponent("rt/wswine.bundle", isDirectory: true)
    try fm.createDirectory(at: bundle.appendingPathComponent("bin"), withIntermediateDirectories: true)
    try fm.createDirectory(at: bundle.appendingPathComponent("share/wine/fonts"), withIntermediateDirectories: true)
    try Data(fakeWine.utf8).write(to: bundle.appendingPathComponent("bin/wine"))
    for (folder, text) in [("launch", "#!/bin/sh\nexport A=1\nexec '\(bundle.path)/bin/wine' \"$@\"\n"),
                           ("launch-avx", "#!/bin/sh\nexec \(root.path)/rt/launch/wine \"$@\"\n")] {
        let file = root.appendingPathComponent("rt/\(folder)/wine")
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }
    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bundle.appendingPathComponent("bin/wine").path)
    let chained = try WineRuntime(selection: root.appendingPathComponent("rt/launch-avx/wine"))
    try expect(chained.fontsDirectory?.resolvingSymlinksInPath() == bundle.appendingPathComponent("share/wine/fonts").resolvingSymlinksInPath(),
               "Fonts were not found through a chain of adapters")

    let prefix = root.appendingPathComponent("prefix", isDirectory: true)
    try fm.createDirectory(at: prefix.appendingPathComponent("drive_c/windows/Fonts"), withIntermediateDirectories: true)
    try Data("mine".utf8).write(to: prefix.appendingPathComponent("drive_c/windows/Fonts/TAHOMA.TTF"))
    let fonts = try WineRuntime(selection: gptkAdapter).fontsDirectory!
    try expect(try BottleFonts.install(from: fonts, into: prefix) == 1, "Exactly the one missing font should be copied")
    try expect(try BottleFonts.install(from: fonts, into: prefix) == 0, "Fonts were copied twice")
    try expect(try String(contentsOf: prefix.appendingPathComponent("drive_c/windows/Fonts/TAHOMA.TTF"), encoding: .utf8) == "mine"
               && !fm.fileExists(atPath: prefix.appendingPathComponent("drive_c/windows/Fonts/README").path),
               "An existing font was replaced or a non-font file was copied")
    print("PASS: bottles get the missing fonts of their Wine build, found through adapter scripts")

    let stub = root.appendingPathComponent("EpicGamesLauncher.exe")
    try Data("MZ stub".utf8).write(to: stub)
    try expect(try EpicParent.install(stub, into: prefix) == "C:\\windows\\command\\EpicGamesLauncher.exe"
               && (try? Data(contentsOf: prefix.appendingPathComponent("drive_c/windows/command/EpicGamesLauncher.exe"))) == Data("MZ stub".utf8),
               "The Epic launcher stand-in was not installed")
    try expect(WindowsPath.zDrive(URL(fileURLWithPath: "/Users/a b/Game/Play.exe")) == "Z:\\Users\\a b\\Game\\Play.exe", "Wrong Z: path")

    let game = root.appendingPathComponent("GTAVEnhanced", isDirectory: true)
    try fm.createDirectory(at: game.appendingPathComponent("Redistributables"), withIntermediateDirectories: true)
    try Data("MZ".utf8).write(to: game.appendingPathComponent("PlayGTAV.exe"))
    try expect(!RockstarSupport.isRockstarTitle(gameDirectory: game), "A plain game was taken for a Rockstar title")
    try Data().write(to: game.appendingPathComponent("title.rgl"))
    try expect(RockstarSupport.isRockstarTitle(gameDirectory: game) && !RockstarSupport.hasGTAGraphicsFix(gameDirectory: game),
               "Rockstar title or missing GTA fix not detected")
    try Data("MZ".utf8).write(to: game.appendingPathComponent("Redistributables/Rockstar-Games-Launcher.exe"))
    try Data("MZ".utf8).write(to: game.appendingPathComponent("Redistributables/Social-Club-Setup.exe"))
    try expect(RockstarSupport.missingInstallers(gameDirectory: game, prefix: prefix).map(\.arguments) == [["/silent"], ["/S", "/t"]],
               "A fresh bottle should get Social Club, then the launcher")
    let rockstarDir = prefix.appendingPathComponent("drive_c/Program Files/Rockstar Games", isDirectory: true)
    try fm.createDirectory(at: rockstarDir.appendingPathComponent("Launcher"), withIntermediateDirectories: true)
    try Data("MZ".utf8).write(to: rockstarDir.appendingPathComponent("Launcher/Launcher.exe"))
    try expect(RockstarSupport.missingInstallers(gameDirectory: game, prefix: prefix).map(\.name) == ["Rockstar Games Social Club"],
               "An installed launcher was installed again")
    for user in ["steamuser", "Public"] { try fm.createDirectory(at: prefix.appendingPathComponent("drive_c/users/\(user)"), withIntermediateDirectories: true) }
    try expect(try RockstarSupport.markLauncherFirstRun(prefix: prefix) == 1 && (try RockstarSupport.markLauncherFirstRun(prefix: prefix)) == 0
               && fm.fileExists(atPath: prefix.appendingPathComponent("drive_c/users/steamuser/AppData/Local/Rockstar Games/Launcher/firstrun.dat").path)
               && !fm.fileExists(atPath: prefix.appendingPathComponent("drive_c/users/Public/AppData").path),
               "The launcher's first-run marker was not added once per user")
    try expect(RockstarSupport.needsWarmUp(prefix: prefix), "A launcher that never started on its own was not warmed up")
    let launcherLogs = prefix.appendingPathComponent("drive_c/users/steamuser/Documents/Rockstar Games/Launcher", isDirectory: true)
    try fm.createDirectory(at: launcherLogs, withIntermediateDirectories: true)
    let before = Date(timeIntervalSinceNow: -5)
    try Data("[x] [launcher] Starting\n".utf8).write(to: launcherLogs.appendingPathComponent("launcher.log"))
    try expect(!RockstarSupport.launcherInterfaceStarted(prefix: prefix, since: before), "A launcher still starting was taken as ready")
    try Data("[x] [launcher] Social Club UI has started.\n".utf8).write(to: launcherLogs.appendingPathComponent("launcher.01.log"))
    try expect(RockstarSupport.launcherInterfaceStarted(prefix: prefix, since: before)
               && !RockstarSupport.launcherInterfaceStarted(prefix: prefix, since: Date(timeIntervalSinceNow: 60)),
               "The launcher's started interface was not recognized, or an older log counted")
    try RockstarSupport.markWarmedUp(prefix: prefix)
    try expect(!RockstarSupport.needsWarmUp(prefix: prefix), "A warmed-up launcher would be started again")
    let json: [String: Any] = ["game_parameters": [], "game_executable": "PlayGTAV.exe", "game_directory": game.path,
                               "egl_parameters": ["-epicapp=\(RockstarSupport.gtaVEnhanced)"], "launch_command": [],
                               "working_directory": game.path, "user_parameters": [], "environment": ["WINE_PROCESS_ENV_DIR": "/legendary"],
                               "pre_launch_command": "", "pre_launch_wait": false]
    let plan = try EpicLaunchPlan(parameters: LegendaryJSON.launchParameters(JSONSerialization.data(withJSONObject: json)))
    let invocation = plan.invocation(runtime: runtime, prefix: prefix, parent: EpicParent.windowsPath,
                                     extra: ["WINE_PROCESS_ENV_DIR": "/sippy/process-env"], inherited: [:])
    try expect(invocation.arguments == [EpicParent.windowsPath, WindowsPath.zDrive(game.appendingPathComponent("PlayGTAV.exe")),
                                        "-epicapp=\(RockstarSupport.gtaVEnhanced)"]
               && invocation.environment["WINE_PROCESS_ENV_DIR"] == "/sippy/process-env",
               "The game is not started through the stand-in with Sippy's environment: \(invocation.arguments)")

    let env = try RockstarSupport.writeLauncherEnvironment(dxmt: found.dxmtForCEF!.directory, into: root.appendingPathComponent("process-env"))
    let launcherEnv = try String(contentsOf: env.appendingPathComponent("SocialClubHelper.exe.env"), encoding: .utf8)
    try expect(launcherEnv == "WINEDLLPATH=\(found.dxmtForCEF!.directory.path)/wine\n"
               && fm.fileExists(atPath: env.appendingPathComponent("Launcher.exe.env").path), "Rockstar launcher environment is wrong: \(launcherEnv)")
    try expect(!RockstarSupport.hasGTARegistry(prefix: prefix), "Missing GTA settings reported as present")
    try Data("[Software\\\\Wine\\\\AppDefaults\\\\GTA5_Enhanced.exe\\\\DllOverrides] 1797121173\n\"d3d12\"=\"native,builtin\"\n".utf8)
        .write(to: prefix.appendingPathComponent("user.reg"))
    try expect(RockstarSupport.hasGTARegistry(prefix: prefix), "Existing GTA settings not recognized")
    try expect(RockstarSupport.gtaRegistry.hasPrefix("Windows Registry Editor Version 5.00\r\n")
               && RockstarSupport.gtaRegistry.contains("\"amd_ags_x64\"=\"\"\r\n") && RockstarSupport.gtaRegistry.contains("\"EOSOVH-Win64-Shipping\"=\"\""),
               "The GTA registry file is malformed")
    try expect(try RockstarSupport.writeGTACommandLine(gameDirectory: game)
               && (try String(contentsOf: game.appendingPathComponent("commandline.txt"), encoding: .utf8)) == "-disableSpatialAudioClient\n",
               "commandline.txt was not written")
    try Data("-mine".utf8).write(to: game.appendingPathComponent("commandline.txt"))
    try expect(try !RockstarSupport.writeGTACommandLine(gameDirectory: game), "An existing commandline.txt was replaced")
    let gtaSettings = prefix.appendingPathComponent("drive_c/users/steamuser/Documents/Rockstar Games/GTAV Enhanced")
    try FileManager.default.createDirectory(at: gtaSettings, withIntermediateDirectories: true)
    let settingsXML = gtaSettings.appendingPathComponent("settings.xml")
    try Data("<Settings>\n    <ScreenWidth value=\"1800\" />\n    <ScreenHeight value=\"1125\" />\n</Settings>\n".utf8).write(to: settingsXML)
    try expect(try RockstarSupport.fitGTAToScreen(prefix: prefix, width: 1512, fullHeight: 982, belowNotchHeight: 950) == 0,
               "A GTA resolution for another display was changed")
    try expect(try RockstarSupport.fitGTAToScreen(prefix: prefix, width: 1800, fullHeight: 1169, belowNotchHeight: 1125) == 1
               && (try String(contentsOf: settingsXML, encoding: .utf8)).contains("<ScreenHeight value=\"1169\" />"),
               "GTA was not set to the display's full height")
    try expect(try RockstarSupport.fitGTAToScreen(prefix: prefix, width: 1800, fullHeight: 1169, belowNotchHeight: 1125) == 0,
               "GTA's resolution was changed twice")
    print("PASS: Epic games start under the stand-in; Rockstar titles get the DXMT launcher environment and GTA V settings")
    try forzaChecks(root: root.appendingPathComponent("forza"), gptkAdapter: gptkAdapter, gptkRoot: gptkRoot)
}

/// Forza Horizon 6 in a Steam bottle on a GameHub GPTK adapter. The shipped proxy stands in for
/// D3DMetal's d3d12.dll: both are PE files that export "d3d12.dll".
func forzaChecks(root: URL, gptkAdapter: URL, gptkRoot: URL) throws {
    let fm = FileManager.default
    let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("assets/forza", isDirectory: true)
    let proxy = assets.appendingPathComponent("d3d12-fh6.dll"), hooks = assets.appendingPathComponent("sippy-wine-hooks.dylib")
    try expect(fm.fileExists(atPath: proxy.path) && fm.fileExists(atPath: hooks.path), "The Forza files are missing from assets/forza")

    let gptkWine = gptkRoot.appendingPathComponent("wine", isDirectory: true)
    try expect(ForzaSupport.gptkWineDirectory(runtime: gptkAdapter) == nil, "A GPTK without d3d12.so was taken")
    try fm.createDirectory(at: gptkWine.appendingPathComponent("x86_64-unix"), withIntermediateDirectories: true)
    try Data("so".utf8).write(to: gptkWine.appendingPathComponent("x86_64-unix/d3d12.so"))
    try fm.removeItem(at: gptkWine.appendingPathComponent("x86_64-windows/d3d12.dll"))
    try fm.copyItem(at: proxy, to: gptkWine.appendingPathComponent("x86_64-windows/d3d12.dll"))
    try expect(ForzaSupport.gptkWineDirectory(runtime: gptkAdapter)?.standardizedFileURL.path == gptkWine.standardizedFileURL.path,
               "The adapter's GPTK folder was not found: \(String(describing: ForzaSupport.gptkWineDirectory(runtime: gptkAdapter)))")

    let bottle = root.appendingPathComponent("bottle", isDirectory: true)
    let prefix = bottle.appendingPathComponent("prefix", isDirectory: true)
    let apps = prefix.appendingPathComponent("drive_c/Program Files (x86)/Steam/steamapps", isDirectory: true)
    let game = apps.appendingPathComponent("common/ForzaHorizon6", isDirectory: true)
    try fm.createDirectory(at: game, withIntermediateDirectories: true)
    try Data("MZ".utf8).write(to: game.appendingPathComponent("forzahorizon6.exe"))
    try expect(ForzaSupport.gameDirectory(prefix: prefix) == nil, "A game without Steam's manifest was taken as installed")
    try Data("\"AppState\" {}".utf8).write(to: apps.appendingPathComponent("appmanifest_2483190.acf"))
    try expect(ForzaSupport.gameDirectory(prefix: prefix) != nil, "The installed game was not found")
    try Data("someone else's d3d12".utf8).write(to: game.appendingPathComponent("d3d12.dll"))

    let resources = ForzaSupport.Resources(proxy: proxy, hooks: hooks)
    let envFolder = try ForzaSupport.prepare(prefix: prefix, bottleDirectory: bottle, gptkWine: gptkWine, resources: resources)
    try expect(try Data(contentsOf: game.appendingPathComponent("d3d12.dll")) == Data(contentsOf: proxy)
               && (try String(contentsOf: game.appendingPathComponent("d3d12.dll.sippy-original"), encoding: .utf8)) == "someone else's d3d12",
               "The proxy was not put beside the game, or the old d3d12.dll was not kept")
    let alias = try Data(contentsOf: bottle.appendingPathComponent("fh6-d3d12/x86_64-windows/apd12.dll"))
    try expect(alias.range(of: Data("apd12.dll\0".utf8)) != nil && alias == (try Data(contentsOf: prefix.appendingPathComponent("drive_c/windows/system32/apd12.dll"))),
               "D3DMetal's alias does not export apd12.dll")
    try expect((try fm.destinationOfSymbolicLink(atPath: bottle.appendingPathComponent("fh6-d3d12/x86_64-unix/apd12.so").path))
               == gptkWine.appendingPathComponent("x86_64-unix/d3d12.so").path, "apd12.so does not point at D3DMetal's d3d12.so")
    let env = try String(contentsOf: envFolder.appendingPathComponent("forzahorizon6.exe.env"), encoding: .utf8)
    try expect(env.contains("D3DM_VENDOR_ID=4318\n") && env.contains("D3DM_SUPPORT_DXR=0\n")
               && env.contains("DYLD_INSERT_LIBRARIES=\(hooks.path)\n")
               && env.contains("WINEDLLPATH=\(gptkWine.path):\(bottle.appendingPathComponent("fh6-d3d12").path)\n"),
               "The game's environment file is wrong: \(env)")
    try ForzaSupport.prepare(prefix: prefix, bottleDirectory: bottle, gptkWine: gptkWine, resources: resources)
    try expect((try String(contentsOf: game.appendingPathComponent("d3d12.dll.sippy-original"), encoding: .utf8)) == "someone else's d3d12",
               "Preparing again replaced the kept d3d12.dll")

    try expect(!ForzaSupport.hasRegistry(prefix: prefix), "A prefix without the override was taken as set up")
    try Data("[Software\\\\Wine\\\\AppDefaults\\\\forzahorizon6.exe\\\\DllOverrides] 1\n\"*d3d12\"=\"native,builtin\"\n".utf8)
        .write(to: prefix.appendingPathComponent("user.reg"))
    try expect(ForzaSupport.hasRegistry(prefix: prefix) && ForzaSupport.registry.contains("\"*d3d12\"=\"native,builtin\"\r\n"),
               "The game's DLL override is not recognized")

    let users = prefix.appendingPathComponent("drive_c/users", isDirectory: true)
    try fm.createDirectory(at: users.appendingPathComponent("player/AppData"), withIntermediateDirectories: true)
    try fm.createDirectory(at: users.appendingPathComponent("Public"), withIntermediateDirectories: true)
    try expect(try ProtonUserProfile.link(prefix: prefix)
               && (try fm.destinationOfSymbolicLink(atPath: users.appendingPathComponent("steamuser").path)) == "player"
               && !(try ProtonUserProfile.link(prefix: prefix)), "steamuser was not linked to the bottle's user once")

    var notPE = Data("not a PE file at all, just text".utf8)
    try expectThrows("A file that isn't a PE was renamed") { try PEImage.renameExport(&notPE, to: "x.dll") }
    print("PASS: Forza Horizon 6 gets the D3D12 proxy, D3DMetal as apd12, its own environment and override; steamuser links to the bottle's user")
    try steamShortcutChecks(root: root.appendingPathComponent("shortcuts"))
}

/// Steam games read from a bottle's libraries, and the game shortcuts' links and apps.
func steamShortcutChecks(root: URL) throws {
    let fm = FileManager.default
    let prefix = root.appendingPathComponent("prefix", isDirectory: true)
    let steam = prefix.appendingPathComponent("drive_c/Program Files (x86)/Steam", isDirectory: true)
    let other = root.appendingPathComponent("Other Library", isDirectory: true)
    func game(_ library: URL, _ id: String, _ name: String, _ folder: String, flags: Int = 4, exe: String? = nil) throws {
        let apps = library.appendingPathComponent("steamapps", isDirectory: true)
        let dir = apps.appendingPathComponent("common/\(folder)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if let exe { try Data(repeating: 1, count: 64).write(to: dir.appendingPathComponent(exe)) }
        try Data("\"AppState\"\n{\n\t\"appid\"\t\t\"\(id)\"\n\t\"name\"\t\t\"\(name)\"\n\t\"StateFlags\"\t\t\"\(flags)\"\n\t\"installdir\"\t\t\"\(folder)\"\n}\n".utf8)
            .write(to: apps.appendingPathComponent("appmanifest_\(id).acf"))
    }
    try fm.createDirectory(at: steam, withIntermediateDirectories: true)
    try Data("MZ".utf8).write(to: steam.appendingPathComponent("steam.exe"))
    try game(steam, "228980", "Steamworks Common Redistributables", "Steamworks Shared")
    try game(steam, "2483190", "Forza Horizon 6", "ForzaHorizon6", exe: "forzahorizon6.exe")
    try game(steam, "2290180", "Riders Republic", "RidersRepublic", flags: 6)
    try game(other, "1426210", "It Takes Two", "ItTakesTwo")
    try game(steam, "666", "Escape", "..")
    let windowsOther = "Z:" + other.path.replacingOccurrences(of: "/", with: "\\\\")
    try Data("\"libraryfolders\"\n{\n\t\"0\"\n\t{\n\t\t\"path\"\t\t\"C:\\\\Program Files (x86)\\\\Steam\"\n\t}\n\t\"1\"\n\t{\n\t\t\"path\"\t\t\"\(windowsOther)\"\n\t}\n}\n".utf8)
        .write(to: steam.appendingPathComponent("steamapps/libraryfolders.vdf"))
    let games = SteamLibrary.installedGames(prefix: prefix)
    try expect(games.map(\.name) == ["Forza Horizon 6", "It Takes Two", "Riders Republic"],
               "Unexpected Steam games: \(games.map(\.name))")
    try expect(games.first { $0.appID == "2290180" }?.needsUpdate == true && games.first { $0.appID == "2483190" }?.needsUpdate == false,
               "Steam's update state was not read")
    try expect(SteamLibrary.mainExecutable(of: games[0])?.lastPathComponent == "forzahorizon6.exe", "The game's program was not found")

    let bottle = UUID()
    let steamTarget = GameShortcut.Target.steam(bottle: bottle, appID: "2483190")
    try expect(GameShortcut.target(from: GameShortcut.url(for: steamTarget)) == steamTarget
               && GameShortcut.target(from: GameShortcut.url(for: .epic(appName: "8769e240_x-1"))) == .epic(appName: "8769e240_x-1"),
               "Shortcut links do not round-trip")
    for bad in ["sippy://play?store=steam&bottle=\(bottle.uuidString)&app=24;rm", "sippy://play?store=epic&app=a/b",
                "sippy://play?store=steam&app=1", "sippy://other?store=epic&app=x", "https://play?store=epic&app=x",
                "sippy://play?store=epic&app=x&app=y", "sippy://play?store=epic&app=x&extra=1"] {
        try expect(GameShortcut.target(from: URL(string: bad)!) == nil, "A bad link was accepted: \(bad)")
    }
    let applications = root.appendingPathComponent("Applications", isDirectory: true)
    let app = try GameShortcut.create(name: "Forza Horizon 6", target: steamTarget, icon: nil, in: applications)
    let script = try String(contentsOf: app.appendingPathComponent("Contents/MacOS/launch"), encoding: .utf8)
    try expect(GameShortcut.isShortcut(app) && script.contains("/usr/bin/open 'sippy://play?store=steam&bottle=\(bottle.uuidString)&app=2483190'")
               && GameShortcut.existing(for: steamTarget, name: "Forza Horizon 6", in: applications) == app,
               "The shortcut app is wrong: \(script)")
    try expect(try GameShortcut.create(name: "Forza Horizon 6", target: steamTarget, icon: nil, in: applications) == app,
               "Sippy's own shortcut was not replaced")
    let foreign = applications.appendingPathComponent("Someone Else.app/Contents", isDirectory: true)
    try fm.createDirectory(at: foreign, withIntermediateDirectories: true)
    try expectThrows("Another app was replaced by a shortcut") {
        try GameShortcut.create(name: "Someone Else", target: steamTarget, icon: nil, in: applications)
    }
    try expect(try GameShortcut.create(name: "../Odd: Name", target: .epic(appName: "x"), icon: nil, in: applications).lastPathComponent == "-Odd - Name.app",
               "A game name was not made a safe file name")
    print("PASS: Steam games come from every library in a bottle; game shortcuts make safe sippy:// links and apps")
}
