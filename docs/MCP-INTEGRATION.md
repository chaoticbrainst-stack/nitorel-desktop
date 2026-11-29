# Nitorel account integration

The desktop connects to `https://mcp.nitorel.com/mcp` using its own public OAuth client, a loopback callback, PKCE and explicit consent. The access token, refresh token and returned scopes are stored in Secret Service. Token refreshes are serialized locally.

The desktop calls `tools/list` to show operations advertised by the connected environment. It uses `get_account` for the account and `list_habits` for daily progress. Existing Nitorel browser-session APIs keep their Origin and cookie checks.

## Desktop write contracts

| Tool | Requirements | Receipt |
| --- | --- | --- |
| `check_in_habit` | Advertised tool and explicit `habit:write` scope. Inputs are `date`, `habit_id`, `value`, and `operation_id`. | A matching `operation_id` followed by a fresh read |
| `get_dump_inbox` | Advertised tool and explicit `dump:read` scope. Optional inputs are `list` (empty selects the Inbox: notes without a `[[list]]` link) and `limit`. | `count` and `items` for the selected scope, plus the account's `lists` and `tags` |
| `capture_dump_note` | Advertised tool and explicit `dump:write` scope. Inputs are `text`, `list`, `tags`, and `operation_id`. | A durable record ID and matching `operation_id` |

These tool names and write inputs define the desktop contract pending server implementation. The available server revisions examined for this checkout did not establish that these tools and OAuth write permissions were live. A deployable implementation must verify scoped consent and the authenticated user in the Worker, maintain idempotency within that account, and reuse the existing Habit CAS and Dump CAS pointer and immutable snapshots. The desktop reports unavailable capabilities and refreshes from the provider after acknowledged writes.

Calendar uses Google Calendar and iCloud CalDAV independently of the Nitorel account.
