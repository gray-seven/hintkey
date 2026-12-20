import Foundation

/// The apps agents may use, and the log of what they did. Both are plain files that a person can read.
public struct AgentStore: Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public enum Outcome: String, Codable, Sendable { case done, declined, refused, failed }

        public var time: Date
        /// "cli" or "mcp".
        public var source: String
        public var action: String
        public var app: String
        public var outcome: Outcome
        /// Role and place of the element, or the number of characters. Never text: not what was typed, and no
        /// titles either, because a title can repeat what was typed a moment ago.
        public var detail: String?
    }

    private struct Settings: Codable {
        var allowedApps: [String] = []
    }

    public let folder: URL
    private static let maximumLogSize = 1_000_000

    public init(folder: URL) {
        self.folder = folder
    }

    public static func standard() -> AgentStore {
        let support =
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return AgentStore(folder: support.appendingPathComponent("Hintkey", isDirectory: true))
    }

    public var settingsFile: URL { folder.appendingPathComponent("agent.json") }
    public var logFile: URL { folder.appendingPathComponent("agent-log.jsonl") }

    // MARK: Allowed apps

    /// Bundle identifiers. An unreadable file allows nothing.
    public func allowedApps() -> [String] {
        guard let data = try? Data(contentsOf: settingsFile) else { return [] }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return (try? decoder.decode(Settings.self, from: data))?.allowedApps ?? []
    }

    /// Bundle identifiers ignore case.
    public func isAllowed(_ bundleID: String) -> Bool {
        allowedApps().contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    public func setAllowed(_ bundleID: String, _ isAllowed: Bool) throws {
        var apps = allowedApps().filter { $0.caseInsensitiveCompare(bundleID) != .orderedSame }
        if isAllowed { apps.append(bundleID) }
        try createFolder()
        try JSON.encoder(pretty: true).encode(Settings(allowedApps: apps.sorted()))
            .write(to: settingsFile, options: .atomic)
        try makePrivate(settingsFile)
    }

    // MARK: Log

    /// Called before an action. What cannot be logged is not done.
    public func prepareLog() throws {
        do {
            try createFolder()
            let size = try? FileManager.default.attributesOfItem(atPath: logFile.path)[.size] as? Int
            if let size, size > Self.maximumLogSize {
                let old = folder.appendingPathComponent("agent-log.1.jsonl")
                try? FileManager.default.removeItem(at: old)
                try FileManager.default.moveItem(at: logFile, to: old)
            }
            if !FileManager.default.fileExists(atPath: logFile.path) {
                try Data().write(to: logFile)
                try makePrivate(logFile)
            }
            try FileHandle(forWritingTo: logFile).close()
        } catch {
            throw AgentError(
                .failed, "Cannot write the log at \(logFile.path).", fix: "Make that file writable.")
        }
    }

    public func append(_ entry: Entry) throws {
        let line = try JSON.encoder().encode(entry) + Data("\n".utf8)
        // Several processes may log at once. With O_APPEND each line stays whole.
        let file = open(logFile.path, O_WRONLY | O_APPEND | O_CREAT, 0o600)
        guard file >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { close(file) }
        let written = line.withUnsafeBytes { write(file, $0.baseAddress, $0.count) }
        guard written == line.count else { throw CocoaError(.fileWriteUnknown) }
    }

    private func createFolder() throws {
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    private func makePrivate(_ file: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
