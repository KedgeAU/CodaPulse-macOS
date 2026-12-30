import Foundation
import Security

public enum KeychainError: LocalizedError {
    case unexpectedStatus(OSStatus)
    case encodingFailed

    public var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            if let message = SecCopyErrorMessageString(status, nil) as String? {
                return "Keychain error (\(status)): \(message)"
            }
            return "Keychain error (\(status))"
        case .encodingFailed:
            return "Failed to encode Keychain secret."
        }
    }
}

public final class KeychainStore: @unchecked Sendable {
    public static let shared = KeychainStore(
        service: CodaConstants.keychainService,
        accessGroup: CodaConstants.keychainAccessGroup
    )

    private let service: String
    private let accessGroup: String?

    public init(service: String, accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
    }

    private func baseQuery(account: String, includeAccessGroup: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if includeAccessGroup, let accessGroup, !accessGroup.isEmpty {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    public func read(account: String) -> String? {
        if let value = readInternal(account: account, includeAccessGroup: true) {
            return value
        }
        if accessGroup != nil {
            return readInternal(account: account, includeAccessGroup: false)
        }
        return nil
    }

    private func readInternal(account: String, includeAccessGroup: Bool) -> String? {
        var query = baseQuery(account: account, includeAccessGroup: includeAccessGroup)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let string = String(data: data, encoding: .utf8) else {
            return nil
        }
        return string
    }

    public func save(_ value: String, account: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.encodingFailed
        }

        do {
            try saveInternal(data: data, account: account, includeAccessGroup: true)
        } catch KeychainError.unexpectedStatus(errSecMissingEntitlement) where accessGroup != nil {
            try saveInternal(data: data, account: account, includeAccessGroup: false)
        }
    }

    private func saveInternal(data: Data, account: String, includeAccessGroup: Bool) throws {
        let query = baseQuery(account: account, includeAccessGroup: includeAccessGroup)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.unexpectedStatus(addStatus)
            }
            return
        }

        throw KeychainError.unexpectedStatus(updateStatus)
    }

    public func delete(account: String) {
        SecItemDelete(baseQuery(account: account, includeAccessGroup: true) as CFDictionary)
        if accessGroup != nil {
            SecItemDelete(baseQuery(account: account, includeAccessGroup: false) as CFDictionary)
        }
    }
}
