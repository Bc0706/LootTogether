local _, LT = ...
LT.UI = LT.UI or {}

local hooked = false

local function addTooltipLines(tooltip, itemID)
    if not tooltip or not itemID then
        return
    end
    local C = LT.Compat
    local W = LT.Wishlist
    local P = LT.PartySync
    if not C or not W then
        return
    end

    local id = C.PositiveID(itemID)
    if not id then
        return
    end

    local lines = {}
    local localGoal = W.Get(id)
    if localGoal then
        if localGoal.state == "obtained" then
            local via = (localGoal.evidence == "inventory") and "Auto" or "Manual"
            lines[#lines + 1] = { "LootTogether: Obtained (" .. via .. ")", 0.35, 0.88, 0.55 }
        else
            lines[#lines + 1] = { "LootTogether: On your wishlist", 0.44, 0.84, 0.78 }
        end
    end

    if P and type(P.GetPeers) == "function" then
        local peers = P.GetPeers()
        local needers, obtainedBy = {}, {}
        for i = 1, #peers do
            local peer = peers[i]
            if peer.status == "synced" and type(peer.items) == "table" then
                local item = peer.items[id]
                if item then
                    if item.state == "obtained" then
                        obtainedBy[#obtainedBy + 1] = peer.name
                    else
                        needers[#needers + 1] = peer.name
                    end
                end
            end
        end
        if #needers > 0 then
            lines[#lines + 1] = { "Party needs: " .. table.concat(needers, ", "), 1.0, 0.82, 0.25 }
        end
        if #obtainedBy > 0 then
            lines[#lines + 1] = { "Party obtained: " .. table.concat(obtainedBy, ", "), 0.65, 0.85, 0.65 }
        end
    end

    if #lines > 0 and type(tooltip.AddLine) == "function" then
        for i = 1, #lines do
            local l = lines[i]
            pcall(tooltip.AddLine, tooltip, l[1], l[2], l[3], l[4], true)
        end
    end
end

function LT.UI.InitTooltips()
    if hooked then
        return
    end
    hooked = true

    -- Modern TooltipDataProcessor path (preferred when available)
    if type(TooltipDataProcessor) == "table"
        and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
        and type(Enum) == "table"
        and type(Enum.TooltipDataType) == "table"
        and Enum.TooltipDataType.Item ~= nil then
        pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Item, function(tooltip, data)
            if type(data) == "table" and LT.Compat and LT.Compat.IsReadable(data.id) then
                addTooltipLines(tooltip, data.id)
            end
        end)
        return
    end

    -- Fallback OnTooltipSetItem hook
    if type(GameTooltip) == "table" and type(GameTooltip.HookScript) == "function" then
        pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function(tooltip)
            if type(tooltip.GetItem) ~= "function" then
                return
            end
            local ok, _, link = pcall(tooltip.GetItem, tooltip)
            if ok and LT.Compat and LT.Compat.IsReadable(link) then
                local id = LT.Compat.ParseItemID(link)
                if id then
                    addTooltipLines(tooltip, id)
                end
            end
        end)
    end
end
