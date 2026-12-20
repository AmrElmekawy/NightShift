# Feature Specification: Per-Provider Model Catalog & Concrete Model Routing

**Feature Branch**: `003-model-catalog-routing`

**Created**: 2026-12-20

**Status**: Approved

**Input**: User description: "If a user chooses Google (or Claude, ChatGPT/Codex, OpenCode) for a project, which specific model will it use? We need to manage models per subscription (e.g. Neon, Carbon, Hydrogen for Google; Opus, Sonnet, Haiku for Claude; Codex/GPT models; free OpenCode models), map them to High/Mid/Low tiers, let users pick a specific model per project, and show the exact routed model in Night Shift."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Manage Models per AI Subscription (Priority: P1)

As a developer using multiple subscriptions whose model lineups evolve rapidly, I want to see, enable/disable, add custom models, and set the default model per tier (`High`, `Mid`, `Low`) inside each AI subscription card (e.g. Claude → Opus / Sonnet / Haiku; Google → Gemini Neon / Carbon / Hydrogen; ChatGPT/Codex → GPT-5 / Codex / Mini; OpenCode → Qwen Coder / DeepSeek).

**Why this priority**: Without a concrete model catalog per subscription, `High / Mid / Low` tiers are abstract and cannot map to real CLI `--model` flags or user preferences.

**Independent Test**: Open **AI Subscriptions**, inspect pre-populated models for Claude, ChatGPT/Codex, Google/Gemini, and OpenCode Free, add a custom model to Google, set it as the default for `High` tier, and verify it persists and is chosen by `QuotaScheduler`.

**Acceptance Scenarios**:

1. **Given** an AI subscription (such as Google / Gemini or Claude), **When** the user views it in **AI Subscriptions**, **Then** all configured models for that provider are listed with their tier badge (`HIGH`/`MID`/`LOW`), CLI flag, default-for-tier star indicator, and enable/remove controls.
2. **Given** a provider with multiple models in the same tier (e.g. Google having multiple High models), **When** the user stars one model as default for `High`, **Then** only that model is marked default for `High` on that provider and subsequent Night Shift distributions pick it automatically.
3. **Given** a user wants to add a newly released model, **When** they add a custom model (name, optional CLI flag, tier), **Then** it appears immediately in that provider's catalog and in project model pickers.

---

### User Story 2 - Pin a Specific Model on a Project (Priority: P1)

As a developer configuring a project (e.g. `mgles al nour`), when I choose a preferred subscription (like Google / Gemini or Claude), I want a **Preferred Model** dropdown right beside it so I can either leave it on **Auto (Follows Project Tier)** or pin a specific model (e.g. `Gemini Neon`, `Gemini Carbon`, `Claude Opus`, `Claude Sonnet`).

**Why this priority**: Directly answers "if I choose Google for this project, which model will it actually run?"

**Independent Test**: Select a project in `ProjectDetailView`, choose `Google / Gemini` as Preferred Subscription and `Gemini Carbon` as Preferred Model, queue a task for Night Shift, run Auto-Distribute, and verify the task routes to `Google / Gemini · Gemini Carbon`.

**Acceptance Scenarios**:

1. **Given** a project with Preferred Subscription = `Google / Gemini` and Preferred Model = `Gemini Neon`, **When** `QuotaScheduler` distributes its queued tasks and Google is available above reserve, **Then** the task is assigned to `Google / Gemini` with `assignedModelName = "Gemini Neon"`.
2. **Given** a project's pinned Preferred Subscription is changed to another provider, **When** the previous `preferredModelID` does not belong to the new provider, **Then** `preferredModelID` automatically resets to `nil` (`Auto by Tier`).
3. **Given** a project with Preferred Subscription = `Google / Gemini` and Preferred Model = `Auto`, **When** a `Mid`-tier task runs, **Then** `QuotaScheduler` resolves Google's default enabled model for `.mid` (e.g. `Gemini Carbon`).

---

### User Story 3 - Display Concrete Model Everywhere Tasks Are Routed (Priority: P2)

As a developer reviewing my Overview, Project Tasks, or Night Shift Plan, I want to see the **exact assigned model** (`Claude · Opus`, `Google · Gemini Neon`, `OpenCode · Qwen 2.5 Coder`) — including the Cross-Model Reviewer's model — rather than only the vendor name.

**Why this priority**: Makes the orchestrator transparent and directly actionable before sleeping.

**Independent Test**: Run `Auto-Distribute Models` and verify `SchedulingDecision` and `WorkItem` populate both `assignedProviderID` and `assignedModelID` / `assignedModelName` (plus reviewer model name).

### Edge Cases

- What if a user loads an existing v0.1/v0.2 `state.json` where `AIProvider` has no `availableModels` field and `Project`/`WorkItem` have no model fields? Decoding MUST hydrate default models via `AIModelCatalog.defaultModels(for:)` and default new optional fields to `nil` with zero data loss.
- What if a user disables the pinned model or its provider enters cooldown with Auto-Failover enabled? `QuotaScheduler` MUST fall back cleanly to the next eligible provider and resolve that fallback provider's default model for the task's tier.
- What if a provider supports a tier but has no enabled model explicitly matching that exact tier? `AIProvider.defaultModel(for:)` MUST gracefully fall back to the closest enabled model on that provider rather than crashing.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST define `AIModel` and `AIModelCatalog` in `MixHubCore` with realistic defaults per `AIProviderKind` (`Claude`: Opus / Sonnet / Haiku; `Google / Gemini`: Gemini Neon / Gemini Carbon / Gemini Hydrogen / Gemini 2.5 Pro / Gemini 2.5 Flash; `ChatGPT / Codex`: GPT-5 / Codex / GPT-5 Mini; `OpenCode Free`: Qwen 2.5 Coder / DeepSeek R1 Free / Llama 3.3).
- **FR-002**: `AIProvider` MUST store `availableModels: [AIModel]` with backward-compatible decoding and helpers `defaultModel(for tier:)` and `model(for id:)`.
- **FR-003**: `Project` MUST store optional `preferredModelID: String?`, and `WorkItem` MUST store optional `assignedModelID: String?` and `assignedModelName: String?`, all backward-compatibly decoded.
- **FR-004**: `QuotaScheduler` MUST resolve the concrete `AIModel` (honoring `project.preferredModelID` when eligible, otherwise provider's `defaultModel(for: item.tier)`) and record `modelID`, `modelName`, and `reviewerModelName` in `SchedulingDecision`.
- **FR-005**: `HubWorkspaceEngine` MUST support `addModel`, `removeModel`, `toggleModelEnabled`, `setDefaultModelForTier`, and `updateProjectPreferredModel`.
- **FR-006**: `SubscriptionsView`, `ProjectDetailView`, `ProjectsView` (Add Project), `DashboardOverviewView`, and `NightShiftView` MUST expose model management, project model selection, and exact assigned model labels.

## Success Criteria *(mandatory)*

- **SC-001**: Users can view, customize, add, and switch default models per tier for every subscription directly in **AI Subscriptions**.
- **SC-002**: Selecting a provider on any project immediately exposes its models in a **Preferred Model** picker.
- **SC-003**: All unit tests (including concrete model resolution, pinned project model failover, custom model addition, and v0.2 JSON backward compatibility) pass under Swift 6 with zero warnings.
