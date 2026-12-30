# Product requirements — proposed v1

## User scenario
Five friends run the Stockade repeatedly. Each chooses their desired items, then sees group progress by item and by character. When an item is actually received, the owner's addon reports completion. Nobody has to guess based on which item dropped or who won a roll.

## MVP scope and acceptance criteria
| ID | Requirement | Acceptance |
|---|---|---|
| R01 | Standalone addon, separate optional journal dependency | Can load with and without journal; no edits to its source |
| R02 | Dungeon item selection | Browse installed journal's ordered dungeons, items and boss sources; add/remove any resolvable ID; no duplicate goal from shared source |
| R03 | Item link fallback | Can add item link or numeric ID to a manual wishlist when journal unavailable |
| R04 | Character-specific persistent wishlists | Changes and completion survive reload/login; different characters do not share personal goals |
| R05 | Personal and party views | Show pending, obtained, unknown/stale/non-addon users; filter by dungeon; list each owner using name/class when available |
| R06 | Owner-authored sharing | All installed opted-in party members receive each other's list and status; no external hosting; no sharing outside current party |
| R07 | Resync | New member, reload, reconnect, roster change, missed snapshot and removed goals reconcile correctly |
| R08 | Acquisition tracking | Observe accessible local inventory after add/login/bag/equipment events, complete on confirmed criteria; restricted/missing data never counts as zero or completion |
| R09 | Manual correction | Player can mark obtained or reset to pending; correction survives reload and syncs; existing inventory must not immediately defeat reset |
| R10 | Version tolerance | Missing dependency, restricted state, protocol mismatch and missing addon handled without Lua error; show status |
| R11 | Transport safety | Bound sizes/rates; validate sender in active party, all fields and chunk counts; no broadcast spam |
| R12 | Item semantics | One copy per goal in MVP; same item ID across dungeon contexts should not inflate totals; design explicit grouping rules |
| R13 | Clear evidence | Separate actual ownership from 'wishlist completed'; manual and automatic provenance visible; never mark merely because someone else looted |
| R14 | Privacy | On opt-out stop transmitting lists; clear peer state when leaving; no external telemetry or secret chat data logging |

## Decisions for first milestone
- A goal is complete historically (once confirmed it stays acquired, even after selling). Trades in that same group do not automatically undo historical completion; users can manually reset it. The UI will clearly distinguish acquired from currently owned.
- One desired copy per item for MVP. Multiple copies (rings, recipes, etc.) later, with explicit quantity policy.
- If the item is already owned on addition, prompt or label already owned and let the user select completion; do not silently treat existing stock as a new dungeon drop.
- Progress attaches to character identity and item ID; dungeon selection is a source/view, not a claim of where an acquisition occurred. An acquisition outside the dungeon can still fulfil the goal if desired.
- Manual override has precedence: reset records current accessible baseline and waits for new confirmed increases, not old possession. Unknown baseline requires next readable baseline before auto-completing.
- Share only the user's chosen wishlist/status; not their entire inventory, bank contents or loot chat.

## Later enhancements
- Optional journal right-click/quick-add integration or import from favourites (only with safe extension point).
- Item tooltip listing which current party members need it; no automated loot rolls/trade.
- Per-dungeon farm sessions, boss kills, run counts (verify available events).
- Quantity goals, alternate profiles/specs and notification preferences.
- Raids and guilds only after party use works and consent/transport requirements are designed.
