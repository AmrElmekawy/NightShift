import Foundation
import Testing

@testable import MixHubCore

@Suite("Agent and MCP")
struct AgentTests {
    @Test func discoveryAndRead() throws {
        let base = SeedData.makeStarterState()
        var server = MCPServer(session: AgentSession(state: base))
        func request(_ method: String, _ params: [String: Any] = [:]) throws -> [String: Any] {
            let data = try JSONSerialization.data(withJSONObject: [
                "jsonrpc": "2.0", "id": 7, "method": method, "params": params,
            ])
            let response = server.respond(data)
            let reply = try #require(response)
            let object = try #require(JSONSerialization.jsonObject(with: reply) as? [String: Any])
            #expect(object["id"] as? Int == 7)
            return try #require(object["result"] as? [String: Any])
        }
        let hello = try request("initialize", ["protocolVersion": "2025-06-18"])
        #expect(hello["protocolVersion"] as? String == "2025-06-18")
        let tools = try #require(request("tools/list")["tools"] as? [[String: Any]])
        let workspaceTool = try #require(tools.first { ($0["name"] as? String) == "workspace" })
        let annotations = try #require(workspaceTool["annotations"] as? [String: Any])
        #expect(annotations["readOnlyHint"] as? Bool == true)
        #expect(annotations["openWorldHint"] as? Bool == false)
        #expect(server.respond(Data(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#.utf8)) == nil)
        let read = try request("tools/call", ["name": "workspace", "arguments": ["section": "projects"]])
        #expect(read["isError"] as? Bool == false)
        let bad = try request("tools/call", ["name": "shell"])
        #expect(bad["isError"] as? Bool == true)
        #expect(server.session.state == base)
        #expect(server.session.changes.isEmpty)
    }

    @Test func stagedScanAndApproval() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try "// FIXME: broken checkout".write(
            to: dir.appendingPathComponent("App.swift"), atomically: true, encoding: .utf8)
        let base = SeedData.makeStarterState()
        var draft = AgentSession(state: base, folder: dir.path)
        try draft.call("project", ["action": "create", "name": "Store", "attachFolder": true])
        let id = try #require(draft.state.projects.first?.id)
        let bug = try #require(draft.state.scanReports[id]?.suggestions.first { $0.category == .bug })
        let args: [String: Any] = ["projectID": id.uuidString, "ids": [bug.id.uuidString], "action": "queue"]
        try draft.call("suggestions", args)
        #expect(throws: AgentError.self) { try draft.call("suggestions", args) }
        let item = try #require(draft.state.workItems.first)
        #expect(item.projectID == id && item.assignedModelName != nil)
        let repo = JSONStateRepository(fileURL: dir.appendingPathComponent("saved.json"))
        let proposal = AgentProposal(base: base, session: draft)
        #expect(throws: AgentError.self) { try proposal.commit(current: draft.state, repository: repo) }
        #expect(try repo.load() == nil)
        try proposal.commit(current: base, repository: repo)
        #expect(try repo.load()?.workItems.first?.id == item.id)
        #expect(try repo.load()?.workItems.first?.assignedModelName == item.assignedModelName)
    }

    @Test func boundsAndControls() throws {
        let base = SeedData.makeStarterState()
        var draft = AgentSession(state: base)
        #expect(throws: AgentError.self) {
            try draft.call("project", ["action": "create", "name": "X", "path": "/tmp"])
        }
        #expect(throws: AgentError.self) {
            try draft.call("project", ["action": "create", "name": "X", "attachFolder": true])
        }
        #expect(throws: AgentError.self) { try draft.call("provider", ["provider": "codex", "reserve": 101]) }
        #expect(throws: AgentError.self) {
            try draft.call("item", ["action": "create", "title": "X", "priority": true])
        }
        #expect(draft.state == base && draft.changes.isEmpty)
        try draft.call("provider", ["provider": "codex", "reserve": 32])
        try draft.call(
            "model", ["provider": "codex", "action": "add", "name": "Custom", "tier": "high", "makeDefault": true])
        try draft.call("plan", ["budget": 42, "autoFailover": false])
        let provider = try #require(draft.state.providers.first { $0.kind == .codex })
        #expect(provider.safetyReservePercent == 32)
        #expect(provider.defaultModel(for: .high)?.displayName == "Custom")
        #expect(draft.state.nightShift.maxSessionBudgetPercent == 42 && !draft.state.nightShift.autoFailoverEnabled)
        try draft.call("reset", [:])
        #expect(draft.destructive)
    }
}

