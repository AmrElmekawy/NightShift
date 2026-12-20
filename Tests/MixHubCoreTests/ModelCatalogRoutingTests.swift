import Foundation
import Testing
@testable import MixHubCore

@Suite("Model Catalog & Concrete Model Routing")
struct ModelCatalogRoutingTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
    private let engine = HubWorkspaceEngine()

    @Test("Default catalogs populate Claude Opus/Sonnet/Haiku and Google Neon/Carbon/Hydrogen")
    func defaultCatalogsPerProvider() {
        let claudeModels = AIModelCatalog.defaultModels(for: .claude)
        #expect(claudeModels.contains { $0.displayName == "Claude Opus" && $0.tier == .high && $0.isDefaultForTier })
        #expect(claudeModels.contains { $0.displayName == "Claude Sonnet" && $0.tier == .mid && $0.isDefaultForTier })
        #expect(claudeModels.contains { $0.displayName == "Claude Haiku" && $0.tier == .low && $0.isDefaultForTier })

        let googleModels = AIModelCatalog.defaultModels(for: .gemini)
        #expect(googleModels.contains { $0.displayName == "Gemini Neon" && $0.tier == .high && $0.isDefaultForTier })
        #expect(googleModels.contains { $0.displayName == "Gemini Carbon" && $0.tier == .mid && $0.isDefaultForTier })
        #expect(googleModels.contains { $0.displayName == "Gemini Hydrogen" && $0.tier == .low && $0.isDefaultForTier })
    }

    @Test("Project pinned to Google + Gemini Carbon routes its tasks specifically to Gemini Carbon")
    func pinnedProjectModelRouting() {
        var state = SeedData.makeStarterState(now: fixedNow)
        let google = state.providers.first { $0.kind == .gemini }!
        let carbon = google.availableModels.first { $0.displayName == "Gemini Carbon" }!

        let project = engine.addProject(
            to: &state,
            name: "mgles al nour",
            defaultTier: .high,
            preferredProviderID: google.id,
            preferredModelID: carbon.id,
            now: fixedNow
        )!

        let task = engine.addWorkItem(
            to: &state,
            title: "Optimize audio caching",
            projectID: project.id,
            tier: .high,
            queueForNightShift: true,
            priority: 1,
            now: fixedNow
        )!

        _ = engine.distributeNightShift(in: &state, now: fixedNow)

        let routed = state.workItems.first { $0.id == task.id }!
        #expect(routed.assignedProviderID == google.id)
        #expect(routed.assignedModelID == carbon.id)
        #expect(routed.assignedModelName == "Gemini Carbon")
    }

    @Test("Changing project provider clears incompatible pinned model and uses new provider tier default")
    func switchingProviderClearsIncompatibleModel() {
        var state = SeedData.makeStarterState(now: fixedNow)
        let google = state.providers.first { $0.kind == .gemini }!
        let claude = state.providers.first { $0.kind == .claude }!
        let neon = google.availableModels.first { $0.displayName == "Gemini Neon" }!

        let project = engine.addProject(
            to: &state,
            name: "SwitchTest",
            defaultTier: .high,
            preferredProviderID: google.id,
            preferredModelID: neon.id,
            now: fixedNow
        )!

        engine.updateProjectPreferredProvider(in: &state, projectID: project.id, providerID: claude.id, now: fixedNow)
        let updated = state.projects.first { $0.id == project.id }!
        #expect(updated.preferredProviderID == claude.id)
        #expect(updated.preferredModelID == nil)

        let task = engine.addWorkItem(
            to: &state,
            title: "Architecture review",
            projectID: project.id,
            tier: .high,
            queueForNightShift: true,
            priority: 1,
            now: fixedNow
        )!

        _ = engine.distributeNightShift(in: &state, now: fixedNow)
        let routed = state.workItems.first { $0.id == task.id }!
        #expect(routed.assignedProviderID == claude.id)
        #expect(routed.assignedModelName == "Claude Opus")
    }

    @Test("Adding custom model and setting it as tier default updates scheduler routing")
    func addCustomModelAndSetTierDefault() {
        var state = SeedData.makeStarterState(now: fixedNow)
        let googleID = state.providers.first { $0.kind == .gemini }!.id

        let custom = engine.addModel(
            to: &state,
            providerID: googleID,
            displayName: "Gemini Helium",
            cliModelFlag: "helium",
            tier: .high,
            makeDefaultForTier: true
        )!

        let project = engine.addProject(
            to: &state,
            name: "Helium Project",
            defaultTier: .high,
            preferredProviderID: googleID,
            now: fixedNow
        )!
        let task = engine.addWorkItem(
            to: &state,
            title: "Deep refactor",
            projectID: project.id,
            tier: .high,
            queueForNightShift: true,
            priority: 1,
            now: fixedNow
        )!

        _ = engine.distributeNightShift(in: &state, now: fixedNow)
        let routed = state.workItems.first { $0.id == task.id }!
        #expect(routed.assignedModelID == custom.id)
        #expect(routed.assignedModelName == "Gemini Helium")

        // Removing the custom model cleans up any project reference.
        engine.updateProjectPreferredModel(in: &state, projectID: project.id, modelID: custom.id, now: fixedNow)
        engine.removeModel(in: &state, providerID: googleID, modelID: custom.id)
        #expect(state.projects.first { $0.id == project.id }?.preferredModelID == nil)
    }

    @Test("Failover resolves fallback provider's default model for the task tier")
    func failoverResolvesFallbackConcreteModel() {
        var state = SeedData.makeStarterState(now: fixedNow)
        let google = state.providers.first { $0.kind == .gemini }!
        let neon = google.availableModels.first { $0.displayName == "Gemini Neon" }!

        let project = engine.addProject(
            to: &state,
            name: "Failover Model Test",
            defaultTier: .high,
            preferredProviderID: google.id,
            preferredModelID: neon.id,
            now: fixedNow
        )!
        let task = engine.addWorkItem(
            to: &state,
            title: "Critical migration",
            projectID: project.id,
            tier: .high,
            queueForNightShift: true,
            priority: 1,
            now: fixedNow
        )!

        // Put Google into cooldown -> should fail over to expiring-soon Claude Opus!
        engine.toggleCooldown(in: &state, providerID: google.id, now: fixedNow)
        _ = engine.distributeNightShift(in: &state, now: fixedNow)

        let routed = state.workItems.first { $0.id == task.id }!
        #expect(routed.assignedProviderID != google.id)
        #expect(routed.assignedModelName == "Claude Opus")
    }

    @Test("Backward compatibility: v0.2 state.json without availableModels or preferredModelID hydrates default catalogs cleanly")
    func v2StateJSONBackwardCompatibility() throws {
        let starter = SeedData.makeStarterState(now: fixedNow)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(starter)

        // Strip `availableModels`, `preferredModelID`, `assignedModelID`, `assignedModelName`
        var root = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        if var providers = root["providers"] as? [[String: Any]] {
            for idx in providers.indices {
                providers[idx].removeValue(forKey: "availableModels")
            }
            root["providers"] = providers
        }
        if var projects = root["projects"] as? [[String: Any]] {
            for idx in projects.indices {
                projects[idx].removeValue(forKey: "preferredModelID")
            }
            root["projects"] = projects
        }
        if var items = root["workItems"] as? [[String: Any]] {
            for idx in items.indices {
                items[idx].removeValue(forKey: "assignedModelID")
                items[idx].removeValue(forKey: "assignedModelName")
            }
            root["workItems"] = items
        }

        let legacyData = try JSONSerialization.data(withJSONObject: root)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(HubState.self, from: legacyData)

        let decodedGoogle = decoded.providers.first { $0.kind == .gemini }!
        #expect(decodedGoogle.availableModels.contains { $0.displayName == "Gemini Neon" })
        let decodedClaude = decoded.providers.first { $0.kind == .claude }!
        #expect(decodedClaude.availableModels.contains { $0.displayName == "Claude Opus" })
    }
}
