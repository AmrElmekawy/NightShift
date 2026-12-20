# Feature Specification — MixHub Agent

Created 2026-12-20 · 004-mcp-agent

## User Scenarios & Testing

### User Story 1 — Ask about the workspace (P1)
Open Agent, select an installed client and ask which subscriptions are expiring or which projects have queued bugs. The reply reflects the current workspace. Switching sections preserves the conversation. Read-only questions leave saved state unchanged.

### User Story 2 — Manage work in conversation (P1)
Ask to create a project, scan a folder chosen in the app, queue high priority findings, change a task or capture an idea. Review the exact proposed operations, then apply or discard them together. Applying updates the dashboard and menu bar. Existing projects can be scanned again. Unrecognized targets return a useful error.

### User Story 3 — Manage subscriptions and planning (P1)
Ask to change model defaults, reserves, preferred routing, cooldowns, budgets or nightly preferences and distribute the queue. See assignments and review the proposal. Refresh local tool detection or explicitly request a sample reset. Destructive changes require a second confirmation.

### Edge Cases
Missing clients, authentication failures, cancelled or timed out calls, malformed requests and edits made while a request is pending cannot replace the current workspace. No arbitrary folder access through agent commands.

## Requirements

### Functional Requirements
- FR-001 Provide a sidebar conversation with provider selection, examples, progress, cancel, clear and actionable errors. Explain the information shared before sending.
- FR-002 Let the chosen agent inspect current projects, reports, tasks, ideas, integrations, provider models, quota estimates, plan and routing through MCP.
- FR-003 Support project, folder, scan, report acceptance or dismissal, task and idea workflows. Accept only attached folders or one chosen for this turn.
- FR-004 Support provider and model controls, local detection, planner settings, distribution and reset. Distinguish planned integrations and execution from available features.
- FR-005 Stage changes, show a trustworthy preview, reject stale changes, persist only approved results and require extra confirmation for deletion and reset. Preserve existing data on failure.
- FR-006 Keep chat temporary, avoid global client configuration changes, and allow only defined MixHub actions through MCP.

### Key Entities
Conversation turn, workspace snapshot, proposed operations and reviewed result.

## Success Criteria

### Measurable Outcomes
- SC-001 A user can ask about a queue, queue an idea, and change a reserve in one section.
- SC-002 Read-only, discarded, failed and stale turns produce zero workspace writes.
- SC-003 An approved multi-step request survives relaunch with the same tasks and assignments.
- SC-004 Both supported clients can be configured for the same tool set without manually editing settings.

## Assumptions
Use the installed Codex or Claude Code subscription. User-initiated prompts and requested tool results go to the chosen provider. Live quotas, remote board sync and overnight code execution remain outside this feature.
