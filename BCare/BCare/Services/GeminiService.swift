// GeminiService.swift
// BatteryLens — Integrazione con l'API di Google Gemini (gemini-2.0-flash)

import Foundation

enum AIServiceError: Error, LocalizedError {
    case noApiKey
    case invalidResponse
    case apiError(String)
    
    var errorDescription: String? {
        switch self {
        case .noApiKey: return "Nessuna API Key di Gemini trovata nel Keychain."
        case .invalidResponse: return "Risposta non valida dal server."
        case .apiError(let message): return "Errore API: \(message)"
        }
    }
}

class GeminiService {
    static let shared = GeminiService()
    private let endpoint = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent"
    
    // Prompt di sistema per Gemini
    private let systemPrompt = """
    Sei BatteryLens AI, un assistente esperto in batterie per macOS. 
    Analizzerai le metriche della batteria del MacBook dell'utente e fornirai una valutazione strutturata in italiano.
    
    REGOLE:
    1. Sii breve, diretto e usa tono professionale ma amichevole.
    2. Ignora informazioni non pertinenti. Se la temperatura è normale, non drammatizzare.
    3. Formula la risposta esattamente in tre sezioni:
       - 🩺 [Valutazione Salute]: riassunto generale dello stato.
       - ⚡ [Consigli]: 2 o 3 punti elenco pratici basati sui consumi attuali e sulle app più pesanti.
       - 🔮 [Previsione]: una stima su cosa succederà a lungo termine mantenendo queste abitudini.
    """
    
    private init() {}
    
    func analyzeBatteryData(
        percentage: Int,
        cycles: Int,
        health: Double,
        temperature: Double,
        topApps: [String: Double]
    ) async throws -> String {
        
        guard let apiKey = KeychainHelper.shared.readKey(), !apiKey.isEmpty else {
            throw AIServiceError.noApiKey
        }
        
        // Costruiamo il contesto da passare al modello
        var contextStr = "Dati attuali della batteria:\n"
        contextStr += "- Percentuale: \(percentage)%\n"
        contextStr += "- Cicli di carica totali: \(cycles)\n"
        contextStr += "- Salute batteria: \(String(format: "%.1f", health))%\n"
        contextStr += "- Temperatura batteria: \(String(format: "%.1f", temperature)) °C\n\n"
        
        if !topApps.isEmpty {
            contextStr += "Le app che consumano più energia attualmente sono:\n"
            for (app, power) in topApps.sorted(by: { $0.value > $1.value }) {
                contextStr += "- \(app) (impatto: \(String(format: "%.1f", power)))\n"
            }
        }
        
        contextStr += "\nGenera l'analisi."
        
        // Payload JSON per Gemini API v1beta
        let requestBody: [String: Any] = [
            "system_instruction": [
                "parts": [
                    ["text": systemPrompt]
                ]
            ],
            "contents": [
                [
                    "role": "user",
                    "parts": [
                        ["text": contextStr]
                    ]
                ]
            ],
            "generationConfig": [
                "temperature": 0.4,
                "maxOutputTokens": 800
            ]
        ]
        
        var request = URLRequest(url: URL(string: "\(endpoint)?key=\(apiKey)")!)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: requestBody)
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIServiceError.invalidResponse
        }
        
        // Parsing JSON della risposta
        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if httpResponse.statusCode != 200 {
                if let errObj = json["error"] as? [String: Any], let msg = errObj["message"] as? String {
                    throw AIServiceError.apiError(msg)
                }
                throw AIServiceError.apiError("Errore HTTP \(httpResponse.statusCode)")
            }
            
            // Estrazione testuale dal formato Gemini
            if let candidates = json["candidates"] as? [[String: Any]],
               let firstCandidate = candidates.first,
               let content = firstCandidate["content"] as? [String: Any],
               let parts = content["parts"] as? [[String: Any]],
               let firstPart = parts.first,
               let text = firstPart["text"] as? String {
                return text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        
        throw AIServiceError.invalidResponse
    }
}
