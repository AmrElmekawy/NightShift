# Feature 005 — Activity reports and open questions

**MixHub · 20 December 2026 · Implemented in SwiftUI**

A developer returning to MixHub should be able to answer three questions in one place. What finished during the period? Which attempts stopped when a subscription ran out? What information do I need to provide now?

[Implementation plan](plan.md) · [Sample report](report-preview.html) · [Task checklist](tasks.md) · [Verification guide](quickstart.md)

## User Scenarios & Testing

### User Story 1 — Review finished work by date and project (P1)

A developer opens **Reports → History**, chooses Yesterday and a project, and reviews what changed. Every row identifies the task, time, outcome, actor and evidence. Selecting a row reveals its timeline and a link to the task when available.

**Independent test** — Create a task on Monday and mark it done on Wednesday. Only Wednesday contains the completion.

1. Given a queued item, when the user marks it done with a short result note, then the queue updates and the report shows the saved note and completion time after relaunch.
2. Given an agent draft marking two tasks done, when discarded, then neither appears. When a fresh equivalent draft is approved, both appear at the time of approval.
3. Given a task completed, reopened and completed again, when both completions match the date range, then one distinct task and two completion events appear. The timeline shows the reopening.
4. Given older completed tasks without timestamps, when a dated report opens, then a separate undated count explains why those tasks are excluded.

### User Story 2 — Understand usage interruptions (P1)

A developer chooses **Usage stops** to see which provider stopped an attempt, the last confirmed progress, the reset time if known and the next available action. A stop can refer to an Agent request without an associated task.

**Independent test** — Compare a confirmed provider exhaustion, a timeout and a planner reserve rejection. Only the confirmed exhaustion counts as a usage stop.

1. Given a confirmed usage failure, when the same failure arrives twice, then one attempt appears. The row shows the provider, model if known, cause and retry guidance.
2. Given an attempt stopped last night and work completed today, when yesterday is selected, then the interruption stays visible with its current resolution. Today's completion has its own timestamp.
3. Given a planner refusal, unknown error, temporary throttling or cancellation, when filtering for usage stops, then none is included. A user may explicitly record a known usage stop with a manual label.
4. Given a known reset time has passed, when the developer returns, then the report suggests checking availability. It never assumes a retry succeeded.

### User Story 3 — Answer outstanding questions (P1)

A developer opens **Needs attention**, reads the exact question and its impact, and supplies the missing decision. An explicit choice determines whether to return the item to backlog or queue it for planning.

**Independent test** — Request a decision on Tuesday, filter History to Friday, answer on Friday and reopen the app. Tuesday's request remains in History, Friday shows the response, and the question leaves Needs attention.

1. Given an explicit question on a queued task, when saved or approved, then the task leaves the runnable queue and its question appears in Needs attention across restarts.
2. Given an open question outside History's date range, when the user switches to Needs attention, then it is still visible. The age and originating project are shown.
3. Given a missing answer, stale request or failed save, when the user submits, then the question stays open with a helpful message and no duplicate row.
4. Given an answer, when the user chooses **Save to backlog** or **Save and queue**, then exactly one resolution is recorded. No external request is sent by either action.

### User Story 4 — Investigate and share a filtered report (P2)

A developer combines filters, opens an individual timeline, then saves an offline summary for a stand-up. They can also ask the in-app Agent for a read-only summary.

**Independent test** — Filter by project, provider and outcome. The visible rows, summary, exported data and equivalent Agent query agree for the same period and time zone.

1. Given an empty result, when the developer clears all filters, then the default report returns without changing any tasks.
2. Given a renamed or deleted project, when viewing earlier activity, then the original project label remains available and broken links are disabled.
3. Given a private answer, when exporting or asking the Agent, then its contents are omitted by default.

### Edge Cases

- Two tasks share a title, an attempt switches providers, or a queued task is redistributed repeatedly.
- An overnight session crosses midnight, a daylight-saving transition or a change of the Mac's time zone.
- A question is withdrawn, the related task is removed, or another window already answered it.
- The report store cannot be read, a write fails, or a provider returns an unexpected response.
- One request has several proposed edits and fails before approval. Proposed work cannot be counted as completed.

