# Implementation plan — Reports

**Feature 005 · 20 December 2026 · Implemented · See the verification guide for test coverage**

[Try the sample report](report-preview.html) · [Requirements](spec.md) · [Tasks](tasks.md) · [Data model](data-model.md) · [Contracts](contracts/reporting.md) · [Decisions](research.md) · [Test scenarios](quickstart.md)

## Summary

Add **Reports** directly below Night Shift. The first view answers what happened during the chosen period. The second shows unresolved questions from any date. A developer can review completed tasks, see precisely why an attempt stopped, answer questions locally and decide which work to queue next.

### Baseline before implementation

| Existing feature | Reuse | Gap to close |
|---|---|---|
| 001 · Workspace and Night Shift | Tasks, projects, queue, reserves, budgets and atomic JSON writes | Only creation time and current status survive. A plan cannot attest to execution. |
| 002 · Project scanner | Existing tasks, suggested findings and links | Accepting a suggestion creates work. Closing the resulting task is a separate event. |
| 003 · Model routing | Assigned provider and model, fallback and cooldown | Store planned and observed identities separately. An assignment may never run. |
| 004 · MCP Agent | Local clients, isolated proposals, explicit approval and cancellation | Errors are currently transient. A reply, proposal or generic error message cannot establish a work outcome. |
| 005 · Reports | Native History and Needs attention | See [tasks.md](tasks.md) and [quickstart.md](quickstart.md) for verification. |

### Example morning review

1. Select **Yesterday → Completed**. Inspect a checkout fix, who marked it done and any supporting reference. Open the original task or expand its timeline.
2. Select **Usage stops**. A provider limit at 23:40 shows the affected attempt, progress and an available reset estimate. A reserve-protected item belongs under **Planning holds**.
3. Switch to **Needs attention**. A question from last week still asks which invoice template to support. Enter the answer, choose **Save and queue**, and inspect the new route. This queues work without sending a prompt.
4. Return to History. The question retains its original date. The answer appears on today's date. Clear the outcome filter to see both within a wider range.

## Technical Context

| Decision | Implementation |
|---|---|
| Platform | Swift 6, macOS 14+, SwiftPM, SwiftUI and Observation. Native controls and keyboard navigation. |
| Domain | Pure Swift value types, injected time and calendar, deterministic projection of immutable events. No UI imports in MixHubCore. |
| Storage | Existing atomic state.json for task facts, questions and resolutions. A separate atomic agent-activity.json for standalone CLI failures preserves feature 004's zero workspace writes on a failed turn. |
| Concurrency | A single main-actor store owns committed workspace mutations. Use a serialized repository for standalone attempts and cancellable background queries on immutable snapshots. |
| Testing | Swift Testing, temporary JSON fixtures, fake clients and a macOS UI test. No accounts or paid requests needed for deterministic coverage. |
| Performance | At 10,000 events measure 30 warm changes on the development Mac. Target P95 ≤200 ms from filter change to published result. Record query and render timings separately. |
| Limits | No new dependencies, remote sync, background runner, source inspection for proof of completion, or automatic retry. Keep local history until explicit clearing. |

## Product design

### History

- Pin the title, visible time zone, date shortcuts, Filters, Reset and Export above a scrollable result list. Keep **Yesterday** one click away. Use a second row or popover for narrow windows.
- Display three selectable metrics with units. **Tasks completed** counts distinct tasks, **Usage stops** counts attempts and **Questions raised** counts requests. The separate **Needs attention** badge counts unresolved questions now. Never sum these as a single total.
- Each metric uses the current filters. Selecting one adds its outcome filter. Selecting it again removes that filter. Other outcomes remain reachable through Filters. Show active chips and matching event count.
- Group rows by local day. Show time, task or request, project, outcome, provider/model and a one-line result or next step. Reserve icons for scanning and always include text labels.
- Open a detail pane with event time, current disposition, evidence label, last progress, optional reset, related question and task link. Explicitly label the full timeline as spanning all dates. A deleted item remains readable without an action link.
- Provide project-scoped shortcuts from Project Detail, a Night Shift report shortcut and a compact menu bar link to open questions. Keep one shared report query and one dashboard destination.
- Distinguish no recorded activity, no matching filters, older undated work, partial data and a failed load. On partial data, identify which source is missing, flag incomplete counts and disable export until recovery.

### Needs attention

Show open questions oldest first with age, project, task, exact question, context, and a local answer field. The tab ignores History's date range and filters. Provide independent project and text controls with a visible **Showing X of Y** label. Mark fields as local and warn against entering secrets. Disable blank submission. Preserve typed text on errors. A response records a decision for later use. The user decides separately whether to share that decision with any AI client.

### Filtering and accountability

Use event time and the selected local calendar for History. Filters use the recorded project, actor, kind, source, tier and actual provider/model. Include explicit Unknown and Unlinked options. Show a planned route in a separate field. An approved task change by Claude means Claude prepared the workflow change. It does not prove Claude built the feature. The details panel distinguishes these roles.

