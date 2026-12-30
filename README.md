<div align="center">

# LootTogether

**A standalone World of Warcraft Forever dungeon loot wishlist, automatic acquisition tracker, and modular party sync addon.**

[![Lua 5.1 Tests](https://github.com/Bc0706/LootTogether/actions/workflows/tests.yml/badge.svg)](https://github.com/Bc0706/LootTogether/actions/workflows/tests.yml)
[![WoW Forever](https://img.shields.io/badge/WoW%20Forever-Interface%2016001-71d5c8?style=flat)](docs/FEASIBILITY_RESULTS.md)
[![Lua 5.1](https://img.shields.io/badge/Lua-5.1-2C2D72?style=flat&logo=lua&logoColor=white)](docs/INTERFACES.md)
[![Version](https://img.shields.io/badge/version-0.2.0-blue?style=flat)](CHANGELOG.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

</div>

---

## Overview

**LootTogether** helps solo players and five-player dungeon groups pick desired dungeon loot, track automatic acquisition from local inventory, and optionally share wishlists with their active party — without external servers, accounts, or automated loot rolls.

- **Optional read-only DungeonJournal integration** — seamlessly reads loot tables from an installed copy of Exehn's `ForeverDungeonJournal` (v4.0.2 verified in-game). Zero upstream code, databases, localisation, or artwork are vendored or modified.
- **Standalone & resilient** — works completely offline or without `ForeverDungeonJournal` via manual item link / numeric item ID entry.
- **Per-character persistence** — stored locally in `LootTogetherDB` (`SavedVariablesPerCharacter`) with strict schema validation and migrations.
- **Privacy-first & WoW API safe** — party sharing defaults to **OFF**, secret/restricted API values are treated as `unknown` (never coerced to `0`), and no loot rolls, trades, or protected actions are automated.

---

## Key Features

| Area | Capabilities |
|---|---|
| **Browse Tab** | Browse ordered dungeons from `ForeverDungeonJournal` (`<` / `>` / dropdown picker / `From /dj`), deduplicated shared boss loot, item icons, quality-colored names, hover `GameTooltip`s, live search filter, and a **Manual Add** bar for any item link or ID. |
| **Mine Tab** | Filter by `All`, `Pending`, or `Obtained`. Separates historical completion (`Pending`, `Obtained (Auto)`, `Obtained (Manual)`) from current bag count (`Owned: N` or `Owned: ?`). Flags items already owned on add; supports explicit `Obtained`, `Reset` (baseline-preserving), `Remove`, and `Recheck Bags`. |
| **Auto Acquisition** | Watches local non-bank bag counts on login, bag updates, equipment changes, post-combat (`PLAYER_REGEN_ENABLED`), and loot events (`CHAT_MSG_LOOT` used solely as a rescan hint). |
| **Read-Only Tooltips** | Appends concise personal and synced-party wishlist status lines to WoW item tooltips. |
| **Party Tab (Opt-In)** | Modular v1 snapshot sync (`Protocol.lua` + `PartySync.lua`) with `<= 240`-byte bounded payloads, chunked atomic reassembly, combat deferral, and volatile in-memory peer state. Disabled by default until live multiplayer is verified. |

---

## Installation

1. Download or clone this repository.
2. Copy **only** the `LootTogether/` folder into your WoW Forever `Interface/AddOns/` directory:
   ```text
   <WoW Forever>/Interface/AddOns/LootTogether/
   ```
3. *(Optional, recommended)* Install Exehn's **ForeverDungeonJournal** separately into `Interface/AddOns/ForeverDungeonJournal/` to enable dungeon loot browsing.
4. Launch WoW Forever (or run `/reload`), enable **LootTogether** on the character select screen, and type `/lt` in-game.

> [!NOTE]
> `LootTogetherProbe/` is a separate developer diagnostic addon used during feasibility testing and is **not** required to run `LootTogether`.

---

## Slash Commands

| Command | Action |
|---|---|
| `/lt` or `/loottogether` | Toggle the movable LootTogether window |
| `/lt add <itemID \| itemLink>` | Add an item manually to your character's wishlist |
| `/lt remove <itemID \| itemLink>` | Remove an item from your wishlist |
| `/lt done <itemID \| itemLink>` | Manually mark an item as obtained |
| `/lt reset <itemID \| itemLink>` | Reset an item to pending (captures current bag count as baseline) |
| `/lt recheck` | Manually reconcile local bag counts against pending goals |
| `/lt share on \| off` | Toggle opt-in party sharing |
| `/lt sync` | Request party wishlist snapshots (and publish yours if sharing is ON) |
| `/lt status` | Print journal availability, wishlist count, and party transport status |

---

## Architecture

```text
LootTogether/
├── LootTogether.toc       # Interface 16001, OptionalDeps: ForeverDungeonJournal
├── Compat.lua             # Checked WoW Forever API boundary & secret-value guards
├── Storage.lua            # Per-character SavedVariables schema & migrations
├── JournalAdapter.lua     # Read-only runtime adapter for ForeverDungeonJournal
├── Wishlist.lua           # Validated personal goal state machine
├── Acquisition.lua        # Local inventory count observation & reconciliation
├── Protocol.lua           # Bounded v1 wire codec (<= 240 bytes, escaped, chunked)
├── PartySync.lua          # Modular party transport & volatile in-memory peer state
├── Core.lua               # Event dispatch, slash commands, bootstrap
└── UI/
    ├── Main.lua           # Standalone movable window (Browse / Mine / Party)
    └── Tooltips.lua       # Read-only GameTooltip status indicator
```

For full contract specifications, design decisions, and live test checklists, see:
- [Module Interfaces (`docs/INTERFACES.md`)](docs/INTERFACES.md)
- [Architecture (`docs/ARCHITECTURE.md`)](docs/ARCHITECTURE.md)
- [Product Requirements (`docs/REQUIREMENTS.md`)](docs/REQUIREMENTS.md)
- [Feasibility Results (`docs/FEASIBILITY_RESULTS.md`)](docs/FEASIBILITY_RESULTS.md)
- [Live Test Plan (`docs/TEST_PLAN.md`)](docs/TEST_PLAN.md)

---

## Compatibility & Current Limitations

- **Verified in-game (WoW Forever)**:
  - Addon loading (`Interface: 16001`), movable UI, personal wishlist persistence, and solo workflows.
  - Read-only `ForeverDungeonJournal` 4.0.2 integration (35 dungeons retrieved; The Stockade returned 71 unique item IDs with 0 unresolved rows).
  - Local inventory ownership detection (`0 -> 5` acquisition) and readable `CHAT_MSG_LOOT`.
- **Not yet verified in-game**:
  - **Live multiplayer communication**: Addon message prefix registration was reported as unconfirmed during solo probe testing, and live two-player / five-player sync has not yet been tested in-game. Party sharing is **OFF by default** and currently verified via offline simulated multi-peer unit tests.
  - Equipment/bank/trade inventory count semantics (`P06`) and combat restriction transitions (`P11`).

---

## Running Automated Tests

The repository includes a **380-assertion Lua 5.1 regression suite** (including simulated 2-player and 5-player party sync) that runs automatically in GitHub Actions on every push and pull request:

```bash
pip install lupa
python tests/run_lua51.py \
  tests/run.lua \
  tests/test_core_wishlist.lua \
  tests/test_journal_acquisition.lua \
  tests/test_protocol_partysync.lua \
  tests/test_integration.lua
```

---

## Contributing & License

Issues, bug reports, live WoW Forever test logs, and pull requests are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a PR.

Licensed under the [MIT License](LICENSE). `ForeverDungeonJournal` is a separate, optional third-party addon distributed independently by its author and is not included in this repository.
