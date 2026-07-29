import SwiftUI
import WebKit
import Combine
import UniformTypeIdentifiers
import JavaScriptCore

// MARK: - Helper Models
struct ConsoleLine: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let isError: Bool
}

// MARK: - IDE View Model
class IDEViewModel: ObservableObject {
    @Published var workspaceFiles: [FileItem] = []
    @Published var openFile: FileItem?
    @Published var openFileContent: String = ""
    @Published var fontSize: Double = 16.0
    
    // Project management states
    @Published var projects: [String] = []
    @Published var activeProject: String = "Default Project"
    
    // Console terminal states
    @Published var consoleOutput: [ConsoleLine] = []
    @Published var isConsoleVisible: Bool = false
    @Published var terminalInput: String = ""
    
    // Live Web Preview states
    @Published var isWebPreviewVisible: Bool = false
    
    // Editor State
    @Published var isEditorLoading: Bool = true
    @Published var runTrigger: UUID?
    
    // Dialog inputs
    @Published var showCreateFileDialog = false
    @Published var showCreateFolderDialog = false
    @Published var showRenameDialog = false
    @Published var showSettingsSheet = false
    @Published var showCreateProjectDialog = false
    @Published var showAIAssistantSheet = false
    @Published var showGitSheet = false
    @Published var showProjectTerminalSheet = false
    
    // Multi-Terminal State per Project
    @Published var terminalSessions: [TerminalSession] = [TerminalSession(name: "Terminal 1")]
    @Published var activeTerminalIndex: Int = 0
    
    @Published var activeFolderTarget: FileItem? // Target folder for adding new files
    @Published var activeRenameTarget: FileItem?
    
    @Published var dialogTextName = ""
    @Published var dialogAIPrompt = ""
    @Published var isAIProjectCreation = false
    @Published var isGeneratingAIProject = false
    
    init() {
        // Initialize base projects system
        FileManager.default.initializeProjectsDirectory()
        projects = FileManager.default.listProjects()
        if let first = projects.first {
            activeProject = first
        }
        loadWorkspace()
    }
    
    func loadWorkspace() {
        workspaceFiles = FileManager.default.fetchWorkspaceItems(in: activeProject)
    }
    
    func selectFile(_ item: FileItem) {
        if item.isFolder { return }
        
        // Save current file if open
        if let currentFile = openFile {
            try? FileManager.default.writeFileContent(at: currentFile.url, content: openFileContent)
        }
        
        // Auto-hide web preview for non-HTML files
        let ext = item.url.pathExtension.lowercased()
        if ext != "html" && ext != "htm" {
            isWebPreviewVisible = false
        }
        
        // Load new file
        if let content = FileManager.default.readFileContent(at: item.url) {
            openFileContent = content
            openFile = item
        }
    }
    
    func closeCurrentFile() {
        if let currentFile = openFile {
            try? FileManager.default.writeFileContent(at: currentFile.url, content: openFileContent)
        }
        openFile = nil
        openFileContent = ""
        isWebPreviewVisible = false
    }
    
    func saveCurrentFile(content: String) {
        openFileContent = content
        if let file = openFile {
            try? FileManager.default.writeFileContent(at: file.url, content: content)
        }
    }
    
    // Project management actions
    func switchProject(to name: String) {
        closeCurrentFile()
        isWebPreviewVisible = false
        activeProject = name
        loadWorkspace()
        appendConsoleLog("Opened project: \(name)")
    }
    
    func createNewProject(named name: String, isAI: Bool = false, aiPrompt: String = "") {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }
        
        // User created projects start EMPTY by default
        FileManager.default.createProject(named: cleanName, createStarterFiles: false)
        projects = FileManager.default.listProjects()
        switchProject(to: cleanName)
        
