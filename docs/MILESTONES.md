# GitHub milestone backlog

Create milestones/issues after initialising the repository. Suggested branches below.

| Milestone | Issues / deliverables | Definition of done |
|---|---|---|
| M0 — Feasibility | Run journal probe; inventory probe; two-player transport ping; licence record | Evidence log populated for both players; unknowns recorded; decisions made for blocked APIs |
| M1 — Core & storage | Addon TOC, namespace, slash command; character SavedVariables and schema; wishlist domain tests | Loads/reloads; per-character separation; manual add/remove/complete/reset |
| M2 — Journal & browse | Runtime adapter, manual fallback, dedupe, asynchronous metadata; personal UI | Stockade list and shared-source dedupe work; missing journal graceful |
| M3 — Party sharing | Protocol, roster/authorship, bounded snapshots and stale handling; party UI | 2 then 5 clients see each other's list; edits/removals and reconnect work; opt-out verified |
| M4 — Acquisition | Local count semantics, debounce/reconcile, manual reset, automatic broadcasts | Known newly acquired goal completes once; no false completion from rolls or others' drops; live tests passed |
| M5 — UX & quality | Item tooltips, sorting/filter, state labels, optional safe journal quick-add | Clear group needs at a glance, missing/unavailable data understandable |
| M6 — Release | Mock regressions, live full-party session, install/publish docs, packaging | Fresh client install and upgrades checked; no upstream files included |

Suggested issues: M0 journal (#1), inventory (#2), sync (#3); M1 storage (#4), domain (#5); M2 adapter (#6), browse UI (#7); M3 wire encoding (#8), party state (#9), group UI (#10); M4 acquisition (#11), overrides (#12); M5 tooltip (#13), polish (#14); M6 verification (#15), release (#16).

Work on feature branches e.g. feat/m1-wishlist, feat/m2-journal, feat/m3-sync. PRs should list changes, offline tests and live evidence separately. No need to create a real repository or issue until Brandon chooses the name/visibility.
