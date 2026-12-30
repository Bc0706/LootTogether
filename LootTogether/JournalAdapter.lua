local _, LT = ...
local Journal = {}
LT.Journal = Journal

Journal.MANUAL_SOURCE = "manual"

local function getCompat()
    return LT.Compat
end

function Journal.MakeDungeonSourceKey(dungeonKey)
    if type(dungeonKey) ~= "string" or dungeonKey == "" then
        return Journal.MANUAL_SOURCE
    end
    return "dungeon:" .. dungeonKey
end

function Journal.Namespace()
    local ns = _G.ForeverDungeonJournal_NS
    if type(ns) == "table" and type(ns.DB) == "table" then
        return ns
    end
    return nil
end

function Journal.IsAvailable()
    return Journal.Namespace() ~= nil
end

function Journal.ListDungeons()
    local ns = Journal.Namespace()
    if not ns then
        return nil, "DungeonJournal is not installed or not ready"
    end
    local names = {}
    local seen = {}
    if type(ns.ORDER) == "table" then
        for _, key in ipairs(ns.ORDER) do
            if type(key) == "string" and key ~= "" and not seen[key] and type(ns.DB[key]) == "table" then
                seen[key] = true
                names[#names + 1] = key
            end
        end
    end
    if #names == 0 then
        return nil, "DungeonJournal dungeon ordering is unavailable"
    end
    return names, nil
end

function Journal.GetStatus()
    local names, err = Journal.ListDungeons()
    if not names then
        return {
            available = false,
            dungeonCount = 0,
            reason = err,
        }
    end
    return {
        available = true,
        dungeonCount = #names,
        reason = nil,
    }
end

function Journal.GetSelectedDungeon()
    local ns = Journal.Namespace()
    local C = getCompat()
    if ns and type(ns.GetSelectedDungeon) == "function" then
        local ok, name = pcall(ns.GetSelectedDungeon)
        if ok and C.IsReadable(name) and type(name) == "string" and type(ns.DB[name]) == "table" then
            return name
        end
    end
    return nil
end

function Journal.GetCurrentDungeon()
    local ns = Journal.Namespace()
    local C = getCompat()
    if ns and type(ns.CurrentDungeon) == "function" then
        local ok, name = pcall(ns.CurrentDungeon)
        if ok and C.IsReadable(name) and type(name) == "string" and type(ns.DB[name]) == "table" then
            return name
        end
    end
    return nil
end

-- Read-only runtime adapter. Never mutates DungeonJournal tables.
function Journal.ListLoot(dungeonKey)
    local ns = Journal.Namespace()
    if not ns then
        return nil, "DungeonJournal is not installed or not ready", nil
    end
    if type(dungeonKey) ~= "string" or dungeonKey == "" then
        return nil, "No dungeon specified", nil
    end
    local dungeon = ns.DB[dungeonKey]
    if type(dungeon) ~= "table" or type(dungeon.bosses) ~= "table" then
        return nil, "Dungeon unavailable: " .. tostring(dungeonKey), nil
    end

    local C = getCompat()
    local byID = {}
    local items = {}
    local unresolved = 0
    local incomplete = false
    local sourceKey = Journal.MakeDungeonSourceKey(dungeonKey)

    local function collect(list, sourceLabel)
        if type(list) ~= "table" then
            return
        end
        for _, row in ipairs(list) do
            local id = type(row) == "table" and C.PositiveID(row[1]) or nil
            if id then
                local entry = byID[id]
                if not entry then
                    entry = {
                        itemID = id,
                        sources = {},
                        sourceSet = {},
                        sourceKey = sourceKey,
                    }
                    byID[id] = entry
                    items[#items + 1] = entry
                end
                if not entry.sourceSet[sourceLabel] then
                    entry.sourceSet[sourceLabel] = true
                    entry.sources[#entry.sources + 1] = sourceLabel
                end
            else
                unresolved = unresolved + 1
            end
        end
    end

    for i, boss in ipairs(dungeon.bosses) do
        if type(boss) == "table" and not boss.recipeTab then
            local label
            if type(boss.name) == "string" and boss.name ~= "" then
                label = boss.name
            elseif boss.trash then
                label = "Trash"
            else
                label = "Source " .. tostring(i)
            end

            -- Confirmed boss loot only (do NOT include probableLoot as confirmed).
            collect(boss.loot, label)

            if type(ns.GetBossSharedLoot) == "function" then
                local ok, shared = pcall(ns.GetBossSharedLoot, dungeonKey, boss)
                if ok then
                    collect(shared, label)
                else
                    incomplete = true
                end
            else
                incomplete = true
            end
        end
    end

    for i = 1, #items do
        table.sort(items[i].sources)
    end
    table.sort(items, function(a, b)
        return a.itemID < b.itemID
    end)

    return items, nil, {
        unresolved = unresolved,
        incomplete = incomplete,
        totalUnique = #items,
    }
end
