# Feature Specification: Personal AI Mission Control MVP

**Feature Branch**: `001-personal-hub-mvp`

**Created**: 2026-12-20

**Status**: Approved

**Input**: User description: "Personal MixHub macOS desktop app + menu bar MVP: organize recent projects, pending ideas, pending tasks (Local/GitHub/Jira/Trello), view AI subscriptions (Claude, ChatGPT/Codex, Google/Gemini, OpenCode free models) with quota/reset urgency, assign High/Mid/Low model tiers per project and task, and plan/distribute Night Shift queues before sleep."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Unified Dashboard & AI Subscription Overview (Priority: P1)

As a developer paying for multiple AI subscriptions (Claude, ChatGPT/Codex, Google/Gemini) plus free models (OpenCode), I want to open a native macOS app (and glance at a menu bar popover) to see all my AI subscriptions, their remaining quota, reset countdowns, waste urgency, and safety reserves in one place alongside my recent projects and tonight's queue.

**Why this priority**: Visualizing expiring AI capacity next to pending work is the core aha-moment of MixHub and lets us evaluate what is missing before wiring complex remote integrations.

**Independent Test**: Launch MixHubApp, inspect the Overview dashboard and Menu Bar Extra popover, adjust a provider's remaining quota or safety reserve slider, and verify the urgency badge and menu bar summary update immediately and persist across relaunch.

**Acceptance Scenarios**:

1. **Given** MixHub launches for the first time, **When** the Overview screen opens, **Then** the user sees seeded AI subscriptions (Claude, ChatGPT/Codex, Google/Gemini, OpenCode Free) with live local CLI detection status, remaining quota bars, reset countdowns, and Waste Urgency pills.
2. **Given** a provider has remaining quota below or equal to its Safety Reserve, **When** the user views the provider card or runs scheduling, **Then** that provider is marked as protected/reserved and will not be assigned new Night Shift work.
3. **Given** the app is running, **When** the user clicks the MixHub menu bar icon, **Then** a compact popover displays all enabled providers' remaining percentages, reset times, queued Night Shift count, and a button to open the main dashboard window.

---

### User Story 2 - Projects, Task Board & Pending Ideas Management (Priority: P1)

As a developer juggling multiple repositories, boards (GitHub, Jira, Trello), and half-baked ideas, I want one workspace to add projects (optionally linked to a local folder), set each project's default AI tier (`High`, `Mid`, `Low`), capture pending tasks/features/bugs/ideas, and flag items for tonight's Night Shift queue.

**Why this priority**: Without a structured local inbox of projects, tasks, and ideas tagged by complexity tier, there is nothing to schedule or visualize.

**Independent Test**: Add a new project with a chosen default model tier, add a new task and a pending idea, filter by kind/source, toggle an item into the Night Shift queue, relaunch the app, and confirm all changes persist cleanly.

**Acceptance Scenarios**:

1. **Given** the Projects view, **When** the user adds a project and selects `High`, `Mid`, or `Low` as its default tier, **Then** the project appears in Recent Projects and newly created tasks under that project inherit its default tier.
2. **Given** the Task Board & Ideas view, **When** the user captures a quick idea or adds a task tagged with a source (`Local`, `GitHub`, `Jira`, `Trello`) and complexity tier, **Then** it appears immediately and can be filtered by source or kind and queued for Night Shift in one click.

---

### User Story 3 - Night Shift Planner & Automatic Model Distribution (Priority: P2)

As a developer getting ready to sleep, I want to review my prioritized Night Shift queue, configure my overnight budget cap and auto-failover preference, and click **Auto-Distribute Models** so MixHub automatically assigns each task to the best available AI subscription based on complexity tier (`High`/`Mid`/`Low`), expiring-soon waste urgency, and safety reserves.

**Why this priority**: Demonstrates the intelligent multi-subscription routing and expiry-first scheduling engine that differentiates MixHub from a plain to-do list.

**Independent Test**: Queue 3+ tasks with mixed tiers (`High`, `Mid`, `Low`), set one `High`-capable provider to expire sooner than another, click Auto-Distribute Models, and verify `High` tasks prefer the soonest-expiring `High`-capable provider above reserve, `Low` tasks utilize free/low-tier models, and failover triggers when a provider is cooled down or at reserve.

**Acceptance Scenarios**:

1. **Given** queued Night Shift tasks with `High`, `Mid`, and `Low` tiers, **When** the user runs Auto-Distribute Models, **Then** each task receives an assigned provider (or explicit unassigned reason if all eligible providers are below reserve/cooled down) plus a short routing rationale.
2. **Given** a provider is disabled, in cooldown, or at/below its safety reserve, **When** Auto-Distribute Models runs with Auto-Failover enabled, **Then** tasks automatically route to the next eligible provider supporting that tier.

---

### User Story 4 - Pluggable Architecture for Future Integrations & Probes (Priority: P3)

As the developer building MixHub iteratively across multiple AI coding sessions, I want clean Swift protocols for `QuotaProbe`, `TaskSourceConnector`, and `StateRepository`, plus a visible Integrations screen showing planned connectors (GitHub, Jira, Trello, Linear), so future Spec Kit features (`002-...`, `003-...`) can plug in live APIs and git worktree runners without refactoring the core.

