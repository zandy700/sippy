import Foundation

/// A game in a small Mac app of its own (`~/Applications/<Game>.app`), found by Spotlight and
/// Launchpad. Opening it opens a `sippy://play?…` link, and Sippy starts the game the way its Play
/// button does, with the same preparation.
public enum GameShortcut {
    public static let scheme = "sippy"
    static let marker = "SippyShortcut"

    public enum Target: Equatable, Sendable {
        case steam(bottle: UUID, appID: String)
        case epic(appName: String)
    }

    public static func url(for target: Target) -> URL {
        var parts = URLComponents()
        parts.scheme = scheme; parts.host = "play"
        switch target {
        case let .steam(bottle, appID):
            parts.queryItems = [.init(name: "store", value: "steam"), .init(name: "bottle", value: bottle.uuidString),
                                .init(name: "app", value: appID)]
        case let .epic(appName):
            parts.queryItems = [.init(name: "store", value: "epic"), .init(name: "app", value: appName)]
        }
        return parts.url!
    }

    /// The game a `sippy://play` link names, or nil for anything else. Values are checked strictly:
    /// a link can come from any program.
    public static func target(from url: URL) -> Target? {
        guard url.scheme?.lowercased() == scheme, url.host?.lowercased() == "play",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        var values: [String: String] = [:]
        for item in items { guard values[item.name] == nil, let value = item.value else { return nil }; values[item.name] = value }
        guard let app = values["app"], !app.isEmpty, app.count <= 128 else { return nil }
        switch values["store"] {
        case "steam":
            guard values.count == 3, app.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let bottle = values["bottle"].flatMap(UUID.init(uuidString:)) else { return nil }
            return .steam(bottle: bottle, appID: app)
        case "epic":
            guard values.count == 2, app.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }) else { return nil }
            return .epic(appName: app)
        default:
            return nil
        }
    }

    public enum Failure: LocalizedError {
        case taken(String), badName
        public var errorDescription: String? {
            switch self {
            case .taken(let name): return "Another app named “\(name)” is already in Applications."
            case .badName: return "This game’s name can’t be used as an app name."
            }
        }
    }

    /// A file name for the game's app: no slashes or colons, no leading dot.
    static func fileName(_ name: String) -> String? {
        var cleaned = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: " -")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        cleaned = String(cleaned.prefix(120))
        return cleaned.isEmpty ? nil : cleaned
    }

    public static func isShortcut(_ app: URL) -> Bool {
        guard let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")) else { return false }
        return info[marker] as? Bool == true
    }

    /// The shortcut's app in `folder`, if there is one for this target.
    public static func existing(for target: Target, name: String, in folder: URL) -> URL? {
        guard let file = fileName(name) else { return nil }
        let app = folder.appendingPathComponent("\(file).app", isDirectory: true)
        guard isShortcut(app), let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              info["SippyShortcutURL"] as? String == url(for: target).absoluteString else { return nil }
        return app
    }

    /// Writes (or replaces Sippy's own) `<name>.app` in `folder`. `icon` is an .icns file to use.
    @discardableResult
    public static func create(name: String, target: Target, icon: URL?, in folder: URL) throws -> URL {
        guard let file = fileName(name) else { throw Failure.badName }
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let app = folder.appendingPathComponent("\(file).app", isDirectory: true)
        if fm.fileExists(atPath: app.path) {
            guard isShortcut(app) else { throw Failure.taken(file) }
        }
        let staging = folder.appendingPathComponent(".\(file).app.sippy-new", isDirectory: true)
        try? fm.removeItem(at: staging)
        let contents = staging.appendingPathComponent("Contents", isDirectory: true)
        try fm.createDirectory(at: contents.appendingPathComponent("MacOS"), withIntermediateDirectories: true)
        try fm.createDirectory(at: contents.appendingPathComponent("Resources"), withIntermediateDirectories: true)
        let link = url(for: target).absoluteString
        let digest = link.unicodeScalars.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1.value)) &* 1099511628211 }
        var info: [String: Any] = [
            "CFBundleExecutable": "launch",
            "CFBundleIdentifier": "org.sippy.shortcut.\(String(digest, radix: 16))",
            "CFBundleName": file,
            "CFBundleDisplayName": name,
            "CFBundlePackageType": "APPL",
            "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
            "LSUIElement": true,
            marker: true,
            "SippyShortcutURL": link,
        ]
        if let icon {
            try fm.copyItem(at: icon, to: contents.appendingPathComponent("Resources/icon.icns"))
            info["CFBundleIconFile"] = "icon"
        }
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: contents.appendingPathComponent("Info.plist"))
        let script = contents.appendingPathComponent("MacOS/launch")
        try Data("#!/bin/sh\n# Opens this game in Sippy.\nexec /usr/bin/open \(RuntimeInstaller.shellQuoted(link))\n".utf8).write(to: script)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        if fm.fileExists(atPath: app.path) { _ = try fm.replaceItemAt(app, withItemAt: staging) }
        else { try fm.moveItem(at: staging, to: app) }
        return app
    }

    /// An .icns made from a PNG or JPEG with macOS's sips, at 512 × 512. Nil if sips can't.
    public static func makeIcon(from image: URL, into folder: URL) -> URL? {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let square = folder.appendingPathComponent("icon.png"), icns = folder.appendingPathComponent("icon.icns")
        try? fm.removeItem(at: square); try? fm.removeItem(at: icns)
        func sips(_ arguments: [String]) -> Bool {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
            task.arguments = arguments
            task.standardOutput = FileHandle.nullDevice; task.standardError = FileHandle.nullDevice
            guard (try? task.run()) != nil else { return false }
            task.waitUntilExit()
            return task.terminationStatus == 0
        }
        guard sips(["-s", "format", "png", "-z", "512", "512", image.path, "--out", square.path]),
              sips(["-s", "format", "icns", square.path, "--out", icns.path]),
              fm.fileExists(atPath: icns.path) else { return nil }
        return icns
    }
}
