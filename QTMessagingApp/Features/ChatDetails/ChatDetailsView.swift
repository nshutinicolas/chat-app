//
//  ChatDetailsView.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import PhotosUI
import SwiftUI

struct ChatDetailsView: View {
	@State private var viewModel: ChatDetailsViewModel
	@State private var openDocSelector = false
	@State private var showSafetyNumber = false
	@State private var sendCount = 0
	private let currentUser: User
	private let chat: any ChatProtocol
	@FocusState private var textfieldFocused
	
	init(currentUser: User, chat: any ChatProtocol, identity: Identity) {
		self.currentUser = currentUser
		self.chat = chat
		self._viewModel = State(wrappedValue: ChatDetailsViewModel(chat: chat, currentUser: currentUser, identity: identity))
	}
	
    var body: some View {
		VStack {
			switch viewModel.loadingState {
			case .loading:
				ProgressView("Loading messages")
			case .loaded:
				if viewModel.messages.isEmpty {
					emptyConversation
				} else {
					ChatMessagesView(
						currentUser: currentUser,
						messages: viewModel.messages,
						onRetry: viewModel.retry(messageID:),
						onDiscard: viewModel.discard(messageID:)
					)
				}
			case .error(let message):
				ContentUnavailableView {
					Label("Couldn't load messages", systemImage: "wifi.exclamationmark")
				} description: {
					Text(message)
				} actions: {
					Button("Try again") { viewModel.reload() }
						.buttonStyle(.borderedProminent)
				}
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.safeAreaInset(edge: .top, spacing: 0) {
			statusBanners
		}
		.safeAreaInset(edge: .bottom) {
			composer
		}
		.onChange(of: textfieldFocused) { oldValue, newValue in
			guard oldValue != newValue, newValue == true else { return }
			withAnimation {
				openDocSelector = false
			}
		}
		.task(id: viewModel.selectedImages) {
			guard !viewModel.selectedImages.isEmpty else {
				viewModel.selectedImagesState = .empty
				return
			}
			viewModel.selectedImagesState = .loading
			let converted = await viewModel.selectedImagesConversion()
			viewModel.selectedImagesState = .loaded(converted)
		}
		.task(id: viewModel.connectionID) {
			await viewModel.listen()
		}
		.toolbar {
			ToolbarItem(placement: .principal) {
				Button {
					showSafetyNumber = true
				} label: {
					titleView
				}
				.buttonStyle(.plain)
				.accessibilityHint("Shows the safety number for this chat")
			}
			ToolbarItem(placement: .topBarTrailing) {
				Button {
					showSafetyNumber = true
				} label: {
					Image(systemName: trustSymbol)
						.foregroundStyle(trustColor)
				}
				.accessibilityLabel("Encryption details")
			}
		}
		.navigationBarTitleDisplayMode(.inline)
		.sheet(isPresented: $showSafetyNumber) {
			if let other = viewModel.otherUser {
				SafetyNumberView(
					me: currentUser,
					other: other,
					trustStatus: viewModel.trustStatus,
					isVerified: viewModel.isVerified,
					onSetVerified: viewModel.setVerified,
					onAcceptNewKeys: {
						viewModel.acceptNewKeys()
						showSafetyNumber = false
					}
				)
			}
		}
	}

	// MARK: - Header

	private var titleView: some View {
		HStack(spacing: 8) {
			AvatarView(name: viewModel.otherUser?.username ?? "?", size: 30)
			VStack(alignment: .leading, spacing: 0) {
				Text(viewModel.otherUser?.username ?? "Chat")
					.font(.headline)
				Text(viewModel.isConnected ? "End-to-end encrypted" : "Connecting…")
					.font(.caption2)
					.foregroundStyle(.secondary)
					.contentTransition(.opacity)
			}
		}
		.animation(.default, value: viewModel.isConnected)
	}

	private var trustSymbol: String {
		switch viewModel.trustStatus {
		case .changed: "exclamationmark.shield.fill"
		case _ where viewModel.isVerified: "checkmark.shield.fill"
		default: "lock.shield"
		}
	}

	private var trustColor: Color {
		switch viewModel.trustStatus {
		case .changed: .orange
		case _ where viewModel.isVerified: .green
		default: .secondary
		}
	}

	@ViewBuilder
	private var statusBanners: some View {
		VStack(spacing: 0) {
			if viewModel.trustStatus == .changed, let other = viewModel.otherUser {
				Button {
					showSafetyNumber = true
				} label: {
					Label("\(other.username)'s keys changed. Tap to verify before chatting.", systemImage: "exclamationmark.triangle.fill")
						.font(.footnote.weight(.medium))
						.frame(maxWidth: .infinity)
						.padding(10)
						.background(Color.orange.opacity(0.15))
				}
				.buttonStyle(.plain)
			}
			if let banner = viewModel.banner {
				HStack {
					Text(banner)
						.font(.footnote)
					Spacer()
					Button("Dismiss", systemImage: "xmark") {
						withAnimation { viewModel.banner = nil }
					}
					.labelStyle(.iconOnly)
					.font(.footnote.bold())
				}
				.padding(10)
				.background(Color.red.opacity(0.12))
				.transition(.move(edge: .top).combined(with: .opacity))
			}
		}
		.animation(.default, value: viewModel.banner)
	}

	private var emptyConversation: some View {
		ContentUnavailableView {
			Label("Say hi to \(viewModel.otherUser?.username ?? "your friend")", systemImage: "hand.wave")
		} description: {
			Text("Messages in this chat are end-to-end encrypted. Only the two of you can read them.")
		} actions: {
			Button("View safety number", systemImage: "lock.shield") {
				showSafetyNumber = true
			}
		}
	}

	// MARK: - Composer

	private var composer: some View {
		VStack(spacing: 8) {
			HStack(alignment: .bottom, spacing: 8) {
				Button("Attach", systemImage: "plus") {
					withAnimation(.snappy) {
						openDocSelector.toggle()
					}
				}
				.labelStyle(.iconOnly)
				.font(.title3.weight(.semibold))
				.foregroundStyle(.secondary)
				.rotationEffect(.degrees(openDocSelector ? 45 : 0))
				.frame(width: 36, height: 36)
				.background(Color.secondary.opacity(0.12), in: .circle)

				VStack(alignment: .leading, spacing: 8) {
					if viewModel.selectedImages.isEmpty == false {
						selectedImagesView()
						Divider()
					}
					TextField("Message", text: $viewModel.textFieldText, axis: .vertical)
						.focused($textfieldFocused)
						.lineLimit(1...6)
				}
				.padding(.vertical, 8)
				.padding(.horizontal, 12)
				.background(Color.secondary.opacity(0.08), in: .rect(cornerRadius: 18))
				.overlay {
					RoundedRectangle(cornerRadius: 18)
						.stroke(Color.secondary.opacity(0.25), lineWidth: 1)
				}

				Button("Send", systemImage: "arrow.up") {
					send()
				}
				.labelStyle(.iconOnly)
				.font(.body.weight(.bold))
				.foregroundStyle(.white)
				.frame(width: 36, height: 36)
				.background(viewModel.canSend ? Color.accentColor : Color.secondary.opacity(0.4), in: .circle)
				.disabled(!viewModel.canSend && viewModel.selectedImages.isEmpty)
				.animation(.default, value: viewModel.canSend)
				.sensoryFeedback(.impact(weight: .light), trigger: sendCount)
			}
			if openDocSelector {
				documentSelectors()
					.transition(.move(edge: .bottom).combined(with: .opacity))
			}
		}
		.padding(.horizontal)
		.padding(.vertical, 8)
		.background(.bar)
	}

	private func send() {
		if viewModel.canSend { sendCount += 1 }
		viewModel.sendMessage()
		textfieldFocused = true
	}

	@ViewBuilder
	private func selectedImagesView() -> some View {
		switch viewModel.selectedImagesState {
		case .loading:
			RoundedRectangle(cornerRadius: 12)
				.stroke(Color.gray.opacity(0.2), lineWidth: 1)
				.frame(width: 100, height: 100)
				.overlay {
					ProgressView()
						.controlSize(.large)
				}
				.clipShape(.rect(cornerRadius: 12))
		case .loaded(let imageData):
			ScrollView(.horizontal) {
				HStack {
					ForEach(0..<imageData.count, id: \.self) { index in
						if let uiImage = UIImage(data: imageData[index]) {
							Image(uiImage: uiImage)
								.resizable()
								.scaledToFit()
								.frame(height: 100)
								.overlay(alignment: .topTrailing) {
									Button("Remove", systemImage: "xmark") {
										withAnimation {
											if viewModel.selectedImages.indices.contains(index) {
												viewModel.selectedImages.remove(at: index)
											}
										}
									}
									.font(.footnote)
									.fontWeight(.bold)
									.buttonStyle(.plain)
									.labelStyle(.iconOnly)
									.foregroundStyle(.white)
									.padding(4)
									.roundedBorder(for: .circle, color: .white, fill: Color.gray.opacity(0.8), lineWidth: 2)
									.padding(4)
								}
								.roundedBorder(12, lineWidth: 0)
						}
					}
				}
			}
		case .empty:
			EmptyView()
		}
	}
	
	@ViewBuilder
	private func documentSelectors() -> some View {
		HStack(spacing: 16) {
			PhotosPicker(
				selection: $viewModel.selectedImages,
				maxSelectionCount: 4,
				matching: .images
			) {
				VStack {
					Image(systemName: "photo.on.rectangle")
						.padding()
						.background(Color.secondary.opacity(0.15), in: .circle)
					Text("Photos")
						.font(.caption)
				}
			}
			.buttonStyle(.plain)
		}
		.frame(maxWidth: .infinity, alignment: .leading)
	}
}

// MARK: - Messages

struct ChatMessagesView: View {
	let currentUser: User
	let messages: [Message]
	var onRetry: (String) -> Void = { _ in }
	var onDiscard: (String) -> Void = { _ in }

	var body: some View {
		ScrollViewReader { proxy in
			ScrollView {
				LazyVStack(spacing: 2) {
					ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
						let previous = index > 0 ? messages[index - 1] : nil
						let next = index + 1 < messages.count ? messages[index + 1] : nil
						if startsNewDay(message, after: previous) {
							Text(message.date.formatted(.dateTime.weekday(.wide).day().month()))
								.font(.caption.weight(.medium))
								.foregroundStyle(.secondary)
								.padding(.vertical, 12)
						}
						let isMine = message.sender.id == currentUser.id
						HStack {
							if isMine { Spacer(minLength: 48) }
							MessageRow(
								currentUser: currentUser,
								message: message,
								showsTimestamp: isLastInGroup(message, next: next),
								onRetry: { onRetry(message.id) },
								onDiscard: { onDiscard(message.id) }
							)
							if !isMine { Spacer(minLength: 48) }
						}
						.padding(.top, isFirstInGroup(message, previous: previous) ? 8 : 0)
						.id(message.id)
						.transition(.asymmetric(
							insertion: .move(edge: .bottom).combined(with: .opacity),
							removal: .opacity
						))
					}
				}
				.padding(.horizontal)
				.animation(.snappy, value: messages.map(\.id))
			}
			.scrollDismissesKeyboard(.interactively)
			.defaultScrollAnchor(.bottom)
			.onChange(of: messages.last?.id) { _, _ in
				scrollToBottom(proxy)
			}
		}
	}

	/// Messages from the same sender within two minutes are grouped visually.
	private func sameGroup(_ a: Message, _ b: Message) -> Bool {
		a.sender.id == b.sender.id && abs(a.date.timeIntervalSince(b.date)) < 120
	}

	private func isFirstInGroup(_ message: Message, previous: Message?) -> Bool {
		guard let previous else { return true }
		return !sameGroup(previous, message)
	}

	private func isLastInGroup(_ message: Message, next: Message?) -> Bool {
		guard let next else { return true }
		return !sameGroup(message, next) || message.status != .sent
	}

	private func startsNewDay(_ message: Message, after previous: Message?) -> Bool {
		guard let previous else { return true }
		return !Calendar.current.isDate(previous.date, inSameDayAs: message.date)
	}

	private func scrollToBottom(_ proxy: ScrollViewProxy) {
		guard let last = messages.last else { return }
		withAnimation {
			proxy.scrollTo(last.id, anchor: .bottom)
		}
	}
}

struct MessageRow: View {
	let currentUser: User
	let message: Message
	var showsTimestamp = true
	var onRetry: () -> Void = { }
	var onDiscard: () -> Void = { }

