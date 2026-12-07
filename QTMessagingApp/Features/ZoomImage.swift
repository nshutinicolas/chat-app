//
//  ZoomImage.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 07/10/2026.
//

import Foundation
import SwiftUI

struct ZoomableImage: Identifiable, Equatable {
	let id = UUID()
	let url: String
}

struct ZoomImage: View {
	var body: some View {
		VStack {
			RoundedRectangle(cornerRadius: 12)
				.fill(Color.blue)
				.frame(width: 200, height: 200)
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		// Should be anchored on the contentView
		.overlay {
			
		}
		.overlayPreferenceValue(OverlayOffsetKey.self) { value in
			
		}
	}
}

struct OverlayOffsetKey: PreferenceKey {
	static var defaultValue: [String: Anchor<CGRect>] = [:]
	static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
		value.merge(nextValue()) { $1 }
	}
}

#Preview("Zoom") {
	ZoomImage()
}

struct CarouselImageView: View {
	@State private var cardSize: CGSize = .zero
	var body: some View {
		VStack {
			ScrollView(.horizontal) {
				LazyHStack {
					ForEach(1...10, id: \.self) { num in
						RoundedRectangle(cornerRadius: 12)
							.stroke(lineWidth: 2)
							.background()
							.frame(width: cardSize.width, height: 200)
							.overlay {
								Text(num, format: .number)
									.font(.largeTitle)
									.padding()
							}
					}
				}
				.padding(.leading)
				.scrollTargetLayout()
				.scrollClipDisabled()
			}
			.onGeometryChange(for: CGSize.self, of: { proxy in
				proxy.size
			}, action: { size in
				self.cardSize = size
			})
			.scrollIndicators(.hidden)
			.scrollTargetBehavior(.paging)
		}
		.background(Color.black)
	}
}

#Preview("Carousel") {
	CarouselImageView()
}
