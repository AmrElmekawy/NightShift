import Foundation

/// Generates a realistic starter workspace so MixHub immediately visualizes subscriptions,
/// projects, tasks, pending ideas, and Night Shift distribution on first launch.
public enum SeedData {
    public static func makeStarterState(
        now: Date = Date(),
        detectedCLIs: [AIProviderKind: String] = [:]
    ) -> HubState {
        let claudeID = UUID()
        let codexID = UUID()
        let geminiID = UUID()
        let openCodeID = UUID()

        let providers: [AIProvider] = [
            AIProvider(
                id: claudeID,
                kind: .claude,
                displayName: "Claude",
                planLabel: "Max / Pro Weekly",
                supportedTiers: [.high, .mid],
                quota: QuotaSnapshot(
                    remainingPercent: 68,
                    resetAt: now.addingTimeInterval(9 * 3600), // 9 hours -> Expiring Soon!
                    sessionWindow: QuotaWindow(
                        remainingPercent: 72,
                        windowDurationMinutes: 300,
                        resetAt: now.addingTimeInterval(3.5 * 3600)
                    ),
                    isUnlimited: false,
                    source: .estimated,
                    updatedAt: now
                ),
                safetyReservePercent: 20,
                isEnabled: true,
                detectedCLIPath: detectedCLIs[.claude]
            ),
            AIProvider(
                id: codexID,
                kind: .codex,
                displayName: "ChatGPT / Codex",
                planLabel: "Plus / Pro Weekly",
                supportedTiers: [.high, .mid],
                quota: QuotaSnapshot(
                    remainingPercent: 74,
                    resetAt: now.addingTimeInterval(4 * 24 * 3600), // 4 days -> Save for later
                    sessionWindow: QuotaWindow(
                        remainingPercent: 65,
                        windowDurationMinutes: 300,
                        resetAt: now.addingTimeInterval(2.5 * 3600)
                    ),
                    isUnlimited: false,
                    source: .estimated,
                    updatedAt: now
                ),
                safetyReservePercent: 20,
                isEnabled: true,
                detectedCLIPath: detectedCLIs[.codex]
            ),
            AIProvider(
                id: geminiID,
                kind: .gemini,
                displayName: "Google / Gemini",
                planLabel: "Antigravity / AI Pro",
                supportedTiers: [.high, .mid, .low],
                quota: QuotaSnapshot(
                    remainingPercent: 52,
                    resetAt: now.addingTimeInterval(18 * 3600), // 18 hours -> Use Tonight
                    sessionWindow: QuotaWindow(
                        remainingPercent: 80,
                        windowDurationMinutes: 300,
                        resetAt: now.addingTimeInterval(4 * 3600)
                    ),
                    isUnlimited: false,
                    source: .estimated,
                    updatedAt: now
                ),
                safetyReservePercent: 15,
                isEnabled: true,
                detectedCLIPath: detectedCLIs[.gemini]
            ),
            AIProvider(
                id: openCodeID,
                kind: .opencode,
                displayName: "OpenCode Free",
                planLabel: "Free Community Models",
                supportedTiers: [.low, .mid],
                quota: QuotaSnapshot(
                    remainingPercent: 100,
                    resetAt: nil,
                    isUnlimited: true,
                    source: .estimated,
                    updatedAt: now
                ),
                safetyReservePercent: 0,
                isEnabled: true,
                detectedCLIPath: detectedCLIs[.opencode]
            )
        ]

        let mixHubProjectID = UUID()
        let kmmAppProjectID = UUID()
        let sideIdeaProjectID = UUID()

        let projects: [Project] = [
            Project(
                id: mixHubProjectID,
                name: "MixHub Desktop",
                summary: "Personal macOS AI mission control & Night Shift scheduler",
                localPath: nil,
                remoteURL: "https://github.com/AmroElmekawy/MixHub",
                source: .github,
                defaultTier: .high,
                preferredProviderID: nil,
                status: .active,
                lastTouchedAt: now
            ),
            Project(
                id: kmmAppProjectID,
                name: "Commerce KMM App",
                summary: "Shared Kotlin Multiplatform mobile storefront & checkout flow",
                localPath: nil,
                remoteURL: nil,
                source: .jira,
                defaultTier: .mid,
                preferredProviderID: nil,
                status: .active,
                lastTouchedAt: now.addingTimeInterval(-3 * 3600)
            ),
            Project(
                id: sideIdeaProjectID,
                name: "Micro-SaaS Experiments",
                summary: "Weekend product ideas, prototypes, and technical spikes",
                localPath: nil,
                remoteURL: nil,
                source: .trello,
                defaultTier: .low,
                preferredProviderID: nil,
                status: .active,
                lastTouchedAt: now.addingTimeInterval(-24 * 3600)
            )
        ]

        var items: [WorkItem] = [
            WorkItem(
                projectID: mixHubProjectID,
                title: "Build live Claude & Codex local log quota probe",
                details: "Read ~/.claude and ~/.codex local usage logs behind QuotaProbe protocol.",
                kind: .feature,
                source: .github,
                externalRef: "GH-12",
                tier: .high,
                status: .queuedForNightShift,
                priority: 1,
                createdAt: now.addingTimeInterval(-3600)
            ),
            WorkItem(
                projectID: kmmAppProjectID,
                title: "Fix cart currency rounding bug on Android & iOS",
                details: "Reproduce rounding mismatch in shared checkout calculator and add unit tests.",
                kind: .bug,
                source: .jira,
                externalRef: "SHOP-214",
                tier: .mid,
                status: .queuedForNightShift,
                priority: 2,
                createdAt: now.addingTimeInterval(-7200)
            ),
            WorkItem(
                projectID: mixHubProjectID,
                title: "Add unit tests & SwiftLint rules for MixHubCore",
                details: "Expand edge-case tests for cooldown recovery and reset windows.",
                kind: .task,
                source: .local,
                externalRef: nil,
                tier: .low,
                status: .queuedForNightShift,
                priority: 3,
                createdAt: now.addingTimeInterval(-5400)
            ),
            WorkItem(
                projectID: kmmAppProjectID,
                title: "Roadmap: Offline wishlist sync with SQLDelight",
                details: "Draft migration plan and conflict resolution strategy.",
                kind: .roadmap,
                source: .jira,
                externalRef: "SHOP-240",
                tier: .high,
                status: .backlog,
                priority: 2,
                createdAt: now.addingTimeInterval(-10_000)
            ),
            WorkItem(
                projectID: sideIdeaProjectID,
                title: "Idea: Voice memo to structured Jira & Trello cards",
                details: "Record a 30s thought while walking and auto-split into prioritized tasks.",
                kind: .idea,
                source: .trello,
                externalRef: "TRELLO-8",
                tier: .mid,
                status: .backlog,
                priority: 3,
                createdAt: now.addingTimeInterval(-20_000)
            )
        ]

        var plan = NightShiftPlan()
        let scheduler = QuotaScheduler()
        let decisions = scheduler.distribute(
            items: items,
            providers: providers,
            projects: projects,
            plan: plan,
            now: now
        )
        for index in items.indices {
            if let decision = decisions[items[index].id] {
                items[index].assignedProviderID = decision.providerID
                items[index].assignedModelID = decision.modelID
                items[index].assignedModelName = decision.modelName
                items[index].routingReason = decision.reason
            }
        }
        plan.lastDistributedAt = now

        return HubState(
            providers: providers,
            projects: projects,
            workItems: items,
            nightShift: plan
        )
    }
}
