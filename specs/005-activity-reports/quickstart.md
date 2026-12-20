# Verification guide — Activity reports

## Review the design now

Open [report-preview.html](report-preview.html) in a browser. It runs offline against fictional records, with the sample calendar fixed to 20 December 2026. No MixHub data is loaded. The sample demonstrates filters and local resolution only. Reload to reset it.

## Reference events

All times below use Cairo local time. The preview uses this fixture. Current state is evaluated at the end of 20 December.

| Date and time | ID | Project | Event | Expected meaning |
|---|---|---|---|---|
| Dec 10, 11:00 | Q0 | Store | Invoice template needs a decision | Older open question |
| Dec 19, 09:15 | C1 | Store | Checkout rounding marked done manually | One completed task |
| Dec 19, 12:30 | Q1 | Delivery | Pickup radius requested | Open question |
| Dec 19, 21:00 | H1 | Store | Search tests held at reserve | No execution attempt |
| Dec 19, 23:40 | A1 | Delivery | Codex usage exhausted during map tests | Stopped yesterday, resolved today |
| Dec 20, 00:15 | C2 | Delivery | Same map tests marked done with linked resolution | Completion today, original stop retained |
| Dec 20, 08:05 | A2 | Unlinked | Claude Code usage exhausted, reset unknown | One open standalone stop |
| Dec 20, 08:40 | F1 | Store | Catalog refresh timed out | Failure only |
| Dec 20, 10:10 | C3 | Store | Release checklist marked done via approved proposal | Task state change, no code-execution claim |

| History filter | Events | Tasks completed | Usage stops | Questions raised | Open questions now |
|---|---:|---:|---:|---:|---:|
| Last 7 days | 8 | 3 | 2 | 1 | 2 |
| Yesterday | 4 | 1 | 1 | 1 | 2 |
| Today | 4 | 2 | 1 | 0 | 2 |
| Yesterday + Delivery | 2 | 0 | 1 | 1 | 2 |
| Last 7 days + Usage stops + Codex | 1 | 0 | 1 | 0 | 2 |
| All recorded dates | 9 | 3 | 2 | 2 | 2 |

C2 closes A1 via its related attempt ID in the completion event. There is no additional resolution row in this fixture. A standalone manual resolution without completion creates its own row.

## Implementation checks

Run **swift build** and **swift test** from the repository root. Use a disposable workspace, fake provider results and an injected clock. Launch **swift run MixHubApp** for visual checks after implementation.

1. **Migration.** Load v1 and v2 states containing Done items. Verify separate undated snapshots, zero fabricated dates and no duplicates after two launches. Simulate invalid JSON and a failed atomic write. Preserve original bytes and show recovery guidance.
2. **Transitions.** Complete a queued task, save Done again, reopen, finish again, rename then delete it. Expect one distinct task, two completion rows, a reopening and preserved historical names. Confirm no stale queue assignment.
3. **Approval.** Compare a discarded draft, an outdated draft, a failed save and a final approved two-task change. Only the approved pair adds completions. A draft that changes status and changes it back adds none.
4. **Calendar.** Place events just before, on and just after both boundaries. Check a one-day range, reversed range, year boundary, a 23-hour and a 25-hour local day, zone change, and an overnight run. The same instant belongs to exactly one local date per zone.
5. **Usage.** Replay each provider fixture twice. Check temporary throttling, authentication, timeout, cancellation, generic advice and unknown reset. Repeated distributions at reserve produce one hold, no usage stops. Verify failover preserves the first actual stop.
6. **Questions.** Open Q0 outside the range, reject empty input, simulate a stale answer, then answer once and queue. Verify the badge falls to one and Q0 remains in its original period. Repeat with withdrawal, task deletion, project deletion and denied queue bypass via MCP.
7. **Parity and privacy.** Compare full membership across UI, paginated tool, Markdown and CSV. Seed a private answer, absolute path, token-like diagnostic and formula-like title. Assert no sensitive fixture string in exports, tool output or temporary agent state and no executable CSV formula. Test cancelled save.
8. **Native UI.** At 1020 × 660 and 1160 × 740, enter Reports from sidebar, Project Detail, Night Shift and menu bar. Verify keyboard traversal, VoiceOver labels, empty states, text wrapping, retained History filters and a visible sidebar after switching tabs.
9. **Performance.** In release mode seed 10,000 events. Warm once, run 30 filter changes, sort elapsed times and record the 29th smallest value as nearest-rank P95. Target ≤200 ms. Verify older queries cannot replace newer results.
10. **Recovery.** Simulate a corrupt standalone file, duplicate callback, overdue reset, late callback after reset and a partial export. Verify visible warnings, no cross-workspace data, no automatic rerun and no partial output.

## Results on 20 December 2026

The native project built successfully. Swift Testing passed 49 tests in debug and 50 in release across 10 suites. The extra release test exercises filter changes in a hosted macOS window. SwiftPM used project-local caches with sandboxing disabled for the build process because its user-level caches were unavailable.

| Check | Result |
|---|---|
| Persistence and approval | Passed v1 and v2 upgrades, repeated loads, undated snapshots, malformed file preservation, rollback, stale proposals, approval of two completions and net-zero draft changes. |
| Date and totals | All six Cairo reference selections matched. Relaunch checks covered Last 7, Yesterday, Today and All. Tests include midnight, New Year, 23-hour and 25-hour days, changed zones, sorting and combined filters. |
| Stops and planning | Fake Codex and Claude executables returned structured errors and reset timestamps. Tests distinguish disabled providers, reserve, session cap, capacity, cooldown, throttling and unclassified failures. Verified duplicate and stale callbacks, explicit linking, completion after a stop and requeue. |
| Attention | Open, answer, withdraw, delete, orphan, reject stale or blank input, save locally and reload passed. Queue guards and Agent proposal checks passed. |
| Privacy and export | Compared all event IDs and a filtered Delivery and Codex subset across query, tool and both export formats. Tested cursor rejection, CSV formulas, private answers, notes, questions, paths, token-like text, cancelled destinations and write errors. |
| Native window | AppKit hosted the SwiftUI views with an isolated workspace. Checked minimum measurement and both 1020 × 660 and 1160 × 740 dashboard sizes. Inspected empty and populated renders. Verified the visible Yesterday control, accessibility label, ⌘Y action and retained period across navigation. |
| Storage recovery | Exercised a damaged workspace, unreadable standalone file, retry, clearing with active blockers, generation isolation and failed-save rollback. |
| Release benchmark | One warm-up, 30 changes and the 29th smallest result. For 10,000 rows, query P95 was **35.41 ms** and filter change through the hosted view update was **97.00 ms**. Both met the 200 ms target. The UI measurement waits for export to become available for the new result, then refreshes the view. It does not measure physical display latency. |

Reproduce the release run with `swift test -c release --no-parallel`. The tests use temporary workspaces. No live provider account was used, no quota was intentionally exhausted, and the installed app was not replaced. Full VoiceOver traversal and clicking every shortcut in a foreground desktop session remain manual checks. The offscreen window test avoids launching a second copy of MixHub.
