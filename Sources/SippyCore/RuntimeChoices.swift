import Foundation

/// The Wine builds Sippy knows about, for choosing a bottle's Wine.
public enum WineRuntimeChoices {
    /// `seeds` are Wine paths already in use (the default, each bottle's). For a Sikarugir adapter at
    /// `<runtime>/launch*/wine`, every sibling `launch*/wine` adapter is offered too (for example a
    /// D3DMetal or DXMT variant). `runtimeRoots` are folders holding runtimes, such as `<dataRoot>/runtime`.
    public static func known(seeds: [URL], runtimeRoots: [URL] = []) -> [URL] {
        let fm = FileManager.default
        var candidates = seeds
        var runtimeDirectories: [URL] = []
        for root in runtimeRoots {
            runtimeDirectories += (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        }
        for seed in seeds where seed.deletingLastPathComponent().lastPathComponent.hasPrefix("launch") {
            runtimeDirectories.append(seed.deletingLastPathComponent().deletingLastPathComponent())
        }
        for directory in runtimeDirectories {
            let adapters = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            candidates += adapters.filter { $0.lastPathComponent.hasPrefix("launch") }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
                .map { $0.appendingPathComponent("wine") }
        }
        var seen = Set<String>()
        return candidates.compactMap { url in
            guard let runtime = try? WineRuntime(selection: url) else { return nil }
            return seen.insert(runtime.executable.path).inserted ? runtime.executable : nil
        }
    }

    /// A short name: "sikarugir-10.0_8 (avx-d3dmetal)" for an adapter, "Wine Devel" for a Wine app.
    public static func displayName(for wine: URL) -> String {
        let components = wine.standardizedFileURL.pathComponents
        if let app = components.last(where: { $0.hasSuffix(".app") }) { return String(app.dropLast(4)) }
        let parent = wine.deletingLastPathComponent()
        if parent.lastPathComponent.hasPrefix("launch") {
            let runtime = parent.deletingLastPathComponent().lastPathComponent
            let variant = parent.lastPathComponent.dropFirst("launch".count).drop { $0 == "-" || $0 == "_" }
            return variant.isEmpty ? runtime : "\(runtime) (\(variant))"
        }
        if parent.lastPathComponent == "bin" { return parent.deletingLastPathComponent().lastPathComponent }
        return parent.lastPathComponent
    }
}

extension BottleStore {
    /// Switches a bottle to another Wine. Refused while something runs in the bottle.
    @discardableResult
    public func setRuntime(_ selection: URL, for id: UUID) throws -> Bottle {
        let runtime = try WineRuntime(selection: selection)
        guard var bottle = try load().first(where: { $0.id == id }) else { throw BottleError.uninitialized }
        if try WineRunner.isOperationLocked(directory(id).appendingPathComponent("operation.lock")) { throw BottleError.busy }
        if GameHubComponents.isAdapter(runtime.executable) { _ = try? ProtonUserProfile.link(prefix: prefix(id)) }
        bottle.runtimePath = runtime.executable.path
        try save(bottle)
        return bottle
    }
}

extension WineRunner {
    /// Stops every Windows program in the prefix (`wineserver -k`) and waits for that to finish.
    public static func stopAll(runtime: WineRuntime, prefix: URL) async {
        let server = runtime.executable.deletingLastPathComponent().appendingPathComponent("wineserver")
        guard FileManager.default.isExecutableFile(atPath: server.path) else { return }
        let task = Process()
        task.executableURL = server
        task.arguments = ["-k"]
        task.environment = runtime.invocation(prefix: prefix, arguments: []).environment
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            task.terminationHandler = { _ in continuation.resume() }
            do { try task.run() } catch { task.terminationHandler = nil; continuation.resume() }
        }
    }

    /// Waits until every Windows program in the prefix has exited (`wineserver -w`). Games started
    /// through a launcher often leave the first program early; this keeps "Running" accurate.
    public static func waitUntilIdle(runtime: WineRuntime, prefix: URL) async {
        let server = runtime.executable.deletingLastPathComponent().appendingPathComponent("wineserver")
        guard FileManager.default.isExecutableFile(atPath: server.path) else { return }
        let task = Process()
        task.executableURL = server
        task.arguments = ["-w"]
        task.environment = runtime.invocation(prefix: prefix, arguments: []).environment
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            task.terminationHandler = { _ in continuation.resume() }
            do { try task.run() } catch { task.terminationHandler = nil; continuation.resume() }
        }
    }
}
