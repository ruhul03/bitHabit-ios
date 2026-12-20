import Foundation

struct APIConfig: Codable, Equatable {
    var scriptURL: String
    var apiToken: String

    var isValid: Bool {
        !scriptURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !apiToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        URL(string: scriptURL.trimmingCharacters(in: .whitespacesAndNewlines)) != nil
    }
}

enum SheetsAPIError: LocalizedError {
    case invalidConfiguration
    case badResponse(String)
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            return "Google Apps Script URL and API Token are not configured yet."
        case .badResponse(let msg):
            return "Invalid server response: \(msg)"
        case .serverError(let msg):
            return msg
        }
    }
}

private struct APIEnvelope<T: Decodable>: Decodable {
    let ok: Bool
    let data: T?
    let error: String?
}

private struct GenericAck: Decodable {
    let id: String?
    let updated: Int?
    let deleted: String?
    let count: Int?
}

private struct IncrementAck: Decodable {
    let habitId: String
    let date: String
    let value: Double
}

private struct PingAck: Decodable {
    let timestamp: String?
}

struct SheetsClient {
    let config: APIConfig

    func ping() async throws -> String {
        guard config.isValid,
              var components = URLComponents(string: config.scriptURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw SheetsAPIError.invalidConfiguration
        }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "action", value: "ping"))
        items.append(URLQueryItem(name: "token", value: trimmedToken))
        components.queryItems = items

        guard let url = components.url else { throw SheetsAPIError.invalidConfiguration }
        let (data, response) = try await URLSession.shared.data(from: url)
        try validateHTTP(response, data: data)
        let decoded = try JSONDecoder().decode(APIEnvelope<PingAck>.self, from: data)
        guard decoded.ok else {
            throw SheetsAPIError.serverError(decoded.error ?? "Ping failed.")
        }
        return decoded.data?.timestamp ?? "OK"
    }

    func bootstrap() async throws -> BootstrapPayload {
        guard config.isValid,
              var components = URLComponents(string: config.scriptURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw SheetsAPIError.invalidConfiguration
        }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "action", value: "bootstrap"))
        items.append(URLQueryItem(name: "token", value: config.apiToken.trimmingCharacters(in: .whitespacesAndNewlines)))
        components.queryItems = items

        guard let url = components.url else {
            throw SheetsAPIError.invalidConfiguration
        }

        let (data, response) = try await URLSession.shared.data(from: url)
        try validateHTTP(response, data: data)
        let decoded = try JSONDecoder().decode(APIEnvelope<BootstrapPayload>.self, from: data)
        guard decoded.ok, let payload = decoded.data else {
            throw SheetsAPIError.serverError(decoded.error ?? "Failed to load data from Google Sheets.")
        }
        return payload
    }

    func upsertHabit(_ habit: Habit) async throws {
        struct Payload: Encodable {
            let token: String
            let action = "upsertHabit"
            let habit: Habit
        }
        let _: GenericAck = try await post(Payload(token: trimmedToken, habit: habit))
    }

    func reorderHabits(orderedIds: [String]) async throws {
        struct Payload: Encodable {
            let token: String
            let action = "reorderHabits"
            let orderedIds: [String]
        }
        let _: GenericAck = try await post(Payload(token: trimmedToken, orderedIds: orderedIds))
    }

    func archiveHabit(habitId: String, isArchived: Bool) async throws {
        struct Payload: Encodable {
            let token: String
            let action = "archiveHabit"
            let habitId: String
            let isArchived: Bool
        }
        let _: GenericAck = try await post(Payload(token: trimmedToken, habitId: habitId, isArchived: isArchived))
    }

    func deleteHabit(habitId: String) async throws {
        struct Payload: Encodable {
            let token: String
            let action = "deleteHabit"
            let habitId: String
        }
        let _: GenericAck = try await post(Payload(token: trimmedToken, habitId: habitId))
    }

    func upsertLog(_ log: HabitLog) async throws {
        struct Payload: Encodable {
            let token: String
            let action = "upsertLog"
            let log: HabitLog
        }
        let _: GenericAck = try await post(Payload(token: trimmedToken, log: log))
    }

    func batchUpsertLogs(_ logs: [HabitLog]) async throws {
        guard !logs.isEmpty else { return }
        struct Payload: Encodable {
            let token: String
            let action = "batchUpsertLogs"
            let logs: [HabitLog]
        }
        let _: GenericAck = try await post(Payload(token: trimmedToken, logs: logs))
    }

    @discardableResult
    func incrementLog(habitId: String, date: String, delta: Double) async throws -> Double {
        struct Payload: Encodable {
            let token: String
            let action = "incrementLog"
            let habitId: String
            let date: String
            let delta: Double
        }
        let ack: IncrementAck = try await post(Payload(token: trimmedToken, habitId: habitId, date: date, delta: delta))
        return ack.value
    }

    func updateSettings(_ settings: AppSettings) async throws {
        struct Payload: Encodable {
            let token: String
            let action = "updateSettings"
            let settings: AppSettings
        }
        let _: AppSettings = try await post(Payload(token: trimmedToken, settings: settings))
    }

    private var trimmedToken: String {
        config.apiToken.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func post<Body: Encodable, Result: Decodable>(_ body: Body) async throws -> Result {
        guard config.isValid,
              let url = URL(string: config.scriptURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw SheetsAPIError.invalidConfiguration
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(response, data: data)
        let decoded = try JSONDecoder().decode(APIEnvelope<Result>.self, from: data)
        guard decoded.ok, let payload = decoded.data else {
            throw SheetsAPIError.serverError(decoded.error ?? "Google Sheets request failed.")
        }
        return payload
    }

    private func validateHTTP(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw SheetsAPIError.badResponse("No HTTP response")
        }
        guard (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? ""
            throw SheetsAPIError.badResponse("HTTP \(http.statusCode): \(bodyText.prefix(180))")
        }
    }
}
