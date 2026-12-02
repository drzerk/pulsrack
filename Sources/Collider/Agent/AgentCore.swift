import Foundation

typealias JSONObject = [String: Any]

struct AgentCommand {
    struct Param {
        enum Kind: String { case string, integer, boolean }
        var name: String
        var kind: Kind = .string
        var required = false
        var positional = false
        var help: String
    }

    var name: String
    var summary: String
    var params: [Param] = []
    var example: String
    var readOnly = false
    var destructive = false
    var run: (Args, AppModel) throws -> Any
}

struct Args {
    var values: [String: String]

    func string(_ name: String) -> String? { values[name] }

    func required(_ name: String) throws -> String {
        guard let value = values[name], !value.isEmpty else { throw AgentError.usage("missing --\(name)") }
        return value
    }

    func int(_ name: String, default fallback: Int) throws -> Int {
        guard let raw = values[name] else { return fallback }
        guard let value = Int(raw) else { throw AgentError.usage("--\(name) must be a whole number, not \"\(raw)\"") }
        return value
    }

    func optionalInt(_ name: String) throws -> Int? {
        guard let raw = values[name], !raw.isEmpty else { return nil }
        guard let value = Int(raw) else { throw AgentError.usage("--\(name) must be a whole number, not \"\(raw)\"") }
        return value
    }

    func bool(_ name: String) throws -> Bool? {
        guard let raw = values[name] else { return nil }
        switch raw.lowercased() {
        case "", "true", "yes", "1": return true
        case "false", "no", "0": return false
        default: throw AgentError.usage("--\(name) must be true or false, not \"\(raw)\"")
        }
    }

    var confirmed: Bool { (try? bool("yes")) == true }
}

nonisolated struct AgentError: Error {
    var code: String
    var message: String
    var exit: Int32

    static func usage(_ message: String) -> AgentError { AgentError(code: "usage", message: message, exit: 2) }
    static func notFound(_ message: String) -> AgentError { AgentError(code: "not_found", message: message, exit: 3) }
    static func invalid(_ message: String) -> AgentError { AgentError(code: "invalid", message: message, exit: 1) }
    static func unavailable(_ message: String) -> AgentError { AgentError(code: "app_unavailable", message: message, exit: 4) }

    var json: JSONObject { ["ok": false, "error": ["code": code, "message": message]] }
}

enum AgentRouter {
    static var model: AppModel?

    static func handle(_ request: Data) -> Data {
        let reply: JSONObject
        do {
            guard let object = try JSONSerialization.jsonObject(with: request) as? JSONObject,
                  let name = object["command"] as? String else { throw AgentError.usage("bad request") }
            guard let command = AgentCommands.all.first(where: { $0.name == name }) else {
                throw AgentError.usage("unknown command \"\(name)\". Run `collider help`")
            }
            guard let model else { throw AgentError.unavailable("Collider is still starting. Try again") }
            let args = Args(values: object["args"] as? [String: String] ?? [:])
            reply = ["ok": true, "result": try command.run(args, model)]
        } catch let error as AgentError {
            reply = error.json
        } catch {
            reply = AgentError.invalid(error.localizedDescription).json
        }
        return JSON.data(reply)
    }
}

nonisolated enum JSON {
    static func data(_ object: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data("{}".utf8)
    }

    static func string(_ object: Any) -> String {
        String(decoding: data(object), as: UTF8.self)
    }

    static func date(_ date: Date) -> String {
        date.formatted(.iso8601)
    }
}

nonisolated enum AgentBinary {
    static var url: URL {
        var size: UInt32 = 0
        _NSGetExecutablePath(nil, &size)
        var buffer = [CChar](repeating: 0, count: Int(size))
        let path = _NSGetExecutablePath(&buffer, &size) == 0
            ? String(decoding: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
            : CommandLine.arguments[0]
        return URL(fileURLWithPath: path).resolvingSymlinksInPath()
    }
}
