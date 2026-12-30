-- Comprehensive Lua 5.1 tests for Protocol and PartySync (offline simulated multi-peer bus)
-- Note: These are offline unit and simulated-bus tests; live WoW Forever multiplayer is NOT claimed verified.

local checks = 0
local function eq(actual, expected, label)
    checks = checks + 1
    assert(actual == expected, (label or "eq") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local function ok(cond, label)
    checks = checks + 1
    assert(cond, (label or "assert") .. ": condition failed")
end

-- ============================================================================
-- Helper: Create an isolated LootTogether instance per simulated peer
-- ============================================================================
local secretToken = {}
issecretvalue = function(v)
    return v == secretToken
end

local function loadNamespace(clockRef)
    local LT = {}
    GetTime = function()
        return clockRef.now
    end
    local mods = {
        "LootTogether/Compat.lua",
        "LootTogether/Storage.lua",
        "LootTogether/Wishlist.lua",
        "LootTogether/Protocol.lua",
        "LootTogether/PartySync.lua",
    }
    for i = 1, #mods do
        assert(loadfile(mods[i]))("LootTogether", LT)
    end
    return LT
end

-- ============================================================================
-- Part 1: Protocol unit tests
-- ============================================================================
do
    local clockRef = { now = 100 }
    local LT = loadNamespace(clockRef)
    local P = LT.Protocol

    eq(P.VERSION, 1, "protocol version")
    eq(P.PREFIX, "LootTogether1", "protocol prefix")
    eq(P.MAX_PAYLOAD, 240, "max payload")
    eq(P.MAX_CHUNKS, 32, "max chunks")
    eq(P.MAX_ITEMS, 200, "max items")

    -- Escaping special characters (|, ;, ,, %)
    local special = "dungeon:A|B;C,D%25%ZZ"
    local esc = P.Escape(special)
    ok(not esc:find("|", 1, true), "escaped has no pipe")
    ok(not esc:find(";", 1, true), "escaped has no semicolon")
    ok(not esc:find(",", 1, true), "escaped has no comma")
    local unesc, uErr = P.Unescape(esc)
    eq(uErr, nil, "unescape no error")
    eq(unesc, special, "escape/unescape round-trip")

    -- Malformed percent escape rejected
    local badUnesc, badUErr = P.Unescape("abc%2Gdef")
    eq(badUnesc, nil, "malformed hex escape rejected")
    ok(badUErr ~= nil, "malformed hex escape error")
    local truncUnesc = P.Unescape("abc%")
    eq(truncUnesc, nil, "trailing % rejected")

    -- HELLO round-trip
    local helloRaw, hErr = P.EncodeHello("sess|1,2;3%a")
    eq(hErr, nil, "encode hello ok")
    ok(#helloRaw <= P.MAX_PAYLOAD, "hello <= 240")
    local helloPkt, hdErr = P.Decode(helloRaw)
    eq(hdErr, nil, "decode hello ok")
    eq(helloPkt.type, "HELLO", "hello type")
    eq(helloPkt.session, "sess|1,2;3%a", "hello session unescaped")

    -- REQUEST round-trip
    local reqRaw = P.EncodeRequest()
    eq(reqRaw, "1|R", "encode request")
    local reqPkt, rdErr = P.Decode(reqRaw)
    eq(rdErr, nil, "decode request ok")
    eq(reqPkt.type, "REQUEST", "request type")

    -- OPT_OUT round-trip
    local optRaw = P.EncodeOptOut("sess_42")
    local optPkt, odErr = P.Decode(optRaw)
    eq(odErr, nil, "decode opt_out ok")
    eq(optPkt.type, "OPT_OUT", "opt_out type")
    eq(optPkt.session, "sess_42", "opt_out session")

    -- Empty snapshot round-trip
    local emptyMsgs, eErr = P.EncodeSnapshot("s1", { revision = 7, items = {} })
    eq(eErr, nil, "encode empty snapshot ok")
    eq(#emptyMsgs, 2, "empty snapshot has BEGIN and END only")
    local bPkt = P.Decode(emptyMsgs[1])
    local endPkt = P.Decode(emptyMsgs[2])
    eq(bPkt.type, "SNAP_BEGIN", "empty begin type")
    eq(bPkt.totalChunks, 0, "empty totalChunks 0")
    eq(bPkt.itemCount, 0, "empty itemCount 0")
    eq(endPkt.type, "SNAP_END", "empty end type")
    eq(endPkt.revision, 7, "empty end revision 7")

    -- Multi-chunk snapshot with special characters in sources
    local manyItems = {}
    for i = 1, 35 do
        manyItems[i] = {
            itemID = 1000 + i,
            state = (i % 3 == 0) and "obtained" or "pending",
            evidence = (i % 3 == 0) and ((i % 2 == 0) and "inventory" or "manual") or "none",
            sources = { "dungeon:The Stockade|Wing;1,2%50", "manual" },
        }
    end
    local snapMsgs, sErr = P.EncodeSnapshot("s_multi", { revision = 12, items = manyItems })
    eq(sErr, nil, "encode multi-chunk snapshot ok")
    ok(#snapMsgs >= 4, "snapshot split into multiple chunks (" .. tostring(#snapMsgs) .. " msgs)")

    local decodedItems = {}
    local beginDecoded = P.Decode(snapMsgs[1])
    eq(beginDecoded.type, "SNAP_BEGIN", "multi begin")
    eq(beginDecoded.itemCount, 35, "multi itemCount")
    eq(beginDecoded.totalChunks, #snapMsgs - 2, "multi totalChunks matches")

    for i = 1, #snapMsgs do
        ok(#snapMsgs[i] <= P.MAX_PAYLOAD, "message " .. i .. " <= MAX_PAYLOAD (240)")
    end
    for i = 2, #snapMsgs - 1 do
        local cPkt, cErr = P.Decode(snapMsgs[i])
        eq(cErr, nil, "decode chunk " .. i)
        eq(cPkt.type, "SNAP_CHUNK", "chunk type")
        eq(cPkt.chunkIndex, i - 1, "chunk index")
        for j = 1, #cPkt.items do
            decodedItems[#decodedItems + 1] = cPkt.items[j]
        end
    end
    local endDecoded = P.Decode(snapMsgs[#snapMsgs])
    eq(endDecoded.type, "SNAP_END", "multi end")
    eq(#decodedItems, 35, "all 35 items round-tripped")
    eq(decodedItems[3].itemID, 1003, "item 3 ID")
    eq(decodedItems[3].state, "obtained", "item 3 state")
    eq(decodedItems[3].evidence, "manual", "item 3 evidence")
    eq(decodedItems[3].sources[1], "dungeon:The Stockade|Wing;1,2%50", "item 3 escaped source preserved")

    -- Reject > MAX_ITEMS (200)
    local tooMany = {}
    for i = 1, 201 do
        tooMany[i] = { itemID = i, state = "pending", evidence = "none", sources = { "manual" } }
    end
    local overMsgs, overErr = P.EncodeSnapshot("s_over", { revision = 1, items = tooMany })
    eq(overMsgs, nil, "over 200 items rejected")
    eq(overErr, "too_many_items", "too_many_items error")

    -- Strict Decode validation rejections
    local function expectReject(raw, label)
        local pkt, err = P.Decode(raw)
        eq(pkt, nil, label .. " -> nil")
        ok(err ~= nil, label .. " -> err")
    end

    expectReject(nil, "nil input")
    expectReject(12345, "number input")
    expectReject({}, "table input")
    expectReject("", "empty string")
    expectReject(secretToken, "secret value")
    expectReject(string.rep("a", 256), "oversized > 255 bytes")
    expectReject("1|H|abc\ndef", "newline control char")
    expectReject("2|R", "version mismatch v2")
    expectReject("0|R", "version mismatch v0")
    expectReject("1|Z|abc", "unknown type code")
    expectReject("1|R|extra", "request extra field")
    expectReject("1|H|", "hello empty session")
    expectReject("1|B|s1|1|0|5", "begin 0 chunks with 5 items")
    expectReject("1|B|s1|1|2|0", "begin 2 chunks with 0 items")
    expectReject("1|B|s1|1|33|5", "begin totalChunks > 32")
    expectReject("1|B|s1|1|1|201", "begin itemCount > 200")
    expectReject("1|B|s1|-1|1|1", "begin negative revision")
    expectReject("1|C|s1|1|0|1|100,p,n,manual", "chunk index 0")
    expectReject("1|C|s1|1|2|1|100,p,n,manual", "chunk index > totalChunks")
    expectReject("1|C|s1|1|1|33|100,p,n,manual", "chunk totalChunks > 32")
    expectReject("1|C|s1|1|1|1|0,p,n,manual", "itemID 0")
    expectReject("1|C|s1|1|1|1|-5,p,n,manual", "itemID negative")
    expectReject("1|C|s1|1|1|1|100,x,n,manual", "invalid state code")
    expectReject("1|C|s1|1|1|1|100,p,z,manual", "invalid evidence code")
    expectReject("1|C|s1|1|1|1|100,p,n", "missing sources")
    expectReject("1|C|s1|1|1|1|100,p,n,", "empty source")
    expectReject("1|C|s1|1|1|1|", "empty records")
    expectReject("1|C|s1|1|1|1|100,p,n,manual;", "trailing semicolon empty record")
end

-- ============================================================================
-- Part 2: Simulated Multi-Peer Party Bus for PartySync tests
-- ============================================================================
local function createPartyBus()
    local bus = {
        clock = { now = 1000.0 },
        channel = "PARTY",
        members = {}, -- list of peer objects in party
        timers = {},  -- { fireAt, fn }
        sentLog = {}, -- { sender, prefix, payload, channel }
        intercept = nil, -- optional function(senderFullName, prefix, payload, channel) -> boolean (true = handled)
    }

    function bus:AddPeer(name, realm, classFile, hasAddon)
        local fullName = name .. "-" .. realm
        local peerObj = {
            name = name,
            realm = realm,
            fullName = fullName,
            classFile = classFile or "WARRIOR",
            hasAddon = (hasAddon ~= false),
            inCombat = false,
            peerChangeCount = 0,
        }

        if peerObj.hasAddon then
            local LT = loadNamespace(bus.clock)
            peerObj.LT = LT
            peerObj.rawDB = {}
            LT.Storage.Init(peerObj.rawDB, LT.Compat)
            LT.Wishlist.Init(LT.Storage, LT.Compat, function()
                if LT.Storage.GetSharingEnabled() then
                    LT.PartySync.PublishSnapshot(false)
                end
            end)

            peerObj.transport = {
                RegisterPrefix = function(prefix)
                    return true, "registered"
                end,
                Send = function(prefix, payload, channel)
                    bus.sentLog[#bus.sentLog + 1] = {
                        sender = fullName,
                        prefix = prefix,
                        payload = payload,
                        channel = channel,
                    }
                    if type(bus.intercept) == "function" and bus.intercept(fullName, prefix, payload, channel) then
                        return true, "intercepted"
                    end
                    -- Deliver to all party members (including self, to test self-echo ignoring!)
                    for i = 1, #bus.members do
                        local m = bus.members[i]
                        if m.hasAddon and m.LT and m.LT.PartySync then
                            m.LT.PartySync.OnAddonMessage(prefix, payload, channel, fullName)
                        end
                    end
                    return true, "ok"
                end,
                GetChannel = function()
                    if not peerObj.inParty then
                        return nil
                    end
                    return bus.channel
                end,
                GetRoster = function()
                    local roster = {
                        {
                            unit = "player",
                            name = peerObj.name,
                            realm = peerObj.realm,
                            fullName = peerObj.fullName,
                            classFile = peerObj.classFile,
                            guid = "Player-" .. peerObj.name,
                            isSelf = true,
                        },
                    }
                    if not peerObj.inParty then
                        return roster
                    end
                    local idx = 1
                    for i = 1, #bus.members do
                        local m = bus.members[i]
                        if m ~= peerObj then
                            roster[#roster + 1] = {
                                unit = "party" .. idx,
                                name = m.name,
                                realm = m.realm,
                                fullName = m.fullName,
                                classFile = m.classFile,
                                guid = "Player-" .. m.name,
                                isSelf = false,
                            }
                            idx = idx + 1
                        end
                    end
                    return roster
                end,
                GetTime = function()
                    return bus.clock.now
                end,
                InCombat = function()
                    return peerObj.inCombat
                end,
                After = function(delay, fn)
                    bus.timers[#bus.timers + 1] = {
                        fireAt = bus.clock.now + (delay or 0),
                        fn = fn,
                    }
                end,
            }

            LT.PartySync.Init(LT.Wishlist, LT.Storage, LT.Compat, peerObj.transport, function()
                peerObj.peerChangeCount = peerObj.peerChangeCount + 1
            end)
        end

        return peerObj
    end

    function bus:JoinParty(peerObj)
        peerObj.inParty = true
        bus.members[#bus.members + 1] = peerObj
    end

    function bus:LeaveParty(peerObj)
        peerObj.inParty = false
        local kept = {}
        for i = 1, #bus.members do
            if bus.members[i] ~= peerObj then
                kept[#kept + 1] = bus.members[i]
            end
        end
        bus.members = kept
    end

    function bus:NotifyRosterAll()
        for i = 1, #bus.members do
            local m = bus.members[i]
            if m.hasAddon then
                m.LT.PartySync.OnRosterUpdate()
            end
        end
    end

    function bus:Advance(dt)
        local target = bus.clock.now + dt
        while true do
            local nextIdx = nil
            local nextTime = nil
            for i = 1, #bus.timers do
                local t = bus.timers[i]
                if t.fireAt <= target and (not nextTime or t.fireAt < nextTime) then
                    nextTime = t.fireAt
                    nextIdx = i
                end
            end
            if not nextIdx then
                break
            end
            local timer = table.remove(bus.timers, nextIdx)
            bus.clock.now = timer.fireAt
            timer.fn()
        end
        bus.clock.now = target
    end

    return bus
end

local function findPeer(peers, name)
    for i = 1, #peers do
        if peers[i].name == name then
            return peers[i]
        end
    end
    return nil
end

-- ============================================================================
-- Test 2A: Register, GetStatus, Opt-out Default, 2-Player Sync, Atomic Replacement
-- ============================================================================
do
    local bus = createPartyBus()
    local alice = bus:AddPeer("Alice", "ForeverRealm", "MAGE", true)
    local bob = bus:AddPeer("Bob", "ForeverRealm", "PALADIN", true)

    local regOk, regStatus = alice.LT.PartySync.Register()
    eq(regOk, true, "register prefix ok")
    eq(regStatus, "registered", "register prefix status")

    local st = alice.LT.PartySync.GetStatus()
    eq(st.prefixStatus, "registered", "status prefixStatus")
    eq(st.sharingEnabled, false, "sharing defaults to false")
    eq(st.channel, nil, "solo channel nil")
    eq(st.liveVerified, false, "liveVerified always false")

    -- Join party while sharing is OFF (default)
    bus:JoinParty(alice)
    bus:JoinParty(bob)
    bus:NotifyRosterAll()
    bus:Advance(2.0)

    -- Add items while sharing is OFF: no SNAP_BEGIN should be sent
    alice.LT.Wishlist.Add(1001, "dungeon:The Stockade", "Bazil Thredd", 0)
    bob.LT.Wishlist.Add(1002, "dungeon:The Stockade", "Kam Deepfury", 0)
    bus:Advance(2.0)

    local snapSentWhileOff = 0
    for i = 1, #bus.sentLog do
        if bus.sentLog[i].payload:find("|B|", 1, true) then
            snapSentWhileOff = snapSentWhileOff + 1
        end
    end
    eq(snapSentWhileOff, 0, "no snapshot broadcast while sharing disabled")

    -- Both see each other as "unknown" (heard HELLO/REQUEST, no snapshot yet)
    local bobFromAlice = findPeer(alice.LT.PartySync.GetPeers(), "Bob")
    eq(bobFromAlice.status, "unknown", "peer status unknown after HELLO without snapshot")

    -- Enable sharing for Alice and Bob
    alice.LT.PartySync.SetSharingEnabled(true)
    bob.LT.PartySync.SetSharingEnabled(true)
    bus:Advance(2.0)

    bobFromAlice = findPeer(alice.LT.PartySync.GetPeers(), "Bob")
    local aliceFromBob = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    eq(bobFromAlice.status, "synced", "Alice sees Bob synced")
    eq(aliceFromBob.status, "synced", "Bob sees Alice synced")
    ok(bobFromAlice.items[1002] ~= nil and bobFromAlice.items[1002].state == "pending", "Alice sees Bob's pending item 1002")
    ok(aliceFromBob.items[1001] ~= nil and aliceFromBob.items[1001].state == "pending", "Bob sees Alice's pending item 1001")

    -- Local Wishlist was NEVER mutated by peer packets
    eq(alice.LT.Wishlist.Has(1002), false, "Alice local wishlist not mutated by Bob's item")
    eq(bob.LT.Wishlist.Has(1001), false, "Bob local wishlist not mutated by Alice's item")

    -- Group item summary (all & filtered)
    alice.LT.Wishlist.Add(1002, "dungeon:The Stockade", "Kam Deepfury", 0)
    alice.LT.Wishlist.MarkObtained(1001, "inventory", 1)
    bus:Advance(2.0)

    local summary = bob.LT.PartySync.GetGroupItemSummary("dungeon:The Stockade")
    eq(#summary, 2, "group summary has 2 unique items")
    eq(summary[1].itemID, 1001, "summary[1] is 1001")
    eq(#summary[1].pending, 0, "1001 pending empty")
    eq(#summary[1].obtained, 1, "1001 obtained count 1")
    eq(summary[1].obtained[1], "Alice", "1001 obtained by Alice")
    eq(summary[2].itemID, 1002, "summary[2] is 1002")
    eq(#summary[2].pending, 2, "1002 pending by Alice and Bob")
    eq(summary[2].pending[1], "Alice", "1002 pending sorted[1] Alice")
    eq(summary[2].pending[2], "Bob", "1002 pending sorted[2] Bob")

    -- Atomic replacement on item removal & re-add
    alice.LT.Wishlist.Remove(1001)
    bus:Advance(2.0)
    aliceFromBob = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    eq(aliceFromBob.items[1001], nil, "removed item 1001 gone from Bob's view of Alice")
    ok(aliceFromBob.items[1002] ~= nil, "remaining item 1002 still present")

    alice.LT.Wishlist.Add(1001, "manual", "Manual", 0)
    bus:Advance(2.0)
    aliceFromBob = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    ok(aliceFromBob.items[1001] ~= nil and aliceFromBob.items[1001].state == "pending", "re-added item 1001 visible again")

    -- Opt-out clears outbound queue, sends OPT_OUT, and clears peer items
    alice.LT.PartySync.SetSharingEnabled(false)
    bus:Advance(1.0)
    aliceFromBob = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    eq(aliceFromBob.status, "opted_out", "Bob sees Alice opted_out")
    eq(next(aliceFromBob.items), nil, "opted_out peer items cleared")
end

-- ============================================================================
-- Test 2B: 5-Player Party Scenario (4 addon users + 1 non-addon peer)
-- ============================================================================
do
    local bus = createPartyBus()
    local p1 = bus:AddPeer("Tank", "RealmA", "WARRIOR", true)
    local p2 = bus:AddPeer("Healer", "RealmA", "PRIEST", true)
    local p3 = bus:AddPeer("Mage", "RealmA", "MAGE", true)
    local p4 = bus:AddPeer("Rogue", "RealmA", "ROGUE", true)
    local p5 = bus:AddPeer("Pug", "RealmA", "HUNTER", false) -- no addon

    local all = { p1, p2, p3, p4, p5 }
    for i = 1, #all do
        bus:JoinParty(all[i])
    end
    bus:NotifyRosterAll()
    bus:Advance(1.0)

    p1.LT.Wishlist.Add(5001, "dungeon:The Stockade", "Boss1", 0)
    p2.LT.Wishlist.Add(5001, "dungeon:The Stockade", "Boss1", 0)
    p3.LT.Wishlist.Add(5002, "dungeon:The Stockade", "Boss2", 0)
    p4.LT.Wishlist.Add(5001, "dungeon:The Stockade", "Boss1", 0)
    p4.LT.Wishlist.MarkObtained(5001, "manual", 1)

    for i = 1, 4 do
        all[i].LT.PartySync.SetSharingEnabled(true)
    end
    bus:Advance(5.0)

    local peersFromTank = p1.LT.PartySync.GetPeers()
    eq(#peersFromTank, 4, "5-player party has 4 non-self peers")
    eq(findPeer(peersFromTank, "Healer").status, "synced", "Healer synced")
    eq(findPeer(peersFromTank, "Mage").status, "synced", "Mage synced")
    eq(findPeer(peersFromTank, "Rogue").status, "synced", "Rogue synced")
    eq(findPeer(peersFromTank, "Pug").status, "no_addon", "Pug shows no_addon")

    local sum = p1.LT.PartySync.GetGroupItemSummary("dungeon:The Stockade")
    eq(#sum, 2, "5-player summary has 2 items")
    eq(sum[1].itemID, 5001, "5001 first")
    eq(table.concat(sum[1].pending, ","), "Healer,Tank", "5001 pending Healer,Tank")
    eq(table.concat(sum[1].obtained, ","), "Rogue", "5001 obtained Rogue")
    eq(sum[2].itemID, 5002, "5002 second")
    eq(table.concat(sum[2].pending, ","), "Mage", "5002 pending Mage")
end

-- ============================================================================
-- Test 2C: Out-of-Order & Duplicate Chunks, Incomplete/Expired Assembly, Stale Revision
-- ============================================================================
do
    local bus = createPartyBus()
    local alice = bus:AddPeer("Alice", "RealmA", "MAGE", true)
    local bob = bus:AddPeer("Bob", "RealmA", "WARRIOR", true)

    bus:JoinParty(alice)
    bus:JoinParty(bob)
    bus:NotifyRosterAll()
    bus:Advance(1.0)

    -- Build a multi-chunk snapshot manually (30 items -> >= 3 chunks)
    local items = {}
    for i = 1, 30 do
        items[i] = {
            itemID = 2000 + i,
            state = "pending",
            evidence = "none",
            sources = { "dungeon:The Stockade" },
        }
    end
    local P = alice.LT.Protocol
    local msgs = P.EncodeSnapshot("sess_ooo", { revision = 5, items = items })
    ok(#msgs >= 5, "encoded >= 3 chunks for out-of-order test")

    local beginMsg = msgs[1]
    local endMsg = msgs[#msgs]
    local chunkCount = #msgs - 2

    -- Deliver SNAP_BEGIN, then chunks in reverse order with a duplicate chunk 1
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, beginMsg, "PARTY", alice.fullName)
    for c = chunkCount, 1, -1 do
        bob.LT.PartySync.OnAddonMessage(P.PREFIX, msgs[1 + c], "PARTY", alice.fullName)
    end
    -- Duplicate chunk 1
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, msgs[2], "PARTY", alice.fullName)

    -- Before SNAP_END, peer should NOT be synced yet (atomic commit only on SNAP_END)
    local aPeer = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    ok(aPeer.status ~= "synced", "not synced before SNAP_END")

    -- Deliver SNAP_END -> atomic commit!
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, endMsg, "PARTY", alice.fullName)
    aPeer = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    eq(aPeer.status, "synced", "synced after out-of-order + duplicate chunks + SNAP_END")
    eq(aPeer.revision, 5, "revision 5 committed")
    ok(aPeer.items[2001] ~= nil and aPeer.items[2030] ~= nil, "first and last items present")

    -- Stale revision rejection (same session, rev 3 < rev 5)
    local staleMsgs = P.EncodeSnapshot("sess_ooo", { revision = 3, items = { { itemID = 9999, state = "pending", evidence = "none", sources = { "manual" } } } })
    for i = 1, #staleMsgs do
        bob.LT.PartySync.OnAddonMessage(P.PREFIX, staleMsgs[i], "PARTY", alice.fullName)
    end
    aPeer = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    eq(aPeer.revision, 5, "stale revision 3 rejected; still rev 5")
    eq(aPeer.items[9999], nil, "stale item not applied")

    -- Incomplete assembly (missing chunk before SNAP_END) must NOT overwrite existing rev 5
    local incMsgs = P.EncodeSnapshot("sess_ooo", { revision = 6, items = items })
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, incMsgs[1], "PARTY", alice.fullName)
    -- Skip chunk 1, send only chunk 2 and SNAP_END
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, incMsgs[3], "PARTY", alice.fullName)
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, incMsgs[#incMsgs], "PARTY", alice.fullName)
    aPeer = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    eq(aPeer.revision, 5, "incomplete assembly did not overwrite rev 5")

    -- Expired assembly (> 15s between BEGIN and END) discarded
    local expMsgs = P.EncodeSnapshot("sess_ooo", { revision = 7, items = { { itemID = 8888, state = "pending", evidence = "none", sources = { "manual" } } } })
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, expMsgs[1], "PARTY", alice.fullName)
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, expMsgs[2], "PARTY", alice.fullName)
    bus:Advance(20.0) -- exceeds 15s ASSEMBLY_TIMEOUT
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, expMsgs[3], "PARTY", alice.fullName)
    aPeer = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    eq(aPeer.revision, 5, "expired assembly discarded")

    -- New session with lower revision (e.g. peer reloaded UI) IS accepted
    local newSessMsgs = P.EncodeSnapshot("sess_reloaded", { revision = 1, items = { { itemID = 7777, state = "obtained", evidence = "manual", sources = { "manual" } } } })
    for i = 1, #newSessMsgs do
        bob.LT.PartySync.OnAddonMessage(P.PREFIX, newSessMsgs[i], "PARTY", alice.fullName)
    end
    aPeer = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    eq(aPeer.revision, 1, "new session rev 1 accepted")
    ok(aPeer.items[7777] ~= nil and aPeer.items[7777].state == "obtained", "new session item applied")

    -- Stale timeout (> 120s without hearing from peer)
    bus:Advance(125.0)
    aPeer = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    eq(aPeer.status, "stale", "peer becomes stale after 120s silence")
end

-- ============================================================================
-- Test 2D: Security (Off-Roster, Secret Values, Wrong Dist/Prefix), Combat Defer + Flush, Roster Leave
-- ============================================================================
do
    local bus = createPartyBus()
    local alice = bus:AddPeer("Alice", "RealmA", "MAGE", true)
    local bob = bus:AddPeer("Bob", "RealmA", "WARRIOR", true)

    bus:JoinParty(alice)
    bus:JoinParty(bob)
    bus:NotifyRosterAll()
    bus:Advance(1.0)

    local P = bob.LT.Protocol
    local bobRevBefore = bob.rawDB.revision

    -- Off-roster sender rejected
    local strangerMsgs = P.EncodeSnapshot("s_stranger", { revision = 1, items = { { itemID = 6666, state = "pending", evidence = "none", sources = { "manual" } } } })
    for i = 1, #strangerMsgs do
        bob.LT.PartySync.OnAddonMessage(P.PREFIX, strangerMsgs[i], "PARTY", "Stranger-RealmA")
    end
    eq(#bob.LT.PartySync.GetPeers(), 1, "off-roster sender not added to peers")
    eq(findPeer(bob.LT.PartySync.GetPeers(), "Stranger"), nil, "Stranger rejected")

    -- Wrong distribution (GUILD, RAID) rejected
    for i = 1, #strangerMsgs do
        bob.LT.PartySync.OnAddonMessage(P.PREFIX, strangerMsgs[i], "GUILD", alice.fullName)
        bob.LT.PartySync.OnAddonMessage(P.PREFIX, strangerMsgs[i], "RAID", alice.fullName)
    end
    eq(findPeer(bob.LT.PartySync.GetPeers(), "Alice").status, "unknown", "GUILD/RAID messages ignored")

    -- Wrong prefix rejected
    for i = 1, #strangerMsgs do
        bob.LT.PartySync.OnAddonMessage("OtherAddon1", strangerMsgs[i], "PARTY", alice.fullName)
    end
    eq(findPeer(bob.LT.PartySync.GetPeers(), "Alice").status, "unknown", "wrong prefix ignored")

    -- Secret values in any argument rejected safely without error
    bob.LT.PartySync.OnAddonMessage(secretToken, strangerMsgs[1], "PARTY", alice.fullName)
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, secretToken, "PARTY", alice.fullName)
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, strangerMsgs[1], secretToken, alice.fullName)
    bob.LT.PartySync.OnAddonMessage(P.PREFIX, strangerMsgs[1], "PARTY", secretToken)
    eq(bob.rawDB.revision, bobRevBefore, "Bob storage revision untouched by all incoming traffic")

    -- Combat defer + flush on OnCombatEnded
    alice.LT.Wishlist.Add(3001, "manual", "Manual", 0)
    alice.inCombat = true
    local logCountBefore = #bus.sentLog
    alice.LT.PartySync.SetSharingEnabled(true)
    bus:Advance(2.0)

    local aStatus = alice.LT.PartySync.GetStatus()
    eq(aStatus.inCombat, true, "Alice in combat")
    ok(aStatus.queueDepth > 0, "outbound packets queued while in combat")
    eq(#bus.sentLog, logCountBefore, "0 packets sent while in combat")

    -- Combat ends -> flush deferred queue
    alice.inCombat = false
    alice.LT.PartySync.OnCombatEnded()
    bus:Advance(2.0)

    eq(alice.LT.PartySync.GetStatus().queueDepth, 0, "outbound queue drained after combat ended")
    local aliceFromBob = findPeer(bob.LT.PartySync.GetPeers(), "Alice")
    eq(aliceFromBob.status, "synced", "Bob received Alice's deferred snapshot after combat")
    ok(aliceFromBob.items[3001] ~= nil, "item 3001 synced after combat flush")

    -- Roster leave clears peer state
    bus:LeaveParty(alice)
    alice.LT.PartySync.OnRosterUpdate()
    bob.LT.PartySync.OnRosterUpdate()
    eq(#alice.LT.PartySync.GetPeers(), 0, "solo Alice clears all peers")
    eq(#bob.LT.PartySync.GetPeers(), 0, "Bob prunes departed Alice")

    -- Verify Bob's local Wishlist was NEVER mutated throughout entire test
    eq(#bob.LT.Wishlist.List(), 0, "Bob local wishlist still completely empty")
    eq(bob.rawDB.revision, bobRevBefore, "Bob local storage revision still unchanged")
end

print("PASS: test_protocol_partysync (" .. checks .. " assertions)")
