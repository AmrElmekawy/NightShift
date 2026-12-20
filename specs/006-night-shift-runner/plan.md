# Implementation Plan: Live Night Shift Execution Runner

**Branch**: `006-night-shift-runner` | **Date**: 2026-12-20 | **Spec**: [spec.md](./spec.md)

## Summary

Add a pure-Swift, protocol-driven execution engine under `Sources/MixHubCore/Runner/` (`NightShiftRunRecord`, `GitWorktreeManager`, `NightShiftWorker`, `LocalCLINightShiftWorker`) and connect it to `HubStore`, `NightShiftView`, `MainContentView`, and `MenuBarPopoverView`. Keep all code edits isolated in dedicated git worktrees, enforce per-session time caps (`15 min` default for live tests) and `caffeinate -i`, show live **In Progress** + **Ready to Review** + **Queued** sections in the **Night Shift** tab, and feed verified completions and usage stops cleanly into Feature 005's Reports.

## Source Code Changes

```text
Sources/
├── MixHubCore/
│   ├── Models/
│   │   ├── NightShiftRunRecord.swift      # NEW: Run record, outcome, duration presets
│   │   └── HubState.swift                 # UPDATED: backward-compatible `runRecords: [UUID: NightShiftRunRecord]`
│   └── Runner/
│       ├── GitWorktreeManager.swift       # NEW: Safe isolated git worktree create/inspect/merge/remove
│       └── NightShiftWorker.swift         # NEW: NightShiftWorker protocol + LocalCLINightShiftWorker (Claude & Codex)
└── MixHubApp/
    ├── State/
    │   ├── NightShiftCoordinator.swift    # NEW: @Observable @MainActor session runner, timer, caffeinate, failover loop
    │   └── HubStore.swift                 # UPDATED: nightShiftRunner coordinator + approve/merge/discard run actions
    └── Views/
        ├── NightShiftView.swift           # UPDATED: Force-Start bar (15m/30m/1h), In Progress, Ready to Review, Queued Next
        ├── MainContentView.swift          # UPDATED: Live running indicator on Night Shift sidebar row
        └── MenuBarPopoverView.swift       # UPDATED: Live Night Shift status + Quick Start/Stop button
Tests/
└── MixHubCoreTests/
    └── NightShiftRunnerTests.swift        # NEW: Worktree lifecycle, CLI args, prompt builder, worker & state persistence tests
```