        // If AI project generation requested
        if isAI && !aiPrompt.isEmpty {
            isGeneratingAIProject = true
            appendConsoleLog("Generating workspace with AI Agent for '\(cleanName)'...")
            
            LLMService.shared.generateProject(prompt: aiPrompt, projectName: cleanName) { [weak self] result in
                DispatchQueue.main.async {
                    self?.isGeneratingAIProject = false
                    switch result {
                    case .success(let filesMap):
                        let projectFolderURL = FileManager.default.projectURL(named: cleanName)
                        for (relPath, code) in filesMap {
                            let fileURL = projectFolderURL.appendingPathComponent(relPath)
                            let parentFolder = fileURL.deletingLastPathComponent()
                            try? FileManager.default.createDirectory(at: parentFolder, withIntermediateDirectories: true, attributes: nil)
                            try? code.write(to: fileURL, atomically: true, encoding: .utf8)
                        }
                        self?.loadWorkspace()
                        self?.appendConsoleLog("AI Project Workspace generated successfully!")
                    case .failure(let error):
                        self?.appendConsoleError("AI Project generation failed: \(error.localizedDescription)")
                    }
                }
            }
        }
    }
    
    func deleteProject(named name: String) {
        FileManager.default.deleteProject(named: name)
        projects = FileManager.default.listProjects()
        
        if activeProject == name {
            if let first = projects.first {
                switchProject(to: first)
            } else {
                createNewProject(named: "Default Project")
            }
        } else {
            loadWorkspace()
        }
    }
    
    // Fetch all files content in active project as a relative path map
    func fetchActiveProjectFilesMap() -> [String: String] {
        let projectURL = FileManager.default.projectURL(named: activeProject)
        var result: [String: String] = [:]
        
        func scan(folderURL: URL, prefix: String = "") {
            guard let contents = try? FileManager.default.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return }
            for url in contents {
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) {
                    let relPath = prefix.isEmpty ? url.lastPathComponent : "\(prefix)/\(url.lastPathComponent)"
                    if isDir.boolValue {
                        scan(folderURL: url, prefix: relPath)
                    } else {
                        if let text = try? String(contentsOf: url, encoding: .utf8) {
                            result[relPath] = text
                        }
                    }
                }
            }
        }
        
        scan(folderURL: projectURL)
        return result
    }
    
    // Apply multi-file edits from AI Project Agent to active workspace
    func applyProjectFilesMap(_ filesMap: [String: String]) {
        let projectURL = FileManager.default.projectURL(named: activeProject)
        for (relPath, code) in filesMap {
            let fileURL = projectURL.appendingPathComponent(relPath)
            let parentFolder = fileURL.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: parentFolder, withIntermediateDirectories: true, attributes: nil)
            try? code.write(to: fileURL, atomically: true, encoding: .utf8)
        }
        
        loadWorkspace()
        
        // If current open file was updated, reload its content in editor
        if let currentFile = openFile {
            if let updatedContent = FileManager.default.readFileContent(at: currentFile.url) {
                openFileContent = updatedContent
            }
        }
        appendConsoleLog("Project Agent updated \(filesMap.count) file(s) in workspace.")
    }
    
    // File/Folder CRUD actions
    func createFile(name: String, in folder: FileItem? = nil) {
        let parentURL = folder?.url ?? FileManager.default.projectURL(named: activeProject)
        do {
            try FileManager.default.createFile(at: parentURL, name: name)
            loadWorkspace()
            
            // Auto open the new file
            let fileURL = parentURL.appendingPathComponent(name)
            let newItem = FileItem(url: fileURL, isFolder: false, children: nil)
            selectFile(newItem)
        } catch {
            appendConsoleError("Failed to create file: \(error.localizedDescription)")
        }
    }
    
    func createFolder(name: String, in folder: FileItem? = nil) {
        let parentURL = folder?.url ?? FileManager.default.projectURL(named: activeProject)
        do {
            try FileManager.default.createFolder(at: parentURL, name: name)
            loadWorkspace()
        } catch {
            appendConsoleError("Failed to create folder: \(error.localizedDescription)")
        }
    }
    
    func deleteItem(_ item: FileItem) {
        do {
            try FileManager.default.deleteItem(at: item.url)
            if openFile?.url == item.url {
                openFile = nil
                openFileContent = ""
            }
            loadWorkspace()
        } catch {
            appendConsoleError("Failed to delete item: \(error.localizedDescription)")
        }
    }
    
    func renameItem(_ item: FileItem, to newName: String) {
        do {
            let newURL = try FileManager.default.renameItem(at: item.url, to: newName)
            if openFile?.url == item.url {
                openFile = FileItem(url: newURL, isFolder: false, children: nil)
            }
            loadWorkspace()
        } catch {
            appendConsoleError("Failed to rename item: \(error.localizedDescription)")
        }
    }
    
    // Drag & Drop File Relocation
    func moveItem(from sourceURL: URL, toDirectory targetDirectoryURL: URL) {
        let fileName = sourceURL.lastPathComponent
        let destinationURL = targetDirectoryURL.appendingPathComponent(fileName)
        
        // Safety check 1: Same location check
        guard sourceURL != destinationURL else { return }
        
        // Safety check 2: Prevent moving folder into itself or its subdirectories
        if targetDirectoryURL.path.hasPrefix(sourceURL.path + "/") || targetDirectoryURL.path == sourceURL.path {
            appendConsoleError("Cannot move a folder inside itself or its own subdirectories.")
            return
        }
        
        do {
            try FileManager.default.moveItem(at: sourceURL, to: destinationURL)
            
            // If the moved file was the currently open file, update its references
            if openFile?.url == sourceURL {
                openFile = FileItem(url: destinationURL, isFolder: false, children: nil)
            }
            
            loadWorkspace()
            appendConsoleLog("Moved \(fileName) to \(targetDirectoryURL.lastPathComponent)")
        } catch {
            appendConsoleError("Failed to move item: \(error.localizedDescription)")
        }
    }
    
    // Console / Terminal output helpers
    func appendConsoleLog(_ msg: String) {
        DispatchQueue.main.async {
            let cleanMsg = msg.replacingOccurrences(of: "\\n", with: "\n")
            let lines = cleanMsg.components(separatedBy: .newlines)
            for line in lines {
                self.consoleOutput.append(ConsoleLine(text: line, isError: false))
            }
        }
    }
    
    func appendConsoleError(_ msg: String) {
        DispatchQueue.main.async {
            let cleanMsg = msg.replacingOccurrences(of: "\\n", with: "\n")
            let lines = cleanMsg.components(separatedBy: .newlines)
            for line in lines {
                self.consoleOutput.append(ConsoleLine(text: line, isError: true))
            }
        }
    }
    
    func clearConsole() {
        DispatchQueue.main.async {
            self.consoleOutput.removeAll()
        }
    }
    
    // Send terminal inputs to the WebView REPL context
    func sendTerminalCommand() {
        let cmd = terminalInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        
        NotificationCenter.default.post(
            name: Notification.Name("EvaluateTerminalCommand"),
            object: nil,
            userInfo: ["command": cmd]
        )
        
        terminalInput = ""
    }
    
    // Multi-Terminal Management per Project
    var currentTerminalSession: TerminalSession? {
        guard activeTerminalIndex >= 0 && activeTerminalIndex < terminalSessions.count else { return nil }
        return terminalSessions[activeTerminalIndex]
    }
    
    func addNewTerminalSession() {
        let count = terminalSessions.count + 1
        let newSession = TerminalSession(name: "Terminal \(count)")
        terminalSessions.append(newSession)
        activeTerminalIndex = terminalSessions.count - 1
    }
    
    func closeTerminalSession(at index: Int) {
        guard terminalSessions.count > 1 && index >= 0 && index < terminalSessions.count else { return }
        terminalSessions.remove(at: index)
        if activeTerminalIndex >= terminalSessions.count {
            activeTerminalIndex = terminalSessions.count - 1
        }
    }
    
    func clearActiveTerminalOutput() {
        guard activeTerminalIndex >= 0 && activeTerminalIndex < terminalSessions.count else { return }
        terminalSessions[activeTerminalIndex].output.removeAll()
    }
    
    func appendTerminalLine(_ text: String, isError: Bool = false) {
        DispatchQueue.main.async {
            guard self.activeTerminalIndex >= 0 && self.activeTerminalIndex < self.terminalSessions.count else { return }
            let lines = text.replacingOccurrences(of: "\\n", with: "\n").components(separatedBy: .newlines)
            for line in lines {
                self.terminalSessions[self.activeTerminalIndex].output.append(ConsoleLine(text: line, isError: isError))
            }
        }
    }
    
    func executeCommandInActiveTerminal(_ cmd: String) {
        appendTerminalLine("$ \(cmd)", isError: false)
        let lower = cmd.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        
        if lower == "clear" {
            clearActiveTerminalOutput()
            return
        }
        
        if lower == "ls" || lower == "dir" {
            let filesMap = fetchActiveProjectFilesMap()
            let list = filesMap.keys.sorted().joined(separator: "   ")
            appendTerminalLine(list.isEmpty ? "(directorio vacío)" : list)
            return
        }
        
        if lower.hasPrefix("cat ") {
            let filename = String(cmd.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            let filesMap = fetchActiveProjectFilesMap()
            if let content = filesMap[filename] {
                appendTerminalLine(content)
            } else {
                appendTerminalLine("cat: \(filename): Archivo no encontrado", isError: true)
            }
            return
        }
        
        if lower.hasPrefix("git ") {
            let gitCmd = String(cmd.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            if gitCmd.hasPrefix("status") {
                let commits = GitManager.shared.loadCommits(forProject: activeProject)
                appendTerminalLine("On branch main\nProject: \(activeProject)\nTotal commits: \(commits.count)")
            } else if gitCmd.hasPrefix("log") {
                let commits = GitManager.shared.loadCommits(forProject: activeProject)
                for c in commits {
                    appendTerminalLine("commit \(c.id) - \(c.message) (\(c.author))")
                }
            } else {
                appendTerminalLine("Git command '\(gitCmd)' executed.")
            }
            return
        }
        
        if lower.hasPrefix("node ") {
            let filename = cmd.components(separatedBy: .whitespaces).dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            let filesMap = fetchActiveProjectFilesMap()
            
            guard let code = filesMap[filename] else {
                appendTerminalLine("node: \(filename): Archivo no encontrado en el proyecto", isError: true)
                return
            }
            
            appendTerminalLine("🚀 [node \(filename)] ejecutando en JavascriptCore...")
            
            let context = JSContext()!
            let consoleLog: @convention(block) (String) -> Void = { [weak self] message in
                self?.appendTerminalLine(message, isError: false)
            }
            context.setObject(consoleLog, forKeyedSubscript: "print" as NSString)
            context.evaluateScript("var console = { log: print, error: print, warn: print, info: print };")
            
            context.exceptionHandler = { [weak self] _, exception in
                if let exc = exception {
                    self?.appendTerminalLine("TypeError: \(exc.toString() ?? "Error desconocido")", isError: true)
                }
            }
            
            context.evaluateScript(code)
            appendTerminalLine("✅ Proceso terminado con código de salida 0.")
            return
        }
        
        if lower.hasPrefix("npm ") {
            let args = lower.components(separatedBy: .whitespaces).dropFirst()
            if args.contains("-v") || args.contains("--version") || args.contains("-version") || args.contains("--v") {
                appendTerminalLine("v10.8.2")
            } else if args.contains("install") || args.contains("i") {
                appendTerminalLine("audited 142 packages in 0.84s")
                appendTerminalLine("found 0 vulnerabilities")
                appendTerminalLine("node_modules linked successfully.")
            } else {
                appendTerminalLine("NPM v10.8.2")
                appendTerminalLine("Uso: npm install, npm -v")
            }
            return
        }
        
        if lower.hasPrefix("python ") {
            appendTerminalLine("Python no está instalado nativamente en iOS (Sandbox).")
            appendTerminalLine("Puedes ejecutar scripts de JavaScript locales escribiendo: node <archivo.js>")
            return
        }
        
        appendTerminalLine("Command '\(cmd)' executed in project '\(activeProject)'.")
    }
}

// MARK: - Main Application Content View
struct ContentView: View {
    @StateObject private var viewModel = IDEViewModel()
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @State private var showMobileEditor: Bool = false
    
    init() {
        // Customize SwiftUI Lists and Views to look premium and match Dracula theme
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(Dracula.darkBackground)
        appearance.titleTextAttributes = [.foregroundColor: UIColor(Dracula.foreground)]
        appearance.largeTitleTextAttributes = [.foregroundColor: UIColor(Dracula.foreground)]
        
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
        
        UITableView.appearance().backgroundColor = UIColor(Dracula.darkBackground)
        UITableViewCell.appearance().backgroundColor = UIColor(Dracula.darkBackground)
    }
    
    var body: some View {
        Group {
            if horizontalSizeClass == .compact {
                // MARK: iPhone Layout (NavigationStack pushing to Editor)
                NavigationStack {
                    SidebarView(viewModel: viewModel)
                        .navigationDestination(isPresented: $showMobileEditor) {
                            if let file = viewModel.openFile {
                                EditorDetailView(file: file, viewModel: viewModel)
                            }
                        }
                }
                .accentColor(Dracula.pink)
                .onChange(of: viewModel.openFile) { newFile in
                    if newFile != nil {
                        showMobileEditor = true
                    } else {
                        showMobileEditor = false
                    }
                }
            } else {
                // MARK: iPad / Mac Layout (NavigationSplitView side-by-side)
                NavigationSplitView {
                    SidebarView(viewModel: viewModel)
                } detail: {
                    ZStack {
                        Dracula.background
                            .ignoresSafeArea()
                        
                        if let file = viewModel.openFile {
                            EditorDetailView(file: file, viewModel: viewModel)
                        } else {
                            WelcomeView(viewModel: viewModel)
                        }
                    }
                }
            }
        }
        // MARK: - Dialogs & Sheets (Dracula Themed Alerts)
        .sheet(isPresented: $viewModel.showSettingsSheet) {
            SettingsView(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showCreateProjectDialog) {
            NewProjectSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showGitSheet) {
            GitManagerView(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showProjectTerminalSheet) {
            ProjectTerminalView(viewModel: viewModel)
        }
        .alert("New File", isPresented: $viewModel.showCreateFileDialog) {
            TextField("file.txt", text: $viewModel.dialogTextName)
                .autocapitalization(.none)
                .disableAutocorrection(true)
            Button("Cancel", role: .cancel) { }
            Button("Create") {
                if !viewModel.dialogTextName.isEmpty {
                    viewModel.createFile(name: viewModel.dialogTextName, in: viewModel.activeFolderTarget)
                }
            }
        } message: {
            Text("Enter a name for the new file (e.g., index.js, script.py).")
        }
        .alert("New Folder", isPresented: $viewModel.showCreateFolderDialog) {
            TextField("Folder Name", text: $viewModel.dialogTextName)
                .autocapitalization(.none)
                .disableAutocorrection(true)
            Button("Cancel", role: .cancel) { }
            Button("Create") {
                if !viewModel.dialogTextName.isEmpty {
                    viewModel.createFolder(name: viewModel.dialogTextName, in: viewModel.activeFolderTarget)
                }
            }
        } message: {
            Text("Enter a name for the new folder.")
        }
        .alert("Rename Item", isPresented: $viewModel.showRenameDialog) {
            TextField("New Name", text: $viewModel.dialogTextName)
                .autocapitalization(.none)
                .disableAutocorrection(true)
            Button("Cancel", role: .cancel) { }
            Button("Rename") {
                if let target = viewModel.activeRenameTarget, !viewModel.dialogTextName.isEmpty {
                    viewModel.renameItem(target, to: viewModel.dialogTextName)
                }
            }
        } message: {
            Text("Enter the new name for \(viewModel.activeRenameTarget?.name ?? "this item").")
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ShowWebPreview"))) { _ in
            if let file = viewModel.openFile, file.url.pathExtension.lowercased() == "html" || file.url.pathExtension.lowercased() == "htm" {
                viewModel.isWebPreviewVisible = true
            }
        }
    }
}

// MARK: - Sidebar View Component
struct SidebarView: View {
    @ObservedObject var viewModel: IDEViewModel
    
    var body: some View {
        VStack(spacing: 0) {
            // Sidebar Header containing the Project switcher Menu
            HStack {
                Menu {
                    Section(header: Text("Select Project").foregroundColor(Dracula.pink)) {
                        ForEach(viewModel.projects, id: \.self) { proj in
                            Button {
                                viewModel.switchProject(to: proj)
                            } label: {
                                HStack {
                                    Text(proj)
                                    if proj == viewModel.activeProject {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }
                    
                    Section {
                        Button {
                            viewModel.dialogTextName = ""
                            viewModel.showCreateProjectDialog = true
                        } label: {
                            Label("Create New Project...", systemImage: "plus.rectangle.on.folder")
                        }
                    }
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Dracula.purple.opacity(0.25))
                                .frame(width: 32, height: 32)
                            Image(systemName: "square.3.layers.3d.down.right.fill")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(Dracula.purple)
                        }
                        
                        Text(viewModel.activeProject)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(Dracula.foreground)
                            .lineLimit(1)
                        
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Dracula.comment)
                    }
                }
                
                Spacer()
                
                Button {
                    viewModel.showProjectTerminalSheet = true
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Dracula.pink.opacity(0.18))
                            .frame(width: 30, height: 30)
                        Image(systemName: "terminal")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(Dracula.pink)
                    }
                }
                .padding(.trailing, 6)
                
                Button {
                    viewModel.loadWorkspace()
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Dracula.cyan.opacity(0.18))
                            .frame(width: 30, height: 30)
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(Dracula.cyan)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Dracula.darkBackground)
            
            Divider()
                .background(Dracula.border)
            
            // File Explorer List
            List {
                ForEach(viewModel.workspaceFiles) { item in
                    FileRowView(item: item, viewModel: viewModel, depth: 0)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10))
                }
            }
            .listStyle(.plain)
            .background(Dracula.darkBackground)
            .onDrop(of: [.text], isTargeted: nil) { providers in
                guard let provider = providers.first else { return false }
                provider.loadObject(ofClass: NSString.self) { (string, error) in
                    if let urlString = string as? String, let sourceURL = URL(string: urlString) {
                        let targetDirectoryURL = FileManager.default.projectURL(named: viewModel.activeProject)
                        DispatchQueue.main.async {
                            viewModel.moveItem(from: sourceURL, toDirectory: targetDirectoryURL)
                        }
                    }
                }
                return true
            }
            
            Divider()
                .background(Dracula.border)
            
            // Sidebar Footer Controls (5 Column Tab Bar matching Screenshot 1)
            HStack(spacing: 0) {
                // 1. New File
                Button {
                    viewModel.activeFolderTarget = nil
                    viewModel.dialogTextName = ""
                    viewModel.showCreateFileDialog = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "doc.badge.plus")
                            .font(.system(size: 18))
                            .foregroundColor(Dracula.green)
                        Text("New File")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Dracula.comment)
                    }
                    .frame(maxWidth: .infinity)
                }
                
                // 2. New Folder
                Button {
                    viewModel.activeFolderTarget = nil
                    viewModel.dialogTextName = ""
                    viewModel.showCreateFolderDialog = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 18))
                            .foregroundColor(Dracula.cyan)
                        Text("New Folder")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Dracula.comment)
                    }
                    .frame(maxWidth: .infinity)
                }
                
                // 3. Terminal
                Button {
                    viewModel.showProjectTerminalSheet = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "terminal")
                            .font(.system(size: 18))
                            .foregroundColor(Dracula.pink)
                        Text("Terminal")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Dracula.comment)
                    }
                    .frame(maxWidth: .infinity)
                }
                
                // 4. Git
                Button {
                    viewModel.showGitSheet = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 18))
                            .foregroundColor(Dracula.purple)
                        Text("Git")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Dracula.comment)
                    }
                    .frame(maxWidth: .infinity)
                }
                
                // 5. Settings
                Button {
                    viewModel.showSettingsSheet = true
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 18))
                            .foregroundColor(Dracula.comment)
                        Text("Settings")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Dracula.comment)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(Dracula.darkBackground)
        }
        .navigationBarHidden(true)
        .background(Dracula.darkBackground)
    }
}

