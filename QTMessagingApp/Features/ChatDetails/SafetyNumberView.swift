//
//  SafetyNumberView.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import SwiftUI

//  Lets two people confirm, out of band, that the server didn't swap their keys.
struct SafetyNumberView: View {
	@Environment(\.dismiss) private var dismiss
	let me: User
	let other: User
	let trustStatus: TrustStatus
	let isVerified: Bool
	let onSetVerified: (Bool) -> Void
	let onAcceptNewKeys: () -> Void

	private var groups: [String] {
		Fingerprint.safetyNumber(
			Fingerprint.data(identityKey: me.identityKey, signingKey: me.signingKey),
			Fingerprint.data(identityKey: other.identityKey, signingKey: other.signingKey)
		)
	}

	var body: some View {
		NavigationStack {
			ScrollView {
				VStack(spacing: 24) {
					header
					if trustStatus == .changed {
						changedWarning
					}
					numberGrid
					Text("Compare these numbers with \(other.username) in person or on a call. If they match on both phones, nobody — not even the server — is reading your messages.")
						.font(.footnote)
						.foregroundStyle(.secondary)
						.multilineTextAlignment(.center)
					actions
				}
				.padding()
			}
			.navigationTitle("Safety number")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .confirmationAction) {
					Button("Done") { dismiss() }
				}
			}
		}
	}

	private var header: some View {
		VStack(spacing: 8) {
			ZStack(alignment: .bottomTrailing) {
				AvatarView(name: other.username, size: 72)
				Image(systemName: statusSymbol)
					.font(.title2)
					.foregroundStyle(.white, statusColor)
					.background(Circle().fill(.background).padding(2))
			}
			Text(other.username)
				.font(.title2.bold())
			Label(statusText, systemImage: "lock.fill")
				.font(.subheadline)
				.foregroundStyle(.secondary)
		}
	}

	private var changedWarning: some View {
		Label {
			Text("\(other.username)'s security keys changed. This happens when they reinstall the app, but it can also mean someone is intercepting the chat. Messages are paused until you check the new safety number.")
		} icon: {
			Image(systemName: "exclamationmark.triangle.fill")
				.foregroundStyle(.orange)
		}
		.font(.callout)
		.padding()
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(Color.orange.opacity(0.12), in: .rect(cornerRadius: 12))
	}

	private var numberGrid: some View {
		Grid(horizontalSpacing: 20, verticalSpacing: 12) {
			ForEach(0..<2, id: \.self) { row in
				GridRow {
					ForEach(0..<4, id: \.self) { column in
						Text(groups[row * 4 + column])
					}
				}
			}
		}
		.font(.system(.title3, design: .monospaced).weight(.medium))
		.padding()
		.frame(maxWidth: .infinity)
		.background(Color.secondary.opacity(0.1), in: .rect(cornerRadius: 16))
		.textSelection(.enabled)
		.accessibilityElement(children: .combine)
		.accessibilityLabel("Safety number \(groups.joined(separator: " "))")
	}

	@ViewBuilder
	private var actions: some View {
		if trustStatus == .changed {
			Button {
				onAcceptNewKeys()
			} label: {
				Text("Numbers match — trust new keys")
					.frame(maxWidth: .infinity)
			}
			.buttonStyle(.borderedProminent)
			.controlSize(.large)
		} else {
			Button {
				onSetVerified(!isVerified)
			} label: {
				Label(isVerified ? "Clear verification" : "Mark as verified",
					  systemImage: isVerified ? "xmark.shield" : "checkmark.shield")
					.frame(maxWidth: .infinity)
			}
			.buttonStyle(.borderedProminent)
			.tint(isVerified ? .gray : .green)
			.controlSize(.large)
		}
		ShareLink(item: "My safety number with \(other.username): \(groups.joined(separator: " "))") {
			Label("Share safety number", systemImage: "square.and.arrow.up")
		}
		.font(.subheadline)
	}

	private var statusSymbol: String {
		switch trustStatus {
		case .changed: "exclamationmark.shield.fill"
		case _ where isVerified: "checkmark.shield.fill"
		default: "lock.shield.fill"
		}
	}

	private var statusColor: Color {
		switch trustStatus {
		case .changed: .orange
		case _ where isVerified: .green
		default: .blue
		}
	}

	private var statusText: String {
		switch trustStatus {
		case .changed: "Keys changed"
		case _ where isVerified: "Verified · end-to-end encrypted"
		default: "End-to-end encrypted · not verified"
		}
	}
}

#Preview {
	SafetyNumberView(
		me: .user1,
		other: .user2,
		trustStatus: .trusted,
		isVerified: false,
		onSetVerified: { _ in },
		onAcceptNewKeys: { }
	)
}
