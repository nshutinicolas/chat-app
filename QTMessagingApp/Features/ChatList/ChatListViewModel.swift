//
//  ChatListViewModel.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import SwiftUI

protocol ChatListServiceProtocol {
	func loadChats(for userID: UUID) -> AsyncStream<ChatListUpdate>
}

@MainActor
@Observable
class ChatListViewModel {
	private let service: ChatListServiceProtocol
	
	var displayState: DisplayState = .loading
	private(set) var chats: [Chat] = []
	private(set) var isConnected = false
	var searchText = ""
	
	init(service: ChatListServiceProtocol = MessagingService.shared) {
		self.service = service
	}
	
	var filteredChats: [Chat] {
		let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !query.isEmpty else { return chats }
		return chats.filter { chat in
			chat.participants.contains { $0.username.localizedCaseInsensitiveContains(query) }
			|| (chat.latestMessage?.content.preview.localizedCaseInsensitiveContains(query) ?? false)
		}
	}
	
	/// Streams the chat list until the calling task is cancelled.
	func loadChats(for user: User, identity: Identity) async {
		if ProcessInfo.isSwiftUIPreview {
			chats = Chat.mocks
			displayState = .complete
			return
		}
		for await update in service.loadChats(for: user.id) {
			switch update {
			case .connected:
				isConnected = true
				if case .error = displayState { displayState = chats.isEmpty ? .loading : .complete }
			case .disconnected:
				isConnected = false
				if chats.isEmpty { displayState = .loading }
			case .chats(let dtos):
				let chats = dtos.map { Chat($0, me: user, identity: identity) }
				self.chats = chats.sorted { ($0.latestMessage?.date ?? .distantPast) > ($1.latestMessage?.date ?? .distantPast) }
				displayState = chats.isEmpty ? .empty : .complete
			case .failure(let message):
				displayState = .error(message)
			}
		}
	}
	
	enum DisplayState: Equatable {
		case loading, empty, complete, error(String)
	}
}
