import Foundation

/// Fast, read-only local repository analyzer that inspects a project folder with zero AI token cost
/// and recommends bugs, roadmap items, TODOs, missing tests, and hygiene improvements.
public struct LocalProjectScanner: ProjectAnalyzer, Sendable {
    public let displayName: String = "Local Codebase Scanner"

    private let maxFilesToInspect: Int
    private let maxFileBytes: Int
    private let oversizedLineThreshold: Int

    private static let ignoredDirectoryNames: Set<String> = [
        ".git", ".build", "build", "DerivedData", "node_modules", "Pods",
        ".gradle", ".dart_tool", ".next", "dist", "out", "target", "vendor",
        ".swiftpm", "xcuserdata", ".idea", ".vscode", ".venv", "venv",
        "__pycache__", "Carthage", ".expo", "coverage", ".turbo"
    ]

    private static let sourceExtensions: Set<String> = [
        "swift", "kt", "kts", "java", "dart", "ts", "tsx", "js", "jsx",
        "py", "rs", "go", "rb", "php", "c", "cpp", "h", "hpp", "m", "mm", "cs"
    ]

    private static let checklistFilenames: Set<String> = [
        "roadmap.md", "todo.md", "bugs.md", "tasks.md", "readme.md", "backlog.md"
    ]

    public init(
        maxFilesToInspect: Int = 600,
        maxFileBytes: Int = 256 * 1024,
        oversizedLineThreshold: Int = 500
    ) {
        self.maxFilesToInspect = maxFilesToInspect
        self.maxFileBytes = maxFileBytes
        self.oversizedLineThreshold = oversizedLineThreshold
    }

    public func analyze(project: Project) async -> ProjectScanReport {
        scan(project: project)
    }

