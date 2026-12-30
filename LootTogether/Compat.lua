local _, LT = ...
local Compat = {}
LT.Compat = Compat

local QUESTION_MARK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local QUALITY_COLORS = {
    [0] = { 0.62, 0.62, 0.62, "ff9d9d9d" }, -- Poor
    [1] = { 1.00, 1.00, 1.00, "ffffffff" }, -- Common
    [2] = { 0.12, 1.00, 0.00, "ff1eff00" }, -- Uncommon
    [3] = { 0.00, 0.44, 0.87, "ff0070dd" }, -- Rare
    [4] = { 0.64, 0.21, 0.93, "ffa335ee" }, -- Epic
    [5] = { 1.00, 0.50, 0.00, "ffff8000" }, -- Legendary
}

function Compat.IsReadable(value)
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        if not ok or secret then
            return false
        end
    end
    return true
end

function Compat.SafeValue(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, value = pcall(fn, ...)
    if ok and Compat.IsReadable(value) then
        return value
    end
    return nil
end

function Compat.PositiveID(value)
    if not Compat.IsReadable(value) then
        return nil
    end
    if type(value) == "string" then
        value = tonumber(value)
    end
    if type(value) ~= "number" or value <= 0 or value > 2147483647 or value % 1 ~= 0 then
        return nil
    end
    return value
end

function Compat.ParseItemID(input)
    if not Compat.IsReadable(input) then
        return nil
    end
    local direct = Compat.PositiveID(input)
    if direct then
        return direct
    end
    if type(input) == "string" then
        local linkID = input:match("|Hitem:(%d+):") or input:match("item:(%d+)")
        if linkID then
            return Compat.PositiveID(linkID)
        end
    end
    return nil
end

function Compat.GetItemCount(itemID)
    local id = Compat.PositiveID(itemID)
    if not id then
        return nil
    end
    local fn = (type(C_Item) == "table" and C_Item.GetItemCount) or GetItemCount
    -- Non-bank local count. 0 is a valid count; nil means unknown/restricted.
    local n = Compat.SafeValue(fn, id, false)
    if type(n) == "number" and n >= 0 and n % 1 == 0 then
        return n
    end
    return nil
end

function Compat.GetQualityColor(quality)
    local entry = QUALITY_COLORS[quality] or QUALITY_COLORS[1]
    return entry[1], entry[2], entry[3], entry[4]
end

function Compat.RequestItemLoad(itemID)
    local id = Compat.PositiveID(itemID)
    if not id then
        return
    end
    if type(C_Item) == "table" and type(C_Item.RequestLoadItemDataByID) == "function" then
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
end

function Compat.GetItemInfo(itemID)
    local id = Compat.PositiveID(itemID)
    if not id then
        return nil
    end

    local getInfo = (type(C_Item) == "table" and C_Item.GetItemInfo) or GetItemInfo
    local name, link, quality, icon

    if type(getInfo) == "function" then
        local ok, n, l, q, _, _, _, _, _, _, tex = pcall(getInfo, id)
        if ok then
            if Compat.IsReadable(n) and type(n) == "string" and n ~= "" then
                name = n
            end
            if Compat.IsReadable(l) and type(l) == "string" and l ~= "" then
                link = l
            end
            if Compat.IsReadable(q) and type(q) == "number" then
                quality = q
            end
            if Compat.IsReadable(tex) and (type(tex) == "number" or type(tex) == "string") then
                icon = tex
            end
        end
    end

    if not icon then
        local getIcon = (type(C_Item) == "table" and C_Item.GetItemIconByID) or GetItemIcon
        local tex = Compat.SafeValue(getIcon, id)
        if type(tex) == "number" or type(tex) == "string" then
            icon = tex
        end
    end

    local cached = name ~= nil
    if not cached then
        Compat.RequestItemLoad(id)
    end

    return {
        itemID = id,
        name = name or ("Item #" .. id),
        link = link,
        quality = quality or 1,
        icon = icon or QUESTION_MARK_ICON,
        cached = cached,
    }
end

function Compat.GetTime()
    local now = Compat.SafeValue(GetTime)
    if type(now) == "number" then
        return now
    end
    return nil
end

function Compat.InCombat()
    local res = Compat.SafeValue(InCombatLockdown)
    if res == false then
        return false
    end
    return true
end

local function normalizeFullName(name, realm)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    if name:find("-", 1, true) then
        return name
    end
    if type(realm) == "string" and realm ~= "" then
        return name .. "-" .. realm:gsub("%s+", "")
    end
    return name
end

function Compat.NormalizePlayerName(name, fallbackRealm)
    if not Compat.IsReadable(name) or type(name) ~= "string" or name == "" then
        return nil
    end
    if name:find("-", 1, true) then
        return name
    end
    local realm = fallbackRealm
    if type(realm) ~= "string" or realm == "" then
        realm = Compat.SafeValue(GetNormalizedRealmName) or Compat.SafeValue(GetRealmName)
    end
    return normalizeFullName(name, realm)
end

function Compat.GetPlayerIdentity()
    local name, realm
    if type(UnitFullName) == "function" then
        local ok, n, r = pcall(UnitFullName, "player")
        if ok and Compat.IsReadable(n) and type(n) == "string" then
            name = n
            if Compat.IsReadable(r) and type(r) == "string" and r ~= "" then
                realm = r
            end
        end
    end
    if not name then
        name = Compat.SafeValue(UnitName, "player") or "Unknown"
    end
    if not realm or realm == "" then
        realm = Compat.SafeValue(GetNormalizedRealmName) or Compat.SafeValue(GetRealmName) or ""
    end
    local classFile
    if type(UnitClass) == "function" then
        local ok, _, cf = pcall(UnitClass, "player")
        if ok and Compat.IsReadable(cf) and type(cf) == "string" then
            classFile = cf
        end
    end
    local guid = Compat.SafeValue(UnitGUID, "player")
    return {
        name = name,
        realm = realm,
        fullName = normalizeFullName(name, realm) or name,
        classFile = classFile,
        guid = guid,
    }
end

function Compat.GetPartyChannel()
    if LE_PARTY_CATEGORY_INSTANCE and Compat.SafeValue(IsInGroup, LE_PARTY_CATEGORY_INSTANCE) == true then
        if Compat.SafeValue(IsInRaid, LE_PARTY_CATEGORY_INSTANCE) ~= false then
            return nil
        end
        return "INSTANCE_CHAT"
    end
    if Compat.SafeValue(IsInRaid) == false and Compat.SafeValue(IsInGroup) == true then
        return "PARTY"
    end
    return nil
end

function Compat.GetPartyRoster()
    local roster = {}
    local selfId = Compat.GetPlayerIdentity()
    local myRealm = selfId.realm
    roster[#roster + 1] = {
        unit = "player",
        name = selfId.name,
        realm = myRealm,
        fullName = selfId.fullName,
        classFile = selfId.classFile,
        guid = selfId.guid,
        isSelf = true,
    }

    if not Compat.GetPartyChannel() then
        return roster
    end

    for i = 1, 4 do
        local unit = "party" .. i
        if Compat.SafeValue(UnitExists, unit) == true then
            local uName, uRealm
            if type(UnitFullName) == "function" then
                local ok, n, r = pcall(UnitFullName, unit)
                if ok and Compat.IsReadable(n) and type(n) == "string" and n ~= "" then
                    uName = n
                    if Compat.IsReadable(r) and type(r) == "string" and r ~= "" then
                        uRealm = r
                    end
                end
            end
            if not uName then
                uName = Compat.SafeValue(UnitName, unit)
            end
            if type(uName) == "string" and uName ~= "" then
                local realm = (type(uRealm) == "string" and uRealm ~= "") and uRealm or myRealm
                local classFile
                if type(UnitClass) == "function" then
                    local ok, _, cf = pcall(UnitClass, unit)
                    if ok and Compat.IsReadable(cf) and type(cf) == "string" then
                        classFile = cf
                    end
                end
                local guid = Compat.SafeValue(UnitGUID, unit)
                roster[#roster + 1] = {
                    unit = unit,
                    name = uName,
                    realm = realm,
                    fullName = normalizeFullName(uName, realm) or uName,
                    classFile = classFile,
                    guid = guid,
                    isSelf = false,
                }
            end
        end
    end

    return roster
end

function Compat.RegisterAddonPrefix(prefix)
    if type(prefix) ~= "string" or prefix == "" or #prefix > 16 then
        return false, "invalid_prefix"
    end
    local fn = (type(C_ChatInfo) == "table" and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if type(fn) ~= "function" then
        return false, "api_unavailable"
    end
    local ok, res = pcall(fn, prefix)
    if not ok or not Compat.IsReadable(res) then
        return false, "unconfirmed"
    end
    if res == true then
        return true, "registered"
    end
    return false, "unconfirmed (" .. tostring(res) .. ")"
end

function Compat.SendAddonMessage(prefix, payload, channel)
    local fn = (type(C_ChatInfo) == "table" and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if type(fn) ~= "function" then
        return false, "api_unavailable"
    end
    local ok, res = pcall(fn, prefix, payload, channel)
    if not ok then
        return false, "call_failed"
    end
    if Compat.IsReadable(res) then
        return true, res
    end
    return true, "unreported"
end

function Compat.After(delay, fn)
    if type(fn) ~= "function" then
        return
    end
    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
        C_Timer.After(delay, fn)
    else
        fn()
    end
end

function Compat.Print(msg)
    print("|cff71d5c8LootTogether|r: " .. tostring(msg))
end
