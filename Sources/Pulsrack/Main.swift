import Foundation

/// Starts the CLI or MCP server (`pulsrack mcp`) when arguments follow the binary name; otherwise opens the macOS app.
@main
enum Main {
    static func main() {
        if let code = AgentCLI.runIfRequested() { exit(code) }
        PulsrackApp.main()
    }
}
