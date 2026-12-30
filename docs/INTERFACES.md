# LootTogether Module Interfaces (v1 Contract)

All production modules live under `LootTogether/` and share the WoW private addon namespace:
`local ADDON_NAME, LT = ...`

Only the following globals are permitted:
- `LootTogetherDB` (`SavedVariablesPerCharacter`)
- `SLASH_LOOTTOGETHER1`, `SLASH_LOOTTOGETHER2`, `SlashCmdList.LOOTTOGETHER`

All code MUST be strictly **Lua 5.1 compatible** (no `goto`, no `//`, no bitwise operators).

---

## 1. `Compat.lua` (`LT.Compat`)
Checked boundary over WoW Forever APIs. All secret-value checks happen here.
- `IsReadable(value) -> boolean`
- `SafeValue(fn, ...) -> value | nil`
- `PositiveID(value) -> number | nil`
- `ParseItemID(input) -> number | nil` (accepts positive integer, numeric string, or `|Hitem:12345:...|h` link)
- `GetItemCount(itemID) -> number | nil` (non-bank local count; `nil` = unknown/restricted, NEVER coerced to `0`)
- `GetItemInfo(itemID) -> { itemID, name, link, quality, icon, cached }`
- `GetQualityColor(quality) -> r, g, b, hex`
- `GetTime() -> number | nil`
- `InCombat() -> boolean` (fails closed to `true` if API unreadable)
- `GetPlayerIdentity() -> { name, realm, fullName, classFile, guid }`
- `GetPartyChannel() -> "INSTANCE_CHAT" | "PARTY" | nil` (non-raid party only)
- `GetPartyRoster() -> rosterEntry[]` (`{ unit, name, realm, fullName, classFile, guid, isSelf }`)
- `RegisterAddonPrefix(prefix) -> boolean, string` (`"registered"` | `"unconfirmed"`)
- `SendAddonMessage(prefix, payload, channel) -> boolean, any`
- `After(delay, fn)`
- `Print(msg)`

## 2. `Storage.lua` (`LT.Storage`)
Character-specific persistence (`LootTogetherDB`) and schema migrations.
- `CURRENT_SCHEMA = 1`
- `Init(rawDB) -> db`
- `GetDB() -> db`
- `BumpRevision() -> number`
- `GetSharingEnabled() -> boolean`
- `SetSharingEnabled(enabled)`
- `GetSelectedDungeon() -> string | nil`
- `SetSelectedDungeon(key)`
- `GetWindowPosition() -> { point, x, y }`
- `SetWindowPosition(point, x, y)`

## 3. `JournalAdapter.lua` (`LT.Journal`)
Read-only runtime adapter for `_G.ForeverDungeonJournal_NS`. Never mutates upstream tables.
- `MANUAL_SOURCE = "manual"`
- `MakeDungeonSourceKey(dungeonKey) -> string` (`"dungeon:" .. dungeonKey`)
- `IsAvailable() -> boolean`
- `GetStatus() -> { available, dungeonCount, reason }`
- `ListDungeons() -> string[] | nil, err`
- `GetSelectedDungeon() -> string | nil`
- `GetCurrentDungeon() -> string | nil`
- `ListLoot(dungeonKey) -> items[] | nil, err, meta`
  - `item = { itemID, sources = string[], sourceSet = { [bossName] = true }, sourceKey }`
  - `meta = { unresolved, incomplete, totalUnique }`

## 4. `Wishlist.lua` (`LT.Wishlist`)
Validated personal goal state machine. Local-only authority (remote packets never edit it).
- `Init(storage, compat, onChanged)`
- `Add(itemInput, sourceKey, sourceLabel, currentCount) -> goal | nil, err, isNew`
- `Remove(itemID, sourceKey) -> boolean, err`
- `MarkObtained(itemID, provenance, observedCount) -> boolean, err`
- `Reset(itemID, currentCount) -> boolean, err`
- `UpdateObservedCount(itemID, count) -> boolean`
- `Get(itemID) -> goal | nil`
- `Has(itemID) -> boolean`
- `List(filterSourceKey) -> goal[]`
- `GetSnapshot() -> { revision, items = { { itemID, state, evidence, sources = string[] } } }`

## 5. `Acquisition.lua` (`LT.Acquisition`)
Local inventory count observation and reconciliation.
- `Init(wishlist, compat, onReconciled)`
- `ReadCount(itemID) -> number | nil`
- `Reconcile(reason) -> { checked, completed = number[], unknown = number[] }`
- `ScheduleReconcile(reason)`

## 6. `Protocol.lua` (`LT.Protocol`)
Bounded, validated v1 wire format (pure Lua, no WoW frames).
- `VERSION = 1`
- `PREFIX = "LootTogether1"`
- `MAX_PAYLOAD = 240`
- `MAX_CHUNKS = 32`
- `MAX_ITEMS = 200`
- `EncodeHello(sessionNonce) -> string`
- `EncodeRequest() -> string`
- `EncodeOptOut(sessionNonce) -> string`
- `EncodeSnapshot(sessionNonce, snapshot) -> string[] | nil, err`
- `Decode(rawMessage) -> packet | nil, err`

## 7. `PartySync.lua` (`LT.PartySync`)
Modular party transport and volatile in-memory peer state.
- `Init(wishlist, storage, compat, transport, onPeersChanged)`
- `Register() -> boolean, statusString`
- `GetStatus() -> { prefixStatus, sharingEnabled, channel, inCombat, queueDepth, liveVerified }`
- `SetSharingEnabled(enabled)`
- `PublishSnapshot(force)`
- `RequestSync()`
- `OnAddonMessage(prefix, message, distribution, sender)`
- `OnRosterUpdate()`
- `OnCombatEnded()`
- `GetPeers() -> peer[]`
- `GetGroupItemSummary(filterSourceKey) -> summary[]`

## 8. `UI/Main.lua` & `UI/Tooltips.lua` (`LT.UI`)
Standalone movable window (Browse, Mine, Party views) and read-only tooltip indicator.
- `UI.Init(LT)`
- `UI.Toggle()`, `UI.Show()`, `UI.Hide()`
- `UI.Refresh()`
- `UI.InitTooltips(LT)`

## 9. `Core.lua` (`LT.Core`)
Bootstrap, event wiring, slash commands (`/lt`, `/loottogether`), item info async cache refresh.
