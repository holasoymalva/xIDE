import Foundation

struct EditorHTML {
    static let content: String = """
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover">
    <title>xIDE Monaco Editor</title>
    <!-- Load RequireJS and Monaco Editor from CDN fallback -->
    <script src="https://cdnjs.cloudflare.com/ajax/libs/require.js/2.3.6/require.min.js"></script>
    <style>
        html, body {
            margin: 0;
            padding: 0;
            width: 100%;
            height: 100%;
            overflow: hidden;
            background-color: #282a36; /* Dracula Theme background */
        }
        #editor-container {
            width: 100%;
            height: 100%;
        }
        /* Style scrollbar to match Dracula theme */
        ::-webkit-scrollbar {
            width: 10px;
            height: 10px;
        }
        ::-webkit-scrollbar-track {
            background: #282a36;
        }
        ::-webkit-scrollbar-thumb {
            background: #44475a;
            border-radius: 5px;
        }
        ::-webkit-scrollbar-thumb:hover {
            background: #6272a4;
        }
    </style>
</head>
<body>
    <div id="editor-container"></div>
    
    <script>
        var editor;
        var currentFileName = "";
        var currentFileLanguage = "";
        var pyodideInstance = null;

        // Configure Monaco Editor path
        require.config({ paths: { 'vs': 'https://cdnjs.cloudflare.com/ajax/libs/monaco-editor/0.39.0/min/vs' }});

        require(['vs/editor/editor.main'], function() {
            // 1. Define Dracula Theme
            monaco.editor.defineTheme('dracula', {
                base: 'vs-dark',
                inherit: true,
                rules: [
                    { token: '', foreground: 'f8f8f2', background: '282a36' },
                    { token: 'comment', foreground: '6272a4', fontStyle: 'italic' },
                    { token: 'string', foreground: 'f1fa8c' },
                    { token: 'keyword', foreground: 'ff79c6' },
                    { token: 'number', foreground: 'bd93f9' },
                    { token: 'regexp', foreground: 'ffb86c' },
                    { token: 'type', foreground: '8be9fd' },
                    { token: 'class', foreground: '50fa7b' },
                    { token: 'function', foreground: '50fa7b' },
                    { token: 'variable', foreground: 'f8f8f2' },
                    { token: 'constant', foreground: 'bd93f9' },
                    { token: 'operator', foreground: 'ff79c6' },
                    { token: 'tag', foreground: 'ff79c6' },
                    { token: 'attribute.name', foreground: '50fa7b' },
                    { token: 'attribute.value', foreground: 'f1fa8c' }
                ],
                colors: {
                    'editor.background': '#282a36',
                    'editor.foreground': '#f8f8f2',
                    'editor.lineHighlightBackground': '#44475a55',
                    'editor.lineHighlightBorder': '#44475a00',
                    'editor.selectionBackground': '#44475a99',
                    'editor.inactiveSelectionBackground': '#44475a55',
                    'editorCursor.foreground': '#f8f8f0',
                    'editorWhitespace.foreground': '#3B3A32',
                    'editorIndentGuide.background': '#3B3A32',
                    'editorIndentGuide.activeBackground': '#9D550F',
                    'editorLineNumber.foreground': '#6272a4',
                    'editorLineNumber.activeForeground': '#f8f8f2',
                    'scrollbarSlider.background': '#44475a77',
                    'scrollbarSlider.hoverBackground': '#6272a4aa',
                    'scrollbarSlider.activeBackground': '#bd93f9aa',
                    'minimap.background': '#282a36'
                }
            });

            // 2. Register Extensions (Tailwind CSS IntelliSense, Auto Close Tag, ESLint Diagnostics)
            registerTailwindIntellisense();
            registerPathIntellisense();

            // 3. Initialize Monaco Editor
            editor = monaco.editor.create(document.getElementById('editor-container'), {
                value: 'Select or create a file to start coding...',
                language: 'plaintext',
                theme: 'dracula',
                automaticLayout: true,
                minimap: { enabled: false },
                wordWrap: 'on',
                fontSize: 16,
                fontFamily: 'SFMono-Regular, Consolas, "Liberation Mono", Menlo, Courier, monospace',
                lineHeight: 22,
                cursorBlinking: 'smooth',
                cursorSmoothCaretAnimation: 'on',
                roundedSelection: true,
                padding: { top: 8 },
                scrollbar: {
                    verticalScrollbarSize: 8,
                    horizontalScrollbarSize: 8
                },
                readOnly: true,
                formatOnType: true,
                formatOnPaste: true
            });

            // 4. Register Auto Close Tag listener
            setupAutoCloseTag();

            // 5. Notify Native App that Monaco is ready
            sendMessageToNative({ type: 'ready' });

            // 6. Set change listener to sync code edits
            editor.onDidChangeModelContent(function() {
                var content = editor.getValue();
                sendMessageToNative({
                    type: 'textChanged',
                    content: content
                });
            });
        });

        // Communication Bridge Helper
        function sendMessageToNative(message) {
            if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.ideBridge) {
                window.webkit.messageHandlers.ideBridge.postMessage(message);
            }
        }

        // --- EXTENSIONS & POWER TOOLS ---

        // Tailwind CSS IntelliSense completion provider
        function registerTailwindIntellisense() {
            var tailwindClasses = [
                'flex', 'flex-row', 'flex-col', 'flex-wrap', 'items-center', 'items-start', 'items-end',
                'justify-center', 'justify-between', 'justify-around', 'justify-start', 'justify-end',
                'grid', 'grid-cols-1', 'grid-cols-2', 'grid-cols-3', 'grid-cols-4', 'grid-cols-12', 'gap-2', 'gap-4', 'gap-6',
                'p-1', 'p-2', 'p-3', 'p-4', 'p-6', 'p-8', 'px-2', 'px-4', 'py-2', 'py-4',
                'm-1', 'm-2', 'm-4', 'mx-auto', 'my-2', 'mt-4', 'mb-4',
                'bg-slate-900', 'bg-gray-800', 'bg-zinc-900', 'bg-indigo-600', 'bg-purple-600', 'bg-blue-500', 'bg-emerald-500', 'bg-rose-500',
                'text-white', 'text-gray-100', 'text-gray-400', 'text-sm', 'text-base', 'text-lg', 'text-xl', 'text-2xl', 'font-bold', 'font-semibold',
                'rounded', 'rounded-md', 'rounded-lg', 'rounded-xl', 'rounded-full',
                'shadow', 'shadow-md', 'shadow-lg', 'shadow-xl',
                'border', 'border-gray-700', 'border-purple-500',
                'w-full', 'w-1/2', 'h-full', 'h-screen', 'min-h-screen', 'transition', 'duration-200', 'hover:bg-purple-700'
            ];

            monaco.languages.registerCompletionItemProvider('html', {
                triggerCharacters: [' ', '"', "'", '-'],
                provideCompletionItems: function(model, position) {
                    var lineUntilPosition = model.getValueInRange({
                        startLineNumber: position.lineNumber,
                        startColumn: 1,
                        endLineNumber: position.lineNumber,
                        endColumn: position.column
                    });
                    if (!lineUntilPosition.includes('class=')) return { suggestions: [] };
                    
                    var suggestions = tailwindClasses.map(function(cls) {
                        return {
                            label: cls,
                            kind: monaco.languages.CompletionItemKind.Keyword,
                            insertText: cls,
                            detail: 'Tailwind CSS Utility'
                        };
                    });
                    return { suggestions: suggestions };
                }
            });
        }

        // Path IntelliSense completion provider
        function registerPathIntellisense() {
            var commonPaths = ['./style.css', './script.js', './index.html', './main.py', '../', 'utils/'];
            monaco.languages.registerCompletionItemProvider('html', {
                triggerCharacters: ['/', '.', '"', "'"],
                provideCompletionItems: function(model, position) {
                    var suggestions = commonPaths.map(function(p) {
                        return {
                            label: p,
                            kind: monaco.languages.CompletionItemKind.File,
                            insertText: p,
                            detail: 'Workspace Path'
                        };
                    });
                    return { suggestions: suggestions };
                }
            });
        }

        // Auto Close Tag Feature for HTML
        function setupAutoCloseTag() {
            if (!editor) return;
            editor.onDidChangeModelContent(function(event) {
                if (currentFileLanguage !== 'html') return;
                var changes = event.changes;
                if (!changes || changes.length === 0) return;
                var lastChange = changes[0];
                
                if (lastChange.text === '>') {
                    var position = editor.getPosition();
                    var model = editor.getModel();
                    var lineContent = model.getLineContent(position.lineNumber);
                    var textBefore = lineContent.substring(0, position.column - 1);
                    var match = textBefore.match(/<([a-zA-Z0-9]+)[^>]*>$/);
                    
                    if (match && match[1]) {
                        var tagName = match[1];
                        var selfClosing = ['img', 'input', 'br', 'hr', 'meta', 'link'];
                        if (!selfClosing.includes(tagName.toLowerCase())) {
                            var closeTag = '</' + tagName + '>';
                            editor.executeEdits('auto-close-tag', [{
                                range: new monaco.Range(position.lineNumber, position.column, position.lineNumber, position.column),
                                text: closeTag
                            }]);
                            editor.setPosition(position);
                        }
                    }
                }
            });
        }

        // Format Document using Monaco Action
        window.formatDocument = function() {
            if (!editor) return;
            editor.getAction('editor.action.formatDocument').run();
        };

        // --- IPHONE CHARACTER CURSOR NAVIGATION API ---
        window.moveCursorLeft = function() {
            if (!editor) return;
            var pos = editor.getPosition();
            if (pos.column > 1) {
                editor.setPosition({ lineNumber: pos.lineNumber, column: pos.column - 1 });
            } else if (pos.lineNumber > 1) {
                var prevLen = editor.getModel().getLineLength(pos.lineNumber - 1);
                editor.setPosition({ lineNumber: pos.lineNumber - 1, column: prevLen + 1 });
            }
            editor.focus();
        };

        window.moveCursorRight = function() {
            if (!editor) return;
            var pos = editor.getPosition();
            var maxCol = editor.getModel().getLineLength(pos.lineNumber) + 1;
            if (pos.column < maxCol) {
                editor.setPosition({ lineNumber: pos.lineNumber, column: pos.column + 1 });
            } else if (pos.lineNumber < editor.getModel().getLineCount()) {
                editor.setPosition({ lineNumber: pos.lineNumber + 1, column: 1 });
            }
            editor.focus();
        };

        window.moveCursorUp = function() {
            if (!editor) return;
            var pos = editor.getPosition();
            if (pos.lineNumber > 1) {
                editor.setPosition({ lineNumber: pos.lineNumber - 1, column: Math.min(pos.column, editor.getModel().getLineLength(pos.lineNumber - 1) + 1) });
            }
            editor.focus();
        };

        window.moveCursorDown = function() {
            if (!editor) return;
            var pos = editor.getPosition();
            if (pos.lineNumber < editor.getModel().getLineCount()) {
                editor.setPosition({ lineNumber: pos.lineNumber + 1, column: Math.min(pos.column, editor.getModel().getLineLength(pos.lineNumber + 1) + 1) });
            }
            editor.focus();
        };

        window.moveCursorToLineStart = function() {
            if (!editor) return;
            var pos = editor.getPosition();
            editor.setPosition({ lineNumber: pos.lineNumber, column: 1 });
            editor.focus();
        };

        window.moveCursorToLineEnd = function() {
            if (!editor) return;
            var pos = editor.getPosition();
            var maxCol = editor.getModel().getLineLength(pos.lineNumber) + 1;
            editor.setPosition({ lineNumber: pos.lineNumber, column: maxCol });
            editor.focus();
        };

        window.insertTextAtCursor = function(text) {
            if (!editor) return;
            var selection = editor.getSelection();
            var id = { major: 1, minor: 1 };
            var op = { identifier: id, range: selection, text: text, forceMoveMarkers: true };
            editor.executeEdits('keyboard-accessory', [op]);
            editor.focus();
        };

        window.indentCode = function() {
            if (!editor) return;
            editor.getAction('editor.action.indentLines').run();
        };

        window.outdentCode = function() {
            if (!editor) return;
            editor.getAction('editor.action.outdentLines').run();
        };

        // --- Functions called by Native Swift code ---

        // Open a file in the editor
        window.openFile = function(fileName, content, extension) {
            if (!editor) return;
            
            currentFileName = fileName;
            
            // Map file extension to Monaco Language IDs (JAVA REMOVED)
            var languageMap = {
                'html': 'html',
                'htm': 'html',
                'css': 'css',
                'js': 'javascript',
                'ts': 'typescript',
                'py': 'python',
                'json': 'json',
                'md': 'markdown',
                'txt': 'plaintext',
                'cpp': 'cpp',
                'c': 'c',
                'swift': 'swift',
                'sh': 'shell'
            };
            
            var language = languageMap[extension] || 'plaintext';
            currentFileLanguage = language;
            
            // Set model content and language
            var oldModel = editor.getModel();
            var newModel = monaco.editor.createModel(content, language);
            editor.setModel(newModel);
            if (oldModel) oldModel.dispose();
            
            editor.updateOptions({ readOnly: false });
            
            // Focus after a short delay so the keyboard responds properly
            setTimeout(function() {
                editor.focus();
            }, 100);
        };

        // Get current code content
        window.getFileContent = function() {
            if (!editor) return "";
            return editor.getValue();
        };

        // Update font size
        window.updateFontSize = function(size) {
            if (!editor) return;
            editor.updateOptions({ fontSize: size });
        };

        // Helper to load Pyodide script dynamically
        function loadPyodideDynamically() {
            if (window.loadPyodide) return Promise.resolve();
            
            return new Promise(function(resolve, reject) {
                sendMessageToNative({ type: 'consoleLog', message: 'Downloading Pyodide runtime from CDN...' });
                var script = document.createElement('script');
                script.src = "https://cdn.jsdelivr.net/pyodide/v0.23.4/full/pyodide.js";
                
                var oldDefine = window.define;
                window.define = undefined;

                script.onload = function() {
                    window.define = oldDefine;
                    if (typeof loadPyodide !== 'undefined') {
                        resolve();
                    } else {
                        reject(new Error("Failed to initialize loadPyodide global variable."));
                    }
                };
                script.onerror = function() {
                    window.define = oldDefine;
                    reject(new Error("Network Error: Failed to fetch Python WASM runtime from CDN. Make sure you are online."));
                };
                document.head.appendChild(script);
            });
        }

        // --- RUNNING CODE: Python & Javascript runners ---

        // Javascript execution runner
        window.runJavascriptCode = function(code) {
            sendMessageToNative({ type: 'consoleClear' });
            sendMessageToNative({ type: 'consoleLog', message: 'Running JavaScript...' });
            sendMessageToNative({ type: 'consoleLog', message: '----------------------------------------' });

            var originalLog = console.log;
            var originalError = console.error;
            
            console.log = function() {
                var message = Array.from(arguments).map(arg => {
                    if (typeof arg === 'object') {
                        try { return JSON.stringify(arg, null, 2); } catch(e) { return String(arg); }
                    }
                    return String(arg);
                }).join(' ');
                sendMessageToNative({ type: 'consoleLog', message: message });
                originalLog.apply(console, arguments);
            };

            console.error = function() {
                var message = Array.from(arguments).map(arg => String(arg)).join(' ');
                sendMessageToNative({ type: 'consoleError', message: message });
                originalError.apply(console, arguments);
            };

            try {
                var result = window.eval(code);
                if (result !== undefined) {
                    sendMessageToNative({ type: 'consoleLog', message: '\nResult: ' + result });
                }
            } catch (error) {
                sendMessageToNative({ type: 'consoleError', message: '\nRuntime Error: ' + error.message });
            } finally {
                console.log = originalLog;
                console.error = originalError;
                sendMessageToNative({ type: 'consoleLog', message: '----------------------------------------' });
                sendMessageToNative({ type: 'consoleLog', message: 'Execution Finished.' });
            }
        };

        // Python execution runner using Pyodide
        window.runPythonCode = async function(code) {
            sendMessageToNative({ type: 'consoleClear' });
            
            var cleanCode = code || '';
            if (cleanCode.startsWith('```')) {
                var lines = cleanCode.split('\n');
                lines.shift();
                if (lines.length > 0 && lines[lines.length - 1].trim().startsWith('```')) {
                    lines.pop();
                }
                cleanCode = lines.join('\n');
            }
            
            try {
                await loadPyodideDynamically();
                
                sendMessageToNative({ type: 'consoleLog', message: 'Initializing Pyodide Python Engine...' });
                if (!pyodideInstance) {
                    pyodideInstance = await loadPyodide({
                        indexURL: "https://cdn.jsdelivr.net/pyodide/v0.23.4/full/"
                    });
                }
                
                sendMessageToNative({ type: 'consoleLog', message: 'Python Engine Ready. Executing script...' });
                sendMessageToNative({ type: 'consoleLog', message: '----------------------------------------' });
                
                pyodideInstance.setStdout({
                    batched: function(text) {
                        sendMessageToNative({ type: 'consoleLog', message: text });
                    }
                });
                
                pyodideInstance.setStderr({
                    batched: function(text) {
                        sendMessageToNative({ type: 'consoleError', message: text });
                    }
                });
                
                await pyodideInstance.runPythonAsync(cleanCode);
                
                sendMessageToNative({ type: 'consoleLog', message: '----------------------------------------' });
                sendMessageToNative({ type: 'consoleLog', message: 'Execution Finished.' });
            } catch (error) {
                sendMessageToNative({ type: 'consoleError', message: '\nPython Exception: ' + (error.message || error) });
                sendMessageToNative({ type: 'consoleLog', message: '----------------------------------------' });
            }
        };

        // Evaluate custom commands in the interactive console REPL
        window.evaluateTerminalCommand = async function(command, extension) {
            if (extension === 'py') {
                try {
                    await loadPyodideDynamically();
                    
                    if (!pyodideInstance) {
                        sendMessageToNative({ type: 'consoleLog', message: 'Initializing Pyodide Python Engine...' });
                        pyodideInstance = await loadPyodide({
                            indexURL: "https://cdn.jsdelivr.net/pyodide/v0.23.4/full/"
                        });
                        pyodideInstance.setStdout({
                            batched: function(text) {
                                sendMessageToNative({ type: 'consoleLog', message: text });
                            }
                        });
                        pyodideInstance.setStderr({
                            batched: function(text) {
                                sendMessageToNative({ type: 'consoleError', message: text });
                            }
                        });
                        sendMessageToNative({ type: 'consoleLog', message: 'Python Engine Ready.' });
                    }
                    
                    let result = await pyodideInstance.runPythonAsync(command);
                    if (result !== undefined && result !== null) {
                        sendMessageToNative({ type: 'consoleLog', message: String(result) });
                    }
                } catch (error) {
                    sendMessageToNative({ type: 'consoleError', message: 'Python Exception: ' + error.message });
                }
            } else if (extension === 'js') {
                var originalLog = console.log;
                var originalError = console.error;
                
                console.log = function() {
                    var message = Array.from(arguments).map(arg => {
                        if (typeof arg === 'object') {
                            try { return JSON.stringify(arg); } catch(e) { return String(arg); }
                        }
                        return String(arg);
                    }).join(' ');
                    sendMessageToNative({ type: 'consoleLog', message: message });
                    originalLog.apply(console, arguments);
                };

                console.error = function() {
                    var message = Array.from(arguments).map(arg => String(arg)).join(' ');
                    sendMessageToNative({ type: 'consoleError', message: message });
                    originalError.apply(console, arguments);
                };

                try {
                    var result = window.eval(command);
                    if (result !== undefined && result !== null) {
                        sendMessageToNative({ type: 'consoleLog', message: '=> ' + String(result) });
                    }
                } catch (error) {
                    sendMessageToNative({ type: 'consoleError', message: 'Error: ' + error.message });
                } finally {
                    console.log = originalLog;
                    console.error = originalError;
                }
            } else {
                sendMessageToNative({ type: 'consoleError', message: 'Error: Interactive REPL is only supported for Python (.py) and JavaScript (.js) contexts.' });
            }
        };
    </script>
</body>
</html>
"""
}
