# Feasibility results

## Offline verification
- Source inspection: DungeonJournal 4.0.2, interface 16001 (user-provided archive).
- Offline diagnostic harness: 38 synthetic assertions passed under Lua 5.1 (`tests/run.lua`, mock game APIs).
- Live game testing: **solo feasibility tests completed; multiplayer communication remains unverified**.

## Client metadata
- Test date: 2026-12-27
- Client build: WoW Forever (Interface 16001 target; exact build string not yet recorded)
- DungeonJournal version: 4.0.2 (`_G.ForeverDungeonJournal_NS` accessible)
- Probe version: 0.1.0
- Number of players: 1 (solo; no friends online for multiplayer testing)
- Group type: Solo (no party/instance group tested)

## Live cases
| ID | Steps / environment | Observed result | Status | Follow-up |
|---|---|---|---|---|
| P01 | Login with DungeonJournal 4.0.2 and LootTogetherProbe; `/ltprobe status` | Diagnostic addon loads cleanly with no Lua errors. DungeonJournal 4.0.2 accessible via `_G.ForeverDungeonJournal_NS`. Addon message prefix registration reported as **unconfirmed**. | Partial pass | Investigate `C_ChatInfo.RegisterAddonMessagePrefix` return value on Forever (may return boolean or enum/nil) during live multiplayer test. |
| P02 | `/ltprobe dungeons` and `/ltprobe journal The Stockade` | 35 dungeons retrieved successfully. The Stockade returned **71 unique item IDs with 0 unresolved rows**. | Pass | Confirm additional dungeons / shared loot edge cases as needed. |
| P03 | Selected journal dungeon (`/dj` + `/ltprobe journal`) | Not separately logged | Not run | Verify `GetSelectedDungeon()` in-game when browsing UI. |
| P04 | Missing dependency (disable DungeonJournal, reload) | Not yet tested live (covered by offline unit tests) | Not run | Test live with DungeonJournal disabled before release. |
| P05 | `/ltprobe watch` Refreshing Spring Water; purchase 5 from vendor | Inventory ownership detection works. Purchasing 5 Refreshing Spring Water triggered an inventory count change from **0 to 5**. `CHAT_MSG_LOOT` was **readable** during normal acquisition. | Pass | Confirmed core acquisition detection path works in live client. |
| P06 | Equip, unequip, move between bags, bank, trade, sell | Not yet tested live | Not run | Verify whether `GetItemCount(id, false)` includes equipped items and excludes bank on Forever. |
| P07 | Reload after setting watch | Not separately logged | Not run | Verify SavedVariablesPerCharacter persistence across `/reload` with production addon. |
| P08 | Two-way party ping outside dungeon | No friends online to test; prefix registration was unconfirmed | Blocked (unverified) | Run two-player test with friend once available; do not claim live multiplayer works until verified. |
| P09 | Two-way dungeon ping outside combat | Not run (requires second player) | Blocked (unverified) | Test `PARTY` vs `INSTANCE_CHAT` inside dungeon with friend. |
| P10 | Combat / post-combat ping | Not run (requires second player) | Blocked (unverified) | Verify combat defer/retry with friend. |
| P11 | Loot during/post combat | Not yet tested live | Not run | Verify combat secret-value handling on `CHAT_MSG_LOOT` and post-combat `PLAYER_REGEN_ENABLED` reconciliation. |
| P12 | Leave / re-form group ping | Not run (requires second player) | Blocked (unverified) | Verify roster reset and resync on regroup. |
| P13 | Five-player test | Not run (requires 5 players) | Blocked (unverified) | Run full 5-player Stockade session before enabling multiplayer by default. |

## Scope decision based on M0 evidence
1. **Personal wishlist & automatic acquisition are viable on WoW Forever**: DungeonJournal 4.0.2 runtime read-only integration (35 dungeons, 71 Stockade items, 0 unresolved), inventory count detection (`0 -> 5`), and readable `CHAT_MSG_LOOT` are confirmed in-game.
2. **Multiplayer communication is NOT verified**: Addon message prefix registration was reported as unconfirmed, and no peer-to-peer delivery test has been executed.
3. **Production priority**:
   - Deliver a complete, installable, standalone **personal wishlist addon** first (browse DungeonJournal loot with icons/tooltips, manual item link/ID entry, per-character persistence, automatic inventory acquisition tracking, manual complete/reset controls, movable UI).
   - Keep **multiplayer sharing disabled by default** (`sharingEnabled = false`) and build the multiplayer transport behind a clean, modular adapter (`Protocol.lua` + `PartySync.lua`) verified via simulated multi-peer unit tests, ready for live two-player and five-player verification once friends are online.
