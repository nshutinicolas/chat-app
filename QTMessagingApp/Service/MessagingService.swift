//
//  MessagingService.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import Foundation
import CryptoKit

private struct CreateChatRequest: Encodable {
	let participantIDs: [UUID]
	let title: String?
}

private struct SocketType: Decodable { let type: String }
private struct SocketEnvelope<Payload: Decodable>: Decodable { let data: Payload }

enum ChatListUpdate {
	case connected
	case disconnected
	/// Encrypted chats as the server sent them; decrypt previews with `CryptoService.open`.
	case chats([ChatDTO])
	case failure(String)
}

enum ChatMessageUpdate {
	case connected
	case disconnected
	/// Encrypted messages; decrypt them with `CryptoService.open`.
	case messages([MessageDTO])
	case message(MessageDTO)
	case failure(String)
}

class MessagingService {
	nonisolated static let shared = MessagingService()
	
	private init() { }

	// MARK: - Accounts
	/// Registers the account with its PUBLIC keys (the private keys stay in the Keychain).
	/// - Parameters:
	///  - username: User selected user name
	///  - identityKey: Identity key
	///  - signingKey: Signing Key
	/// - Returns User object
	func createUser(username: String, identityKey: String, signingKey: String) async throws -> User {
		struct Body: Encodable {
			let username: String
			let identityKey: String
			let signingKey: String
		}
		let encoded = try JSON.encoder.encode(Body(username: username, identityKey: identityKey, signingKey: signingKey))
		return try await request(
			"users",
			method: .post,
			body: encoded
		)
	}

	func createChat(creatorID: String, participantID: String) async throws -> ChatDTO {
		guard let creatorID = UUID(uuidString: creatorID), let participantID = UUID(uuidString: participantID) else {
			throw ServiceAPIError(message: "Enter a valid user ID.")
		}
		guard creatorID != participantID else {
			throw ServiceAPIError(message: "That's your own ID. Paste the other person's ID instead.")
		}
		return try await request(
			"chats",
			method: .post,
			queryItems: [URLQueryItem(name: "user_id", value: creatorID.uuidString)],
			body: JSONEncoder().encode(CreateChatRequest(participantIDs: [participantID], title: nil))
		)
	}
	
	func user(id: UUID) async throws -> User {
		try await request("users/\(id.uuidString)")
	}
}

// Chat
extension MessagingService: ChatListServiceProtocol {
	func loadChats(for userID: UUID) -> AsyncStream<ChatListUpdate> {
		AsyncStream { continuation in
			guard let url = AppConfig.socketURL(path: "chats/messages", userID: userID)
			else {
				continuation.yield(.failure("Your saved user ID is invalid."))
				continuation.finish()
				return
			}

			let task = Task {
				var reconnectDelay = 1.0
				while !Task.isCancelled {
					let socket = URLSession.shared.webSocketTask(with: url)
					socket.resume()
					var didConnect = false

					do {
						while !Task.isCancelled {
							let frame = try await socket.receive()
							if !didConnect {
								didConnect = true
								reconnectDelay = 1
								continuation.yield(.connected)
							}
							if let update = chatListUpdate(from: frame) {
								continuation.yield(update)
							}
						}
					} catch {
						if !Task.isCancelled { continuation.yield(.disconnected) }
					}

					socket.cancel(with: .goingAway, reason: nil)
					guard !Task.isCancelled else { break }
					try? await Task.sleep(for: .seconds(reconnectDelay))
					reconnectDelay = min(reconnectDelay * 2, 15)
				}
				continuation.finish()
			}
			continuation.onTermination = { _ in task.cancel() }
		}
	}

	private func chatListUpdate(from frame: URLSessionWebSocketTask.Message) -> ChatListUpdate? {
		let data: Data
		switch frame {
		case .string(let text): data = Data(text.utf8)
		case .data(let raw): data = raw
		@unknown default: return nil
		}
		guard let type = try? makeDecoder().decode(SocketType.self, from: data).type else { return nil }
		switch type {
		case "chats":
			guard let response = try? makeDecoder().decode(SocketEnvelope<[ChatDTO]>.self, from: data) else { return nil }
			return .chats(response.data)
		case "error":
			guard let response = try? makeDecoder().decode(SocketEnvelope<String>.self, from: data) else { return nil }
			return .failure(response.data)
		default:
			return nil
		}
	}
}

extension MessagingService: ChatDetailsServiceProtocol {
	
