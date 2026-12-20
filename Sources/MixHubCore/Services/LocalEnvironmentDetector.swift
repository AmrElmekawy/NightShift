import Foundation

/// Detects locally installed AI agent CLI tools on macOS without spawning external prompts.
public struct LocalEnvironmentDetector: Sendable {
    public init() {}

    /// Searches PATH and common macOS tool locations for an executable binary.
    public func detectCLIPath(for kind: AIProviderKind) -> String? {
        detectExecutable(named: kind.defaultExecutableName)
    }

    public func detectAll() -> [AIProviderKind: String] {
        var found: [AIProviderKind: String] = [:]
        for kind in AIProviderKind.allCases {
            if let path = detectCLIPath(for: kind) {
                found[kind] = path
            }
        }
        return found
    }

    public func detectExecutable(named executable: String) -> String? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path

        var searchDirs: [String] = []
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            searchDirs.append(contentsOf: envPath.split(separator: ":").map(String.init))
        }

        // Common macOS binary locations often omitted when launched from Finder/GUI.
        searchDirs.append(contentsOf: [
            "\(home)/.local/bin",
            "\(home)/.bun/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin"
        ])

        // Check installed NVM node versions if present.
        let nvmRoot = "\(home)/.nvm/versions/node"
        if let versions = try? fm.contentsOfDirectory(atPath: nvmRoot) {
            for version in versions.sorted().reversed() {
                searchDirs.append("\(nvmRoot)/\(version)/bin")
            }
        }

        var seen = Set<String>()
        for dir in searchDirs where !dir.isEmpty && seen.insert(dir).inserted {
            let candidate = (dir as NSString).appendingPathComponent(executable)
            if fm.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }
}
