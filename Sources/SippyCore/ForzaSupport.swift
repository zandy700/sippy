import Foundation

/// Forza Horizon 6 (Steam app 2483190) in a Steam bottle that runs GameHub's Wine with GPTK 4.
///
/// What it needs, each found by running the game (docs/FORZA.md):
/// - MacGameFix's D3D12 proxy as the game's `d3d12.dll`, in front of GameHub's D3DMetal (loaded as
///   `apd12.dll`): D3DMetal refuses the shader model the game asks for, and the game stops with
///   "Your graphics card is not supported (FH206)". The proxy also carries the copy protection's
///   exception chain, without which the game stops for a moment every few frames.
/// - MacGameFix's engine fixes, loaded into the game's Wine process with `DYLD_INSERT_LIBRARIES`
///   through Sippy's stand-in for NotProton's plugin host: system calls and exceptions the copy
///   protection raises on top of a suspend ("nested exception on signal stack" at the splash screen).
/// - D3DMetal told the GPU is an NVIDIA RTX 4070 (FHE21 at start on M5 Macs) and that there is no
///   ray tracing (turning it on in the game ends it with FHE21).
/// These go in the game's own environment file (`process-env/forzahorizon6.exe.env`, which GameHub's
/// Wine reads through `WINE_PROCESS_ENV_DIR`), so Steam and every other program keep theirs.
public enum ForzaSupport {
    public static let steamAppID = "2483190"
    public static let executableName = "forzahorizon6.exe"
    static let folderName = "ForzaHorizon6"

    /// What Sippy ships for the game: the proxy and the engine fixes, both GPL-3.0 (tools/forza).
    public struct Resources: Sendable {
        public var proxy: URL
        public var hooks: URL
        public init(proxy: URL, hooks: URL) { self.proxy = proxy; self.hooks = hooks }
    }

    static func steamApps(prefix: URL) -> URL {
        prefix.appendingPathComponent("drive_c/Program Files (x86)/Steam/steamapps", isDirectory: true)
    }

    /// The game's folder in the bottle's Steam library, when Steam lists it as installed there.
    public static func gameDirectory(prefix: URL) -> URL? {
        let apps = steamApps(prefix: prefix)
        let fm = FileManager.default
        let folder = apps.appendingPathComponent("common/\(folderName)", isDirectory: true)
        guard fm.fileExists(atPath: apps.appendingPathComponent("appmanifest_\(steamAppID).acf").path),
              fm.fileExists(atPath: folder.appendingPathComponent(executableName).path) else { return nil }
        return folder
    }

    /// The GPTK folder (`…/gptk-4.x/wine`) a Sippy GameHub adapter puts on WINEDLLPATH, if the
    /// runtime is one and has D3DMetal's d3d12 for x86_64.
    public static func gptkWineDirectory(runtime: URL) -> URL? {
        guard GameHubComponents.isAdapter(runtime),
              let script = try? String(contentsOf: runtime, encoding: .utf8) else { return nil }
        for line in script.split(separator: "\n") where line.hasPrefix("export WINEDLLPATH=") {
            var value = String(line.dropFirst("export WINEDLLPATH=".count))
            guard value.hasPrefix("'"), value.hasSuffix("'"), value.count >= 2 else { return nil }
            value = String(value.dropFirst().dropLast()).replacingOccurrences(of: "'\\''", with: "'")
            let folder = URL(fileURLWithPath: value, isDirectory: true)
            let fm = FileManager.default
            guard fm.fileExists(atPath: folder.appendingPathComponent("x86_64-windows/d3d12.dll").path),
                  fm.fileExists(atPath: folder.appendingPathComponent("x86_64-unix/d3d12.so").path) else { return nil }
            return folder
        }
        return nil
    }

    /// `*d3d12=native,builtin` for the game alone, so its folder's proxy loads and nothing else changes.
    public static let registry = """
    Windows Registry Editor Version 5.00\r
    \r
    [HKEY_CURRENT_USER\\Software\\Wine\\AppDefaults\\forzahorizon6.exe\\DllOverrides]\r
    "*d3d12"="native,builtin"\r

    """

