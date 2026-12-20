# Implementation tasks — Activity reports and open questions

**Planning baseline** · [Plan](plan.md) · [Specification](spec.md) · [Contracts](contracts/reporting.md) · [Verification](quickstart.md)

Checked boxes track implemented behavior and automated verification. T037 and T038 cover the hosted native controls and the checks recorded in quickstart.md. See the verification guide for the remaining manual checks and the plan for the consolidated file layout. P marks work that can proceed independently once its prerequisites are satisfied.

## Phase 1 — Setup

- [x] T001 [P] Build the nine-event reference fixture, fixed Cairo clock, old-state fixtures and fake attempts in Tests/MixHubCoreTests/ReportFixtures.swift. FR-011, SC-002
- [x] T002 [P] Verify the app test target in Package.swift and add an isolated workspace and report navigation harness in Tests/MixHubAppTests/ReportFixtures.swift. FR-001, SC-001

## Phase 2 — Foundation

- [x] T003 Write migration, idempotency, unknown-date, reset, corrupt-file and rollback tests in Tests/MixHubCoreTests/ReportPersistenceTests.swift. FR-011, FR-013, FR-014
- [x] T004 Define facts, snapshots, evidence, generation, questions, blocker states and history in Sources/MixHubCore/Models/ActivityEvent.swift, InformationRequest.swift, WorkItem.swift and HubState.swift. FR-002, FR-009, FR-011
- [x] T005 Add versioned migration, coverage start, undated snapshots and safe load failure handling in Sources/MixHubCore/Services/JSONStateRepository.swift and Sources/MixHubApp/State/HubStore.swift. FR-011, FR-014
- [x] T006 Implement deduplicated net-change recording and validated status transitions in Sources/MixHubCore/Services/ActivityRecorder.swift and HubWorkspaceEngine.swift. FR-002, FR-003, FR-014
- [x] T007 Centralize save-before-publish, generation checks and confirmed reset or clear flows in Sources/MixHubApp/State/HubStore.swift. Preserve open blockers and reject stale edits. FR-011, FR-013, FR-014
- [x] T008 Isolate history from temporary drafts in Sources/MixHubCore/Agent/AgentSession.swift and AgentClient.swift. Commit approved net changes against the original base through Sources/MixHubApp/State/HubStore.swift. FR-003, FR-013, FR-014

**Gate** — Old workspaces load safely, repeated events have one effect and discarded drafts cannot change history.

## Phase 3 — US1 · Completed work and date filters (P1)

- [x] T009 [P] [US1] Cover manual, newly created Done, approved, rejected, reopened, repeated, deleted and renamed items in Tests/MixHubCoreTests/CompletionHistoryTests.swift. FR-002, FR-003, FR-011, SC-002
- [x] T010 [P] [US1] Test every date preset, boundaries, daylight saving, overnight events, combined filters, sorting and unique counts in Tests/MixHubCoreTests/ReportQueryTests.swift. FR-004, FR-005, FR-006
- [x] T011 [US1] Implement local calendar bounds, stable filter keys and resolution semantics in Sources/MixHubCore/Models/ReportQuery.swift. FR-004, FR-005
- [x] T012 [US1] Implement snapshot projection, timeline, metrics, undated group and missing-source warnings in Sources/MixHubCore/Services/ReportService.swift. FR-005, FR-006, FR-011, FR-012
- [x] T013 [US1] Wire Mark done, result note and Reopen into Sources/MixHubApp/Views/TasksAndIdeasView.swift and ProjectDetailView.swift. Use the guarded store for queue refresh. FR-002, FR-003
- [x] T014 [US1] Add Reports routing and cancellable query updates in Sources/MixHubApp/Views/MainContentView.swift, Sources/MixHubApp/State/HubStore.swift and ReportStore.swift. Refresh on midnight and time zone changes. FR-001, FR-004
- [x] T015 [US1] Build shortcuts, multi-select filters, metric drill-down, grouped rows, reset and empty/error states in Sources/MixHubApp/Views/ReportsView.swift. FR-001, FR-004, FR-005, FR-006, FR-012
- [x] T016 [US1] Build full timeline, prior route, evidence labels and safe task links in Sources/MixHubApp/Views/ActivityDetailView.swift. Verify deleted targets and retained filters. FR-002, FR-011, FR-012

**Independent gate** — A Wednesday completion appears on Wednesday. Reopening and finishing twice yields two rows and one unique task. An older Done item stays undated.

## Phase 4 — US2 · Usage stops and planning holds (P1)

- [x] T017 [P] [US2] Test provider positives, generic advice, ambiguous throttling, auth, cancellations and missing timestamps in Tests/MixHubCoreTests/AgentFailureTests.swift. FR-007, FR-013
- [x] T018 [P] [US2] Test typed planner reasons, failover, no-op distributions and repeated or late attempts in Tests/MixHubCoreTests/UsageHistoryTests.swift. FR-007, FR-008, FR-014, SC-002
- [x] T019 [US2] Add attempt IDs and conservative typed classification to Sources/MixHubCore/Agent/AgentFailureClassifier.swift and AgentClient.swift before formatting errors. FR-007, FR-008
- [x] T020 [US2] Define Sources/MixHubCore/Protocols/AgentActivityRepository.swift and WorkOutcomeSource.swift. Implement serialized atomic local storage with generation checks in Sources/MixHubCore/Services/JSONAgentActivityRepository.swift. FR-008, FR-011, FR-013, FR-014
- [x] T021 [US2] Record sanitized standalone failures in Sources/MixHubApp/State/AgentChat.swift and ReportStore.swift. Merge by ID in Sources/MixHubCore/Services/ReportService.swift and handle incomplete sources. FR-007, FR-011, FR-014
- [x] T022 [US2] Return typed exclusions from Sources/MixHubCore/Services/QuotaScheduler.swift, record hold transitions in ActivityRecorder.swift and replace the generic reason in Sources/MixHubApp/Views/NightShiftView.swift. FR-007, FR-014
- [x] T023 [US2] Implement manual stop, explicit link, resolution, queue guards and optional requeue in Sources/MixHubCore/Services/HubWorkspaceEngine.swift and Sources/MixHubApp/State/HubStore.swift. FR-007, FR-008
- [x] T024 [US2] Add stop recording to Sources/MixHubApp/Views/TasksAndIdeasView.swift and progress, evidence, reset and next actions to ActivityDetailView.swift. Show Unknown when appropriate. FR-007, FR-008

