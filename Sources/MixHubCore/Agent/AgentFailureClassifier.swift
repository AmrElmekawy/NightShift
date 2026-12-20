import Foundation

public enum AgentFailure: String, Sendable {
    case exhausted, throttled, authentication, network, timeout, cancelled, unknown

    /// Accept only a structured terminal provider error. Never search human-readable CLI advice.
    public static func classify(_ data: Data?, provider: AIProviderKind) -> Self {
        guard let data, let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .unknown
        }
        let error = root["error"] as? [String: Any] ?? root
        guard let code = error["code"] as? String ?? error["type"] as? String ?? root["error"] as? String else {
            return .unknown
        }
        switch (provider, code) {
        case (.codex, "usage_limit_reached"), (.codex, "insufficient_quota"), (.claude, "usage_limit_reached"):
            return .exhausted
        case (_, "rate_limit_error"), (_, "rate_limit_exceeded"), (_, "rate_limit"): return .throttled
        case (_, "authentication_error"), (_, "invalid_api_key"), (_, "authentication_failed"): return .authentication
        case (_, "timeout"), (_, "request_timeout"): return .timeout
        case (_, "network_error"): return .network
        default: return .unknown
        }
    }

    public static func resetTime(_ data: Data?, provider: AIProviderKind) -> Date? {
        guard classify(data, provider: provider) == .exhausted, let data,
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        let payload = root["error"] as? [String: Any] ?? root
        if let iso = payload["resets_at"] as? String { return ISO8601DateFormatter().date(from: iso) }
        if let epoch = payload["resets_at"] as? Double, (1_000_000_000..<10_000_000_000).contains(epoch) {
            return Date(timeIntervalSince1970: epoch)
        }
        return nil
    }

    public func event(
        id: UUID, provider: AIProviderKind, requestedModel: String?, retryAt: Date? = nil, now: Date = Date()
    ) -> ActivityEvent {
        let outcome: Outcome =
            switch self {
            case .exhausted: .usageStopped
            case .cancelled: .cancelled
            case .throttled: .throttled
            default: .failed
            }
        var event = ActivityEvent(outcome, actor: .cli, at: now, id: id, attempt: id)
        event.provider = provider
        event.retryAt = retryAt
        event.requestedModel = requestedModel
        event.reason = rawValue.capitalized
        return event
    }
}
