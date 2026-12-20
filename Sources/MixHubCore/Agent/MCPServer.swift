import Foundation

/// A single client per process. No socket, global registration or live repository access.
public struct MCPServer {
    var session: AgentSession
    private var initialized = false
    private let directory: URL?

    init(session: AgentSession, directory: URL? = nil) {
        self.session = session
        self.directory = directory
    }

    public static func run(directory: URL) throws {
        let url = directory.appendingPathComponent("turn.json")
        let session = try JSONDecoder().decode(AgentSession.self, from: Data(contentsOf: url))
        var server = MCPServer(session: session, directory: directory)
        while let line = readLine() {
            if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
            if var response = server.respond(Data(line.utf8)) {
                response.append(10)
                try FileHandle.standardOutput.write(contentsOf: response)
            }
        }
    }

    mutating func respond(_ data: Data) -> Data? {
        var id: Any = NSNull()
        func reply(_ key: String, _ value: Any) -> Data? {
            try? JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": id, key: value])
        }
        func failure(_ code: Int, _ message: String) -> Data? {
            reply("error", ["code": code, "message": message] as Arguments)
        }
        guard let raw = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) else {
            return failure(-32700, "Parse error")
        }
        guard let request = raw as? Arguments, request.string("jsonrpc") == "2.0",
            let method = request.string("method")
        else { return failure(-32600, "Invalid request") }
        guard let requestID = request["id"] else { return nil }
        id = requestID
        let params = request["params"] as? Arguments ?? [:]
        if method == "ping" { return reply("result", Arguments()) }
        if method == "initialize" {
            let versions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
            let version = params.string("protocolVersion") ?? ""
            initialized = true
            return reply(
                "result",
                [
                    "protocolVersion": versions.contains(version) ? version : versions[0],
                    "serverInfo": ["name": "mixhub", "version": "1.0"],
                    "capabilities": ["tools": ["listChanged": false]],
                ] as Arguments)
        }
        guard initialized else { return failure(-32002, "Initialize first") }
        switch method {
        case "tools/list":
            return reply("result", ["tools": AgentTool.catalog.map(\.schema)])
        case "tools/call":
            guard let name = params.string("name"), let args = (params["arguments"] ?? Arguments()) as? Arguments
            else { return failure(-32602, "Invalid tool parameters") }
            func content(_ text: String, error: Bool) -> Data? {
                reply("result", ["content": [["type": "text", "text": text]], "isError": error] as Arguments)
            }
            do {
                var draft = session
                let message = try draft.call(name, args)
                if let directory {
                    try JSONEncoder().encode(draft).write(
                        to: directory.appendingPathComponent("turn.json"), options: .atomic)
                }
                session = draft
                return content(message.isEmpty ? "No matches." : message, error: false)
            } catch let error as AgentError {
                return content(error.localizedDescription, error: true)
            } catch {
                return content("Could not record the draft.", error: true)
            }
        default: return failure(-32601, "Method not found")
        }
    }
}
