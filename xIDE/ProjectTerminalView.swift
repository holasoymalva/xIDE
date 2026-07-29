import SwiftUI

// MARK: - Terminal Session Model
struct TerminalSession: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var output: [ConsoleLine] = []
}

// MARK: - Project Multi-Terminal Sheet / Drawer
struct ProjectTerminalView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var viewModel: IDEViewModel
    
    @State private var commandInput: String = ""
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Header with Terminal Sessions Bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(viewModel.terminalSessions.enumerated()), id: \.element.id) { index, session in
                            Button {
                                viewModel.activeTerminalIndex = index
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "terminal.fill")
                                        .font(.system(size: 11))
                                    Text(session.name)
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                    
                                    if viewModel.terminalSessions.count > 1 {
                                        Button {
                                            viewModel.closeTerminalSession(at: index)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 9, weight: .bold))
                                                .foregroundColor(Dracula.comment)
                                        }
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(viewModel.activeTerminalIndex == index ? Dracula.purple : Dracula.darkBackground)
                                .foregroundColor(viewModel.activeTerminalIndex == index ? Dracula.foreground : Dracula.comment)
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(viewModel.activeTerminalIndex == index ? Dracula.purple : Dracula.border, lineWidth: 1)
                                )
                            }
                        }
                        
                        // "+" New Terminal Button
                        Button {
                            viewModel.addNewTerminalSession()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                Text("Nueva")
                                    .font(.caption)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Dracula.darkBackground)
                            .foregroundColor(Dracula.green)
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Dracula.green.opacity(0.5), lineWidth: 1)
                            )
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }
                .background(Dracula.darkBackground)
                
                Divider().background(Dracula.border)
                
                // Active Terminal Console Log Output
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            if let activeSession = viewModel.currentTerminalSession, !activeSession.output.isEmpty {
                                ForEach(activeSession.output) { line in
                                    Text(line.text)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(line.isError ? Dracula.red : Dracula.foreground)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id(line.id)
                                }
                            } else {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Terminal de Proyecto: \(viewModel.activeProject)")
                                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                                        .foregroundColor(Dracula.cyan)
                                    Text("Comandos útiles: node <archivo>, npm start, ls, cat <archivo>, git status, clear")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(Dracula.comment)
                                }
                                .padding(.vertical, 10)
                            }
                        }
                        .padding(12)
                    }
                    .background(Dracula.background)
                    .onChange(of: viewModel.currentTerminalSession?.output.count) { _ in
                        if let lastId = viewModel.currentTerminalSession?.output.last?.id {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        }
                    }
                }
                
                Divider().background(Dracula.border)
                
                // Terminal Input Bar
                HStack(spacing: 8) {
                    Text("$")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundColor(Dracula.pink)
                    
                    TextField("Enter command (e.g. node server.js, ls, git status)...", text: $commandInput)
                        .font(.system(size: 13, design: .monospaced))
                        .textFieldStyle(.plain)
                        .foregroundColor(Dracula.foreground)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .onSubmit {
                            runCommand()
                        }
                    
                    if !commandInput.isEmpty {
                        Button {
                            commandInput = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(Dracula.comment)
                        }
                    }
                    
                    Button {
                        runCommand()
                    } label: {
                        Image(systemName: "return")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(commandInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Dracula.comment : Dracula.green)
                    }
                    .disabled(commandInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(10)
                .background(Dracula.darkBackground)
            }
            .navigationTitle("Terminal (\(viewModel.activeProject))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Limpiar") {
                        viewModel.clearActiveTerminalOutput()
                    }
                    .foregroundColor(Dracula.yellow)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cerrar") {
                        dismiss()
                    }
                    .foregroundColor(Dracula.pink)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
    
    private func runCommand() {
        let cmd = commandInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        
        viewModel.executeCommandInActiveTerminal(cmd)
        commandInput = ""
    }
}
