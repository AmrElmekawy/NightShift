import Foundation
import MixHubCore
import Observation

/// Coordinates live timed Night Shift sessions: sleep guard (`caffeinate`), isolated git worktrees,
/// sequential worker execution, live progress logs, automatic failover, and Reports recording.
@Observable
@MainActor
final class NightShiftCoordinator {
    var selectedDuration: NightShiftDuration = .fifteenMinutes
    private(set) var isRunning = false
    private(set) var sessionRunID: UUID?
    private(set) var sessionStartedAt: Date?
    private(set) var sessionEndsAt: Date?
    private(set) var activeItemID: UUID?
    private(set) var activeTaskStartedAt: Date?
    private(set) var completedCount = 0
    private(set) var liveLogs: [String] = []
    private(set) var lastSummary: String?

    private var sessionTask: Task<Void, Never>?
    private var caffeinateProcess: Process?
    private let worker: any NightShiftWorker
    private let worktreeManager: GitWorktreeManager

    init(
        worker: any NightShiftWorker = LocalCLINightShiftWorker(),
        worktreeManager: GitWorktreeManager = GitWorktreeManager()
    ) {
        self.worker = worker
        self.worktreeManager = worktreeManager
    }

    func start(store: HubStore, duration: NightShiftDuration? = nil) {
        guard !isRunning else { return }
        if let duration { selectedDuration = duration }

        let runID = UUID()
        let now = Date()
        sessionRunID = runID
        sessionStartedAt = now
        sessionEndsAt = selectedDuration.seconds.map { now.addingTimeInterval($0) }
        isRunning = true
        completedCount = 0
        lastSummary = nil
        liveLogs = []
        appendLog("Night Shift started (\(selectedDuration.label))")

        startSleepGuard()
        store.autoDistributeNightShift()

        sessionTask = Task { [weak self, weak store] in
            guard let self, let store else { return }
            await self.runLoop(store: store, runID: runID)
        }
    }

    func stop(store: HubStore) {
        guard isRunning else { return }
        appendLog("Stopping Night Shift session…")
        sessionTask?.cancel()
        sessionTask = nil
        stopSleepGuard()

        if let itemID = activeItemID {
            store.revertInterruptedTask(itemID)
        }

        isRunning = false
        activeItemID = nil
        activeTaskStartedAt = nil
        lastSummary = "Stopped manually (\(completedCount) ready to review)"
    }

    private func runLoop(store: HubStore, runID: UUID) async {
        defer {
            stopSleepGuard()
            isRunning = false
            activeItemID = nil
            activeTaskStartedAt = nil
            sessionTask = nil
        }

        var skippedIDs = Set<UUID>()

        while !Task.isCancelled {
            if let endsAt = sessionEndsAt, Date() >= endsAt {
                appendLog("Time cap (\(selectedDuration.label)) reached.")
                lastSummary = "Session time cap reached · \(completedCount) task(s) ready to review"
                return
            }

            guard let candidate = nextRunnableCandidate(in: store, skipping: skippedIDs) else {
                if completedCount == 0 && !skippedIDs.isEmpty {
                    lastSummary = "No runnable tasks found (attach a local git folder & installed CLI)."
                } else {
                    lastSummary = "Queue finished · \(completedCount) task(s) ready to review"
                }
                appendLog(lastSummary ?? "Night Shift finished.")
                return
            }

            let (item, project, provider, modelName, modelFlag) = candidate
            let taskStart = Date()
            activeItemID = item.id
            activeTaskStartedAt = taskStart

            // Prepare isolated git worktree off main thread.
            let worktreeManager = self.worktreeManager
            let repoPath = project.localPath ?? ""
            let prepared: PreparedWorktree
            do {
                appendLog("Creating isolated git worktree for \"\(item.title)\"…")
                prepared = try await Task.detached(priority: .userInitiated) {
                    try worktreeManager.createWorktree(for: repoPath, taskTitle: item.title, taskID: item.id)
                }.value
            } catch {
                appendLog("Skipped \"\(item.title)\": \(error.localizedDescription)")
                skippedIDs.insert(item.id)
                activeItemID = nil
                activeTaskStartedAt = nil
                continue
            }

            let record = NightShiftRunRecord(
                runID: runID,
                workItemID: item.id,
                projectID: project.id,
                repoPath: prepared.repoPath,
                worktreePath: prepared.worktreePath,
                branchName: prepared.branchName,
                baseCommit: prepared.baseCommit,
                providerKind: provider.kind,
                modelName: modelName,
                modelFlag: modelFlag,
                startedAt: taskStart,
                outcome: .running
            )
            store.markTaskRunning(item.id, record: record)
            appendLog("Running \"\(item.title)\" on \(provider.displayName) (\(modelName)) · branch \(prepared.branchName)")

            let perTaskTimeout: Duration = {
                if let endsAt = sessionEndsAt {
                    let remaining = max(30, Int(endsAt.timeIntervalSinceNow))
                    return .seconds(min(remaining, 360))
                }
                return .seconds(480)
            }()

            let worker = self.worker
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try await worker.execute(
                        item: item,
                        project: project,
                        provider: provider,
                        modelFlag: modelFlag,
                        worktree: prepared,
                        timeout: perTaskTimeout
                    )
                }.value

                if Task.isCancelled {
                    worktreeManager.removeWorktree(
                        repoPath: prepared.repoPath, worktreePath: prepared.worktreePath, deleteBranch: prepared.branchName)
                    store.revertInterruptedTask(item.id)
                    return
                }

                if result.succeeded {
                    let inspection = try await Task.detached(priority: .userInitiated) {
                        try worktreeManager.finalizeAndInspect(worktree: prepared, fallbackCommitTitle: item.title)
                    }.value

                    var finished = record
                    finished.finishedAt = Date()
                    finished.outcome = .readyForReview
                    finished.commitCount = inspection.commitCount
                    finished.diffStat = inspection.diffStat
                    let prefix = inspection.testVerificationNote.map { "\($0)\n" } ?? ""
                    finished.summary = prefix + result.summary
                    store.markTaskReadyForReview(item.id, record: finished)
                    completedCount += 1
                    appendLog("Finished \"\(item.title)\" (\(inspection.commitCount) commit(s)) → Ready to Review")
                } else if result.failure == .exhausted {
                    appendLog("\(provider.displayName) hit usage limit — recording stop & checking failover…")
                    worktreeManager.removeWorktree(
                        repoPath: prepared.repoPath, worktreePath: prepared.worktreePath, deleteBranch: prepared.branchName)
                    store.handleRunnerUsageStop(
                        itemID: item.id,
                        providerID: provider.id,
                        providerKind: provider.kind,
                        modelName: modelName,
                        retryAt: result.retryAt,
                        reason: result.errorMessage ?? "Usage limit reached",
                        runID: runID
                    )
                    if !store.state.nightShift.autoFailoverEnabled {
                        skippedIDs.insert(item.id)
                    }
                } else {
                    var failed = record
                    failed.finishedAt = Date()
                    failed.outcome = .failed
                    failed.errorMessage = result.errorMessage ?? "Worker exited without completing."
                    worktreeManager.removeWorktree(
                        repoPath: prepared.repoPath, worktreePath: prepared.worktreePath, deleteBranch: prepared.branchName)
                    store.markTaskRunFailed(item.id, record: failed, failure: result.failure ?? .unknown)
                    appendLog("Failed \"\(item.title)\": \(failed.errorMessage ?? "Unknown error")")
                    skippedIDs.insert(item.id)
                }
            } catch is CancellationError {
                worktreeManager.removeWorktree(
                    repoPath: prepared.repoPath, worktreePath: prepared.worktreePath, deleteBranch: prepared.branchName)
                store.revertInterruptedTask(item.id)
                return
            } catch {
                var failed = record
                failed.finishedAt = Date()
                failed.outcome = .failed
                failed.errorMessage = error.localizedDescription
                worktreeManager.removeWorktree(
                    repoPath: prepared.repoPath, worktreePath: prepared.worktreePath, deleteBranch: prepared.branchName)
                store.markTaskRunFailed(item.id, record: failed, failure: .unknown)
                appendLog("Error on \"\(item.title)\": \(error.localizedDescription)")
                skippedIDs.insert(item.id)
            }

