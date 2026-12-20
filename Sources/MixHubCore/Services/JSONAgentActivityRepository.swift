import Foundation

public protocol WorkOutcomeSource: Sendable {
    func events(for generation: UUID) async throws -> [ActivityEvent]
}

@MainActor public protocol AgentActivityRepository: Sendable {
    func load(generation: UUID) throws -> [ActivityEvent]
    func save(_ events: [ActivityEvent], generation: UUID) throws
}

/// The app's main actor serializes callbacks, retries and generation changes.
@MainActor public struct JSONAgentActivityRepository: AgentActivityRepository {
    private struct File: Codable {
        let generation: UUID
        let events: [ActivityEvent]
    }
    private let url: URL
    public init(workspace: URL) {
        url = workspace.deletingLastPathComponent().appendingPathComponent("agent-activity.json")
    }
    public func load(generation: UUID) throws -> [ActivityEvent] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url))
        guard file.generation == generation else { return [] }
        return file.events
    }
    public func save(_ events: [ActivityEvent], generation: UUID) throws {
        let data = try JSONEncoder().encode(File(generation: generation, events: events))
        try data.write(to: url, options: .atomic)
    }
}
