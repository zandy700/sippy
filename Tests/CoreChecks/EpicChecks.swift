import Darwin
import Foundation
import SippyCore

// MARK: - Epic Games through Legendary (no network: fixtures, an injected fetcher and a fake legendary script)

/// Eight check groups for Epic Games support and per-bottle Wine.
func epicChecks(root: URL, fakeWine: URL) async throws {
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    try await legendaryDownloadChecks(root: root.appendingPathComponent("download"))
    try legendaryJSONChecks()
    try legendaryProgressChecks()
    try legendaryNoiseChecks()
    try epicAuthCodeChecks()
    try epicLaunchPlanChecks(root: root.appendingPathComponent("launch"), fakeWine: fakeWine)
    try await legendaryClientChecks(root: root.appendingPathComponent("client"), fakeWine: fakeWine)
    try runtimeChoiceChecks(root: root.appendingPathComponent("runtimes"))
}

func legendaryDownloadChecks(root: URL) async throws {
    let fm = FileManager.default
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    let fixture = root.appendingPathComponent("legendary_macOS_arm64")
    try Data("#!/bin/sh\necho fixture-legendary\n".utf8).write(to: fixture)
    let size = Int64(try Data(contentsOf: fixture).count)
    let good = try sha256Hex(fixture)
    func package(_ sha: String, url: String = "https://fixture.invalid/legendary") -> RuntimePackage {
        RuntimePackage(filename: fixture.lastPathComponent, url: URL(string: url)!, sha256: sha, size: size)
    }
    let copy: RuntimeInstaller.Fetch = { _, _, destination, progress in
        try FileManager.default.copyItem(at: fixture, to: destination); progress(size)
    }
    func leftovers(_ installer: LegendaryInstaller) -> [String] {
        ((try? fm.contentsOfDirectory(atPath: installer.toolsRoot.path)) ?? []).filter { $0 != ".legendary-install.lock" }
    }

    // Wrong checksum: refused, nothing installed, nothing made executable, no partial files.
    let mismatch = LegendaryInstaller(dataRoot: root.appendingPathComponent("mismatch"),
                                      package: package(String(repeating: "0", count: 64)), fetch: copy)
    do { _ = try await mismatch.install(); throw CheckFailure(description: "A Legendary download with the wrong checksum was installed") }
    catch LegendaryInstallError.checksumMismatch {}
    try expect(!fm.fileExists(atPath: mismatch.executableURL.path) && leftovers(mismatch).isEmpty,
               "A rejected Legendary download left files: \(leftovers(mismatch))")
    try expect(mismatch.installedExecutable() == nil, "A rejected Legendary download counts as installed")

    // Plain HTTP is refused by the shared HTTPS fetcher and reported as a Legendary error.
    let plain = LegendaryInstaller(dataRoot: root.appendingPathComponent("plain"), package: package(good, url: "http://example.com/legendary"))
    do { _ = try await plain.install(); throw CheckFailure(description: "A plain HTTP Legendary download was accepted") }
    catch LegendaryInstallError.insecureDownload {}

    // Verified bytes: installed at Tools/legendary-<version>/legendary, executable, and re-checked later.
    let verified = LegendaryInstaller(dataRoot: root.appendingPathComponent("good"), package: package(good), fetch: copy)
    let executable = try await verified.install()
    try expect(executable.path.hasSuffix("/Tools/legendary-\(Legendary.version)/legendary"), "Legendary was installed at \(executable.path)")
    let mode = (try fm.attributesOfItem(atPath: executable.path)[.posixPermissions] as? NSNumber)?.intValue ?? 0
    try expect(mode & 0o777 == 0o755 && verified.installedExecutable() == executable, "The verified Legendary is not executable or not found")
    try expect(leftovers(verified) == ["legendary-\(Legendary.version)"], "Legendary install left temporary files: \(leftovers(verified))")
    let handle = try FileHandle(forWritingTo: executable); try handle.seekToEnd(); try handle.write(contentsOf: Data("x".utf8)); try handle.close()
    try expect(verified.installedExecutable() == nil, "An altered Legendary binary still counts as installed")
    _ = try await verified.install()
    try expect(try sha256Hex(executable) == good, "Reinstalling did not replace an altered Legendary binary")
    // The pinned release builds are HTTPS GitHub URLs with SHA-256 values.
    for pinned in [Legendary.arm64, Legendary.x64] {
        try expect(pinned.url.scheme == "https" && pinned.url.host == "github.com" && pinned.sha256.count == 64
                   && pinned.url.path.contains("/\(Legendary.version)/"), "A pinned Legendary build has a bad URL or checksum")
    }
    print("PASS: Legendary download is checksum-verified before it becomes executable; mismatches, plain HTTP and altered binaries are refused")
}

