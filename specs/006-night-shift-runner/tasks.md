---
description: "Task list for 006-night-shift-runner implementation"
---

# Tasks: Live Night Shift Execution Runner

## Phase 1: Core Runner Models & Worktree Safety (`MixHubCore`)

- [x] T001 Create `NightShiftRunRecord`, `NightShiftRunOutcome`, and `NightShiftDuration` in `Sources/MixHubCore/Models/NightShiftRunRecord.swift`
- [x] T002 Add backward-compatible `runRecords: [UUID: NightShiftRunRecord]` to `Sources/MixHubCore/Models/HubState.swift`
- [x] T003 Implement `GitWorktreeManager` in `Sources/MixHubCore/Runner/GitWorktreeManager.swift` (create isolated worktree + branch, inspect commits & diff stat, safe merge, remove worktree)
- [x] T004 Implement `NightShiftWorker` protocol, structured prompt builder, and `LocalCLINightShiftWorker` (Codex & Claude Code headless workers with `--model`, timeout, reliable kill, failure classification) in `Sources/MixHubCore/Runner/NightShiftWorker.swift`

## Phase 2: Session Coordinator & UI (`MixHubApp`)

- [x] T005 Implement `@Observable @MainActor NightShiftCoordinator` in `Sources/MixHubApp/State/NightShiftCoordinator.swift` (timed force-run loop, `caffeinate -i`, live elapsed & log updates, cooldown failover, Reports integration)
- [x] T006 Wire `NightShiftCoordinator` and Approve / Merge / Discard worktree actions into `Sources/MixHubApp/State/HubStore.swift`
- [x] T007 Upgrade `Sources/MixHubApp/Views/NightShiftView.swift` with Force-Start controls (`15 min` / `30 min` / `1 hr` / `Until Done`), live **In Progress** section, **Ready to Review** cards, and **Queued Next** list
- [x] T008 Add live running indicators to `MainContentView.swift` and `MenuBarPopoverView.swift`

## Phase 3: Tests & Real Live Full-Cycle Verification

- [x] T009 Write unit tests in `Tests/MixHubCoreTests/NightShiftRunnerTests.swift` covering worktree lifecycle, merge/cleanup, CLI argument construction, failure classification, and backward-compatible state decoding
- [x] T010 Run `swift build` and `swift test` (100% green, zero warnings)
- [x] T011 Execute a real end-to-end live test on `/Users/amr_elmekawy/AndroidStudioProjects/MixHubSandbox` (scan ~20 tasks → execute real queued tasks in isolated git worktrees via local CLI → verify passing `swift test` on branches → verify Reports integration)
- [x] T012 Update `tasks.md`, commit, and push Feature 006 to `AmrElmekawy/NightShift`
