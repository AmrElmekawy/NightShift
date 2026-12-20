import Darwin
import Foundation

/// Result produced by a `NightShiftWorker` for one task attempt.
public struct WorkerExecutionResult: Hashable, Sendable {
    public let summary: String
    public let failure: AgentFailure?
    public let retryAt: Date?
    public let errorMessage: String?

    public var succeeded: Bool { failure == nil && errorMessage == nil }

    public init(
        summary: String,
        failure: AgentFailure? = nil,
        retryAt: Date? = nil,
        errorMessage: String? = nil
    ) {
        self.summary = summary
        self.failure = failure
        self.retryAt = retryAt
        self.errorMessage = errorMessage
    }
}

/// Pluggable autonomous execution worker operating strictly inside a prepared git worktree.
public protocol NightShiftWorker: Sendable {
    func execute(
        item: WorkItem,
        project: Project,
        provider: AIProvider,
        modelFlag: String?,
        worktree: PreparedWorktree,
        timeout: Duration
    ) async throws -> WorkerExecutionResult
}

/// Real local CLI execution worker supporting Codex (`codex exec`) and Claude Code (`claude -p`).
public struct LocalCLINightShiftWorker: NightShiftWorker, Sendable {
    private let detector = LocalEnvironmentDetector()

    public init() {}

    public func execute(
        item: WorkItem,
        project: Project,
        provider: AIProvider,
        modelFlag: String?,
        worktree: PreparedWorktree,
        timeout: Duration = .seconds(480)
    ) async throws -> WorkerExecutionResult {
        guard let cliPath = provider.detectedCLIPath ?? detector.detectCLIPath(for: provider.kind) else {
            return WorkerExecutionResult(
                summary: "",
                failure: .unknown,
                errorMessage: "CLI '\(provider.kind.defaultExecutableName)' is not installed on this Mac."
            )
        }

        let prompt = Self.buildPrompt(item: item, project: project, branchName: worktree.branchName)
        return try await runCLI(
            prompt: prompt,
            kind: provider.kind,
            modelFlag: modelFlag,
            cli: URL(fileURLWithPath: cliPath),
            worktreeURL: URL(fileURLWithPath: worktree.worktreePath, isDirectory: true),
            timeout: timeout
        )
    }

    public static func buildPrompt(item: WorkItem, project: Project, branchName: String) -> String {
        var lines: [String] = [
            "You are running an autonomous MixHub Night Shift coding task inside an isolated git worktree.",
            "Project: \(project.name)",
            "Branch: \(branchName)",
            "Task Title: \(item.title)",
            "Task Kind: \(item.kind.label) | Target Complexity Tier: \(item.tier.label)",
        ]
        if !item.details.isEmpty {
            lines.append("Details: \(item.details)")
        }
        if let ref = item.externalRef, !ref.isEmpty {
            lines.append("Reference: \(ref)")
        }
        lines.append("")
        lines.append("Strict Rules:")
        lines.append("1. Work ONLY inside the current repository directory. Do NOT push, force-push, or modify other branches.")
        lines.append("2. Keep your changes focused strictly on this task. If the file has a FIXME/BUG/TODO comment for this task, resolve it and remove that marker.")
        lines.append("3. If the task is an unchecked item in ROADMAP.md, mark it `[x]` once implemented and verified.")
        lines.append("4. Add or update unit tests covering your fix/feature and run the project's test suite (e.g. `swift test --disable-sandbox` or `swift test`) if permitted.")
        lines.append("5. Do NOT run `git commit` or `git push` — MixHub automatically commits your verified worktree changes onto the isolated branch.")
        lines.append("6. Reply with a short 2-3 sentence summary of what changed and test results.")
        return lines.joined(separator: "\n")
    }

    public static func arguments(
        kind: AIProviderKind,
        modelFlag: String?,
        answerFile: URL
    ) throws -> [String] {
        let trimmedModel = modelFlag?.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelArgs: [String] = (trimmedModel?.isEmpty == false) ? ["--model", trimmedModel!] : []

        switch kind {
        case .claude:
            let safeTools = [
                "Read", "Edit", "Write", "Glob", "Grep",
                "Bash(swift test*)", "Bash(swift build*)",
                "Bash(flutter test*)", "Bash(npm test*)",
                "Bash(./gradlew test*)", "Bash(pytest*)"
            ].joined(separator: ",")
            return [
                "-p",
                "--permission-mode", "acceptEdits",
                "--allowedTools", safeTools,
                "--max-turns", "20",
                "--no-session-persistence",
                "--output-format", "json",
            ] + modelArgs
        case .codex:
            return [
                "exec",
                "--ephemeral",
                "--skip-git-repo-check",
                "--sandbox", "workspace-write",
                "-c", "approval_policy=\"never\"",
                "--color", "never",
            ] + modelArgs + [
                "-o", answerFile.path,
                "-",
            ]
        default:
            throw AgentError("Live Night Shift execution currently supports Codex and Claude Code CLIs.")
        }
    }

