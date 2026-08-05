import Foundation
import CryptoKit
import Security

private struct EncryptedEnvelope: Codable {
    let iv: String
    let data: String
    let tag: String
}

private struct PublicKeyResp: Codable {
    let spkiDer: String
    let pkcs1Der: String
}

enum SecurityCryptoError: Error { case keyImportFailed, encryptionFailed, decryptionFailed, handshakeFailed }

// One RSA/AES-GCM handshake per app launch, matching the backend's per-process ephemeral
// keypair. A static/embedded key would be extractable from the app binary and add no real
// security beyond TLS — this negotiates a fresh session key instead, the same pattern TLS
// itself uses, layered again above it as defense-in-depth for JSON request/response bodies.
actor SecurityCrypto {
    static let shared = SecurityCrypto()

    private var aesKey: SymmetricKey?
    private var sessionId: String?
    private var handshakeTask: Task<Void, Error>?

    /// Ensures a session exists, performing the handshake at most once (concurrent callers
    /// await the same in-flight attempt). Returns the active session id.
    func ensureSession() async throws -> String {
        if let sessionId, aesKey != nil { return sessionId }
        if let handshakeTask {
            try await handshakeTask.value
        } else {
            let task = Task { try await self.performHandshake() }
            handshakeTask = task
            defer { handshakeTask = nil }
            try await task.value
        }
        guard let sessionId else { throw SecurityCryptoError.handshakeFailed }
        return sessionId
    }

    /// Encrypts a JSON body for the wire. Returns nil (send the plaintext body as-is) if no
    /// session could be established — the backend treats sessionless requests as plaintext,
    /// so this degrades gracefully rather than breaking the app on a handshake hiccup.
    func encryptBody(_ plain: Data) async -> (envelope: Data, sessionId: String)? {
        guard let sid = try? await ensureSession(), let key = aesKey else { return nil }
        guard let sealed = try? AES.GCM.seal(plain, using: key) else { return nil }
        let envelope = EncryptedEnvelope(
            iv: Data(sealed.nonce).base64EncodedString(),
            data: sealed.ciphertext.base64EncodedString(),
            tag: sealed.tag.base64EncodedString()
        )
        guard let envelopeData = try? JSONEncoder().encode(envelope) else { return nil }
        return (envelopeData, sid)
    }

    /// Best-effort session id for requests with no body (GETs) that still want the header.
    func activeSessionIdIfEstablished() async -> String? {
        try? await ensureSession()
    }

    /// Decrypts a response body if it looks like our envelope; otherwise returns it unchanged
    /// (a request made before a session existed gets a plaintext response, by design).
    func decryptBody(_ data: Data) -> Data {
        guard let key = aesKey,
              let envelope = try? JSONDecoder().decode(EncryptedEnvelope.self, from: data),
              let decrypted = try? decryptRaw(envelope, key: key)
        else { return data }
        return decrypted
    }

    private func performHandshake() async throws {
        guard let pkUrl = URL(string: AppConfig.apiBase + "api/security/public-key") else {
            throw SecurityCryptoError.handshakeFailed
        }
        let (pkData, _) = try await URLSession.shared.data(from: pkUrl)
        let pk = try JSONDecoder().decode(PublicKeyResp.self, from: pkData)
        guard let pkcs1 = Data(base64Encoded: pk.pkcs1Der) else { throw SecurityCryptoError.keyImportFailed }

        let attrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
        ]
        var cfError: Unmanaged<CFError>?
        guard let publicKey = SecKeyCreateWithData(pkcs1 as CFData, attrs as CFDictionary, &cfError) else {
            throw SecurityCryptoError.keyImportFailed
        }

        let newAesKey = SymmetricKey(size: .bits256)
        let rawAesKey = newAesKey.withUnsafeBytes { Data($0) }

        guard let encryptedKeyData = SecKeyCreateEncryptedData(
            publicKey, .rsaEncryptionOAEPSHA256, rawAesKey as CFData, &cfError
        ) as Data? else {
            throw SecurityCryptoError.encryptionFailed
        }

        let newSessionId = UUID().uuidString
        guard let hsUrl = URL(string: AppConfig.apiBase + "api/security/handshake") else {
            throw SecurityCryptoError.handshakeFailed
        }
        var req = URLRequest(url: hsUrl)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(newSessionId, forHTTPHeaderField: "X-Session-Id")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "sessionId": newSessionId,
            "encryptedKey": encryptedKeyData.base64EncodedString(),
        ])

        let (respData, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SecurityCryptoError.handshakeFailed
        }
        // Confirms the round-trip actually works before committing to this session/key.
        let envelope = try JSONDecoder().decode(EncryptedEnvelope.self, from: respData)
        _ = try decryptRaw(envelope, key: newAesKey)

        aesKey = newAesKey
        sessionId = newSessionId
    }

    private func decryptRaw(_ envelope: EncryptedEnvelope, key: SymmetricKey) throws -> Data {
        guard let ivData = Data(base64Encoded: envelope.iv),
              let cipherData = Data(base64Encoded: envelope.data),
              let tagData = Data(base64Encoded: envelope.tag)
        else { throw SecurityCryptoError.decryptionFailed }
        let nonce = try AES.GCM.Nonce(data: ivData)
        let sealedBox = try AES.GCM.SealedBox(nonce: nonce, ciphertext: cipherData, tag: tagData)
        return try AES.GCM.open(sealedBox, using: key)
    }
}
