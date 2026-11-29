# Nitorel account integration

The desktop connects to `https://mcp.nitorel.com/mcp` using its own public OAuth client, a loopback callback, PKCE and explicit consent. The access token, refresh token and returned scopes are stored in Secret Service. Token refreshes are serialized locally.

The desktop calls `tools/list` and enables each module only when its tools are advertised and, for writes, the matching scope was granted. Existing Nitorel browser-session APIs keep their Origin and cookie checks.

## Tools the desktop uses

| Module | Tool | Scope | Inputs | Result |
| --- | --- | --- | --- | --- |
| Account | `get_account` | sign-in | none | account name |
| Habit | `list_habits` | sign-in | `date` | habits with `progress` and `target` |
| Habit | `check_in_habit` | `habit:write` | `date`, `habit_id`, `action`, `expected_progress`, `operation_id` | matching `operation_id`, then a fresh read |
| Dump | `get_dump_inbox` | `dump:read` | optional `list` (empty is the Inbox: notes without a `[[list]]` link) and `limit` | `count` and `items` for that scope, plus `lists` and `tags` |
| Dump | `capture_dump_note` | `dump:write` | `text`, `list`, `tags`, `operation_id` | record `id` and matching `operation_id` |
| Planner | `list_planner_entries` | sign-in | `from`, `to` (up to 62 days) | `entries` with `id`, `title`, `date`, `time`, `completed` |
| Marks | `list_marks` | `marks:read` | `view` (`inbox`, `read_later`, `favorites`, `all`), optional `collection_id`, `query`, `limit` | `count`, `items`, `collections` |
| Marks | `save_mark` | `marks:write` | `url`, optional `title`, `note`, `tags`, `collection_id`, `operation_id` | `id`, `operation_id`, `replayed`, `existing` (an existing URL moves to the inbox instead of duplicating) |
| Marks | `update_mark` | `marks:write` | `id`, any of `inbox`, `read`, `read_later`, `favorite`, `archived`, `operation_id` | `id`, `operation_id`, `replayed` |
| Daily note | `get_daily_note` | `marks:read` | `date` | `id`, `body`, `updatedAt` |
| Daily note | `save_daily_note` | `marks:write` | `date`, `body`, `expected_updated_at`, `operation_id` | `status: "saved"` with the new `updatedAt`, or `status: "conflict"` with the Marks copy |

## Daily note in Marks

Each day's note is one Marks bookmark with the address `https://marks.nitorel.com/app?daily=YYYY-MM-DD`, the title `Günlük not · YYYY-MM-DD`, the tag `günlük` and the note text in the bookmark note. Every save puts it in the Marks inbox (Gelen Kutusu). Saves are compare-and-set on `updatedAt`: when the note changed in Marks after the desktop loaded it, the desktop keeps the draft and offers to take the Marks copy or save over it.

## Server side

- Auth Worker (`nitorel` repository): scopes `marks:read` and `marks:write` with consent text, and `/api/mcp/marks/{read,write}-context` that require the scope and recorded consent.
- MCP Worker (`nitorel` repository): the five Marks tools above, forwarding the bearer through the `MARKS_SERVICE` binding to `nitorel-marks-api`.
- Marks API Worker (`nitorelmarks` repository): bearer routes under `/api/marks/mcp/*` that check the scope with the auth context endpoint, write through the D1 revision check with retries, and record `operation_id` results for idempotent retries. New bookmarks follow the Marks free-plan cap; the auth write context reports Nitorel Pro (`pro: true`) because a bearer request has no session cookie for `/api/entitlement`. At the cap the desktop explains that Nitorel Pro removes the limit.

Deploy order: auth Worker, then the Marks API Worker with its D1 migration, then the MCP Worker. The desktop shows each Marks feature only after the tools are advertised.

Calendar uses Google Calendar and iCloud CalDAV independently of the Nitorel account. Tasks use the TickTick CLI.
