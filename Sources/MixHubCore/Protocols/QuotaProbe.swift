import Foundation

/// Pluggable telemetry probe for reading live AI subscription quotas.
/// Future features (`002-live-quota-probes`) implement concrete probes per provider.
public protocol QuotaProbe: Sendable {
    var providerKind: AIProviderKind { get }
    func fetchQuota() async throws -> QuotaSnapshot
}
