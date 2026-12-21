# Feature Specification: Dual 5-Hour & Weekly Quota Windows + Live Codex Quota Probe

**Feature Branch**: `007-dual-quota-windows-live-probe`

**Created**: 2026-12-20

**Status**: Approved

**Input**: User description: "Show the 5-hour session limit alongside the weekly limit (for Codex, Claude, Google), because finishing a 5-hour Codex limit blocks work immediately even when weekly quota remains. Auto-read real live Codex 5-hour and weekly limits via official `codex app-server`."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Dual 5-Hour + Weekly Quota Visibility (Priority: P1)

As a developer tracking Claude, ChatGPT/Codex, and Google/Gemini quotas, I want to see **both** the short-term **5-hour limit** (remaining % + reset countdown) and the **Weekly limit** (remaining % + safety reserve + reset countdown) in Overview, AI Subscriptions, and the macOS Menu Bar popover.

**Independent Test**: Open Overview, AI Subscriptions, and Menu Bar popover; verify paid providers display both a 5-Hour window bar and a Weekly window bar with accurate countdowns (`2h 25m`, `6d`).

---

### User Story 2 - Live Codex 5-Hour & Weekly Quota Probe (Priority: P1)

As a Codex CLI user, I want MixHub to automatically read my real 5-hour (`primary`) and 7-day (`secondary`) rate limits via the official `codex app-server` `account/rateLimits/read` RPC (zero tokens burned, zero credential files read) on launch and when I click **Refresh Live Quotas**.

**Independent Test**: Run `CodexQuotaProbe.fetchQuota()` on a Mac with `codex` signed in (and unit-test JSON parsing with fixture payloads); verify both `sessionWindow` (5h) and weekly `remainingPercent`/`resetAt` populate with `source == .liveProbe`.

---

### User Story 3 - Automatic 5-Hour Exhaustion Blocking & Failover (Priority: P1)

As a Night Shift user, when a provider's 5-hour limit reaches `0% left` (and its reset time is still in the future), MixHub MUST display **`5h Limit Reached`**, exclude that provider from scheduling, and automatically fail over queued tasks to another eligible subscription until the 5-hour window resets.

**Independent Test**: Set Codex's 5-hour window to `0%` remaining with reset 2 hours in the future and weekly to `84%`; verify `AIProvider.isAvailableForScheduling()` is `false`, `wasteUrgency()` is `.sessionLimited`, and `QuotaScheduler` routes tasks to Claude/Gemini instead.

## Requirements *(mandatory)*

- **FR-001**: Define `QuotaWindow` (`remainingPercent`, `windowDurationMinutes`, `resetAt`, `isExhausted(at:)`) and add optional `sessionWindow: QuotaWindow?` to `QuotaSnapshot` with 100% backward-compatible `Decodable`.
- **FR-002**: Add `WasteUrgency.sessionLimited` ("5h Limit Reached", priority `0`) returned whenever `sessionWindow?.isExhausted(at: now) == true`.
- **FR-003**: `AIProvider.isAvailableForScheduling(at:)` MUST return `false` while `quota.isSessionExhausted(at: now)` is `true` (and automatically become available again once `resetAt <= now`).
- **FR-004**: Implement `CodexQuotaProbe: QuotaProbe` in `MixHubCore/Services/CodexQuotaProbe.swift` calling `codex app-server` `account/rateLimits/read` with a clean timeout and process cleanup.
- **FR-005**: Display both **5-Hour** and **Weekly** gauges in `DashboardOverviewView`, `SubscriptionsView` (with interactive 5-hour slider + **Refresh Live Quotas** button), and `MenuBarPopoverView`.
