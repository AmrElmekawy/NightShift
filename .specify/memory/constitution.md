# MixHub Constitution

## Core Principles

### I. Core-First Modular Architecture
All domain models, scheduling algorithms, persistence, provider quota probes, and external task connectors MUST live inside the pure Swift `MixHubCore` library target with zero SwiftUI or AppKit UI dependencies. UI targets (`MixHubApp`) MUST remain thin reactive shells over `MixHubCore`.

### II. Protocol-Driven Extensibility (Pluggable Providers & Sources)
Every external dependency—AI subscription quota probes (`QuotaProbe`), work item connectors (`TaskSourceConnector` for GitHub, Jira, Trello, Linear), agent execution workers, and persistence (`StateRepository`)—MUST be defined behind `Sendable` Swift protocols. Adding a new AI subscription or task board MUST NOT require modifying existing scheduling or dashboard views.

### III. Local-First Privacy & Safe Autonomy
MixHub operates strictly on the user's own machine using the user's own subscriptions, local CLIs, and local repositories. Credentials MUST never be transmitted to third-party relays. Any autonomous execution (Night Shift) MUST isolate work in dedicated git worktrees, enforce per-provider safety reserves, and never perform destructive git operations (`push --force`, deleting branches, modifying `main` directly) without explicit user approval.

### IV. Spec-Driven Development & Multi-Agent Handoff
Every feature MUST begin with a Spec Kit artifact under `specs/<NNN-feature-name>/` (`spec.md`, `plan.md`, `tasks.md`) before implementation. Specifications, architectural decisions, and task checklists MUST stay current so any coding agent (Claude Code, Codex, Antigravity, Gemini, OpenCode) can seamlessly pick up remaining work across subscription switches.

### V. Testable Domain Logic & Simplicity (YAGNI)
Core scheduling, quota urgency calculation, failover routing, and state persistence MUST be covered by deterministic unit tests in `MixHubCoreTests` (`swift test`). Prefer native macOS frameworks (SwiftUI, Observation, SwiftPM) and minimal third-party dependencies. Start simple, make state visible, and validate real workflows before adding orchestration complexity.

## Technical Standards & Constraints

- **Platform**: Native macOS 14.0+ (Swift 6 / SwiftPM, Xcode compatible).
- **UI Paradigm**: Native `NavigationSplitView` desktop dashboard paired with a lightweight `MenuBarExtra` status popover.
- **Concurrency**: Strict Swift concurrency (`Sendable` domain models, `@MainActor` UI store).
- **Persistence**: Human-readable, atomic local JSON storage under `~/Library/Application Support/MixHub/` for v1, abstracted behind `StateRepository` for future SQLite/SwiftData migration if needed.

## Development Workflow

1. **Constitution & Spec First**: Capture feature intent in `specs/<NNN-feature-name>/spec.md`.
2. **Plan & Tasks**: Document technical design in `plan.md` and actionable checklist in `tasks.md`.
3. **Implement & Verify**: Keep `MixHubCore` pure, run `swift build` and `swift test`, and check off tasks in `tasks.md` as work completes.
4. **Handoff Cleanly**: Commit working increments with clear messages so another agent or subscription can continue from the exact last checkpoint.

## Governance

This constitution supersedes ad-hoc architectural decisions in MixHub. Any structural deviation (such as adding external dependencies, changing persistence layers, or modifying safety guardrails) MUST be recorded in the feature's `plan.md` Complexity Tracking table and reflected here if permanent.

**Version**: 1.0.0 | **Ratified**: 2026-12-20 | **Last Amended**: 2026-12-20