	func loadChatMessages(forChat chatID: String, userID: String) -> AsyncStream<ChatMessageUpdate> {
		AsyncStream { continuation in
			guard let chatID = UUID(uuidString: chatID),
				  let userID = UUID(uuidString: userID),
				  let url = AppConfig.socketURL(path: "chats/messages/\(chatID.uuidString)", userID: userID)
			else {
				continuation.yield(.failure("This conversation is no longer valid."))
				continuation.finish()
				return
			}

			let task = Task {
				var reconnectDelay = 1.0
				while !Task.isCancelled {
					let socket = URLSession.shared.webSocketTask(with: url)
					socket.resume()
					var didConnect = false
					do {
						while !Task.isCancelled {
							let frame = try await socket.receive()
							if !didConnect {
								didConnect = true
								reconnectDelay = 1
								continuation.yield(.connected)
							}
							if let update = chatMessageUpdate(from: frame) {
								continuation.yield(update)
							}
						}
					} catch {
						if !Task.isCancelled { continuation.yield(.disconnected) }
					}
					socket.cancel(with: .goingAway, reason: nil)
					guard !Task.isCancelled else { break }
					try? await Task.sleep(for: .seconds(reconnectDelay))
					reconnectDelay = min(reconnectDelay * 2, 15)
				}
				continuation.finish()
			}
			continuation.onTermination = { _ in task.cancel() }
		}
	}
	
	func sendMessage(as userID: UUID, chatID: UUID, _ message: NewMessage) async throws -> MessageDTO {
		try await request(
			"chats/messages/\(chatID.uuidString)",
			method: .post,
			queryItems: [URLQueryItem(name: "user_id", value: userID.uuidString)],
			body: try JSON.encoder.encode(message)
		)
	}

	private func chatMessageUpdate(from frame: URLSessionWebSocketTask.Message) -> ChatMessageUpdate? {
		let data: Data
		switch frame {
		case .string(let text): data = Data(text.utf8)
		case .data(let raw): data = raw
		@unknown default: return nil
		}
		guard let type = try? makeDecoder().decode(SocketType.self, from: data).type else { return nil }
		switch type {
		case "messages":
			guard let response = try? makeDecoder().decode(SocketEnvelope<[MessageDTO]>.self, from: data) else { return nil }
			return .messages(response.data)
		case "message":
			guard let response = try? makeDecoder().decode(SocketEnvelope<MessageDTO>.self, from: data) else { return nil }
			return .message(response.data)
		case "error":
			guard let response = try? makeDecoder().decode(SocketEnvelope<String>.self, from: data) else { return nil }
			return .failure(response.data)
		default:
			return nil
		}
	}
}

// MARK: HTTP
extension MessagingService {
	private func request<Response: Decodable>(
		_ path: String,
		method: HTTPMethod = .get,
		queryItems: [URLQueryItem] = [],
		body: Data? = nil
	) async throws -> Response {
		guard var components = URLComponents(
			url: AppConfig.baseURL.appendingPathComponent(path),
			resolvingAgainstBaseURL: false
		) else {
			throw ServiceAPIError(message: "The server endpoint is invalid.")
		}
		components.queryItems = queryItems.isEmpty ? nil : queryItems
		guard let url = components.url else {
			throw ServiceAPIError(message: "The server endpoint is invalid.")
		}
		var request = URLRequest(url: url)
		request.httpMethod = method.rawValue
		request.timeoutInterval = 15
		if let body {
			request.httpBody = body
			request.setValue("application/json", forHTTPHeaderField: "Content-Type")
		}
		
		let data: Data
		let response: URLResponse
		do {
			(data, response) = try await URLSession.shared.data(for: request)
		} catch {
			throw ServiceAPIError(message: "Can’t reach the server. Check that it is running and the address is correct. (\(error.localizedDescription))")
		}
		
		guard let httpResponse = response as? HTTPURLResponse else {
			throw ServiceAPIError(message: "The server returned an invalid response.")
		}
		guard (200..<300).contains(httpResponse.statusCode) else {
			let reason = try? JSONDecoder().decode(ServerError.self, from: data).reason
			throw APIError(message: reason ?? "Server error (\(httpResponse.statusCode)).", statusCode: httpResponse.statusCode)
		}
		
		do {
			return try makeDecoder().decode(Response.self, from: data)
		} catch {
			throw ServiceAPIError(message: "Could not read the server response. (\(error.localizedDescription))")
		}
	}
	
	private enum HTTPMethod: String {
		case get = "GET"
		case post = "POST"
	}
	
	/// Accepts ISO-8601 dates with or without fractional seconds.
	private func makeDecoder() -> JSONDecoder {
		JSON.decoder
	}
}