    public static func hasRegistry(prefix: URL) -> Bool {
        guard let text = try? String(contentsOf: prefix.appendingPathComponent("user.reg"), encoding: .utf8) else { return false }
        guard let range = text.range(of: "[Software\\\\Wine\\\\AppDefaults\\\\forzahorizon6.exe\\\\DllOverrides]") else { return false }
        let section = text[range.upperBound...].prefix { $0 != "[" }
        return section.contains("\"*d3d12\"=\"native,builtin\"")
    }

    /// Lays out the proxy and its D3DMetal alias and writes the game's environment file. Returns the
    /// environment folder to pass as WINE_PROCESS_ENV_DIR. Leaves a d3d12.dll that isn't the proxy
    /// beside the game as `d3d12.dll.sippy-original`.
    @discardableResult
    public static func prepare(prefix: URL, bottleDirectory: URL, gptkWine: URL, resources: Resources) throws -> URL {
        let fm = FileManager.default
        guard let game = gameDirectory(prefix: prefix) else { throw CocoaError(.fileNoSuchFile) }

        // D3DMetal as apd12: its PE with the export name changed (Wine tells builtins apart by it),
        // and its Mach-O half linked under the new name.
        let alias = bottleDirectory.appendingPathComponent("fh6-d3d12", isDirectory: true)
        let windows = alias.appendingPathComponent("x86_64-windows", isDirectory: true)
        let unix = alias.appendingPathComponent("x86_64-unix", isDirectory: true)
        try fm.createDirectory(at: windows, withIntermediateDirectories: true)
        try fm.createDirectory(at: unix, withIntermediateDirectories: true)
        var real = try Data(contentsOf: gptkWine.appendingPathComponent("x86_64-windows/d3d12.dll"))
        try PEImage.renameExport(&real, to: "apd12.dll")
        try GameHubComponents.writeIfChanged(real, to: windows.appendingPathComponent("apd12.dll"))
        let system32 = prefix.appendingPathComponent("drive_c/windows/system32", isDirectory: true)
        try fm.createDirectory(at: system32, withIntermediateDirectories: true)
        try GameHubComponents.writeIfChanged(real, to: system32.appendingPathComponent("apd12.dll"))
        let link = unix.appendingPathComponent("apd12.so")
        let target = gptkWine.appendingPathComponent("x86_64-unix/d3d12.so").path
        if (try? fm.destinationOfSymbolicLink(atPath: link.path)) != target {
            try? fm.removeItem(at: link)
            try fm.createSymbolicLink(atPath: link.path, withDestinationPath: target)
        }

        // The proxy beside the game.
        let proxy = try Data(contentsOf: resources.proxy)
        let live = game.appendingPathComponent("d3d12.dll")
        if let current = try? Data(contentsOf: live), current != proxy {
            let kept = game.appendingPathComponent("d3d12.dll.sippy-original")
            if !fm.fileExists(atPath: kept.path), !isProxy(current) { try fm.copyItem(at: live, to: kept) }
        }
        try GameHubComponents.writeIfChanged(proxy, to: live)

        let folder = bottleDirectory.appendingPathComponent("process-env", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try GameHubComponents.writeIfChanged(Data(environment(gptkWine: gptkWine, alias: alias, hooks: resources.hooks).utf8),
                                             to: folder.appendingPathComponent("\(executableName).env"))
        return folder
    }

    /// The proxy says what it is in its strings ("tsshim"); D3DMetal's d3d12.dll doesn't.
    static func isProxy(_ data: Data) -> Bool { data.range(of: Data("tsshim".utf8)) != nil }

    static func environment(gptkWine: URL, alias: URL, hooks: URL) -> String {
        [
            "D3DM_VENDOR_ID=4318",
            "D3DM_DEVICE_ID=10118",
            "D3DM_DEVICE_DESCRIPTION=NVIDIA GeForce RTX 4070",
            "D3DM_SUPPORT_DXR=0",
            "D3DM_MAX_FPS=60",
            "WINEDLLPATH=\(gptkWine.path):\(alias.path)",
            "DYLD_INSERT_LIBRARIES=\(hooks.path)",
            "MGF_ENGINE_FIXES=direct-syscall,once-reentry,timer-overflow,dualstack-ipv4",
            "MGF_FH6_ROSETTA_PACER=60",
            // MacGameFix's recommended WINENCPU=8, in Proton's form: the game sees 8 processors and
            // starts fewer worker threads.
            "WINE_CPU_TOPOLOGY=8:0,1,2,3,4,5,6,7",
            "WINEDEBUG=-all,err+all",
        ].joined(separator: "\n") + "\n"
    }
}

/// Proton-based Wine (GameHub's) always names the Windows user `steamuser`. A bottle made with
/// another Wine keeps its settings, Steam sign-in and saves under its own user, so `steamuser`
/// is made a link to that user before such a Wine first runs in it.
public enum ProtonUserProfile {
    /// Links `users/steamuser` to the bottle's one other user. Returns whether it made the link.
    @discardableResult
    public static func link(prefix: URL) throws -> Bool {
        let users = prefix.appendingPathComponent("drive_c/users", isDirectory: true)
        let fm = FileManager.default
        let steamuser = users.appendingPathComponent("steamuser")
        if (try? fm.destinationOfSymbolicLink(atPath: steamuser.path)) != nil || fm.fileExists(atPath: steamuser.path) { return false }
        let others = ((try? fm.contentsOfDirectory(atPath: users.path)) ?? []).filter { name in
            guard !name.hasPrefix("."), name != "Public", name != "steamuser" else { return false }
            var directory: ObjCBool = false
            return fm.fileExists(atPath: users.appendingPathComponent(name).path, isDirectory: &directory) && directory.boolValue
        }
        guard others.count == 1 else { return false }
        try fm.createSymbolicLink(atPath: steamuser.path, withDestinationPath: others[0])
        return true
    }
}

/// The few PE edits Sippy needs.
public enum PEImage {
    public enum Failure: Error { case notPE, noExports, nameTooLong }

