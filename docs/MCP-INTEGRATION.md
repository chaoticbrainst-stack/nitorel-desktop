# Nitorel Desktop MCP integration

Canonical endpoint: https://mcp.nitorel.com/mcp
Canonical server: https://github.com/chaoticbrainst-stack/nitorel/tree/main/workers/mcp

Use the existing OAuth authorization server, dynamic client registration and PKCE. Desktop is a distinct public client, not the ChatGPT connector; never copy another client's access token or browser cookies. Launch authorization in the system browser, validate state and redirect URI, store refresh tokens in the OS keyring, and implement sign-out/revocation. No tokens in Git, QML logs or command arguments.

## Current tools
- get_account
- list_planner_entries (read-only, max 62 days)
- search_nitorel, read_article, read_concept

Planner integration can use structuredContent.entries. Keep TickTick dated tasks distinguishable from Weekcrumb entries. Do not mirror records into another provider automatically.

## Missing server tools
- Habit summary/read and explicit check-in, backed by existing Habit Worker validation and sync semantics.
- Dump list/read/create/update/delete, after locating and verifying the actual Dump Worker API.
- Planner mutations, after verifying the canonical writer and its authorization.

Existing MCP server README requires narrow service endpoints and separate approval for write endpoints. Do not forward broad credentials to arbitrary origins, bypass account isolation, or expose direct R2 access. Add server-side tests for anonymous/expired token rejection, cross-account isolation, input limits, write authorization, idempotency and revocation before release.

## Implementation sequence
1. Desktop OAuth/MCP transport with account and planner read-only validation.
2. Separate server PR for Habit read endpoint and tests.
3. Dump contract verification and read endpoint.
4. Explicit approval and tests for mutation endpoints.
5. Native UI integration; offline errors preserve drafts.

This document records the contract only. No new server endpoints deployed and no desktop OAuth session established.
