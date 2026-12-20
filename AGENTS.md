# MixHub Agent Guide

MixHub is a native macOS desktop + menu bar application ("Personal AI Mission Control") that unifies a developer's projects, task boards, pending ideas, and multiple AI subscriptions (Claude, ChatGPT/Codex, Google/Gemini, OpenCode free models) to schedule work and prevent unused quota from expiring.

## Spec-Driven Workflow (Cross-Agent Continuity)

This repository is initialized with **GitHub Spec Kit** for Claude Code (`.claude/skills`), Codex & Antigravity (`.agents/skills`), Gemini (`.gemini/`), and OpenCode (`.opencode/`).

Before implementing new features or continuing interrupted work:
1. Read `.specify/memory/constitution.md` for architecture and safety principles.
2. Check the active feature directory under `specs/` (starting with `specs/001-personal-hub-mvp/`).
3. Inspect `spec.md`, `plan.md`, and `tasks.md` to see completed `[x]` vs remaining `[ ]` tasks.
4. Use Spec Kit skills (`/speckit-specify`, `/speckit-plan`, `/speckit-tasks`, `/speckit-implement`, `/speckit-converge`) for every new feature.

## Build, Test, and Run

```bash
swift build            # Compile MixHubCore + MixHubApp
swift test             # Run MixHubCoreTests unit suite
swift run MixHubApp    # Launch native macOS window + Menu Bar Extra
```

## Architecture Overview

- `Sources/MixHubCore/` — Pure Swift domain models, `Sendable` protocols (`QuotaProbe`, `TaskSourceConnector`, `StateRepository`), deterministic `QuotaScheduler`, local CLI detector, and JSON persistence. **No SwiftUI imports allowed.**
- `Sources/MixHubApp/` — Native SwiftUI macOS dashboard (`NavigationSplitView`) + `MenuBarExtra` popover backed by `@Observable @MainActor HubStore`.
- `Tests/MixHubCoreTests/` — Deterministic unit tests for quota urgency, scheduling, failover, and storage.
