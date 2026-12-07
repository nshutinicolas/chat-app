//
//  ChatDetailsViewModel.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import PhotosUI
import SwiftUI

protocol ChatDetailsServiceProtocol {
	/// Load chat messages based on a chat id
	/// - Parameters:
	///  - chatId: String representation of the chat id whose messages are to be fetched
	///  - userId: Current userId that connect to the user specific websocket
	/// - Returns `AsyncStream` of encrypted updates
	func loadChatMessages(forChat chatID: String, userID: String) -> AsyncStream<ChatMessageUpdate>
	/// Posts an already encrypted message.
	/// - Parameters:
	///  - userId: current user id
	///  - chatID: chat id being replied to
	///  - message: The encrypted `NewMessage`
	/// - Returns the stored (still encrypted) message
	func sendMessage(as userID: UUID, chatID: UUID, _ message: NewMessage) async throws -> MessageDTO
}

@MainActor
@Observable
final class ChatDetailsViewModel {
	private let service: ChatDetailsServiceProtocol
	private let chat: any ChatProtocol
	private let identity: Identity

	var loadingState: ViewLoadingState = .loading
	private(set) var messages: [Message] = []
	private(set) var isConnected = false
	/// Shown as a dismissible banner above the composer.
	var banner: String?
	// Textfield
	var textFieldText = ""
	// Image selection
	var selectedImages = [PhotosPickerItem]()
	var selectedImagesState: ImageLoadState = .empty
	// User
	@ObservationIgnored let currentUser: User
	// Trust
	private(set) var trustStatus: TrustStatus = .trusted
	private(set) var isVerified = false

	init(
		chat: any ChatProtocol,
		currentUser: User,
		identity: Identity,
		service: ChatDetailsServiceProtocol = MessagingService.shared
	) {
		self.service = service
		self.chat = chat
		self.identity = identity
		self.currentUser = currentUser
		refreshTrust()
	}

	var otherUser: User? { chat.otherUser(not: currentUser) }

	var canSend: Bool {
		trustStatus != .changed &&
		!textFieldText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
	}

	// MARK: - Loading
	
	/// Changing this restarts the socket (the view runs `listen()` in `.task(id:)`).
	private(set) var connectionID = UUID()
	
	/// Streams messages until the calling task is cancelled (i.e. the view disappears).
	func listen() async {
		if ProcessInfo.isSwiftUIPreview {
			loadingState = .loaded
			messages = Message.mocks
			return
		}
		if messages.isEmpty { loadingState = .loading }
		for await update in service.loadChatMessages(forChat: chat.id, userID: currentUser.id.uuidString) {
			handle(update)
		}
	}
	
	func reload() {
		messages = []
		loadingState = .loading
		connectionID = UUID()
	}
	
	private func handle(_ update: ChatMessageUpdate) {
		switch update {
		case .connected:
			isConnected = true
		case .disconnected:
			isConnected = false
		case .messages(let dtos):
			upsert(dtos.map(decrypt))
			loadingState = .loaded
		case .message(let dto):
			upsert([decrypt(dto)])
			loadingState = .loaded
		case .failure(let message):
			if messages.isEmpty {
				loadingState = .error(message)
			} else {
				banner = message
			}
		}
	}

	private func decrypt(_ dto: MessageDTO) -> Message {
		.decrypting(dto, participants: chat.participants, me: currentUser, identity: identity)
	}

	/// Inserts or replaces messages by id, keeping the list sorted by date.
	/// The server pushes our own messages back over the socket, and resends the
	/// whole history on reconnect, so de-duplicating here is essential.
	private func upsert(_ incoming: [Message]) {
		var byID = Dictionary(messages.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
		for message in incoming {
			byID[message.id] = message
		}
		messages = byID.values.sorted { $0.date < $1.date }
	}

	// MARK: - Sending

	func sendMessage() {
		if !selectedImages.isEmpty {
			banner = "Photo sharing needs an upload endpoint on the server, so photos weren't sent."
			selectedImages = []
			selectedImagesState = .empty
		}
		let text = textFieldText.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !text.isEmpty else { return }
		guard trustStatus != .changed else {
			banner = "Verify \(otherUser?.username ?? "this person")'s new keys before sending."
			return
		}
		textFieldText = ""

		// Optimistic placeholder: shown immediately, replaced once the server confirms.
		let pending = Message(
			id: "local-\(UUID().uuidString)",
			content: .text(text),
			sender: currentUser,
			date: .now,
			isRead: false,
			status: .sending
		)
		upsert([pending])
		deliver(pending)
	}

	func retry(messageID: String) {
		guard let failed = messages.first(where: { $0.id == messageID }), failed.status == .failed else { return }
		var retrying = failed
		retrying.status = .sending
		upsert([retrying])
		deliver(retrying)
	}

	func discard(messageID: String) {
		messages.removeAll { $0.id == messageID && $0.status == .failed }
	}

	private func deliver(_ pending: Message) {
		Task { [weak self, service, chat, currentUser, identity] in
			do {
				guard let chatID = UUID(uuidString: chat.id), let payload = pending.content.payload else {
					throw ServiceAPIError(message: "This conversation is no longer valid.")
				}
				let encrypted = try CryptoService.encrypt(
					payload,
					chatID: chatID,
					replyTo: nil,
					sender: currentUser,
					recipients: chat.participants,
					identity: identity
				)
				let stored = try await service.sendMessage(as: currentUser.id, chatID: chatID, encrypted)
				guard let self else { return }
				// We already know the plaintext; keep it and adopt the server's id and timestamp.
				var confirmed = pending
				confirmed.id = stored.id.uuidString
				confirmed.date = stored.createdAt ?? pending.date
				confirmed.status = .sent
				self.messages.removeAll { $0.id == pending.id }
				self.upsert([confirmed])
			} catch {
				guard let self else { return }
				var failed = pending
				failed.status = .failed
				self.upsert([failed])
				self.banner = error.localizedDescription
			}
		}
	}

	// MARK: - Trust

	func refreshTrust() {
		trustStatus = TrustStore.evaluate(chat.participants, me: currentUser)
		isVerified = otherUser.map { TrustStore.isVerified($0.id) } ?? false
	}

	/// Accepts the other person's new keys after they were compared out of band.
	func acceptNewKeys() {
		guard let otherUser else { return }
		TrustStore.pin(otherUser)
		refreshTrust()
		// Re-run decryption with the newly trusted keys.
		reload()
	}

	func setVerified(_ verified: Bool) {
		guard let otherUser else { return }
		TrustStore.setVerified(otherUser.id, verified)
		refreshTrust()
	}

	// MARK: - Images

	func selectedImagesConversion() async -> [Data] {
		let converted = await withTaskGroup(of: Data?.self) { group in
			for image in selectedImages {
				group.addTask {
					try? await image.loadTransferable(type: Data.self)
				}
			}
			var results = [Data?]()
			for await data in group {
				results.append(data)
			}
			return results
		}
		return converted.compactMap(\.self)
	}

	enum ViewLoadingState: Equatable {
		case loading
		case loaded
		case error(String)
	}

	// For Visual state
	enum ImageLoadState: Equatable {
		case loading
		case loaded([Data])
		case empty
	}
}
