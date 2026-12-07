//
//  UserNameView.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import SwiftUI

struct UserNameView: View {
	@Environment(InitialAppState.self) private var initialAppState
	@LocalProperties<String>(.serverURL) private var serverURL
	@State private var viewModel = ViewModel()
	
	init() { }
	
    var body: some View {
		@Bindable var viewModel = viewModel
		VStack(spacing: 12) {
			Image(systemName: "lock.shield.fill")
				.font(.system(size: 56))
				.foregroundStyle(Color.accentColor.gradient)
				.padding(.top)
			Text("Welcome to Chat")
				.font(.largeTitle.bold())
			Text("Private by design: your keys are created on this phone and never leave it.")
				.font(.subheadline)
				.foregroundStyle(.secondary)
				.multilineTextAlignment(.center)
				.padding(.bottom)
			VStack(alignment: .leading) {
				Text("To get started, let us know who you are")
				Text("Find something unique that you are happy with")
			}
			.frame(maxWidth: .infinity, alignment: .leading)
			.fixedSize(horizontal: false, vertical: true)
			TextField("Enter your name", text: $viewModel.username)
				.textContentType(.username)
				.textInputAutocapitalization(.never)
				.autocorrectionDisabled()
				.submitLabel(.go)
				.font(.body)
				.padding(.vertical, 12)
				.padding(.horizontal, 8)
				.overlay {
					RoundedRectangle(cornerRadius: 12)
						.stroke(Color.gray, lineWidth: 1)
				}
				.background()
				.clipShape(.rect(cornerRadius: 12))
			VStack(alignment: .leading, spacing: 6) {
				Text("Server endpoint")
					.font(.caption)
					.foregroundStyle(.secondary)
				TextField("http://127.0.0.1:8080", text: $viewModel.serverURLString)
					.textInputAutocapitalization(.never)
					.autocorrectionDisabled()
					.keyboardType(.URL)
					.font(.body)
					.padding(.vertical, 12)
					.padding(.horizontal, 8)
					.overlay {
						RoundedRectangle(cornerRadius: 12)
							.stroke(Color.gray, lineWidth: 1)
					}
			}
			if let errorMessage = viewModel.errorMessage {
				Text(errorMessage)
					.font(.footnote)
					.foregroundStyle(.red)
					.frame(maxWidth: .infinity, alignment: .leading)
			}
			Button("Confirm") {
				Task {
					guard viewModel.infoValid() else { return }
					await viewModel.signUp(using: initialAppState)
				}
			}
			.buttonStyle(.plain)
			.foregroundStyle(.white)
			.padding()
			.frame(maxWidth: .infinity)
			.background(Color.blue)
			.clipShape(.capsule)
			.disabled(!viewModel.canCreateUser)
			.overlay {
				if viewModel.isCreatingUser { ProgressView().tint(.white) }
			}
		}
		.padding()
		.onChange(of: viewModel.serverURLString) { oldValue, newValue in
			guard oldValue != newValue else { return }
			serverURL = newValue
		}
    }
}

extension UserNameView {
	@MainActor
	@Observable
	final class ViewModel {
		private let service = MessagingService.shared
		var username = ""
		var serverURLString = UserDefaults.standard.string(forKey: AppConfig.serverURLKey) ?? AppConfig.defaultServerURL
		private(set) var isCreatingUser = false
		var errorMessage: String?
		
		var canCreateUser: Bool {
			(3...32).contains(username.trimmingCharacters(in: .whitespacesAndNewlines).count) && !isCreatingUser
		}
		
		/// Validate data passed from the form
		func infoValid() -> Bool {
			let username = username.trimmingCharacters(in: .whitespacesAndNewlines)
			guard (3...32).contains(username.count) else {
				errorMessage = "Your name must be between 3 and 32 characters."
				return false
			}
			guard let endpoint = URL(string: serverURLString), endpoint.scheme == "http" || endpoint.scheme == "https" else {
				errorMessage = "Enter a valid http:// or https:// server endpoint."
				return false
			}
			
			isCreatingUser = true
			errorMessage = nil
			return true
		}
		
		func signUp(using appState: InitialAppState) async {
			defer { isCreatingUser = false }
			do {
				try await appState.signUp(username: username.trimmingCharacters(in: .whitespacesAndNewlines))
			} catch {
				errorMessage = error.localizedDescription
			}
		}
	}
}

#Preview {
	UserNameView()
}

// Local storage of the user info
import SwiftData
@Model
class UserInfo {
	var name: String
	var id: String
	var avator: String?
	
	init(name: String, id: String, avator: String? = nil) {
		self.name = name
		self.id = id
		self.avator = avator
	}
}
