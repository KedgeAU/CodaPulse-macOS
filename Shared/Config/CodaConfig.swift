import Foundation

public enum CodaConstants {
    public static let fallbackGroupSuffix = "au.kedge.codapulse"
    public static let keychainService = "au.kedge.codapulse"
    public static let nowPlayingWidgetKind = "au.kedge.codapulse.nowplaying"
    public static let subsonicAPIVersion = "1.16.1"
    public static let subsonicClientName = "CodaPulse"
    public static let darwinCommandNotification = "au.kedge.codapulse.remoteCommand"

    /// Resolves `AppGroupID` from `Info.plist` (`$(TeamIdentifierPrefix)au.kedge.codapulse`) at runtime.
    public static let appGroupID: String = {
        if let raw = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !trimmed.contains("$(") {
                return trimmed
            }
        }
        return fallbackGroupSuffix
    }()

    /// True when `appGroupID` was expanded with an Apple Team ID prefix (e.g. `<TEAMID>.au.kedge.codapulse`).
    public static var hasResolvedTeamPrefix: Bool {
        appGroupID.hasSuffix(".\(fallbackGroupSuffix)") && appGroupID.count > fallbackGroupSuffix.count + 1
    }

    /// Shared Keychain access group matching `$(AppIdentifierPrefix)au.kedge.codapulse` when signed with a Team ID.
    public static var keychainAccessGroup: String? {
        hasResolvedTeamPrefix ? appGroupID : nil
    }

    /// Shared App Group container URL if the sandbox container is available.
    public static var appGroupContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }
}

public struct CodaServerConfig: Equatable, Sendable {
    public var serverURL: String
    public var username: String
    public var password: String
    public var sessionSyncURL: String
    public var deviceName: String
    public var deviceID: String
    public var sessionToken: String

    public init(
        serverURL: String = "",
        username: String = "",
        password: String = "",
        sessionSyncURL: String = "",
        deviceName: String = "Mac mini",
        deviceID: String = "",
        sessionToken: String = ""
    ) {
        self.serverURL = serverURL
        self.username = username
        self.password = password
        self.sessionSyncURL = sessionSyncURL
        self.deviceName = deviceName
        self.deviceID = deviceID
        self.sessionToken = sessionToken
    }

    public var normalizedBaseURL: URL? {
        Self.normalizeHTTPURL(serverURL)
    }

    public var normalizedSessionSyncURL: URL? {
        Self.normalizeHTTPURL(sessionSyncURL)
    }

    public var isConfigured: Bool {
        normalizedBaseURL != nil
            && !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !password.isEmpty
    }

    public var isSessionSyncEnabled: Bool {
        normalizedSessionSyncURL != nil
    }

    public var effectiveDeviceName: String {
        let trimmed = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Mac mini" : trimmed
    }

    private static func normalizeHTTPURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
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
}

public final class CodaSharedStore: @unchecked Sendable {
    public static let shared = CodaSharedStore()

    private enum Keys {
        static let serverURL = "coda.serverURL"
        static let username = "coda.username"
        static let sessionSyncURL = "coda.sessionSyncURL"
        static let deviceName = "coda.deviceName"
        static let deviceID = "coda.deviceID"
        static let playbackSnapshot = "coda.playbackSnapshot"
        static let pendingCommand = "coda.pendingCommand"
        static let themePreset = "coda.themePreset"
    }

    private enum KeychainKeys {
        static let password = "navidrome_password"
        static let sessionToken = "coda_session_sync_token"
    }

    private let defaults: UserDefaults
    private let keychain: KeychainStore

    public init(
        defaults: UserDefaults? = nil,
        keychain: KeychainStore = .shared
    ) {
        if let provided = defaults {
            self.defaults = provided
        } else if CodaConstants.appGroupContainerURL != nil,
                  let groupDefaults = UserDefaults(suiteName: CodaConstants.appGroupID) {
            self.defaults = groupDefaults
        } else {
            self.defaults = .standard
        }
        self.keychain = keychain
    }

