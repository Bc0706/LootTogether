local _, LT = ...
local J = LT.Journal
local PREFIX = "LTProbe1"
local frame = CreateFrame("Frame")
local lastAttempt, registered = nil, false
local db, lastCount, watched = nil, nil, nil
local pending = false

local function say(s)
    print("|cff71d5c8LootTogether Probe|r: " .. s)
end

local function safeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and J.Readable(value) then return value end
    return nil
end

local function count(id)
    local fn = C_Item and C_Item.GetItemCount or GetItemCount
    -- Do not include bank contents. Zero is a valid result, nil is unknown.
    local n = safeCall(fn, id, false)
    if type(n) == "number" and n >= 0 and n % 1 == 0 then return n end
    return nil
end

local function check(reason, always)
    if not watched then return end
    local n = count(watched)
    if always or n ~= lastCount then
        say(reason .. " item " .. watched .. ": " .. (n and tostring(n) or "unknown"))
    end
    lastCount = n
end

local function scheduleCheck(reason)
    if pending then return end
    pending = true
    local function run()
        pending = false
        check(reason, false)
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.4, run) else run() end
end

local function channel()
    if LE_PARTY_CATEGORY_INSTANCE and safeCall(IsInGroup, LE_PARTY_CATEGORY_INSTANCE) == true then
        if safeCall(IsInRaid, LE_PARTY_CATEGORY_INSTANCE) ~= false then return nil end
        return "INSTANCE_CHAT"
    end
    if safeCall(IsInRaid) == false and safeCall(IsInGroup) == true then return "PARTY" end
end

local function ping()
    if not registered then say("Addon prefix not registered; check /ltprobe status."); return end
    if safeCall(InCombatLockdown) ~= false then say("Try outside combat."); return end
    local ch = channel()
    if not ch then say("Join a non-raid party with another probe user."); return end
    local now = safeCall(GetTime)
    if type(now) ~= "number" then say("Timer unavailable."); return end
    if lastAttempt and now - lastAttempt < 5 then say("Wait five seconds between pings."); return end
    lastAttempt = now
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if type(send) ~= "function" then say("Send API unavailable."); return end
    local ok, result = pcall(send, PREFIX, "PING|1", ch)
    local label = J.Readable(result) and (type(result) == "number" or type(result) == "boolean") and tostring(result) or "not reported"
    say(ch .. " send " .. (ok and "attempted; waiting for peer verification" or "failed") .. " (result " .. label .. ").")
end

local function command(text)
    local cmd, arg = text:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "status" then
        say("Journal: " .. (J.Namespace() and "available" or "unavailable"))
        say("Prefix registration: " .. (registered and "reported success" or "unconfirmed"))
        say("Party channel: " .. (channel() or "unavailable"))
        check("Manual check", true)
    elseif cmd == "dungeons" then
        local names, err = J.Dungeons()
        if not names then say(err); return end
        say(#names .. " dungeons: " .. table.concat(names, ", "))
    elseif cmd == "journal" then
        local name = arg ~= "" and arg or J.SelectedDungeon()
        if not name then say("Open a dungeon in /dj or provide its name."); return end
        local items, err, unresolved, incomplete = J.Loot(name)
        if not items then say(err); return end
        say(name .. ": " .. #items .. " unique confirmed-list item IDs; " .. unresolved .. " unresolved rows.")
        if incomplete then say("Shared loot unavailable for at least one source.") end
        local ids = {}
        for i = 1, math.min(10, #items) do ids[#ids + 1] = tostring(items[i].id) end
        say("Sample IDs: " .. table.concat(ids, ", "))
    elseif cmd == "watch" then
        local id = J.PositiveID(arg)
        if not id then say("Usage: /ltprobe watch ITEM_ID"); return end
        watched, lastCount = id, nil
        if db then db.watched = id end
        check("Watching", true)
    elseif cmd == "stop" then
        watched, lastCount = nil, nil
        if db then db.watched = nil end
        say("Stopped watching.")
    elseif cmd == "ping" then
        ping()
    else
        say("/ltprobe status | dungeons | journal [name] | watch ITEM_ID | stop | ping")
    end
end

SLASH_LOOTTOGETHERPROBE1 = "/ltprobe"
SlashCmdList.LOOTTOGETHERPROBE = command

frame:RegisterEvent("PLAYER_LOGIN")
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED", "CHAT_MSG_LOOT", "CHAT_MSG_ADDON" }) do
    pcall(frame.RegisterEvent, frame, event)
end

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        if type(LootTogetherProbeDB) ~= "table" then LootTogetherProbeDB = {} end
        db = LootTogetherProbeDB
        watched = J.PositiveID(db.watched)
        local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
        registered = safeCall(register, PREFIX) == true
        say("Loaded. Type /ltprobe status.")
        check("Restored watch", true)
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, message, distribution, sender = ...
        if not J.Readable(prefix) or not J.Readable(message) or not J.Readable(distribution) or not J.Readable(sender) then return end
        if prefix ~= PREFIX or message ~= "PING|1" or type(sender) ~= "string" then return end
        if distribution ~= "PARTY" and distribution ~= "INSTANCE_CHAT" then return end
        say("Received test ping from " .. sender .. " via " .. distribution .. ".")
    elseif event == "CHAT_MSG_LOOT" then
        -- Diagnostic only: avoid parsing, printing or storing restricted chat payloads.
        if watched then
            local message = ...
            say("Loot event: " .. (J.Readable(message) and type(message) == "string" and "readable" or "restricted/unavailable"))
            scheduleCheck(event)
        end
    else
        scheduleCheck(event)
    end
end)