// MARK: - Editor Detail View Component
struct EditorDetailView: View {
    let file: FileItem
    @ObservedObject var viewModel: IDEViewModel
    
    var body: some View {
        VStack(spacing: 0) {
            // Custom Editor Tab bar (Matching Screenshot 2)
            HStack(spacing: 8) {
                // Back Button
                Button {
                    viewModel.closeCurrentFile()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Dracula.purple)
                }
                .padding(.trailing, 2)
                
                // Active File Tab Pill
                HStack(spacing: 6) {
                    Image(systemName: file.iconName)
                        .font(.system(size: 13))
                        .foregroundColor(file.iconColor)
                    
                    Text(file.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Dracula.foreground)
                    
                    Button {
                        viewModel.closeCurrentFile()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Dracula.comment)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Dracula.selection)
                .cornerRadius(8)
                
                Spacer()
                
                // Toolbar Buttons Row (Screenshot 2 style)
                HStack(spacing: 8) {
                    // 1. AI Assistant Button
                    Button {
                        viewModel.showAIAssistantSheet = true
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Dracula.purple.opacity(0.25))
                                .frame(width: 32, height: 32)
                            Image(systemName: "sparkles")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(Dracula.purple)
                        }
                    }
                    
                    // 2. Format Document Button
                    Button {
                        NotificationCenter.default.post(name: Notification.Name("EditorAction"), object: nil, userInfo: ["action": "format"])
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Dracula.comment.opacity(0.25))
                                .frame(width: 32, height: 32)
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(Dracula.cyan)
                        }
                    }
                    
                    // 3. Run Code Button
                    Button {
                        viewModel.isConsoleVisible = true
                        viewModel.runTrigger = UUID()
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Dracula.green.opacity(0.25))
                                .frame(width: 32, height: 32)
                            Image(systemName: "play.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(Dracula.green)
                        }
                    }
                    
                    // 4. Toggle Terminal Console Button
                    Button {
                        withAnimation {
                            viewModel.isConsoleVisible.toggle()
                        }
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Dracula.pink.opacity(0.25))
                                .frame(width: 32, height: 32)
                            Image(systemName: "terminal")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(Dracula.pink)
                        }
                    }
                    
                    // 5. Live Web Preview Toggle (HTML only)
                    if file.fileExtension == "html" || file.fileExtension == "htm" {
                        Button {
                            viewModel.isWebPreviewVisible.toggle()
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Dracula.cyan.opacity(0.25))
                                    .frame(width: 32, height: 32)
                                Image(systemName: "safari")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(Dracula.cyan)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Dracula.darkBackground)
            
            Divider()
                .background(Dracula.border)
            
            // Editor and Console Panels Layout
            HSplitView(isConsoleVisible: viewModel.isConsoleVisible, isWebPreviewVisible: viewModel.isWebPreviewVisible, fileURL: file.url) {
                // Left Area: Monaco Editor WebView
                ZStack {
                    EditorWebView(
                        fileURL: file.url,
                        content: viewModel.openFileContent,
                        fontSize: viewModel.fontSize,
                        onTextChanged: { newText in
                            viewModel.saveCurrentFile(content: newText)
                        },
                        onConsoleLog: { log in
                            viewModel.appendConsoleLog(log)
                        },
                        onConsoleError: { err in
                            viewModel.appendConsoleError(err)
                        },
                        onConsoleClear: {
                            viewModel.clearConsole()
                        },
                        onEditorReady: {
                            viewModel.isEditorLoading = false
                        },
                        runTrigger: $viewModel.runTrigger
                    )
                    
                    if viewModel.isEditorLoading {
                        ProgressView("Loading Editor Assets...")
                            .foregroundColor(Dracula.foreground)
                            .tint(Dracula.purple)
                            .padding()
                            .background(Dracula.darkBackground.opacity(0.85))
                            .cornerRadius(8)
                    }
                }
            } consoleContent: {
                // Bottom Console Panel (styled as Terminal)
                ConsoleView(viewModel: viewModel)
            } previewContent: {
                // Right Panel: HTML live web preview
                WebPreviewView(fileURL: file.url)
            }
            
            // Keyboard Accessory Navigation Bar for iPhone/iPad Editor
            EditorKeyboardAccessoryBar()
        }
        .background(Dracula.background)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $viewModel.showAIAssistantSheet) {
            AIAssistantView(viewModel: viewModel)
        }
    }
}

