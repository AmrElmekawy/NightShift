# Implementation Plan: Project Scanner & Project Detail Workspace

**Branch**: `002-project-scanner-detail` | **Date**: 2026-12-20 | **Spec**: [spec.md](./spec.md)

## Summary

Add a read-only, zero-token `LocalProjectScanner` (conforming to a pluggable `ProjectAnalyzer` protocol) inside `MixHubCore` that inspects local project folders for tech stacks, git status, bugs (`FIXME`/`BUG`/`HACK`), `TODO`s, unchecked roadmap/spec items, missing tests, and large files. Persist `scanReports` backward-compatibly inside `HubState`, and upgrade `ProjectsView` into a master-detail workspace where clicking any project opens its **Project Detail View** featuring the **Suggested Tasks Report** (with multi-select checkboxes to add to Backlog or Night Shift) and the **Project Tasks List** (with per-task Night Shift checkboxes and inline quick-add).

## Technical Context

**Language/Version**: Swift 6.0+ (macOS 14.0+, SwiftPM)

**Primary Dependencies**: Foundation, SwiftUI, AppKit, Observation (zero third-party dependencies).

**Storage**: Atomic local JSON (`state.json`) with custom `Decodable` fallback so existing v0.1 files decode seamlessly with `scanReports = [:]`.

**Testing**: Swift Testing (`MixHubCoreTests`) with temporary fixture project directories.

## Constitution Check

- **I. Core-First Modular Architecture**: PASS — `ProjectScanReport`, `SuggestedTask`, `ProjectAnalyzer`, `LocalProjectScanner`, and suggestion acceptance logic all live in `MixHubCore`.
- **II. Protocol-Driven Extensibility**: PASS — `ProjectAnalyzer` protocol allows future AI-powered analyzers without UI changes.
- **III. Local-First Privacy & Safe Autonomy**: PASS — Strictly read-only local disk inspection; skips ignored/vendor folders; zero external calls.
- **IV. Spec-Driven Development**: PASS — Spec 002 `spec.md`, `plan.md`, and `tasks.md` authored first.
- **V. Testable Domain Logic**: PASS — Deterministic unit tests verify every detection rule, duplicate prevention, suggestion acceptance, and v0.1 JSON migration.

## Source Code Changes

```text
Sources/
├── MixHubCore/
│   ├── Models/
│   │   ├── ProjectScanReport.swift      # NEW: ProjectScanReport, SuggestedTask, SuggestedTaskCategory
│   │   └── HubState.swift               # UPDATED: add backward-compatible `scanReports`
│   ├── Protocols/
│   │   └── ProjectAnalyzer.swift        # NEW: Sendable ProjectAnalyzer protocol
│   └── Services/
│       ├── LocalProjectScanner.swift    # NEW: Fast read-only repo analyzer
│       └── HubWorkspaceEngine.swift     # UPDATED: storeScanReport, acceptSuggestions, dismissSuggestion, updateProjectLocalPath
└── MixHubApp/
    ├── State/
    │   └── HubStore.swift               # UPDATED: async scanProject, auto-scan on add/attach folder, accept/dismiss suggestions
    └── Views/
        ├── ProjectsView.swift           # UPDATED: Master-detail layout (project list + ProjectDetailView)
        └── ProjectDetailView.swift      # NEW: Project header, Suggested Tasks Report (checkboxes), Project Tasks (Night Shift checkboxes)
Tests/
└── MixHubCoreTests/
    └── ProjectScannerTests.swift        # NEW: Scanner fixtures, acceptance into Night Shift, backward-compat decoding tests
```

## Complexity Tracking

No constitution violations.
