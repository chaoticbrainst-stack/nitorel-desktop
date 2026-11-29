# Product specification

Status: approved scope; implementation not started.

## Goal
One persistent, program-like workspace inside Omarchy, installed as a plugin, assigned to a user-selected workspace. No separate user-facing app or browser required. Keep the existing desktop bar and normal workspace switching. Preserve layout and working state when leaving and returning.

## Modules
- Tasks: choose TickTick OR Todoist; list, create, edit, complete, delete, prioritize and assign projects where provider supports it.
- Planner: daily, weekly and monthly views; create, move, edit and delete events; distinguish dated tasks from events. Calendar ownership and capability differences remain open.
- Dump: create, edit, remove, process and convert captures to notes or tasks.
- Habit: create, edit, archive/delete, schedule, check in and inspect history.
- Obsidian: live local vault views, pinned notes, search, Markdown read/edit/create, daily note; no need to launch Obsidian.
- Hermes: command input, job queue, status, output, cancellation/retry where supported, delegated agents and explicit approval for destructive operations.

## UX
Single overview; panels can expand into focused editing, resize, hide and restore. Keyboard-first. All core modules visible in the default 1920x1080 layout. Theme follows Omarchy. Provider errors are isolated; stale data is labelled. No duplicate source of truth. No new task engine, note system or agent orchestrator.

## Acceptance
A user can plan a day, create and complete a task, capture a thought, check a habit, edit a vault note and submit an agent job from the same workspace. These actions must be verified against real integrations before release claims.
