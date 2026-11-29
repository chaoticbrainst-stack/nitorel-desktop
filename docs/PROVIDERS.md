# Provider contracts (original design)

This is the original design note. The implemented Nitorel contract is in [MCP integration](MCP-INTEGRATION.md); Obsidian, Todoist and Hermes were removed in 0.4.0.

Each adapter owns its authorization, normalization, error reporting and feature detection. UI state is independent of transport. No mock success in production.

## Common envelope
Request: { requestId, operation, arguments }.
Response: { requestId, ok, data?, error?: { code, message, retryable }, fetchedAt? }.
Return actual provider IDs; no speculative mutations; reflect success only after acknowledgement. Cancelled and failed operations must preserve draft text. Avoid polling while hidden. Show stale/offline timestamps. Never log secrets or raw note bodies.

## Tasks
list, create, update, complete, delete; optional project and priority fields. Provider capabilities govern controls. TickTick OR Todoist, not mirrored into each other.

## Planner
list by date range, create/update/delete event if supported; distinguish event and dated task; retain timezone and all-day semantics. No assumption that task APIs support calendar events.

## Vault
list/search/read/create/update Markdown; watch filesystem changes; reject paths escaping configured vault; atomic writes and revision conflict handling. Do not silently overwrite external edits.

## Dump/Habit
list/create/update/delete; habit check-in by local date; conversion must only remove a capture after successful destination write. Verify existing Nitorel interfaces before implementation.

## Hermes
submit, list jobs, inspect, cancel/retry where supported, approvals. Explicit user action before sending commands. No shell interpolation; job output treated as plain untrusted data.

## UI states
Disconnected, loading, empty, ready, stale, failed. Capability-gated actions; drafts survive failed saves. Theme colors supplied by shell adapter later.
