//
//  Errors.swift
//  QTMessagingApp
//
//  Created by Musoni nshuti Nicolas on 05/10/2026.
//

import Foundation

enum ServiceError: Error {
	case invalidData
}

struct APIError: LocalizedError {
	let message: String
	var statusCode: Int? = nil
	var errorDescription: String? { message }
}

struct ServiceAPIError: LocalizedError {
	let message: String
	
	var errorDescription: String? { message }
}

struct ServerError: Decodable {
	let reason: String
}
