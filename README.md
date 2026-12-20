<p align="center">
  <img src="docs/MixHubLogo.png" width="120" alt="MixHub Logo" />
</p>

# MixHub — Your Night Shift Orchestrator

**Personal AI Mission Control for macOS** — unify your repositories, task boards (GitHub, Jira, Trello), pending ideas, and multiple AI subscriptions (Claude, ChatGPT/Codex, Google/Gemini, OpenCode Free) in one native macOS dashboard and menu bar app so unused quota turns into real progress while you sleep.

## Quick Start

```bash
# Build the app & core library
swift build

# Run unit tests
swift test

# Launch the native macOS desktop app + Menu Bar icon
swift run MixHubApp
```

You can also open `Package.swift` directly in Xcode (`open Package.swift`) to inspect previews or archive a `.app` bundle.

## What's Included in v0.1 (Visual MVP)

- **Native macOS Dashboard + Menu Bar Extra**: Live AI quota fuel gauges and Night Shift summary right in your macOS top bar and full `NavigationSplitView` workspace.
- **AI Subscriptions & Waste-Urgency Routing**: Tracks Claude, ChatGPT/Codex, Google/Gemini, and OpenCode Free with automatic local CLI detection, reset countdowns, Safety Reserve sliders, and expiry-first scheduling.
- **Projects, Tasks & Pending Ideas**: Attach local folders, configure per-project default model tiers (`High`, `Mid`, `Low`), capture ideas, and queue tasks for tonight's run.
- **Night Shift Planner**: One-click **Auto-Distribute Models** assigns queued work across your subscriptions based on tier match, waste urgency, and automatic failover.
- **Pluggable Core (`MixHubCore`)**: Clean Swift protocols (`QuotaProbe`, `TaskSourceConnector`, `StateRepository`) ready for real live quota probes, GitHub/Jira/Trello sync, and isolated git worktree execution.

## Spec-Driven Development (Multi-Agent Continuity)

This repo is configured with **GitHub Spec Kit** for Claude Code, Codex, Antigravity, Gemini, and OpenCode:
- Constitution: `.specify/memory/constitution.md`
- Active Spec: `specs/001-personal-hub-mvp/` (`spec.md`, `plan.md`, `tasks.md`)
- Agent Guide: `AGENTS.md` / `CLAUDE.md`

Switch between AI subscriptions anytime and continue using `/speckit-specify`, `/speckit-plan`, `/speckit-tasks`, `/speckit-implement`, or `/speckit-converge`.
