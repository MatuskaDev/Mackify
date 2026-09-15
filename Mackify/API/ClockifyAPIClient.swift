//
//  ClockifyAPIClient.swift
//  ClockifyApp
//
//  Created by Lukáš Matuška on 11.02.2026.
//

import Foundation

enum ClockifyAPIError: LocalizedError {
    case invalidURL
    case unauthorized
    case networkError(Error)
    case decodingError(Error)
    case serverError(statusCode: Int, message: String?)
    case noAPIKey

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid API URL"
        case .unauthorized:
            return "Unauthorized. Please check your API key in Settings."
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .decodingError(let error):
            return "Failed to parse response: \(error.localizedDescription)"
        case .serverError(let statusCode, let message):
            return "Server error (\(statusCode)): \(message ?? "Unknown error")"
        case .noAPIKey:
            return "No API key found. Please add your API key in Settings."
        }
    }
}

protocol ClockifyAPIClientProtocol {
    func getCurrentUser() async throws -> ClockifyUser
    func getWorkspaces() async throws -> [ClockifyWorkspace]
    func getProjects(workspaceId: String) async throws -> [ClockifyProject]
    func getCurrentTimer(workspaceId: String, userId: String) async throws -> ClockifyTimeEntry?
    func getTimeEntries(workspaceId: String, userId: String, pageSize: Int) async throws -> [ClockifyTimeEntry]
    func startTimeEntry(workspaceId: String, userId: String, description: String, projectId: String?, billable: Bool) async throws -> ClockifyTimeEntry
    func stopTimeEntry(workspaceId: String, userId: String, timeEntryId: String) async throws -> ClockifyTimeEntry
    func updateTimeEntry(workspaceId: String, userId: String, timeEntryId: String, description: String, projectId: String?, billable: Bool, start: Date) async throws -> ClockifyTimeEntry
}

final class ClockifyAPIClient: ClockifyAPIClientProtocol {
    private let baseURL = "https://api.clockify.me/api/v1"
    private let session: URLSession
    private let keychainManager: KeychainManager

    init(keychainManager: KeychainManager = .shared, session: URLSession = .shared) {
        self.keychainManager = keychainManager
        self.session = session
    }

    // MARK: - Private Helpers

    private func makeRequest(
        path: String,
        method: String = "GET",
        body: Encodable? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        guard let apiKey = keychainManager.getAPIKey() else {
            throw ClockifyAPIError.noAPIKey
        }

        guard let url = URL(string: baseURL + path) else {
            throw ClockifyAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(apiKey, forHTTPHeaderField: "X-Api-Key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        if let body = body {
            let encoder = JSONEncoder()
            // Clockify API uses camelCase, not snake_case
            request.httpBody = try encoder.encode(body)
        }

        do {
            let (data, response) = try await session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                throw ClockifyAPIError.networkError(URLError(.badServerResponse))
            }

            switch httpResponse.statusCode {
            case 200...299:
                return (data, httpResponse)
            case 401:
                throw ClockifyAPIError.unauthorized
            default:
                let message = String(data: data, encoding: .utf8)
                throw ClockifyAPIError.serverError(statusCode: httpResponse.statusCode, message: message)
            }
        } catch let error as ClockifyAPIError {
            throw error
        } catch {
            throw ClockifyAPIError.networkError(error)
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        // Clockify API uses camelCase, not snake_case

        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw ClockifyAPIError.decodingError(error)
        }
    }

    // MARK: - API Methods

    func getCurrentUser() async throws -> ClockifyUser {
        let (data, _) = try await makeRequest(path: "/user")
        return try decode(ClockifyUser.self, from: data)
    }

    func getWorkspaces() async throws -> [ClockifyWorkspace] {
        let (data, _) = try await makeRequest(path: "/workspaces")
        return try decode([ClockifyWorkspace].self, from: data)
    }

    func getProjects(workspaceId: String) async throws -> [ClockifyProject] {
        let (data, _) = try await makeRequest(path: "/workspaces/\(workspaceId)/projects")
        return try decode([ClockifyProject].self, from: data)
    }

    func getCurrentTimer(workspaceId: String, userId: String) async throws -> ClockifyTimeEntry? {
        // Correct endpoint: Use query parameter in-progress=true
        let (data, _) = try await makeRequest(
            path: "/workspaces/\(workspaceId)/user/\(userId)/time-entries?in-progress=true"
        )

        // The endpoint returns an array, get the first item if it exists
        if data.isEmpty || String(data: data, encoding: .utf8) == "null" || String(data: data, encoding: .utf8) == "[]" {
            return nil
        }

        // Response is an array, we want the first item
        let entries = try decode([ClockifyTimeEntry].self, from: data)
        return entries.first
    }

    func getTimeEntries(
        workspaceId: String,
        userId: String,
        pageSize: Int = 50
    ) async throws -> [ClockifyTimeEntry] {
        let (data, _) = try await makeRequest(
            path: "/workspaces/\(workspaceId)/user/\(userId)/time-entries?page-size=\(pageSize)"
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
        let request = StartTimeEntryRequest(
            description: description,
            projectId: projectId,
            billable: billable
        )

        let (data, _) = try await makeRequest(
            path: "/workspaces/\(workspaceId)/user/\(userId)/time-entries",
            method: "POST",
            body: request
        )

        return try decode(ClockifyTimeEntry.self, from: data)
    }

    func stopTimeEntry(
        workspaceId: String,
        userId: String,
        timeEntryId: String
    ) async throws -> ClockifyTimeEntry {
        let request = StopTimeEntryRequest()

        // CORRECT endpoint: PATCH to user's time-entries collection (stops currently running timer)
        // Note: timeEntryId parameter is not used in path - endpoint stops the running timer automatically
        let (data, _) = try await makeRequest(
            path: "/workspaces/\(workspaceId)/user/\(userId)/time-entries",
            method: "PATCH",
            body: request
        )

        return try decode(ClockifyTimeEntry.self, from: data)
    }

    func updateTimeEntry(
        workspaceId: String,
        userId: String,
        timeEntryId: String,
        description: String,
        projectId: String?,
        billable: Bool,
        start: Date
    ) async throws -> ClockifyTimeEntry {
        let request = UpdateTimeEntryRequest(
            start: ISO8601DateFormatter().string(from: start),
            description: description,
            projectId: projectId,
            billable: billable
        )

        let (data, _) = try await makeRequest(
            path: "/workspaces/\(workspaceId)/user/\(userId)/time-entries/\(timeEntryId)",
            method: "PUT",
            body: request
        )

        return try decode(ClockifyTimeEntry.self, from: data)
    }
}
