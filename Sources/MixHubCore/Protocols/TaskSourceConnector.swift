import Foundation

/// Pluggable connector for pulling work items from external boards (GitHub, Jira, Trello, Linear).
/// Future features (`003-board-connectors`) implement concrete connectors.
public protocol TaskSourceConnector: Sendable {
    var sourceKind: TaskSourceKind { get }
    var displayName: String { get }
    func fetchItems(for project: Project) async throws -> [WorkItem]
}
