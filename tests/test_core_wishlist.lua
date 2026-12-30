-- Unit tests for Compat, Storage, and Wishlist (Lua 5.1)
local LT = {}
local function loadMod(path)
    assert(loadfile("LootTogether/" .. path))("LootTogether", LT)
end

local checks = 0
local function eq(actual, expected, label)
    checks = checks + 1
    assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

local secret = {}
issecretvalue = function(v) return v == secret end
GetTime = function() return 1000 end

loadMod("Compat.lua")
loadMod("Storage.lua")
loadMod("Wishlist.lua")

local C = LT.Compat
local S = LT.Storage
local W = LT.Wishlist

-- Compat tests
eq(C.PositiveID(159), 159, "positive int")
eq(C.PositiveID("159"), 159, "positive string")
eq(C.PositiveID(0), nil, "zero rejected")
eq(C.PositiveID(-5), nil, "negative rejected")
eq(C.PositiveID(1.25), nil, "fraction rejected")
eq(C.PositiveID(secret), nil, "secret rejected")
eq(C.ParseItemID("|cff9d9d9d|Hitem:159::::::::1:::::::::|h[Refreshing Spring Water]|h|r"), 159, "parse item link")
eq(C.ParseItemID("item:5191"), 5191, "parse short item string")
eq(C.ParseItemID(secret), nil, "parse secret rejected")

-- Storage init & migration tests
local raw = {
    revision = 4,
    goals = {
        ["101"] = { itemID = 101, state = "obtained", evidence = "inventory", sources = { ["dungeon:The Stockade"] = true }, baselineCount = 0, observedCount = 1 },
        ["bad"] = { itemID = -1, state = "pending" },
        ["102"] = { itemID = 102, state = "pending", sources = {} }, -- missing baseline must stay nil
    }
}
local db = S.Init(raw, C)
eq(db.schemaVersion, 1, "migrated to schema 1")
eq(db.revision, 4, "revision preserved")
eq(db.sharingEnabled, false, "sharing defaults to false")
eq(db.goals["bad"], nil, "invalid goal stripped")
eq(db.goals["101"].state, "obtained", "valid goal preserved")
eq(db.goals["102"].baselineCount, nil, "absent baseline NOT coerced to 0")
eq(db.goals["102"].sources["manual"], true, "empty sources defaulted to manual")

-- Wishlist tests
local events = {}
W.Init(S, C, function(reason, id) events[#events + 1] = reason .. ":" .. tostring(id) end)

-- Add already-owned item: must NOT silently auto-complete
local g1, err1, isNew1 = W.Add(200, "dungeon:The Stockade", "Bazil Thredd", 2)
eq(err1, nil, "add valid item")
eq(isNew1, true, "isNew true")
eq(g1.state, "pending", "already owned stays pending on add")
eq(g1.alreadyOwnedOnAdd, true, "alreadyOwnedOnAdd flagged")
eq(g1.baselineCount, 2, "baseline recorded as 2")
eq(db.revision, 5, "revision bumped on add")

-- Duplicate add from another source merges without creating duplicate goal
local g1b, err1b, isNew1b = W.Add("|Hitem:200::::::::1|h[Test]|h", "dungeon:Deadmines", "VanCleef", 2)
eq(err1b, nil, "merge source no error")
eq(isNew1b, false, "isNew false on merge")
eq(g1b.sources["dungeon:The Stockade"] and g1b.sources["dungeon:Deadmines"], true, "both sources present")
eq(#W.List(), 3, "no duplicate goal created")

-- Mark obtained & historical persistence
local okM = W.MarkObtained(200, "inventory", 3)
eq(okM, true, "mark obtained")
eq(W.Get(200).state, "obtained", "state obtained")
eq(W.Get(200).evidence, "inventory", "evidence inventory")

-- Reset with existing inventory records current count as baseline
local okR = W.Reset(200, 3)
eq(okR, true, "reset ok")
eq(W.Get(200).state, "pending", "state pending after reset")
eq(W.Get(200).evidence, "manual", "evidence manual after reset")
eq(W.Get(200).baselineCount, 3, "baseline preserves current stock 3")

-- Reset with unknown (nil) count sets baseline to nil
W.Reset(200, nil)
eq(W.Get(200).baselineCount, nil, "reset with unknown sets nil baseline")
-- First readable count establishes baseline without auto-completing
W.UpdateObservedCount(200, 4)
eq(W.Get(200).baselineCount, 4, "first readable observation sets baseline")
eq(W.Get(200).state, "pending", "does not auto-complete on baseline discovery")

-- Partial source remove vs full remove
W.Remove(200, "dungeon:Deadmines")
eq(W.Has(200), true, "goal remains with other source")
eq(W.Get(200).sources["dungeon:Deadmines"], nil, "source removed")
W.Remove(200)
eq(W.Has(200), false, "goal fully removed")

-- Snapshot determinism
local snap = W.GetSnapshot()
eq(snap.revision, db.revision, "snapshot revision matches db")
eq(#snap.items, 2, "snapshot item count")
eq(snap.items[1].itemID, 101, "snapshot sorted by itemID")

print("PASS: test_core_wishlist (" .. checks .. " assertions)")
