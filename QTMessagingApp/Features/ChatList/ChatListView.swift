//
//  ChatListView.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import SwiftUI

struct ChatListView: View {
	@Environment(Coordinator.self) private var coordinator
	@Environment(InitialAppState.self) private var appState
	@State private var viewModel = ChatListViewModel()
	@State private var showNewUserSelection = false
	@State private var confirmSignOut = false
	let currentUser: User
	let identity: Identity
	
	init(currentUser: User, identity: Identity) {
		self.currentUser = currentUser
		self.identity = identity
	}
	
	var body: some View {
		@Bindable var viewModel = viewModel
		Group {
			switch viewModel.displayState {
			case .loading:
				ProgressView("Connecting to messages…")
			case .empty:
				ContentUnavailableView {
					Label("No messages yet", systemImage: "bubble.left.and.bubble.right")
				} description: {
					Text("Start a conversation. Everything you send is end-to-end encrypted.")
				} actions: {
					Button("New message", systemImage: "square.and.pencil") {
						showNewUserSelection = true
					}
					.buttonStyle(.borderedProminent)
					ShareLink(item: currentUser.id.uuidString) {
						Label("Share my ID", systemImage: "person.crop.circle.badge.plus")
					}
				}
			case .complete:
				chatList
			case .error(let message):
				ContentUnavailableView {
					Label("Can't reach the server", systemImage: "wifi.exclamationmark")
				} description: {
					Text(message + "\nTrying to reconnect…")
				}
			}
		}
		.sheet(isPresented: $showNewUserSelection) {
			NewMessageView(currentUser: currentUser) { chat in
				showNewUserSelection = false
				coordinator.push(Chat(chat, me: currentUser, identity: identity))
			}
		}
		.navigationTitle("Messages")
		.navigationDestination(for: Chat.self) { chat in
			ChatDetailsView(currentUser: currentUser, chat: chat, identity: identity)
		}
		.toolbar {
			ToolbarItem(placement: .topBarLeading) {
				accountMenu
			}
			ToolbarItem(placement: .topBarTrailing) {
				Button("New message", systemImage: "square.and.pencil") {
					showNewUserSelection = true
				}
			}
		}
		.confirmationDialog(
			"Sign out?",
			isPresented: $confirmSignOut,
			titleVisibility: .visible
		) {
			Button("Sign out and delete keys", role: .destructive) {
				coordinator.popToRoot()
				appState.signOut()
			}
		} message: {
			Text("Your private keys are deleted from this device. You won't be able to read your existing messages again.")
		}
		.task(id: currentUser.id) {
			await viewModel.loadChats(for: currentUser, identity: identity)
		}
	}

	private var chatList: some View {
		@Bindable var viewModel = viewModel
		return List {
			if !viewModel.isConnected {
				Label("Reconnecting…", systemImage: "antenna.radiowaves.left.and.right.slash")
					.font(.footnote)
					.foregroundStyle(.secondary)
					.listRowSeparator(.hidden)
			}
			ForEach(viewModel.filteredChats, id: \.id) { chat in
				if let user = chat.otherUser(not: currentUser) {
					Button {
						coordinator.push(chat)
					} label: {
						ChatRow(chat: chat, otherUser: user)
					}
					.buttonStyle(.plain)
				}
			}
		}
		.listStyle(.plain)
		.searchable(text: $viewModel.searchText, prompt: "Search")
		.overlay {
			if viewModel.filteredChats.isEmpty && !viewModel.searchText.isEmpty {
				ContentUnavailableView.search(text: viewModel.searchText)
			}
		}
		.animation(.default, value: viewModel.chats.map(\.id))
	}

	private var accountMenu: some View {
		Menu {
			Section(currentUser.username) {
				ShareLink(item: currentUser.id.uuidString) {
					Label("Share my ID", systemImage: "square.and.arrow.up")
				}
				Button("Copy my ID", systemImage: "doc.on.doc") {
					UIPasteboard.general.string = currentUser.id.uuidString
				}
			}
			Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
				confirmSignOut = true
			}
		} label: {
			AvatarView(name: currentUser.username, size: 30)
		}
		.accessibilityLabel("Account")
	}
}

private struct ChatRow: View {
	let chat: Chat
	let otherUser: User

	var body: some View {
		HStack(spacing: 12) {
			AvatarView(name: otherUser.username, size: 52)
			VStack(alignment: .leading, spacing: 4) {
				HStack(alignment: .firstTextBaseline) {
					Text(otherUser.username)
						.font(.headline)
						.lineLimit(1)
					Spacer()
					if let latestMessage = chat.latestMessage {
						Text(latestMessage.date.chatFormatted())
							.font(.caption)
							.foregroundStyle(chat.unreadCount > 0 ? Color.accentColor : .secondary)
					}
				}
				HStack(alignment: .top) {
					Text(chat.latestMessage?.content.preview ?? "No messages yet")
						.font(.subheadline)
						.foregroundStyle(.secondary)
						.lineLimit(2)
						.frame(maxWidth: .infinity, alignment: .leading)
					if chat.unreadCount > 0 {
						Text(chat.unreadCount, format: .number)
							.font(.caption2.bold())
							.foregroundStyle(.white)
							.padding(.horizontal, 7)
							.padding(.vertical, 3)
							.background(Color.accentColor, in: .capsule)
							.accessibilityLabel("\(chat.unreadCount) unread")
					}
				}
			}
		}
		.padding(.vertical, 4)
		.contentShape(.rect)
	}
}

#Preview {
	NavigationStack {
		ChatListView(
			currentUser: .user1,
			identity: .generate()
		)
	}
	.environment(Coordinator())
	.environment(InitialAppState())
}