/// Fixtures shaped like Legendary 0.21.1 output (field names from its source and real runs with made-up data).
let listFixture = """
[{"metadata": {"id": "c0ffee01", "namespace": "aurora", "title": "Aurora Drift", "categories": [{"path": "games"}, {"path": "applications"}], \
"customAttributes": {"CanRunOffline": {"type": "STRING", "value": "true"}, "FolderName": {"type": "STRING", "value": "AuroraDrift"}}, \
"keyImages": [{"type": "DieselGameBox", "url": "https://example.invalid/box.jpg"}]}, "asset_infos": {"Windows": {"app_name": "Aurora", \
"asset_id": "Aurora", "build_version": "1.2.0-win", "catalog_item_id": "c0ffee01", "label_name": "Live", "namespace": "aurora", "metadata": {}, \
"sidecar_rev": 0}}, "app_name": "Aurora", "app_title": "Aurora Drift", "base_urls": [], "sidecar": null, "achievements": null, \
"dlcs": [{"metadata": {"id": "c0ffee02", "title": "Aurora Drift: Night Pack", "mainGameItem": {"id": "c0ffee01"}}, "asset_infos": {}, \
"app_name": "AuroraNight", "app_title": "Aurora Drift: Night Pack", "base_urls": [], "sidecar": null, "achievements": null}]}, \
{"metadata": {"id": "c0ffee03", "title": "Orbit Racers", "customAttributes": {"ThirdPartyManagedApp": {"type": "STRING", "value": "The EA app"}}}, \
"asset_infos": {}, "app_name": "Orbit", "app_title": " Orbit Racers ", "base_urls": [], "sidecar": null, "achievements": null, "dlcs": []}]
"""
let installedFixture = """
[{"app_name": "Aurora", "install_path": "/Users/tester/Games/AuroraDrift", "title": "Aurora Drift", "version": "1.2.0-win", "base_urls": [], \
"can_run_offline": true, "egl_guid": "", "executable": "Binaries\\\\Win64\\\\Aurora.exe", "install_size": 48318382080, "install_tags": [], \
"is_dlc": false, "launch_parameters": "", "manifest_path": "", "needs_verification": false, "platform": "Windows", "prereq_info": null, \
"uninstaller": null, "requires_ot": false, "save_path": null, "is_preloaded": false}, \
{"app_name": "AuroraNight", "install_path": "/Users/tester/Games/AuroraDrift", "title": "Aurora Drift: Night Pack", "version": "1", \
"executable": "", "install_size": 0, "is_dlc": true, "platform": "Windows"}]
"""

