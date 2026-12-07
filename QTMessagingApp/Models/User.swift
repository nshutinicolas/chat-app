//
//  User.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 25/09/2026.
//

import Foundation

struct User: Codable, Hashable {
	let id: UUID
	let username: String
	/// X25519 public key (base64 raw 32 bytes)
	let identityKey: String
	/// Ed25519 public key (base64 raw 32 bytes)
	let signingKey: String
	let createdAt: Date?
}

// MARK: - Mocks
extension User {
	static let user1 = User(
		id: UUID(),
		username: "Mock user",
		identityKey: "Some identity key",
		signingKey: "Signing key",
		createdAt: .now
	)
	static let user2 = User(
		id: UUID(),
		username: "Mock user 2",
		identityKey: "Some other identity key",
		signingKey: "Signing key 2",
		createdAt: .now
	)
	static let user3 = User(
		id: UUID(),
		username: "Mock user 3",
		identityKey: "Some other identity key 3",
		signingKey: "Signing key 3",
		createdAt: .now
	)
	static let user4 = User(
		id: UUID(),
		username: "Mock user 4",
		identityKey: "Some other identity key 4",
		signingKey: "Signing key 4",
		createdAt: .now
	)
}
