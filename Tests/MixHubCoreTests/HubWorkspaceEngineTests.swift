import Foundation
import Testing
@testable import MixHubCore

@Suite("End-to-End MixHub Functionalities")
struct HubWorkspaceEngineTests {
    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
    private let engine = HubWorkspaceEngine()

    @Test("Projects CRUD: create, update tier & preferred provider, and orphan cleanup on delete")
    func projectLifecycleAndTierInheritance() {
        var state = SeedData.makeStarterState(now: fixedNow)
        let initialProjectCount = state.projects.count
        let claudeID = state.providers.first { $0.kind == .claude }!.id

        // Empty title is rejected.
        #expect(engine.addProject(to: &state, name: "   ") == nil)

        // Create a High-tier project.
        let project = engine.addProject(
            to: &state,
            name: "NightShift Core",
            summary: "Local agent runner",
            localPath: "/tmp/NightShift",
            source: .github,
            defaultTier: .high,
            preferredProviderID: claudeID,
            now: fixedNow
        )
        #expect(project != nil)
        #expect(state.projects.count == initialProjectCount + 1)

        // New work item without explicit tier inherits the project's default tier (.high).
        let item = engine.addWorkItem(
            to: &state,
            title: "Build git worktree isolation",
            projectID: project!.id,
            kind: .feature,
            source: .github,
            externalRef: "GH-42",
            queueForNightShift: true,
            now: fixedNow
        )
        #expect(item?.tier == .high)
        #expect(item?.status == .queuedForNightShift)

        // Updating tier and preferred provider persists in state.
        engine.updateProjectTier(in: &state, projectID: project!.id, tier: .low, now: fixedNow)
        engine.updateProjectPreferredProvider(in: &state, projectID: project!.id, providerID: nil, now: fixedNow)
        let updated = state.projects.first { $0.id == project!.id }
        #expect(updated?.defaultTier == .low)
        #expect(updated?.preferredProviderID == nil)

        // Deleting a project clears projectID references on its items instead of crashing or deleting items.
        engine.deleteProject(in: &state, projectID: project!.id)
        #expect(state.projects.contains { $0.id == project!.id } == false)
        let orphanedItem = state.workItems.first { $0.id == item!.id }
        #expect(orphanedItem != nil)
        #expect(orphanedItem?.projectID == nil)
    }

    @Test("Tasks & Ideas: create, prioritize, queue/unqueue, change tier, and delete")
    func workItemAndIdeaWorkflow() {
        var state = SeedData.makeStarterState(now: fixedNow)

        let idea = engine.addWorkItem(
            to: &state,
            title: "Auto-summarize PR diffs before breakfast",
            kind: .idea,
            source: .trello,
            externalRef: "TRELLO-99",
            tier: .mid,
            queueForNightShift: false,
            priority: 3,
            now: fixedNow
        )!
        #expect(idea.status == .backlog)

        // Queue for Night Shift & distribute.
        engine.toggleNightShiftQueue(in: &state, itemID: idea.id)
        let result = engine.distributeNightShift(in: &state, now: fixedNow)
        #expect(result.assignedCount == result.totalCount)

        let queued = state.workItems.first { $0.id == idea.id }!
        #expect(queued.status == .queuedForNightShift)
        #expect(queued.assignedProviderID != nil)

        // Promote to P1 & High tier.
        engine.updateWorkItemPriority(in: &state, itemID: idea.id, priority: 1)
        engine.updateWorkItemTier(in: &state, itemID: idea.id, tier: .high)
        let promoted = state.workItems.first { $0.id == idea.id }!
        #expect(promoted.priority == 1)
        #expect(promoted.tier == .high)

        // Remove from Night Shift clears assignment.
        engine.toggleNightShiftQueue(in: &state, itemID: idea.id)
        let unqueued = state.workItems.first { $0.id == idea.id }!
        #expect(unqueued.status == .backlog)
        #expect(unqueued.assignedProviderID == nil)

        // Delete item.
        engine.deleteWorkItem(in: &state, itemID: idea.id)
        #expect(state.workItems.contains { $0.id == idea.id } == false)
    }

    @Test("Subscriptions: reserve sliders, tier toggles, disable, and cooldown failover")
    func subscriptionControlsAndFailover() {
        var state = SeedData.makeStarterState(now: fixedNow)
        let claudeID = state.providers.first { $0.kind == .claude }!.id
        let highTask = state.workItems.first { $0.status == .queuedForNightShift && $0.tier == .high }!

        // Initially Claude expires soonest (9h), so High task goes to Claude.
        _ = engine.distributeNightShift(in: &state, now: fixedNow)
        #expect(state.workItems.first { $0.id == highTask.id }?.assignedProviderID == claudeID)

        // Trigger cooldown on Claude -> High task automatically fails over to another High provider (Gemini/Codex).
        engine.toggleCooldown(in: &state, providerID: claudeID, now: fixedNow)
        let afterCooldown = engine.distributeNightShift(in: &state, now: fixedNow)
        let reassignedID = state.workItems.first { $0.id == highTask.id }?.assignedProviderID
        #expect(afterCooldown.assignedCount == afterCooldown.totalCount)
        #expect(reassignedID != nil)
        #expect(reassignedID != claudeID)

        // Clear cooldown & verify reserve protection: remaining 20% <= reserve 20% blocks assignment to Claude.
        engine.toggleCooldown(in: &state, providerID: claudeID, now: fixedNow)
        engine.setProviderRemaining(in: &state, providerID: claudeID, percent: 20, now: fixedNow)
        engine.setProviderReserve(in: &state, providerID: claudeID, percent: 20)
        _ = engine.distributeNightShift(in: &state, now: fixedNow)
        #expect(state.workItems.first { $0.id == highTask.id }?.assignedProviderID != claudeID)

        // Tier toggle always keeps at least 1 tier active.
        engine.toggleProviderTier(in: &state, providerID: claudeID, tier: .mid)
        engine.toggleProviderTier(in: &state, providerID: claudeID, tier: .high)
        let claude = state.providers.first { $0.id == claudeID }!
        #expect(claude.supportedTiers.count == 1)

        // Disable provider cleanly marks it unavailable.
        engine.setProviderEnabled(in: &state, providerID: claudeID, enabled: false)
        #expect(state.providers.first { $0.id == claudeID }?.isAvailableForScheduling(at: fixedNow) == false)
    }

    @Test("Budget cap splits heavy queues across multiple providers instead of overloading one")
    func budgetCapSpreadsWorkAcrossProviders() {
        var state = SeedData.makeStarterState(now: fixedNow)
        state.nightShift.maxSessionBudgetPercent = 15 // Only enough for 1 High task (12%) per provider

        let extraHigh = engine.addWorkItem(
            to: &state,
            title: "Second High-complexity task",
            tier: .high,
            queueForNightShift: true,
            priority: 1,
            now: fixedNow
        )!

        _ = engine.distributeNightShift(in: &state, now: fixedNow)

        let highItems = state.workItems.filter { $0.status == .queuedForNightShift && $0.tier == .high }
        let assignedProviders = Set(highItems.compactMap(\.assignedProviderID))
        #expect(highItems.contains { $0.id == extraHigh.id })
        #expect(assignedProviders.count >= 2)
    }

    @Test("Local CLI detector returns valid executable paths without throwing")
    func localEnvironmentDetectorSanity() {
        let detector = LocalEnvironmentDetector()
        // `git` or `sh` should always exist on macOS.
        #expect(detector.detectExecutable(named: "sh") != nil)
        #expect(detector.detectExecutable(named: "definitely-not-a-real-binary-xyz") == nil)
    }
}
