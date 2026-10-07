//
//  ContentView.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import SwiftUI

struct ContentView: View {
	@Environment(InitialAppState.self) private var initialState
	@Environment(Coordinator.self) private var coordinator
	init() { }
	
    var body: some View {
		@Bindable var bindableCoordinator = coordinator
		NavigationStack(path: $bindableCoordinator.path) {
			switch initialState.appLoadingState {
			case .loading:
				ProgressView("App loading...")
			case .loaded:
				if let userInfo = initialState.user, let identity = initialState.identity {
					ChatListView(currentUser: userInfo, identity: identity)
				} else {
					UserNameView()
				}
			}
		}
    }
}

#Preview {
    ContentView()
}
