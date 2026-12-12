import Foundation

public enum BottleError: LocalizedError {
    case invalidName, duplicateName, invalidRuntime, uninitialized, invalidExecutable, busy
    public var errorDescription: String? {
        switch self {
        case .invalidName: return "Use 1–60 letters, numbers, spaces, hyphens, or underscores for the bottle name."
        case .duplicateName: return "A bottle with this name already exists. Choose a different name."
        case .invalidRuntime: return "Choose a Wine executable or Wine app with an executable runtime."
        case .uninitialized: return "This bottle is not ready. Retry its initialization first."
        case .invalidExecutable: return "Choose an existing Windows .exe or .msi file."
        case .busy: return "Another operation is using this bottle. Wait for it to finish."
        }
    }
}

public struct Bottle: Codable, Identifiable, Hashable, Sendable {
    public enum State: String, Codable, Sendable { case creating, ready, failed }
    public let id: UUID
    public var name: String
    public var appID: String?
    public var state: State
    public var runtimePath: String
    public let createdAt: Date
    public var lastExecutable: String?
    public var lastArguments: [String]?
    public var lastError: String?
}

public final class BottleStore {
    public let root: URL
    private let fm = FileManager.default
    public init(root: URL) { self.root = root.standardizedFileURL }
    public var bottlesRoot: URL { root.appendingPathComponent("Bottles", isDirectory: true) }
    public var logsRoot: URL { root.appendingPathComponent("Logs", isDirectory: true) }
    public func directory(_ id: UUID) -> URL { bottlesRoot.appendingPathComponent(id.uuidString, isDirectory: true) }
    public func prefix(_ id: UUID) -> URL { directory(id).appendingPathComponent("prefix", isDirectory: true) }

    public func prepare() throws {
        try fm.createDirectory(at: bottlesRoot, withIntermediateDirectories: true)
        try fm.createDirectory(at: logsRoot, withIntermediateDirectories: true)
    }
    public static func validateName(_ name: String) throws -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...60).contains(name.count), name.range(of: "^[\\p{L}\\p{N} _-]+$", options: .regularExpression) != nil else {
            throw BottleError.invalidName
        }
        return name
    }
    public func load() throws -> [Bottle] {
        guard fm.fileExists(atPath: bottlesRoot.path) else { return [] }
        return try fm.contentsOfDirectory(at: bottlesRoot, includingPropertiesForKeys: nil)
            .filter { UUID(uuidString: $0.lastPathComponent) != nil }
            .map { try JSONDecoder().decode(Bottle.self, from: Data(contentsOf: $0.appendingPathComponent("bottle.json"))) }
            .sorted { $0.createdAt > $1.createdAt }
    }
    public func create(name: String, appID: String?, runtime: URL) throws -> Bottle {
        try prepare()
        let valid = try Self.validateName(name)
        guard !((try load()).contains { $0.name.compare(valid, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else {
            throw BottleError.duplicateName
        }
        let bottle = Bottle(id: UUID(), name: valid, appID: appID, state: .creating, runtimePath: runtime.path, createdAt: Date())
        try fm.createDirectory(at: directory(bottle.id), withIntermediateDirectories: false)
        try save(bottle)
        return bottle
    }
    public func save(_ bottle: Bottle) throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(bottle).write(to: directory(bottle.id).appendingPathComponent("bottle.json"), options: .atomic)
    }
    public func logURL(for id: UUID) -> URL { logsRoot.appendingPathComponent("\(id.uuidString)-\(UUID().uuidString).log") }
}