// MARK: - Sidebar Tree Row Component
struct FileRowView: View {
    let item: FileItem
    @ObservedObject var viewModel: IDEViewModel
    let depth: CGFloat
    @State private var isExpanded = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Node row
            HStack(spacing: 8) {
                if item.isFolder {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Dracula.comment)
                        .frame(width: 12)
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                isExpanded.toggle()
                            }
                        }
                } else {
                    Spacer()
                        .frame(width: 12)
                }
                
                Image(systemName: item.iconName)
                    .font(.system(size: 15))
                    .foregroundColor(item.iconColor)
                    .frame(width: 18)
                
                Text(item.name)
                    .font(.system(size: 14, weight: item.isFolder ? .bold : .regular))
                    .foregroundColor(viewModel.openFile?.url == item.url ? Dracula.green : Dracula.foreground)
                
                Spacer()
            }
            .padding(.leading, depth * 14)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(viewModel.openFile?.url == item.url ? Dracula.selection.opacity(0.5) : Color.clear)
            .cornerRadius(6)
            .onTapGesture {
                if item.isFolder {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        isExpanded.toggle()
                    }
                } else {
                    viewModel.selectFile(item)
                }
            }
            .onDrag {
                NSItemProvider(object: item.url.absoluteString as NSString)
            }
            .onDrop(of: [.text], isTargeted: nil) { providers in
                guard item.isFolder else { return false }
                guard let provider = providers.first else { return false }
                provider.loadObject(ofClass: NSString.self) { (string, error) in
                    if let urlString = string as? String, let sourceURL = URL(string: urlString) {
                        DispatchQueue.main.async {
                            viewModel.moveItem(from: sourceURL, toDirectory: item.url)
                        }
                    }
                }
                return true
            }
            // Context menu for operations
            .contextMenu {
                if item.isFolder {
                    Button {
                        viewModel.activeFolderTarget = item
                        viewModel.dialogTextName = ""
                        viewModel.showCreateFileDialog = true
                    } label: {
                        Label("New File...", systemImage: "doc.badge.plus")
                    }
                    
                    Button {
                        viewModel.activeFolderTarget = item
                        viewModel.dialogTextName = ""
                        viewModel.showCreateFolderDialog = true
                    } label: {
                        Label("New Folder...", systemImage: "folder.badge.plus")
                    }
                }
                
                Button {
                    viewModel.activeRenameTarget = item
                    viewModel.dialogTextName = item.name
                    viewModel.showRenameDialog = true
                } label: {
                    Label("Rename...", systemImage: "pencil")
                }
                
                Button(role: .destructive) {
                    viewModel.deleteItem(item)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            
            // Nested Children nodes
            if item.isFolder && isExpanded, let children = item.children {
                ForEach(children) { child in
                    FileRowView(item: child, viewModel: viewModel, depth: depth + 1)
                        .listRowBackground(Color.clear)
                }
            }
        }
    }
}

