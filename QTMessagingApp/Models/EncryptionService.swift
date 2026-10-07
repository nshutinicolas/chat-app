//
//  EncryptionService.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import CryptoKit
import Foundation
import Security

// Thanks to Claude for these methods

/// The two private keys of this account. They are generated on the device, stored in the
/// Keychain and never sent anywhere; only the public halves are uploaded.
struct Identity {
	let agreementKey: Curve25519.KeyAgreement.PrivateKey   // X25519: unwrap message keys
	let signingKey: Curve25519.Signing.PrivateKey          // Ed25519: sign messages
	
	var identityPublicKeyBase64: String {
		agreementKey.publicKey.rawRepresentation.base64EncodedString()
	}
	
	var signingPublicKeyBase64: String {
		signingKey.publicKey.rawRepresentation.base64EncodedString()
	}
	
	static func generate() -> Identity {
		Identity(agreementKey: .init(), signingKey: .init())
	}
}

enum IdentityStore {
	private static let account = "identity.v1"
	
	/// Layout: 32 bytes X25519 private key | 32 bytes Ed25519 private key
	static func load() -> Identity? {
		guard let data = Keychain.load(account: account), data.count == 64 else { return nil }
		guard let agreement = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data.prefix(32)),
			  let signing = try? Curve25519.Signing.PrivateKey(rawRepresentation: data.suffix(32))
		else { return nil }
		return Identity(agreementKey: agreement, signingKey: signing)
	}
	
	static func loadOrCreate() throws -> Identity {
		if let existing = load() { return existing }
		let identity = Identity.generate()
		let data = identity.agreementKey.rawRepresentation + identity.signingKey.rawRepresentation
		try Keychain.save(data, account: account)
		return identity
	}
	
	static func delete() {
		Keychain.delete(account: account)
	}
}

// MARK: - Errors

enum CryptoError: LocalizedError {
	case invalidKey
	case invalidSignature
	case missingKey
	case malformedEnvelope
	case senderKeysChanged(String)
	
	var errorDescription: String? {
		switch self {
		case .invalidKey: return "A public key is invalid."
		case .invalidSignature: return "The sender's signature is invalid."
		case .missingKey: return "This message wasn't encrypted for this device."
		case .malformedEnvelope: return "The message is malformed."
		case .senderKeysChanged(let name): return "\(name)'s security keys changed."
		}
	}
}

// MARK: - Protocol implementation (see PROTOCOL.md on the server)

enum CryptoService {
	static let version = 1
	
	// MARK: Shared byte layouts
	
	/// Exactly the bytes the sender signs and the server verifies.
	private static func signedBytes(
		chatID: UUID,
		senderID: UUID,
		replyTo: UUID?,
		ephemeralKey: String,
		ciphertext: String
	) -> Data {
		let text = [
			"chatapp-e2ee-v1",
			chatID.uuidString,
			senderID.uuidString,
			replyTo?.uuidString ?? "",
			ephemeralKey,
			ciphertext,
		].joined(separator: "\n")
		return Data(text.utf8)
	}
	
	private static func contentAAD(chatID: UUID, senderID: UUID) -> Data {
		Data("chatapp-v1|content|\(chatID.uuidString)|\(senderID.uuidString)".utf8)
	}
	
	private static func wrapInfo(chatID: UUID, senderID: UUID, recipientID: UUID) -> Data {
		Data("chatapp-v1|wrap|\(chatID.uuidString)|\(senderID.uuidString)|\(recipientID.uuidString)".utf8)
	}
	
	private static func wrapKey(
		shared: SharedSecret,
		ephemeralPublic: Data,
		chatID: UUID,
		senderID: UUID,
		recipientID: UUID
	) -> SymmetricKey {
		shared.hkdfDerivedSymmetricKey(
			using: SHA256.self,
			salt: ephemeralPublic,
			sharedInfo: wrapInfo(chatID: chatID, senderID: senderID, recipientID: recipientID),
			outputByteCount: 32
		)
	}
	
	// MARK: Encrypt
	
