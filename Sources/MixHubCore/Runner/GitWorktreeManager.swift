import Foundation

/// Handle to a live isolated git worktree created for one Night Shift task.
public struct PreparedWorktree: Hashable, Sendable {
    public let repoPath: String
    public let worktreePath: String
    public let branchName: String
    public let baseCommit: String
}

/// Summary of changes produced inside an isolated git worktree.
public struct WorktreeInspection: Hashable, Sendable {
    public let commitCount: Int
    public let diffStat: String
    public let hasChanges: Bool
    public let testVerificationNote: String?
}

/// Manages isolated git worktrees so Night Shift workers never touch `main` or uncommitted daytime edits.
public struct GitWorktreeManager: Sendable {
    public let worktreesRoot: URL

    public init(worktreesRoot: URL? = nil) {
        if let worktreesRoot {
            self.worktreesRoot = worktreesRoot
        } else {
            let appSupport = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first ?? FileManager.default.homeDirectoryForCurrentUser
            self.worktreesRoot = appSupport
                .appendingPathComponent("MixHub", isDirectory: true)
                .appendingPathComponent("worktrees", isDirectory: true)
        }
    }

    /// Creates a new isolated git worktree + branch from `HEAD`.
    public func createWorktree(for repoPath: String, taskTitle: String, taskID: UUID) throws -> PreparedWorktree {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: repoPath, isDirectory: &isDir), isDir.boolValue else {
            throw AgentError("Project folder not found at \(repoPath).")
        }
        guard fm.fileExists(atPath: (repoPath as NSString).appendingPathComponent(".git")) else {
            throw AgentError("Project folder is not a git repository (missing .git).")
        }

        let baseCommit = try git(["rev-parse", "HEAD"], in: repoPath)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !baseCommit.isEmpty else {
            throw AgentError("Repository has no commits yet. Make an initial commit before running Night Shift.")
        }

        try fm.createDirectory(at: worktreesRoot, withIntermediateDirectories: true)

        let slug = Self.slugify(taskTitle)
        let shortID = String(taskID.uuidString.prefix(6)).lowercased()
        let uniqueSuffix = String(UUID().uuidString.prefix(4)).lowercased()
        let branchName = "mixhub/\(slug)-\(shortID)-\(uniqueSuffix)"
        let repoName = URL(fileURLWithPath: repoPath).lastPathComponent
        let worktreeURL = worktreesRoot.appendingPathComponent("\(repoName)-\(shortID)-\(uniqueSuffix)", isDirectory: true)

        _ = try git(["worktree", "add", "-b", branchName, worktreeURL.path, baseCommit], in: repoPath)

        return PreparedWorktree(
            repoPath: repoPath,
            worktreePath: worktreeURL.path,
            branchName: branchName,
            baseCommit: baseCommit
        )
    }

    /// Stages and commits any leftover edits inside the isolated worktree, then returns commit count and diff stat.
    public func finalizeAndInspect(
        worktree: PreparedWorktree,
        fallbackCommitTitle: String
    ) throws -> WorktreeInspection {
        let status = try git(["status", "--porcelain"], in: worktree.worktreePath)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if !status.isEmpty {
            _ = try git(["add", "-A"], in: worktree.worktreePath)
            let message = "nightshift: \(fallbackCommitTitle.prefix(72))"
            _ = try? git(["commit", "-m", message], in: worktree.worktreePath)
        }

        let countRaw = (try? git(["rev-list", "--count", "\(worktree.baseCommit)..HEAD"], in: worktree.worktreePath))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "0"
        let commitCount = Int(countRaw) ?? 0

        let diffStat = (try? git(["diff", "--stat", "\(worktree.baseCommit)..HEAD"], in: worktree.worktreePath))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let testNote = runSwiftTestsIfApplicable(in: worktree.worktreePath)

        return WorktreeInspection(
            commitCount: commitCount,
            diffStat: diffStat,
            hasChanges: commitCount > 0 || !diffStat.isEmpty,
            testVerificationNote: testNote
        )
    }

    private func runSwiftTestsIfApplicable(in directory: String) -> String? {
        let packageFile = (directory as NSString).appendingPathComponent("Package.swift")
        guard FileManager.default.fileExists(atPath: packageFile) else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/swift")
        process.arguments = ["test"]
        process.currentDirectoryURL = URL(fileURLWithPath: directory)
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
            _ = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return process.terminationStatus == 0 ? "✅ swift test passed" : "⚠️ swift test failed (exit \(process.terminationStatus))"
        } catch {
            return nil
        }
    }

    /// Safely merges the task branch into the source repository's current branch (requires a clean working tree).
    public func mergeBranchIntoRepo(repoPath: String, branchName: String) throws -> String {
        let dirty = try git(["status", "--porcelain"], in: repoPath)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard dirty.isEmpty else {
            throw AgentError("Commit or stash uncommitted changes in the main repo before merging \(branchName).")
        }
        return try git(["merge", "--no-ff", branchName, "-m", "Merge \(branchName) from MixHub Night Shift"], in: repoPath)
    }

    /// Removes the isolated worktree directory (and optionally deletes the temporary branch).
    public func removeWorktree(repoPath: String, worktreePath: String, deleteBranch: String? = nil) {
        _ = try? git(["worktree", "remove", "--force", worktreePath], in: repoPath)
        try? FileManager.default.removeItem(atPath: worktreePath)
        _ = try? git(["worktree", "prune"], in: repoPath)
        if let branch = deleteBranch {
            _ = try? git(["branch", "-D", branch], in: repoPath)
        }
    }

    public static func slugify(_ text: String) -> String {
        let allowed = CharacterSet.alphanumerics
        let lower = text.lowercased()
        var result = ""
        var lastWasDash = false
        for scalar in lower.unicodeScalars {
            if allowed.contains(scalar) {
                result.unicodeScalars.append(scalar)
                lastWasDash = false
            } else if !lastWasDash && !result.isEmpty {
                result.append("-")
                lastWasDash = true
            }
            if result.count >= 24 { break }
        }
        while result.hasSuffix("-") { result.removeLast() }
        return result.isEmpty ? "task" : result
    }

    @discardableResult
    private func git(_ arguments: [String], in directory: String) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "--no-optional-locks", "-c", "core.fsmonitor=false", "-C", directory] + arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        try process.run()
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let outText = String(decoding: outData, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            let errText = String(decoding: errData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw AgentError(errText.isEmpty ? "git \(arguments.first ?? "") failed (exit \(process.terminationStatus))." : errText)
        }
        return outText
    }
}
