//
//  MessageProtocol.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import Foundation

protocol MessageProtocol: Codable, Hashable, Equatable {
	var id: String { get }
	var content: MessageContent { get }
	var sender: User { get }
	var date: Date {get }
	var isRead: Bool { get }
	var status: MessageStatus { get }
	var replyTo: (any MessageProtocol)? { get }
}

enum MessageContent: Codable, Hashable {
	case text(String)
	case docs([String])
	/// The message could not be decrypted or its signature failed verification.
	case undecryptable(String)
	
	/// One-line summary used in the chat list.
	var preview: String {
		switch self {
		case .text(let text): text
		case .docs(let docs): docs.count == 1 ? "📷 Photo" : "📷 \(docs.count) photos"
		case .undecryptable: "🔒 Can't decrypt this message"
		}
	}
}

enum MessageStatus: Codable, Equatable, Hashable {
	case sending
	case sent
	case failed
}

struct Message: MessageProtocol {
	var id: String
	var content: MessageContent
	var sender: User
	var date: Date
	var isRead: Bool
	var status: MessageStatus
	var replyTo: (any MessageProtocol)?
	
	init(
		id: String,
		content: MessageContent,
		sender: User,
		date: Date,
		isRead: Bool,
		status: MessageStatus,
		replyTo: (any MessageProtocol)? = nil
	) {
		self.id = id
		self.content = content
		self.sender = sender
		self.date = date
		self.isRead = isRead
		self.replyTo = replyTo
		self.status = status
	}
	
	init(from decoder: any Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		self.id = try container.decode(String.self, forKey: .id)
		self.content = try container.decode(MessageContent.self, forKey: .content)
		self.sender = try container.decode(User.self, forKey: .sender)
		self.date = try container.decode(Date.self, forKey: .date)
		self.isRead = try container.decode(Bool.self, forKey: .isRead)
		// Will always be sent as the server already has access to it
		self.status = .sent
		// TODO: Implement as an enhancement
		self.replyTo = nil
	}
	
	private enum CodingKeys: String, CodingKey {
		case id, content, sender, date, isRead
	}
	
	func encode(to encoder: any Encoder) throws {
		var container = encoder.container(keyedBy: CodingKeys.self)
		try container.encode(id, forKey: .id)
		try container.encode(content, forKey: .content)
		try container.encode(sender, forKey: .sender)
		try container.encode(date, forKey: .date)
		try container.encode(isRead, forKey: .isRead)
	}
	func hash(into hasher: inout Hasher) {
		hasher.combine(id)
	}
	
	/// Compares everything the UI renders: SwiftUI uses this to decide whether a row
	/// needs redrawing, so comparing only `id` would hide status/read changes.
	static func == (lhs: Message, rhs: Message) -> Bool {
		lhs.id == rhs.id &&
		lhs.content == rhs.content &&
		lhs.status == rhs.status &&
		lhs.isRead == rhs.isRead &&
		lhs.date == rhs.date
	}
}

// MARK: - Mocks
extension Message {
	static let mocks = [
		Message(
			id: UUID().uuidString,
			content: .text("Hello"),
			sender: .user2,
			date: Date().removing(minutes: 20),
			isRead: true,
			status: .sent
		),
		Message(
			id: UUID().uuidString,
			content: .text("Hello"),
			sender: .user1,
			date: Date().removing(minutes: 19),
			isRead: true,
			status: .sent
		),
		Message(
			id: UUID().uuidString,
			content: .text("Hi"),
			sender: .user1,
			date: Date().removing(minutes: 18),
			isRead: true,
			status: .sent
		),
		Message(
			id: UUID().uuidString,
			content: .text("Are you fine?"),
			sender: .user2,
			date: Date().removing(minutes: 16),
			isRead: true,
			status: .sent
		),
		Message(
			id: UUID().uuidString,
			content: .text("Yes and I'm coding"),
			sender: .user1,
			date: Date().removing(minutes: 14),
			isRead: true,
			status: .sent
		),
		Message(
			id: UUID().uuidString,
			content: .text("Proof"),
			sender: .user2,
			date: Date().removing(minutes: 10),
			isRead: true,
			status: .sent
		),
		Message(
			id: UUID().uuidString,
			content: .docs([""]),
			sender: .user1,
			date: Date().removing(minutes: 3),
			isRead: true,
			status: .sent
		)
	]
}
