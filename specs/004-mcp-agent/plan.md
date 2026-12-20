# Implementation Plan — MixHub Agent

## Summary
Host a turn-scoped MCP server in the existing executable. Feed the selected CLI a prompt over stdin and a temporary MCP configuration. Use a private directory with a snapshot and a draft, never a second writer to the live repository. Use the same engine for UI and agent mutations.

## Technical Context
macOS 14, Swift 6, Foundation Process, SwiftUI, Swift Testing. No new dependencies or persisted schema. Temporary state uses Codable with native date precision. Commit via StateRepository after checking the original snapshot against the active store.

## Constitution Check
Before and after design, domain logic stays in MixHubCore. A Sendable agent client isolates CLI interaction. User-initiated provider requests only, no relay or credentials in app state. No code execution or destructive git tools. Local checks use fixtures. Spec and tests accompany the implementation.

## Project Structure
- Sources/MixHubCore/Agent contains the session, MCP tool catalog, dispatcher and CLI adapter.
- Sources/MixHubApp contains the headless entry switch, shared store and AgentView.
- Tests/MixHubCoreTests covers transport, proposals and routing.
- See data-model.md, research.md, contracts/mcp.md and quickstart.md here.

## Complexity Tracking
No exceptions.
