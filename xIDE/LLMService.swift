import Foundation
import Combine

// MARK: - Provider Types
enum LLMProviderType: String, CaseIterable, Identifiable, Codable {
    case freeQwen = "Qwen 2.5/3 Coder (Ollama Local / Auto)"
    case ollama = "Servidor Ollama (Red Local)"
    case customOpenAI = "OpenAI-Compatible Personalizado"
    case openAI = "OpenAI (Remote)"
    case anthropic = "Anthropic (Remote)"
    case huggingFace = "HuggingFace (Remote)"
    case openRouter = "OpenRouter (Remote)"
    
    var id: String { rawValue }
}

// MARK: - LLM Settings Model
class LLMSettings: ObservableObject {
    static let shared = LLMSettings()
    
    @Published var activeProvider: LLMProviderType {
        didSet {
            UserDefaults.standard.set(activeProvider.rawValue, forKey: "llm_active_provider")
        }
    }
    
    @Published var ollamaHost: String {
        didSet {
            UserDefaults.standard.set(ollamaHost, forKey: "llm_ollama_host")
        }
    }
    
    @Published var customOpenAIBaseURL: String {
        didSet {
            UserDefaults.standard.set(customOpenAIBaseURL, forKey: "llm_custom_openai_url")
        }
    }
    
    @Published var openAIKey: String {
        didSet {
            UserDefaults.standard.set(openAIKey, forKey: "llm_openai_key")
        }
    }
    
    @Published var anthropicKey: String {
        didSet {
            UserDefaults.standard.set(anthropicKey, forKey: "llm_anthropic_key")
        }
    }
    
    @Published var huggingFaceToken: String {
        didSet {
            UserDefaults.standard.set(huggingFaceToken, forKey: "llm_hf_token")
        }
    }
    
    @Published var openRouterKey: String {
        didSet {
            UserDefaults.standard.set(openRouterKey, forKey: "llm_openrouter_key")
        }
    }
    
    @Published var customModelName: String {
        didSet {
            UserDefaults.standard.set(customModelName, forKey: "llm_custom_model_name")
        }
    }

    private init() {
        let storedProviderStr = UserDefaults.standard.string(forKey: "llm_active_provider") ?? LLMProviderType.freeQwen.rawValue
        self.activeProvider = LLMProviderType(rawValue: storedProviderStr) ?? .freeQwen
        
        self.ollamaHost = UserDefaults.standard.string(forKey: "llm_ollama_host") ?? "http://localhost:11434"
        self.customOpenAIBaseURL = UserDefaults.standard.string(forKey: "llm_custom_openai_url") ?? "http://192.168.1.X:1234/v1"
        self.openAIKey = UserDefaults.standard.string(forKey: "llm_openai_key") ?? ""
        self.anthropicKey = UserDefaults.standard.string(forKey: "llm_anthropic_key") ?? ""
        self.huggingFaceToken = UserDefaults.standard.string(forKey: "llm_hf_token") ?? ""
        self.openRouterKey = UserDefaults.standard.string(forKey: "llm_openrouter_key") ?? ""
        self.customModelName = UserDefaults.standard.string(forKey: "llm_custom_model_name") ?? ""
    }
}

// MARK: - LLM Service Engine
class LLMService {
    static let shared = LLMService()
    
    // Auto-discover Ollama models on local network
    func fetchOllamaModels(host: String, completion: @escaping ([String]) -> Void) {
        let cleanHost = host.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/$", with: "", options: .regularExpression)
        let hostURLString = cleanHost.isEmpty ? "http://localhost:11434" : cleanHost
        
        guard let url = URL(string: "\(hostURLString)/api/tags") else {
            completion([])
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 3.0
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let modelsList = json["models"] as? [[String: Any]] else {
                completion([])
                return
            }
            let names = modelsList.compactMap { $0["name"] as? String }
            completion(names)
        }.resume()
    }
    
