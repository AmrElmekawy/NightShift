# Activity data and counting rules

## Proposed local records

| Record | Fields and invariants |
|---|---|
| ReportHistory | schemaVersion, coverageStartedAt, ordered events, questions and undated legacy snapshots. Owned by HubState. |
| ActivityEvent | id, sourceEventID, occurredAt, recordedAt, sequence, kind, actor, evidence, optional task snapshot, attemptID, runID, questionID, relatedEventID, reason, retryAt, result note and evidence reference. Append-only except explicitly confirmed clearing. |
| TaskSnapshot | Stable taskID, title, projectID and name at the event, kind, source, tier, previous and resulting status. Preserve display values when the original disappears. |
| ProviderContext | Observed provider ID and label, observed model ID and label when known, requested model, optional planned route and role. Keep missing values unknown. |
| Attempt | One CLI invocation, manual stop or future worker attempt with stable ID. Store only safe metadata, optional explicit task link, known progress, evidence category and trusted next retry time. A retry or fallback gets a new ID. |
| InformationRequest | id, taskID, question, optional context, openedAt, openedBy, state, resolvedAt, resolvedBy, optional local answer and selected destination. Exactly one open request per task. |
| ReportQuery | date preset or start/end local dates, calendar and zone, selected filter sets, resolution, text, order and optional future runID. |
| ReportSnapshot | Query, source revision, asOf, period, rows, unique counts, global open count, missing-data warnings and undated count. |

Actor values are manual, approved agent, CLI, planner and future runner. Task source means Local, GitHub, Jira or Trello. A board tag does not establish sync. Evidence identifies a manual assertion, approved state change, structured provider failure, planner decision or validated worker result. A reference may point to a commit or test result only when supplied. Never invent links or elapsed time.

## Work transitions

| Event | Guard | Result |
|---|---|---|
| completed | A live task enters Done from a non-Done state, or a new task is explicitly created as Done | Append once. Clear stale routing. A subsequent Done save is a no-op. Existing open questions require explicit resolution or withdrawal first. |
| reopened | A completed task is explicitly reopened | Move to backlog. Keep the earlier completion and any evidence. Block generic queue toggles on Done. |
| usageStopped | Confirmed attempt failure or user explicitly records a usage stop | A manual or validated task-bound stop moves that task to waitingForQuota and clears its route. A standalone CLI failure writes only its attempt fact. |
| usageResolved | Explicit resolution or confirmed later success for the same linked attempt chain | Close that stop once. An unfinished blocked task returns to backlog or queue by explicit choice. Preserve the original stop date. |
| inputRequested | Open task, no active blocker, nonblank question | Set waitingForInput, store the question, remove assignment and prevent queueing at every boundary. |
| inputAnswered / inputWithdrawn | Request ID belongs to task and is still open. An answer must be nonblank. | Resolve once. Default to backlog. Requeue only on explicit choice. Never imply completion. |
| planningHeld / planningReleased | First committed unassigned reason or a change in that reason, followed by routing or leaving the queue | Keep item queued while held. Record each distinct interval. No provider attempt exists. |
| failed / cancelled / throttled | Typed outcome with an attempt ID | Preserve the real category and available progress. No implicit change to an unrelated task. |

A linked task may have only one active blocker. Resolve the current blocker before switching reasons. Deleting a task closes its open request as withdrawn or closes its active stop as task removed in the same commit. Project deletion follows existing orphan handling. History retains the project snapshot and the surviving task can still receive an answer. Superseded questions link to their replacements. Resolving an unlinked failure never changes any task.

## Idempotency and timestamps

- Generate IDs before dispatch. Reuse the command ID for write retries. Deduplicate terminal attempt callbacks by attempt ID, task transitions by command ID + task ID + event kind, and question resolution by request ID. Distinct provider attempts use distinct IDs even for one task.
- Persist UTC instants. Use occurrence time for the report, approval time for approved edits and receipt time only when an actual event lacks a reliable timestamp. Label receipt-time estimates. Never estimate a legacy completion date.
- Resolve local inclusive dates to a half-open interval from start of first day through start of the day after the last. Add calendar days, never a fixed 86,400 seconds. Today counts as day one of rolling windows. This week uses the active calendar's first weekday through today. Recompute presets on midnight, foreground and zone change. Show the current zone and preserve selected custom date labels.
- Newest first by occurrence time, then persisted sequence and stable ID. Reverse all keys for oldest first. Current disposition is resolved using all available data at query time. The original event stays in its occurrence period.

## Query semantics

1. Load the two sources, deduplicate, attach explicit links and compute present disposition. Reject a late query result when its revision or selection is stale.
2. Apply period and all filter groups. Use OR within a group and AND between groups. Empty selection means any. Search normalized case- and diacritic-insensitive title, project, safe outcome label and public reference. Exclude private answers, diagnostics and private notes. Match stable IDs across renames.
3. Filter observed providers and models only. A default CLI model without a confirmed resolved model is Unknown. Show requested and planned values separately. Unlinked task and project values remain selectable.
4. Count unique completed task IDs, stopped attempt IDs and opened question IDs within the match set. Count rows separately. Two completions of one task produce two rows and one completed task. One task that stops and later finishes contributes to both applicable metrics. Do not sum daily unique counts to derive period totals.
5. The global open-question badge uses current unresolved requests across all dates. Historical rows show both the original event and the current disposition. Answering a question updates its disposition without changing the date it was raised.

## Migration and recovery

- Add a backward-compatible history field. Accept existing schema versions 1 and 2. On first successful upgrade, save the coverage start and one undated snapshot per preexisting Done task. Persist the upgrade atomically before enabling capture. Repeat launch must not duplicate snapshots. Never generate history for starter data or existing routing.
- Keep the existing workspace file as the sole authority for tasks, questions, links and resolutions. The separate agent-activity.json holds immutable standalone attempt events. A failure to save that file produces a visible warning and an idempotent in-memory retry. A missing file on first use is empty. A damaged file must be preserved and reported.
- Store only the minimum allowed data per source. No tracking of successful read-only chat, cancelled drafts or rejected proposals as completed work. A failed CLI invocation may create an operational event but never a workspace edit. Redact report history and answers before serializing temporary client state.
- For explicit reset, explain the effect on history and require confirmation. Use a new workspace generation for reset so old standalone records cannot surface in the replacement workspace. Filter the standalone file by generation and clean retired data only after successful reset. Report and retry cleanup failure. Reject late callbacks for older generations.
- Do not automatically prune old events. If the user clears history with confirmation, remove resolved history and preserve active blockers with their original dates. Reset the coverage indicator, retire the prior generation and carry forward unresolved standalone stops explicitly. Keep the distinction between current blockers and newly captured events.
