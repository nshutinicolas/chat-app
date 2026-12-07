//
//  NewMessageView.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 05/10/2026.
//

import SwiftUI

struct NewMessageView: View {
	@Environment(\.dismiss) private var dismiss
	@State private var viewModel = ViewModel()

	let currentUser: User
	let onCreated: (ChatDTO) -> Void

	var body: some View {
		@Bindable var viewModel = viewModel
		NavigationStack {
			Form {
				Section {
					Text(currentUser.id.uuidString)
						.font(.footnote.monospaced())
						.textSelection(.enabled)
					HStack {
						Button("Copy", systemImage: "doc.on.doc") {
							UIPasteboard.general.string = currentUser.id.uuidString
						}
						Spacer()
						ShareLink(item: currentUser.id.uuidString) {
							Label("Share", systemImage: "square.and.arrow.up")
						}
					}
					.buttonStyle(.borderless)
				} header: {
					Text("Your user ID")
				} footer: {
					Text("Share this ID so another person can start a conversation with you.")
				}

				Section {
					HStack {
						TextField("Recipient user ID", text: $viewModel.recipientID)
							.font(.footnote.monospaced())
							.textInputAutocapitalization(.never)
							.autocorrectionDisabled()
						PasteButton(payloadType: String.self) { strings in
							if let first = strings.first {
								viewModel.recipientID = first.trimmingCharacters(in: .whitespacesAndNewlines)
							}
						}
						.labelStyle(.iconOnly)
						.buttonBorderShape(.capsule)
					}
				} header: {
					Text("Send a message to")
				} footer: {
					Text("Paste the UUID shown in the other person's app.")
				}

				if let errorMessage = viewModel.errorMessage {
					Section { Text(errorMessage).foregroundStyle(.red) }
				}
			}
			.navigationTitle("New message")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button("Cancel") { dismiss() }
				}
				ToolbarItem(placement: .confirmationAction) {
					Button(viewModel.isCreating ? "Creating…" : "Create") {
						Task {
							if let chat = await viewModel.createChat(for: currentUser.id.uuidString) {
								dismiss()
								onCreated(chat)
							}
						}
					}
					.disabled(!viewModel.canCreate)
				}
			}
		}
	}
}

extension NewMessageView {
	@MainActor
	@Observable
	final class ViewModel {
		private let service = MessagingService.shared
		var recipientID = ""
		private(set) var isCreating = false
		private(set) var errorMessage: String?

		var canCreate: Bool {
			UUID(uuidString: recipientID.trimmingCharacters(in: .whitespacesAndNewlines)) != nil && !isCreating
		}

		func createChat(for creatorID: String) async -> ChatDTO? {
			isCreating = true
			errorMessage = nil
			defer { isCreating = false }
			do {
				return try await service.createChat(
					creatorID: creatorID,
					participantID: recipientID.trimmingCharacters(in: .whitespacesAndNewlines)
				)
			} catch {
				errorMessage = error.localizedDescription
				return nil
			}
		}
	}
}
