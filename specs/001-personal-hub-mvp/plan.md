# Implementation Plan: Personal AI Mission Control MVP

**Branch**: `001-personal-hub-mvp` | **Date**: 2026-12-20 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-personal-hub-mvp/spec.md`

## Summary

Build a clean, modular, native macOS SwiftUI desktop app + Menu Bar Extra (`MixHub`) using Swift Package Manager. Separate all domain models, protocols, deterministic quota-expiry scheduling (`QuotaScheduler`), local CLI detection, and atomic JSON persistence into a pure `MixHubCore` library with comprehensive unit tests, while `MixHubApp` provides a crisp multi-section dashboard (`Overview`, `Projects`, `Tasks & Ideas`, `Night Shift`, `AI Subscriptions`, `Integrations`) so the user can immediately visualize and iterate on the MixHub workflow.

## Technical Context

**Language/Version**: Swift 6.0+ (Swift tools version 6.0, macOS 14.0+)

**Primary Dependencies**: Apple standard frameworks only (Foundation, SwiftUI, AppKit, Observation) — zero third-party packages for v0.1.

**Storage**: Atomic JSON file at `~/Library/Application Support/MixHub/state.json` behind `StateRepository` protocol.

**Testing**: Swift Testing (`Testing` framework) / XCTest via `swift test` in `MixHubCoreTests`.

**Target Platform**: macOS 14.0+ (tested on macOS 26.6.2, Swift 6.2).

**Project Type**: Native macOS desktop application + Menu Bar utility (SwiftPM multi-target workspace: library + executable + unit tests).

**Performance Goals**: Instant UI updates (<16ms frame time), sub-2s cold launch, sub-10ms scheduling computation for 500+ queued tasks.

**Constraints**: Pure `MixHubCore` (no SwiftUI/AppKit imports), strict `Sendable` concurrency safety, local-first storage, graceful SwiftPM foreground window activation (`NSApp.setActivationPolicy(.regular)`).

**Scale/Scope**: Personal developer workbench (1–100 projects, 1–1,000 tasks/ideas, 2–10 AI subscriptions).

## Constitution Check

- **I. Core-First Modular Architecture**: PASS — `MixHubCore` has zero UI imports; `MixHubApp` delegates all business rules to `MixHubCore`.
- **II. Protocol-Driven Extensibility**: PASS — `QuotaProbe`, `TaskSourceConnector`, and `StateRepository` protocols are defined in `MixHubCore/Protocols/`.
- **III. Local-First Privacy & Safe Autonomy**: PASS — All state stays local; no credentials or external network calls in v0.1; safety reserves strictly enforced by `QuotaScheduler`.
- **IV. Spec-Driven Development & Multi-Agent Handoff**: PASS — Spec Kit initialized for Antigravity, Claude Code, Codex, Gemini, and OpenCode with `constitution.md`, `spec.md`, `plan.md`, `tasks.md`, and `AGENTS.md`.
- **V. Testable Domain Logic & Simplicity**: PASS — Zero third-party dependencies; deterministic unit tests cover scheduling, urgency, failover, and JSON persistence.

## Project Structure

### Documentation (this feature)

```text
specs/001-personal-hub-mvp/
├── spec.md              # Feature specification & acceptance criteria
├── plan.md              # This implementation plan
└── tasks.md             # Actionable implementation checklist
```

### Source Code (repository root)

```text
Package.swift
AGENTS.md
CLAUDE.md
README.md
Sources/
├── MixHubCore/
│   ├── Models/
│   │   ├── ModelTier.swift
│   │   ├── QuotaSnapshot.swift
│   │   ├── AIProvider.swift
│   │   ├── Project.swift
│   │   ├── WorkItem.swift
│   │   ├── NightShiftPlan.swift
│   │   └── HubState.swift
│   ├── Protocols/
│   │   ├── QuotaProbe.swift
│   │   ├── TaskSourceConnector.swift
│   │   └── StateRepository.swift
│   └── Services/
│       ├── QuotaScheduler.swift
│       ├── LocalEnvironmentDetector.swift
│       ├── JSONStateRepository.swift
│       └── SeedData.swift
└── MixHubApp/
    ├── MixHubApp.swift
    ├── State/
    │   └── HubStore.swift
    ├── Components/
    │   └── BadgesAndGauges.swift
    └── Views/
        ├── MainContentView.swift
        ├── DashboardOverviewView.swift
        ├── ProjectsView.swift
        ├── TasksAndIdeasView.swift
        ├── NightShiftView.swift
        ├── SubscriptionsView.swift
        ├── IntegrationsView.swift
        └── MenuBarPopoverView.swift
Tests/
└── MixHubCoreTests/
    ├── QuotaSchedulerTests.swift
    └── JSONStateRepositoryTests.swift
```

**Structure Decision**: A two-target SwiftPM layout (`MixHubCore` library + `MixHubApp` executable) guarantees clean separation of concerns, instant `swift test` feedback without launching a GUI host, and effortless Xcode opening (`open Package.swift`).

## Complexity Tracking

No constitution violations. Zero external dependencies keep build times fast and handoffs between coding agents frictionless.
