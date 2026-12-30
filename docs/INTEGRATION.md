# Integration investigation (27 December 2026)

## Source examined
User-supplied ForeverDungeonJournal.zip. Internal addon directory and TOC basename: ForeverDungeonJournal. Display title DungeonJournal; author Exehn; version 4.0.2; Interface 16001. README identifies the project and /dj command. CurseForge lists All Rights Reserved:
https://www.curseforge.com/wow/addons/dungeonjournal
https://www.curseforge.com/wow/addons/dungeonjournal/files/9014138

We did not find a general redistribution licence in the archive (one bundled library has its own licence). Keep the dependency separate; if the author offers a documented interface/permission, prefer it. This starter ships no upstream files.

## Observed integration surface
| File inspected | Interface / finding | Product use |
|---|---|---|
| Core/Bootstrap.lua | _G.ForeverDungeonJournal_NS | Read-only runtime namespace, not a stable published API |
| Data/Dungeons.lua | FDJ.DB[dungeonKey].bosses; FDJ.ORDER | List dungeons by keys; enumerate boss loot |
| Data/Dungeons.lua | Boss names and numeric NPC IDs, boss.loot item tuples | Use positive numeric item IDs; display name from client where possible |
| Data/SharedLoot.lua | FDJ.GetBossSharedLoot(dungeonKey, boss) | Include entries removed from normal lists into shared lists |
| Systems/LootFilter.lua | Synthetic recipe-tab rows | Skip boss.recipeTab to avoid double-counting recipes |
| Core/Journal.lua | FDJ.GetSelectedDungeon(), FDJ.CurrentDungeon() | Optional selection/instance context; validate return; do not assume same meaning |
| Core/Journal.lua | boss.probableLoot | Not confirmed-list data; show separately only if deliberately supported |
| Systems/ItemSource.lua | FDJ.GetItemSource(itemID), FDJ.OpenItemSource(itemID) | Navigation hints only: one source is not a complete source index |
| Systems/Favourites.lua | FDJ.IsFavouriteItem(itemID) and per-character favourite storage | Existing favourites could inform opt-in import, not live mutation |
| Systems/Favourites.lua | Item count calls and inventory refresh events | Evidence that an ownership check is already attempted by upstream |
| Systems/VersionCheck.lua | Party/instance addon messages, registration, event dispatch | Evidence upstream attempts same transport; does not prove receipt |
| Systems/RunLog.lua / ItemIdLearner.lua | Loot event handling, restricted-value checks | Treat loot chat as optional hint; never treat drop/roll as acquisition |

## Adapter strategy
- OptionalDeps: ForeverDungeonJournal; discover at runtime/login, handle missing dependency and later load gracefully. No assumption that native Encounter Journal exists.
- Query the namespace read-only. Take fresh records with ID and per-dungeon source labels; do not mutate source rows. FDJ.DB is a table keyed by internal strings; these are not guaranteed stable IDs. Use opaque stable canonical keys within our schema and fall back to item-only goals when upstream renames content. Document explicit migrations rather than silently dropping goals.
- For the MVP list FDJ.ORDER normal dungeon pages. Add manual entry independent of journal. De-duplicate by itemID per dungeon; aggregate all real sources; skip synthetic recipe-tab duplicates. Include boss.loot and GetBossSharedLoot; track uncertain/unresolved entries separately. Do not treat probableLoot as confirmed. Preserve trash as source metadata.
- Source rows can have unusual/unknown IDs; skip invalid IDs and report limitations. Later enhancements should investigate wing pages, source-specific cases, locale and quests before expanding coverage.
- Prefer item-link client APIs for live display, with asynchronous cache loading and placeholder text. No need to send item names or massive tables.
- Journal source compatibility version is separate from LootTogether protocol version. Keep a narrow adapter and a fail-closed capability check.

## Favourites
DungeonJournal already offers local favourites and a live owned checkbox. Its check requests an item count including bank data and is not a historical completion tracker. LootTogether should own independent wishlists and could offer explicit, read-only import of journal favourites as a later convenience. No modification of journal internals required. Start with standalone dungeon browser; optional contextual integration only after compatibility testing/author guidance.

## Forever references
Community API index: https://wowaddons.gg/forever-api/C_ChatInfo
Transport arguments and restrictions: https://warcraft.wiki.gg/wiki/C_ChatInfo.SendAddonMessage
Community client reference (2026-12-01): https://github.com/tjagithub/forever-addons/blob/main/docs/forever-reference.md

Those sources and the installed source suggest modern APIs and secret values. They are not a substitute for testing in the user's current client. Runtime inventory counts/communication during combat or instances are unverified.
