# Turn lifecycle

The app retains a base HubState, a user-selected optional folder, and short in-memory conversation history. The server mutates an isolated copy. Each successful write adds a locally generated review entry and recomputes routing. A proposal includes the resulting state and reviewer maps. Approval compares the base with live state and saves once before publishing. Discard, expiry, errors and cancellation leave live state alone.
