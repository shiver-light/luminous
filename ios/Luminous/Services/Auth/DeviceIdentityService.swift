import CryptoKit
import Foundation

struct StoredAuthSession: Codable, Sendable, Equatable {
    let userId: String
    let deviceId: String
    var accessToken: String
    var refreshToken: String
    var expiresAt: String
}

final class DeviceIdentityService: @unchecked Sendable {
    private enum Keys {
        static let privateKey = "device_p256_private_key"
        static let session = "auth_session_json"
    }

    private let store: IdentityCredentialStore

    init(store: IdentityCredentialStore = KeychainStore()) {
        self.store = store
    }

    func loadOrCreatePrivateKey() throws -> P256.Signing.PrivateKey {
        if let raw = store.loadData(forKey: Keys.privateKey),
           let existing = try? P256.Signing.PrivateKey(rawRepresentation: raw) {
            return existing
        }
        let created = P256.Signing.PrivateKey()
        try store.saveData(created.rawRepresentation, forKey: Keys.privateKey)
        return created
    }

    func publicKeySPKIBase64() throws -> String {
        let key = try loadOrCreatePrivateKey()
        return key.publicKey.derRepresentation.base64EncodedString()
    }

    func signNonce(_ nonce: String) throws -> String {
        let key = try loadOrCreatePrivateKey()
        let signature = try key.signature(for: Data(nonce.utf8))
        return signature.derRepresentation.base64EncodedString()
    }

    func saveSession(_ session: StoredAuthSession) throws {
        let data = try JSONEncoder().encode(session)
        try store.saveData(data, forKey: Keys.session)
    }

    func loadSession() -> StoredAuthSession? {
        guard let data = store.loadData(forKey: Keys.session) else {
            return nil
        }
        return try? JSONDecoder().decode(StoredAuthSession.self, from: data)
    }

    func clearSession() {
        store.delete(forKey: Keys.session)
    }
}
