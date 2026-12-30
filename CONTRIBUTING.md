# Contributing to LootTogether

Thank you for your interest in contributing to **LootTogether**!

## Core Principles
1. **Lua 5.1 Compatibility**: WoW Forever runs Lua 5.1. Do not use Lua 5.2+ features (`goto`, `//`, bitwise operators). Keep modules namespace-local (`local _, LT = ...`) and avoid leaking globals.
2. **Respect Upstream Addons**: Never vendor, copy, or modify `ForeverDungeonJournal` code, databases, localisation, or artwork. All integration must remain read-only through `LootTogether/JournalAdapter.lua`.
3. **Standard APIs & Secret Values**: Never bypass protected APIs, combat restrictions, or secret values. Always guard reads with `LT.Compat.IsReadable`. Unknown/restricted data must never be coerced to `0` or treated as completion.
4. **No Automation**: Never automate loot rolls, trades, looting, or protected game actions.
5. **Honest Verification**: Never claim live in-game or multiplayer verification based solely on offline mocked tests. Clearly distinguish offline unit test results from live WoW Forever client tests.

## Running Tests Locally
Install Python and `lupa` (which bundles an authentic Lua 5.1 runtime):

```bash
pip install lupa
python tests/run_lua51.py tests/run.lua tests/test_core_wishlist.lua tests/test_journal_acquisition.lua tests/test_protocol_partysync.lua tests/test_integration.lua
```

You can also run any individual test file with a local `lua5.1` or `texlua` binary (e.g., `lua tests/run.lua`).

## Submitting Changes
1. Fork the repository and create a feature branch (e.g., `feat/quantity-goals` or `fix/tooltip-cache`).
2. Add or update unit tests in `tests/` using synthetic item IDs (do not commit extracted live game loot tables).
3. Ensure all offline Lua 5.1 tests pass.
4. Open a Pull Request describing what changed, offline test results, and any live in-game verification performed.
