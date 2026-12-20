# Implementation Plan: Per-Provider Model Catalog & Concrete Model Routing

**Branch**: `003-model-catalog-routing` | **Date**: 2026-12-20 | **Spec**: [spec.md](./spec.md)

## Summary

Introduce first-class `AIModel` entries per `AIProvider` (with defaults for Claude, ChatGPT/Codex, Google/Gemini including Neon/Carbon/Hydrogen, and OpenCode Free), allow full model management inside **AI Subscriptions**, add a **Preferred Model** picker to Projects, and upgrade `QuotaScheduler` to resolve and display concrete builder & reviewer models across Overview, Project Detail, and Night Shift views—while preserving 100% backward compatibility with existing saved `state.json` workspaces.

## Technical Context

- **Language**: Swift 6.0+ (macOS 14.0+, SwiftPM)
- **Dependencies**: Standard Apple frameworks only.
- **Persistence**: Backward-compatible JSON decoding (`decodeIfPresent` + automatic `AIModelCatalog` hydration on legacy providers).

## Source Code Changes

```text
Sources/
├── MixHubCore/
│   ├── Models/
│   │   ├── AIModel.swift                # NEW: AIModel + AIModelCatalog defaults per provider
│   │   ├── AIProvider.swift             # UPDATED: availableModels + defaultModel(for:) + backward-compat Decodable
│   │   ├── Project.swift                # UPDATED: preferredModelID + backward-compat Decodable
│   │   └── WorkItem.swift               # UPDATED: assignedModelID, assignedModelName + backward-compat Decodable
│   └── Services/
│       ├── QuotaScheduler.swift         # UPDATED: resolve concrete model & reviewer model in SchedulingDecision
│       └── HubWorkspaceEngine.swift     # UPDATED: model catalog CRUD + updateProjectPreferredModel
└── MixHubApp/
    ├── State/
    │   └── HubStore.swift               # UPDATED: expose model catalog & project model actions + reviewer model map
    └── Views/
        ├── SubscriptionsView.swift      # UPDATED: Models & Tier Mapping section + Add Custom Model inline form
        ├── ProjectDetailView.swift      # UPDATED: Preferred Model picker + show exact assigned model on task rows
        ├── ProjectsView.swift           # UPDATED: Preferred Model picker in Add Project sheet
        ├── DashboardOverviewView.swift  # UPDATED: Show Provider · Model badge in Tonight's Night Shift Plan
        └── NightShiftView.swift         # UPDATED: Show Builder (Provider · Model) and Reviewer (Provider · Model)
Tests/
└── MixHubCoreTests/
    └── ModelCatalogRoutingTests.swift   # NEW: Unit tests for catalog CRUD, pinned model routing, failover, and v0.2 JSON migration
```
