import Foundation

extension WineRuntime {
    /// The Wine build behind this executable (the folder holding `bin/wine` and `share/wine`).
    /// Sippy's adapters are small `sh` scripts ending in `exec '<path>' "$@"`; those are followed
    /// (a few levels at most) to the real build.
    public var installRoot: URL? { Self.installRoot(following: executable) }

    /// Fonts that ship with the Wine build (`share/wine/fonts`), if it has any.
    public var fontsDirectory: URL? {
        guard let root = installRoot else { return nil }
        let fonts = root.appendingPathComponent("share/wine/fonts", isDirectory: true)
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: fonts.path, isDirectory: &isDirectory) && isDirectory.boolValue ? fonts : nil
    }

    static func installRoot(following start: URL) -> URL? {
        let fm = FileManager.default
        var current = start.resolvingSymlinksInPath()
        for _ in 0..<5 {
            let bin = current.deletingLastPathComponent()
            if bin.lastPathComponent == "bin" {
                let root = bin.deletingLastPathComponent()
                if fm.fileExists(atPath: root.appendingPathComponent("share/wine").path) { return root }
            }
            guard let next = execTarget(ofScript: current) else { return nil }
            current = next.resolvingSymlinksInPath()
        }
        return nil
    }

    /// The program a `#!/bin/sh` adapter hands over to on its last `exec` line, if it names one directly.
    static func execTarget(ofScript url: URL) -> URL? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? Int, size < 64 * 1024,
              let text = try? String(contentsOf: url, encoding: .utf8), text.hasPrefix("#!") else { return nil }
        guard let line = text.split(separator: "\n").last(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("exec ") }) else { return nil }
        let rest = line.trimmingCharacters(in: .whitespaces).dropFirst("exec ".count).drop { $0 == " " }
        guard let word = firstShellWord(rest), word.hasPrefix("/") else { return nil }
        return URL(fileURLWithPath: word)
    }

    /// The first word of a shell command, unquoting '…' (with the '\'' idiom) and "…" without `$`.
    static func firstShellWord(_ text: Substring) -> String? {
        var word = "", index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if character == " " || character == "\t" { break }
            if character == "'" {
                guard let close = text[text.index(after: index)...].firstIndex(of: "'") else { return nil }
                word += text[text.index(after: index)..<close]; index = text.index(after: close)
            } else if character == "\"" {
                guard let close = text[text.index(after: index)...].firstIndex(of: "\"") else { return nil }
                let inner = text[text.index(after: index)..<close]
                if inner.contains("$") || inner.contains("\\") { return nil }
                word += inner; index = text.index(after: close)
            } else if character == "\\" {
                let next = text.index(after: index)
                guard next < text.endIndex else { return nil }
                word.append(text[next]); index = text.index(after: next)
            } else if character == "$" {
                return nil
            } else {
                word.append(character); index = text.index(after: index)
            }
        }
        return word.isEmpty ? nil : word
    }
}

/// Windows programs that draw text with DirectWrite, such as the Chromium browsers inside game
/// launchers, need fonts in `C:\windows\Fonts`. A bare `wineboot` leaves that folder empty, so Sippy
/// copies in the free fonts that ship with the bottle's Wine (Proton-based builds name them after the
/// Windows fonts they stand in for). Without them Rockstar's sign-in browser crashes on start.
public enum BottleFonts {
    /// Copies the files from `source` that the bottle doesn't have yet. Returns how many were copied.
    @discardableResult
    public static func install(from source: URL, into prefix: URL) throws -> Int {
        let fm = FileManager.default
        let fonts = prefix.appendingPathComponent("drive_c/windows/Fonts", isDirectory: true)
        try fm.createDirectory(at: fonts, withIntermediateDirectories: true)
        let existing = Set(((try? fm.contentsOfDirectory(atPath: fonts.path)) ?? []).map { $0.lowercased() })
        let wanted = ["ttf", "ttc", "otf", "fon"]
        var copied = 0
        for file in try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: [.isRegularFileKey])
        where wanted.contains(file.pathExtension.lowercased()) && !existing.contains(file.lastPathComponent.lowercased()) {
            guard (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            try fm.copyItem(at: file, to: fonts.appendingPathComponent(file.lastPathComponent))
            copied += 1
        }
        return copied
    }
}