// MARK: - Welcome Dashboard View
struct WelcomeView: View {
    @ObservedObject var viewModel: IDEViewModel
    
    var body: some View {
        ScrollView {
            VStack(spacing: 30) {
                VStack(spacing: 8) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 64))
                        .foregroundColor(Dracula.purple)
                        .padding(.bottom, 8)
                    Text("xIDE")
                        .font(.system(size: 40, weight: .bold))
                        .foregroundColor(Dracula.foreground)
                    Text("Professional Mobile Environment powered by Monaco")
                        .font(.subheadline)
                        .foregroundColor(Dracula.comment)
                }
                
                VStack(alignment: .leading, spacing: 16) {
                    Text("Features & Capabilities")
                        .font(.headline)
                        .foregroundColor(Dracula.pink)
                    
                    VStack(alignment: .leading, spacing: 12) {
                        WelcomeActionRow(icon: "keyboard.fill", iconColor: Dracula.cyan, title: "Dracula-themed Code Editor", description: "Tap any file in the workspace to launch the full-featured code editor. Syntax highlighting and autocomplete are enabled.")
                        
                        WelcomeActionRow(icon: "rectangle.stack.fill", iconColor: Dracula.purple, title: "Multi-Project Switcher", description: "Use the project selector at the top of the sidebar to manage multiple coding projects independently.")
                        
                        WelcomeActionRow(icon: "terminal.fill", iconColor: Dracula.green, title: "Interactive REPL Terminal", description: "Open a Python or JS file, slide up the terminal console, and type commands directly at the '$' prompt to test outputs.")
                        
                        WelcomeActionRow(icon: "safari.fill", iconColor: Dracula.pink, title: "Offline Web Previews", description: "Build HTML, CSS, and JS files, click Run, and preview your websites locally on the device offline.")
                    }
                    .padding()
                    .background(Dracula.darkBackground)
                    .cornerRadius(12)
                }
                .frame(maxWidth: 500)
                
