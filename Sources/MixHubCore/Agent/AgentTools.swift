import Foundation

/// Single source of truth for MCP discovery and validation of untrusted arguments.
struct AgentTool {
    enum Field {
        case text, id, ids, flag, strings
        case number(Int, Int)
        case choice([String])

        var schema: [String: Any] {
            switch self {
            case .strings: ["type": "array", "items": Field.text.schema, "minItems": 1, "maxItems": 100]
            case .text: ["type": "string", "minLength": 1, "maxLength": 4000]
            case .id: ["type": "string", "format": "uuid"]
            case .ids: ["type": "array", "items": Field.id.schema, "minItems": 1, "maxItems": 100]
            case .flag: ["type": "boolean"]
            case .number(let lo, let hi): ["type": "integer", "minimum": lo, "maximum": hi]
            case .choice(let options): ["type": "string", "enum": options]
            }
        }

        func accepts(_ value: Any) -> Bool {
            switch self {
            case .strings:
                guard let items = value as? [String] else { return false }
                return (1...100).contains(items.count) && items.allSatisfy { Field.text.accepts($0) }
            case .text:
                guard let string = value as? String else { return false }
                return string.utf8.count <= 4000 && !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            case .id: return (value as? String).flatMap(UUID.init(uuidString:)) != nil
            case .ids:
                guard let ids = value as? [String] else { return false }
                return (1...100).contains(ids.count) && ids.allSatisfy { Field.id.accepts($0) }
            case .flag:
                return (value as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false
            case .number(let lo, let hi):
                guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                    let int = value as? Int
                else { return false }
                return (lo...hi).contains(int)
            case .choice(let options): return options.contains(value as? String ?? "")
            }
        }
    }

    let name: String
    let description: String
    let fields: [String: Field]
    let required: [String]

    init(_ name: String, _ description: String, _ fields: [String: Field], _ required: [String] = []) {
        self.name = name
        self.description = description
        self.fields = fields
        self.required = required
    }

    var schema: [String: Any] {
        let isReadOnly = (name == "workspace" || name == "activity_report")
        let isDestructive = (name == "reset")
        return [
            "name": name, "description": description,
            "annotations": [
                "readOnlyHint": isReadOnly,
                "destructiveHint": isDestructive,
                "openWorldHint": false,
            ] as [String: Any],
            "inputSchema": [
                "type": "object", "properties": fields.mapValues(\.schema),
                "required": required, "additionalProperties": false,
            ] as [String: Any],
        ]
    }

    func validate(_ args: [String: Any]) throws {
        for key in required where args[key] == nil { throw AgentError("Missing \(key).") }
        for (key, value) in args where fields[key]?.accepts(value) != true {
            throw AgentError("Invalid or unsupported \(key) for \(name). Check tools/list.")
        }
    }

    static var catalog: [AgentTool] {
        let provider = AIProviderKind.allCases.map(\.rawValue)
        let tier = Field.choice(ModelTier.allCases.map(\.rawValue))
        let source = Field.choice(TaskSourceKind.allCases.map(\.rawValue))
        return [
            AgentReport.tool,
            .init("request_input", "Propose pausing one open task for a specific question. The user answers locally.",
                ["itemID": .id, "question": .text, "context": .text], ["itemID","question"]),
            .init(
                "workspace",
                "Read the current draft. Use IDs from results. Tasks support projectID, status and offset (50 per page). Report requires projectID. Quotas are estimates.",
                [
                    "section": .choice(["overview", "projects", "tasks", "report", "providers", "plan", "integrations"]
                    ),
                    "projectID": .id, "status": .choice(WorkItemStatus.allCases.map(\.rawValue)),
                    "offset": .number(0, 100000),
                ], ["section"]),
            .init(
                "project",
                "Create with name, update or delete with projectID. attachFolder uses the folder chosen in the app and scans it. provider or modelID 'auto' clears a pin.",
                [
                    "action": .choice(["create", "update", "delete"]), "projectID": .id, "name": .text,
                    "summary": .text,
                    "source": source, "remoteURL": .text, "tier": tier, "provider": .choice(provider + ["auto"]),
                    "modelID": .text, "attachFolder": .flag,
                ], ["action"]),
            .init(
                "scan", "Rescan an attached project. Read workspace report afterwards to get finding IDs.",
                ["projectID": .id], ["projectID"]),
            .init(
                "suggestions", "Move selected finding IDs to backlog or tonight's queue, or dismiss them.",
                ["projectID": .id, "ids": .ids, "action": .choice(["backlog", "queue", "dismiss"])],
                ["projectID", "ids", "action"]),
            .init(
                "item",
                "Create a task or idea with title. Update or delete by itemID. Use status queuedForNightShift to queue, backlog to unqueue. Priority 1 is highest.",
                [
                    "action": .choice(["create", "update", "delete"]), "itemID": .id, "title": .text, "details": .text,
                    "projectID": .id, "kind": .choice(WorkItemKind.allCases.map(\.rawValue)), "source": source,
                    "externalRef": .text,
                    "tier": tier, "priority": .number(1, 3), "status": .choice(WorkItemStatus.allCases.filter { !$0.blocked }.map(\.rawValue)),
                ], ["action"]),
            .init(
                "provider",
                "Set subscription preferences, estimated remaining quota, 3-hour simulated cooldown or one tier (include tierEnabled).",
                [
                    "provider": .choice(provider), "enabled": .flag, "remaining": .number(0, 100),
                    "reserve": .number(0, 100),
                    "cooldown": .flag, "tier": tier, "tierEnabled": .flag,
                ], ["provider"]),
            .init(
                "model",
                "Add with name and tier. Other actions require modelID. Default makes the model active and preferred for its tier.",
                [
                    "provider": .choice(provider),
                    "action": .choice(["add", "remove", "default", "enable", "disable"]),
                    "modelID": .text, "name": .text, "tier": tier, "cliFlag": .text, "makeDefault": .flag,
                ], ["provider", "action"]),
            .init(
                "plan",
                "Set Night Shift preferences and redistribute. Empty arguments redistribute only. Planning does not run code.",
                [
                    "budget": .number(10, 100), "autoFailover": .flag, "review": .flag, "autoSchedule": .flag,
                    "hour": .number(0, 23), "minute": .number(0, 59),
                ]),
            .init("refresh_clis", "Refresh local CLI availability.", [:]),
            .init("reset", "Replace the entire workspace with sample data. Only on explicit request.", [:]),
        ]
    }
}
