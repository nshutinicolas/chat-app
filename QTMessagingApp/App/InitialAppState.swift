//
//  InitialAppState.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 25/09/2026.
//

import SwiftUI

@MainActor
@Observable
class InitialAppState {
	private let service = MessagingService.shared
	private(set) var user: User?
	private(set) var identity: Identity?
	static private let storedData: Data? = LocalProperties(.storageKey).wrappedValue
	
	var appLoadingState: AppLoadingState = .loading
	
	init() {
		// Current user data from Userdefaults values
		if let storedData = Self.storedData,
		   let stored = try? JSONDecoder().decode(User.self, from: storedData),
		   let identity = IdentityStore.load() {
			user = stored
			self.identity = identity
		}
		appLoadingState = .loaded
	}
	
	enum AppLoadingState: Equatable {
		case loading
		case loaded
	}
	
	func signUp(username: String) async throws {
		// Generate (or reuse) the key pairs on this device, then upload only the public halves.
		let identity = try IdentityStore.loadOrCreate()
		let created = try await service.createUser(
			username: username,
			identityKey: identity.identityPublicKeyBase64,
			signingKey: identity.signingPublicKeyBase64
		)
		if let data = try? JSONEncoder().encode(created) {
			LocalProperties(.storageKey).wrappedValue = data
		}
		self.identity = identity
		user = created
	}
	
	/// Signing out destroys this device's private keys: without them the message
	/// history can no longer be decrypted.
	func signOut() {
		LocalProperties<Data?>(.storageKey).wrappedValue = nil
		IdentityStore.delete()
		TrustStore.reset()
		user = nil
		identity = nil
	}
	
	/// If the server no longer knows this user (e.g. database was reset), sign out.
	func validate() async {
		guard let user else { return }
		do {
			_ = try await service.user(id: user.id)
		} catch let error as APIError where error.statusCode == 404 {
			signOut()
		} catch {
			// Offline or server down: keep the session.
		}
	}
}
