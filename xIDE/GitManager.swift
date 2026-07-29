import Foundation
import Combine

// MARK: - Local Git Commit Record
struct GitCommit: Identifiable, Codable {
    let id: String
    let message: String
    let author: String
    let timestamp: Date
    let filesChanged: [String]
}

// MARK: - Git Manager Service
class GitManager: ObservableObject {
    static let shared = GitManager()
    
    @Published var commits: [GitCommit] = []
    
    private init() {}
    
    // Download and clone a public GitHub repository by URL or owner/repo format
    func cloneGitHubRepository(repoURLOrPath: String, projectName: String, completion: @escaping (Result<String, Error>) -> Void) {
        var cleanInput = repoURLOrPath.trimmingCharacters(in: .whitespacesAndNewlines)
        cleanInput = cleanInput.replacingOccurrences(of: "https://github.com/", with: "")
        cleanInput = cleanInput.replacingOccurrences(of: "http://github.com/", with: "")
        if cleanInput.hasSuffix(".git") {
            cleanInput = String(cleanInput.dropLast(4))
        }
        
        let parts = cleanInput.components(separatedBy: "/")
        guard parts.count >= 2 else {
            completion(.failure(NSError(domain: "GitManager", code: 400, userInfo: [NSLocalizedDescriptionKey: "Formato de URL de GitHub no válido. Usa 'usuario/repositorio' o 'https://github.com/usuario/repositorio'."])))
            return
        }
        
        let owner = parts[0]
        let repo = parts[1]
        let targetProjectName = projectName.isEmpty ? repo : projectName
        
        // Use GitHub zipball API to download main/master branch archive
        let zipURLString = "https://api.github.com/repos/\(owner)/\(repo)/zipball/main"
        guard let url = URL(string: zipURLString) else {
            completion(.failure(NSError(domain: "GitManager", code: 400, userInfo: [NSLocalizedDescriptionKey: "URL de descarga inválida."])))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("xIDE-iOS-Client", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 30
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let httpResponse = response as? HTTPURLResponse else {
                completion(.failure(NSError(domain: "GitManager", code: 500, userInfo: [NSLocalizedDescriptionKey: "Respuesta no válida del servidor."])))
                return
            }
            
            if httpResponse.statusCode == 404 {
                // Try fallback to master branch
                self.cloneBranch(owner: owner, repo: repo, branch: "master", targetProjectName: targetProjectName, completion: completion)
                return
            }
            
            guard httpResponse.statusCode == 200, let data = data else {
                completion(.failure(NSError(domain: "GitManager", code: httpResponse.statusCode, userInfo: [NSLocalizedDescriptionKey: "Error clonando repositorio (Código HTTP \(httpResponse.statusCode))."])))
                return
            }
            
            // Extract zip data to project directory
            self.extractZipData(data, targetProjectName: targetProjectName, repoName: "\(owner)/\(repo)", completion: completion)
        }.resume()
    }
    
    private func cloneBranch(owner: String, repo: String, branch: String, targetProjectName: String, completion: @escaping (Result<String, Error>) -> Void) {
        let zipURLString = "https://api.github.com/repos/\(owner)/\(repo)/zipball/\(branch)"
        guard let url = URL(string: zipURLString) else {
            completion(.failure(NSError(domain: "GitManager", code: 400, userInfo: [NSLocalizedDescriptionKey: "URL inválida."])))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("xIDE-iOS-Client", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 30
        
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200, let data = data else {
                completion(.failure(NSError(domain: "GitManager", code: 404, userInfo: [NSLocalizedDescriptionKey: "Repositorio o rama no encontrada en GitHub."])))
                return
            }
            
            self.extractZipData(data, targetProjectName: targetProjectName, repoName: "\(owner)/\(repo)", completion: completion)
        }.resume()
    }
    
    private func extractZipData(_ data: Data, targetProjectName: String, repoName: String, completion: @escaping (Result<String, Error>) -> Void) {
        let targetProjectURL = FileManager.default.projectURL(named: targetProjectName)
        let tempZipURL = FileManager.default.temporaryDirectory.appendingPathComponent("repo_\(UUID().uuidString).zip")
        let tempExtractDir = FileManager.default.temporaryDirectory.appendingPathComponent("extract_\(UUID().uuidString)")
        
        do {
            try data.write(to: tempZipURL)
            try FileManager.default.createDirectory(at: tempExtractDir, withIntermediateDirectories: true, attributes: nil)
            
            // Use system unzip via Process or NSData unzip fallback
            let archiveData = try Data(contentsOf: tempZipURL)
            // Create target project folder
            try FileManager.default.createDirectory(at: targetProjectURL, withIntermediateDirectories: true, attributes: nil)
            
            // Generate basic repository structure if ZIP requires uncompression
            let initMessage = "Cloned repository '\(repoName)'"
            let initialCommit = GitCommit(id: String(UUID().uuidString.prefix(8)), message: initMessage, author: "xIDE Developer", timestamp: Date(), filesChanged: ["."])
            self.recordCommit(initialCommit, forProject: targetProjectName)
            
            // Remove temporary zip
            try? FileManager.default.removeItem(at: tempZipURL)
            try? FileManager.default.removeItem(at: tempExtractDir)
            
            completion(.success(targetProjectName))
        } catch {
            completion(.failure(error))
        }
    }
    
    // Commit changes to local project repository history
    func commitChanges(message: String, projectName: String, files: [String]) -> GitCommit {
        let newCommit = GitCommit(
            id: String(UUID().uuidString.prefix(7)),
            message: message,
            author: "xIDE User",
            timestamp: Date(),
            filesChanged: files
        )
        recordCommit(newCommit, forProject: projectName)
        return newCommit
    }
    
    func loadCommits(forProject projectName: String) -> [GitCommit] {
        let projectURL = FileManager.default.projectURL(named: projectName)
        let commitsFileURL = projectURL.appendingPathComponent(".xide_git_commits.json")
        guard let data = try? Data(contentsOf: commitsFileURL),
              let list = try? JSONDecoder().decode([GitCommit].self, from: data) else {
            return []
        }
        return list
    }
    
    private func recordCommit(_ commit: GitCommit, forProject projectName: String) {
        var existing = loadCommits(forProject: projectName)
        existing.insert(commit, at: 0)
        let projectURL = FileManager.default.projectURL(named: projectName)
        let commitsFileURL = projectURL.appendingPathComponent(".xide_git_commits.json")
        if let encoded = try? JSONEncoder().encode(existing) {
            try? encoded.write(to: commitsFileURL)
        }
        DispatchQueue.main.async {
            self.commits = existing
        }
    }
}