	private var isMessageMine: Bool {
		currentUser.id == message.sender.id
	}
	
	var body: some View {
		HStack(alignment: .center, spacing: 6) {
			if message.status == .failed {
				Button("Retry", systemImage: "arrow.clockwise.circle.fill", action: onRetry)
					.labelStyle(.iconOnly)
					.font(.title3)
					.foregroundStyle(.red)
			}
			VStack(alignment: isMessageMine ? .trailing : .leading, spacing: 3) {
				bubble
					.opacity(message.status == .sending ? 0.7 : 1)
					.contextMenu { contextMenu }
				if showsTimestamp {
					footer
				}
			}
		}
	}

	@ViewBuilder
	private var bubble: some View {
		switch message.content {
		case .text(let text):
			Text(text)
				.padding(.horizontal, 14)
				.padding(.vertical, 9)
				.foregroundStyle(isMessageMine ? .white : .primary)
				.background(
					isMessageMine ? AnyShapeStyle(Color.accentColor.gradient) : AnyShapeStyle(Color.secondary.opacity(0.15)),
					in: .rect(cornerRadius: 18)
				)
		case .docs(let images):
			imageView(images)
		case .undecryptable(let reason):
			Label {
				VStack(alignment: .leading, spacing: 2) {
					Text("Can't decrypt this message")
						.font(.subheadline.weight(.medium))
					Text(reason)
						.font(.caption)
						.foregroundStyle(.secondary)
				}
			} icon: {
				Image(systemName: "lock.trianglebadge.exclamationmark")
					.foregroundStyle(.orange)
			}
			.padding(.horizontal, 14)
			.padding(.vertical, 9)
			.background(Color.orange.opacity(0.1), in: .rect(cornerRadius: 18))
			.overlay {
				RoundedRectangle(cornerRadius: 18)
					.strokeBorder(Color.orange.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [4]))
			}
		}
	}