## Requirements

### Functional Requirements

| ID | User-visible requirement |
|---|---|
| FR-001 | Provide a Reports sidebar destination with History and Needs attention. Show the count of all open questions on its sidebar badge, independent of History filters. |
| FR-002 | Record a completion only on a committed transition into Done. Include timestamp, stable task and project identity, actor, prior status, optional result and available evidence. Label manual, approved agent and verified runner outcomes separately. |
| FR-003 | Provide Mark done and Reopen in Tasks & Ideas and Project Detail. Reflect approved Agent changes through the same rules. Only committed net changes count. |
| FR-004 | Offer Today, Yesterday, Last 7 days (default), Last 30 days, This week, All recorded dates and a custom inclusive date range. Display the local time zone. Reject reversed ranges. |
| FR-005 | Combine project, outcome, provider, model, actor, task kind, task source, tier, resolution and text search. Allow multiple values per category, visible active filters, individual removal and Reset. Support newest or oldest first. |
| FR-006 | Show distinct tasks completed, distinct attempts stopped by usage and distinct questions raised in the filtered period. Label units, make each count drillable, and show a separate count of currently open questions. |
| FR-007 | Separate confirmed usage exhaustion from temporary rate limits, manual reserves, session budget, cooldown, disabled providers, missing model, sign-in, timeout, cancellation and unknown failures. Show the evidence source and any reliable retry time. |
| FR-008 | Show stop time, affected task or unlinked request, provider, model, last confirmed progress and next action. Support explicit resolution and requeue for eligible tasks. Preserve prior attempts and never retry automatically from Reports. |
| FR-009 | Allow a person or an approved Agent proposal to request specific missing information on one task. Capture the question, optional context and time. Keep blocked tasks out of scheduling through every entry point. |
| FR-010 | List unresolved questions across all dates, oldest first. Support a validated local answer, withdrawal and deliberate return to backlog or queue. Preserve who resolved it and when. |
| FR-011 | Keep an ordered, durable history across edits, reassignment, deletion and restart. Keep old undated completions separate, explain coverage start and distinguish historical facts from current state. |
| FR-012 | Provide an item timeline, empty and error states, local Markdown and CSV exports of the full filtered History, and a read-only Agent summary with the same totals and date semantics. |
| FR-013 | Keep data local. Exclude credentials, chat transcripts, raw diagnostics and source contents. Exclude answer text and private notes from exports and agent context. Confirm any explicit history clearing. |
| FR-014 | Suppress duplicate callbacks and repeated identical planner decisions. Reject stale submissions and show failed saves. Keep the last good data intact on read or write failure. |

### Key Entities

**Activity** describes one recorded fact. **Attempt** identifies a single provider invocation or manually reported interruption. **Question** tracks a specific request for information and its resolution. **Report** selects facts for a date range and filters. **Needs attention** shows current unresolved questions regardless of history dates.

## Success Criteria

| ID | Measurable outcome |
|---|---|
| SC-001 | From the sidebar, reach yesterday's completed work in at most three selections using the visible shortcuts. |
| SC-002 | All examples in the verification guide produce the expected counts after relaunch. Planner changes, rejected drafts and repeated callbacks add zero false completions or usage stops. |
| SC-003 | Every open question is reachable regardless of selected dates. Answering once produces exactly one resolution and zero automatic execution requests. |
| SC-004 | At 10,000 events, a warm filter change updates results within 200 ms at the 95th percentile over 30 changes on the development Mac in a release build. |
| SC-005 | A filtered report, its two exports and the Agent summary agree on counts and membership. Privacy fixtures produce zero leaked private values. |

## Assumptions

- The report covers work managed by MixHub. A code change requires explicit evidence before it can be described as implemented or tested. Marking a task done records the user's assertion.
- A reporting period follows the Mac's local calendar. The design also supports selecting a specific recorded Night Shift run once a runner supplies real run IDs.
- Existing projects have no reliable completion dates or past interruption log. Capture begins after the feature is enabled. Reconstructing past sessions from chat or repository history is outside this plan.
- Live quota discovery, autonomous execution, remote synchronization and external delivery of reports remain separate features.