    // Test Ollama local connection status
    func testOllamaConnection(completion: @escaping (Bool, String) -> Void) {
        let startTime = Date()
        fetchOllamaModels(host: LLMSettings.shared.ollamaHost) { models in
            DispatchQueue.main.async {
                if !models.isEmpty {
                    let latency = Int(Date().timeIntervalSince(startTime) * 1000)
                    completion(true, "Conectado (\(latency)ms) · \(models.count) modelo(s) disponible(s)")
                } else {
                    completion(false, "Sin conexión Ollama local")
                }
            }
        }
    }
    
    // Main Code Generator
    func generateCode(prompt: String, fileContext: String = "", filename: String = "", completion: @escaping (Result<String, Error>) -> Void) {
        let settings = LLMSettings.shared
        let systemPrompt = """
You are an expert AI programming assistant in xIDE for iOS.
When generating or editing code for "\(filename)", output high-quality, executable code directly without markdown explanation blocks unless requested.
Use modern JavaScript/TypeScript, HTML/CSS, Node.js, Python, or React/Angular best practices.
"""
        let fullPrompt = fileContext.isEmpty ? prompt : "Existing code in \(filename):\n```\n\(fileContext)\n```\n\nTask: \(prompt)"
        
        // If provider is freeQwen or ollama, try local Ollama first
        if settings.activeProvider == .freeQwen || settings.activeProvider == .ollama {
            callOllamaAPI(prompt: fullPrompt, systemPrompt: systemPrompt) { result in
                switch result {
                case .success(let code):
                    completion(.success(code))
                case .failure(let ollamaError):
                    // If local Ollama failed and user has cloud keys, try those
                    if !settings.openAIKey.isEmpty {
                        self.callOpenAICompatibleAPI(baseURL: "https://api.openai.com/v1", apiKey: settings.openAIKey, model: "gpt-4o-mini", prompt: fullPrompt, systemPrompt: systemPrompt, completion: completion)
                    } else if !settings.anthropicKey.isEmpty {
                        self.callAnthropicAPI(prompt: fullPrompt, systemPrompt: systemPrompt, apiKey: settings.anthropicKey, completion: completion)
                    } else if !settings.openRouterKey.isEmpty {
                        self.callOpenAICompatibleAPI(baseURL: "https://openrouter.ai/api/v1", apiKey: settings.openRouterKey, model: "qwen/qwen-2.5-coder-32b-instruct", prompt: fullPrompt, systemPrompt: systemPrompt, completion: completion)
                    } else if !settings.huggingFaceToken.isEmpty {
                        self.callHuggingFaceAPI(prompt: fullPrompt, systemPrompt: systemPrompt, token: settings.huggingFaceToken, completion: completion)
                    } else {
                        // NO silent mock fallback. Return the real error to the user!
                        completion(.failure(NSError(domain: "LLMService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Error en Ollama local: \(ollamaError.localizedDescription). Para usar la IA, asegúrate de que Ollama esté ejecutando y tenga el modelo descargado, o agrega una clave de API (OpenAI, OpenRouter, Anthropic o HuggingFace) en la pantalla de Configuración."])))
                    }
                }
            }
            return
        }
        