extension AgentTests {
    @Test func queueAndUnqueueThroughTools() throws {
        var draft = AgentSession(state: SeedData.makeStarterState())
        let project = try #require(draft.state.projects.first)
        try draft.call(
            "project",
            [
                "action": "update", "projectID": project.id.uuidString,
                "provider": "claude", "modelID": "claude-opus",
            ])
        try draft.call(
            "item",
            [
                "action": "create", "title": "Check purchase", "kind": "idea",
                "projectID": project.id.uuidString, "priority": 1, "status": "queuedForNightShift",
            ])
        let item = try #require(draft.state.workItems.first)
        #expect(item.assignedModelID == "claude-opus")
        #expect(item.tier == project.defaultTier)
        let tasks = try draft.call("workspace", ["section": "tasks", "status": "queuedForNightShift"])
        #expect(tasks.contains("Check purchase"))
        try draft.call("item", ["action": "update", "itemID": item.id.uuidString, "status": "done"])
        #expect(draft.state.workItems.first?.assignedProviderID == nil)
        try draft.call("item", ["action": "delete", "itemID": item.id.uuidString])
        #expect(draft.destructive)
        #expect(!draft.state.workItems.contains { $0.id == item.id })
    }

    @Test func providerPrivacyAndControl() throws {
        var base = SeedData.makeStarterState(detectedCLIs: [.codex: "/private/example/bin"])
        base.projects[0].localPath = "/private/example"
        base.projects[0].remoteURL = "https://example.invalid/private/example"
        var draft = AgentSession(state: base)
        for section in ["projects", "providers", "overview", "tasks", "plan", "integrations"] {
            let result = try draft.call("workspace", ["section": section])
            #expect(!result.contains("/private/example"))
        }
        #expect(draft.state == base)
        try draft.call("provider", ["provider": "codex", "cooldown": true, "enabled": false])
        let p = try #require(draft.state.providers.first { $0.kind == .codex })
        #expect(!p.isEnabled && p.quota.isCoolingDown(at: Date()))
        try draft.call("model", ["provider": "codex", "action": "disable", "modelID": p.availableModels[0].id])
        let previous = draft.state
        #expect(throws: AgentError.self) {
            try draft.call("project", ["action": "create", "name": "bad", "modelID": "invalid"])
        }
        #expect(draft.state == previous)
    }

    @Test func bothClientAdapters() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let executable = dir.appendingPathComponent("fake client")
        let script = #"""
            #!/bin/sh
            set -eu
            grep -q 'test prompt' || exit 1
            case "$*" in
              *'test prompt'*) exit 2 ;;
            esac
            case "$1" in
              -p)
                case "$*" in
                  *--strict-mcp-config*--mixhub-mcp*--allowedTools*mcp__mixhub__item*) ;;
                  *) exit 3 ;;
                esac
                echo '{"is_error":false,"result":"ready"}' ;;
              exec)
                case "$*" in
                  *--ephemeral*read-only*mcp_servers.mixhub*--mixhub-mcp*) ;;
                  *) exit 4 ;;
                esac
                while [ "$1" != "-o" ]; do shift; done
                printf ready > "$2" ;;
              *) exit 5 ;;
            esac
            """#
        try script.write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        for kind in [AIProviderKind.claude, .codex] {
            let reply = try await LocalAgentClient().run(
                "test prompt", kind: kind, state: SeedData.makeStarterState(),
                folder: nil, cli: executable, server: executable)
            #expect(reply.text == "ready")
            #expect(reply.proposal == nil)
        }
    }

    @Test func timeoutAbortsTurn() async throws {
        let base = SeedData.makeStarterState()
        let client = LocalAgentClient()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let cli = dir.appendingPathComponent("slow")
        try "#!/bin/sh\nexec /bin/sleep 10\n".write(to: cli, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cli.path)
        await #expect(throws: AgentError.self) {
            _ = try await client.run(
                "stop", kind: .codex, state: base, folder: nil,
                cli: cli, server: cli, timeout: .milliseconds(20))
        }
    }
}

extension AgentTests {
    @Test func scanSkipsLinksOutsideSelectedFolder() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let project = dir.appendingPathComponent("project")
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let external = dir.appendingPathComponent("outside.swift")
        try "// TODO: private outside note".write(to: external, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(
            at: project.appendingPathComponent("link.swift"), withDestinationURL: external)
        var draft = AgentSession(state: SeedData.makeStarterState(), folder: project.path)
        try draft.call("project", ["action": "create", "name": "Links", "attachFolder": true])
        let id = try #require(draft.state.projects.first?.id)
        let report = try draft.call("workspace", ["section": "report", "projectID": id.uuidString])
        #expect(!report.contains("private outside note"))
    }

    @Test func cancelAbortsTurn() async throws {
        let base = SeedData.makeStarterState()
        let task = Task {
            while !Task.isCancelled { await Task.yield() }
            return try await LocalAgentClient().run(
                "cancel", kind: .codex, state: base, folder: nil,
                cli: URL(fileURLWithPath: "/usr/bin/false"),
                server: URL(fileURLWithPath: "/usr/bin/false"))
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }

    @Test func modelFlagForwardedToClaudeAndCodex() throws {
        let server = URL(fileURLWithPath: "/usr/local/bin/mixhub")
        let dir = URL(fileURLWithPath: "/tmp/mixhub-test")

        let claudeDefault = try LocalAgentClient.arguments(kind: .claude, modelFlag: nil, server: server, directory: dir)
        #expect(!claudeDefault.contains("--model"))

        let claudeSonnet = try LocalAgentClient.arguments(kind: .claude, modelFlag: "sonnet", server: server, directory: dir)
        let claudeIdx = try #require(claudeSonnet.firstIndex(of: "--model"))
        #expect(claudeSonnet[claudeIdx + 1] == "sonnet")

        let codexGPT = try LocalAgentClient.arguments(kind: .codex, modelFlag: "gpt-5", server: server, directory: dir)
        let codexIdx = try #require(codexGPT.firstIndex(of: "--model"))
        #expect(codexGPT[codexIdx + 1] == "gpt-5")
        let mcpConfigArg = try #require(codexGPT.first { $0.hasPrefix("mcp_servers.mixhub=") })
        #expect(mcpConfigArg.contains("workspace={approval_mode=\"approve\"}"))
        #expect(mcpConfigArg.contains("item={approval_mode=\"approve\"}"))
    }

    @Test func cliErrorIncludesSanitizedReasonWithoutLeakingPaths() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let cli = dir.appendingPathComponent("failing-cli")
        let script = """
            #!/bin/sh
            echo "Rate limit reached at \(cli.path)" >&2
            exit 1
            """
        try script.write(to: cli, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cli.path)

        do {
            _ = try await LocalAgentClient().run(
                "hi", kind: .codex, state: SeedData.makeStarterState(), folder: nil, cli: cli, server: cli)
            Issue.record("Expected CLI failure to throw AgentError")
        } catch let error as AgentError {
            let message = error.localizedDescription
            #expect(message.contains("Rate limit reached"))
            #expect(!message.contains(cli.path))
        }
    }
}
