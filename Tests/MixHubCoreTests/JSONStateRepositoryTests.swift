import Foundation
import Testing
@testable import MixHubCore

@Suite("JSONStateRepository")
struct JSONStateRepositoryTests {
    @Test("Saves and loads HubState round-trip atomically")
    func roundTripPersistence() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MixHubTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("state.json")
        let repo = JSONStateRepository(fileURL: fileURL)

        #expect(try repo.load() == nil)

        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let starter = SeedData.makeStarterState(now: fixedNow)
        try repo.save(starter)

        let loaded = try repo.load()
        #expect(loaded != nil)
        #expect(loaded?.providers.count == starter.providers.count)
        #expect(loaded?.projects.count == starter.projects.count)
        #expect(loaded?.workItems.count == starter.workItems.count)
        #expect(loaded?.nightShift.maxSessionBudgetPercent == starter.nightShift.maxSessionBudgetPercent)
    }
}
