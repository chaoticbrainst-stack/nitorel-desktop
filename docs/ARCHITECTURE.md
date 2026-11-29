# Architecture decision record — discovery gate

No production architecture selected yet. A previous experimental plugin proved local vault access and standalone Quickshell windows, but native plugin window loading was not verified. Do not reuse that implementation blindly.

Validate against installed Omarchy and official plugin documentation:
1. Manifest schema, supported entry point kind and lifecycle, reload and unload behavior.
2. A single program-like surface pinned to a configured Hyprland workspace; normal workspace switching, bar visibility, focus, multi-monitor behavior, session restoration. Avoid six separate top-level windows and global overlays that follow workspace changes.
3. Theme tokens, keyboard routing, layout persistence, startup and idle resource measurements.
4. Provider capability matrix for TickTick/Todoist, including write access, recurrence, events, auth and rate limits. No simulated successes.
5. Local Markdown file watcher, safe atomic writes, path containment, external edit conflict handling, vault configuration and privacy.
6. Nitorel Dump/Habit supported interfaces, sync ownership and offline behavior.
7. Hermes supported local interface, job lifecycle, output, permissions and approval boundaries.

Prefer existing runtime and adapters, no separate user-facing app. Credentials stay local and out of Git; never commit vault content. Read-only defaults during integration verification. Release gate: validated plugin lifecycle and real CRUD smoke tests, no global config changes without consent.
