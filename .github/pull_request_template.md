## Summary
<!-- Briefly describe what this PR changes and why -->

## Related Issue
<!-- Closes # -->

## Changes
-

## Verification
### Offline Lua 5.1 Tests
- [ ] `python tests/run_lua51.py tests/run.lua tests/test_core_wishlist.lua tests/test_journal_acquisition.lua tests/test_protocol_partysync.lua tests/test_integration.lua` passed

### Live In-Game Testing
- [ ] Tested solo in WoW Forever client (describe what was tested)
- [ ] Tested multiplayer in WoW Forever client (if applicable — never check unless actually verified live)

## Checklist
- [ ] Strictly Lua 5.1 compatible, no leaked globals
- [ ] Secret-value checks preserved (`LT.Compat.IsReadable`)
- [ ] No upstream `ForeverDungeonJournal` files copied or modified
- [ ] Documentation / `CHANGELOG.md` updated if needed