    public var sharedContainerDirectory: URL {
        if let groupURL = CodaConstants.appGroupContainerURL {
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

    private var snapshotFileURL: URL {
        let dir = sharedContainerDirectory.appendingPathComponent("State", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("playback_snapshot.json")
    }

    private var themeFileURL: URL {
        let dir = sharedContainerDirectory.appendingPathComponent("State", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("theme_preset.txt")
    }

    public func coverArtFileURL(for coverArtID: String) -> URL {
        let safeName = coverArtID.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
        return coverCacheDirectory.appendingPathComponent("\(safeName).jpg")
    }

    private func ensureDeviceID() -> String {
        if let existing = defaults.string(forKey: Keys.deviceID), !existing.isEmpty {
            return existing
        }
        let generated = "mac-\(UUID().uuidString.prefix(8).lowercased())"
        defaults.set(generated, forKey: Keys.deviceID)
        return generated
    }

    // MARK: - Server & Session Config

    public func loadConfig() -> CodaServerConfig {
        let url = defaults.string(forKey: Keys.serverURL) ?? ""
        let user = defaults.string(forKey: Keys.username) ?? ""
        let pass = keychain.read(account: KeychainKeys.password) ?? ""
        let syncURL = defaults.string(forKey: Keys.sessionSyncURL) ?? ""
        let devName = defaults.string(forKey: Keys.deviceName) ?? "Mac mini"
        let devID = ensureDeviceID()
        let syncToken = keychain.read(account: KeychainKeys.sessionToken) ?? ""
        return CodaServerConfig(
            serverURL: url,
            username: user,
            password: pass,
            sessionSyncURL: syncURL,
            deviceName: devName,
            deviceID: devID,
            sessionToken: syncToken
        )
    }

    public func saveConfig(_ config: CodaServerConfig) throws {
        defaults.set(config.serverURL.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.serverURL)
        defaults.set(config.username.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.username)
        defaults.set(config.sessionSyncURL.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Keys.sessionSyncURL)
        defaults.set(config.effectiveDeviceName, forKey: Keys.deviceName)
        if !config.deviceID.isEmpty {
            defaults.set(config.deviceID, forKey: Keys.deviceID)
        } else {
            _ = ensureDeviceID()
        }

        if config.password.isEmpty {
            keychain.delete(account: KeychainKeys.password)
        } else {
            try keychain.save(config.password, account: KeychainKeys.password)
        }

        let trimmedToken = config.sessionToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedToken.isEmpty {
            keychain.delete(account: KeychainKeys.sessionToken)
        } else {
            try keychain.save(trimmedToken, account: KeychainKeys.sessionToken)
        }
    }

    // MARK: - Shared Theme Preset (Host App <-> WidgetKit)

    public func loadThemePreset() -> CodaThemePreset {
        if let raw = try? String(contentsOf: themeFileURL, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
           let parsed = CodaThemePreset(rawValue: raw) {
            return parsed
        }
        if let raw = defaults.string(forKey: Keys.themePreset),
           let parsed = CodaThemePreset(rawValue: raw) {
            return parsed
        }
        return .tokyoStorm
    }

    public func saveThemePreset(_ preset: CodaThemePreset) {
        defaults.set(preset.rawValue, forKey: Keys.themePreset)
        try? preset.rawValue.write(to: themeFileURL, atomically: true, encoding: .utf8)
    }

    // MARK: - Shared Playback Snapshot (Host App <-> WidgetKit)

    public func savePlaybackSnapshot(_ snapshot: PlaybackSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: Keys.playbackSnapshot)
        try? data.write(to: snapshotFileURL, options: .atomic)
    }

    public func loadPlaybackSnapshot() -> PlaybackSnapshot? {
        if let fileData = try? Data(contentsOf: snapshotFileURL),
           let decoded = try? JSONDecoder().decode(PlaybackSnapshot.self, from: fileData) {
            return decoded
        }
        guard let data = defaults.data(forKey: Keys.playbackSnapshot) else { return nil }
        return try? JSONDecoder().decode(PlaybackSnapshot.self, from: data)
    }

    // MARK: - Widget -> App Command Bridge

    public func enqueueRemoteCommand(_ command: WidgetPlaybackCommand) {
        let envelope = WidgetCommandEnvelope(command: command, timestamp: Date().timeIntervalSince1970)
        if let data = try? JSONEncoder().encode(envelope) {
            defaults.set(data, forKey: Keys.pendingCommand)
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
        guard Date().timeIntervalSince1970 - envelope.timestamp < 30 else { return nil }
        return envelope.command
    }
}
