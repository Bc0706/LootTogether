local _, LT = ...
local Wishlist = {}
LT.Wishlist = Wishlist

local storage = nil
local compat = nil
local changeListener = nil

local function notify(reason, itemID)
    if type(changeListener) == "function" then
        changeListener(reason, itemID)
    end
end

local function validCount(v)
    return type(v) == "number" and v >= 0 and v % 1 == 0
end

local function getGoals()
    local db = storage and storage.GetDB()
    return db and db.goals or nil
end

local function nowStamp()
    local t = compat and compat.GetTime()
    return type(t) == "number" and math.floor(t) or 0
end

function Wishlist.Init(storageMod, compatMod, onChanged)
    storage = storageMod or LT.Storage
    compat = compatMod or LT.Compat
    changeListener = onChanged
end

function Wishlist.Add(itemInput, sourceKey, sourceLabel, currentCount)
    local goals = getGoals()
    if not goals then
        return nil, "Storage not initialized"
    end
    local id = compat.ParseItemID(itemInput)
    if not id then
        return nil, "Invalid item ID or item link"
    end

    local src = (type(sourceKey) == "string" and sourceKey ~= "") and sourceKey or "manual"
    local key = tostring(id)
    local existing = goals[key]

    if existing then
        local changed = false
        if not existing.sources[src] then
            existing.sources[src] = true
            changed = true
        end
        if type(sourceLabel) == "string" and sourceLabel ~= "" and existing.sourceLabels[src] ~= sourceLabel then
            existing.sourceLabels[src] = sourceLabel
            changed = true
        end
        if validCount(currentCount) then
            existing.observedCount = currentCount
            if existing.baselineCount == nil then
                existing.baselineCount = currentCount
            end
        end
        if changed then
            existing.updatedAt = nowStamp()
            storage.BumpRevision()
            notify("update_source", id)
        end
        return existing, nil, false
    end

    local count = validCount(currentCount) and currentCount or nil
    local goal = {
        itemID = id,
        sources = { [src] = true },
        sourceLabels = {},
        state = "pending",
        evidence = "none",
        baselineCount = count,
        observedCount = count,
        alreadyOwnedOnAdd = (count ~= nil and count > 0),
        updatedAt = nowStamp(),
    }
    if type(sourceLabel) == "string" and sourceLabel ~= "" then
        goal.sourceLabels[src] = sourceLabel
    end

    goals[key] = goal
    storage.BumpRevision()
    notify("add", id)
    return goal, nil, true
end

function Wishlist.Remove(itemID, sourceKey)
    local goals = getGoals()
    if not goals then
        return false, "Storage not initialized"
    end
    local id = compat.PositiveID(itemID)
    if not id then
        return false, "Invalid item ID"
    end
    local key = tostring(id)
    local goal = goals[key]
    if not goal then
        return false, "Item not in wishlist"
    end

    if type(sourceKey) == "string" and sourceKey ~= "" then
        goal.sources[sourceKey] = nil
        goal.sourceLabels[sourceKey] = nil
        local remaining = false
        for _ in pairs(goal.sources) do
            remaining = true
            break
        end
        if remaining then
            goal.updatedAt = nowStamp()
            storage.BumpRevision()
            notify("remove_source", id)
            return true, nil
        end
    end

    goals[key] = nil
    storage.BumpRevision()
    notify("remove", id)
    return true, nil
end

function Wishlist.MarkObtained(itemID, provenance, observedCount)
    local goals = getGoals()
    if not goals then
        return false, "Storage not initialized"
    end
    local id = compat.PositiveID(itemID)
    if not id then
        return false, "Invalid item ID"
    end
    local goal = goals[tostring(id)]
    if not goal then
        return false, "Item not in wishlist"
    end

    local prov = (provenance == "inventory") and "inventory" or "manual"
    local alreadySame = (goal.state == "obtained" and goal.evidence == prov)

    goal.state = "obtained"
    goal.evidence = prov
    if validCount(observedCount) then
        goal.observedCount = observedCount
    end
    goal.updatedAt = nowStamp()

    if not alreadySame then
        storage.BumpRevision()
        notify("obtained", id)
    end
    return true, nil
end

function Wishlist.Reset(itemID, currentCount)
    local goals = getGoals()
    if not goals then
        return false, "Storage not initialized"
    end
    local id = compat.PositiveID(itemID)
    if not id then
        return false, "Invalid item ID"
    end
    local goal = goals[tostring(id)]
    if not goal then
        return false, "Item not in wishlist"
    end

    local count = validCount(currentCount) and currentCount or nil
    goal.state = "pending"
    goal.evidence = "manual"
    -- Record current accessible baseline so existing inventory does not immediately re-complete.
    -- If count is nil (unknown), baseline stays nil until next readable observation.
    goal.baselineCount = count
    goal.observedCount = count
    goal.alreadyOwnedOnAdd = (count ~= nil and count > 0)
    goal.updatedAt = nowStamp()

    storage.BumpRevision()
    notify("reset", id)
    return true, nil
end

function Wishlist.UpdateObservedCount(itemID, count)
    local goals = getGoals()
    if not goals or not validCount(count) then
        return false
    end
    local id = compat.PositiveID(itemID)
    if not id then
        return false
    end
    local goal = goals[tostring(id)]
    if not goal then
        return false
    end
    goal.observedCount = count
    if goal.state == "pending" then
        if goal.baselineCount == nil then
            -- First readable observation establishes baseline without auto-completing.
            goal.baselineCount = count
        elseif count < goal.baselineCount then
            -- Player lost/sold/destroyed stock; lower baseline so a new drop can complete.
            goal.baselineCount = count
        end
    end
    return true
end

function Wishlist.Get(itemID)
    local goals = getGoals()
    local id = compat and compat.PositiveID(itemID)
    if not goals or not id then
        return nil
    end
    return goals[tostring(id)]
end

function Wishlist.Has(itemID)
    return Wishlist.Get(itemID) ~= nil
end

function Wishlist.List(filterSourceKey)
    local goals = getGoals()
    local out = {}
    if not goals then
        return out
    end
    for _, goal in pairs(goals) do
        if not filterSourceKey or filterSourceKey == "" or goal.sources[filterSourceKey] then
            out[#out + 1] = goal
        end
    end
    table.sort(out, function(a, b)
        return a.itemID < b.itemID
    end)
    return out
end

function Wishlist.GetSnapshot()
    local db = storage and storage.GetDB()
    local revision = db and db.revision or 0
    local list = Wishlist.List()
    local items = {}
    for i = 1, #list do
        local g = list[i]
        local srcs = {}
        for s in pairs(g.sources) do
            srcs[#srcs + 1] = s
        end
        table.sort(srcs)
        items[#items + 1] = {
            itemID = g.itemID,
            state = g.state,
            evidence = g.evidence,
            sources = srcs,
        }
    end
    return {
        revision = revision,
        items = items,
    }
end
