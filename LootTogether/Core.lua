local _, LT = ...
local Core = {}
LT.Core = Core

local frame = nil
local initialized = false
local itemRefreshPending = false

local function onWishlistChanged(reason)
    if LT.UI and type(LT.UI.Refresh) == "function" then
        LT.UI.Refresh()
    end
    if LT.PartySync and LT.Storage and LT.Storage.GetSharingEnabled() then
        if reason == "add" or reason == "remove" or reason == "obtained" or reason == "reset" or reason == "update_source" or reason == "remove_source" then
            LT.PartySync.PublishSnapshot(false)
        end
    end
end

local function onReconciled(result)
    if result and #result.completed > 0 then
        for i = 1, #result.completed do
            local id = result.completed[i]
            local info = LT.Compat.GetItemInfo(id)
            LT.Compat.Print("Acquired wishlist item: " .. (info and info.name or ("Item #" .. tostring(id))) .. " (auto-detected).")
        end
    end
    if LT.UI and type(LT.UI.Refresh) == "function" then
        LT.UI.Refresh()
    end
end

local function onPeersChanged()
    if LT.UI and type(LT.UI.Refresh) == "function" then
        LT.UI.Refresh()
    end
end

local function scheduleItemInfoRefresh()
    if itemRefreshPending then
        return
    end
    itemRefreshPending = true
    LT.Compat.After(0.2, function()
        itemRefreshPending = false
        if LT.UI and type(LT.UI.Refresh) == "function" then
            LT.UI.Refresh()
        end
    end)
end

