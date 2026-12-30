local _, LT = ...
local Adapter = {}
LT.Journal = Adapter

function Adapter.Readable(value)
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        if not ok or secret then return false end
    end
    return true
end

function Adapter.PositiveID(value)
    if not Adapter.Readable(value) then return nil end
    if type(value) == "string" then value = tonumber(value) end
    if type(value) ~= "number" or value <= 0 or value > 2147483647 or value % 1 ~= 0 then return nil end
    return value
end

function Adapter.Namespace()
    local journal = _G.ForeverDungeonJournal_NS
    if type(journal) == "table" and type(journal.DB) == "table" then return journal end
    return nil
end

function Adapter.Dungeons()
    local journal = Adapter.Namespace()
    if not journal then return nil, "DungeonJournal missing or not ready" end
    local names = {}
    for _, key in ipairs(journal.ORDER or {}) do
        if type(key) == "string" and type(journal.DB[key]) == "table" then
            names[#names + 1] = key
        end
    end
    if #names == 0 then return nil, "Journal dungeon ordering unavailable" end
    return names
end

function Adapter.SelectedDungeon()
    local journal = Adapter.Namespace()
    if journal and type(journal.GetSelectedDungeon) == "function" then
        local ok, name = pcall(journal.GetSelectedDungeon)
        if ok and Adapter.Readable(name) and type(name) == "string" and journal.DB[name] then
            return name
        end
    end
    return nil
end

-- Read-only integration. Return new records, never mutate journal tables.
function Adapter.Loot(dungeonName)
    local journal = Adapter.Namespace()
    if not journal then return nil, "DungeonJournal missing or not ready" end
    local dungeon = journal.DB[dungeonName]
    if type(dungeon) ~= "table" or type(dungeon.bosses) ~= "table" then
        return nil, "Dungeon unavailable: " .. tostring(dungeonName)
    end

    local byID, items = {}, {}
    local unresolved, incomplete = 0, false
    local function collect(list, source)
        if type(list) ~= "table" then return end
        for _, row in ipairs(list) do
            local id = type(row) == "table" and Adapter.PositiveID(row[1])
            if id then
                local item = byID[id]
                if not item then
                    item = { id = id, sources = {} }
                    byID[id] = item
                    items[#items + 1] = item
                end
                item.sources[source] = true
            else
                unresolved = unresolved + 1
            end
        end
    end

    for i, boss in ipairs(dungeon.bosses) do
        if type(boss) == "table" and not boss.recipeTab then
            local source = type(boss.name) == "string" and boss.name or ("Source " .. i)
            collect(boss.loot, source)
            if type(journal.GetBossSharedLoot) == "function" then
                local ok, shared = pcall(journal.GetBossSharedLoot, dungeonName, boss)
                if ok then collect(shared, source) else incomplete = true end
            else
                incomplete = true
            end
        end
    end
    table.sort(items, function(a, b) return a.id < b.id end)
    return items, nil, unresolved, incomplete
end
