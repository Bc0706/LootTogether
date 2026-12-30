local _, LT = ...
local Acquisition = {}
LT.Acquisition = Acquisition

local wishlist = nil
local compat = nil
local onReconciled = nil
local scheduled = false
local DEBOUNCE_SECONDS = 0.35

function Acquisition.Init(wishlistMod, compatMod, callback)
    wishlist = wishlistMod or LT.Wishlist
    compat = compatMod or LT.Compat
    onReconciled = callback
    scheduled = false
end

function Acquisition.ReadCount(itemID)
    if not compat then
        return nil
    end
    return compat.GetItemCount(itemID)
end

function Acquisition.Reconcile(reason)
    local result = {
        reason = reason or "manual",
        checked = 0,
        completed = {},
        unknown = {},
    }
    if not wishlist or not compat then
        return result
    end

    local goals = wishlist.List()
    for i = 1, #goals do
        local goal = goals[i]
        result.checked = result.checked + 1
        local count = Acquisition.ReadCount(goal.itemID)
        if count == nil then
            -- Restricted or unavailable data is unknown, NEVER zero and NEVER completion.
            result.unknown[#result.unknown + 1] = goal.itemID
        else
            if goal.state == "obtained" then
                -- Historical completion: keep obtained even if item was sold/traded.
                wishlist.UpdateObservedCount(goal.itemID, count)
            else
                if goal.baselineCount == nil then
                    -- First readable baseline establishes reference without auto-completing.
                    wishlist.UpdateObservedCount(goal.itemID, count)
                elseif count > goal.baselineCount then
                    wishlist.MarkObtained(goal.itemID, "inventory", count)
                    result.completed[#result.completed + 1] = goal.itemID
                else
                    -- Updates observedCount and lowers baseline if stock decreased.
                    wishlist.UpdateObservedCount(goal.itemID, count)
                end
            end
        end
    end

    if type(onReconciled) == "function" then
        onReconciled(result)
    end
    return result
end

function Acquisition.ScheduleReconcile(reason)
    if scheduled or not compat then
        return
    end
    scheduled = true
    local capturedReason = reason or "event"
    compat.After(DEBOUNCE_SECONDS, function()
        scheduled = false
        Acquisition.Reconcile(capturedReason)
    end)
end
