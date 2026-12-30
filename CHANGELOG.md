# Changelog

All notable changes to **LootTogether** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-12-27

### Added
- Standalone production addon in `LootTogether/` targeting WoW Forever (`Interface: 16001`).
- Character-specific persistence (`LootTogetherDB`) with schema v1 validation and migrations (`Storage.lua`).
- Checked WoW Forever API compatibility layer (`Compat.lua`) with secret-value guards on all reads.
- Read-only `ForeverDungeonJournal` runtime adapter (`JournalAdapter.lua`) with per-dungeon loot deduplication, shared loot aggregation, and graceful missing-dependency fallback.
- Personal wishlist state machine (`Wishlist.lua`) with already-owned detection, historical completion, and baseline-preserving manual reset.
- Debounced local inventory acquisition tracker (`Acquisition.lua`) treating restricted/missing counts as unknown (`nil`), never zero.
- Movable, standalone dark-slate UI (`UI/Main.lua`) with **Browse**, **Mine**, and **Party** tabs, item icons, hover tooltips, search filter, and manual ID/link entry.
- Read-only item tooltip status lines (`UI/Tooltips.lua`).
- Modular v1 party sync protocol and transport (`Protocol.lua`, `PartySync.lua`) with opt-in sharing (`OFF` by default) and simulated 2-player / 5-player regression tests.
- Full offline Lua 5.1 regression suite (380 assertions).

## [0.1.0] - 2026-12-27

### Added
- Initial `LootTogetherProbe` diagnostic addon and feasibility test plan.
- Verified solo in-game feasibility on WoW Forever with `ForeverDungeonJournal` 4.0.2.
