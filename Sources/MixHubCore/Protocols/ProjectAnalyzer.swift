import Foundation

/// Pluggable analyzer for inspecting a project and generating a `ProjectScanReport`.
/// Feature 002 provides `LocalProjectScanner` (zero-token static inspection);
/// future features can plug in AI-powered deep reviewers conforming to this protocol.
public protocol ProjectAnalyzer: Sendable {
    var displayName: String { get }
    func analyze(project: Project) async -> ProjectScanReport
}
