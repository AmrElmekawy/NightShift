# Reporting contracts

MixHub exposes the two reporting tools through its per-turn MCP server. The future runner is a protocol only.

## Producers

| Producer | Accepted facts | Explicit exclusions |
|---|---|---|
| Manual controls | Status transitions, result notes, manual usage stops, question and resolution commands | Saving the same status twice and editing a title |
| Approved Agent draft | Net task transitions and explicit question proposals at approval time | Suggestions in prose, discarded, failed or stale drafts, temporary edits undone in the same draft |
| CLI adapter | Typed terminal failure, attempt ID, provider, confirmed model and optional reliable retry instant | Raw output, prompts, credentials, assumed task identity and generated advice |
| Planner | Typed hold reason and release on a committed queue change | Actual usage exhaustion, execution, code completion |
| Future WorkOutcomeSource | Validated run ID, attempt ID, task ID, event ID, recorded times, safe outcome and optional evidence | Unverified claims, stale task revisions, unknown workspaces and repeated callbacks |

## Command boundaries

- **Commit task changes** requires expected workspace revision, generation, command ID, actor and candidate edits. Validate, derive net changes, refresh routes, append facts and persist once before publishing. Keep the original in-memory snapshot on failure.
- **Record an attempt** requires generation, attempt ID and typed terminal category. Capture only the observed failure. Preserve a genuine provider signal before sanitizing the user-facing message. No task assignment from free text, current sidebar selection or title matching.
- **Request input** requires task ID and a trimmed question of 1–500 characters. Context is optional up to 1,000 characters. Reject closed items and duplicate blockers. Repeating a command ID returns its original outcome. An Agent request goes through the existing proposal review.
- **Resolve input** requires open request ID, task ID, expected revision, action and destination. Answers are local, 1–2,000 trimmed characters. Withdrawal requires no answer. Reject stale and duplicate submissions. Open-item queueing stays subject to reserve, tier and budget checks.
- **Resolve usage stop** requires the exact attempt ID. An explicit task link is a reviewed local command. Requeue is available only for a live linked task without another blocker. An unlinked request can be marked resolved or opened in Agent for a new request. No hidden replay.
- **Reset** and **clear history** are separate user-confirmed local operations. The Agent cannot erase history through a reporting tool.

## Failure classification

| Evidence | Category | Suggested action |
|---|---|---|
| Verified machine-readable provider limit or explicit user attribution | Usage stopped, with evidence label | Check reset if known, choose another provider or record resolution |
| Short retry window, temporary throttling, ambiguous 429 | Throttled or unknown | Wait and verify the response |
| Sign-in issue, process failure, network problem, timeout | Failed with the appropriate reason | Fix login, connection or client, then initiate a new attempt |
| Cancelled by the user | Cancelled | No automatic retry |
| Budget, reserve, cooldown, disabled provider, unsupported tier/model, insufficient estimated capacity or disabled failover | Planning hold | Inspect the rule and adjust the plan explicitly |
| Explicit missing information tied to a task | Needs input | Read and answer the exact question |

A bare nonzero exit, an estimated zero percent, an HTTP status alone or the word “limit” in a message never establishes exhaustion. Use an allowlist with sanitized positive and negative fixtures per supported provider. When a producer cannot give a reliable signal, show Unknown and offer manual recording. A planned route has no observed provider. For mixed planner failures, record each excluded provider's reason and display a combined reason. A successful reroute without a real attempt failure produces no usage stop.

## Read-only Agent tool

The **activity_report** MCP tool has a strict schema and a read-only annotation. Use the shared ReportService. The app supplies a sanitized snapshot for that invocation outside the mutable draft. Do not expose a file path, private answers or unrestricted history access through workspace tools. A report request cannot modify tasks or commit changes.

| Parameter | Allowed values |
|---|---|
| view | history or attention |
| period | today, yesterday, last7, last30, thisWeek, all or custom. History defaults to last7 |
| from, through | YYYY-MM-DD, both mandatory only for custom, interpreted in the displayed Mac zone |
| Optional top-level filters | Arrays for projectIDs, outcomes, providerIDs, modelIDs, actors, kinds, sources, tiers and resolutions. Optional text and future runID |
| order, pageSize, cursor | newest or oldest, 1–100 rows with default 50, cursor bound to revision and filter values |

Reject unknown keys, invalid date pairs and mismatched cursors. Attention accepts only project and text filters, ordered oldest first. Return asOf, zone, normalized filters, coverage, warnings, counts over all matches, stable event IDs, safe row fields, total match count and optional next cursor. A request for “yesterday” uses the user's calendar even if the CLI runs elsewhere. An attention response can identify the task and request age. The user opens the native app to see the full question and provide private information.

## Local exports

Export the full matching History snapshot at the current sort order via a save panel. No automatic sharing. CSV uses UTF-8, a header, quoted fields, escaped quotes and spreadsheet formula protection for untrusted values including leading whitespace and control characters. Markdown includes period, zone, coverage, row count and the three metrics followed by an escaped table. CSV uses a row per event with stable IDs so totals can be recomputed. Never insert aggregate rows into the data.

Allowed columns are event ID, local timestamp with offset, project, task ID, task title, outcome, reason category, actor, provider, model, attempt ID, question ID, resolution, reliable retry instant and safe reference. Exclude answer text, free-form notes, raw questions, paths, URLs containing credentials and CLI payloads. Inform the user that titles and project names are included. Cancel leaves no file. Write atomically and show actionable errors.
