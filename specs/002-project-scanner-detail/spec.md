# Feature Specification: Project Scanner & Project Detail Workspace

**Feature Branch**: `002-project-scanner-detail`

**Created**: 2026-12-20

**Status**: Approved

**Input**: User description: "When a user adds a project (e.g. mgles al nour), automatically run a project check that generates a suggested tasks report (bugs, TODOs, roadmap items, missing tests, hygiene issues). When a user selects a project, display its Project Detail view with the suggested tasks report and existing project tasks, letting the user check/mark which tasks to add to Night Shift."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Automatic Local Project Scan & Suggested Tasks Report (Priority: P1)

As a developer adding an existing local project to MixHub, I want MixHub to automatically inspect the project folder and produce a structured **Suggested Tasks Report** (detected stack, git state, bugs/`FIXME`/`TODO` markers, unchecked roadmap/spec items, missing tests, oversized files) without burning any AI tokens, so I immediately see what needs work next.

**Why this priority**: Solves the cold-start gap when adding a real repository — MixHub proactively recommends concrete next steps rather than showing an empty task list.

**Independent Test**: Run `LocalProjectScanner.scan(project:)` on a fixture directory containing `FIXME`/`BUG`/`TODO` comments, an unchecked `ROADMAP.md` task, a large source file, and no test directory; verify the resulting `ProjectScanReport` detects the stack and produces categorized `SuggestedTask` entries with accurate file references and recommended model tiers.

**Acceptance Scenarios**:

1. **Given** a user adds a new project with a valid local folder path, **When** the project is created, **Then** MixHub automatically runs a background local scan and attaches a `ProjectScanReport` to that project.
2. **Given** an existing project (with or without a prior scan), **When** the user clicks **Scan Project**, **Then** MixHub re-scans the folder, updates the report timestamp, preserves already-accepted tasks without duplicating them, and displays fresh recommendations.
3. **Given** a project without a local folder path attached, **When** the user views it, **Then** MixHub prompts to attach a local folder and triggers a scan immediately once chosen.

---

### User Story 2 - Project Detail View & Multi-Select Night Shift Queuing (Priority: P1)

As a developer reviewing a specific project, I want to click that project to open a dedicated **Project Detail** workspace where I can see both its **Suggested Tasks Report** and its **Existing Tasks**, check/mark specific items, and send my chosen tasks to tonight's Night Shift queue in one click.

**Why this priority**: Lets the user manage work project-by-project and quickly curate tonight's Night Shift queue directly from real repository findings.

**Independent Test**: Select a project in `ProjectsView`, check two suggested tasks from its scan report, click **Add Selected to Night Shift**, verify both become `WorkItem` records linked to that project with status `.queuedForNightShift` and receive automatic provider routing, and toggle existing project tasks in/out of Night Shift via their checkboxes.

**Acceptance Scenarios**:

1. **Given** a selected project with a `ProjectScanReport`, **When** the user checks one or more `SuggestedTask` rows and clicks **Add to Night Shift**, **Then** those suggestions convert into queued `WorkItem`s under that project, trigger `QuotaScheduler` auto-distribution, and are marked as accepted in the report.
2. **Given** a selected project with existing `WorkItem`s, **When** the user clicks the Night Shift checkbox next to any task, **Then** that task immediately toggles between `.queuedForNightShift` and `.backlog` and updates the Night Shift badge count.
3. **Given** an existing MixHub v0.1 `state.json` on disk (without `scanReports`), **When** the updated app launches, **Then** `HubState` decodes cleanly with zero data loss for existing projects (e.g. `mgles al nour`).

---

### User Story 3 - Pluggable Project Analyzer Protocol (Priority: P2)

As the developer evolving MixHub, I want scanning abstracted behind a `ProjectAnalyzer` (`Sendable`) protocol so a future AI-powered deep code reviewer can plug in alongside the zero-cost `LocalProjectScanner`.