**Independent gate** — One confirmed limit plus one timeout plus one reserve hold yields exactly one usage stop. A linked success on the next day closes the incident without erasing it.

## Phase 5 — US3 · Needs attention (P1)

- [x] T025 [P] [US3] Test duplicate questions, stale answers, empty input, withdrawal, deletion, queue bypass and private data in Tests/MixHubCoreTests/InformationRequestTests.swift. FR-009, FR-010, FR-013, SC-003
- [x] T026 [P] [US3] Test older open questions, sidebar counts, navigation and save failure recovery in Tests/MixHubAppTests/NeedsAttentionTests.swift. FR-001, FR-010, FR-014
- [x] T027 [US3] Enforce one active blocker, response validation, explicit destination and closure in Sources/MixHubCore/Services/HubWorkspaceEngine.swift and ActivityRecorder.swift. Revalidate scheduler eligibility. FR-009, FR-010, FR-014
- [x] T028 [US3] Stage input requests through Sources/MixHubCore/Agent/AgentTools.swift and AgentSession.swift. Reject generic status bypasses and protect answers from serialization. FR-009, FR-013
- [x] T029 [US3] Add request actions and blocked states to Sources/MixHubApp/Views/ProjectDetailView.swift and TasksAndIdeasView.swift. Disable direct queue controls for blocked tasks. FR-009
- [x] T030 [US3] Build all-date question list, local answer form, age, errors, withdrawal and queue choices in Sources/MixHubApp/Views/NeedsAttentionView.swift and Sources/MixHubApp/State/ReportStore.swift. FR-010, FR-013, SC-003
- [x] T031 [US3] Wire attention badge and navigation in Sources/MixHubApp/Views/MainContentView.swift, ReportsView.swift, MenuBarPopoverView.swift, ProjectDetailView.swift and NightShiftView.swift. FR-001, FR-006, FR-010

**Independent gate** — Answer an older question while History shows Today. The global count decreases once, the answer survives restart and no agent launches.

## Phase 6 — US4 · Exports and Agent queries (P2)

- [x] T032 [P] [US4] Test export parity, quoting, formula handling, cancellation and privacy in Tests/MixHubCoreTests/ReportExportTests.swift. FR-012, FR-013, SC-005
- [x] T033 [P] [US4] Test strict query validation, cursor expiry, redaction, pagination and zero writes in Tests/MixHubCoreTests/ReportToolTests.swift. FR-012, FR-013, SC-005
- [x] T034 [US4] Implement safe full-snapshot Markdown and CSV in Sources/MixHubCore/Services/ReportExporter.swift and the save panel in Sources/MixHubApp/Views/ReportsView.swift. FR-012, FR-013
- [x] T035 [US4] Supply a read-only sanitized snapshot through Sources/MixHubCore/Agent/AgentClient.swift, AgentTools.swift, MCPServer.swift and AgentSession.swift. Query the shared service without granting history edits. FR-012, FR-013, SC-005

**Independent gate** — The reference fixture produces the same rows and metrics across UI, tool pages and exports without exposing answers.

## Phase 7 — Release checks

- [x] T036 [P] Benchmark 10,000 events and stale-result cancellation in Tests/MixHubCoreTests/ReportPerformanceTests.swift. Record the 30-sample release P95 in specs/005-activity-reports/quickstart.md. SC-004
- [x] T037 [P] Exercise window sizing, keyboard navigation, accessibility and actual visible controls in Tests/MixHubAppTests/ReportsLayoutTests.swift. Verify the yesterday shortcut and cross-tab return. FR-001, SC-001
- [x] T038 Run swift build, swift test and all applicable cases in specs/005-activity-reports/quickstart.md. Record outcomes, unresolved checks and privacy verification there. SC-001, SC-002, SC-003, SC-004, SC-005
- [x] T039 Document verified behavior, limitations, reset and recovery in README.md. Check off only completed items in specs/005-activity-reports/tasks.md and review against spec.md. FR-011, FR-013, FR-014

## Dependencies and implementation strategy

Complete setup and foundation before changing live task behavior. Deliver US1 first. US2 and US3 can develop their tests independently against the foundation and US1 queries. Sequence changes to shared engine, Agent and store files. US4 depends on the settled report projection and privacy fixtures. Run release checks on each delivered subset, then the full suite.

Parallel test pairs are T009/T010 for US1, T017/T018 for US2, T025/T026 for US3 and T032/T033 for US4. See the verification guide for build results and the tested scope.

## Phase 8: Convergence

- [ ] T040 Complete a foreground accessibility walkthrough of Reports with VoiceOver and activate each shortcut from Project Detail, Night Shift and the menu bar in a disposable desktop session. The hosted tests cover sizing, the Yesterday control and retained selection per FR-001 and SC-001 (partial)
