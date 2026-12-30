local _, LT = ...
local Storage = {}
LT.Storage = Storage

Storage.CURRENT_SCHEMA = 1

local activeDB = nil

local function validNonNegInt(v)
    return type(v) == "number" and v >= 0 and v % 1 == 0
end

local function sanitizeGoal(raw, compat)
    if type(raw) ~= "table" then
        return nil
    end
    local id = compat.PositiveID(raw.itemID)
    if not id then
        return nil
    end

    local state = (raw.state == "obtained") and "obtained" or "pending"
    local evidence = raw.evidence
    if evidence ~= "manual" and evidence ~= "inventory" and evidence ~= "none" then
        evidence = (state == "obtained") and "manual" or "none"
    end

    local sources = {}
    local sourceCount = 0
    if type(raw.sources) == "table" then
        for k, v in pairs(raw.sources) do
            if type(k) == "string" and k ~= "" and v == true then
                sources[k] = true
                sourceCount = sourceCount + 1
            end
        end
    end
    if sourceCount == 0 then
        sources["manual"] = true
    end

    local sourceLabels = {}
    if type(raw.sourceLabels) == "table" then
        for k, v in pairs(raw.sourceLabels) do
            if type(k) == "string" and type(v) == "string" and v ~= "" and sources[k] then
                sourceLabels[k] = v
            end
        end
    end

    -- Baseline and observed counts may be nil (unknown); NEVER coerce nil to 0.
    local baselineCount = validNonNegInt(raw.baselineCount) and raw.baselineCount or nil
    local observedCount = validNonNegInt(raw.observedCount) and raw.observedCount or nil
    local updatedAt = (type(raw.updatedAt) == "number" and raw.updatedAt >= 0) and raw.updatedAt or 0

    return {
        itemID = id,
        sources = sources,
        sourceLabels = sourceLabels,
        state = state,
        evidence = evidence,
        baselineCount = baselineCount,
        observedCount = observedCount,
        alreadyOwnedOnAdd = raw.alreadyOwnedOnAdd == true,
        updatedAt = updatedAt,
    }
end

local function sanitizeWindow(raw)
    if type(raw) ~= "table" then
        return { point = "CENTER", x = 0, y = 0 }
    end
    local point = (type(raw.point) == "string" and raw.point ~= "") and raw.point or "CENTER"
    local x = (type(raw.x) == "number") and raw.x or 0
    local y = (type(raw.y) == "number") and raw.y or 0
    return { point = point, x = x, y = y }
end

local function migrateFromLegacy(raw)
    -- Schema 0 -> 1 migration hook (preserves goals & revision if present)
    if type(raw) ~= "table" then
        return {}
    end
    if raw.schemaVersion == nil or raw.schemaVersion < 1 then
        raw.schemaVersion = 1
    end
    return raw
end

function Storage.Init(rawDB, compat)
    compat = compat or LT.Compat
    local db = type(rawDB) == "table" and rawDB or {}
    db = migrateFromLegacy(db)

    local cleanGoals = {}
    if type(db.goals) == "table" then
        for _, rawGoal in pairs(db.goals) do
            local g = sanitizeGoal(rawGoal, compat)
            if g then
                cleanGoals[tostring(g.itemID)] = g
            end
        end
    end

    db.schemaVersion = Storage.CURRENT_SCHEMA
    db.revision = validNonNegInt(db.revision) and db.revision or 0
    -- Sharing is opt-in and defaults to false.
    db.sharingEnabled = (db.sharingEnabled == true)
    db.selectedDungeon = (type(db.selectedDungeon) == "string" and db.selectedDungeon ~= "") and db.selectedDungeon or nil
    db.window = sanitizeWindow(db.window)
    db.goals = cleanGoals

    activeDB = db
    return db
end

function Storage.GetDB()
    return activeDB
end

function Storage.BumpRevision()
    if not activeDB then
        return 0
    end
    activeDB.revision = (activeDB.revision or 0) + 1
    return activeDB.revision
end

function Storage.GetSharingEnabled()
    return activeDB ~= nil and activeDB.sharingEnabled == true
end

function Storage.SetSharingEnabled(enabled)
    if not activeDB then
        return
    end
    activeDB.sharingEnabled = (enabled == true)
end

function Storage.GetSelectedDungeon()
    return activeDB and activeDB.selectedDungeon or nil
end

function Storage.SetSelectedDungeon(key)
    if not activeDB then
        return
    end
    if type(key) == "string" and key ~= "" then
        activeDB.selectedDungeon = key
    else
        activeDB.selectedDungeon = nil
    end
end

function Storage.GetWindowPosition()
    if not activeDB or type(activeDB.window) ~= "table" then
        return { point = "CENTER", x = 0, y = 0 }
    end
    return activeDB.window
end

function Storage.SetWindowPosition(point, x, y)
    if not activeDB then
        return
    end
    activeDB.window = sanitizeWindow({ point = point, x = x, y = y })
end
