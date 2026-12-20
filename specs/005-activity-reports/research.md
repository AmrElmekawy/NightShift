# Decisions and repository findings

Reviewed the working tree on 20 December 2026, based on f6eead2. These findings describe the planning baseline. Sanitized fake clients now cover structured errors. Live subscription exhaustion was not induced.

| Evidence | Decision and reason |
|---|---|
| WorkItem.swift has createdAt, status, assigned model and routing reason. There is no completedAt or history. | Record each committed transition. A last-modified field loses earlier completions and cannot distinguish reopening. |
| HubWorkspaceEngine.updateWorkItemStatus assigns status directly. Queue toggling accepts any non-queued item. | Introduce guarded transitions shared by the task board, project detail, Agent and future workers. Blockers must be enforced inside the engine. |
| AgentSession mutates a private candidate and distributes after tool calls. AgentProposal.commit saves the final session state. | Derive events at the app's approval boundary. Suppress intermediate draft states and rejected proposals. A generic “Applied changes” message proves nothing about execution. |
| AgentClient constructs some error advice including “usage limits” for several unrelated failures. AgentChat can run without a specific task. | Classify original machine-readable failures before formatting. Keep unknown errors neutral. Give each attempt a stable ID. A selected project alone never identifies a target task. |
| QuotaSnapshot can be estimated. QuotaScheduler filters candidates by eligibility and estimated cost. NightShiftView shows one generic unassigned label. | Introduce typed holds and detail reasons. Scheduled budget, reserve, predicted quota and unavailable providers never create an execution stop. |
| HubStore persists with try? in several paths and can seed after a load error. StateRepository writes JSON atomically. | For recorded actions, build the next state first and publish it only after persistence. Distinguish missing from unreadable. Never erase history during automatic recovery. |
| 004 requires zero workspace writes on a failed agent turn and temporary chat. | Store minimal standalone failure facts in a separate local file. Keep private answers within the local workspace only. Do not persist conversation text. |
| A split view minimum-width measurement previously pushed Agent offscreen. | Bound wrapping text in report views, test the minimum proposal and verify actual rendered windows at two widths. |

## Decisions deferred

- Provider-specific error codes and reset formats must be supported by real sanitized samples before enabling a positive classifier. Unknown versions stay unclassified. Manual recording remains available.
- Automatic task execution, real usage discovery and remote board synchronization have no current producer. A future runner can adopt the contract without changing report semantics.
- Revisit indexing or a database only if the 10,000-event benchmark fails after measuring projection and persistence separately.
