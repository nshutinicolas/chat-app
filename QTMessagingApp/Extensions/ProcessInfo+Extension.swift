//
//  ProcessInfo+Extension.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 23/10/2026.
//

import Foundation

extension ProcessInfo {
	/// Returns `true` if the current process is running inside an Xcode SwiftUI Preview canvas.
	static var isSwiftUIPreview: Bool {
		processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
	}
}
