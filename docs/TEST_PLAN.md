# Live test plan — run before production implementation

The included probe is intentionally narrow. Use a test group with a friend who agrees to install it. Apply /console scriptErrors 1 if appropriate, then /reload; report exact errors (do not share restricted chat payloads). Both clients should use the same probe version. Record build, date, client locale, journal version, grouping method and combat/location state for each case.

| Case | Action | Expected / evidence to record |
|---|---|---|
| P01 | Login with journal and probe; /ltprobe status | No Lua errors; journal available; prefix registration reported |
| P02 | /ltprobe dungeons then /ltprobe journal The Stockade | Dungeon listed; nonzero distinct IDs; compare with journal and shared drops; unresolved count |
| P03 | /dj, select Stockade, /ltprobe journal | Selection returned, if not available record discrepancy |
| P04 | Disable journal, reload, /ltprobe status and journal | Missing gracefully; no Lua errors |
| P05 | /ltprobe watch ITEM_ID for an item you don't possess; acquire it normally | Observe count before and after, including which event produced count; unknown is not zero |
| P06 | Equip, unequip, move between bags, bank, trade, sell | Record actual count semantics, which actions alter it, unknowns and timing; don't assume count includes equipment |
| P07 | Reload after setting watch | Watched ID restored; count rechecked |
| P08 | Group two clients outside dungeon; A pings then B pings | Both observe the OTHER client's test ping; ignore own echo. Record channel and send result |
| P09 | Repeat in dungeon, outside combat | Both observe the peer test ping (or record failure); note grouping method |
| P10 | Attempt ping during combat, then after combat | Probe blocks/defer combat send; no bypass; outside combat attempt recorded |
| P11 | Observe a normally acquired watched item during/after combat | Record whether count becomes readable and changes; restricted data must not error |
| P12 | Leave/re-form group; ping again | No party send when solo; restored on regroup |
| P13 | Five-person group after P08–P12 | Delivery to other clients for explicit pings; verify class/realm edge cases later in production |

For P05, start with a disposable, readily obtainable item. If you cannot obtain the intended Stockade item immediately, the probe works with any valid item ID. Test real dungeon loot later.

## Production acceptance (later)
- Synthetic tests: schema migration, unique goals, stale/duplicate/out-of-order/oversized packets, absent goals in snapshots, invalid sender, manual completion/reset, baseline unknown, already-owned item, inventory movement, trade, reload, opt-out, dependency missing.
- Live: all R01–R14 including a full five-player Stockade farming session, UI and two versions of journal. Ensure peer not installed differs from empty wishlist and unknown differs from pending. Confirm that another player's loot does not mark the local item.
- If messaging cannot work inside instance, test post-combat / post-zone resync and expose stale data; do not promise live sync. If count API is unavailable, manual acquisition is still useful. Choose updated scope based on the evidence.

## Record results
Create docs/FEASIBILITY_RESULTS.md with columns case, client/build, steps, expected, observed, pass/fail/blocked, screenshot/error reference, follow-up. No tests in the actual game have been run by the starter author.