	/// Encrypts `payload` for every participant (including the sender) and signs the result.
	static func encrypt(
		_ payload: Codable,
		chatID: UUID,
		replyTo: UUID?,
		sender: User,
		recipients: [User],
		identity: Identity
	) throws -> NewMessage {
		let plaintext = try JSONEncoder().encode(payload)
		let contentKey = SymmetricKey(size: .bits256)
		let sealed = try ChaChaPoly.seal(
			plaintext,
			using: contentKey,
			authenticating: contentAAD(chatID: chatID, senderID: sender.id)
		)
		let ciphertext = sealed.combined.base64EncodedString()
		
		// 3. One-time key pair for this message.
		let ephemeral = Curve25519.KeyAgreement.PrivateKey()
		let ephemeralPublic = ephemeral.publicKey.rawRepresentation
		let ephemeralBase64 = ephemeralPublic.base64EncodedString()
		
		// 4. Wrap the content key for each recipient.
		let contentKeyBytes = contentKey.withUnsafeBytes { Data($0) }
		var wrappedKeys: [WrappedKeyDTO] = []
		for recipient in recipients {
			guard let keyData = Data(base64Encoded: recipient.identityKey),
				  let publicKey = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: keyData)
			else { throw CryptoError.invalidKey }
			
			let shared = try ephemeral.sharedSecretFromKeyAgreement(with: publicKey)
			let key = wrapKey(
				shared: shared,
				ephemeralPublic: ephemeralPublic,
				chatID: chatID,
				senderID: sender.id,
				recipientID: recipient.id
			)
			let wrapped = try ChaChaPoly.seal(contentKeyBytes, using: key).combined
			wrappedKeys.append(WrappedKeyDTO(recipientID: recipient.id, wrappedKey: wrapped.base64EncodedString()))
		}
		
		// 5. Sign.
		let signature = try identity.signingKey.signature(
			for: signedBytes(
				chatID: chatID,
				senderID: sender.id,
				replyTo: replyTo,
				ephemeralKey: ephemeralBase64,
				ciphertext: ciphertext
			)
		)
		
		return NewMessage(
			envelope: EnvelopeDTO(
				version: version,
				ephemeralKey: ephemeralBase64,
				ciphertext: ciphertext,
				signature: signature.base64EncodedString(),
				keys: wrappedKeys
			),
			replyTo: replyTo
		)
	}
	
	// MARK: Decrypt
	
	static func decrypt(
		_ message: MessageDTO,
		senderSigningKey: String,
		me: User,
		identity: Identity
	) throws -> MessagePayload {
		let envelope = message.envelope
		guard envelope.version == version else { throw CryptoError.malformedEnvelope }
		
		// 1. Verify the sender's signature first.
		guard let signatureData = Data(base64Encoded: envelope.signature),
			  let signingKeyData = Data(base64Encoded: senderSigningKey),
			  let signingPublicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: signingKeyData)
		else { throw CryptoError.invalidKey }
		
		let signed = signedBytes(
			chatID: message.chatID,
			senderID: message.sender.id,
			replyTo: message.replyTo,
			ephemeralKey: envelope.ephemeralKey,
			ciphertext: envelope.ciphertext
		)
		guard signingPublicKey.isValidSignature(signatureData, for: signed) else {
			throw CryptoError.invalidSignature
		}
		
		// 2. Unwrap the content key that was encrypted for us.
		guard let wrapped = envelope.keys.first(where: { $0.recipientID == me.id }),
			  let wrappedData = Data(base64Encoded: wrapped.wrappedKey)
		else { throw CryptoError.missingKey }
		
		guard let ephemeralData = Data(base64Encoded: envelope.ephemeralKey),
			  let ephemeralPublic = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: ephemeralData)
		else { throw CryptoError.malformedEnvelope }
		
		let shared = try identity.agreementKey.sharedSecretFromKeyAgreement(with: ephemeralPublic)
		let key = wrapKey(
			shared: shared,
			ephemeralPublic: ephemeralData,
			chatID: message.chatID,
			senderID: message.sender.id,
			recipientID: me.id
		)
		let contentKeyBytes = try ChaChaPoly.open(try ChaChaPoly.SealedBox(combined: wrappedData), using: key)
		let contentKey = SymmetricKey(data: contentKeyBytes)
		
		// 3. Decrypt the body.
		guard let ciphertextData = Data(base64Encoded: envelope.ciphertext) else {
			throw CryptoError.malformedEnvelope
		}
		let plaintext = try ChaChaPoly.open(
			try ChaChaPoly.SealedBox(combined: ciphertextData),
			using: contentKey,
			authenticating: contentAAD(chatID: message.chatID, senderID: message.sender.id)
		)
		return try JSONDecoder().decode(MessagePayload.self, from: plaintext)
	}
	
	/// Never throws: failures become an `.undecryptable` placeholder so the UI can show them.
	static func open(
		_ dto: MessageDTO,
		in chat: ChatDTO,
		me: User,
		identity: Identity
	) -> ChatMessage {
		let content: ChatMessage.Content
		do {
			let senderIsMe = dto.sender.id == me.id
			let known = chat.participants.first { $0.id == dto.sender.id } ?? dto.sender
			
			if !senderIsMe, TrustStore.status(of: known) == .changed {
				throw CryptoError.senderKeysChanged(known.username)
			}
			// For our own messages use our own key, not what the server says it is.
			let signingKey = senderIsMe ? identity.signingPublicKeyBase64 : known.signingKey
			content = .payload(try decrypt(dto, senderSigningKey: signingKey, me: me, identity: identity))
		} catch {
			return ChatMessage(
				id: dto.id,
				chatID: dto.chatID,
				sender: dto.sender,
				replyTo: dto.replyTo,
				createdAt: dto.createdAt,
				content: .undecryptable(error.localizedDescription)
			)
		}
		return ChatMessage(
			id: dto.id,
			chatID: dto.chatID,
			sender: dto.sender,
			replyTo: dto.replyTo,
			createdAt: dto.createdAt,
			content: content
		)
	}
}