func legendaryJSONChecks() throws {
    let games = try LegendaryJSON.games(Data(listFixture.utf8))
    try expect(games.map(\.appName) == ["Aurora", "Orbit"] && games[0].title == "Aurora Drift" && games[0].dlcCount == 1,
               "Owned games were parsed wrongly: \(games)")
    try expect(games[0].thirdPartyStore == nil && games[1].thirdPartyStore == "The EA app" && games[1].title == "Orbit Racers",
               "Third-party store games are not marked")
    let installed = try LegendaryJSON.installedGames(Data(installedFixture.utf8))
    try expect(installed.count == 2 && installed[0].appName == "Aurora" && installed[0].installSize == 48_318_382_080
               && installed[1].isDLC, "Installed games were parsed wrongly")
    try expect(installed[0].executableURL?.path == "/Users/tester/Games/AuroraDrift/Binaries/Win64/Aurora.exe",
               "A backslash executable path was not resolved inside the install folder")
    let escaping = EpicInstalledGame(appName: "X", title: "X", installPath: "/Games/X", executable: "..\\..\\etc\\x.exe")
    try expect(escaping.executableURL == nil, "An executable path escaping its install folder was accepted")
    // installed.json, Legendary's own record, is a dictionary keyed by app name.
    let record = try LegendaryJSON.installedGames(Data(#"{"Aurora": {"app_name": "Aurora", "install_path": "/G/A", "title": "Aurora Drift", "executable": "A.exe"}}"#.utf8))
    try expect(record.map(\.appName) == ["Aurora"], "installed.json was not read")
    let signedOut = try LegendaryJSON.status(Data(#"{"account": "<not logged in>", "games_available": 0, "games_installed": 0, "egl_sync_enabled": false, "config_directory": "/x"}"#.utf8))
    let signedIn = try LegendaryJSON.status(Data(#"{"account": "Tester", "games_available": 12, "games_installed": 1, "egl_sync_enabled": false, "config_directory": "/x"}"#.utf8))
    try expect(!signedOut.isSignedIn && signedIn.account == "Tester" && signedIn.gamesAvailable == 12, "Sign-in status was parsed wrongly")
    try expectThrows("Non-JSON list output was accepted") { _ = try LegendaryJSON.games(Data("Available games:".utf8)) }
    print("PASS: Legendary list, list-installed, installed.json and status JSON parse; DLC and third-party games are handled")
}

func legendaryProgressChecks() throws {
    var progress = EpicInstallProgress()
    let lines = ["[cli] INFO: Install size: 45678.12 MiB",
                 "[cli] INFO: Download size: 23456.78 MiB (Compression savings: 48.6%)",
                 "[DLManager] INFO: = Progress: 12.34% (1234/9999), Running for 00:01:02, ETA: 00:07:21",
                 "[DLManager] INFO:  - Downloaded: 2894.50 MiB, Written: 5120.00 MiB",
                 "[DLManager] INFO:  - Cache usage: 512.00 MiB, active tasks: 32",
                 "[DLManager] INFO:  + Download\t- 48.21 MiB/s (raw) / 96.40 MiB/s (decompressed)"]
    let changed = lines.map { progress.consume($0) }
    try expect(changed == [true, true, true, true, false, false], "Progress lines changed the wrong fields: \(changed)")
    try expect(progress.fraction == 0.1234 && progress.eta == "00:07:21" && progress.downloadedMiB == 2894.5
               && progress.downloadSizeMiB == 23456.78 && progress.installSizeMiB == 45678.12, "Progress was parsed wrongly: \(progress)")
    progress.consume("[DLManager] INFO: = Progress: 100.00% (9999/9999), Running for 01:00:00, ETA: 00:00:00")
    try expect(progress.fraction == 1, "Finished progress is not 100%")
    try expect(!progress.consume("= Progress: lots% (?)") && !progress.consume(""), "Garbage changed the progress")
    print("PASS: Legendary progress, ETA, download and install sizes are read from its log lines")
}

/// Real stderr from legendary 0.21.1 on this Mac: a stray PyInstaller child fails after the command.
let pyinstallerNoise = """
Traceback (most recent call last):
  File "pyi_rth_multiprocessing.py", line 54, in <module>
  File "pyi_rth_multiprocessing.py", line 16, in _pyi_rthook
  File "pyimod02_importers.py", line 457, in exec_module
  File "socket.py", line 52, in <module>
ModuleNotFoundError: No module named '_socket'
[PYI-56778:ERROR] Failed to execute script 'pyi_rth_multiprocessing' due to unhandled exception!
"""

func legendaryNoiseChecks() throws {
    let launchError = "[cli] ERROR: Game Fake is not currently installed!\n" + pyinstallerNoise
    try expect(LegendaryOutput.clean(launchError) == "[cli] ERROR: Game Fake is not currently installed!",
               "PyInstaller noise was not removed: \(LegendaryOutput.clean(launchError))")
    try expect(LegendaryOutput.clean(pyinstallerNoise).isEmpty, "A noise-only stderr is not empty after cleaning")
    let baseLibrary = "Traceback (most recent call last):\n  File \"<frozen>\", line 1\nFileNotFoundError: [Errno 2] No such file: '/var/folders/x/_MEI1/base_library.zip'\n[PYI-9:ERROR] Failed to execute script 'pyi_rth_inspect' due to unhandled exception!\n[cli] INFO: done"
    try expect(LegendaryOutput.clean(baseLibrary) == "[cli] INFO: done", "base_library.zip noise was not removed")
    // A real failure from Legendary itself is kept and reported.
    let signedOut = "[cli] INFO: Logging in...\nTraceback (most recent call last):\n  File \"cli.py\", line 3262, in <module>\n  File \"legendary/core.py\", line 218, in _login\nValueError: No saved credentials\n[PYI-56821:ERROR] Failed to execute script 'cli' due to unhandled exception!\n" + pyinstallerNoise
    let problems = LegendaryOutput.problems(stderr: signedOut)
    try expect(problems == ["ValueError: No saved credentials"], "Legendary's own traceback was lost: \(problems)")
    try expect(LegendaryError.from(exitCode: 1, problems: problems) == .signedOut, "Missing credentials don't mean signed out")
    try expect(LegendaryError.from(exitCode: 0, problems: LegendaryOutput.problems(stderr: launchError)) == .notInstalled,
               "An error logged with exit code 0 was ignored")
    try expect(LegendaryError.from(exitCode: 0, problems: LegendaryOutput.problems(stderr: pyinstallerNoise)) == nil,
               "PyInstaller noise was reported as a failure")
    let disk = LegendaryOutput.problems(stdout: " ! Failure: Not enough available disk space! 10.00 MiB < 20.00 MiB\n", stderr: "[cli] CRITICAL: Installation cannot proceed, exiting.")
    try expect(disk.count == 2 && LegendaryError.from(exitCode: 1, problems: disk) == .notEnoughSpace, "A disk space failure was not recognized")
    try expect(LegendaryError.from(exitCode: 1, problems: ["Game is out of date, please update or launch with update check skipping!"]) == .outOfDate
               && LegendaryError.from(exitCode: 3, problems: []) != nil, "Out-of-date or a bare failing exit code was not reported")
    print("PASS: PyInstaller noise is filtered from Legendary output; its own errors are kept and mapped, even with exit code 0")
}

func epicAuthCodeChecks() throws {
    let code = "0123456789abcdef0123456789abcdef"
    let page = #"{"warning":"Do not share this code with any 3rd party service.","redirectUrl":"https://localhost/launcher/authorized?code=\#(code)","authorizationCode":"\#(code)","exchangeCode":null,"sid":null,"ssoV2Enabled":true}"#
    try expect(EpicAuthCode.extract(page) == code, "The code was not read from the sign-in page JSON")
    try expect(EpicAuthCode.extract("  \(code)\n") == code && EpicAuthCode.extract("\"\(code)\"") == code, "A bare or quoted code was not accepted")
    try expect(EpicAuthCode.extract(#""authorizationCode":"\#(code)","exchangeCode":null"#) == code, "A JSON fragment was not read")
    try expect(EpicAuthCode.extract("https://localhost/launcher/authorized?code=\(code)") == code, "The redirect URL was not read")
    for bad in ["", "--delete", "-x \(code)", #"{"authorizationCode":null}"#, "abc", "\(code); rm -rf ~", String(repeating: "a", count: 200), "代码代码代码代码代码"] {
        try expect(EpicAuthCode.extract(bad) == nil, "An invalid sign-in code was accepted: \(bad)")
    }
    print("PASS: Epic authorization codes are read from pasted JSON, fragments, URLs or bare codes; option-like and malformed input is refused")
}

func epicLaunchPlanChecks(root: URL, fakeWine: URL) throws {
    let fm = FileManager.default
    let game = root.appendingPathComponent("Games/Aurora Drift", isDirectory: true)
    try fm.createDirectory(at: game.appendingPathComponent("Binaries/Win64"), withIntermediateDirectories: true)
    try Data("MZ".utf8).write(to: game.appendingPathComponent("Binaries/Win64/Aurora.exe"))
    func parameters(exe: String, directory: String? = nil, environment: [String: String] = [:]) -> EpicLaunchParameters {
        let json: [String: Any] = ["game_parameters": ["-windowed"], "game_executable": exe, "game_directory": directory ?? game.path,
                                   "egl_parameters": ["-AUTH_LOGIN=unused", "-AUTH_PASSWORD=secretcode", "-AUTH_TYPE=exchangecode", "-epicapp=Aurora"],
                                   "launch_command": ["/legendary/chosen/wine"], "working_directory": game.appendingPathComponent("Binaries/Win64").path,
                                   "user_parameters": ["-extra"], "environment": environment, "pre_launch_command": "", "pre_launch_wait": false]
        return try! LegendaryJSON.launchParameters(JSONSerialization.data(withJSONObject: json))
    }
    let plan = try EpicLaunchPlan(parameters: parameters(exe: "Binaries\\Win64\\Aurora.exe",
        environment: ["CX_BOTTLE": "Legendary", "WINEPREFIX": "/elsewhere", "DXVK_HUD": "fps", "DYLD_INSERT_LIBRARIES": "/x.dylib", "bad key": "1"]))
    let prefix = root.appendingPathComponent("prefix")
    let invocation = plan.invocation(runtime: try WineRuntime(selection: fakeWine), prefix: prefix, inherited: ["HOME": "/Users/tester", "SECRET_TOKEN": "x"])
    try expect(invocation.arguments == [game.appendingPathComponent("Binaries/Win64/Aurora.exe").path, "-windowed", "-extra",
                                        "-AUTH_LOGIN=unused", "-AUTH_PASSWORD=secretcode", "-AUTH_TYPE=exchangecode", "-epicapp=Aurora"],
               "Game arguments are in the wrong order: \(invocation.arguments)")
    try expect(invocation.executable.lastPathComponent == "wine" && invocation.environment["WINEPREFIX"] == prefix.path
               && invocation.environment["DXVK_HUD"] == "fps" && invocation.environment["CX_BOTTLE"] == nil
               && invocation.environment["DYLD_INSERT_LIBRARIES"] == nil && invocation.environment["SECRET_TOKEN"] == nil
               && invocation.environment["bad key"] == nil, "Launch environment was not filtered: \(invocation.environment)")
    try expect(invocation.workingDirectory?.lastPathComponent == "Win64", "The game's working directory was not used")
    try expectThrows("An executable outside the game folder was accepted") { _ = try EpicLaunchPlan(parameters: parameters(exe: "../../etc/evil.exe")) }
    try expectThrows("A missing executable was accepted") { _ = try EpicLaunchPlan(parameters: parameters(exe: "Missing.exe")) }
    do { _ = try EpicLaunchPlan(parameters: parameters(exe: "A.exe", directory: root.appendingPathComponent("gone").path)); throw CheckFailure(description: "A deleted game folder was accepted") }
    catch LegendaryError.installFolderMissing {}
    print("PASS: Epic launches run the game's .exe inside its folder with Sippy's Wine, prefix and filtered environment")
}

/// A stand-in for the legendary binary: answers the commands Sippy uses from files in LEGENDARY_CONFIG_PATH.
let fakeLegendary = #"""
#!/bin/sh
cfg="$LEGENDARY_CONFIG_PATH"
env > "$cfg/env.txt"
case "$1 $2" in
"status --offline")
  if [ -f "$cfg/account" ]; then a=$(cat "$cfg/account"); else a="<not logged in>"; fi
  printf '{"account": "%s", "games_available": 1, "games_installed": 0, "egl_sync_enabled": false, "config_directory": "%s"}\n' "$a" "$cfg"
  echo "Traceback (most recent call last):" >&2
  echo '  File "pyi_rth_multiprocessing.py", line 54, in <module>' >&2
  echo "ModuleNotFoundError: No module named '_socket'" >&2
  echo "[PYI-1:ERROR] Failed to execute script 'pyi_rth_multiprocessing' due to unhandled exception!" >&2 ;;
"list-installed --json")
  if [ -f "$cfg/installed.json" ]; then cat "$cfg/installed.json"; else echo "[]"; fi ;;
"auth --code")
  if [ "$3" = "0123456789abcdef0123456789abcdef" ]; then echo Tester > "$cfg/account"; else echo "[cli] ERROR: Login attempt failed, please see log for details." >&2; fi ;;
"-y install")
  if [ "$3" = "Slow" ]; then
    echo "[DLManager] INFO: = Progress: 1.00% (1/100), Running for 00:00:01, ETA: 00:01:40" >&2
    trap 'touch "$cfg/parent-interrupted"; exit 130' INT
    sh -c 'trap "touch \"$0/child-interrupted\"; exit 0" INT; sleep 30' "$cfg"
    exit 0
  fi
  echo "[cli] INFO: Download size: 1024.00 MiB (Compression savings: 50.0%)" >&2
  printf '[DLManager] INFO: = Progress: 50.00%% (5/10), Running for 00:00:01, ETA: 00:00:01\r' >&2
  echo "[DLManager] INFO:  - Downloaded: 512.00 MiB, Written: 1024.00 MiB" >&2
  echo "[cli] ERROR: Unable to get SDL data for $3" >&2
  printf '[{"app_name": "%s", "install_path": "%s/game", "title": "Fixture", "executable": "Game.exe"}]' "$3" "$cfg" > "$cfg/installed.json" ;;
"-y import")
  echo "[cli] ERROR: No files belonging to Game \"Fixture\" ($3) found in the specified location, please verify that the path is correct." >&2 ;;
*) echo "[cli] ERROR: unexpected command $*" >&2; exit 2 ;;
esac
"""#

final class ProgressLog: @unchecked Sendable {
    private let lock = NSLock(); private var values: [EpicInstallProgress] = []
    func add(_ value: EpicInstallProgress) { lock.withLock { values.append(value) } }
    var all: [EpicInstallProgress] { lock.withLock { values } }
}

func legendaryClientChecks(root: URL, fakeWine: URL) async throws {
    let fm = FileManager.default
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    let binary = root.appendingPathComponent("legendary")
    try Data(fakeLegendary.utf8).write(to: binary)
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)
    let config = root.appendingPathComponent("Epic with space", isDirectory: true)
    let client = LegendaryClient(executable: binary, configDirectory: config)
    setenv("SIPPY_CHECK_SECRET", "do-not-pass", 1)
    defer { unsetenv("SIPPY_CHECK_SECRET") }

    let status = try await client.status()
    try expect(!status.isSignedIn, "The fake Legendary reported a sign-in")
    let environment = try String(contentsOf: config.appendingPathComponent("env.txt"), encoding: .utf8)
        .split(separator: "\n").compactMap { $0.split(separator: "=", maxSplits: 1).first.map(String.init) }
    let unexpected = Set(environment).subtracting(["HOME", "PATH", "TMPDIR", "LANG", "LEGENDARY_CONFIG_PATH", "PWD", "SHLVL", "_", "OLDPWD"])
    try expect(unexpected.isEmpty && environment.contains("LEGENDARY_CONFIG_PATH"), "Legendary got extra environment: \(unexpected)")

    // Sign-in: an option-like code never reaches Legendary; a rejected code is reported; a good one signs in.
    do { try await client.signIn(code: "--delete"); throw CheckFailure(description: "An option-like sign-in code was passed on") }
    catch LegendaryError.invalidCode {}
    do { try await client.signIn(code: "ffffffffffffffffffffffffffffffff"); throw CheckFailure(description: "A rejected sign-in code was accepted") }
    catch LegendaryError.signInRejected {}
    try await client.signIn(code: #"{"authorizationCode":"0123456789abcdef0123456789abcdef"}"#)
    let account = try await client.status().account
    try expect(account == "Tester", "Signing in did not take effect")

    // Install: progress streams (including a line ending in \r); a logged non-fatal error doesn't fail it.
    let log = ProgressLog()
    try await client.install(appName: "Fixture", basePath: root.appendingPathComponent("Games")) { log.add($0) }
    try expect(log.all.last?.fraction == 0.5 && log.all.last?.downloadedMiB == 512 && log.all.last?.downloadSizeMiB == 1024,
               "Install progress was not streamed: \(log.all)")
    let installedNames = try await client.installedGames().map(\.appName)
    try expect(installedNames == ["Fixture"], "The installed game was not listed")

    // Import: Legendary logs the problem and exits 0; Sippy still reports it.
    do { try await client.importGame(appName: "Other", folder: root); throw CheckFailure(description: "A failed import was reported as success") }
    catch LegendaryError.noGameFiles {}

    // Cancelling interrupts Legendary and its child processes (the whole group), like Control-C.
    let slowLog = ProgressLog()
    let slow = Task { try await client.install(appName: "Slow", basePath: root.appendingPathComponent("Games")) { slowLog.add($0) } }
    for _ in 0..<100 where slowLog.all.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
    try await Task.sleep(for: .milliseconds(200))
    slow.cancel()
    do { try await slow.value; throw CheckFailure(description: "A cancelled install finished") } catch is CancellationError {}
    for _ in 0..<40 where !fm.fileExists(atPath: config.appendingPathComponent("child-interrupted").path) {
        try await Task.sleep(for: .milliseconds(50))
    }
    try expect(fm.fileExists(atPath: config.appendingPathComponent("parent-interrupted").path)
               && fm.fileExists(atPath: config.appendingPathComponent("child-interrupted").path),
               "Cancelling did not interrupt Legendary and its children")
    let missing = LegendaryClient(executable: root.appendingPathComponent("absent"), configDirectory: config)
    do { _ = try await missing.status(); throw CheckFailure(description: "A missing Legendary ran") } catch LegendaryError.toolMissing {}
    print("PASS: Legendary runs with a minimal environment; sign-in, streamed install progress, exit-0 failures and group cancellation work")
}

func runtimeChoiceChecks(root: URL) throws {
    let fm = FileManager.default
    let runtime = root.appendingPathComponent("runtime/sikarugir-10.0_8", isDirectory: true)
    func script(_ path: String, executable: Bool = true) throws -> URL {
        let file = root.appendingPathComponent(path)
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: file)
        try fm.setAttributes([.posixPermissions: executable ? 0o700 : 0o600], ofItemAtPath: file.path)
        return file
    }
    let plain = try script("runtime/sikarugir-10.0_8/launch/wine")
    let d3dmetal = try script("runtime/sikarugir-10.0_8/launch-avx-d3dmetal/wine")
    _ = try script("runtime/sikarugir-10.0_8/launch-broken/wine", executable: false)
    _ = try script("runtime/sikarugir-10.0_8/wswine.bundle/bin/wine")
    let app = try script("Other/Wine Devel.app/Contents/Resources/wine/bin/wine")
    let known = WineRuntimeChoices.known(seeds: [plain, app]).map(\.path)
    try expect(known == [plain.path, app.path, d3dmetal.path].map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path },
               "Sibling Wine adapters were not offered: \(known)")
    try expect(WineRuntimeChoices.known(seeds: [], runtimeRoots: [runtime.deletingLastPathComponent()]).count == 2,
               "Runtimes in the data folder were not found")
    try expect(WineRuntimeChoices.displayName(for: d3dmetal) == "sikarugir-10.0_8 (avx-d3dmetal)"
               && WineRuntimeChoices.displayName(for: plain) == "sikarugir-10.0_8"
               && WineRuntimeChoices.displayName(for: app) == "Wine Devel", "Wine display names are wrong")

    let store = BottleStore(root: root.appendingPathComponent("Data"))
    let bottle = try store.create(name: "Epic Games", appID: "epic-games", runtime: plain)
    let switched = try store.setRuntime(d3dmetal, for: bottle.id)
    try expect(switched.runtimePath == d3dmetal.resolvingSymlinksInPath().path
               && (try store.load().first?.runtimePath) == switched.runtimePath, "A bottle's Wine was not changed and saved")
    try expectThrows("A bottle accepted a missing Wine") { _ = try store.setRuntime(root.appendingPathComponent("nope/wine"), for: bottle.id) }
    let lock = Darwin.open(store.directory(bottle.id).appendingPathComponent("operation.lock").path, O_CREAT | O_RDWR, mode_t(0o600))
    defer { Darwin.close(lock) }
    _ = flock(lock, LOCK_EX)
    do { _ = try store.setRuntime(plain, for: bottle.id); throw CheckFailure(description: "Wine was changed while the bottle was busy") }
    catch BottleError.busy {}
    flock(lock, LOCK_UN)
    try expect((try store.load().first?.runtimePath) == switched.runtimePath, "A refused Wine change altered the bottle")
    print("PASS: bottles can switch between known Wine builds (sibling adapters such as D3DMetal); missing Wine and busy bottles are refused")
}
