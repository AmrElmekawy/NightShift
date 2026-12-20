# Feature Specification: Live Night Shift Execution Runner

**Feature Branch**: `006-night-shift-runner`

**Created**: 2026-12-20

**Status**: Approved

**Input**: User description: "Force-start Night Shift for a chosen duration (e.g. 15 minutes) so MixHub executes queued project tasks in isolated git worktrees using local AI CLIs (Codex / Claude Code), shows live In Progress tasks and Ready to Review results in the Night Shift tab, and records verified outcomes and usage stops into Feature 005 Reports."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Force-Start Night Shift & Watch Tasks Run Live (Priority: P1)

As a developer, I want to click **Run Night Shift Now** in the **Night Shift** tab with a chosen duration cap (`15 min`, `30 min`, `1 hr`, `Until Done`) so MixHub immediately starts executing my prioritized queued tasks sequentially in isolated git worktrees, shows the currently running task under **In Progress** with live elapsed time, provider/model badge, branch name, and log preview, and stops cleanly when the timer expires or I click **Stop Session**.

**Why this priority**: Turns Night Shift from a static planner into a working autonomous orchestrator that can be tested in a real 15-minute window.

**Independent Test**: Queue 2+ tasks on a git repo with a fake or real `NightShiftWorker`, start a timed session, observe the active task move `queuedForNightShift → inProgress → readyForReview`, and confirm `main` in the repo stays untouched while commits exist on the isolated `mixhub/...` worktree branch.

---

### User Story 2 - Review Completed Worktrees & Record Verified Outcomes in Reports (Priority: P1)

As a developer returning after a Night Shift run, I want to see finished tasks under **Ready to Review** in the **Night Shift** tab showing the git branch, diff stat, commit count, test/summary note, and one-click actions (**Approve & Mark Done**, **Merge to Main & Done**, or **Discard Worktree**), with verified completion recorded directly into **Reports → History**.

**Why this priority**: Keeps humans in control of merging while connecting real runner execution to Feature 005's Activity Reports.

**Independent Test**: Complete a task via `NightShiftRunner`, verify its `NightShiftRunRecord` captures branch, worktree path, commits, and diff stat, then invoke **Approve & Mark Done** (or **Merge & Mark Done**) and verify the task transitions to `.done`, `ActivityRecorder` logs a `.completed` event with evidence note, and the temporary worktree is cleaned up cleanly.

---

### User Story 3 - Usage Exhaustion Capture, Auto-Cooldown & Failover (Priority: P2)

As a developer with multiple subscriptions, if a worker hits a confirmed usage exhaustion error during Night Shift, I want MixHub to classify it via `AgentFailure.classify`, place that provider into cooldown, record a `.usageStopped` event in **Reports**, and automatically re-route remaining queued tasks to the next eligible subscription when Auto-Failover is enabled.

**Why this priority**: Directly fulfills MixHub's core value proposition of resilient multi-subscription orchestration.

**Independent Test**: Simulate a structured `usage_limit_reached` worker failure on Provider A with Auto-Failover enabled, verify Provider A enters cooldown, a `.usageStopped` event is recorded, and the task fails over to Provider B (or transitions cleanly to `.waitingForQuota` if no fallback exists).

### Edge Cases

- What if a queued task has no project or its project has no attached local git repository? Skip it cleanly with a clear status note without crashing the session.
- What if the user clicks **Stop Session** mid-task? Terminate the active CLI worker reliably (`SIGTERM` → grace → `SIGKILL`), return the interrupted task from `.inProgress` back to `.queuedForNightShift`, preserve or clean the worktree, and record a `.cancelled` event.
- What if the 15-minute session cap expires while a task is running? Finish gracefully or stop when the deadline hits so Night Shift never runs indefinitely past the user's chosen cap.
- What if the Mac tries to sleep while Night Shift is running? Hold a `caffeinate -i` guard process for the lifetime of the active session and terminate it cleanly when the session stops.

## Requirements *(mandatory)*

- **FR-001**: Define `NightShiftRunRecord`, `NightShiftSessionStatus`, `NightShiftDuration`, `NightShiftWorker` (`Sendable` protocol), `GitWorktreeManager`, and `LocalCLINightShiftWorker` in `MixHubCore/Runner/`.
- **FR-002**: `GitWorktreeManager` MUST create isolated worktrees under `~/Library/Application Support/MixHub/worktrees/` on branch `mixhub/<slug>-<shortid>` from `HEAD`, inspect commits & `git diff --stat`, support fast-forward/merge into the source repo on explicit user action, and remove worktrees cleanly.
- **FR-003**: `LocalCLINightShiftWorker` MUST execute `codex exec` (`--sandbox workspace-write --full-auto`) or `claude -p` (`--permission-mode acceptEdits --max-turns 20 --output-format json`) inside the worktree directory with optional `--model <flag>`, per-task timeout, reliable termination, and structured `AgentFailure` classification.
- **FR-004**: `HubState` MUST persist `runRecords: [UUID: NightShiftRunRecord]` backward-compatibly (`decodeIfPresent ?? [:]`) so **Ready to Review** results survive app relaunch.
- **FR-005**: `NightShiftView` MUST provide a **Force Start Night Shift** control bar (`15 min`, `30 min`, `1 hr`, `Until Done`), live countdown/elapsed timer, **Stop Session** button, and 3 clear sections: **In Progress**, **Ready to Review** (with diff summary + Approve/Merge/Discard actions), and **Queued Next**.
- **FR-006**: `MainContentView` sidebar and `MenuBarPopoverView` MUST show live running status while a Night Shift session is active.
- **FR-007**: Runner completions, usage stops, failures, and cancellations MUST integrate cleanly with Feature 005 (`ActivityRecorder`, `ReportStore`, and `ReportsView`).

## Success Criteria *(mandatory)*

- **SC-001**: `swift build` and `swift test` pass 100% under Swift 6 with zero warnings.
- **SC-002**: Automated unit tests cover `GitWorktreeManager` (create, commit detection, diff stat, merge, cleanup), `LocalCLINightShiftWorker` argument & failure handling, and full session execution with failover and timeout.
- **SC-003**: A real live end-to-end test on `/Users/amr_elmekawy/AndroidStudioProjects/MixHubSandbox` discovers 20 tasks via `LocalProjectScanner`, executes real queued tasks in isolated worktrees via local CLI, verifies passing `swift test` on the task branch, and records verified results cleanly.