// MARK: - Safety numbers

enum Fingerprint {
	/// SHA-256 over (identity key | signing key), raw bytes.
	static func data(identityKey: String, signingKey: String) -> Data {
		let identity = Data(base64Encoded: identityKey) ?? Data()
		let signing = Data(base64Encoded: signingKey) ?? Data()
		return Data(SHA256.hash(data: identity + signing))
	}
	
	/// Eight groups of five digits. Both people compute the same value from the same keys,
	/// so if the server swapped a key, the numbers won't match when compared.
	static func safetyNumber(_ a: Data, _ b: Data) -> [String] {
		let (first, second) = a.lexicographicallyPrecedes(b) ? (a, b) : (b, a)
		let digest = Array(SHA256.hash(data: first + second))
		return stride(from: 0, to: 32, by: 4).map { index in
			let value = digest[index..<index + 4].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
			return String(format: "%05d", value % 100_000)
		}
	}
}

// MARK: - Keychain

enum KeychainError: LocalizedError {
	case status(OSStatus)
	var errorDescription: String? {
		switch self {
		case .status(let code): return "Keychain error (\(code))"
		}
	}
}

/// Minimal generic-password Keychain wrapper. Items never leave this device
/// (no iCloud sync) and are available after the first unlock.
enum Keychain {
	private static let service = (Bundle.main.bundleIdentifier ?? "ChatClient") + ".e2ee"
	
	private static func baseQuery(account: String) -> [String: Any] {
		[
			kSecClass as String: kSecClassGenericPassword,
			kSecAttrService as String: service,
			kSecAttrAccount as String: account,
		]
	}
	
	static func save(_ data: Data, account: String) throws {
		SecItemDelete(baseQuery(account: account) as CFDictionary)
		
		var item = baseQuery(account: account)
		item[kSecValueData as String] = data
		item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
		
		let status = SecItemAdd(item as CFDictionary, nil)
		guard status == errSecSuccess else { throw KeychainError.status(status) }
	}
	
	static func load(account: String) -> Data? {
		var query = baseQuery(account: account)
		query[kSecReturnData as String] = true
		query[kSecMatchLimit as String] = kSecMatchLimitOne
		
		var result: AnyObject?
		guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
		return result as? Data
	}
	
	static func delete(account: String) {
		SecItemDelete(baseQuery(account: account) as CFDictionary)
	}
}

// MARK: - Trust store

struct PinnedKeys: Codable {
	var identityKey: String
	var signingKey: String
	var verified: Bool
}

enum TrustStatus {
	case new        // never seen this person's keys
	case trusted    // keys match what we pinned earlier
	case changed    // keys differ from the pinned ones: possible interception
}

/// Trust-on-first-use key pinning, stored in the Keychain.
enum TrustStore {
	private static let account = "pinned-keys.v1"
	
	private static func load() -> [String: PinnedKeys] {
		guard let data = Keychain.load(account: account),
			  let map = try? JSONDecoder().decode([String: PinnedKeys].self, from: data)
		else { return [:] }
		return map
	}
	
	private static func save(_ map: [String: PinnedKeys]) {
		if let data = try? JSONEncoder().encode(map) {
			try? Keychain.save(data, account: account)
		}
	}
	
	static func status(of user: User) -> TrustStatus {
		guard let pinned = load()[user.id.uuidString] else { return .new }
		let same = pinned.identityKey == user.identityKey && pinned.signingKey == user.signingKey
		return same ? .trusted : .changed
	}
	