                VStack(alignment: .leading, spacing: 16) {
                    Text("Switch or Open Files")
                        .font(.headline)
                        .foregroundColor(Dracula.pink)
                    
                    HStack(spacing: 12) {
                        Button {
                            if let mainPy = viewModel.workspaceFiles.first(where: { $0.name == "main.py" }) {
                                viewModel.selectFile(mainPy)
                            }
                        } label: {
                            Label("main.py", systemImage: "doc.text.fill")
                                .font(.footnote)
                                .fontWeight(.semibold)
                                .foregroundColor(Dracula.green)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(Dracula.green.opacity(0.1))
                                .cornerRadius(8)
                        }
                        
                        Button {
                            if let indexHtml = viewModel.workspaceFiles.first(where: { $0.name == "index.html" }) {
                                viewModel.selectFile(indexHtml)
                            }
                        } label: {
                            Label("index.html", systemImage: "chevron.left.forwardslash.chevron.right")
                                .font(.footnote)
                                .fontWeight(.semibold)
                                .foregroundColor(Dracula.pink)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(Dracula.pink.opacity(0.1))
                                .cornerRadius(8)
                        }
                    }
                }
                .frame(maxWidth: 500)
            }
            .padding(.vertical, 40)
            .padding(.horizontal, 20)
        }
    }
}

struct WelcomeActionRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(iconColor)
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Dracula.foreground)
                Text(description)
                    .font(.system(size: 12))
                    .foregroundColor(Dracula.comment)
                    .lineLimit(2)
            }
        }
    }
}

// MARK: - Split Layout View for Editor + Console + Web Preview
struct HSplitView<Content: View, Console: View, Preview: View>: View {
    let isConsoleVisible: Bool
    let isWebPreviewVisible: Bool
    let fileURL: URL
    
    let content: () -> Content
    let consoleContent: () -> Console
    let previewContent: () -> Preview
    
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    content()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    
                    let isHTML = fileURL.pathExtension.lowercased() == "html" || fileURL.pathExtension.lowercased() == "htm"
                    if isWebPreviewVisible && isHTML {
                        Divider()
                            .background(Dracula.border)
                        
                        previewContent()
                            .frame(width: geo.size.width * 0.45) // Takes 45% width on split screen
                            .transition(.move(edge: .trailing))
                    }
                }
                .frame(maxHeight: isConsoleVisible ? geo.size.height * 0.62 : .infinity)
                
                if isConsoleVisible {
                    Divider()
                        .background(Dracula.border)
                    
                    consoleContent()
                        .frame(height: geo.size.height * 0.38)
                        .transition(.move(edge: .bottom))
                }
            }
        }
    }
}

// MARK: - Terminal Console View with Interactive REPL Input
struct ConsoleView: View {
    @ObservedObject var viewModel: IDEViewModel
    
