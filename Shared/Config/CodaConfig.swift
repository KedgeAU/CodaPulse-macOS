import Foundation

public enum CodaConstants {
    public static let appGroupID = "group.au.kedge.codapulse"
    public static let keychainService = "au.kedge.codapulse"
    public static let subsonicAPIVersion = "1.16.1"
    public static let subsonicClientName = "CodaPulse"
    public static let darwinCommandNotification = "au.kedge.codapulse.remoteCommand"
}

public struct CodaServerConfig: Equatable, Sendable {
    public var serverURL: String
    public var username: String
    public var password: String

    public init(serverURL: String = "", username: String = "", password: String = "") {
        self.serverURL = serverURL
        self.username = username
        self.password = password
    }

    public var normalizedBaseURL: URL? {
        let trimmed = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let cleaned = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        guard let url = URL(string: cleaned),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              url.host != nil else {
            return nil
        }
        return url
    }

    public var isConfigured: Bool {
        normalizedBaseURL != nil
            && !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !password.isEmpty
    }
}

public final class CodaSharedStore: @unchecked Sendable {
    public static let shared = CodaSharedStore()

    private enum Keys {
        static let serverURL = "coda.serverURL"
        static let username = "coda.username"
        static let playbackSnapshot = "coda.playbackSnapshot"
        static let pendingCommand = "coda.pendingCommand"
    }

    private enum KeychainKeys {
        static let password = "navidrome_password"
    }

    private let defaults: UserDefaults
    private let keychain: KeychainStore

    public init(
        defaults: UserDefaults? = UserDefaults(suiteName: CodaConstants.appGroupID),
        keychain: KeychainStore = .shared
    ) {
        self.defaults = defaults ?? .standard
        self.keychain = keychain
    }

    public var sharedContainerDirectory: URL {
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: CodaConstants.appGroupID) {
            return groupURL
        }
        let fallback = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return fallback.appendingPathComponent("CodaPulseShared", isDirectory: true)
    }

    public var coverCacheDirectory: URL {
        let dir = sharedContainerDirectory.appendingPathComponent("CoverArtCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public func coverArtFileURL(for coverArtID: String) -> URL {
        let safeName = coverArtID.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
        return coverCacheDirectory.appendingPathComponent("\(safeName).jpg")
    }

    // MARK: - Server Config

    public func loadConfig() -> CodaServerConfig {
        let url = defaults.string(forKey: Keys.serverURL) ?? ""
        let user = defaults.string(forKey: Keys.username) ?? ""
        let pass = keychain.read(account: KeychainKeys.password) ?? ""
        return CodaServerConfig(serverURL: url, username: user, password: pass)
    }

    public func saveConfig(_ config: CodaServerConfig) throws {
        defaults.set(config.serverURL.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.serverURL)
        defaults.set(config.username.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.username)
        defaults.synchronize()

        if config.password.isEmpty {
            keychain.delete(account: KeychainKeys.password)
        } else {
            try keychain.save(config.password, account: KeychainKeys.password)
        }
    }

    // MARK: - Shared Playback Snapshot (Host App <-> WidgetKit)

    public func savePlaybackSnapshot(_ snapshot: PlaybackSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: Keys.playbackSnapshot)
        defaults.synchronize()
    }

    public func loadPlaybackSnapshot() -> PlaybackSnapshot? {
        guard let data = defaults.data(forKey: Keys.playbackSnapshot) else { return nil }
        return try? JSONDecoder().decode(PlaybackSnapshot.self, from: data)
    }

    // MARK: - Widget -> App Command Bridge

    public func enqueueRemoteCommand(_ command: WidgetPlaybackCommand) {
        let envelope = WidgetCommandEnvelope(command: command, timestamp: Date().timeIntervalSince1970)
        if let data = try? JSONEncoder().encode(envelope) {
            defaults.set(data, forKey: Keys.pendingCommand)
            defaults.synchronize()
        }
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let name = CFNotificationName(CodaConstants.darwinCommandNotification as CFString)
        CFNotificationCenterPostNotification(center, name, nil, nil, true)
    }

    public func consumeRemoteCommand() -> WidgetPlaybackCommand? {
        guard let data = defaults.data(forKey: Keys.pendingCommand),
              let envelope = try? JSONDecoder().decode(WidgetCommandEnvelope.self, from: data) else {
            return nil
        }
        defaults.removeObject(forKey: Keys.pendingCommand)
        defaults.synchronize()
        // Ignore stale commands older than 30 seconds
        guard Date().timeIntervalSince1970 - envelope.timestamp < 30 else { return nil }
        return envelope.command
    }
}
