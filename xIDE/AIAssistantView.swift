import SwiftUI

enum AIAssistantMode: String, CaseIterable, Identifiable {
    case currentFile = "Archivo Actual"
    case projectAgent = "Agente de Proyecto"
    
    var id: String { rawValue }
}

struct AIAssistantView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var viewModel: IDEViewModel
    
    @State private var selectedMode: AIAssistantMode = .currentFile
    @State private var promptText: String = ""
    @State private var isGenerating: Bool = false
    @State private var aiResponse: String = ""
    @State private var projectEditsResult: [String: String]? = nil
    @State private var errorMessage: String? = nil
    
    var body: some View {
        VStack(spacing: 0) {
            // Header Bar matching Screenshot 3
            HStack {
                Text("Asistente IA")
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
            
            // Mode Segmented Control matching Screenshot 3
            VStack(spacing: 12) {
                HStack(spacing: 0) {
                    ForEach(AIAssistantMode.allCases) { mode in
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                selectedMode = mode
                            }
                        } label: {
                            Text(mode.rawValue)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(selectedMode == mode ? Dracula.foreground : Dracula.comment)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(selectedMode == mode ? Dracula.selection : Color.clear)
                                )
                        }
                    }
                }
                .padding(4)
                .background(Dracula.border)
                .cornerRadius(10)
                
                // Current Context Indicator
                HStack {
                    Image(systemName: selectedMode == .currentFile ? "doc.text.fill" : "shippingbox.fill")
                        .foregroundColor(selectedMode == .currentFile ? Dracula.green : Dracula.purple)
                        .font(.system(size: 14))
                    Text(selectedMode == .currentFile ? (viewModel.openFile?.name ?? "Sin archivo abierto") : "Proyecto: \(viewModel.activeProject)")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(selectedMode == .currentFile ? Dracula.green : Dracula.purple)
                    Spacer()
                    if selectedMode == .projectAgent {
                        let filesCount = viewModel.fetchActiveProjectFilesMap().count
                        Text("\(filesCount) archivo(s) en contexto")
                            .font(.caption2)
                            .foregroundColor(Dracula.comment)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Dracula.darkBackground)
            
            Divider().background(Dracula.border)
            
            // Content & Scroll Area
            ScrollView {
                VStack(spacing: 24) {
                    if isGenerating {
                        VStack(spacing: 12) {
                            ProgressView()
                                .tint(Dracula.purple)
                                .scaleEffect(1.2)
                            Text(selectedMode == .projectAgent ? "El Agente de IA está analizando y programando el proyecto..." : "Pensando y generando código...")
                                .font(.subheadline)
                                .foregroundColor(Dracula.comment)
                        }
                        .padding(.top, 40)
                    } else if let error = errorMessage {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(Dracula.red)
                                Text("Error del Agente")
                                    .font(.headline)
                                    .fontWeight(.bold)
                                    .foregroundColor(Dracula.red)
                            }
                            Text(error)
                                .font(.subheadline)
                                .foregroundColor(Dracula.foreground)
                        }
                        .padding()
                        .background(Dracula.red.opacity(0.12))
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Dracula.red.opacity(0.3), lineWidth: 1)
                        )
                    } else if let projectEdits = projectEditsResult {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label("Resultado del Agente", systemImage: "checkmark.seal.fill")
                                    .font(.headline)
                                    .foregroundColor(Dracula.green)
                                Spacer()
                                Button {
                                    viewModel.applyProjectFilesMap(projectEdits)
                                    dismiss()
                                } label: {
                                    Text("Aplicar Cambios")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(Dracula.green)
                                        .foregroundColor(Dracula.darkBackground)
                                        .cornerRadius(8)
                                }
                            }
                            
                            ForEach(Array(projectEdits.keys.sorted()), id: \.self) { path in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(path)
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .foregroundColor(Dracula.cyan)
                                    Text(projectEdits[path] ?? "")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(Dracula.foreground)
                                        .lineLimit(4)
                                        .padding(8)
                                        .background(Dracula.darkBackground)
                                        .cornerRadius(6)
                                }
                            }
                        }
                    } else if !aiResponse.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Sugerencia de IA")
                                    .font(.subheadline)
                                    .fontWeight(.bold)
                                    .foregroundColor(Dracula.green)
                                Spacer()
                                Button {
                                    viewModel.saveCurrentFile(content: aiResponse)
                                    dismiss()
                                } label: {
                                    Text("Aplicar al Archivo")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(Dracula.green)
                                        .foregroundColor(Dracula.darkBackground)
                                        .cornerRadius(8)
                                }
                            }
                            
                            Text(aiResponse)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(Dracula.foreground)
                                .padding()
                                .background(Dracula.darkBackground)
                                .cornerRadius(8)
                        }
                    } else {
                        // Hero Empty State matching Screenshot 3
                        VStack(spacing: 12) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 32))
                                .foregroundColor(Dracula.purple)
                            
                            Text("Asistente de Código")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(Dracula.foreground)
                            
                            Text(selectedMode == .currentFile ? "Genera funciones, corrige sintaxis o agrega estilos al archivo abierto." : "Define tareas en concreto a nivel de proyecto (ej. agregar backend en Node, crear componentes, refactorizar).")
                                .font(.system(size: 13))
                                .foregroundColor(Dracula.comment)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 20)
                        }
                        .padding(.top, 16)
                        
                        // Quick Actions Card matching Screenshot 3
                        VStack(alignment: .leading, spacing: 10) {
                            Text("ACCIONES RÁPIDAS")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Dracula.comment)
                                .padding(.horizontal, 4)
                            
                            VStack(spacing: 0) {
                                if selectedMode == .currentFile {
                                    Button {
                                        promptText = "Agrega comentarios explicativos y manejo de errores try-catch a este código."
                                        sendAIRequest()
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "sparkle")
                                                .font(.system(size: 13))
                                                .foregroundColor(Dracula.purple)
                                            Text("Agregar comentarios y manejo de errores")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(Dracula.foreground)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 14)
                                    }
                                    
                                    Divider().background(Dracula.border)
                                    
                                    Button {
                                        promptText = "Revisa este archivo en busca de errores de sintaxis o lógica y corrígelos."
                                        sendAIRequest()
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "magnifyingglass")
                                                .font(.system(size: 13))
                                                .foregroundColor(Dracula.cyan)
                                            Text("Buscar y corregir bugs")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(Dracula.foreground)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 14)
                                    }
                                } else {
                                    Button {
                                        promptText = "Agrega un botón de cambio de tema claro/oscuro en HTML y los estilos en CSS."
                                        sendAIRequest()
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "paintpalette")
                                                .font(.system(size: 13))
                                                .foregroundColor(Dracula.pink)
                                            Text("Agregar selector de tema claro/oscuro")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(Dracula.foreground)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 14)
                                    }
                                    
                                    Divider().background(Dracula.border)
                                    
                                    Button {
                                        promptText = "Analiza los archivos del proyecto y genera una documentación README.md profesional."
                                        sendAIRequest()
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "doc.text")
                                                .font(.system(size: 13))
                                                .foregroundColor(Dracula.green)
                                            Text("Generar documentación README.md")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(Dracula.foreground)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 14)
                                    }
                                }
                            }
                            .background(Dracula.darkBackground)
                            .cornerRadius(12)
                        }
                    }
                }
                .padding(20)
            }
            .background(Dracula.background)
            
            Divider().background(Dracula.border)
            
            // Bottom Prompt Input Bar matching Screenshot 3
            HStack(spacing: 10) {
                TextField(selectedMode == .currentFile ? "Instrucción para archivo actual..." : "Instrucción para el proyecto...", text: $promptText)
                    .font(.system(size: 14))
                    .foregroundColor(Dracula.foreground)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Dracula.darkBackground)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Dracula.selection, lineWidth: 1)
                            )
                    )
                    .disabled(isGenerating)
                
                Button {
                    sendAIRequest()
                } label: {
                    ZStack {
                        Circle()
                            .fill(promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isGenerating ? Dracula.selection : Dracula.purple)
                            .frame(width: 42, height: 42)
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .disabled(promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isGenerating)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Dracula.darkBackground)
        }
        .background(Dracula.background.ignoresSafeArea())
    }
    
    private func sendAIRequest() {
        let cleanPrompt = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPrompt.isEmpty else { return }
        
        isGenerating = true
        errorMessage = nil
        aiResponse = ""
        projectEditsResult = nil
        
        if selectedMode == .currentFile {
            let currentCode = viewModel.openFileContent
            let fileName = viewModel.openFile?.name ?? "scratch"
            
            LLMService.shared.generateCode(prompt: cleanPrompt, fileContext: currentCode, filename: fileName) { result in
                DispatchQueue.main.async {
                    self.isGenerating = false
                    switch result {
                    case .success(let response):
                        self.aiResponse = response
                    case .failure(let err):
                        self.errorMessage = err.localizedDescription
                    }
                }
            }
        } else {
            let filesMap = viewModel.fetchActiveProjectFilesMap()
            LLMService.shared.runProjectAgentTask(task: cleanPrompt, projectFiles: filesMap, projectName: viewModel.activeProject) { result in
                DispatchQueue.main.async {
                    self.isGenerating = false
                    switch result {
                    case .success(let edits):
                        self.projectEditsResult = edits
                    case .failure(let err):
                        self.errorMessage = err.localizedDescription
                    }
                }
            }
        }
    }
}