    /// Changes the DLL name in the export directory, as `pe.pl rename-export` in MacGameFix does.
    public static func renameExport(_ data: inout Data, to name: String) throws {
        func u16(_ at: Int) throws -> Int {
            guard at >= 0, at + 2 <= data.count else { throw Failure.notPE }
            return Int(data[data.startIndex + at]) | Int(data[data.startIndex + at + 1]) << 8
        }
        func u32(_ at: Int) throws -> Int { try (u16(at) | u16(at + 2) << 16) }
        let pe = try u32(0x3c)
        guard pe + 24 <= data.count, data.subdata(in: (data.startIndex + pe)..<(data.startIndex + pe + 4)) == Data([0x50, 0x45, 0, 0]) else {
            throw Failure.notPE
        }
        let sections = try u16(pe + 6), optionalSize = try u16(pe + 20), optional = pe + 24
        let is64 = try u16(optional) == 0x20b
        let exportRVA = try u32(optional + (is64 ? 112 : 96))
        guard exportRVA != 0 else { throw Failure.noExports }
        func offset(_ rva: Int) throws -> Int {
            let table = optional + optionalSize
            for i in 0..<sections {
                let s = table + i * 40
                let virtualSize = try u32(s + 8), address = try u32(s + 12), rawSize = try u32(s + 16), raw = try u32(s + 20)
                if rva >= address, rva < address + max(virtualSize, rawSize) { return raw + rva - address }
            }
            throw Failure.notPE
        }
        let nameAt = try offset(try u32(try offset(exportRVA) + 12))
        var end = nameAt
        while end < data.count, data[data.startIndex + end] != 0 { end += 1 }
        let old = end - nameAt
        let new = Array(name.utf8)
        guard new.count <= old else { throw Failure.nameTooLong }
        data.replaceSubrange((data.startIndex + nameAt)..<(data.startIndex + end), with: new + Array(repeating: 0, count: old - new.count))
    }
}
