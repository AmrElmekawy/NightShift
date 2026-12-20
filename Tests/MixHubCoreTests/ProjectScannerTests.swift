import Foundation
import Testing
@testable import MixHubCore

@Suite("Project Scanner & Suggested Tasks Report")
struct ProjectScannerTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("Scans a project folder for stacks, FIXME/BUG/TODO comments, ROADMAP items, large files, and skips ignored dirs")
    func localProjectScannerDetectsFindings() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("MixHubScanFixture-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }

        try fm.createDirectory(at: root.appendingPathComponent("lib"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("node_modules/fake"), withIntermediateDirectories: true)

        try "name: mgles_al_nour\n".write(
            to: root.appendingPathComponent("pubspec.yaml"),
            atomically: true,
            encoding: .utf8
        )

        let roadmap = """
        # Roadmap
        - [x] Setup initial layout
        - [ ] Implement offline prayer times caching
        - [ ] Fix audio player memory leak during background playback
        """
        try roadmap.write(to: root.appendingPathComponent("ROADMAP.md"), atomically: true, encoding: .utf8)

        let dartFile = """
        class HomeScreen {
          // FIXME: Handle empty API response without crashing
          // TODO: Extract header widget into reusable component
          void load() {}
        }
        """
        try dartFile.write(to: root.appendingPathComponent("lib/home_screen.dart"), atomically: true, encoding: .utf8)

        // Ignored folder content MUST NOT appear in suggestions.
        try "// FIXME: Vendor bug that should be ignored\n".write(
            to: root.appendingPathComponent("node_modules/fake/ignored.js"),
            atomically: true,
            encoding: .utf8
        )

        // Oversized file (>500 lines)
        let bigFile = (1...520).map { "final int line\($0) = \($0);" }.joined(separator: "\n")
        try bigFile.write(to: root.appendingPathComponent("lib/huge_controller.dart"), atomically: true, encoding: .utf8)

        let project = Project(
            name: "mgles al nour",
            localPath: root.path,
            source: .local,
            defaultTier: .mid
        )

        let report = LocalProjectScanner().scan(project: project, now: fixedNow)

        #expect(report.errorMessage == nil)
        #expect(report.detectedStacks.contains("Flutter / Dart"))
        #expect(report.hasTests == false)
        #expect(report.suggestions.contains { $0.category == .bug && $0.title.contains("Handle empty API response") })
        #expect(report.suggestions.contains { $0.category == .todo && $0.title.contains("Extract header widget") })
        #expect(report.suggestions.contains { $0.category == .roadmap && $0.title.contains("offline prayer times caching") })
        #expect(report.suggestions.contains { $0.category == .roadmap && $0.recommendedTier == .high && $0.title.contains("memory leak") })
        #expect(report.suggestions.contains { $0.category == .refactor && $0.title.contains("huge_controller.dart") })
        #expect(report.suggestions.contains { $0.category == .testing })
        #expect(report.suggestions.contains { $0.title.contains("Vendor bug") } == false)
    }

    @Test("Accepting selected suggestions converts them to Night Shift tasks and prevents duplicates on re-scan")
    func acceptSuggestionsIntoNightShiftAndDeduplicate() {
        var state = SeedData.makeStarterState(now: fixedNow)
        let engine = HubWorkspaceEngine()

        let project = engine.addProject(
            to: &state,
            name: "mgles al nour",
            localPath: "/tmp/mgles-al-nour",
            defaultTier: .mid,
            now: fixedNow
        )!

        let s1 = SuggestedTask(
            title: "Fix crash on empty audio list",
            details: "Flagged in lib/audio.dart:42",
            category: .bug,
            kind: .bug,
            recommendedTier: .high,
            fileReference: "lib/audio.dart:42"
        )
        let s2 = SuggestedTask(
            title: "Add unit test suite for core modules",
            details: "No tests detected",
            category: .testing,
            kind: .task,
            recommendedTier: .low
        )

        let report = ProjectScanReport(
            projectID: project.id,
            scannedPath: "/tmp/mgles-al-nour",
            scannedAt: fixedNow,
            suggestions: [s1, s2]
        )
        engine.storeScanReport(report, in: &state)

        // Dismiss s2, accept s1 directly to Night Shift.
        engine.dismissSuggestion(in: &state, projectID: project.id, suggestionID: s2.id)
        let created = engine.acceptSuggestions(
            in: &state,
            projectID: project.id,
            suggestionIDs: [s1.id],
            queueForNightShift: true,
            now: fixedNow
        )

        #expect(created.count == 1)
        #expect(created.first?.projectID == project.id)
        #expect(created.first?.status == .queuedForNightShift)
        #expect(created.first?.priority == 1) // bugs default to P1

        let dist = engine.distributeNightShift(in: &state, now: fixedNow)
        #expect(dist.assignedCount == dist.totalCount)
        #expect(state.scanReports[project.id]?.actionableSuggestions.isEmpty == true)

        // Re-storing a fresh scan with the same suggestions keeps s1 accepted and s2 dismissed!
        let rescan = ProjectScanReport(
            projectID: project.id,
            scannedPath: "/tmp/mgles-al-nour",
            scannedAt: fixedNow.addingTimeInterval(60),
            suggestions: [
                SuggestedTask(
                    title: "Fix crash on empty audio list",
                    details: "Flagged in lib/audio.dart:42",
                    category: .bug,
                    kind: .bug,
                    recommendedTier: .high,
                    fileReference: "lib/audio.dart:42"
                ),
                SuggestedTask(
                    title: "Add unit test suite for core modules",
                    details: "No tests detected",
                    category: .testing,
                    kind: .task,
                    recommendedTier: .low
                )
            ]
        )
        engine.storeScanReport(rescan, in: &state)
        #expect(state.scanReports[project.id]?.actionableSuggestions.isEmpty == true)
    }

    @Test("Scanner returns graceful error report when local folder is missing")
    func missingFolderGracefulError() {
        let project = Project(name: "Missing Repo", localPath: "/nonexistent/path/mixhub-xyz")
        let report = LocalProjectScanner().scan(project: project, now: fixedNow)
        #expect(report.errorMessage != nil)
        #expect(report.suggestions.isEmpty)
    }

    @Test("Backward compatibility: v0.1 state.json without scanReports decodes cleanly")
    func v1StateJSONBackwardCompatibility() throws {
        let starter = SeedData.makeStarterState(now: fixedNow)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(starter)

        // Strip `scanReports` to simulate an existing v0.1 state.json on disk.
        var jsonObj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        jsonObj.removeValue(forKey: "scanReports")
        jsonObj["schemaVersion"] = 1
        let v1Data = try JSONSerialization.data(withJSONObject: jsonObj)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(HubState.self, from: v1Data)

        #expect(decoded.projects.count == starter.projects.count)
        #expect(decoded.providers.count == starter.providers.count)
        #expect(decoded.scanReports.isEmpty)
    }
}
