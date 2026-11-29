# Wireframe 01 — approved direction

Reference viewport: 1920×1080, excluding the existing Omarchy bar. Concept, not a running interface.

```text
┌ Nitorel ─ Date ─ Search / Quick capture ─ Layout ─ Settings ┐
├───────────────┬────────────────────────┬─────────────────┤
│ Tasks         │ Planner                │ Obsidian        │
│ Today / Inbox │ Day / Week / Month     │ Live vault      │
│ + task        │ Timeline / calendar    │ Pinned notes    │
│               │ + event                │ Preview / edit  │
├───────────────┤                        ├─────────────────┤
│ Habit         │                        │ Hermes          │
│ Check-ins     │                        │ Jobs / agents   │
│ + habit       ├────────────────────────┤ Approvals       │
├───────────────┤ Daily note             │ Command input   │
│ Dump          │ Markdown capture       │ Output / logs   │
│ + capture     │                        │                 │
└───────────────┴────────────────────────┴─────────────────┘
                     Existing Omarchy bar
```

Proposed proportions: 26% / 42% / 32%. Detail editors expand in place, return restores layout. Each panel has loading, empty, offline, error and normal states. Keep controls compact and legible; avoid fixed dark colors. Daily/weekly/monthly switch affects planner and relevant task filtering. Prototype must demonstrate create/edit/delete flows, save failure, confirmation and keyboard focus. Visual design and interaction details are next; no production code yet.
