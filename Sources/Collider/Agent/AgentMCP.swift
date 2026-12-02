import Foundation
import ColliderKit

/// Full JSON-RPC 2.0 MCP Server over stdio (`collider mcp` or `~/Applications/Collider.app/Contents/MacOS/Collider mcp`).
/// Exposes every `AgentCommand` as a typed MCP tool (`tools/list`, `tools/call`) plus live studio MCP resources (`resources/list`, `resources/read`).
enum AgentMCP {
    static func serve() {
        while let line = readLine(strippingNewline: true) {
            guard let data = line.data(using: .utf8),
                  let message = try? JSONSerialization.jsonObject(with: data) as? JSONObject else { continue }
            guard let id = message["id"] else { continue }
            let method = message["method"] as? String ?? ""
            let params = message["params"] as? JSONObject ?? [:]
            var reply: JSONObject = ["jsonrpc": "2.0", "id": id]
            switch method {
            case "initialize":
                reply["result"] = [
                    "protocolVersion": params["protocolVersion"] as? String ?? "2025-06-18",
                    "capabilities": [
                        "tools": [:] as JSONObject,
                        "resources": [:] as JSONObject,
                    ],
                    "serverInfo": [
                        "name": "collider",
                        "version": "1.0.0",
                    ],
                    "instructions": "Live MCP server for Collider (Elektron Analog Rytm MK1/MK2 OS 1.70 macOS studio). Controls the running Collider.app window and CoreMIDI/SysEx engine in real time. Destructive tools preview changes unless yes=true.",
                ]
            case "ping":
                reply["result"] = [:] as JSONObject
            case "tools/list":
                reply["result"] = ["tools": AgentCommands.all.map(tool)]
            case "tools/call":
                reply["result"] = call(params)
            case "resources/list":
                reply["result"] = ["resources": resourceList]
            case "resources/read":
                reply["result"] = readResource(params)
            default:
                reply["error"] = ["code": -32601, "message": "unknown method \(method)"]
            }
            print(JSON.string(reply))
            fflush(stdout)
        }
    }

    private static func tool(_ command: AgentCommand) -> JSONObject {
        var schema = AgentCLI.schema(command)
        schema["name"] = command.name.replacingOccurrences(of: " ", with: "_")
        schema["annotations"] = ["readOnlyHint": command.readOnly, "destructiveHint": command.destructive]
        schema["readOnly"] = nil
        schema["destructive"] = nil
        return schema
    }

    private static func call(_ params: JSONObject) -> JSONObject {
        let name = (params["name"] as? String ?? "").replacingOccurrences(of: "_", with: " ")
        let arguments = (params["arguments"] as? JSONObject ?? [:]).mapValues { val -> String in
            if let num = val as? NSNumber, CFGetTypeID(num) == CFBooleanGetTypeID() {
                return num.boolValue ? "true" : "false"
            }
            return "\(val)"
        }
        do {
            guard AgentCommands.all.contains(where: { $0.name == name }) else { throw AgentError.usage("unknown tool \(name)") }
            let reply = try AgentSocket.send(JSON.data(["command": name, "args": arguments]), launch: true)
            let object = (try? JSONSerialization.jsonObject(with: reply) as? JSONObject) ?? [:]
            let ok = object["ok"] as? Bool == true
            return [
                "content": [["type": "text", "text": JSON.string(ok ? object["result"] ?? [:] : object["error"] ?? [:])]],
                "isError": !ok,
            ]
        } catch let error as AgentError {
            return ["content": [["type": "text", "text": JSON.string(error.json)]], "isError": true]
        } catch {
            return ["content": [["type": "text", "text": error.localizedDescription]], "isError": true]
        }
    }

    private static var resourceList: [JSONObject] {
        [
            [
                "uri": "collider://live/status",
                "name": "Live Studio Status",
                "description": "Current active Kit, selected Track, BPM, Deck, Pad Mode, and MIDI connection state.",
                "mimeType": "application/json",
            ],
            [
                "uri": "collider://live/kit",
                "name": "Active Analog Rytm Kit",
                "description": "Full 12-track synthesis, sample, filter, amp, LFO, Master FX, Scene, and Performance state.",
                "mimeType": "application/json",
            ],
            [
                "uri": "collider://live/pattern",
                "name": "Active 64-Step Pattern",
                "description": "Current 12-track step triggers, Euclidean settings, microtiming, and Trig Conditions.",
                "mimeType": "application/json",
            ],
            [
                "uri": "collider://catalog/machines",
                "name": "OS 1.70 Machine & Track Catalog",
                "description": "All 34 Analog Rytm OS 1.70 synthesis engines, parameter ranges, and per-track hardware allow-lists.",
                "mimeType": "application/json",
            ],
        ]
    }

    private static func readResource(_ params: JSONObject) -> JSONObject {
        let uri = params["uri"] as? String ?? ""
        let commandName: String? = switch uri {
        case "collider://live/status": "status"
        case "collider://live/kit": "kits show"
        case "collider://live/pattern": "pattern show"
        case "collider://catalog/machines": "machines list"
        default: nil
        }
        guard let commandName,
              let reply = try? AgentSocket.send(JSON.data(["command": commandName, "args": [:] as [String: String]]), launch: true),
              let object = try? JSONSerialization.jsonObject(with: reply) as? JSONObject,
              object["ok"] as? Bool == true else {
            return ["contents": [["uri": uri, "mimeType": "application/json", "text": JSON.string(["error": "unknown or unavailable resource \(uri)"])]]]
        }
        return [
            "contents": [[
                "uri": uri,
                "mimeType": "application/json",
                "text": JSON.string(object["result"] ?? [:]),
            ]],
        ]
    }
}