    func runCLI(
        prompt: String,
        kind: AIProviderKind,
        modelFlag: String?,
        cli: URL,
        worktreeURL: URL,
        timeout: Duration
    ) async throws -> WorkerExecutionResult {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("MixHubRun-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: tempDir) }

        let inputURL = tempDir.appendingPathComponent("prompt.txt")
        let outputURL = tempDir.appendingPathComponent("stdout.txt")
        let errorURL = tempDir.appendingPathComponent("stderr.txt")
        let answerURL = tempDir.appendingPathComponent("answer.txt")

        try Data(prompt.utf8).write(to: inputURL)
        try Data().write(to: outputURL)
        try Data().write(to: errorURL)

        let stdin = try FileHandle(forReadingFrom: inputURL)
        let stdout = try FileHandle(forWritingTo: outputURL)
        let stderr = try FileHandle(forWritingTo: errorURL)
        defer {
            try? stdin.close()
            try? stdout.close()
            try? stderr.close()
        }

        let process = Process()
        process.executableURL = cli
        process.arguments = try Self.arguments(kind: kind, modelFlag: modelFlag, answerFile: answerURL)
        process.currentDirectoryURL = worktreeURL
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = cli.deletingLastPathComponent().path + ":" + (env["PATH"] ?? "/usr/bin:/bin")
        process.environment = env
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr

        try Task.checkCancellation()
        try process.run()

        let deadline = ContinuousClock.now + timeout
        do {
            while process.isRunning {
                guard ContinuousClock.now < deadline else {
                    terminateReliably(process)
                    return WorkerExecutionResult(
                        summary: "",
                        failure: .timeout,
                        errorMessage: "Task worker timed out."
                    )
                }
                try await Task.sleep(for: .milliseconds(150))
            }
            process.waitUntilExit()
            try Task.checkCancellation()
        } catch is CancellationError {
            terminateReliably(process)
            throw CancellationError()
        }

        let stderrData = (try? Data(contentsOf: errorURL)) ?? Data()
        let stdoutData = (try? Data(contentsOf: outputURL)) ?? Data()

        guard process.terminationStatus == 0 else {
            let payload = AgentFailure.classify(stdoutData, provider: kind) == .unknown ? stderrData : stdoutData
            let classified = AgentFailure.classify(payload, provider: kind)
            let retryAt = AgentFailure.resetTime(payload, provider: kind)
            let errText = String(decoding: stderrData, as: UTF8.self)
                .split(whereSeparator: \.isNewline)
                .last
                .map { String($0.prefix(180)) } ?? "Exit code \(process.terminationStatus)"
            return WorkerExecutionResult(
                summary: "",
                failure: classified,
                retryAt: retryAt,
                errorMessage: "\(kind.defaultName) failed (exit \(process.terminationStatus)): \(errText)"
            )
        }

        let summary: String
        if kind == .claude {
            let json = (try? JSONSerialization.jsonObject(with: stdoutData)) as? [String: Any]
            if (json?["is_error"] as? Bool) == true {
                let classified = AgentFailure.classify(stdoutData, provider: kind)
                let retryAt = AgentFailure.resetTime(stdoutData, provider: kind)
                let detail = (json?["result"] as? String).map { String($0.prefix(180)) } ?? "Claude returned an error."
                return WorkerExecutionResult(
                    summary: "",
                    failure: classified,
                    retryAt: retryAt,
                    errorMessage: detail
                )
            }
            summary = (json?["result"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                ?? "Task completed in worktree."
        } else {
            let ans = (try? String(contentsOf: answerURL, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
            summary = (ans?.isEmpty == false) ? ans! : "Task completed in worktree."
        }

        return WorkerExecutionResult(summary: summary)
    }

    private func terminateReliably(_ process: Process) {
        guard process.isRunning else {
            process.waitUntilExit()
            return
        }
        process.terminate()
        let grace = Date().addingTimeInterval(0.3)
        while process.isRunning && Date() < grace {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
        }
        process.waitUntilExit()
    }
}