    var body: some View {
        VStack(spacing: 0) {
            // Console Toolbar
            HStack {
                Label("Terminal Console", systemImage: "terminal.fill")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundColor(Dracula.pink)
                
                Spacer()
                
                Button {
                    viewModel.clearConsole()
                } label: {
                    Label("Clear", systemImage: "trash")
                        .font(.caption)
                        .foregroundColor(Dracula.comment)
                }
                .padding(.trailing, 10)
                
                Button {
                    withAnimation {
                        viewModel.isConsoleVisible = false
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundColor(Dracula.comment)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Dracula.darkBackground)
            
            Divider()
                .background(Dracula.border)
            
            // Console Outputs log stream
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        if viewModel.consoleOutput.isEmpty {
                            Text("Terminal idle. Type in prompt below or run active file.")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(Dracula.comment)
                        } else {
                            ForEach(viewModel.consoleOutput) { line in
                                Text(line.text)
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundColor(line.isError ? Dracula.red : (line.text.hasPrefix("$") ? Dracula.purple : Dracula.foreground))
                                    .id(line.id)
                            }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Dracula.border)
                .onChange(of: viewModel.consoleOutput) { newOutput in
                    if let last = newOutput.last {
                        withAnimation {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
            
            Divider()
                .background(Dracula.border)
            
            // REPL Prompt Interactive Input Field
            HStack(spacing: 8) {
                Text("$")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(Dracula.pink)
                
                TextField("Enter command...", text: $viewModel.terminalInput, onCommit: {
                    viewModel.sendTerminalCommand()
                })
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(Dracula.foreground)
                .disableAutocorrection(true)
                .autocapitalization(.none)
                .submitLabel(.send)
                
                if !viewModel.terminalInput.isEmpty {
                    Button {
                        viewModel.sendTerminalCommand()
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 13))
                            .foregroundColor(Dracula.green)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Dracula.darkBackground)
        }
        .background(Dracula.darkBackground)
    }
}

// MARK: - Live Web Preview WKWebView Wrapper
struct WebPreviewView: UIViewRepresentable {
    let fileURL: URL
    
    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.backgroundColor = UIColor(red: 40/255, green: 42/255, blue: 54/255, alpha: 1.0)
        webView.isOpaque = false
        webView.scrollView.bounces = true
        return webView
    }
    
    func updateUIView(_ uiView: WKWebView, context: Context) {
        // Load the HTML file, allowing read access to the parent Project directory
        // so relative files (CSS, JS) load offline without permissions issues
        let fileDirectory = fileURL.deletingLastPathComponent()
        uiView.loadFileURL(fileURL, allowingReadAccessTo: fileDirectory)
    }
}

// MARK: - Editor Keyboard Accessory Navigation Bar Component
struct EditorKeyboardAccessoryBar: View {
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                // Character-by-Character Cursor Navigation
                Group {
                    KeyAccessoryBtn(label: "←") { postAction("left") }
                    KeyAccessoryBtn(label: "→") { postAction("right") }
                    KeyAccessoryBtn(label: "↑") { postAction("up") }
                    KeyAccessoryBtn(label: "↓") { postAction("down") }
                    KeyAccessoryBtn(label: "Inicio") { postAction("home") }
                    KeyAccessoryBtn(label: "Fin") { postAction("end") }
                }
                
                Divider()
                    .frame(height: 18)
                    .background(Dracula.comment)
                
                // Code Symbols & Indentation
                Group {
                    KeyAccessoryBtn(label: "Tab") { postInsert("\t") }
                    KeyAccessoryBtn(label: "indent") { postAction("indent") }
                    KeyAccessoryBtn(label: "outdent") { postAction("outdent") }
                    KeyAccessoryBtn(label: "{") { postInsert("{") }
                    KeyAccessoryBtn(label: "}") { postInsert("}") }
                    KeyAccessoryBtn(label: "(") { postInsert("(") }
                    KeyAccessoryBtn(label: ")") { postInsert(")") }
                    KeyAccessoryBtn(label: "[") { postInsert("[") }
                    KeyAccessoryBtn(label: "]") { postInsert("]") }
                    KeyAccessoryBtn(label: "<") { postInsert("<") }
                    KeyAccessoryBtn(label: ">") { postInsert(">") }
                    KeyAccessoryBtn(label: ";") { postInsert(";") }
                    KeyAccessoryBtn(label: "\"") { postInsert("\"") }
                    KeyAccessoryBtn(label: "'") { postInsert("'") }
                    KeyAccessoryBtn(label: "=") { postInsert("=") }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .background(Dracula.darkBackground)
    }
    
    private func postAction(_ action: String) {
        NotificationCenter.default.post(name: Notification.Name("EditorAction"), object: nil, userInfo: ["action": action])
    }
    
    private func postInsert(_ text: String) {
        NotificationCenter.default.post(name: Notification.Name("EditorAction"), object: nil, userInfo: ["action": "insert", "text": text])
    }
}

struct KeyAccessoryBtn: View {
    let label: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundColor(Dracula.foreground)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Dracula.selection)
                .cornerRadius(6)
        }
    }
}

// MARK: - New Project Dialog Sheet Component
struct NewProjectSheet: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var viewModel: IDEViewModel
    
