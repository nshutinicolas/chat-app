//
//  AvatarView.swift
//  QTMessagingApp
//

import SwiftUI

/// Circle with the person's initials on a colour derived from their name,
/// so the same person always gets the same colour on every device.
struct AvatarView: View {
	let name: String
	var size: CGFloat = 48

	private static let palette: [Color] = [.blue, .indigo, .purple, .pink, .orange, .teal, .green, .mint, .cyan, .brown]

	private var initials: String {
		let words = name.split(whereSeparator: { $0 == " " || $0 == "_" || $0 == "-" || $0 == "." })
		let letters = words.prefix(2).compactMap(\.first)
		let result = letters.isEmpty ? String(name.prefix(1)) : String(letters)
		return result.uppercased()
	}

	private var color: Color {
		// Stable across launches (unlike `hashValue`).
		let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
		return Self.palette[sum % Self.palette.count]
	}

	var body: some View {
		Circle()
			.fill(color.gradient)
			.frame(width: size, height: size)
			.overlay {
				Text(initials)
					.font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
					.foregroundStyle(.white)
			}
			.accessibilityHidden(true)
	}
}

#Preview {
	HStack {
		AvatarView(name: "Nicolas Musoni")
		AvatarView(name: "alice")
		AvatarView(name: "Bob_the.builder", size: 32)
	}
}
