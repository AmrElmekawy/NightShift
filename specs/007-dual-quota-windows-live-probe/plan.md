# Implementation Plan: Dual 5-Hour & Weekly Quota Windows + Live Codex Probe

**Branch**: `007-dual-quota-windows-live-probe` | **Date**: 2026-12-20 | **Spec**: [spec.md](./spec.md)

## Summary

Extend `QuotaSnapshot` with an optional `sessionWindow: QuotaWindow?` (defaulting to a 5-hour rolling window on paid starter providers and backward-compatibly decoded from existing JSON), enforce 5-hour exhaustion in `AIProvider.isAvailableForScheduling` and `WasteUrgency.sessionLimited`, implement a real `CodexQuotaProbe` conforming to `QuotaProbe` using `codex app-server`'s `account/rateLimits/read`, and surface both 5-hour and weekly fuel gauges across Overview, Subscriptions, and the Menu Bar popover.

## Source Code Changes

```text
Sources/
├── MixHubCore/
│   ├── Models/
│   │   ├── QuotaSnapshot.swift          # UPDATED: QuotaWindow, sessionWindow, WasteUrgency.sessionLimited, backward-compat Decodable
│   │   └── AIProvider.swift             # UPDATED: block scheduling while sessionWindow is exhausted
│   └── Services/
│       ├── CodexQuotaProbe.swift        # NEW: Live QuotaProbe via official `codex app-server` account/rateLimits/read
│       ├── HubWorkspaceEngine.swift     # UPDATED: setProviderSessionRemaining, applyLiveQuotaSnapshot
│       └── SeedData.swift               # UPDATED: include starter 5-hour sessionWindow on paid providers
└── MixHubApp/
    ├── Components/
    │   └── BadgesAndGauges.swift        # UPDATED: SessionQuotaBar, minute-precision ResetFormatter, sessionLimited color
    ├── State/
    │   └── HubStore.swift               # UPDATED: refreshLiveQuotas() + auto-probe on launch + updateProviderSessionRemaining
    └── Views/
        ├── DashboardOverviewView.swift  # UPDATED: dual 5h + Weekly gauges on provider cards + Refresh button
        ├── SubscriptionsView.swift      # UPDATED: 5h + Weekly gauges, 5h slider, Refresh Live Quotas button
        └── MenuBarPopoverView.swift     # UPDATED: compact 5h + Weekly display per subscription
Tests/
└── MixHubCoreTests/
    └── DualQuotaProbeTests.swift        # NEW: 5h exhaustion scheduling/failover, reset recovery, Codex JSON parser, backward compat
```
