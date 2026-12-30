# LootTogether agent instructions

## Goal
Build a standalone WoW Forever party wishlist addon in Lua. An installed copy of Exehn's DungeonJournal supplies loot metadata at runtime; it must not be vendored or modified. All users need LootTogether for peer sharing.

## Ground rules
- Target Forever interface 16001 initially (observed in the provided DungeonJournal 4.0.2 TOC); verify current build in-game. Do not substitute classic-era API assumptions.
- Read docs/INTEGRATION.md and docs/REQUIREMENTS.md before implementation. The source inspection is evidence, not a guarantee of live behaviour.
- Use standard supported addon APIs; never try to circumvent secret values, protected APIs, combat or communications restrictions. Check secret values before comparisons, parsing, serialization or table indexing. Restricted means unknown.
- Do not copy upstream code, database, localisation, images or UI. Use runtime adapter interfaces only. The user must obtain DungeonJournal separately. Do not commit its downloaded ZIP or source.
- Own SavedVariablesPerCharacter; no external server, HTTP, account or database. Never modify another addon's SavedVariables.
- Do not automate need/greed rolls, trades, looting or game actions.
- Use Lua 5.1-compatible syntax and namespace-local modules; reserve globals for slash commands and the SavedVariables root.
- Respect explicit actions and per-party sharing opt-out. No guild, public channel or cross-party data broadcast by default.
- The product remains usable alone or with missing/incompatible DungeonJournal through manual item links.
- Maintain tests for all state transitions and parsers. Test with synthetic item IDs; keep actual live loot data out of repository.
- Keep the probe separate; it is not a production dependency.
- Never claim game-client or multiplayer verification based on mocked tests.

## Agent workflow
Lead agent owns interfaces, milestone sequence, integration and final reviews. Start with the probe and a milestone-0 evidence log. Only parallelise after contracts are fixed:
1. Adapter: JournalAdapter only; source selection, de-duplication, optional dependency.
2. Domain/persistence: Wishlist, storage schema, validated transitions.
3. Transport: party roster, protocol, throttling, resync, restrictions.
4. Acquisition: local inventory counts and reconciliation; no remote inventory inference.
5. UI: own original UI and clear pending/unknown/stale indicators; consume public interfaces.
6. QA: synthetic regression tests, live test checklist and findings.

Use a separate branch per milestone or independent work item; no competing edits to core contracts. Review each PR, keep the main branch usable, and do not consider a milestone complete until acceptance criteria and tests are documented. Ask the user for live results when needed instead of claiming success.
