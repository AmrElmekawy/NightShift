---
description: "Task list for 003-model-catalog-routing implementation"
---

# Tasks: Per-Provider Model Catalog & Concrete Model Routing

## Phase 1: Core Models & Catalog (`MixHubCore`)

- [x] T001 Create `AIModel` and `AIModelCatalog` defaults (Claude Opus/Sonnet/Haiku, Google Neon/Carbon/Hydrogen/Pro/Flash, ChatGPT/Codex, OpenCode Free) in `Sources/MixHubCore/Models/AIModel.swift`
- [x] T002 Update `AIProvider` in `Sources/MixHubCore/Models/AIProvider.swift` with `availableModels`, `defaultModel(for:)`, `model(for:)`, and backward-compatible decoding
- [x] T003 Update `Project` and `WorkItem` models with `preferredModelID`, `assignedModelID`, and `assignedModelName` (backward-compatible decoding)

## Phase 2: Scheduling & Workspace Engine (`MixHubCore`)

- [x] T004 Update `QuotaScheduler` in `Sources/MixHubCore/Services/QuotaScheduler.swift` to resolve exact builder & reviewer models (honoring `project.preferredModelID` with automatic failover)
- [x] T005 Extend `HubWorkspaceEngine` in `Sources/MixHubCore/Services/HubWorkspaceEngine.swift` with `addModel`, `removeModel`, `toggleModelEnabled`, `setDefaultModelForTier`, and `updateProjectPreferredModel`

## Phase 3: Native macOS UI (`MixHubApp`)

- [x] T006 Update `HubStore` in `Sources/MixHubApp/State/HubStore.swift` to expose model CRUD, project model selection, and reviewer model display
- [x] T007 Add interactive **Models & Tier Mapping** manager (+ Add Custom Model) to `Sources/MixHubApp/Views/SubscriptionsView.swift`
- [x] T008 Add **Preferred Model** picker to `ProjectDetailView.swift` and `ProjectsView.swift`, and display concrete `Provider · Model` labels in `DashboardOverviewView.swift`, `NightShiftView.swift`, and `ProjectDetailView.swift`

## Phase 4: Tests & Verification

- [x] T009 Write tests in `Tests/MixHubCoreTests/ModelCatalogRoutingTests.swift` covering default catalogs, custom models, pinned project model routing, failover to fallback model, and v0.2 JSON backward compatibility
- [x] T010 Run `swift build`, `swift test`, smoke-test `MixHubApp`, update tasks, and push to GitHub
