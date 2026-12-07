//
//  E2EE+Mapping.swift
//  QTMessagingApp
//
//  Bridges the encrypted wire format (`MessageDTO` / `ChatDTO`) and the
//  decrypted models the UI works with (`Message` / `Chat`).
//

import Foundation

extension Message {
	/// Builds a UI message from a decrypted (or undecryptable) `ChatMessage`.
	init(_ decrypted: ChatMessage, isRead: Bool = true) {
		let content: MessageContent
		switch decrypted.content {
		case .undecryptable(let reason):
			content = .undecryptable(reason)
		case .payload(let payload):
			switch payload.type {
			case .text:
				content = .text(payload.text ?? "")
			case .document:
				content = .docs((payload.documents ?? []).map(\.url))
			}
		}
		self.init(
			id: decrypted.id.uuidString,
			content: content,
			sender: decrypted.sender,
			date: decrypted.createdAt ?? .now,
			isRead: isRead,
			status: .sent
		)
	}

	/// Verifies the signature and decrypts a message that arrived from the server.
	static func decrypting(_ dto: MessageDTO, participants: [User], me: User, identity: Identity) -> Message {
		Message(CryptoService.open(dto, participants: participants, me: me, identity: identity), isRead: dto.isRead)
	}
}

extension Chat {
	/// Builds a chat, decrypting the latest message so the list can show a preview.
	init(_ dto: ChatDTO, me: User, identity: Identity) {
		self.init(
			id: dto.id.uuidString,
			latestMessage: dto.latestMessage.map {
				Message.decrypting($0, participants: dto.participants, me: me, identity: identity)
			},
			participants: dto.participants,
			unreadCount: dto.unreadCount
		)
	}
}

extension MessageContent {
	/// The plaintext JSON that gets encrypted into the envelope (see PROTOCOL.md).
	var payload: MessagePayload? {
		switch self {
		case .text(let text):
			MessagePayload(type: .text, text: text, documents: nil)
		case .docs(let urls):
			MessagePayload(
				type: .document,
				text: nil,
				documents: urls.map { Attachment(name: URL(string: $0)?.lastPathComponent ?? "photo", url: $0) }
			)
		case .undecryptable:
			nil
		}
	}
}

extension TrustStore {
	/// Trust-on-first-use: pins anyone we haven't seen before and reports the result
	/// for the other participant of a one-to-one chat.
	static func evaluate(_ participants: [User], me: User) -> TrustStatus {
		var worst: TrustStatus = .trusted
		for user in participants where user.id != me.id {
			switch status(of: user) {
			case .new:
				pin(user)
			case .changed:
				worst = .changed
			case .trusted:
				break
			}
		}
		return worst
	}
}
