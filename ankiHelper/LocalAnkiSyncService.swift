import Foundation
import AppKit

public enum LocalAnkiError: Error {
    case notRunning
    case invalidResponse
    case syncFailed(String)
}

public class LocalAnkiSyncService {
    private let ankiConnectURL = URL(string: "http://127.0.0.1:8765")!
    private let urlSession: URLSession
    
    public init(urlSession: URLSession = .shared) {
        self.urlSession = urlSession
    }
    
    /// Checks if AnkiConnect is accessible
    public func isAnkiRunning() async -> Bool {
        var request = URLRequest(url: ankiConnectURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 2.0
        let payload: [String: Any] = ["action": "version", "version": 6]
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        
        do {
            let (_, response) = try await urlSession.data(for: request)
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }
    
    /// Executes an AnkiConnect request
    private func executeAnkiConnect(payload: [String: Any]) async throws -> [String: Any]? {
        var request = URLRequest(url: ankiConnectURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 10.0
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        
        let (data, _) = try await urlSession.data(for: request)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return json
    }
    
    private func getCardSeenCount(word: String) async -> (noteId: Int, seenCount: Int)? {
        do {
            let findPayload: [String: Any] = [
                "action": "findNotes",
                "version": 6,
                "params": ["query": "Word:\"\(word)\" deck:\"WordsFromSafari\""]
            ]
            
            guard let findRes = try await executeAnkiConnect(payload: findPayload),
                  let noteIds = findRes["result"] as? [Int],
                  let noteId = noteIds.first else {
                return nil
            }
            
            let infoPayload: [String: Any] = [
                "action": "notesInfo",
                "version": 6,
                "params": ["notes": [noteId]]
            ]
            
            guard let infoRes = try await executeAnkiConnect(payload: infoPayload),
                  let results = infoRes["result"] as? [[String: Any]],
                  let firstResult = results.first,
                  let fields = firstResult["fields"] as? [String: Any],
                  let seenCountDict = fields["SeenCount"] as? [String: Any],
                  let seenValStr = seenCountDict["value"] as? String else {
                return (noteId, 1)
            }
            
            let seenCount = Int(seenValStr) ?? 1
            return (noteId, seenCount)
        } catch {
            return nil
        }
    }
    
    private func incrementSeenCount(noteId: Int, currentCount: Int) async {
        let updatePayload: [String: Any] = [
            "action": "updateNoteFields",
            "version": 6,
            "params": [
                "note": [
                    "id": noteId,
                    "fields": ["SeenCount": "\(currentCount + 1)"]
                ]
            ]
        ]
        _ = try? await executeAnkiConnect(payload: updatePayload)
    }
    
    public func syncBuffer(apiKey: String, baseURL: String) async throws -> (success: Int, total: Int) {
        guard await isAnkiRunning() else {
            throw LocalAnkiError.notRunning
        }
        
        // 1. Fetch Buffer
        guard let url = URL(string: "\(baseURL)/buffer") else { throw LocalAnkiError.invalidResponse }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.addValue(apiKey, forHTTPHeaderField: "X-API-Key")
        
        let (data, response) = try await urlSession.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw LocalAnkiError.invalidResponse
        }
        
        let jsonArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
        if jsonArray.isEmpty {
            return (0, 0)
        }
        
        var successfulIds: [String] = []
        
        // 2. Push to Local Anki
        for var note in jsonArray {
            guard let bufId = note["_buf_id"] as? String else { continue }
            note.removeValue(forKey: "_buf_id")
            
            var params = note["params"] as? [String: Any] ?? [:]
            var noteDict = params["note"] as? [String: Any] ?? [:]
            var fields = noteDict["fields"] as? [String: Any] ?? [:]
            let word = fields["Word"] as? String ?? "Unknown"
            
            // Handle Audio TTS
            if let audioBase64 = note.removeValue(forKey: "_audio_base64") as? String {
                let safeWord = word.components(separatedBy: CharacterSet.alphanumerics.inverted).joined(separator: "_")
                let filename = "tts_\(safeWord)_\(bufId).mp3"
                
                let mediaPayload: [String: Any] = [
                    "action": "storeMediaFile",
                    "version": 6,
                    "params": [
                        "filename": filename,
                        "data": audioBase64
                    ]
                ]
                
                let mediaRes = try? await executeAnkiConnect(payload: mediaPayload)
                if mediaRes?["error"] is NSNull || mediaRes?["error"] == nil {
                    fields["Audio"] = "[sound:\(filename)]"
                }
            }
            
            noteDict["fields"] = fields
            params["note"] = noteDict
            note["params"] = params
            
            // Send to Anki
            do {
                guard let res = try await executeAnkiConnect(payload: note) else { continue }
                if let error = res["error"] as? String, !error.isEmpty {
                    if error.lowercased().contains("duplicate") {
                        if let (noteId, seen) = await getCardSeenCount(word: word) {
                            await incrementSeenCount(noteId: noteId, currentCount: seen)
                        }
                        successfulIds.append(bufId) // Treat duplicate as success so it gets removed from buffer
                    }
                } else {
                    successfulIds.append(bufId)
                }
            } catch {
                continue
            }
        }
        
        // 3. Delete from buffer
        if !successfulIds.isEmpty {
            var delReq = URLRequest(url: url)
            delReq.httpMethod = "DELETE"
            delReq.addValue(apiKey, forHTTPHeaderField: "X-API-Key")
            delReq.addValue("application/json", forHTTPHeaderField: "Content-Type")
            delReq.httpBody = try? JSONSerialization.data(withJSONObject: ["ids": successfulIds])
            _ = try? await urlSession.data(for: delReq)
        }
        
        return (successfulIds.count, jsonArray.count)
    }
}
