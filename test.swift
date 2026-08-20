import Foundation

struct TranslationResponse: Codable {
    let translation: String
    let contextTranslation: String?
    
    enum CodingKeys: String, CodingKey {
        case translation
        case contextTranslation = "context_translation"
    }
}

let json = """
{"translation":"тест"}
""".data(using: .utf8)!

do {
    let resp = try JSONDecoder().decode(TranslationResponse.self, from: json)
    print("Success: \(resp.translation)")
} catch {
    print("Error: \(error)")
}
