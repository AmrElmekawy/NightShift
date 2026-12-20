# Tasks — MixHub Agent

## Phase 1 — Setup
- [x] T001 Define turn and transport contracts in specs/004-mcp-agent/contracts/mcp.md

## Phase 2 — Foundation
- [x] T002 Implement isolated proposals and approval checks in Sources/MixHubCore/Agent/AgentSession.swift

## Phase 3 — US1 · Ask a read-only question
- [x] T003 [P] [US1] Test negotiation and reads in Tests/MixHubCoreTests/AgentTests.swift
- [x] T004 [US1] Wire stdio and workspace tools in Sources/MixHubCore/Agent/MCPServer.swift and Sources/MixHubApp/MixHubApp.swift
- [x] T005 [US1] Connect local clients in Sources/MixHubCore/Agent/AgentClient.swift and show chat in Sources/MixHubApp/Views/AgentView.swift

## Phase 4 — US2 · Queue findings and verify atomic approval
- [x] T006 [P] [US2] Test scan, queue and stale approvals in Tests/MixHubCoreTests/AgentTests.swift
- [x] T007 [US2] Implement project, scan, suggestion and item commands in Sources/MixHubCore/Agent/AgentSession.swift
- [x] T008 [US2] Add review and persistence to Sources/MixHubApp/State/HubStore.swift and Sources/MixHubApp/Views/AgentView.swift

## Phase 5 — US3 · Plan and verify model routing
- [x] T009 [P] [US3] Test controls and reset in Tests/MixHubCoreTests/AgentTests.swift
- [x] T010 [US3] Add provider, model and planner tools to Sources/MixHubCore/Agent/AgentSession.swift

## Phase 6 — Polish
- [x] T011 Verify swift build, swift test, stdio and document usage in README.md

- [x] T012 [US1] Fix the blank split view after selecting Agent in Sources/MixHubApp/Views/AgentView.swift. Check minimum sizing in Tests/MixHubAppTests/AgentLayoutTests.swift and verify Overview → Agent → Overview → Agent with an unsent prompt on macOS.

## Dependencies and implementation strategy
Start with isolated state and the read-only MVP. Add work management, then routing. Per story, transport, scanner and routing tests can each run in parallel with their corresponding UI work. Verify all three together before handoff.