    /// Synchronous scanning entry point (also convenient for deterministic tests).
    public func scan(project: Project, now: Date = Date()) -> ProjectScanReport {
        guard let localPath = project.localPath, !localPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ProjectScanReport(
                projectID: project.id,
                scannedPath: "",
                scannedAt: now,
                errorMessage: "No local folder attached yet. Attach a folder to scan for bugs, TODOs, and next steps."
            )
        }

        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: localPath, isDirectory: &isDir), isDir.boolValue else {
            return ProjectScanReport(
                projectID: project.id,
                scannedPath: localPath,
                scannedAt: now,
                errorMessage: "Folder not found or inaccessible at \(localPath)."
            )
        }

        let rootURL = URL(fileURLWithPath: localPath, isDirectory: true).standardizedFileURL
        let rootPath = rootURL.path

        var detectedStacks = Set<String>()
        var hasTests = false
        var hasReadme = false
        var hasAgentGuide = false
        var sourceFilesCount = 0
        var filesScanned = 0

        var bugSuggestions: [SuggestedTask] = []
        var roadmapSuggestions: [SuggestedTask] = []
        var todoSuggestions: [SuggestedTask] = []
        var refactorSuggestions: [SuggestedTask] = []

        // Inspect top-level markers for tech stacks & docs.
        let topEntries = (try? fm.contentsOfDirectory(atPath: rootPath)) ?? []
        for name in topEntries {
            let lower = name.lowercased()
            if lower == "package.swift" || lower.hasSuffix(".xcodeproj") || lower.hasSuffix(".xcworkspace") {
                detectedStacks.insert("Swift / Apple")
            }
            if lower == "pubspec.yaml" {
                detectedStacks.insert("Flutter / Dart")
            }
            if lower == "settings.gradle" || lower == "settings.gradle.kts" || lower == "build.gradle.kts" {
                detectedStacks.insert("Android / KMM")
            }
            if lower == "package.json" {
                detectedStacks.insert("Node / TypeScript")
            }
            if lower == "pyproject.toml" || lower == "requirements.txt" {
                detectedStacks.insert("Python")
            }
            if lower == "cargo.toml" {
                detectedStacks.insert("Rust")
            }
            if lower == "readme.md" || lower == "readme" {
                hasReadme = true
            }
            if lower == "agents.md" || lower == "claude.md" {
                hasAgentGuide = true
            }
            if lower == "tests" || lower == "test" || lower == "__tests__" {
                hasTests = true
            }
        }

        // Walk project tree safely, skipping heavy/vendor directories.
        if let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .isSymbolicLinkKey, .isRegularFileKey],
            options: [.skipsPackageDescendants]
        ) {
            while let fileURL = enumerator.nextObject() as? URL {
                let name = fileURL.lastPathComponent
                let resourceValues = try? fileURL.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .isSymbolicLinkKey, .isRegularFileKey])
                guard resourceValues?.isSymbolicLink == false else {
                    enumerator.skipDescendants()
                    continue
                }

                if resourceValues?.isDirectory == true {
                    if Self.ignoredDirectoryNames.contains(name) {
                        enumerator.skipDescendants()
                        continue
                    }
                    let lowerDir = name.lowercased()
                    if lowerDir.contains("test") || lowerDir == "androidtest" || lowerDir == "commontest" {
                        hasTests = true
                    }
                    continue
                }

                guard resourceValues?.isRegularFile == true else { continue }
                guard filesScanned < maxFilesToInspect else { break }

                let ext = fileURL.pathExtension.lowercased()
                let lowerName = name.lowercased()
                let isSource = Self.sourceExtensions.contains(ext)
                let isChecklistDoc = Self.checklistFilenames.contains(lowerName)
                let isMarkdown = ext == "md"

                if isSource {
                    sourceFilesCount += 1
                    if lowerName.contains("test") || lowerName.contains("spec") {
                        hasTests = true
                    }
                }

                // Skip files we don't need to read.
                guard isSource || isChecklistDoc || (isMarkdown && fileURL.path.contains("/specs/")) else {
                    continue
                }

                if let size = resourceValues?.fileSize, size > maxFileBytes {
                    continue
                }

                filesScanned += 1

                guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
                    continue
                }

                let relPath = relativePath(of: fileURL.path, from: rootPath)
                let lines = content.components(separatedBy: .newlines)

                // Check for oversized source files.
                if isSource && lines.count >= oversizedLineThreshold && refactorSuggestions.count < 3 {
                    refactorSuggestions.append(
                        SuggestedTask(
                            title: "Refactor large file \(fileURL.lastPathComponent) (\(lines.count) lines)",
                            details: "Split \(relPath) into smaller, testable modules to make autonomous changes safer and easier to review.",
                            category: .refactor,
                            kind: .task,
                            recommendedTier: .mid,
                            fileReference: relPath
                        )
                    )
                }

                for (index, rawLine) in lines.enumerated() {
                    let lineNumber = index + 1
                    let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

                    // 1. Unchecked Markdown tasks in roadmaps / specs / README / TODO docs.
                    if (isChecklistDoc || isMarkdown) && (trimmed.hasPrefix("- [ ] ") || trimmed.hasPrefix("* [ ] ")) {
                        if roadmapSuggestions.count < 8 {
                            let taskText = String(trimmed.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                            if taskText.count >= 4 {
                                let cleanTitle = truncate(taskText, limit: 92)
                                roadmapSuggestions.append(
                                    SuggestedTask(
                                        title: cleanTitle,
                                        details: "Found unchecked roadmap/checklist item in \(relPath) at line \(lineNumber).",
                                        category: .roadmap,
                                        kind: lowerName.contains("bug") ? .bug : .roadmap,
                                        recommendedTier: inferTier(from: taskText, fallback: project.defaultTier),
                                        fileReference: "\(relPath):\(lineNumber)"
                                    )
                                )
                            }
                        }
                        continue
                    }

                    // 2. Source code FIXME / BUG / HACK / TODO comments.
                    if isSource {
                        if let marker = extractMarker(from: rawLine, keywords: ["FIXME", "BUG", "HACK"]) {
                            if bugSuggestions.count < 8 {
                                let title = marker.isEmpty
                                    ? "Investigate \(fileURL.lastPathComponent) issue at line \(lineNumber)"
                                    : truncate(marker, limit: 92)
                                bugSuggestions.append(
                                    SuggestedTask(
                                        title: title,
                                        details: "Flagged in source code at \(relPath):\(lineNumber).",
                                        category: .bug,
                                        kind: .bug,
                                        recommendedTier: .mid,
                                        fileReference: "\(relPath):\(lineNumber)"
                                    )
                                )
                            }
                        } else if let todoText = extractMarker(from: rawLine, keywords: ["TODO"]) {
                            if todoSuggestions.count < 6 {
                                let title = todoText.isEmpty
                                    ? "Complete TODO in \(fileURL.lastPathComponent):\(lineNumber)"
                                    : truncate(todoText, limit: 92)
                                todoSuggestions.append(
                                    SuggestedTask(
                                        title: title,
                                        details: "Found TODO comment at \(relPath):\(lineNumber).",
                                        category: .todo,
                                        kind: .task,
                                        recommendedTier: inferTier(from: todoText, fallback: .low),
                                        fileReference: "\(relPath):\(lineNumber)"
                                    )
                                )
                            }
                        }
                    }
                }
            }
        }

        // Git inspection (read-only).
        let gitInfo = inspectGitStatus(at: rootURL)

        var hygieneSuggestions: [SuggestedTask] = []

        if sourceFilesCount > 0 && !hasTests {
            hygieneSuggestions.append(
                SuggestedTask(
                    title: "Add unit test suite for core modules",
                    details: "Detected \(sourceFilesCount) source files with no test suite. Great overnight task for a Low/Mid model.",
                    category: .testing,
                    kind: .task,
                    recommendedTier: .low,
                    fileReference: nil
                )
            )
        }

        if gitInfo.uncommittedCount > 0 {
            hygieneSuggestions.append(
                SuggestedTask(
                    title: "Review & commit \(gitInfo.uncommittedCount) uncommitted git changes",
                    details: "Clean working trees keep Night Shift worktrees predictable and avoid merge conflicts.",
                    category: .hygiene,
                    kind: .task,
                    recommendedTier: .low,
                    fileReference: gitInfo.branch.map { "git:\($0)" }
                )
            )
        }

        if !hasReadme {
            hygieneSuggestions.append(
                SuggestedTask(
                    title: "Generate project README & architecture overview",
                    details: "No README.md found at project root. Adding build/run instructions boosts autonomous agent accuracy.",
                    category: .hygiene,
                    kind: .task,
                    recommendedTier: .low,
                    fileReference: "README.md"
                )
            )
        } else if !hasAgentGuide && sourceFilesCount >= 5 {
            hygieneSuggestions.append(
                SuggestedTask(
                    title: "Add AGENTS.md guide for autonomous Night Shift runs",
                    details: "Document build commands, test commands, and code conventions so Claude/Codex/Gemini follow your project style.",
                    category: .hygiene,
                    kind: .task,
                    recommendedTier: .low,
                    fileReference: "AGENTS.md"
                )
            )
        }

        // Prioritize bugs & roadmap items first, then TODOs, refactors, and testing/hygiene.
        let allSuggestions = bugSuggestions + roadmapSuggestions + todoSuggestions + refactorSuggestions + hygieneSuggestions

        return ProjectScanReport(
            projectID: project.id,
            scannedPath: rootPath,
            scannedAt: now,
            detectedStacks: detectedStacks.sorted(),
            filesScanned: filesScanned,
            hasTests: hasTests,
            gitBranch: gitInfo.branch,
            uncommittedChangesCount: gitInfo.uncommittedCount,
            errorMessage: nil,
            suggestions: allSuggestions
        )
    }

    private func relativePath(of fullPath: String, from rootPath: String) -> String {
        if fullPath.hasPrefix(rootPath + "/") {
            return String(fullPath.dropFirst(rootPath.count + 1))
        }
        return URL(fileURLWithPath: fullPath).lastPathComponent
    }

    private func truncate(_ text: String, limit: Int) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit - 1)) + "…"
    }

    private func inferTier(from text: String, fallback: ModelTier) -> ModelTier {
        let lower = text.lowercased()
        let highKeywords = ["architect", "security", "auth", "crash", "memory leak", "migration", "concurrency", "sync", "payment"]
        if highKeywords.contains(where: { lower.contains($0) }) {
            return .high
        }
        let lowKeywords = ["lint", "typo", "doc", "readme", "comment", "rename", "format", "test"]
        if lowKeywords.contains(where: { lower.contains($0) }) {
            return .low
        }
        return fallback
    }

    private func extractMarker(from line: String, keywords: [String]) -> String? {
        // Only match comment lines to avoid false positives on string constants/enums.
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let isComment = trimmed.hasPrefix("//") || trimmed.hasPrefix("#") || trimmed.hasPrefix("/*") || trimmed.hasPrefix("*") || line.contains("//")
        guard isComment else { return nil }

        for keyword in keywords {
            for token in ["\(keyword):", "\(keyword) ", "\(keyword)("] {
                if let range = line.range(of: token) {
                    var remainder = String(line[range.upperBound...])
                        .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ":-*)/")))
                    if remainder.hasSuffix("*/") {
                        remainder = String(remainder.dropLast(2)).trimmingCharacters(in: .whitespaces)
                    }
                    return remainder
                }
            }
        }
        return nil
    }

    private func inspectGitStatus(at rootURL: URL) -> (branch: String?, uncommittedCount: Int) {
        let gitDir = rootURL.appendingPathComponent(".git")
        guard (try? gitDir.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false else {
            return (nil, 0)
        }

        var branch: String?
        let headFile = gitDir.appendingPathComponent("HEAD")
        if (try? headFile.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
           let headContent = try? String(contentsOf: headFile, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        {
            if headContent.hasPrefix("ref: refs/heads/") {
                branch = String(headContent.dropFirst("ref: refs/heads/".count))
            } else if !headContent.isEmpty {
                branch = String(headContent.prefix(7))
            }
        }

        // Fast porcelain status check.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "--no-optional-locks", "-c", "core.fsmonitor=false", "-C", rootURL.path, "status", "--porcelain"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        var uncommittedCount = 0
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            if process.terminationStatus == 0, let output = String(data: data, encoding: .utf8) {
                uncommittedCount = output
                    .split(whereSeparator: \.isNewline)
                    .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                    .count
            }
        } catch {
            uncommittedCount = 0
        }

        return (branch, uncommittedCount)
    }
}
