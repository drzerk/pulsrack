import Foundation

/// Starts the CLI or MCP server (`collider mcp`) when arguments follow the binary name; otherwise opens the macOS app.
@main
enum Main {
    static func main() {
        if let code = AgentCLI.runIfRequested() { exit(code) }
        ColliderApp.main()
    }
}
