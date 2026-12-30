# Paste this prompt into your Antigravity lead agent

Act as lead software engineer for LootTogether, an original WoW Forever Lua addon. I want to farm dungeons such as Stockade with my friends: choose loot from our installed DungeonJournal addon, share our own wishlists, see which party members need each item, and automatically mark an obtained item when the owner actually receives it, with manual correction.

Read AGENTS.md and all docs. The supplied project already includes LootTogetherProbe with an offline test harness. DungeonJournal v4.0.2 by Exehn exposes _G.ForeverDungeonJournal_NS; its runtime data has FDJ.DB, FDJ.ORDER, boss.loot, GetBossSharedLoot, GetSelectedDungeon, and CurrentDungeon. It also has local favourites. These are internal integration points, not a documented stable API. The upstream project is All Rights Reserved. Do not vendor, copy, modify or redistribute its code, asset files or databases; integrate read-only at runtime, and gracefully support manual item entry if absent.

Target interface 16001 as the starting client version, verify actual client build and Forever-specific API restrictions. Treat secret values as unknown and use supported APIs only. No external hosting, network service, automated rolls/trades or private inventory sharing. Every player with the addon owns and publishes their own state.

Phase 0 first:
1. Review the diagnostic addon and run existing synthetic tests.
2. Inspect and refine the integration assumptions and test checklist. Report what is observed in source vs unverified in-game.
3. Ask me to run the in-client probe with a friend. Give clear instructions, wait for my results, document evidence under docs/FEASIBILITY_RESULTS.md.
4. Propose precise module boundaries, state semantics and milestones before any production feature code, taking into account the observed constraints.

After M0 evidence is available, implement M1 through M6 incrementally. Use a separate agent per independent component only if parallel work is supported and contracts are fixed; the lead owns architecture, integration, reviews and test outcomes. Keep core contracts stable, use separate branches, run unit tests, and ask me for live multiplayer evidence at each relevant milestone. For now don't build a complete untested interface, claim live verification, or push/publish changes without my explicit request.

Deliver an installable standalone production addon in LootTogether/, with source, tests, README, documented compatibility and limitations, and a package only after acceptance criteria are met.