        // Explicit cloud providers
        switch settings.activeProvider {
        case .freeQwen, .ollama:
            break
        case .customOpenAI:
            callOpenAICompatibleAPI(baseURL: settings.customOpenAIBaseURL, apiKey: "", model: settings.customModelName, prompt: fullPrompt, systemPrompt: systemPrompt, completion: completion)
        case .openAI:
            if !settings.openAIKey.isEmpty {
                callOpenAICompatibleAPI(baseURL: "https://api.openai.com/v1", apiKey: settings.openAIKey, model: "gpt-4o-mini", prompt: fullPrompt, systemPrompt: systemPrompt, completion: completion)
            } else {
                completion(.failure(NSError(domain: "LLMService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Se requiere ingresar tu OpenAI API Key en la pantalla de Configuración."])))
            }
        case .openRouter:
            if !settings.openRouterKey.isEmpty {
                callOpenAICompatibleAPI(baseURL: "https://openrouter.ai/api/v1", apiKey: settings.openRouterKey, model: "qwen/qwen-2.5-coder-32b-instruct", prompt: fullPrompt, systemPrompt: systemPrompt, completion: completion)
            } else {
                completion(.failure(NSError(domain: "LLMService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Se requiere ingresar tu OpenRouter API Key en la pantalla de Configuración."])))
            }
        case .anthropic:
            if !settings.anthropicKey.isEmpty {
                callAnthropicAPI(prompt: fullPrompt, systemPrompt: systemPrompt, apiKey: settings.anthropicKey, completion: completion)
            } else {
                completion(.failure(NSError(domain: "LLMService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Se requiere ingresar tu Anthropic API Key en la pantalla de Configuración."])))
            }
        case .huggingFace:
            if !settings.huggingFaceToken.isEmpty {
                callHuggingFaceAPI(prompt: fullPrompt, systemPrompt: systemPrompt, token: settings.huggingFaceToken, completion: completion)
            } else {
                completion(.failure(NSError(domain: "LLMService", code: 401, userInfo: [NSLocalizedDescriptionKey: "Se requiere ingresar tu HuggingFace User Token en la pantalla de Configuración."])))
            }
        }
    }
    
    // Generate a complete workspace project
    func generateProject(prompt: String, projectName: String, completion: @escaping (Result<[String: String], Error>) -> Void) {
        let systemPrompt = """
You are an expert project generator for xIDE. Given a project request, return a JSON object where keys are relative file paths and values are full code content.
Output ONLY valid JSON.
Example format:
{
  "index.html": "<!DOCTYPE html>...",
  "style.css": "body { background: #1e1e2e; }",
  "script.js": "console.log('App loaded');"
}
"""
        generateCode(prompt: "Genera los archivos para el proyecto '\(projectName)': \(prompt)", fileContext: "", filename: "project.json") { result in
            switch result {
            case .success(let rawText):
                let sanitized = rawText.sanitizingCodeContent()
                let filesMap = self.extractJSONMap(from: rawText, prompt: prompt, projectName: projectName)
                if !filesMap.isEmpty {
                    completion(.success(filesMap))
                } else {
                    completion(.success(["app.py": sanitized]))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    // Run AI Project Coding Agent task
    func runProjectAgentTask(task: String, projectFiles: [String: String], projectName: String, completion: @escaping (Result<[String: String], Error>) -> Void) {
        var contextStr = "Current project files:\n"
        for (filePath, content) in projectFiles {
            contextStr += "--- File: \(filePath) ---\n\(content)\n\n"
        }
        let prompt = "\(contextStr)\nTask Instruction: \(task)"
        
        generateCode(prompt: prompt, fileContext: "", filename: "workspace.json") { result in
            switch result {
            case .success(let rawText):
                let filesMap = self.extractJSONMap(from: rawText, prompt: task, projectName: projectName)
                if !filesMap.isEmpty {
                    completion(.success(filesMap))
                } else {
                    var updated = projectFiles
                    updated["main.py"] = rawText.sanitizingCodeContent()
                    completion(.success(updated))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // Robust JSON & Code Extractor for Project Generation
    private func extractJSONMap(from rawText: String, prompt: String, projectName: String) -> [String: String] {
        // 1. Try finding JSON brackets { ... }
        if let firstBrace = rawText.firstIndex(of: "{"),
           let lastBrace = rawText.lastIndex(of: "}") {
            if firstBrace < lastBrace {
                let jsonSub = String(rawText[firstBrace...lastBrace])
                if let data = jsonSub.data(using: .utf8),
                   let filesMap = try? JSONSerialization.jsonObject(with: data) as? [String: String], !filesMap.isEmpty {
                    var sanitizedMap: [String: String] = [:]
                    for (filePath, code) in filesMap {
                        sanitizedMap[filePath] = code.sanitizingCodeContent()
                    }
                    return sanitizedMap
                }
            }
        }
        
        // 2. Smart fallback for raw AI code responses (when model outputs code directly)
        let cleanCode = rawText.sanitizingCodeContent()
        guard !cleanCode.isEmpty else { return [:] }
        let lowerPrompt = prompt.lowercased()
        
        if lowerPrompt.contains("python") || lowerPrompt.contains("flask") || lowerPrompt.contains("fastapi") || lowerPrompt.contains("django") {
            return [
                "app.py": cleanCode,
                "requirements.txt": "flask\nrequests\n",
                "README.md": "# \(projectName)\n\n\(prompt)\n"
            ]
        } else if lowerPrompt.contains("node") || lowerPrompt.contains("express") || lowerPrompt.contains("javascript") || lowerPrompt.contains("js") {
            return [
                "server.js": cleanCode,
                "package.json": "{\n  \"name\": \"\(projectName.lowercased())\",\n  \"version\": \"1.0.0\",\n  \"main\": \"server.js\"\n}",
                "README.md": "# \(projectName)\n\n\(prompt)\n"
            ]
        } else if lowerPrompt.contains("html") || lowerPrompt.contains("css") || lowerPrompt.contains("web") {
            return [
                "index.html": cleanCode,
                "README.md": "# \(projectName)\n\n\(prompt)\n"
            ]
        } else {
            return [
                "main.py": cleanCode,
                "README.md": "# \(projectName)\n\n\(prompt)\n"
            ]
        }
    }

    // MARK: - API Handlers
    
    // Call Ollama local server with dynamic model auto-discovery
    private func callOllamaAPI(prompt: String, systemPrompt: String, completion: @escaping (Result<String, Error>) -> Void) {
        let settings = LLMSettings.shared
        let host = settings.ollamaHost.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanHost = host.hasSuffix("/") ? String(host.dropLast()) : host
        let hostURLString = cleanHost.isEmpty ? "http://localhost:11434" : cleanHost
        
        // 1. Fetch available models from local Ollama to ensure we use an installed model
        fetchOllamaModels(host: hostURLString) { [weak self] installedModels in
            guard let self = self else { return }
            
            guard !installedModels.isEmpty else {
                #if targetEnvironment(simulator)
                let hint = "Sin conexión a Ollama local (\(hostURLString)). Verifica que Ollama esté ejecutándose en tu Mac (`ollama run qwen2.5-coder`)."
                #else
                let isLocalhost = hostURLString.contains("localhost") || hostURLString.contains("127.0.0.1")
                let hint = isLocalhost ? "📱 Estás en un iPhone real. 'localhost' apunta a tu celular, no a tu Mac. En Configuración ⚙️ cambia Host URL a la IP de tu Mac (ej: http://192.168.1.X:11434) o ingresa una API Key." : "No se pudo conectar a Ollama en (\(hostURLString)). Verifica que la IP sea correcta y que OLLAMA_HOST=0.0.0.0 esté configurado en tu Mac."
                #endif
                completion(.failure(NSError(domain: "LLMService", code: 404, userInfo: [NSLocalizedDescriptionKey: hint])))
                return
            }
            
            // Auto-select model: Use custom name if installed, otherwise auto-select the first installed model!
            let configuredModel = settings.customModelName.trimmingCharacters(in: .whitespacesAndNewlines)
            let selectedModel: String
            if !configuredModel.isEmpty && installedModels.contains(configuredModel) {
                selectedModel = configuredModel
            } else if let matched = installedModels.first(where: { $0.lowercased().contains("qwen") || $0.lowercased().contains("coder") }) {
                selectedModel = matched
            } else {
                selectedModel = installedModels.first!
            }
            
            guard let url = URL(string: "\(hostURLString)/api/chat") else {
                completion(.failure(NSError(domain: "LLMService", code: 400, userInfo: [NSLocalizedDescriptionKey: "URL de Ollama no válida."])))
                return
            }
            
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = 35
            
            let body: [String: Any] = [
                "model": selectedModel,
                "messages": [
                    ["role": "system", "content": systemPrompt],
                    ["role": "user", "content": prompt]
                ],
                "stream": false
            ]
            
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)
            
            URLSession.shared.dataTask(with: request) { data, response, error in
                if let error = error {
                    completion(.failure(error))
                    return
                }
                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    completion(.failure(NSError(domain: "LLMService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Respuesta vacía o corrupta de Ollama."])))
                    return
                }
                
                if let messageObj = json["message"] as? [String: Any],
                   let content = messageObj["content"] as? String {
                    completion(.success(content))
                } else {
                    // Fallback to /api/generate
                    self.callOllamaGenerateAPI(hostURLString: hostURLString, modelName: selectedModel, prompt: prompt, systemPrompt: systemPrompt, completion: completion)
                }
            }.resume()
        }
    }
    
    private func callOllamaGenerateAPI(hostURLString: String, modelName: String, prompt: String, systemPrompt: String, completion: @escaping (Result<String, Error>) -> Void) {
        guard let url = URL(string: "\(hostURLString)/api/generate") else {
            completion(.failure(NSError(domain: "LLMService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Ollama URL Inválida."])))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 35
        
        let body: [String: Any] = [
            "model": modelName,
            "system": systemPrompt,
            "prompt": prompt,
            "stream": false
        ]
        
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let responseText = json["response"] as? String else {
                completion(.failure(NSError(domain: "LLMService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Error en Ollama local."])))
                return
            }
            completion(.success(responseText))
        }.resume()
    }
    
    private func callOpenAICompatibleAPI(baseURL: String, apiKey: String, model: String, prompt: String, systemPrompt: String, completion: @escaping (Result<String, Error>) -> Void) {
        let cleanBase = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        let targetStr = cleanBase.hasSuffix("/v1") ? "\(cleanBase)/chat/completions" : "\(cleanBase)/v1/chat/completions"
        
        guard let url = URL(string: targetStr) else {
            completion(.failure(NSError(domain: "LLMService", code: 400, userInfo: [NSLocalizedDescriptionKey: "Base URL Inválida."])))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        
        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": prompt]
            ],
            "temperature": 0.3
        ]
        
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 30
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let firstChoice = choices.first,
                  let message = firstChoice["message"] as? [String: Any],
                  let content = message["content"] as? String else {
                completion(.failure(NSError(domain: "LLMService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Error en respuesta de servidor OpenAI-Compatible."])))
                return
            }
            completion(.success(content))
        }.resume()
    }
    
    private func callHuggingFaceAPI(prompt: String, systemPrompt: String, token: String, completion: @escaping (Result<String, Error>) -> Void) {
        let model = "Qwen/Qwen2.5-Coder-32B-Instruct"
        guard let url = URL(string: "https://router.huggingface.co/hf-inference/v1/chat/completions") else {
            completion(.failure(NSError(domain: "LLMService", code: 400, userInfo: [NSLocalizedDescriptionKey: "URL invalida."])))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        
        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": prompt]
            ],
            "temperature": 0.3
        ]
        
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 30
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let firstChoice = choices.first,
                  let message = firstChoice["message"] as? [String: Any],
                  let content = message["content"] as? String else {
                completion(.failure(NSError(domain: "LLMService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Error en respuesta de HuggingFace API."])))
                return
            }
            completion(.success(content))
        }.resume()
    }
    
    private func callAnthropicAPI(prompt: String, systemPrompt: String, apiKey: String, completion: @escaping (Result<String, Error>) -> Void) {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        
        let body: [String: Any] = [
            "model": "claude-3-5-sonnet-20240620",
            "system": systemPrompt,
            "messages": [
                ["role": "user", "content": prompt]
            ],
            "max_tokens": 2000
        ]
        
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 30
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let contentList = json["content"] as? [[String: Any]],
                  let firstBlock = contentList.first,
                  let text = firstBlock["text"] as? String else {
                completion(.failure(NSError(domain: "LLMService", code: 500, userInfo: [NSLocalizedDescriptionKey: "Error en respuesta de Anthropic API."])))
                return
            }
            completion(.success(text))
        }.resume()
    }
}

// MARK: - String Extensions
extension String {
    func sanitizingCodeContent() -> String {
        var clean = self.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.hasPrefix("```") {
            var lines = clean.components(separatedBy: .newlines)
            if lines.first?.hasPrefix("```") == true {
                lines.removeFirst()
            }
            if lines.last?.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("```") == true {
                lines.removeLast()
            }
            clean = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return clean
    }
}
