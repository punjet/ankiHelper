import Foundation

public struct TranslationRequest: Codable {
    public let text: String
    public let context: String?
    
    public init(text: String, context: String? = nil) {
        self.text = text
        self.context = context
    }
}

public struct TranslationResponse: Codable {
    public let translation: String
    public let contextTranslation: String?
    
    enum CodingKeys: String, CodingKey {
        case translation
        case contextTranslation = "context_translation"
    }
}

public struct GrammarRequest: Codable {
    public let text: String
    public let sourceUrl: String?
    
    enum CodingKeys: String, CodingKey {
        case text
        case sourceUrl = "source_url"
    }
    
    public init(text: String, sourceUrl: String? = nil) {
        self.text = text
        self.sourceUrl = sourceUrl
    }
}

public struct GrammarCard: Codable {
    public let type: String
    public let errorFragment: String
    public let front: String
    public let back: String
    public let ruleTag: String
    public let difficulty: String
    
    enum CodingKeys: String, CodingKey {
        case type
        case errorFragment = "error_fragment"
        case front
        case back
        case ruleTag = "rule_tag"
        case difficulty
    }
}

public struct GrammarResponse: Codable {
    public let errorsFound: Int
    public let textCorrected: String
    public let cardsAdded: Int
    public let cards: [GrammarCard]
    
    enum CodingKeys: String, CodingKey {
        case errorsFound = "errors_found"
        case textCorrected = "text_corrected"
        case cardsAdded = "cards_added"
        case cards
    }
}

public struct AddCardFields: Codable {
    public let word: String
    public let wordTranslation: String
    public let context: String
    public let contextTranslation: String
    
    enum CodingKeys: String, CodingKey {
        case word = "Word"
        case wordTranslation = "WordTranslation"
        case context = "Context"
        case contextTranslation = "ContextTranslation"
    }
}

public struct AddCardNote: Codable {
    public let deckName: String
    public let modelName: String
    public let fields: AddCardFields
}

public struct AddCardParams: Codable {
    public let note: AddCardNote
}

public struct AddCardRequest: Codable {
    public let action: String
    public let sourceUrl: String?
    public let params: AddCardParams
}

public struct AddCardResponse: Codable {
    public let status: String
}

public enum AnkiClientError: Error, Equatable {
    case invalidURL
    case invalidResponse
    case badStatusCode(Int)
}

public class AnkiClient {
    private let urlSession: URLSession
    private let apiKey: String
    private let baseURL: String
    
    public init(apiKey: String, baseURL: String = "http://localhost:5005", urlSession: URLSession = .shared) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.urlSession = urlSession
    }
    
    private func makeRequest<T: Codable>(endpoint: String, payload: T) throws -> URLRequest {
        guard let url = URL(string: "\(baseURL)\(endpoint)") else {
            throw AnkiClientError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue(apiKey, forHTTPHeaderField: "X-API-Key")
        
        let encoder = JSONEncoder()
        request.httpBody = try encoder.encode(payload)
        
        return request
    }
    
    public func translateWord(text: String, context: String?) async throws -> TranslationResponse {
        let requestPayload = TranslationRequest(text: text, context: context)
        let request = try makeRequest(endpoint: "/translate", payload: requestPayload)
        logToFile("[translateWord] POST \(request.url?.absoluteString ?? "?")")
        
        let (data, response) = try await urlSession.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AnkiClientError.invalidResponse
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "<non-utf8>"
            logToFile("[translateWord] HTTP \(httpResponse.statusCode) — \(body)")
            throw AnkiClientError.badStatusCode(httpResponse.statusCode)
        }
        
        let decoder = JSONDecoder()
        return try decoder.decode(TranslationResponse.self, from: data)
    }
    
    public func checkGrammar(text: String, sourceURL: String?) async throws -> GrammarResponse {
        let requestPayload = GrammarRequest(text: text, sourceUrl: sourceURL)
        let request = try makeRequest(endpoint: "/grammar", payload: requestPayload)
        logToFile("[checkGrammar] POST \(request.url?.absoluteString ?? "?")")
        
        let (data, response) = try await urlSession.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AnkiClientError.invalidResponse
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "<non-utf8>"
            logToFile("[checkGrammar] HTTP \(httpResponse.statusCode) — \(body)")
            throw AnkiClientError.badStatusCode(httpResponse.statusCode)
        }
        
        let decoder = JSONDecoder()
        return try decoder.decode(GrammarResponse.self, from: data)
    }
    
    public func checkGrammar(text: String) async throws -> String {
        let requestPayload = GrammarRequest(text: text, sourceUrl: nil)
        let request = try makeRequest(endpoint: "/grammar", payload: requestPayload)
        
        let (data, response) = try await urlSession.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AnkiClientError.invalidResponse
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            throw AnkiClientError.badStatusCode(httpResponse.statusCode)
        }
        
        let decoder = JSONDecoder()
        if let decoded = try? decoder.decode(GrammarResponse.self, from: data) {
            return decoded.textCorrected
        }
        return String(data: data, encoding: .utf8) ?? ""
    }
    
    public func addCard(word: String, translation: String?, context: String?, contextTranslation: String?, sourceURL: String?) async throws -> String {
        let fields = AddCardFields(
            word: word,
            wordTranslation: translation ?? "",
            context: context ?? "",
            contextTranslation: contextTranslation ?? ""
        )
        
        let note = AddCardNote(
            deckName: "WordsFromSafari",
            modelName: "WordsFromSafari",
            fields: fields
        )
        
        let params = AddCardParams(note: note)
        
        let requestPayload = AddCardRequest(
            action: "addNote",
            sourceUrl: sourceURL,
            params: params
        )
        
        let request = try makeRequest(endpoint: "/add", payload: requestPayload)
        logToFile("[addCard] POST \(request.url?.absoluteString ?? "?")")
        
        let (data, response) = try await urlSession.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AnkiClientError.invalidResponse
        }
        
        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "<non-utf8>"
            logToFile("[addCard] HTTP \(httpResponse.statusCode) — \(body)")
            throw AnkiClientError.badStatusCode(httpResponse.statusCode)
        }
        
        let decoder = JSONDecoder()
        let addResponse = try decoder.decode(AddCardResponse.self, from: data)
        return addResponse.status
    }
    
    public func addCard(text: String, apiKey: String) async throws -> String {
        return try await addCard(
            word: text,
            translation: nil,
            context: nil,
            contextTranslation: nil,
            sourceURL: nil
        )
    }
}

public func logToFile(_ message: String) {
    let logPath = "/Users/punjet/Documents/antigravity/happy-mendel/ankiHelper/app.log"
    let dateFormatter = DateFormatter()
    dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    let timestamp = dateFormatter.string(from: Date())
    let logLine = "[\(timestamp)] \(message)\n"
    
    if let fileHandle = FileHandle(forWritingAtPath: logPath) {
        fileHandle.seekToEndOfFile()
        if let data = logLine.data(using: .utf8) {
            fileHandle.write(data)
        }
        fileHandle.closeFile()
    } else {
        try? logLine.write(toFile: logPath, atomically: true, encoding: .utf8)
    }
}
