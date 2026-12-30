-- Unit tests for JournalAdapter and Acquisition (Lua 5.1)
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
GetTime = function() return 2000 end

local bagCounts = {}
C_Item = {
    GetItemCount = function(id, includeBank)
        eq(includeBank, false, "GetItemCount excludes bank")
        return bagCounts[id]
    end
}
local deferred = {}
C_Timer = {
    After = function(_, fn) deferred[#deferred + 1] = fn end
}

loadMod("Compat.lua")
loadMod("Storage.lua")
loadMod("JournalAdapter.lua")
loadMod("Wishlist.lua")
loadMod("Acquisition.lua")

local C = LT.Compat
local S = LT.Storage
local J = LT.Journal
local W = LT.Wishlist
local A = LT.Acquisition

-- Journal missing gracefully
eq(J.IsAvailable(), false, "journal missing")
local dList, dErr = J.ListDungeons()
eq(dList, nil, "no dungeons when missing")
eq(type(dErr), "string", "error returned when missing")

-- Mock DungeonJournal 4.0.2 structure
local bossALoot = { {159}, {5191}, {0}, {-2} }
ForeverDungeonJournal_NS = {
    ORDER = { "The Stockade", "Deadmines" },
    DB = {
        ["The Stockade"] = {
            bosses = {
                { name = "Targorr the Dread", loot = bossALoot },
                { name = "Bazil Thredd", loot = { {5191}, {5192} }, probableLoot = { {9999} } },
                { name = "Recipes", recipeTab = true, loot = { {8888} } },
                { name = "Trash", trash = true, loot = { {5193} } },
            }
        },
        ["Deadmines"] = { bosses = {} }
    },
    GetBossSharedLoot = function(dKey, boss)
        if dKey == "The Stockade" and boss.name == "Targorr the Dread" then
            return { {5192}, {5194} }
        end
        return nil
    end,
    GetSelectedDungeon = function() return "The Stockade" end,
    CurrentDungeon = function() return "The Stockade" end,
}

eq(J.IsAvailable(), true, "journal available")
local dungeons = J.ListDungeons()
eq(#dungeons, 2, "two dungeons")
eq(dungeons[1], "The Stockade", "first dungeon order")
eq(J.GetSelectedDungeon(), "The Stockade", "selected dungeon")
eq(J.GetCurrentDungeon(), "The Stockade", "current dungeon")

local items, err, meta = J.ListLoot("The Stockade")
eq(err, nil, "list loot no error")
eq(meta.totalUnique, 5, "5 unique confirmed items (recipeTab and probableLoot excluded)")
eq(meta.unresolved, 2, "2 unresolved rows")
eq(meta.incomplete, false, "shared loot available")
eq(items[1].itemID, 159, "sorted item 1")
eq(items[2].itemID, 5191, "sorted item 2")
eq(#items[2].sources, 2, "5191 aggregated from 2 bosses")
eq(items[3].itemID, 5192, "5192 from boss + shared")
eq(#items[3].sources, 2, "5192 aggregated sources")
eq(#bossALoot, 4, "upstream table untouched")

-- Acquisition tests
S.Init({}, C)
W.Init(S, C)
A.Init(W, C)

-- Case 1: Normal acquisition 0 -> 5 (Refreshing Spring Water scenario)
bagCounts[159] = 0
W.Add(159, "manual", "Vendor Test", A.ReadCount(159))
eq(W.Get(159).baselineCount, 0, "baseline 0")
bagCounts[159] = 5
local r1 = A.Reconcile("BAG_UPDATE_DELAYED")
eq(#r1.completed, 1, "159 completed on 0->5")
eq(W.Get(159).state, "obtained", "159 obtained")
eq(W.Get(159).evidence, "inventory", "159 evidence inventory")
eq(W.Get(159).observedCount, 5, "159 observed 5")

-- Case 2: Selling/using obtained item keeps historical completion
bagCounts[159] = 0
A.Reconcile("BAG_UPDATE_DELAYED")
eq(W.Get(159).state, "obtained", "historical completion preserved after selling")
eq(W.Get(159).observedCount, 0, "observedCount updated to 0")

-- Case 3: Already-owned item on add does not auto-complete; requires increase
bagCounts[5191] = 1
W.Add(5191, "dungeon:The Stockade", "Bazil Thredd", A.ReadCount(5191))
eq(W.Get(5191).alreadyOwnedOnAdd, true, "flagged already owned")
local r2 = A.Reconcile("login")
eq(#r2.completed, 0, "no false completion for existing stock")
eq(W.Get(5191).state, "pending", "still pending at count 1")

-- Case 4: Manual reset with existing stock 1 does not immediately re-complete
W.MarkObtained(5191, "manual", 1)
W.Reset(5191, A.ReadCount(5191))
local r3 = A.Reconcile("post_reset")
eq(#r3.completed, 0, "reset not defeated by existing stock")
eq(W.Get(5191).state, "pending", "still pending after reset")

-- If player drops/sells stock (1->0) then loots new copy (0->1), it completes!
bagCounts[5191] = 0
A.Reconcile("sold_old")
eq(W.Get(5191).baselineCount, 0, "baseline lowered when stock dropped")
bagCounts[5191] = 1
local r4 = A.Reconcile("looted_new")
eq(#r4.completed, 1, "completed on new drop after selling old stock")
eq(W.Get(5191).state, "obtained", "5191 obtained")

-- Case 5: Restricted / secret count is unknown, never 0, never completes
bagCounts[5192] = secret
W.Add(5192, "dungeon:The Stockade", "Bazil Thredd", A.ReadCount(5192))
eq(W.Get(5192).baselineCount, nil, "secret count stored as nil baseline")
local r5 = A.Reconcile("combat")
eq(#r5.unknown, 1, "5192 reported unknown")
eq(#r5.completed, 0, "secret does not complete")
-- First readable count after combat establishes baseline (2), does NOT complete
bagCounts[5192] = 2
local r6 = A.Reconcile("PLAYER_REGEN_ENABLED")
eq(#r6.completed, 0, "first readable baseline does not auto-complete")
eq(W.Get(5192).baselineCount, 2, "baseline established as 2")
-- Next increase (2 -> 3) completes
bagCounts[5192] = 3
local r7 = A.Reconcile("BAG_UPDATE_DELAYED")
eq(#r7.completed, 1, "2->3 completes")

-- Case 6: Debounced ScheduleReconcile coalesces bursts
deferred = {}
A.ScheduleReconcile("burst1")
A.ScheduleReconcile("burst2")
eq(#deferred, 1, "coalesced into single timer")
deferred[1]()
A.ScheduleReconcile("burst3")
eq(#deferred, 2, "can schedule again after firing")

print("PASS: test_journal_acquisition (" .. checks .. " assertions)")
