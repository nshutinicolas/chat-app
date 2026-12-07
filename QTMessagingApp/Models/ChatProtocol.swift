//
//  ChatProtocol.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import Foundation

protocol ChatProtocol: Codable, Hashable {
	var id: String { get }
	// Making it optional for the initial message only
	var latestMessage: (any MessageProtocol)? { get }
	var participants: [User] { get }
	var unreadCount: Int { get }
}

extension ChatProtocol {
	func otherUser(not currentUser: User) -> User? {
		participants.first { $0.id != currentUser.id && $0.username != currentUser.username }
	}
}

struct Chat: ChatProtocol {
	var id: String
	var latestMessage: (any MessageProtocol)?
	var participants: [User]
	var unreadCount: Int
	
	init(id: String, latestMessage: (any MessageProtocol)?, participants: [User], unreadCount: Int = 0) {
		self.id = id
		self.latestMessage = latestMessage
		self.participants = participants
		self.unreadCount = unreadCount
	}
	
	init(from decoder: any Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		self.id = try container.decode(String.self, forKey: .id)
		// When decoding for latest message, it should exist.
		self.latestMessage = try container.decode(Message.self, forKey: .latestMessage)
		self.participants = try container.decode([User].self, forKey: .participants)
		self.unreadCount = 0
	}
	
	func encode(to encoder: any Encoder) throws {
		// Implement when needed
	}
	
	enum CodingKeys: String, CodingKey {
		case id, latestMessage, participants
	}
	
	func hash(into hasher: inout Hasher) {
		hasher.combine(id)
	}
	
	/// Includes the preview and unread count so SwiftUI redraws rows when they change.
	static func == (lhs: Chat, rhs: Chat) -> Bool {
		lhs.id == rhs.id &&
		lhs.unreadCount == rhs.unreadCount &&
		lhs.participants == rhs.participants &&
		(lhs.latestMessage as? Message) == (rhs.latestMessage as? Message)
	}
}

// MARK: - Mocks

extension Chat {
	static let mocks = [
		Chat(
			id: UUID().uuidString,
			latestMessage: Message.mocks.first!,
			participants: [.user1, .user2],
			unreadCount: 2
		),
		Chat(
			id: UUID().uuidString,
			latestMessage: Message.mocks[1],
			participants: [.user3, .user4]
		),
		Chat(
			id: UUID().uuidString,
			latestMessage: Message.mocks.last!,
			participants: [.user3, .user1]
		)
	]
}

