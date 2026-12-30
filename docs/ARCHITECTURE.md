# Architecture

Production runtime (separate from the probe):

```
LootTogether/
  LootTogether.toc
  Core.lua              -- lifecycle, event dispatch, feature availability
  Compat.lua            -- checked game API boundaries
  Storage.lua           -- schema migrations and character variables
  JournalAdapter.lua    -- read-only runtime provider
  Wishlist.lua          -- validated goals, transitions, source mapping
  Acquisition.lua       -- local inventory observations and reconciliation
  Protocol.lua          -- bounded wire format / validation
  PartySync.lua         -- roster, snapshot queue/reassembly, stale peers
  UI/Main.lua           -- window, browser, personal and group views
  UI/Tooltips.lua       -- later, read-only indicators
```

## Data flow
Installed Journal → JournalAdapter → item/source rows → UI → Wishlist → Storage.
Local events → Acquisition → Wishlist transition → Storage + PartySync.
Other peer → PartySync validated snapshot → volatile remote view → UI.

Keep peer state in memory only. Never let a network payload edit local wishlist. Never expose another player's private bags; trust owner-reported completion, show stale/unknown when peer silent.

## Suggested local data (non-secret, JSON-like Lua)
```lua
{
    schemaVersion = 1,
    revision = 14,
    sharingEnabled = false,
    goals = {
      ["12345"] = {
        itemID = 12345,
        sources = { ["dungeon:example"] = true },
        state = "pending",
        evidence = "manual", -- manual or inventory
        baselineCount = 0,
        observedCount = 0,
      }
    }
}
```
Use real schema migrations and strict validation. Baseline/observed counts may be absent if unknown; never coerce absence to zero. Sharing requires per-user opt-in; probe sends explicit test pings only. Persist owner revision (monotonic between reloads) and session identity strategy; prevent stale messages replacing new session state.

Public domain functions should include:
- Journal.ListDungeons(), Journal.ListLoot(key), Journal.GetSelectedDungeon()
- Wishlist.Add(id, source), Wishlist.Remove(id, source), Wishlist.MarkObtained(id, provenance), Wishlist.Reset(id, baseline), Wishlist.GetSnapshot()
- Acquisition.ReadCount(id) -> number or nil, Acquisition.Reconcile(reason)
- Transport.RequestSync(), Transport.PublishSnapshot(), Transport.GetPeers()

## Acquisition
Do not infer ownership from boss death, loot windows or roll results. Prefer trustworthy non-bank local count or direct bag/equipment scans if necessary. Test whether equipment is included in GetItemCount (avoid double counting). If not, unify with direct equipment IDs. Treat unavailable/restricted API values as unknown. Changes to known local inventory can confirm acquisition; do not claim drop provenance just because count increased. Debounce bag/equipment events; retry on PLAYER_REGEN_ENABLED, login and later safe windows. Readable loot chat is only a hint to re-scan. Validate pending baseline vs current count; do not progress on transfers within local tracked inventory. The probe uses GetItemCount(id,false) to investigate behaviour, not establish semantics. Manual correction always available.

## Party transport
Use C_ChatInfo.RegisterAddonMessagePrefix and C_ChatInfo.SendAddonMessage with supported party channels, plus CHAT_MSG_ADDON; feature-check and handle failures. Separate prefix from probe. No public chat or cross-party/guild transport. Prefer INSTANCE_CHAT for supported instance parties, else PARTY. First verify both directions out of combat and inside dungeon; no attempt to bypass restrictions. Queue/coalesce changes and retry within API rules; mark staleness and provide manual sync.

Suggested v1 protocol, deliberate full-snapshot design (wishlist small):
- HELLO(protocolVersion, sessionNonce)
- REQUEST(protocolVersion)
- SNAP_BEGIN(sessionNonce, revision, chunkCount)
- SNAP_CHUNK(sessionNonce, revision, index, records)
- SNAP_END(sessionNonce, revision)
This is a contract sketch, not ready-made encoding. Encode strictly bounded fields, escaping dungeon keys or using validated canonical IDs; keep every message below documented 255-byte payload ceiling, prefix <=16 chars. Bound records, chunks, concurrent snapshots per sender and timeout. Use an allowed throttle or conservative queue; handle return values, loss/duplicates, reordered chunks and expired sessions. Validate actual transport sender against active roster (name/realm/GUID mapping as supported); reject claimed identity mismatch, off-roster traffic and malformed packets. Establish session freshness through explicit handshake; revision comparisons within session. Never apply partial snapshot: atomic replacement removes absent goals, stale entries and handles re-additions. Reset peer state on roster change; request snapshots on load, join and manual sync. Do not treat zero peer data as proof of no needs. No automatic echo storms: debounce roster events, only respond to appropriate requests, bounded retry/backoff.

## UI
Build a lightweight, visually distinct original movable window. Suggested three views: Browse (dungeon picker, item/source rows, Add), Mine (goals and obtained/reset), Party (item-centred wanted and completed by owner). Include live sync status, manual refresh, dependency explanation, sharing toggle, and unavailable member labels. Use stock supported widgets, not copied Journal UI/art. Add item links/tooltips as client data permits.
