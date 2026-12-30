local LT = {}
local function loadAddon(file)
    assert(loadfile("LootTogetherProbe/" .. file))("LootTogetherProbe", LT)
end
local checks = 0
local function eq(actual, expected, label)
    checks = checks + 1
    assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
loadAddon("JournalAdapter.lua")
local J = LT.Journal
eq(J.Namespace(), nil, "missing journal")
eq(J.PositiveID("-1"), nil, "negative ID")
eq(J.PositiveID(0), nil, "zero ID")
eq(J.PositiveID("42"), 42, "numeric string")
eq(J.PositiveID(1.5), nil, "fraction")
local secret = {}
issecretvalue = function(v) return v == secret end
eq(J.PositiveID(secret), nil, "restricted ID")
local sourceRows = {{101}, {0}, {-1}, {102}}
ForeverDungeonJournal_NS = {
    ORDER = {"Test"},
    DB = {Test = {bosses = {
        {name = "A", loot = sourceRows},
        {name = "B", loot = {{101}, {103}}, probableLoot = {{444}}},
        {name = "Recipe", recipeTab = true, loot = {{666}}},
        {name = "Trash", trash = true, loot = {{104}}},
    }}},
    GetBossSharedLoot = function(_, boss) if boss.name == "A" then return {{103}, {105}} end end,
    GetSelectedDungeon = function() return "Test" end,
}
eq(J.Dungeons()[1], "Test", "ordered journal")
eq(J.SelectedDungeon(), "Test", "selected")
local rows, err, unresolved, incomplete = J.Loot("Test")
eq(err, nil, "no error")
eq(#rows, 5, "deduplicated ids")
eq(rows[1].id, 101, "numeric order")
eq(rows[1].sources.A and rows[1].sources.B, true, "aggregated source")
eq(rows[3].id, 103, "shared included")
eq(rows[3].sources.A and rows[3].sources.B, true, "shared aggregated")
eq(unresolved, 2, "unknown row count")
eq(incomplete, false, "shared available")
eq(#sourceRows, 4, "upstream data unchanged")
eq(sourceRows[1][1], 101, "upstream id unchanged")
eq(J.Loot("Missing"), nil, "unknown dungeon")
ForeverDungeonJournal_NS.GetBossSharedLoot = nil
local _, _, _, partial = J.Loot("Test")
eq(partial, true, "missing shared capability")
local eventHandler, logs, sends = nil, {}, {}
local oldPrint = print
print = function(s) logs[#logs+1] = s end
SlashCmdList = {}
CreateFrame = function()
    return {RegisterEvent = function() end, SetScript = function(_, _, fn) eventHandler = fn end}
end
local currentCount, clock, grouped, combat = 0, 10, true, false
C_Item = {GetItemCount = function(id, bank) eq(id, 101, "watch ID"); eq(bank, false, "bank excluded"); return currentCount end}
C_ChatInfo = {RegisterAddonMessagePrefix = function(p) eq(p, "LTProbe1", "prefix"); return true end,
    SendAddonMessage = function(p,m,c) sends[#sends+1] = {p,m,c}; return 0 end}
GetTime = function() return clock end
IsInGroup = function() return grouped end
IsInRaid = function() return false end
InCombatLockdown = function() return combat end
loadAddon("Probe.lua")
local function event(name, ...) eventHandler(nil, name, ...) end
local function cmd(s) SlashCmdList.LOOTTOGETHERPROBE(s) end
event("PLAYER_LOGIN")
cmd("watch 101")
eq(LootTogetherProbeDB.watched, 101, "watch persisted")
currentCount = 1
event("BAG_UPDATE_DELAYED")
eq(logs[#logs]:find("item 101: 1", 1, true) ~= nil, true, "count observed")
currentCount = secret
event("PLAYER_EQUIPMENT_CHANGED")
eq(logs[#logs]:find("unknown", 1, true) ~= nil, true, "restricted count unknown")
local before = #logs
event("CHAT_MSG_ADDON", secret, "PING|1", "PARTY", "Test")
eq(#logs, before, "restricted message ignored")
cmd("ping")
eq(#sends, 1, "party send")
eq(sends[1][3], "PARTY", "party channel")
cmd("ping")
eq(#sends, 1, "throttling")
clock = 20
combat = true
cmd("ping")
eq(#sends, 1, "combat blocked")
combat = false
grouped = false
cmd("ping")
eq(#sends, 1, "solo blocked")
grouped = true
event("CHAT_MSG_ADDON", "LTProbe1", "PING|1", "PARTY", "Test")
eq(logs[#logs]:find("Test", 1, true) ~= nil, true, "test ping received")
cmd("stop")
eq(LootTogetherProbeDB.watched, nil, "watch cleared")
print = oldPrint
print("PASS: " .. checks .. " synthetic assertions (not live-game testing)")
