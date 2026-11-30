import Foundation
import Security

public protocol TokenStoring: Sendable {
    func read(providerId: MusicProviderID) async -> String?
    func write(providerId: MusicProviderID, token: String) async throws
    func remove(providerId: MusicProviderID) async
}

/// Безопасное хранилище токенов в Apple Keychain (работает на macOS и iOS, включая SideStore).
public actor KeychainTokenStore: TokenStoring {
    private let service: String
    private var cache: [MusicProviderID: String] = [:]

    public init(service: String = "com.quad.player.tokens") {
        self.service = service
    }

    public func read(providerId: MusicProviderID) -> String? {
        if let cached = cache[providerId] {
            return cached
        }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: providerId.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let token = String(data: data, encoding: .utf8) else {
            return nil
        }
        cache[providerId] = token
        return token
    }

    public func write(providerId: MusicProviderID, token: String) throws {
        guard let data = token.data(using: .utf8) else { return }
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: providerId.rawValue
        ]
        SecItemDelete(baseQuery as CFDictionary)

        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw QuadError.invalidResponse("Не удалось сохранить токен в Keychain (\(status))")
        }
        cache[providerId] = token
    }

    public func remove(providerId: MusicProviderID) {
        cache.removeValue(forKey: providerId)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: providerId.rawValue
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// Удобное хранилище в памяти для тестов и превью.
public actor InMemoryTokenStore: TokenStoring {
    private var storage: [MusicProviderID: String] = [:]

    public init(initial: [MusicProviderID: String] = [:]) {
        self.storage = initial
    }

    public func read(providerId: MusicProviderID) -> String? {
        storage[providerId]
    }

    public func write(providerId: MusicProviderID, token: String) {
        storage[providerId] = token
    }

    public func remove(providerId: MusicProviderID) {
        storage.removeValue(forKey: providerId)
    }
}
