# Workspace design prototype

Open `index.html` in a modern browser. No installation, credentials, dependencies or network services required. Changes are temporary and use synthetic data only.

## Review checklist
- [ ] At 1920×1080, core panels are visible and text is legible without excessive scrolling.
- [ ] Create, edit, complete and delete a task.
- [ ] Switch day/week/month and navigate dates; create, edit and delete an event.
- [ ] Capture a thought and convert it to a task.
- [ ] Create, edit and check a habit.
- [ ] Search, create, select, edit and save a mock Markdown note.
- [ ] Queue, cancel and retry a simulated Hermes job.
- [ ] Expand and restore a panel; change theme and preview workspace/provider settings.

## Known limitations
No browser smoke test recorded yet. Daily timeline currently shows all 24 hours and may exceed the target viewport. Layout drag/resize, persistent settings, keyboard shortcuts, unsaved-edit safeguards, event duration, recurrence, habit history, task filtering and provider-specific semantics remain design work. No real Obsidian, task provider, Nitorel or Hermes calls. No Omarchy plugin code or marketplace manifest.

Do not merge as final UX until review is complete.