**Why this priority**: Keeps v0.1 ultra-lean while guaranteeing scalability for real API sync, live macOS quota probes, and overnight execution runners.

**Independent Test**: Inspect `MixHubCore/Protocols/` and `IntegrationsView`, and run `swift test` to confirm protocol-backed repositories and schedulers compile and pass independently of SwiftUI.

**Acceptance Scenarios**:

1. **Given** the `MixHubCore` target, **When** `swift test` runs, **Then** all domain, quota urgency, scheduling, failover, and JSON persistence tests pass with zero UI framework imports.

### Edge Cases

- What happens when all providers supporting `High` tier are disabled, cooled down, or at their safety reserve? The scheduler MUST leave the task unassigned with a clear explanation (e.g., `"No eligible provider above safety reserve for High tier"`) rather than silently violating the user's safety reserve.
- What happens when a provider has unlimited quota (e.g., OpenCode Free)? Its waste urgency MUST be `.unlimited` so expiring paid quotas are prioritized first for eligible tiers while free models absorb `Low` tier or overflow work.
- What happens when the local JSON state file is missing or corrupted on launch? `JSONStateRepository` MUST fall back gracefully to seeded starter state without crashing the app.
- What happens when the user attaches a local git folder that is later moved or deleted? The project card MUST display the path gracefully without throwing an unhandled error.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST provide a native macOS desktop application (`NavigationSplitView`) and a synchronized `MenuBarExtra` popover.
- **FR-002**: System MUST represent AI subscriptions (`Claude`, `ChatGPT / Codex`, `Google / Gemini`, `OpenCode Free`) with supported `ModelTier`s (`High`, `Mid`, `Low`), remaining quota percentage, reset timestamp, safety reserve percentage, enabled flag, cooldown state, and local CLI installation detection.
- **FR-003**: System MUST compute a deterministic `WasteUrgency` level for each provider based on remaining quota above reserve and time remaining until reset.
- **FR-004**: System MUST allow users to create, edit, and delete `Project` records (including optional local folder selection via macOS file picker) and set a default `ModelTier` and optional preferred provider per project.
- **FR-005**: System MUST allow users to create, edit, filter, prioritize, and delete `WorkItem` records covering tasks, features, bugs, roadmap items, and pending ideas, tagged by origin (`Local`, `GitHub`, `Jira`, `Trello`).
- **FR-006**: System MUST provide a Night Shift Planner where users queue/reorder work items, adjust safety reserves or overnight budget settings, and trigger deterministic `QuotaScheduler` auto-distribution across subscriptions.
- **FR-007**: System MUST persist all user state atomically to local JSON storage (`~/Library/Application Support/MixHub/state.json`) and offer a one-click reset to sample data for experimentation.
- **FR-008**: System MUST expose `Sendable` protocols (`QuotaProbe`, `TaskSourceConnector`, `StateRepository`) in `MixHubCore` for future live probes and remote board connectors.

### Key Entities

- **AIProvider**: Represents a configured AI subscription or free model runner (kind, name, supported tiers, quota snapshot, safety reserve %, cooldown, local CLI status).
- **QuotaSnapshot**: Represents point-in-time quota telemetry (remaining %, reset timestamp, telemetry source, optional cooldown timestamp) and computed waste urgency.
- **Project**: Represents a software repository or initiative (name, local path, remote URL, source kind, default model tier, preferred provider, status, notes).
- **WorkItem**: Represents an actionable item or pending idea (title, details, kind, source, external reference, model tier, status, project reference, assigned provider, routing reason).
- **NightShiftPlan**: Represents overnight orchestration preferences (start hour/minute, max quota burn %, auto-failover toggle, ordered queue of work item IDs).
- **HubState**: Root codable aggregate persisted by `StateRepository`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `swift build` and `swift test` succeed cleanly with zero warnings or errors on macOS 14+ (Swift 6).
- **SC-002**: Launching `swift run MixHubApp` opens a responsive native macOS dashboard window and displays a live macOS Menu Bar icon within 2 seconds.
- **SC-003**: A user can visualize all 4 AI subscriptions, create a project & task, queue items for Night Shift, and run Auto-Distribute Models in under 60 seconds.
- **SC-004**: 100% of `QuotaScheduler` rules (tier matching, expiry-first urgency ranking, safety reserve enforcement, cooldown failover) are verified by automated unit tests in `MixHubCoreTests`.

## Assumptions

- Live remote OAuth sync for GitHub, Jira, Trello, and live undocumented provider usage HTTP probes are intentionally deferred to subsequent Spec Kit features (`002-live-quota-probes`, `003-board-connectors`, `004-night-shift-runner`) once the v0.1 visual UX is validated.
- Local CLI presence detection checks common macOS paths (`PATH`, `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`, `~/.nvm/versions/node/*/bin`) without executing external prompts or consuming tokens.
- Target environment is macOS 14.0+ with Swift 6 toolchain installed.