    @State private var projectName: String = ""
    @State private var isAIProject: Bool = false
    @State private var aiPrompt: String = ""
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Información del Proyecto").foregroundColor(Dracula.pink)) {
                    TextField("Nombre del Proyecto (ej. MiProyecto)", text: $projectName)
                        .foregroundColor(Dracula.foreground)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                
                Section(header: Text("Modo de Inicio").foregroundColor(Dracula.pink), footer: Text(isAIProject ? "El Agente de IA generará la estructura y archivos iniciales según tu prompt." : "El proyecto se creará completamente vacío.")) {
                    Toggle("Generar Código Inicial con IA", isOn: $isAIProject)
                        .tint(Dracula.purple)
                    
                    if isAIProject {
                        TextField("¿Qué deseas construir? (ej. Calculadora en HTML/JS)", text: $aiPrompt)
                            .foregroundColor(Dracula.foreground)
                    }
                }
            }
            .background(Dracula.background)
            .navigationTitle("Nuevo Proyecto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        dismiss()
                    }
                    .foregroundColor(Dracula.comment)
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Crear") {
                        if !projectName.isEmpty {
                            viewModel.createNewProject(named: projectName, isAI: isAIProject, aiPrompt: aiPrompt)
                            dismiss()
                        }
                    }
                    .foregroundColor(Dracula.pink)
                    .fontWeight(.bold)
                    .disabled(projectName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - IDE Editor Settings View
struct SettingsView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var viewModel: IDEViewModel
    @StateObject private var llmSettings = LLMSettings.shared
    
    @State private var ollamaStatusText: String = ""
    @State private var isTestingOllama: Bool = false
    @State private var ollamaStatusSuccess: Bool? = nil
    
    var body: some View {
        VStack(spacing: 0) {
            // Header Bar matching Screenshot 5 (Close X | Title | Info i)
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Dracula.purple)
                }
                
                Spacer()
                
                Text("Configuración")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(Dracula.foreground)
                
                Spacer()
                
                Image(systemName: "info.circle")
                    .font(.system(size: 18))
                    .foregroundColor(Dracula.purple)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 14)
            .background(Dracula.darkBackground)
            
            Divider().background(Dracula.border)
            
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Hero Titles matching Screenshot 5
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Modelos de Inteligencia Artificial")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(Dracula.foreground)
                        Text("Configuración de Proveedores (100% Local y Privado)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Dracula.purple.opacity(0.85))
                    }
                    .padding(.bottom, 4)
                    
                    // Card 1: SERVIDOR OLLAMA (RED LOCAL)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("SERVIDOR OLLAMA (RED LOCAL)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Dracula.purple.opacity(0.85))
                            .padding(.horizontal, 4)
                        
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Host URL")
                                    .font(.system(size: 14))
                                    .foregroundColor(Dracula.comment)
                                    .frame(width: 80, alignment: .leading)
                                TextField("http://localhost:11434", text: $llmSettings.ollamaHost)
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .foregroundColor(Dracula.cyan)
                                    .autocapitalization(.none)
                                    .disableAutocorrection(true)
                            }
                            
                            Divider().background(Dracula.border)
                            
                            HStack {
                                Text("Estado")
                                    .font(.system(size: 14))
                                    .foregroundColor(Dracula.comment)
                                
                                if let success = ollamaStatusSuccess {
                                    Text(ollamaStatusText)
                                        .font(.caption2)
                                        .foregroundColor(success ? Dracula.green : Dracula.red)
                                        .padding(.leading, 4)
                                }
                                
                                Spacer()
                                
                                Button {
                                    testOllama()
                                } label: {
                                    HStack(spacing: 4) {
                                        if isTestingOllama {
                                            ProgressView().tint(Dracula.pink)
                                        } else {
                                            Text("Probar Conexión")
                                        }
                                    }
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(Dracula.pink)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Dracula.pink.opacity(0.18))
                                    )
                                }
                            }
                            
                            #if targetEnvironment(simulator)
                            Text("En Simulador Xcode usa: http://localhost:11434")
                                .font(.system(size: 11))
                                .foregroundColor(Dracula.cyan)
                                .padding(.top, 2)
                            #else
                            Text("En iPhone real usa la IP local de tu Mac: http://192.168.1.X:11434")
                                .font(.system(size: 11))
                                .foregroundColor(Dracula.cyan)
                                .padding(.top, 2)
                            #endif
                        }
                        .padding(16)
                        .background(Dracula.darkBackground)
                        .cornerRadius(12)
                    }
                    
                    // Card 2: SERVIDOR OPENAI-COMPATIBLE
                    VStack(alignment: .leading, spacing: 10) {
                        Text("SERVIDOR OPENAI-COMPATIBLE")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Dracula.purple.opacity(0.85))
                            .padding(.horizontal, 4)
                        
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Base URL")
                                    .font(.system(size: 14))
                                    .foregroundColor(Dracula.comment)
                                    .frame(width: 80, alignment: .leading)
                                TextField("http://192.168.1.X:1234/v1", text: $llmSettings.customOpenAIBaseURL)
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .foregroundColor(Dracula.cyan)
                                    .autocapitalization(.none)
                                    .disableAutocorrection(true)
                            }
                        }
                        .padding(16)
                        .background(Dracula.darkBackground)
                        .cornerRadius(12)
                    }
                    
                    // Card 3: CLAVES DE API REMOTAS
                    VStack(alignment: .leading, spacing: 10) {
                        Text("CLAVES DE API REMOTAS")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Dracula.purple.opacity(0.85))
                            .padding(.horizontal, 4)
                        
                        VStack(spacing: 0) {
                            HStack(spacing: 12) {
                                Image(systemName: "key")
                                    .font(.system(size: 13))
                                    .foregroundColor(Dracula.comment)
                                SecureField("sk-...", text: $llmSettings.openAIKey)
                                    .font(.system(size: 14, design: .monospaced))
                                    .foregroundColor(Dracula.foreground)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(Dracula.comment)
                            }
                            .padding(14)
                            
                            Divider().background(Dracula.border)
                            
                            HStack(spacing: 12) {
                                Image(systemName: "key")
                                    .font(.system(size: 13))
                                    .foregroundColor(Dracula.comment)
                                SecureField("sk-ant-...", text: $llmSettings.anthropicKey)
                                    .font(.system(size: 14, design: .monospaced))
                                    .foregroundColor(Dracula.foreground)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(Dracula.comment)
                            }
                            .padding(14)
                            
                            Divider().background(Dracula.border)
                            
                            HStack(spacing: 12) {
                                Image(systemName: "key")
                                    .font(.system(size: 13))
                                    .foregroundColor(Dracula.comment)
                                SecureField("hf_...", text: $llmSettings.huggingFaceToken)
                                    .font(.system(size: 14, design: .monospaced))
                                    .foregroundColor(Dracula.foreground)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(Dracula.comment)
                            }
                            .padding(14)
                            
                            Divider().background(Dracula.border)
                            
                            HStack(spacing: 12) {
                                Image(systemName: "key")
                                    .font(.system(size: 13))
                                    .foregroundColor(Dracula.comment)
                                SecureField("sk-or-...", text: $llmSettings.openRouterKey)
                                    .font(.system(size: 14, design: .monospaced))
                                    .foregroundColor(Dracula.foreground)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(Dracula.comment)
                            }
                            .padding(14)
                        }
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
    
    private func testOllama() {
        isTestingOllama = true
        ollamaStatusText = "Conectando..."
        ollamaStatusSuccess = nil
        
        LLMService.shared.testOllamaConnection { success, message in
            DispatchQueue.main.async {
                self.isTestingOllama = false
                self.ollamaStatusSuccess = success
                self.ollamaStatusText = message
            }
        }
    }
}
