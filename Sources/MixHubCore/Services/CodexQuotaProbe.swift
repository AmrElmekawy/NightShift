import Darwin
import Foundation

/// Live quota probe for ChatGPT / Codex using the official `codex app-server` local JSON-RPC
/// `account/rateLimits/read` method. Consumes zero tokens and reads no credential files directly.
public struct CodexQuotaProbe: QuotaProbe, Sendable {
    public let providerKind: AIProviderKind = .codex
    private let cliPath: String?
    private let timeoutSeconds: TimeInterval

    public init(cliPath: String? = nil, timeoutSeconds: TimeInterval = 8.0) {
        self.cliPath = cliPath
        self.timeoutSeconds = timeoutSeconds
    }

    public func fetchQuota() async throws -> QuotaSnapshot {
        let resolvedPath = cliPath ?? LocalEnvironmentDetector().detectCLIPath(for: .codex)
        guard let resolvedPath else {
            throw AgentError("Codex CLI is not installed.")
        }

        let responseLine = try runRateLimitRPC(cliURL: URL(fileURLWithPath: resolvedPath))
        return try Self.parseRateLimitsResponse(Data(responseLine.utf8))
    }

    /// Parses a JSON-RPC response line from `codex app-server` `account/rateLimits/read`.
    public static func parseRateLimitsResponse(_ data: Data, now: Date = Date()) throws -> QuotaSnapshot {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = root["result"] as? [String: Any],
              let limits = result["rateLimits"] as? [String: Any]
        else {
            throw AgentError("Unexpected Codex rateLimits response.")
        }

        let primary = limits["primary"] as? [String: Any]
        let secondary = limits["secondary"] as? [String: Any]

        let sessionWindow: QuotaWindow? = primary.map { window in
            let used = numericDouble(window["usedPercent"]) ?? 0
            let remaining = max(0, min(100, Int((100.0 - used).rounded())))
            let mins = Int(numericDouble(window["windowDurationMins"]) ?? 300)
            let reset = numericDouble(window["resetsAt"]).map { Date(timeIntervalSince1970: $0) }
            return QuotaWindow(remainingPercent: remaining, windowDurationMinutes: mins, resetAt: reset)
        }

        let weeklyRemaining: Int
        let weeklyReset: Date?
        if let secondary {
            let used = numericDouble(secondary["usedPercent"]) ?? 0
            weeklyRemaining = max(0, min(100, Int((100.0 - used).rounded())))
            weeklyReset = numericDouble(secondary["resetsAt"]).map { Date(timeIntervalSince1970: $0) }
        } else if let sessionWindow {
            weeklyRemaining = sessionWindow.remainingPercent
            weeklyReset = sessionWindow.resetAt
        } else {
            throw AgentError("No primary or secondary quota window present.")
        }

        return QuotaSnapshot(
            remainingPercent: weeklyRemaining,
            resetAt: weeklyReset,
            sessionWindow: sessionWindow,
            isUnlimited: false,
            source: .liveProbe,
            cooldownUntil: nil,
            updatedAt: now
        )
    }

    private static func numericDouble(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        if let n = value as? NSNumber { return n.doubleValue }
        return nil
    }

    private func runRateLimitRPC(cliURL: URL) throws -> String {
        let process = Process()
        process.executableURL = cliURL
        process.arguments = ["app-server"]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = cliURL.deletingLastPathComponent().path + ":" + (env["PATH"] ?? "/usr/bin:/bin")
        process.environment = env

        let inPipe = Pipe()
        let outPipe = Pipe()
        process.standardInput = inPipe
        process.standardOutput = outPipe
        process.standardError = FileHandle.nullDevice

        try process.run()
        defer {
            try? inPipe.fileHandleForWriting.close()
            if process.isRunning {
                process.terminate()
                let grace = Date().addingTimeInterval(0.25)
                while process.isRunning && Date() < grace {
                    Thread.sleep(forTimeInterval: 0.02)
                }
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
            process.waitUntilExit()
        }

        let payload = """
        {"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"mixhub","version":"1.0"}}}
        {"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read","params":{}}
        """ + "\n"
        try inPipe.fileHandleForWriting.write(contentsOf: Data(payload.utf8))

        let outFD = outPipe.fileHandleForReading.fileDescriptor
        var buffer = Data()
        let deadline = Date().addingTimeInterval(timeoutSeconds)

        while Date() < deadline {
            var pfd = pollfd(fd: outFD, events: Int16(POLLIN), revents: 0)
            let ready = poll(&pfd, 1, 100)
            if ready > 0 && (pfd.revents & Int16(POLLIN)) != 0 {
                var chunk = [UInt8](repeating: 0, count: 4096)
                let n = read(outFD, &chunk, chunk.count)
                if n <= 0 { break }
                buffer.append(contentsOf: chunk[0..<n])

                // Scan complete lines for our `id: 2` response.
                while let nl = buffer.firstIndex(of: 10) {
                    let lineData = buffer.subdata(in: 0..<nl)
                    buffer.removeSubrange(0...nl)
                    if let line = String(data: lineData, encoding: .utf8),
                       line.contains("\"rateLimits\"") && line.contains("\"id\":2")
                    {
                        return line
                    }
                }
            } else if !process.isRunning {
                break
            }
        }

        throw AgentError("Timed out reading live Codex rate limits.")
    }
}