	private var footer: some View {
		HStack(spacing: 4) {
			Text(message.date, format: .dateTime.hour().minute())
			if isMessageMine {
				switch message.status {
				case .sending:
					Image(systemName: "clock")
				case .failed:
					Text("Not sent")
						.foregroundStyle(.red)
				case .sent:
					Image(systemName: message.isRead ? "checkmark.circle.fill" : "checkmark")
				}
			}
		}
		.font(.caption2)
		.foregroundStyle(.secondary)
		.padding(.horizontal, 4)
	}

	@ViewBuilder
	private var contextMenu: some View {
		if case .text(let text) = message.content {
			Button("Copy", systemImage: "doc.on.doc") {
				UIPasteboard.general.string = text
			}
		}
		if message.status == .failed {
			Button("Retry", systemImage: "arrow.clockwise", action: onRetry)
			Button("Delete", systemImage: "trash", role: .destructive, action: onDiscard)
		}
	}

	@ViewBuilder
	func imageView(_ urls: [String]) -> some View {
		let columns = urls.count == 1 ? [GridItem(.fixed(200))] : [GridItem(.fixed(99), spacing: 2), GridItem(.fixed(99), spacing: 2)]
		LazyVGrid(columns: columns, spacing: 2) {
			ForEach(urls, id: \.self) { url in
				AsyncImage(url: URL(string: url)) { phase in
					switch phase {
					case .success(let image):
						image.resizable().scaledToFill()
					default:
						Color.secondary.opacity(0.2)
							.overlay {
								Image(systemName: "photo")
									.foregroundStyle(.secondary)
							}
					}
				}
				.frame(height: urls.count == 1 ? 200 : 99)
				.clipped()
			}
		}
		.clipShape(.rect(cornerRadius: 16))
	}
}

#if DEBUG
#Preview("Message Row") {
	MessageRow(
		currentUser: .user1,
		message: Message.mocks.first!
	)
}

#Preview("Chat") {
	NavigationStack {
		ChatDetailsView(
			currentUser: .user1,
			chat: Chat.mocks.first!,
			identity: .generate()
		)
	}
}
#endif
