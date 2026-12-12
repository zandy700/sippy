import Foundation

public enum InstallerFile {
    public static func matchesWindowsFormat(_ file: URL, filename: String) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let header = try handle.read(upToCount: 8) ?? Data()
        switch URL(fileURLWithPath: filename).pathExtension.lowercased() {
        case "exe": return header.starts(with: [0x4D, 0x5A])
        case "msi": return header == Data([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1])
        default: return false
        }
    }

    /// Accept only an existing local file. This never interprets a shell command.
    public static func resolve(_ text: String) -> URL? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let url: URL
        if value.hasPrefix("file://") {
            guard let parsed = URL(string: value), parsed.isFileURL,
                  parsed.host == nil || parsed.host == "" || parsed.host == "localhost" else { return nil }
            url = parsed
        } else {
            guard value.hasPrefix("/") || value.hasPrefix("~/") else { return nil }
            url = URL(fileURLWithPath: (value as NSString).expandingTildeInPath)
        }
        var directory: ObjCBool = false
        guard ["exe", "msi"].contains(url.pathExtension.lowercased()),
              FileManager.default.fileExists(atPath: url.path, isDirectory: &directory), !directory.boolValue else { return nil }
        return url.standardizedFileURL
    }
}
