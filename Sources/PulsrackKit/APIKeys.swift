import Foundation
import Security

/// A place for secrets.
public protocol SecretVault: Sendable {
    func read(_ account: String) -> String?
    /// An empty value removes the entry. Returns false if the change did not stick.
    func write(_ value: String, account: String) -> Bool
}

/// The login keychain.
public struct KeychainVault: SecretVault {
    let service: String

    public init(service: String) { self.service = service }

    private func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    public func read(_ account: String) -> String? {
        var request = query(account)
        request[kSecReturnData] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func write(_ value: String, account: String) -> Bool {
        if value.isEmpty {
            let status = SecItemDelete(query(account) as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let data: [CFString: Any] = [kSecValueData: Data(value.utf8)]
        let status = SecItemUpdate(query(account) as CFDictionary, data as CFDictionary)
        if status != errSecItemNotFound { return status == errSecSuccess }
        return SecItemAdd(query(account).merging(data) { $1 } as CFDictionary, nil) == errSecSuccess
    }
}

/// For tests and snapshots: forgets everything when the app quits.
public final class MemoryVault: SecretVault, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]

    public init() {}

    public func read(_ account: String) -> String? { lock.withLock { values[account] } }

    public func write(_ value: String, account: String) -> Bool {
        lock.withLock { values[account] = value.isEmpty ? nil : value }
        return true
    }
}

/// The API keys of the AI providers.
public struct APIKeys: Sendable {
    /// Where earlier versions kept them, readable by anyone who can read the settings.
    public static let prefix = "ai.key."
    let vault: any SecretVault

    public init(vault: any SecretVault) { self.vault = vault }

    public func save(_ key: String, for provider: String) -> Bool { vault.write(key, account: provider) }

    /// The saved key. One still lying in `defaults` moves into the vault first and is removed there
    /// only once the vault has it.
    public func key(for provider: String, movingFrom defaults: UserDefaults) -> String? {
        let old = Self.prefix + provider
        guard let plain = defaults.string(forKey: old) else { return vault.read(provider) }
        if let saved = vault.read(provider) {
            defaults.removeObject(forKey: old)
            return saved
        }
        if plain.isEmpty || vault.write(plain, account: provider) { defaults.removeObject(forKey: old) }
        return plain.isEmpty ? nil : plain
    }

    /// True unless a non-empty API key would be sent over unencrypted `http://` to a non-loopback host.
    public static func allowsTransport(to url: URL, hasAPIKey: Bool) -> Bool {
        let scheme = url.scheme?.lowercased() ?? ""
        guard hasAPIKey else { return scheme == "https" || scheme == "http" }
        if scheme == "https" { return true }
        guard scheme == "http" else { return false }
        let host = url.host()?.lowercased() ?? ""
        return ["127.0.0.1", "localhost", "::1", "[::1]"].contains(host)
    }
}
