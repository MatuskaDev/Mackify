//
//  ClockifyAPIClient.swift
//  Mackify
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation

enum ClockifyAPIError: LocalizedError {
    case invalidURL
    case unauthorized
    case notFound
    case networkError(Error)
    case decodingError(Error)
    case serverError(statusCode: Int, message: String?)
    case noAPIKey
    case notConfigured

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid API URL"
        case .unauthorized:
            return "Unauthorized. Please check your API key in Settings."
        case .notFound:
            return "The requested item was not found."
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .decodingError(let error):
            return "Failed to parse response: \(error.localizedDescription)"
        case .serverError(let statusCode, let message):
            return "Server error (\(statusCode)): \(message ?? "Unknown error")"
        case .noAPIKey:
            return "No API key found. Please add your API key in Settings."
        case .notConfigured:
            return "Mackify isn't connected to Clockify yet. Open Settings to add your API key."
        }
    }

    /// Whether the error means the device couldn't reach Clockify at all.
    var isConnectivityError: Bool {
        if case .networkError = self { return true }
        return false
    }
}

protocol ClockifyAPIClientProtocol {
    func getCurrentUser(apiKey: String?) async throws -> ClockifyUser
    func getWorkspaces() async throws -> [ClockifyWorkspace]
    func getProjects(workspaceId: String) async throws -> [ClockifyProject]
    func getCurrentTimer(workspaceId: String, userId: String) async throws -> ClockifyTimeEntry?
    func getTimeEntries(workspaceId: String, userId: String, pageSize: Int) async throws -> [ClockifyTimeEntry]
    func startTimeEntry(workspaceId: String, userId: String, description: String, projectId: String?, billable: Bool) async throws -> ClockifyTimeEntry
    func stopRunningTimeEntry(workspaceId: String, userId: String) async throws -> ClockifyTimeEntry
}

extension ClockifyAPIClientProtocol {
    func getCurrentUser() async throws -> ClockifyUser {
        try await getCurrentUser(apiKey: nil)
    }
}

final class ClockifyAPIClient: ClockifyAPIClientProtocol {
    private let baseURL = URL(string: "https://api.clockify.me/api/v1")!
    private let session: URLSession
    private let keychainManager: KeychainManager

    init(keychainManager: KeychainManager = .shared, session: URLSession = .shared) {
        self.keychainManager = keychainManager
        self.session = session
    }

    // MARK: - Private Helpers

    private func makeRequest(
        path: String,
        query: [URLQueryItem] = [],
        method: String = "GET",
        body: (any Encodable)? = nil,
        apiKey overrideKey: String? = nil
    ) async throws -> Data {
        guard let apiKey = overrideKey ?? keychainManager.getAPIKey(), !apiKey.isEmpty else {
            throw ClockifyAPIError.noAPIKey
        }

        guard var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false) else {
            throw ClockifyAPIError.invalidURL
        }
        if !query.isEmpty {
            components.queryItems = query
        }
        guard let url = components.url else {
            throw ClockifyAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let body {
            // Clockify uses camelCase keys, which matches the default encoder.
            request.httpBody = try JSONEncoder().encode(body)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw ClockifyAPIError.networkError(error)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ClockifyAPIError.networkError(URLError(.badServerResponse))
        }

        switch httpResponse.statusCode {
        case 200...299:
            return data
        case 401, 403:
            throw ClockifyAPIError.unauthorized
        case 404:
            throw ClockifyAPIError.notFound
        default:
            throw ClockifyAPIError.serverError(
                statusCode: httpResponse.statusCode,
                message: Self.errorMessage(from: data)
            )
        }
    }

    /// Clockify error bodies look like `{"message": "...", "code": 501}`.
    private static func errorMessage(from data: Data) -> String? {
        struct ErrorBody: Decodable { let message: String? }
        if let body = try? JSONDecoder().decode(ErrorBody.self, from: data), let message = body.message {
            return message
        }
        return String(data: data, encoding: .utf8)
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw ClockifyAPIError.decodingError(error)
        }
    }

    // MARK: - API Methods

    func getCurrentUser(apiKey: String? = nil) async throws -> ClockifyUser {
        let data = try await makeRequest(path: "user", apiKey: apiKey)
        return try decode(ClockifyUser.self, from: data)
    }

    func getWorkspaces() async throws -> [ClockifyWorkspace] {
        let data = try await makeRequest(path: "workspaces")
        return try decode([ClockifyWorkspace].self, from: data)
    }

    func getProjects(workspaceId: String) async throws -> [ClockifyProject] {
        // The endpoint is paginated (50 items by default), so walk every page.
        let pageSize = 200
        var page = 1
        var projects: [ClockifyProject] = []

        while true {
            let data = try await makeRequest(
                path: "workspaces/\(workspaceId)/projects",
                query: [
                    URLQueryItem(name: "page", value: String(page)),
                    URLQueryItem(name: "page-size", value: String(pageSize))
                ]
            )
            let batch = try decode([ClockifyProject].self, from: data)
            projects.append(contentsOf: batch)

            if batch.count < pageSize { break }
            page += 1
        }

        return projects
    }

    func getCurrentTimer(workspaceId: String, userId: String) async throws -> ClockifyTimeEntry? {
        let data = try await makeRequest(
            path: "workspaces/\(workspaceId)/user/\(userId)/time-entries",
            query: [URLQueryItem(name: "in-progress", value: "true")]
        )

        // The endpoint returns an array (possibly empty) of running entries.
        return try decode([ClockifyTimeEntry].self, from: data).first
    }

    func getTimeEntries(
        workspaceId: String,
        userId: String,
        pageSize: Int = 50
    ) async throws -> [ClockifyTimeEntry] {
        let data = try await makeRequest(
            path: "workspaces/\(workspaceId)/user/\(userId)/time-entries",
            query: [URLQueryItem(name: "page-size", value: String(pageSize))]
        )
        return try decode([ClockifyTimeEntry].self, from: data)
    }

    func startTimeEntry(
        workspaceId: String,
        userId: String,
        description: String,
        projectId: String?,
        billable: Bool = false
    ) async throws -> ClockifyTimeEntry {
        let data = try await makeRequest(
            path: "workspaces/\(workspaceId)/user/\(userId)/time-entries",
            method: "POST",
            body: StartTimeEntryRequest(description: description, projectId: projectId, billable: billable)
        )
        return try decode(ClockifyTimeEntry.self, from: data)
    }

    /// Stops whichever timer is currently running for the user.
    /// Throws `ClockifyAPIError.notFound` when nothing is running.
    func stopRunningTimeEntry(workspaceId: String, userId: String) async throws -> ClockifyTimeEntry {
        let data = try await makeRequest(
            path: "workspaces/\(workspaceId)/user/\(userId)/time-entries",
            method: "PATCH",
            body: StopTimeEntryRequest()
        )
        return try decode(ClockifyTimeEntry.self, from: data)
    }
}