function Core.HandleSlashCommand(text)
    local C = LT.Compat
    local raw = type(text) == "string" and text or ""
    local cmd, arg = raw:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()

    if cmd == "" or cmd == "show" or cmd == "ui" then
        if LT.UI then
            LT.UI.Toggle()
        end
    elseif cmd == "add" then
        local id = C.ParseItemID(arg)
        if not id then
            C.Print("Usage: /lt add <itemID or item link>")
            return
        end
        local count = LT.Acquisition.ReadCount(id)
        local goal, err, isNew = LT.Wishlist.Add(id, LT.Journal.MANUAL_SOURCE, "Manual", count)
        if not goal then
            C.Print(err or "Could not add item.")
            return
        end
        local info = C.GetItemInfo(id)
        if isNew then
            local extra = goal.alreadyOwnedOnAdd and (" (already owned: " .. tostring(count) .. ")") or ""
            C.Print("Added " .. info.name .. " (#" .. id .. ")" .. extra .. ".")
        else
            C.Print(info.name .. " (#" .. id .. ") is already on your wishlist.")
        end
    elseif cmd == "remove" or cmd == "rm" then
        local id = C.ParseItemID(arg)
        if not id then
            C.Print("Usage: /lt remove <itemID or item link>")
            return
        end
        local ok, err = LT.Wishlist.Remove(id)
        if ok then
            C.Print("Removed item #" .. id .. " from wishlist.")
        else
            C.Print(err or "Item not found.")
        end
    elseif cmd == "done" or cmd == "obtained" then
        local id = C.ParseItemID(arg)
        if not id then
            C.Print("Usage: /lt done <itemID or item link>")
            return
        end
        local ok, err = LT.Wishlist.MarkObtained(id, "manual", LT.Acquisition.ReadCount(id))
        if ok then
            C.Print("Marked item #" .. id .. " as obtained (manual).")
        else
            C.Print(err or "Item not found.")
        end
    elseif cmd == "reset" then
        local id = C.ParseItemID(arg)
        if not id then
            C.Print("Usage: /lt reset <itemID or item link>")
            return
        end
        local count = LT.Acquisition.ReadCount(id)
        local ok, err = LT.Wishlist.Reset(id, count)
        if ok then
            C.Print("Reset item #" .. id .. " to pending (baseline: " .. (count and tostring(count) or "unknown") .. ").")
        else
            C.Print(err or "Item not found.")
        end
    elseif cmd == "recheck" or cmd == "scan" then
        local res = LT.Acquisition.Reconcile("slash_recheck")
        C.Print(string.format("Checked %d goal(s): %d newly completed, %d unknown.", res.checked, #res.completed, #res.unknown))
    elseif cmd == "share" then
        local sub = (arg or ""):lower()
        if sub == "on" then
            LT.PartySync.SetSharingEnabled(true)
            C.Print("Party sharing enabled (note: live multiplayer sync is unverified on Forever).")
        elseif sub == "off" then
            LT.PartySync.SetSharingEnabled(false)
            C.Print("Party sharing disabled.")
        else
            C.Print("Party sharing is currently " .. (LT.Storage.GetSharingEnabled() and "ON" or "OFF") .. ". Use /lt share on | off.")
        end
    elseif cmd == "sync" then
        LT.PartySync.RequestSync()
        if LT.Storage.GetSharingEnabled() then
            LT.PartySync.PublishSnapshot(true)
        end
        C.Print("Requested party sync.")
    elseif cmd == "status" then
        local jStatus = LT.Journal.GetStatus()
        local pStatus = LT.PartySync.GetStatus()
        local goals = LT.Wishlist.List()
        C.Print("Journal: " .. (jStatus.available and ("available (" .. jStatus.dungeonCount .. " dungeons)") or ("unavailable (" .. tostring(jStatus.reason) .. ")")))
        C.Print("Wishlist: " .. #goals .. " item(s), revision " .. tostring(LT.Storage.GetDB().revision))
        C.Print("Sharing: " .. (pStatus.sharingEnabled and "ON" or "OFF") .. " | Channel: " .. (pStatus.channel or "solo") .. " | Prefix: " .. tostring(pStatus.prefixStatus) .. " (live multiplayer unverified)")
    else
        C.Print("Commands: /lt (toggle UI) | /lt add <id|link> | /lt remove <id> | /lt done <id> | /lt reset <id> | /lt recheck | /lt share on|off | /lt sync | /lt status")
    end
end

function Core.OnEvent(_, event, ...)
    if event == "PLAYER_LOGIN" then
        if type(LootTogetherDB) ~= "table" then
            LootTogetherDB = {}
        end
        LT.Storage.Init(LootTogetherDB, LT.Compat)
        LT.Wishlist.Init(LT.Storage, LT.Compat, onWishlistChanged)
        LT.Acquisition.Init(LT.Wishlist, LT.Compat, onReconciled)
        LT.PartySync.Init(LT.Wishlist, LT.Storage, LT.Compat, nil, onPeersChanged)
        LT.PartySync.Register()
        if LT.UI then
            LT.UI.Init()
            if type(LT.UI.InitTooltips) == "function" then
                LT.UI.InitTooltips()
            end
        end
        initialized = true
        LT.Acquisition.Reconcile("PLAYER_LOGIN")
        LT.PartySync.OnRosterUpdate()
        LT.Compat.Print("Loaded v0.2.0. Type /lt to open your wishlist.")
    elseif not initialized then
        return
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" or event == "CHAT_MSG_LOOT" then
        -- Loot chat is only a trigger hint to re-scan local inventory; never parsed for completion.
        LT.Acquisition.ScheduleReconcile(event)
    elseif event == "PLAYER_REGEN_ENABLED" then
        LT.Acquisition.ScheduleReconcile(event)
        LT.PartySync.OnCombatEnded()
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        LT.PartySync.OnRosterUpdate()
    elseif event == "CHAT_MSG_ADDON" then
        local prefix, message, distribution, sender = ...
        LT.PartySync.OnAddonMessage(prefix, message, distribution, sender)
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        scheduleItemInfoRefresh()
    end
end

function Core.Bootstrap()
    if type(SlashCmdList) == "table" then
        SLASH_LOOTTOGETHER1 = "/lt"
        SLASH_LOOTTOGETHER2 = "/loottogether"
        SlashCmdList.LOOTTOGETHER = Core.HandleSlashCommand
    end

    if type(CreateFrame) == "function" then
        frame = CreateFrame("Frame")
        local events = {
            "PLAYER_LOGIN",
            "PLAYER_ENTERING_WORLD",
            "BAG_UPDATE_DELAYED",
            "PLAYER_EQUIPMENT_CHANGED",
            "PLAYER_REGEN_ENABLED",
            "CHAT_MSG_LOOT",
            "GROUP_ROSTER_UPDATE",
            "CHAT_MSG_ADDON",
            "GET_ITEM_INFO_RECEIVED",
        }
        for i = 1, #events do
            pcall(frame.RegisterEvent, frame, events[i])
        end
        frame:SetScript("OnEvent", Core.OnEvent)
    end
end

Core.Bootstrap()
