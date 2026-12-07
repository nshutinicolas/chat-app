//
//  LocalProperties.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 24/09/2026.
//

import Foundation
import SwiftUI

@propertyWrapper
struct LocalProperties<Value>: DynamicProperty {
	private let userDefault = UserDefaults.standard
	let key: Key
	
	init(_ key: Key) {
		self.key = key
	}
	
	var wrappedValue: Value? {
		get {
			getValue(for: key)
		} nonmutating set {
			setValue(newValue, for: key)
		}
	}
	
	var projectedValue: Binding<Value?> {
		return .init(
			get: { self.wrappedValue },
			set: { self.wrappedValue = $0 }
		)
	}
}

/**
 @frozen @propertyWrapper public struct AppStorage<Value> : DynamicProperty {
 
 public var wrappedValue: Value { get nonmutating set }
 
 public var projectedValue: Binding<Value> { get }
 }
 */

private extension LocalProperties {
	func getValue<T>(for key: Key) -> T? {
		userDefault.object(forKey: key.rawValue) as? T
	}
	
	func setValue(_ value: Any?, for key: Key) {
		userDefault.set(value, forKey: key.rawValue)
	}
}

extension LocalProperties {
	enum Key: String {
		case userName
		case userId
		case storageKey
		case serverURL
	}
}