**Why this priority**: Upholds Constitution Principle II (Protocol-Driven Extensibility).

**Independent Test**: Verify `LocalProjectScanner` conforms to `ProjectAnalyzer` in `MixHubCore` with zero UI imports.

### Edge Cases

- What happens if a project folder is very large (e.g. `node_modules`, `.build`, `Pods`, `.gradle`, `DerivedData`)? The scanner MUST skip heavy generated/vendor directories and cap scanned files/file sizes to stay fast (<500ms typical).
- What happens if a project folder contains binary files or non-UTF8 files? The scanner MUST safely skip unreadable/binary files without failing the scan.
- What happens if a user clicks **Scan Project** twice on the same project? Suggestions whose title/fingerprint already match an existing project `WorkItem` MUST be skipped or marked already-tracked so duplicate tasks are avoided.
- What happens if the user's `localPath` no longer exists on disk? The scan MUST return a graceful report explaining the folder could not be accessed rather than crashing.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST define `ProjectScanReport`, `SuggestedTask`, `SuggestedTaskCategory`, and `ProjectAnalyzer` protocol in `MixHubCore`.
- **FR-002**: `LocalProjectScanner` MUST detect tech stacks (`Swift`, `Android / KMM`, `Flutter`, `Node / Web`, `Python`, `Rust`), test presence, file count, and git branch/uncommitted count (when `.git` exists).
- **FR-003**: `LocalProjectScanner` MUST extract categorized `SuggestedTask` recommendations from:
  - `FIXME`, `BUG`, `HACK` comments (bugs)
  - `TODO` comments (tasks)
  - Unchecked Markdown checklists (`- [ ] ...`) in `ROADMAP.md`, `TODO.md`, `BUGS.md`, `README.md`, and `specs/**/tasks.md`
  - Missing test suite / missing README or `AGENTS.md`
  - Oversized source files (>500 lines)
  - Uncommitted git changes warning
- **FR-004**: `HubState` MUST persist `scanReports: [UUID: ProjectScanReport]` with full backward compatibility when loading v0.1 `state.json` files lacking `scanReports`.
- **FR-005**: Adding a project with a `localPath` (or attaching a folder to an existing project) MUST automatically run a scan and show the resulting report.
- **FR-006**: `ProjectsView` MUST allow selecting any project to open its **Project Detail** view displaying:
  - Project metadata, folder attach/change button, tier & preferred subscription selectors, and **Scan Project** button
  - **Suggested Tasks Report** with multi-select checkboxes, **Select All**, **Add to Backlog**, **Add to Night Shift**, and dismiss actions
  - **Project Tasks List** with quick inline task creation and per-task Night Shift checkboxes

### Key Entities

- **ProjectScanReport**: Summary of a project scan (`projectID`, `scannedAt`, `detectedStacks`, `filesScanned`, `hasTests`, `gitBranch`, `uncommittedChangesCount`, `errorMessage`, `suggestions: [SuggestedTask]`).
- **SuggestedTask**: A candidate task discovered by a scanner (`id`, `title`, `details`, `category`, `kind`, `recommendedTier`, `fileReference`, `isAccepted`, `isDismissed`).

## Success Criteria *(mandatory)*

- **SC-001**: `LocalProjectScanner` scans a typical repository (hundreds of files) in under 500ms while skipping vendor/build folders.
- **SC-002**: 100% of scanner detection rules, suggestion acceptance into Night Shift, and v0.1 `state.json` backward-compatible decoding are verified by unit tests in `MixHubCoreTests`.
- **SC-003**: Clicking any project in MixHub opens its detail view where the user can scan, review recommendations, check tasks, and send them to Night Shift in <10 seconds.

## Assumptions

- Local static scanning in Feature 002 uses zero AI tokens and runs read-only on local files. Deep AI-powered code analysis will implement the same `ProjectAnalyzer` protocol in a future feature.
