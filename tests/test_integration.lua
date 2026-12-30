-- End-to-end integration test loading all production modules in TOC order (Lua 5.1)

local checks = 0
local function eq(actual, expected, label)
    checks = checks + 1
    assert(actual == expected, label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end

-- Mock WoW UI & API environment
local printed = {}
local origPrint = print
print = function(msg) printed[#printed + 1] = tostring(msg) end

local function makeWidget(wType, name, parent)
    local w = {
        _type = wType,
        _name = name,
        _parent = parent,
        _shown = true,
        _scripts = {},
        _text = "",
        _checked = false,
        _point = { "CENTER", nil, "CENTER", 0, 0 },
    }
    function w:SetSize(width, height) self._w, self._h = width, height end
    function w:SetHeight(h) self._h = h end
    function w:SetWidth(width) self._w = width end
    function w:SetPoint(...) self._point = { ... } end
    function w:ClearAllPoints() end
    function w:SetAllPoints() end
    function w:GetPoint() return self._point[1] or "CENTER", nil, self._point[3] or "CENTER", self._point[4] or 0, self._point[5] or 0 end
    function w:SetFrameStrata() end
    function w:SetMovable() end
    function w:EnableMouse() end
    function w:SetClampedToScreen() end
    function w:RegisterForDrag() end
    function w:StartMoving() end
    function w:StopMovingOrSizing() end
    function w:SetBackdrop() end
    function w:SetBackdropColor() end
    function w:SetBackdropBorderColor() end
    function w:SetAutoFocus() end
    function w:ClearFocus() end
    function w:SetScrollChild(child) self._child = child end
    function w:SetTexture(tex) self._tex = tex end
    function w:SetColorTexture() end
    function w:SetText(t) self._text = t end
    function w:GetText() return self._text end
    function w:SetTextColor() end
    function w:SetJustifyH() end
    function w:SetChecked(v) self._checked = (v == true) end
    function w:GetChecked() return self._checked end
    function w:Show() self._shown = true end
    function w:Hide() self._shown = false end
    function w:IsShown() return self._shown == true end
    function w:RegisterEvent(ev) self._events = self._events or {}; self._events[ev] = true end
    function w:SetScript(nameScript, fn) self._scripts[nameScript] = fn end
    function w:GetScript(nameScript) return self._scripts[nameScript] end
    function w:CreateTexture() return makeWidget("Texture", nil, self) end
    function w:CreateFontString() return makeWidget("FontString", nil, self) end
    return w
end

local createdFrames = {}
CreateFrame = function(wType, name, parent)
    local f = makeWidget(wType, name, parent)
    createdFrames[#createdFrames + 1] = f
    if name then _G[name] = f end
    return f
end
UIParent = makeWidget("Frame", "UIParent", nil)
UISpecialFrames = {}
SlashCmdList = {}

local tooltipLines = {}
GameTooltip = {
    _hooks = {},
    SetOwner = function() end,
    SetHyperlink = function() end,
    SetItemByID = function() end,
    SetText = function() end,
    Show = function() end,
    Hide = function() end,
    AddLine = function(_, text) tooltipLines[#tooltipLines + 1] = text end,
    HookScript = function(self, name, fn) self._hooks[name] = fn end,
    GetItem = function() return "Water", "|Hitem:159::::::::1|h[Refreshing Spring Water]|h" end,
}

local bagCounts = { [159] = 0, [5191] = 0 }
C_Item = {
    GetItemCount = function(id, includeBank)
        assert(includeBank == false)
        return bagCounts[id]
    end,
    GetItemInfo = function(id)
        if id == 159 then
            return "Refreshing Spring Water", "|Hitem:159::::::::1|h[Refreshing Spring Water]|h", 1, 1, 1, "", "", 20, "", 132794
        end
        return nil
    end,
    RequestLoadItemDataByID = function() end,
}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return false end, -- simulates Forever unconfirmed prefix
    SendAddonMessage = function() return 0 end,
}
C_Timer = { After = function(_, fn) fn() end }
GetTime = function() return 500 end
InCombatLockdown = function() return false end
IsInGroup = function() return false end
IsInRaid = function() return false end
UnitName = function() return "TestHero" end
UnitFullName = function() return "TestHero", "Forever" end
UnitClass = function() return "Warrior", "WARRIOR" end
UnitGUID = function() return "Player-1-0001" end

ForeverDungeonJournal_NS = {
    ORDER = { "The Stockade" },
    DB = {
        ["The Stockade"] = {
            bosses = {
                { name = "Bazil Thredd", loot = { { 5191 }, { 159 } } },
            }
        }
    },
    GetBossSharedLoot = function() return nil end,
    GetSelectedDungeon = function() return "The Stockade" end,
    CurrentDungeon = function() return "The Stockade" end,
}

-- Snapshot globals before loading addon to verify no unintended global leaks
local globalsBefore = {}
for k in pairs(_G) do globalsBefore[k] = true end

local tocFiles = {
    "Compat.lua",
    "Storage.lua",
    "JournalAdapter.lua",
    "Wishlist.lua",
    "Acquisition.lua",
    "Protocol.lua",
    "PartySync.lua",
    "UI/Tooltips.lua",
    "UI/Main.lua",
    "Core.lua",
}

local LT = {}
for i = 1, #tocFiles do
    assert(loadfile("LootTogether/" .. tocFiles[i]))("LootTogether", LT)
end

-- Fire PLAYER_LOGIN
LT.Core.OnEvent(nil, "PLAYER_LOGIN")

eq(type(LootTogetherDB), "table", "SavedVariables initialized")
eq(LootTogetherDB.schemaVersion, 1, "schemaVersion 1")
eq(LootTogetherDB.sharingEnabled, false, "sharing off by default")
eq(LT.PartySync.GetStatus().liveVerified, false, "liveVerified honestly false")

-- Slash command workflow: add, recheck (0->5), status, reset, done, UI toggle
SlashCmdList.LOOTTOGETHER("add |Hitem:159::::::::1|h[Refreshing Spring Water]|h")
eq(LT.Wishlist.Has(159), true, "added via slash command")
eq(LT.Wishlist.Get(159).state, "pending", "pending after add")

bagCounts[159] = 5
LT.Core.OnEvent(nil, "CHAT_MSG_LOOT", "You receive item: [Refreshing Spring Water]x5.")
eq(LT.Wishlist.Get(159).state, "obtained", "auto-completed on 0->5")
eq(LT.Wishlist.Get(159).evidence, "inventory", "evidence is inventory")

-- Tooltip hook verification
tooltipLines = {}
GameTooltip._hooks.OnTooltipSetItem(GameTooltip)
eq(#tooltipLines, 1, "tooltip line added for wishlist item")
eq(tooltipLines[1]:find("Obtained", 1, true) ~= nil, true, "tooltip shows Obtained")

-- UI toggle & refresh across all tabs without errors
SlashCmdList.LOOTTOGETHER("")
eq(LootTogetherFrame:IsShown(), true, "UI shown on /lt")
LT.UI.RefreshBrowse()
LT.UI.RefreshMine()
LT.UI.RefreshParty()
SlashCmdList.LOOTTOGETHER("status")

-- Manual reset & remove
SlashCmdList.LOOTTOGETHER("reset 159")
eq(LT.Wishlist.Get(159).state, "pending", "reset to pending")
eq(LT.Wishlist.Get(159).baselineCount, 5, "baseline set to current count 5")

-- Simulate /reload: fresh LT table with persisted LootTogetherDB
local savedDB = LootTogetherDB
local LT2 = {}
for i = 1, #tocFiles do
    assert(loadfile("LootTogether/" .. tocFiles[i]))("LootTogether", LT2)
end
LootTogetherDB = savedDB
LT2.Core.OnEvent(nil, "PLAYER_LOGIN")
eq(LT2.Wishlist.Has(159), true, "wishlist survived reload")
eq(LT2.Wishlist.Get(159).baselineCount, 5, "baseline survived reload")

-- Simulate missing DungeonJournal: no Lua error
ForeverDungeonJournal_NS = nil
LT2.UI.Show()
LT2.UI.RefreshBrowse()
eq(LT2.Journal.IsAvailable(), false, "missing journal handled gracefully")

-- Verify global hygiene
local allowedNewGlobals = {
    LootTogetherDB = true,
    SLASH_LOOTTOGETHER1 = true,
    SLASH_LOOTTOGETHER2 = true,
    LootTogetherFrame = true,
    LootTogetherBrowseScroll = true,
    LootTogetherDungeonPickerScroll = true,
    LootTogetherMineScroll = true,
    LootTogetherShareCheck = true,
    LootTogetherPartyScroll = true,
}
for k in pairs(_G) do
    if not globalsBefore[k] and not allowedNewGlobals[k] then
        error("Unexpected leaked global: " .. tostring(k))
    end
end
checks = checks + 1

print = origPrint
print("PASS: test_integration (" .. checks .. " assertions)")
