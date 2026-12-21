---
description: "Task list for 007-dual-quota-windows-live-probe implementation"
---

# Tasks: Dual 5-Hour & Weekly Quota Windows + Live Codex Probe

- [x] T001 Add `QuotaWindow`, `sessionWindow`, and `WasteUrgency.sessionLimited` to `Sources/MixHubCore/Models/QuotaSnapshot.swift` with backward-compatible decoding
- [x] T002 Update `AIProvider.isAvailableForScheduling(at:)` in `Sources/MixHubCore/Models/AIProvider.swift` to respect 5-hour exhaustion
- [x] T003 Implement `CodexQuotaProbe` conforming to `QuotaProbe` in `Sources/MixHubCore/Services/CodexQuotaProbe.swift`
- [x] T004 Update `HubWorkspaceEngine.swift` and `SeedData.swift` for dual-window updates and starter 5-hour windows
- [x] T005 Update `BadgesAndGauges.swift`, `HubStore.swift`, `DashboardOverviewView.swift`, `SubscriptionsView.swift`, and `MenuBarPopoverView.swift` to show 5-hour + Weekly bars and live quota refresh
- [x] T006 Write unit tests in `Tests/MixHubCoreTests/DualQuotaProbeTests.swift`, run `swift build && swift test`, live-verify `CodexQuotaProbe`, and push to GitHub