## Delivery sequence

| Stage | Deliverable | Exit gate |
|---|---|---|
| A · Foundation | Migrate older states, capture committed events and build deterministic queries | Old files load, failed writes leave prior state intact, replay is idempotent |
| B · US1 | Dated History, task actions, full filters, timelines and completion metrics | Manual and approved changes agree after restart |
| C · US2 | Provider interruption capture, planner reasons, stop details and resolution | Confirmed usage, throttling, authentication, planning holds and cancellation remain distinguishable |
| D · US3 | Questions, answer flow, queue restrictions and attention links | An old unanswered question survives filters and relaunch. A double answer cannot queue twice |
| E · US4 | CSV, Markdown, and read-only reporting through MCP | Same filtered membership across all channels with no private answers |
| F · Verification | Performance, migration, failure injection, native navigation and documentation | [Verification guide](quickstart.md) passes with recorded evidence |

**First useful milestone** is A + B. **Requested reporting release** is A through D with the corresponding verification gates. E can follow independently of the first rollout. The runner adapter stays a contract until real execution exists.

## Write and read paths

1. Route reportable manual actions and proposal approval through one core commit operation. Compare the approved base with the current workspace. Diff the base against the final candidate, validate status transitions, append events to the candidate and save once. Publish only after success. Recompute reviewer maps and queue assignments when relevant.
2. Preserve feature 004's isolated draft. Pass a redacted working copy to the subprocess. Keep the original snapshot in the app for equality checks. On Apply, restore protected fields from the live store and derive history from allowed net changes. Reject client-supplied history. A staged open-question command carries only allowed proposed fields.
3. Classify failures at the provider adapter boundary before constructing display messages. Standalone failed attempts add minimal metadata to a separate local store. No prompt, raw error, answer or draft is retained. The task state remains unchanged. Link an unassociated stop to a task only by explicit user action.
4. Separately record typed planner holds when the reason changes. Suppress the identical reason on repeated redistribution and emit a release when the hold ends. Keep manual reserve and scheduled budget decisions out of provider exhaustion counts.
5. Merge the two sources by stable event identity. Determine current resolution from full history before applying period filters. Produce rows, counters, badge, and export data through a shared reporting service. Cancel stale searches and publish only the newest generation.
6. If the app cannot read saved data, preserve the file, stop affected writes, report the problem and offer retry. Never silently replace a damaged existing workspace with starter data. See [persistence rules](data-model.md).

## Project Structure

### Documentation

This directory contains the specification, decisions, data model, reporting contract, sample report, acceptance scenarios and implementation checklist. The HTML preview is an offline design aid with fictional data. The app uses SwiftUI. The question list shares the report view and the answer form lives in ActivityDetailView. InformationRequest is defined with ActivityEvent. The two source protocols are alongside JSONAgentActivityRepository. Tests group related scenarios in ReportFixtures, ReportPersistenceTests, ReportQueryTests, ReportToolTests and ReportsLayoutTests.

### Source code

| Area | Proposed files and changes |
|---|---|
| Sources/MixHubCore/Models | ActivityEvent.swift, InformationRequest.swift, ReportQuery.swift, HubState.swift and WorkItem.swift |
| Sources/MixHubCore/Protocols | AgentActivityRepository.swift and WorkOutcomeSource.swift expose Sendable boundaries |
| Sources/MixHubCore/Services | ActivityRecorder.swift, ReportService.swift, ReportExporter.swift, JSONAgentActivityRepository.swift, JSONStateRepository.swift, HubWorkspaceEngine.swift and QuotaScheduler.swift |
| Sources/MixHubCore/Agent | AgentClient.swift, AgentFailureClassifier.swift, AgentSession.swift, AgentTools.swift and MCPServer.swift |
| Sources/MixHubApp | State/HubStore.swift, State/AgentChat.swift, State/ReportStore.swift, Views/ReportsView.swift, Views/ActivityDetailView.swift, Views/NeedsAttentionView.swift and existing entry points |
| Tests | MixHubCoreTests for facts, classification, migration and queries. MixHubAppTests for navigation, sizing and state transitions. |

## Constitution Check

| Principle | Pre-design and post-design decision |
|---|---|
| Core first | Pass. Calculations, event generation, classification and storage remain in MixHubCore. |
| Protocol-driven | Pass. External attempt history and future outcomes use Sendable contracts. Existing StateRepository remains authoritative for workspace state. |
| Local privacy and safety | Pass. No relay, automatic execution or new git permissions. Only approved changes and user-selected local exports. |
| Spec-driven continuity | The task checklist links implementation to checks in the verification guide. |
| Deterministic tests and simplicity | Pass by design. Native JSON and test fixtures cover calendar, retries and failure scenarios. |

## Complexity Tracking

No constitutional exceptions proposed. The extra local JSON file separates operational failures from workspace changes. Each action has a single authoritative file. A workspace resolution may reference an immutable standalone attempt by ID. No two-file commit is required. Benchmark before considering a storage change.
