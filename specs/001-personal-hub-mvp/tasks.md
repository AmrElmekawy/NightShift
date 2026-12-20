---
description: "Task list for 001-personal-hub-mvp implementation"
---

# Tasks: Personal AI Mission Control MVP

**Input**: Design documents from `/specs/001-personal-hub-mvp/`

**Prerequisites**: `plan.md`, `spec.md`, `.specify/memory/constitution.md`

## Phase 1: Setup (Shared Infrastructure)

- [x] T001 Create `Package.swift` defining `MixHubCore` library, `MixHubApp` executable, and `MixHubCoreTests` test target (macOS 14+, Swift 6)
- [x] T002 Create `README.md` with quickstart, architecture overview, and Spec Kit multi-agent handoff instructions

---

## Phase 2: Foundational (`MixHubCore` Domain, Protocols & Storage)

- [x] T003 [P] Create `ModelTier` and `TaskSourceKind` enums in `Sources/MixHubCore/Models/ModelTier.swift`
- [x] T004 [P] Create `QuotaSnapshot` with `WasteUrgency` and reserve calculations in `Sources/MixHubCore/Models/QuotaSnapshot.swift`
- [x] T005 [P] Create `AIProvider` model in `Sources/MixHubCore/Models/AIProvider.swift`
- [x] T006 [P] Create `Project` model in `Sources/MixHubCore/Models/Project.swift`
- [x] T007 [P] Create `WorkItem` model in `Sources/MixHubCore/Models/WorkItem.swift`
- [x] T008 [P] Create `NightShiftPlan` and `HubState` aggregate in `Sources/MixHubCore/Models/HubState.swift`
- [x] T009 [P] Define `QuotaProbe`, `TaskSourceConnector`, and `StateRepository` protocols in `Sources/MixHubCore/Protocols/`
- [x] T010 Implement `JSONStateRepository` with atomic file writes and fallback recovery in `Sources/MixHubCore/Services/JSONStateRepository.swift`
- [x] T011 Implement `LocalEnvironmentDetector` to detect installed local AI CLIs (`claude`, `codex`, `gemini`, `opencode`) in `Sources/MixHubCore/Services/LocalEnvironmentDetector.swift`
- [x] T012 Create realistic `SeedData` factory in `Sources/MixHubCore/Services/SeedData.swift`

**Checkpoint**: `MixHubCore` domain layer and storage compile cleanly.

---

## Phase 3: User Story 1 & 3 Core Logic (`QuotaScheduler` & Unit Tests)

- [x] T013 Implement deterministic `QuotaScheduler` (tier matching, waste-urgency expiry sorting, safety reserve enforcement, cooldown failover, per-project preferred provider hint) in `Sources/MixHubCore/Services/QuotaScheduler.swift`
- [x] T014 [P] Write unit tests for `QuotaSnapshot` urgency math and `QuotaScheduler` routing/failover in `Tests/MixHubCoreTests/QuotaSchedulerTests.swift`
- [x] T015 [P] Write unit tests for `JSONStateRepository` persistence and recovery in `Tests/MixHubCoreTests/JSONStateRepositoryTests.swift`

**Checkpoint**: `swift test` passes 100% of core logic tests.

---

## Phase 4: User Story 1, 2, 3 & 4 Native macOS App (`MixHubApp`)

- [x] T016 Implement `@Observable @MainActor HubStore` bridging `MixHubCore` and SwiftUI in `Sources/MixHubApp/State/HubStore.swift`
- [x] T017 [P] Create reusable visual components (`TierBadge`, `UrgencyPill`, `SourceBadge`, `QuotaGaugeBar`) in `Sources/MixHubApp/Components/BadgesAndGauges.swift`
- [x] T018 [P] Implement `DashboardOverviewView` (fuel gauges, expiring alert, tonight's queue summary, recent projects, quick idea capture) in `Sources/MixHubApp/Views/DashboardOverviewView.swift`
- [x] T019 [P] Implement `ProjectsView` (list, add/edit sheet with local folder picker, per-project default model tier & preferred provider) in `Sources/MixHubApp/Views/ProjectsView.swift`
- [x] T020 [P] Implement `TasksAndIdeasView` (filtering by kind/source/tier, quick add, queue toggle for Night Shift) in `Sources/MixHubApp/Views/TasksAndIdeasView.swift`
- [x] T021 [P] Implement `NightShiftView` (before-sleep queue prioritization, budget & auto-failover controls, Auto-Distribute Models with rationale badges) in `Sources/MixHubApp/Views/NightShiftView.swift`
- [x] T022 [P] Implement `SubscriptionsView` (provider cards, CLI detection badges, interactive remaining % & safety reserve sliders, tier toggles, simulate cooldown) in `Sources/MixHubApp/Views/SubscriptionsView.swift`
- [x] T023 [P] Implement `IntegrationsView` (pluggable connector roadmap cards for GitHub, Jira, Trello, Linear, Live Quota Probes) in `Sources/MixHubApp/Views/IntegrationsView.swift`
- [x] T024 Implement `MainContentView` (`NavigationSplitView` shell) and `MenuBarPopoverView` in `Sources/MixHubApp/Views/`
- [x] T025 Wire `MixHubApp.swift` entry point with `AppDelegate` foreground activation, main `WindowGroup`, and `MenuBarExtra`

---

## Phase 5: Verification & Handoff

- [x] T026 Run `swift build` and `swift test` and fix any warnings or failures
- [x] T027 Smoke-test launching `MixHubApp` on macOS and confirm clean startup
- [x] T028 Update `tasks.md` checkboxes, commit clean history, and push to private GitHub repository

---

## Next Features (Roadmap — Create via `/speckit-specify`)

- `002-live-quota-probes`: Real macOS Quota Probes (Claude Code local JSONL + OAuth probe, Codex CLI logs, Gemini/Antigravity, OpenCode).
- `003-board-connectors`: Live GitHub Issues, Trello, Jira, and Linear sync implementing `TaskSourceConnector`.
- `004-night-shift-runner`: Isolated git worktree execution engine, `caffeinate` sleep guard, cross-model review pipeline, and Morning Briefing diff triage.
