import { Controller } from "@hotwired/stimulus"
import { createConsumer } from "@rails/actioncable"

// Simple terminal implementation without xterm.js dependencies
export default class extends Controller {
    static targets = ["terminal"]
    static values = { projectId: Number, autoconnect: { type: Boolean, default: true } }

    connect() {
        this.commandBuffer = ""
        this.history = []
        this.historyIndex = -1
        this.isConnected = false

        // Listen for connect event from page script
        this.element.addEventListener('terminal:connect', () => this.initConnection())

        // Auto-connect if autoconnect is true (default behavior)
        if (this.autoconnectValue) {
            this.initConnection()
        }
    }

    initConnection() {
        if (this.isConnected) return
        this.isConnected = true

        // Create terminal display elements
        this.setupTerminal()

        // Connect to ActionCable
        this.consumer = createConsumer()
        this.channel = this.consumer.subscriptions.create(
            { channel: "WebTerminalChannel", project_id: this.projectIdValue },
            {
                connected: () => {
                    this.appendLine("Connected to terminal.", "success")
                    this.appendPrompt()
                    this.updateStatus("connected")
                },
                disconnected: () => {
                    this.appendLine("Disconnected from server.", "error")
                    this.updateStatus("disconnected")
                },
                rejected: () => {
                    this.appendLine("Connection rejected. Check if container is running.", "error")
                    this.updateStatus("error")
                },
                received: (data) => {
                    if (data.output) {
                        let output = data.output.replace(/\r\n/g, "\n").replace(/\r/g, "")
                        output = output.replace(/\n\$ $/, "").replace(/^\r?\n/, "")
                        if (output.trim()) {
                            this.appendLine(output)
                        }
                        this.appendPrompt()
                    }
                    if (data.error) {
                        this.appendLine(`Error: ${data.error}`, "error")
                        this.appendPrompt()
                    }
                    if (data.status && data.message) {
                        this.appendLine(`[${data.status}] ${data.message}`, "info")
                    }
                }
            }
        )

        // Handle keyboard input
        this.terminalTarget.addEventListener("keydown", (e) => this.handleKeydown(e))
        this.terminalTarget.focus()

        this.appendLine("Connecting to container...", "warning")
    }

    disconnect() {
        if (this.channel) this.channel.unsubscribe()
        if (this.consumer) this.consumer.disconnect()
    }

    updateStatus(status) {
        const dot = document.getElementById('status-dot')
        const text = document.getElementById('status-text')
        if (!dot || !text) return

        switch (status) {
            case 'connected':
                dot.style.background = '#3fb950'
                dot.style.animation = 'pulse 2s infinite'
                text.textContent = 'Connected'
                text.style.color = '#3fb950'
                break
            case 'disconnected':
                dot.style.background = '#6e7681'
                dot.style.animation = ''
                text.textContent = 'Disconnected'
                text.style.color = '#6e7681'
                break
            case 'error':
                dot.style.background = '#f85149'
                dot.style.animation = ''
                text.textContent = 'Error'
                text.style.color = '#f85149'
                break
        }
    }

    setupTerminal() {
        this.terminalTarget.innerHTML = ""
        this.terminalTarget.style.cssText = `
      font-family: "Menlo", "Monaco", "Courier New", monospace;
      font-size: 13px;
      line-height: 1.5;
      padding: 12px;
      background: #0d1117;
      color: #c9d1d9;
      height: 100%;
      overflow-y: auto;
      outline: none;
    `
        this.terminalTarget.setAttribute("tabindex", "0")

        this.outputDiv = document.createElement("div")
        this.terminalTarget.appendChild(this.outputDiv)

        this.inputLine = document.createElement("div")
        this.inputLine.style.display = "flex"
        this.inputLine.style.alignItems = "center"
        this.terminalTarget.appendChild(this.inputLine)

        this.promptSpan = document.createElement("span")
        this.promptSpan.textContent = "$ "
        this.promptSpan.style.color = "#3fb950"
        this.inputLine.appendChild(this.promptSpan)

        this.inputSpan = document.createElement("span")
        this.inputLine.appendChild(this.inputSpan)

        this.cursorSpan = document.createElement("span")
        this.cursorSpan.textContent = "█"
        this.cursorSpan.style.animation = "blink 1s step-end infinite"
        this.inputLine.appendChild(this.cursorSpan)

        // Add cursor blink animation if not already added
        if (!document.getElementById('terminal-styles')) {
            const style = document.createElement("style")
            style.id = 'terminal-styles'
            style.textContent = `
        @keyframes blink { 50% { opacity: 0; } }
        @keyframes pulse { 0%, 100% { opacity: 1; } 50% { opacity: 0.5; } }
      `
            document.head.appendChild(style)
        }
    }

    handleKeydown(e) {
        if (e.key === "F5" || e.key === "F12") return
        e.preventDefault()

        if (e.key === "Enter") {
            this.appendLine(`$ ${this.commandBuffer}`)
            if (this.commandBuffer.trim()) {
                this.history.push(this.commandBuffer)
                this.historyIndex = this.history.length
                this.channel.send({ input: this.commandBuffer })
            } else {
                this.appendPrompt()
            }
            this.commandBuffer = ""
            this.updateInput()

        } else if (e.key === "Backspace") {
            if (this.commandBuffer.length > 0) {
                this.commandBuffer = this.commandBuffer.slice(0, -1)
                this.updateInput()
            }

        } else if (e.key === "ArrowUp") {
            if (this.historyIndex > 0) {
                this.historyIndex--
                this.commandBuffer = this.history[this.historyIndex] || ""
                this.updateInput()
            }

        } else if (e.key === "ArrowDown") {
            if (this.historyIndex < this.history.length - 1) {
                this.historyIndex++
                this.commandBuffer = this.history[this.historyIndex] || ""
            } else {
                this.historyIndex = this.history.length
                this.commandBuffer = ""
            }
            this.updateInput()

        } else if (e.key === "c" && e.ctrlKey) {
            this.appendLine(`$ ${this.commandBuffer}^C`)
            this.commandBuffer = ""
            this.updateInput()
            this.appendPrompt()

        } else if (e.key === "l" && e.ctrlKey) {
            this.outputDiv.innerHTML = ""

        } else if (e.key.length === 1 && !e.ctrlKey && !e.metaKey) {
            this.commandBuffer += e.key
            this.updateInput()
        }
    }

    updateInput() {
        this.inputSpan.textContent = this.commandBuffer
        this.scrollToBottom()
    }

    appendLine(text, type = "normal") {
        const line = document.createElement("div")
        line.style.whiteSpace = "pre-wrap"
        line.style.wordBreak = "break-all"
        line.textContent = text

        switch (type) {
            case "error": line.style.color = "#ff7b72"; break
            case "success": line.style.color = "#3fb950"; break
            case "info": line.style.color = "#58a6ff"; break
            case "warning": line.style.color = "#d29922"; break
        }

        this.outputDiv.appendChild(line)
        this.scrollToBottom()
    }

    appendPrompt() {
        this.inputLine.style.display = "flex"
        this.scrollToBottom()
    }

    scrollToBottom() {
        this.terminalTarget.scrollTop = this.terminalTarget.scrollHeight
    }
}
