import Foundation
import Testing
@testable import MixHubCore

@Suite("Night Shift Runner & Git Worktrees")
struct NightShiftRunnerTests {
    @Test("GitWorktreeManager isolates edits, inspects commits/diff, merges cleanly, and cleans up")
    func gitWorktreeLifecycle() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("MixHubWorktreeTest-\(UUID().uuidString)", isDirectory: true)
        let repo = root.appendingPathComponent("repo", isDirectory: true)
        let worktreesRoot = root.appendingPathComponent("worktrees", isDirectory: true)
        try fm.createDirectory(at: repo, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        // Initialize git repo with 1 commit.
        try runGit(["init", "-b", "main"], in: repo.path)
        try runGit(["config", "user.email", "test@mixhub.local"], in: repo.path)
        try runGit(["config", "user.name", "MixHub Test"], in: repo.path)
        try "hello\n".write(to: repo.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
        try runGit(["add", "."], in: repo.path)
        try runGit(["commit", "-m", "initial"], in: repo.path)

        let manager = GitWorktreeManager(worktreesRoot: worktreesRoot)
        let prepared = try manager.createWorktree(for: repo.path, taskTitle: "Fix currency sign", taskID: UUID())

        #expect(prepared.branchName.hasPrefix("mixhub/fix-currency-sign-"))
        #expect(fm.fileExists(atPath: prepared.worktreePath))

        // Edit inside isolated worktree — main repo must remain completely untouched.
        try "fixed!\n".write(
            to: URL(fileURLWithPath: prepared.worktreePath).appendingPathComponent("fix.txt"),
            atomically: true,
            encoding: .utf8
        )
        #expect(!fm.fileExists(atPath: repo.appendingPathComponent("fix.txt").path))

        let inspection = try manager.finalizeAndInspect(worktree: prepared, fallbackCommitTitle: "Fix currency sign")
        #expect(inspection.hasChanges)
        #expect(inspection.commitCount == 1)
        #expect(inspection.diffStat.contains("fix.txt"))

        // Merge back into main repo cleanly & remove worktree.
        _ = try manager.mergeBranchIntoRepo(repoPath: repo.path, branchName: prepared.branchName)
        #expect(fm.fileExists(atPath: repo.appendingPathComponent("fix.txt").path))

        manager.removeWorktree(repoPath: repo.path, worktreePath: prepared.worktreePath, deleteBranch: prepared.branchName)
        #expect(!fm.fileExists(atPath: prepared.worktreePath))
    }

    @Test("LocalCLINightShiftWorker builds proper Codex and Claude Code headless arguments")
    func workerCLIArgumentsAndPrompt() throws {
        let answerURL = URL(fileURLWithPath: "/tmp/answer.txt")
        let codexArgs = try LocalCLINightShiftWorker.arguments(kind: .codex, modelFlag: "gpt-5", answerFile: answerURL)
        #expect(codexArgs.contains("exec"))
        #expect(codexArgs.contains("workspace-write"))
        #expect(codexArgs.contains("approval_policy=\"never\""))
        #expect(codexArgs.contains("--model"))
        #expect(codexArgs.contains("gpt-5"))

        let claudeArgs = try LocalCLINightShiftWorker.arguments(kind: .claude, modelFlag: "sonnet", answerFile: answerURL)
        #expect(claudeArgs.contains("-p"))
        #expect(claudeArgs.contains("acceptEdits"))
        #expect(claudeArgs.contains("--model"))
        #expect(claudeArgs.contains("sonnet"))

        let prompt = LocalCLINightShiftWorker.buildPrompt(
            item: WorkItem(title: "Fix negative formatting", details: "Should be -$12.50", kind: .bug, tier: .mid),
            project: Project(name: "MixHubSandbox"),
            branchName: "mixhub/fix-negative"
        )
        #expect(prompt.contains("MixHubSandbox"))
        #expect(prompt.contains("Fix negative formatting"))
        #expect(prompt.contains("mixhub/fix-negative"))
    }

    @Test("LocalCLINightShiftWorker classifies structured usage exhaustion cleanly")
    func workerUsageExhaustionClassification() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("MixHubWorkerTest-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let fakeCLI = dir.appendingPathComponent("fake-codex")
        let script = """
        #!/bin/sh
        echo '{"error":{"code":"usage_limit_reached","resets_at":1800010000}}' >&2
        exit 1
        """
        try script.write(to: fakeCLI, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fakeCLI.path)

        let worker = LocalCLINightShiftWorker()
        let result = try await worker.runCLI(
            prompt: "test",
            kind: .codex,
            modelFlag: nil,
            cli: fakeCLI,
            worktreeURL: dir,
            timeout: .seconds(5)
        )
        #expect(!result.succeeded)
        #expect(result.failure == .exhausted)
        #expect(result.retryAt != nil)
    }

    @Test("Backward compatibility: HubState v3 without runRecords decodes cleanly")
    func hubStateDecodesWithoutRunRecords() throws {
        let starter = SeedData.makeStarterState()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(starter)
        var obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        obj.removeValue(forKey: "runRecords")
        let stripped = try JSONSerialization.data(withJSONObject: obj)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(HubState.self, from: stripped)
        #expect(decoded.runRecords.isEmpty)
        #expect(decoded.projects.count == starter.projects.count)
    }

    @Test("Live end-to-end cycle on MixHubSandbox (opt-in via MIXHUB_LIVE_TEST=1)")
    func liveSandboxEndToEndCycle() async throws {
        guard ProcessInfo.processInfo.environment["MIXHUB_LIVE_TEST"] == "1" else {
            return
        }
        let sourceSandbox = "/Users/amr_elmekawy/AndroidStudioProjects/MixHubSandbox"
        let fm = FileManager.default
        guard fm.fileExists(atPath: sourceSandbox) else {
            Issue.record("MixHubSandbox missing at \(sourceSandbox)")
            return
        }

        // Clone MixHubSandbox into a temp repo so the user's MixHubSandbox stays fresh with all 20 tasks.
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("MixHubLiveCycle-\(UUID().uuidString)", isDirectory: true)
        let repoURL = tempRoot.appendingPathComponent("MixHubSandbox", isDirectory: true)
        let worktreesRoot = tempRoot.appendingPathComponent("worktrees", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        try runGit(["clone", sourceSandbox, repoURL.path], in: tempRoot.path)

        let detected = LocalEnvironmentDetector().detectAll()
        var state = SeedData.makeStarterState(detectedCLIs: detected)
        let engine = HubWorkspaceEngine()

        // 1. Add project & scan -> verify ~20 tasks detected.
        let project = try #require(
            engine.addProject(to: &state, name: "MixHubSandbox", localPath: repoURL.path, defaultTier: .mid)
        )
        let report = LocalProjectScanner().scan(project: project)
        engine.storeScanReport(report, in: &state)
        print("LIVE_SCAN_COUNT=\(report.actionableSuggestions.count) STACKS=\(report.detectedStacks)")
        #expect(report.actionableSuggestions.count >= 18)

        // 2. Accept 2 concrete bug suggestions into Night Shift & distribute.
        let bugSuggestions = Array(report.actionableSuggestions.filter { $0.category == .bug }.prefix(2))
        #expect(bugSuggestions.count == 2)
        let created = engine.acceptSuggestions(
            in: &state,
            projectID: project.id,
            suggestionIDs: Set(bugSuggestions.map(\.id)),
            queueForNightShift: true
        )
        #expect(created.count == 2)
        _ = engine.distributeNightShift(in: &state)

        // 3. Execute 2 real tasks sequentially (Task 1 via Codex, Task 2 via Claude if installed) in isolated worktrees.
        let worktreeManager = GitWorktreeManager(worktreesRoot: worktreesRoot)
        let worker = LocalCLINightShiftWorker()
        let providersToTest: [AIProviderKind] = [.codex, .claude]

        for (index, item) in created.enumerated() {
            let preferredKind = providersToTest[index % providersToTest.count]
            let provider = state.providers.first { $0.kind == preferredKind && $0.isCLIInstalled }
                ?? state.providers.first { ($0.kind == .codex || $0.kind == .claude) && $0.isCLIInstalled }
            let chosenProvider = try #require(provider)

            let worktree = try worktreeManager.createWorktree(for: repoURL.path, taskTitle: item.title, taskID: item.id)
            print("LIVE_RUNNING[\(index + 1)]: \(item.title) on \(chosenProvider.displayName) branch=\(worktree.branchName)")

            let result = try await worker.execute(
                item: item,
                project: project,
                provider: chosenProvider,
                modelFlag: nil,
                worktree: worktree,
                timeout: .seconds(240)
            )
            print("LIVE_RESULT[\(index + 1)]: succeeded=\(result.succeeded) summary=\(result.summary) err=\(result.errorMessage ?? "none")")
            #expect(result.succeeded)

            let inspection = try worktreeManager.finalizeAndInspect(worktree: worktree, fallbackCommitTitle: item.title)
            print("LIVE_INSPECT[\(index + 1)]: commits=\(inspection.commitCount) diff=\(inspection.diffStat.replacingOccurrences(of: "\n", with: " | "))")
            #expect(inspection.hasChanges)

            // Verify `swift test` passes inside the isolated worktree!
            let testProc = Process()
            testProc.executableURL = URL(fileURLWithPath: "/usr/bin/swift")
            testProc.arguments = ["test"]
            testProc.currentDirectoryURL = URL(fileURLWithPath: worktree.worktreePath)
            let testPipe = Pipe()
            testProc.standardOutput = testPipe
            testProc.standardError = testPipe
            try testProc.run()
            _ = testPipe.fileHandleForReading.readDataToEndOfFile()
            testProc.waitUntilExit()
            #expect(testProc.terminationStatus == 0)

            // Merge cleanly back into main & record verified runner completion in Feature 005 Reports!
            _ = try worktreeManager.mergeBranchIntoRepo(repoPath: repoURL.path, branchName: worktree.branchName)
            worktreeManager.removeWorktree(repoPath: repoURL.path, worktreePath: worktree.worktreePath, deleteBranch: worktree.branchName)

            let oldState = state
            if let idx = state.workItems.firstIndex(where: { $0.id == item.id }) {
                state.workItems[idx].status = .done
                state.workItems[idx].assignedProviderID = nil
                state.workItems[idx].assignedModelID = nil
                state.workItems[idx].assignedModelName = nil
                state.workItems[idx].routingReason = nil
            }
            try ActivityRecorder.record(
                from: oldState,
                to: &state,
                actor: .runner,
                result: "Merged \(worktree.branchName) · \(result.summary.prefix(200))",
                provider: chosenProvider.kind
            )
        }

        // 4. Verify Feature 005 Reports captures both verified runner completions!
        let snapshot = try ReportService.query(ReportQuery(), history: state.history)
        print("LIVE_REPORTS: completed=\(snapshot.completed) rows=\(snapshot.rows.count)")
        #expect(snapshot.completed == 2)
    }

    private func runGit(_ args: [String], in dir: String) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["git", "-C", dir] + args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        p.waitUntilExit()
        #expect(p.terminationStatus == 0)
    }
}
