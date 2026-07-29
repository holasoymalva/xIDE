import SwiftUI

struct GitManagerView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var viewModel: IDEViewModel
    @StateObject private var gitManager = GitManager.shared
    
    @State private var githubURL: String = ""
    @State private var customProjectName: String = ""
    @State private var commitMessage: String = ""
    @State private var isCloning: Bool = false
    @State private var statusMessage: String? = nil
    @State private var isError: Bool = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Header Bar matching Screenshot 4
            HStack {
                Text("Control de Versiones")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Dracula.foreground)
                
                Spacer()
                
                Button {
                    dismiss()
                } label: {
                    Text("Cerrar")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Dracula.pink)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .stroke(Dracula.pink.opacity(0.4), lineWidth: 1)
                                .background(Capsule().fill(Dracula.selection.opacity(0.3)))
                        )
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 12)
            .background(Dracula.darkBackground)
            
            Divider().background(Dracula.border)
            
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Status Notification Banner
                    if let status = statusMessage {
                        HStack(spacing: 10) {
                            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                                .foregroundColor(isError ? Dracula.red : Dracula.green)
                            Text(status)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Dracula.foreground)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(isError ? Dracula.red.opacity(0.15) : Dracula.green.opacity(0.15))
                        .cornerRadius(10)
                    }
                    
                    // Section 1: Clonar repositorio de GitHub (Matching Screenshot 4)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Clonar repositorio de GitHub")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Dracula.cyan)
                            .padding(.horizontal, 4)
                        
                        VStack(spacing: 12) {
                            HStack(spacing: 10) {
                                Image(systemName: "link")
                                    .font(.system(size: 14))
                                    .foregroundColor(Dracula.cyan)
                                TextField("https://github.com/usuario/repositorio", text: $githubURL)
                                    .font(.system(size: 14))
                                    .foregroundColor(Dracula.foreground)
                                    .autocapitalization(.none)
                                    .disableAutocorrection(true)
                            }
                            .padding(12)
                            .background(Dracula.background)
                            .cornerRadius(8)
                            
                            HStack(spacing: 10) {
                                TextField("Nombre de proyecto local (opcional)", text: $customProjectName)
                                    .font(.system(size: 14))
                                    .foregroundColor(Dracula.foreground)
                                    .autocapitalization(.none)
                            }
                            .padding(12)
                            .background(Dracula.background)
                            .cornerRadius(8)
                            
                            Button {
                                cloneRepo()
                            } label: {
                                HStack(spacing: 6) {
                                    if isCloning {
                                        ProgressView().tint(Dracula.cyan)
                                        Text("Clonando...")
                                    } else {
                                        Image(systemName: "asterisk")
                                            .font(.system(size: 13, weight: .bold))
                                        Text("Clonar Repositorio")
                                    }
                                }
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(Dracula.foreground)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Dracula.selection)
                                )
                            }
                            .disabled(githubURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isCloning)
                        }
                        .padding(16)
                        .background(Dracula.darkBackground)
                        .cornerRadius(12)
                    }
                    
                    // Section 2: Git Commit - Proyecto Actual (Matching Screenshot 4)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Git Commit — \(viewModel.activeProject)")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Dracula.cyan)
                            .padding(.horizontal, 4)
                        
                        VStack(spacing: 12) {
                            TextField("ej: feat: add Node.js support", text: $commitMessage)
                                .font(.system(size: 14))
                                .foregroundColor(Dracula.foreground)
                                .padding(12)
                                .background(Dracula.background)
                                .cornerRadius(8)
                            
                            Button {
                                performCommit()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(Dracula.green)
                                    Text("Hacer Commit")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(Dracula.foreground)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Dracula.selection)
                                )
                            }
                            .disabled(commitMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                        .padding(16)
                        .background(Dracula.darkBackground)
                        .cornerRadius(12)
                    }
                    
                    // Section 3: Historial de Commits (Matching Screenshot 4)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Historial de Commits")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Dracula.cyan)
                            .padding(.horizontal, 4)
                        
                        let projectCommits = gitManager.loadCommits(forProject: viewModel.activeProject)
                        VStack(alignment: .leading, spacing: 12) {
                            if projectCommits.isEmpty {
                                Text("No hay commits registrados aún en este proyecto.")
                                    .font(.system(size: 13))
                                    .foregroundColor(Dracula.comment)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                ForEach(projectCommits) { commit in
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text(commit.id)
                                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                                .foregroundColor(Dracula.yellow)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Dracula.yellow.opacity(0.2))
                                                .cornerRadius(4)
                                            
                                            Spacer()
                                            
                                            Text(commit.timestamp, style: .date)
                                                .font(.caption2)
                                                .foregroundColor(Dracula.comment)
                                        }
                                        
                                        Text(commit.message)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(Dracula.foreground)
                                        
                                        Text("Autor: \(commit.author)")
                                            .font(.caption2)
                                            .foregroundColor(Dracula.cyan)
                                    }
                                    if commit.id != projectCommits.last?.id {
                                        Divider().background(Dracula.border)
                                    }
                                }
                            }
                        }
                        .padding(16)
                        .background(Dracula.darkBackground)
                        .cornerRadius(12)
                    }
                }
                .padding(20)
            }
            .background(Dracula.background)
        }
        .background(Dracula.background.ignoresSafeArea())
    }
    
    private func cloneRepo() {
        let cleanURL = githubURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanURL.isEmpty else { return }
        
        isCloning = true
        statusMessage = nil
        isError = false
        
        gitManager.cloneGitHubRepository(repoURLOrPath: cleanURL, projectName: customProjectName) { result in
            DispatchQueue.main.async {
                self.isCloning = false
                switch result {
                case .success(let folderName):
                    self.viewModel.projects = FileManager.default.listProjects()
                    self.viewModel.switchProject(to: folderName)
                    self.statusMessage = "¡Repositorio '\(folderName)' clonado con éxito!"
                    self.isError = false
                    self.githubURL = ""
                    self.customProjectName = ""
                case .failure(let err):
                    self.statusMessage = "Error al clonar: \(err.localizedDescription)"
                    self.isError = true
                }
            }
        }
    }
    
    private func performCommit() {
        let msg = commitMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !msg.isEmpty else { return }
        
        _ = gitManager.commitChanges(message: msg, projectName: viewModel.activeProject, files: ["."])
        statusMessage = "Commit guardado correctamente."
        isError = false
        commitMessage = ""
    }
}
