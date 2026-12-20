import Foundation

/// Persistence abstraction for loading and saving MixHub's workspace state.
public protocol StateRepository: Sendable {
    func load() throws -> HubState?
    func save(_ state: HubState) throws
}
