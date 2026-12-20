---
description: "Task list for 002-project-scanner-detail implementation"
---

# Tasks: Project Scanner & Project Detail Workspace

**Input**: Design documents from `/specs/002-project-scanner-detail/`

## Phase 1: Core Models & Protocol (`MixHubCore`)

- [x] T001 Create `ProjectScanReport`, `SuggestedTask`, and `SuggestedTaskCategory` in `Sources/MixHubCore/Models/ProjectScanReport.swift`
- [x] T002 Create `ProjectAnalyzer` protocol in `Sources/MixHubCore/Protocols/ProjectAnalyzer.swift`
- [x] T003 Update `HubState` in `Sources/MixHubCore/Models/HubState.swift` to persist `scanReports: [UUID: ProjectScanReport]` with backward-compatible decoding for v0.1 JSON files

## Phase 2: Scanner & Workspace Engine (`MixHubCore`)

- [x] T004 Implement `LocalProjectScanner` in `Sources/MixHubCore/Services/LocalProjectScanner.swift` (stack detection, git status, `FIXME`/`BUG`/`HACK`/`TODO`, markdown `- [ ]` roadmaps/specs, missing tests/README, oversized source files, vendor dir exclusions)
- [x] T005 Extend `HubWorkspaceEngine` in `Sources/MixHubCore/Services/HubWorkspaceEngine.swift` with `updateProjectLocalPath`, `storeScanReport` (deduplicating against existing project items), `acceptSuggestions` (backlog or Night Shift), and `dismissSuggestion`

## Phase 3: Native macOS Master-Detail UI (`MixHubApp`)

- [x] T006 Update `HubStore` in `Sources/MixHubApp/State/HubStore.swift` to support async `scanProject`, `scanningProjectIDs`, automatic scan on project add/folder attach, and accepting/dismissing suggestions
- [x] T007 Build `ProjectDetailView` in `Sources/MixHubApp/Views/ProjectDetailView.swift` with project header, folder picker, **Scan Project** button, **Suggested Tasks Report** with multi-select checkboxes, and **Project Tasks List** with per-task Night Shift checkboxes + quick add
- [x] T008 Upgrade `ProjectsView` in `Sources/MixHubApp/Views/ProjectsView.swift` to master-detail selection (clicking any project opens `ProjectDetailView`)

## Phase 4: Tests & Verification

- [x] T009 Write comprehensive tests in `Tests/MixHubCoreTests/ProjectScannerTests.swift` covering stack detection, bug/TODO/roadmap extraction, large file & missing test heuristics, duplicate suppression, suggestion acceptance to Night Shift, and v0.1 JSON backward compatibility
- [x] T010 Run `swift build`, `swift test`, smoke-test `MixHubApp`, check off tasks, and push to GitHub
