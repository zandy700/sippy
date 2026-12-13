import Foundation

/// Wine builds and graphics layers that GameHub (com.gamemac.www) has installed on this Mac.
/// Sippy doesn't ship or download any of them: when they are already on disk it writes small
/// adapters so bottles can use them, like the ones it writes for the Sikarugir runtime.
public struct GameHubComponents: Sendable {
    public struct Wine: Sendable, Equatable {
        public let id: String           // "wine-proton-11.0"
        public let name: String         // "Wine Proton 11.0"
        public let directory: URL       // holds bin/wine, lib, share
        public let environment: [String: String]
    }
    public struct Component: Sendable, Equatable {
        public let id: String           // "gptk-4.0-2", "dxmt-v0.74-for-cef"
        public let directory: URL       // holds wine/ (and external/ for GPTK)
    }

    public let wines: [Wine]
    /// Apple's Game Porting Toolkit (D3DMetal) packages, newest first.
    public let gptk: [Component]
    /// The DXMT build GameHub uses for Chromium-based launchers (Rockstar's, for example).
    public let dxmtForCEF: Component?

    public static var defaultRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/com.gamemac.www/wine-engine", isDirectory: true)
    }

    public static func discover(root: URL = defaultRoot) -> GameHubComponents {
        let fm = FileManager.default
        func manifest(_ directory: URL) -> [String: Any]? {
            guard let data = try? Data(contentsOf: directory.appendingPathComponent("manifest.json")) else { return nil }
            return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        }
        let installations = root.appendingPathComponent("containers/wine_installations", isDirectory: true)
        var wines: [Wine] = []
        for directory in (try? fm.contentsOfDirectory(at: installations, includingPropertiesForKeys: nil)) ?? [] {
            guard let info = manifest(directory), let id = info["id"] as? String, Self.isSafeName(id),
                  fm.isExecutableFile(atPath: directory.appendingPathComponent("bin/wine").path),
                  fm.isExecutableFile(atPath: directory.appendingPathComponent("bin/wineserver").path) else { continue }
            let template = info["environment"] as? [String: String] ?? [:]
            var environment: [String: String] = [:]
            for (key, value) in template where Self.isSafeEnvironmentKey(key) {
                environment[key] = value.replacingOccurrences(of: "${WINE_PATH}", with: directory.path)
            }
            wines.append(Wine(id: id, name: info["name"] as? String ?? id, directory: directory, environment: environment))
        }
        let downloads = root.appendingPathComponent("downloads", isDirectory: true)
        var gptk: [Component] = [], dxmt: Component?
        for directory in (try? fm.contentsOfDirectory(at: downloads, includingPropertiesForKeys: nil)) ?? [] {
            guard let info = manifest(directory), let id = info["id"] as? String, Self.isSafeName(id) else { continue }
            if id.hasPrefix("gptk-"),
               fm.fileExists(atPath: directory.appendingPathComponent("external/libd3dshared.dylib").path),
               fm.fileExists(atPath: directory.appendingPathComponent("wine/x86_64-windows/d3d12.dll").path) {
                gptk.append(Component(id: id, directory: directory))
            } else if id.hasPrefix("dxmt-"), id.hasSuffix("-for-cef"),
                      fm.fileExists(atPath: directory.appendingPathComponent("wine/x86_64-windows/d3d11.dll").path) {
                if dxmt == nil || id.compare(dxmt!.id, options: .numeric) == .orderedDescending { dxmt = Component(id: id, directory: directory) }
            }
        }
        let newestFirst: (String, String) -> Bool = { $0.compare($1, options: .numeric) == .orderedDescending }
        return GameHubComponents(wines: wines.sorted { newestFirst($0.id, $1.id) },
                                 gptk: gptk.sorted { newestFirst($0.id, $1.id) }, dxmtForCEF: dxmt)
    }

    /// File in each runtime folder Sippy writes, so it only ever replaces or removes its own folders.
    static let marker = ".sippy-gamehub"

    /// Writes `<runtimeRoot>/gamehub-<wine id>/launch[-<gptk id>]/{wine,wineserver}` for every Wine
    /// build, plain and with each GPTK package, and removes folders it wrote earlier whose Wine is gone.
    /// Returns the `wine` adapters.
    @discardableResult
    public func writeAdapters(into runtimeRoot: URL) throws -> [URL] {
        let fm = FileManager.default
        try fm.createDirectory(at: runtimeRoot, withIntermediateDirectories: true)
        var written: [URL] = [], keep = Set<String>()
        for wine in wines {
            let folder = runtimeRoot.appendingPathComponent("gamehub-\(wine.id)", isDirectory: true)
            keep.insert(folder.lastPathComponent)
            if fm.fileExists(atPath: folder.path), !fm.fileExists(atPath: folder.appendingPathComponent(Self.marker).path) { continue }
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try Self.writeIfChanged(Data("Written by Sippy for \(wine.name), installed by GameHub.\n".utf8),
                                    to: folder.appendingPathComponent(Self.marker))
            for variant in [nil] + gptk.map(Optional.some) {
                let launch = folder.appendingPathComponent(variant.map { "launch-\($0.id)" } ?? "launch", isDirectory: true)
                try fm.createDirectory(at: launch, withIntermediateDirectories: true)
                for tool in ["wine", "wineserver"] {
                    let file = launch.appendingPathComponent(tool)
                    try Self.writeIfChanged(Data(adapterScript(wine: wine, gptk: variant, tool: tool).utf8), to: file)
                    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
                }
                written.append(launch.appendingPathComponent("wine"))
            }
        }
        for folder in (try? fm.contentsOfDirectory(at: runtimeRoot, includingPropertiesForKeys: nil)) ?? []
        where folder.lastPathComponent.hasPrefix("gamehub-") && !keep.contains(folder.lastPathComponent)
            && fm.fileExists(atPath: folder.appendingPathComponent(Self.marker).path) {
            try? fm.removeItem(at: folder)
        }
        return written
    }

    func adapterScript(wine: Wine, gptk: Component?, tool: String) -> String {
        let q = RuntimeInstaller.shellQuoted
        var lines = ["#!/bin/sh",
                     "# Written by Sippy: \(wine.name)" + (gptk.map { " with \($0.id)" } ?? "") + ", installed by GameHub on this Mac.",
                     "export ROSETTA_ADVERTISE_AVX=1",
                     "export WINEMSYNC=1"]
        for key in wine.environment.keys.sorted() { lines.append("export \(key)=" + q(wine.environment[key]!)) }
        var libraries = [wine.directory.appendingPathComponent("lib").path,
                         wine.directory.appendingPathComponent("lib/wine/x86_64-unix").path]
        if let gptk {
            lines.append("export WINEDLLPATH=" + q(gptk.directory.appendingPathComponent("wine").path))
            lines.append("export WINE_GPTK_LIBD3DSHARED_PATH=" + q(gptk.directory.appendingPathComponent("external/libd3dshared.dylib").path))
            lines.append("export WINEENGINE_GPTK_DXGI_SPOOF_ENABLED=1")
            libraries.append(gptk.directory.appendingPathComponent("external").path)
        }
        lines.append("export DYLD_FALLBACK_LIBRARY_PATH=" + q(libraries.joined(separator: ":")))
        lines.append("exec " + q(wine.directory.appendingPathComponent("bin/\(tool)").path) + " \"$@\"")
        return lines.joined(separator: "\n") + "\n"
    }

    /// Whether `wine` is an adapter Sippy wrote for a GameHub Wine build.
    public static func isAdapter(_ wine: URL) -> Bool {
        let folder = wine.deletingLastPathComponent().deletingLastPathComponent()
        return folder.lastPathComponent.hasPrefix("gamehub-")
            && FileManager.default.fileExists(atPath: folder.appendingPathComponent(marker).path)
    }

    static func isSafeName(_ text: String) -> Bool {
        !text.isEmpty && text.count <= 80 && text.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil && !text.hasPrefix(".")
    }
    static func isSafeEnvironmentKey(_ key: String) -> Bool {
        key.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil
            && !["WINEPREFIX", "WINEDEBUG", "WINEDLLPATH", "PATH", "HOME"].contains(key) && !key.hasPrefix("DYLD_")
    }
    static func writeIfChanged(_ data: Data, to url: URL) throws {
        if (try? Data(contentsOf: url)) == data { return }
        try data.write(to: url, options: .atomic)
    }
}
