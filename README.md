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

## Agent

Open **Agent** in the sidebar and choose Codex or Claude Code. Sign in with the selected CLI on this Mac. MixHub detects installed clients on launch and through **AI Subscriptions**. The agent uses the selected client's default model. Project model preferences control Night Shift routing separately.

Try these requests with **⌘ Return**.

- “Which tasks are queued tonight and why were those models chosen?”
- “Scan the selected project and queue its bug findings.”
- “Create an idea called Weekly release checklist.”
- “Keep 25% of Codex in reserve and redistribute tonight’s queue.”

Use the folder button to select a folder before asking to create a local project or change a project’s folder. Scans are limited to that selection and already attached projects. Review the tool activity and draft, then **Apply changes** or **Discard**. Deletion and reset require a second confirmation. A workspace edit invalidates a pending draft.

Each message launches a local CLI with a temporary stdio MCP server and a private workspace copy. The MCP tools can prepare changes. Only the app writes the reviewed result to the live workspace. No global MCP registration is required. The CLI uses your account and may send your question, recent chat and requested workspace details, including scan findings, to its provider. Switching clients clears the in-memory chat. Stopping a request discards its draft. It cannot undo usage already incurred.

The adapters target the options in Codex CLI 0.173.0 and Claude Code 2.1.353. If a client fails, check its sign-in and version in Terminal. A client may require the user to approve its own trust prompt. Night Shift currently plans and routes work. Autonomous execution, live quota probes and remote board sync remain future work.

## Reports

Open **Reports** below **Night Shift**. **History** starts with the last seven local calendar days. Choose **Yesterday** (⌘Y) and **Tasks completed** for a morning review. Combine the other filters or search by title and project. Open a row to see the task timeline across all dates. A task completed twice contributes two rows and one distinct completed task.

Use the status menu beside a task in **Tasks & Ideas** or **Project Detail**.

- **Mark done** records an optional local result. **Reopen** returns the task to backlog.
- **Record usage stop** pauses a task when you know a limit interrupted work. Select the observed provider and model if known. You can add progress and a reset time.
- **Request input** pauses a task for a specific decision. In **Needs attention**, open the question, save an answer locally or withdraw it. Choose whether to queue the task. This does not send a prompt.

The sidebar count includes every unresolved question. An Agent can propose a question through `request_input` and query a redacted report through `activity_report`. Try “Which tasks were completed yesterday, and which questions are still open?” Review proposals before applying. A completion records a status change. It does not establish that a build or test ran.

MixHub records recognized structured Codex and Claude usage errors from its own attempts. Unlinked stops can be linked manually or resolved without changing a task. Generic failures, temporary throttling and planning holds do not count as exhausted quota. Other apps and earlier CLI sessions are outside this history.

**Export** writes the matching rows to a local CSV or Markdown file. Titles and project names are included. Review them before sharing. Private notes, answers and questions stay out of exports and Agent reports. Local answers are stored in plain JSON, so keep credentials out of them.

### Storage and recovery

The first successful upgrade starts dated coverage. Earlier Done tasks are listed separately without a date. **Clear history** preserves active blockers and removes past events and private answers. **Reset Starter Data** replaces the whole workspace and history after confirmation.

Back up `state.json` and `agent-activity.json` together under `~/Library/Application Support/MixHub/`. For a read error, keep the damaged file, restore a matching backup or correct permissions, then use **Retry**. For a failed write, check disk space and permissions. Repeat the task action or retry saving Agent history before quitting. Partial reports cannot be exported.

## Current features

- **Native macOS Dashboard + Menu Bar Extra**: Estimated AI quota gauges and Night Shift summary right in your macOS top bar and full `NavigationSplitView` workspace.
- **AI Subscriptions & Waste-Urgency Routing**: Tracks Claude, ChatGPT/Codex, Google/Gemini, and OpenCode Free with automatic local CLI detection, reset countdowns, Safety Reserve sliders, and expiry-first scheduling.
- **Projects, Tasks & Pending Ideas**: Attach local folders, configure per-project default model tiers (`High`, `Mid`, `Low`), capture ideas, and queue tasks for tonight's run.
- **Night Shift Planner**: One-click **Auto-Distribute Models** assigns queued work across your subscriptions based on tier match, waste urgency, and automatic failover.
- **Pluggable Core (`MixHubCore`)**: Clean Swift protocols (`QuotaProbe`, `TaskSourceConnector`, `StateRepository`) ready for real live quota probes, GitHub/Jira/Trello sync, and isolated git worktree execution.

## Spec-Driven Development (Multi-Agent Continuity)

This repo is configured with **GitHub Spec Kit** for Claude Code, Codex, Antigravity, Gemini, and OpenCode:
- Constitution: `.specify/memory/constitution.md`
- Active Spec: `specs/005-activity-reports/` (`spec.md`, `plan.md`, `tasks.md`)
- Agent Guide: `AGENTS.md` / `CLAUDE.md`

Switch between AI subscriptions anytime and continue using `/speckit-specify`, `/speckit-plan`, `/speckit-tasks`, `/speckit-implement`, or `/speckit-converge`.