            activeItemID = nil
            activeTaskStartedAt = nil
        }
    }

    private func nextRunnableCandidate(
        in store: HubStore,
        skipping skippedIDs: Set<UUID>
    ) -> (WorkItem, Project, AIProvider, String, String?)? {
        for item in store.queuedItems where !skippedIDs.contains(item.id) {
            guard let project = store.project(for: item.projectID),
                  let path = project.localPath, !path.isEmpty
            else {
                appendLog("Skipped \"\(item.title)\" — attach a local git folder on its project first.")
                continue
            }

            // Pick assigned provider if installed & supported by LocalCLINightShiftWorker, otherwise fall back to an installed CLI.
            let supportedKinds: Set<AIProviderKind> = [.codex, .claude]
            let assigned = store.provider(for: item.assignedProviderID)
            let chosenProvider: AIProvider? = {
                if let assigned, supportedKinds.contains(assigned.kind),
                   assigned.isCLIInstalled, assigned.isAvailableForScheduling() {
                    return assigned
                }
                return store.state.providers.first {
                    supportedKinds.contains($0.kind) && $0.isCLIInstalled && $0.isAvailableForScheduling()
                }
            }()

            guard let provider = chosenProvider else {
                appendLog("No available local CLI provider (Codex / Claude Code) above safety reserve for \"\(item.title)\".")
                return nil
            }

            let resolvedModel = provider.model(for: item.assignedModelID) ?? provider.defaultModel(for: item.tier)
            let modelName = resolvedModel?.displayName ?? provider.displayName
            // Use CLI default unless the user explicitly pinned a model flag that matches this provider.
            let modelFlag: String? = (provider.id == assigned?.id && project.preferredModelID != nil)
                ? resolvedModel?.cliModelFlag
                : nil

            return (item, project, provider, modelName, modelFlag)
        }
        return nil
    }

    private func appendLog(_ message: String) {
        let timestamp = Date().formatted(date: .omitted, time: .standard)
        liveLogs.append("[\(timestamp)] \(message)")
        if liveLogs.count > 40 {
            liveLogs.removeFirst(liveLogs.count - 40)
        }
    }

    private func startSleepGuard() {
        stopSleepGuard()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        process.arguments = ["-i", "-w", "\(ProcessInfo.processInfo.processIdentifier)"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        if (try? process.run()) != nil {
            caffeinateProcess = process
        }
    }

    private func stopSleepGuard() {
        if let proc = caffeinateProcess, proc.isRunning {
            proc.terminate()
        }
        caffeinateProcess = nil
    }
}
