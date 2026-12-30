import Foundation
import Security

/// One device-only item keeps both halves of a refresh rotation together.
struct SpotifyCredentials: Codable {
    let access: String
    let refresh: String?
    let clientID: String

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "AurisMUSIC") + ".spotify",
         kSecAttrAccount as String: "oauth"]
    }

    static func load() -> Self? {
        // Older access tokens may have reached a third party. Require fresh consent.
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "lf_spotifyAccessToken")
        defaults.removeObject(forKey: "lf_spotifyRefreshToken")
        guard defaults.bool(forKey: "lf_spotifyKeychainEnabled") else {
            clear()
            return nil
        }
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    func save() throws {
        let fields: [String: Any] = [
            kSecValueData as String: try JSONEncoder().encode(self),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        var status = SecItemUpdate(Self.query as CFDictionary, fields as CFDictionary)
        if status == errSecItemNotFound {
            let newItem = Self.query.merging(fields) { _, updated in updated }
            status = SecItemAdd(newItem as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        UserDefaults.standard.set(true, forKey: "lf_spotifyKeychainEnabled")
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: "lf_spotifyKeychainEnabled")
        SecItemDelete(query as CFDictionary)
    }
}

final class SpotifyRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