	/// Remember (or deliberately replace) the keys we expect for this person.
	static func pin(_ user: User) {
		var map = load()
		map[user.id.uuidString] = PinnedKeys(
			identityKey: user.identityKey,
			signingKey: user.signingKey,
			verified: false
		)
		save(map)
	}
	
	static func isVerified(_ userID: UUID) -> Bool {
		load()[userID.uuidString]?.verified ?? false
	}
	
	static func setVerified(_ userID: UUID, _ verified: Bool) {
		var map = load()
		map[userID.uuidString]?.verified = verified
		save(map)
	}
	
	static func reset() {
		Keychain.delete(account: account)
	}
}

struct WrappedKeyDTO: Codable, Hashable {
	let recipientID: UUID
	let wrappedKey: String
}

/// The encrypted body of a message. Opaque to the server.
struct EnvelopeDTO: Codable, Hashable {
	let version: Int
	let ephemeralKey: String
	let ciphertext: String
	let signature: String
	let keys: [WrappedKeyDTO]
}

struct MessageDTO: Codable, Identifiable, Hashable {
	let id: UUID
	let chatID: UUID
	let sender: User
	let replyTo: UUID?
	let isRead: Bool
	let createdAt: Date?
	let envelope: EnvelopeDTO
}

struct ChatDTO: Codable, Identifiable, Hashable {
	let id: UUID
	let title: String?
	let participants: [User]
	/// Encrypted; decrypt it (see `CryptoService.open`) to show a preview.
	let latestMessage: MessageDTO?
	let unreadCount: Int
	let createdAt: Date?
}

/// Body of `POST /chats/messages/:id`
struct NewMessage: Codable {
	var envelope: EnvelopeDTO
	var replyTo: UUID?
}

// MARK: - Decrypted content (never leaves the device)

enum MessageType: String, Codable, Hashable {
	case text
	case document
}

struct Attachment: Codable, Hashable {
	var name: String
	var url: String
}

/// The plaintext that is JSON-encoded, encrypted and put into the envelope.
struct MessagePayload: Codable, Hashable {
	var type: MessageType
	var text: String?
	var documents: [Attachment]?
}

/// A message after decryption + signature verification (or a placeholder if that failed).
struct ChatMessage: Identifiable, Hashable {
	enum Content: Hashable {
		case payload(MessagePayload)
		case undecryptable(String)
	}
	
	let id: UUID
	let chatID: UUID
	let sender: User
	let replyTo: UUID?
	let createdAt: Date?
	let content: Content
	
	var text: String? {
		if case .payload(let payload) = content { return payload.text }
		return nil
	}
	
	var documents: [Attachment] {
		if case .payload(let payload) = content { return payload.documents ?? [] }
		return []
	}
	
	var failureReason: String? {
		if case .undecryptable(let reason) = content { return reason }
		return nil
	}
	
	var previewText: String {
		switch content {
		case .payload(let payload):
			if let text = payload.text, !text.isEmpty { return text }
			if let document = payload.documents?.first { return "📎 \(document.name)" }
			return "Message"
		case .undecryptable:
			return "🔒 Can't decrypt this message"
		}
	}
}

// MARK: - Display helpers

extension ChatDTO {
	func displayTitle(for me: User) -> String {
		if let title, !title.isEmpty { return title }
		let others = participants.filter { $0.id != me.id }.map(\.username)
		return others.isEmpty ? "Just you" : others.joined(separator: ", ")
	}
	
	func isGroup(for me: User) -> Bool {
		participants.filter { $0.id != me.id }.count > 1
	}
}

// MARK: - JSON

enum JSON {
	private static let withFraction: ISO8601DateFormatter = {
		let f = ISO8601DateFormatter()
		f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
		return f
	}()
	
	private static let plain: ISO8601DateFormatter = {
		let f = ISO8601DateFormatter()
		f.formatOptions = [.withInternetDateTime]
		return f
	}()
	
	/// Accepts ISO-8601 dates with or without fractional seconds.
	static let decoder: JSONDecoder = {
		let decoder = JSONDecoder()
		decoder.dateDecodingStrategy = .custom { decoder in
			let container = try decoder.singleValueContainer()
			let string = try container.decode(String.self)
			if let date = withFraction.date(from: string) ?? plain.date(from: string) {
				return date
			}
			throw DecodingError.dataCorruptedError(
				in: container,
				debugDescription: "Unrecognised date: \(string)"
			)
		}
		return decoder
	}()
	
	static let encoder = JSONEncoder()
}
