local _, LT = ...
LT.UI = LT.UI or {}
local UI = LT.UI

local mainFrame = nil
local activeTab = "browse" -- "browse" | "mine" | "party"
local selectedDungeon = nil
local browseFilterText = ""
local mineFilterMode = "all" -- "all" | "pending" | "obtained"
local dungeonPickerFrame = nil

local tabButtons = {}
local tabPanels = {}
local browseRows = {}
local mineRows = {}
local partyRows = {}
local controls = {}

local ROW_HEIGHT = 34
local MAX_VISIBLE_ROWS = 11

local function applyPanelBackdrop(frame, r, g, b, a, br, bg, bb, ba)
    if type(frame.SetBackdrop) == "function" then
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            tile = false,
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        frame:SetBackdropColor(r, g, b, a)
        frame:SetBackdropBorderColor(br or 0.28, bg or 0.34, bb or 0.40, ba or 0.9)
    else
        local bgTex = frame:CreateTexture(nil, "BACKGROUND")
        bgTex:SetAllPoints(frame)
        bgTex:SetColorTexture(r, g, b, a)
    end
end

local function createStyledFrame(frameType, name, parent)
    local ok, f = pcall(CreateFrame, frameType, name, parent, "BackdropTemplate")
    if ok and f then
        return f
    end
    return CreateFrame(frameType, name, parent)
end

local function createFlatButton(parent, width, height, label, onClick)
    local btn = createStyledFrame("Button", nil, parent)
    btn:SetSize(width, height)
    applyPanelBackdrop(btn, 0.16, 0.20, 0.25, 1, 0.32, 0.40, 0.48, 1)

    local txt = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("CENTER", 0, 0)
    txt:SetText(label or "")
    btn.label = txt

    btn:SetScript("OnEnter", function(self)
        if type(self.SetBackdropColor) == "function" then
            self:SetBackdropColor(0.22, 0.30, 0.38, 1)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if type(self.SetBackdropColor) == "function" then
            if self._active then
                self:SetBackdropColor(0.18, 0.38, 0.38, 1)
            else
                self:SetBackdropColor(0.16, 0.20, 0.25, 1)
            end
        end
    end)
    if type(onClick) == "function" then
        btn:SetScript("OnClick", onClick)
    end
    return btn
end

local function showItemTooltip(anchor, itemID)
    if type(GameTooltip) ~= "table" or not itemID then
        return
    end
    local info = LT.Compat.GetItemInfo(itemID)
    GameTooltip:SetOwner(anchor, "ANCHOR_RIGHT")
    if info and info.link and type(GameTooltip.SetHyperlink) == "function" then
        local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, info.link)
        if not ok and type(GameTooltip.SetItemByID) == "function" then
            pcall(GameTooltip.SetItemByID, GameTooltip, itemID)
        end
    elseif type(GameTooltip.SetItemByID) == "function" then
        pcall(GameTooltip.SetItemByID, GameTooltip, itemID)
    else
        GameTooltip:SetText(info and info.name or ("Item #" .. tostring(itemID)))
    end
    GameTooltip:Show()
end

local function hideItemTooltip()
    if type(GameTooltip) == "table" and type(GameTooltip.Hide) == "function" then
        GameTooltip:Hide()
    end
end

local function formatSourceList(sourcesMap, sourceLabels)
    local out = {}
    for srcKey in pairs(sourcesMap or {}) do
        local label = sourceLabels and sourceLabels[srcKey]
        if label and label ~= "" then
            out[#out + 1] = label
        elseif srcKey:sub(1, 8) == "dungeon:" then
            out[#out + 1] = srcKey:sub(9)
        elseif srcKey == "manual" then
            out[#out + 1] = "Manual"
        else
            out[#out + 1] = srcKey
        end
    end
    table.sort(out)
    return table.concat(out, ", ")
end

local function setTab(tabKey)
    activeTab = tabKey
    for key, panel in pairs(tabPanels) do
        if key == tabKey then
            panel:Show()
        else
            panel:Hide()
        end
    end
    for key, btn in pairs(tabButtons) do
        btn._active = (key == tabKey)
        if type(btn.SetBackdropColor) == "function" then
            if btn._active then
                btn:SetBackdropColor(0.18, 0.38, 0.38, 1)
                btn:SetBackdropBorderColor(0.44, 0.84, 0.78, 1)
            else
                btn:SetBackdropColor(0.14, 0.17, 0.21, 1)
                btn:SetBackdropBorderColor(0.28, 0.34, 0.40, 1)
            end
        end
    end
    if dungeonPickerFrame then
        dungeonPickerFrame:Hide()
    end
    UI.Refresh()
end

local function ensureSelectedDungeon()
    local J = LT.Journal
    if not J or not J.IsAvailable() then
        return nil
    end
    local dungeons = J.ListDungeons()
    if not dungeons or #dungeons == 0 then
        return nil
    end
    if not selectedDungeon then
        selectedDungeon = LT.Storage.GetSelectedDungeon() or J.GetSelectedDungeon() or J.GetCurrentDungeon() or dungeons[1]
    end
    -- Verify selectedDungeon still exists in list
    for i = 1, #dungeons do
        if dungeons[i] == selectedDungeon then
            return selectedDungeon
        end
    end
    selectedDungeon = dungeons[1]
    return selectedDungeon
end

local function selectDungeon(key)
    selectedDungeon = key
    if LT.Storage then
        LT.Storage.SetSelectedDungeon(key)
    end
    if dungeonPickerFrame then
        dungeonPickerFrame:Hide()
    end
    UI.Refresh()
end

local function cycleDungeon(delta)
    local dungeons = LT.Journal.ListDungeons()
    if not dungeons or #dungeons == 0 then
        return
    end
    local current = ensureSelectedDungeon()
    local idx = 1
    for i = 1, #dungeons do
        if dungeons[i] == current then
            idx = i
            break
        end
    end
    idx = idx + delta
    if idx < 1 then
        idx = #dungeons
    elseif idx > #dungeons then
        idx = 1
    end
    selectDungeon(dungeons[idx])
end

local function toggleDungeonPicker()
    if not dungeonPickerFrame then
        return
    end
    if dungeonPickerFrame:IsShown() then
        dungeonPickerFrame:Hide()
        return
    end
    local dungeons = LT.Journal.ListDungeons()
    if not dungeons or #dungeons == 0 then
        return
    end
    local content = dungeonPickerFrame.content
    dungeonPickerFrame.buttons = dungeonPickerFrame.buttons or {}
    for i = 1, #dungeons do
        local btn = dungeonPickerFrame.buttons[i]
        if not btn then
            btn = createFlatButton(content, 210, 22, "", nil)
            btn:SetPoint("TOPLEFT", 2, -((i - 1) * 24) - 2)
            btn.label:ClearAllPoints()
            btn.label:SetPoint("LEFT", 8, 0)
            btn.label:SetJustifyH("LEFT")
            dungeonPickerFrame.buttons[i] = btn
        end
        local dKey = dungeons[i]
        btn.label:SetText(dKey)
        btn._active = (dKey == selectedDungeon)
        if type(btn.SetBackdropColor) == "function" then
            if btn._active then
                btn:SetBackdropColor(0.18, 0.38, 0.38, 1)
            else
                btn:SetBackdropColor(0.14, 0.17, 0.21, 1)
            end
        end
        btn:SetScript("OnClick", function()
            selectDungeon(dKey)
        end)
        btn:Show()
    end
    for i = #dungeons + 1, #dungeonPickerFrame.buttons do
        dungeonPickerFrame.buttons[i]:Hide()
    end
    content:SetHeight(math.max(24, #dungeons * 24 + 4))
    dungeonPickerFrame:Show()
end

local function buildBrowseTab(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints(parent)

    -- Dungeon selector bar
    local prevBtn = createFlatButton(panel, 26, 24, "<", function() cycleDungeon(-1) end)
    prevBtn:SetPoint("TOPLEFT", 8, -8)

    local dungeonBtn = createFlatButton(panel, 210, 24, "Select Dungeon...", toggleDungeonPicker)
    dungeonBtn:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
    controls.dungeonBtn = dungeonBtn

    local nextBtn = createFlatButton(panel, 26, 24, ">", function() cycleDungeon(1) end)
    nextBtn:SetPoint("LEFT", dungeonBtn, "RIGHT", 4, 0)

    local syncDJBtn = createFlatButton(panel, 76, 24, "From /dj", function()
        local dj = LT.Journal.GetSelectedDungeon() or LT.Journal.GetCurrentDungeon()
        if dj then
            selectDungeon(dj)
        else
            LT.Compat.Print("No dungeon currently selected in DungeonJournal.")
        end
    end)
    syncDJBtn:SetPoint("LEFT", nextBtn, "RIGHT", 6, 0)

    -- Search box
    local searchBox = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    searchBox:SetSize(145, 22)
    searchBox:SetPoint("TOPRIGHT", -12, -9)
    searchBox:SetAutoFocus(false)
    searchBox:SetScript("OnTextChanged", function(self)
        browseFilterText = (self:GetText() or ""):lower()
        UI.RefreshBrowse()
    end)
    searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    controls.browseSearch = searchBox

    local searchLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    searchLabel:SetPoint("RIGHT", searchBox, "LEFT", -6, 0)
    searchLabel:SetText("Filter:")

    -- Manual add bar (always available, even if DungeonJournal is missing)
    local manualLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    manualLabel:SetPoint("TOPLEFT", 10, -42)
    manualLabel:SetText("Manual Add (ID or Link):")

    local manualInput = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    manualInput:SetSize(240, 22)
    manualInput:SetPoint("LEFT", manualLabel, "RIGHT", 8, 0)
    manualInput:SetAutoFocus(false)
    manualInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    controls.manualInput = manualInput

    local function submitManual()
        local raw = manualInput:GetText() or ""
        local id = LT.Compat.ParseItemID(raw)
        if not id then
            LT.Compat.Print("Enter a valid numeric item ID or paste an item link.")
            return
        end
        local count = LT.Acquisition.ReadCount(id)
        local goal, err, isNew = LT.Wishlist.Add(id, LT.Journal.MANUAL_SOURCE, "Manual", count)
        if not goal then
            LT.Compat.Print(err or "Could not add item.")
            return
        end
        manualInput:SetText("")
        manualInput:ClearFocus()
        if isNew and goal.alreadyOwnedOnAdd then
            LT.Compat.Print("Added item #" .. id .. " (already owned: " .. tostring(count) .. "; mark obtained manually if desired).")
        end
        UI.Refresh()
    end

    manualInput:SetScript("OnEnterPressed", submitManual)

    local manualAddBtn = createFlatButton(panel, 78, 22, "Add Item", submitManual)
    manualAddBtn:SetPoint("LEFT", manualInput, "RIGHT", 6, 0)

    -- Status / info line
    local infoText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    infoText:SetPoint("TOPLEFT", 10, -68)
    infoText:SetPoint("TOPRIGHT", -10, -68)
    infoText:SetJustifyH("LEFT")
    controls.browseInfo = infoText

    -- ScrollFrame for dungeon loot
    local scroll = CreateFrame("ScrollFrame", "LootTogetherBrowseScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -86)
    scroll:SetPoint("BOTTOMRIGHT", -30, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(510, 100)
    scroll:SetScrollChild(content)
    controls.browseScroll = scroll
    controls.browseContent = content

    -- Dungeon picker popup overlay
    dungeonPickerFrame = createStyledFrame("Frame", nil, panel)
    dungeonPickerFrame:SetSize(242, 260)
    dungeonPickerFrame:SetPoint("TOPLEFT", dungeonBtn, "BOTTOMLEFT", 0, -2)
    dungeonPickerFrame:SetFrameStrata("DIALOG")
    applyPanelBackdrop(dungeonPickerFrame, 0.09, 0.11, 0.15, 0.98, 0.44, 0.84, 0.78, 1)
    local pScroll = CreateFrame("ScrollFrame", "LootTogetherDungeonPickerScroll", dungeonPickerFrame, "UIPanelScrollFrameTemplate")
    pScroll:SetPoint("TOPLEFT", 4, -4)
    pScroll:SetPoint("BOTTOMRIGHT", -26, 4)
    local pContent = CreateFrame("Frame", nil, pScroll)
    pContent:SetSize(214, 100)
    pScroll:SetScrollChild(pContent)
    dungeonPickerFrame.content = pContent
    dungeonPickerFrame:Hide()

    return panel
end

local function buildMineTab(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints(parent)

    local filterModes = {
        { key = "all", label = "All" },
        { key = "pending", label = "Pending" },
        { key = "obtained", label = "Obtained" },
    }
    controls.mineFilterBtns = {}
    local prev = nil
    for i = 1, #filterModes do
        local fm = filterModes[i]
        local btn = createFlatButton(panel, 72, 22, fm.label, function()
            mineFilterMode = fm.key
            UI.RefreshMine()
        end)
        if not prev then
            btn:SetPoint("TOPLEFT", 8, -8)
        else
            btn:SetPoint("LEFT", prev, "RIGHT", 4, 0)
        end
        controls.mineFilterBtns[fm.key] = btn
        prev = btn
    end

    local recheckBtn = createFlatButton(panel, 105, 22, "Recheck Bags", function()
        LT.Acquisition.Reconcile("manual_ui")
        UI.Refresh()
    end)
    recheckBtn:SetPoint("TOPRIGHT", -10, -8)

    local summaryText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    summaryText:SetPoint("TOPLEFT", 10, -36)
    summaryText:SetPoint("TOPRIGHT", -10, -36)
    summaryText:SetJustifyH("LEFT")
    controls.mineSummary = summaryText

    local scroll = CreateFrame("ScrollFrame", "LootTogetherMineScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -54)
    scroll:SetPoint("BOTTOMRIGHT", -30, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(510, 100)
    scroll:SetScrollChild(content)
    controls.mineContent = content

    return panel
end

local function buildPartyTab(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints(parent)

    local shareCheck = CreateFrame("CheckButton", "LootTogetherShareCheck", panel, "UICheckButtonTemplate")
    shareCheck:SetPoint("TOPLEFT", 8, -6)
    shareCheck:SetSize(24, 24)
    shareCheck:SetScript("OnClick", function(self)
        local enabled = self:GetChecked() == true
        if LT.PartySync then
            LT.PartySync.SetSharingEnabled(enabled)
        else
            LT.Storage.SetSharingEnabled(enabled)
        end
        UI.RefreshParty()
    end)
    controls.shareCheck = shareCheck

    local shareLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    shareLabel:SetPoint("LEFT", shareCheck, "RIGHT", 4, 0)
    shareLabel:SetText("Share my wishlist with current party (opt-in)")

    local syncBtn = createFlatButton(panel, 86, 22, "Sync Now", function()
        if LT.PartySync then
            LT.PartySync.RequestSync()
            if LT.Storage.GetSharingEnabled() then
                LT.PartySync.PublishSnapshot(true)
            end
        end
        UI.RefreshParty()
    end)
    syncBtn:SetPoint("TOPRIGHT", -10, -8)

    local statusText = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    statusText:SetPoint("TOPLEFT", 10, -34)
    statusText:SetPoint("TOPRIGHT", -10, -34)
    statusText:SetJustifyH("LEFT")
    controls.partyStatus = statusText

    local membersText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    membersText:SetPoint("TOPLEFT", 10, -52)
    membersText:SetPoint("TOPRIGHT", -10, -52)
    membersText:SetJustifyH("LEFT")
    controls.partyMembers = membersText

    local scroll = CreateFrame("ScrollFrame", "LootTogetherPartyScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -74)
    scroll:SetPoint("BOTTOMRIGHT", -30, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(510, 100)
    scroll:SetScrollChild(content)
    controls.partyContent = content

    return panel
end

local function ensureBrowseRow(index)
    if browseRows[index] then
        return browseRows[index]
    end
    local row = createStyledFrame("Frame", nil, controls.browseContent)
    row:SetSize(506, ROW_HEIGHT - 2)
    row:SetPoint("TOPLEFT", 2, -((index - 1) * ROW_HEIGHT))
    applyPanelBackdrop(row, 0.12, 0.14, 0.18, 0.9, 0.22, 0.26, 0.32, 0.8)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", 6, 0)
    row.icon = icon

    local hit = CreateFrame("Button", nil, row)
    hit:SetPoint("TOPLEFT", 4, -2)
    hit:SetPoint("BOTTOMRIGHT", -90, 2)
    hit:SetScript("OnEnter", function()
        showItemTooltip(row, row.itemID)
    end)
    hit:SetScript("OnLeave", hideItemTooltip)

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
    nameText:SetPoint("RIGHT", -96, 0)
    nameText:SetJustifyH("LEFT")
    row.nameText = nameText

    local srcText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    srcText:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 1)
    srcText:SetPoint("RIGHT", -96, 0)
    srcText:SetJustifyH("LEFT")
    row.srcText = srcText

    local addBtn = createFlatButton(row, 78, 22, "Add", nil)
    addBtn:SetPoint("RIGHT", -6, 0)
    row.addBtn = addBtn

    browseRows[index] = row
    return row
end

function UI.RefreshBrowse()
    if not mainFrame then
        return
    end
    local J = LT.Journal
    if not J or not J.IsAvailable() then
        controls.dungeonBtn.label:SetText("DungeonJournal Missing")
        controls.browseInfo:SetText("|cffffcc44DungeonJournal not detected.|r Use Manual Add above (item ID or item link).")
        for i = 1, #browseRows do
            browseRows[i]:Hide()
        end
        return
    end

    local dKey = ensureSelectedDungeon()
    controls.dungeonBtn.label:SetText(dKey or "Select Dungeon")
    if not dKey then
        controls.browseInfo:SetText("No dungeons available.")
        return
    end

    local items, err, meta = J.ListLoot(dKey)
    if not items then
        controls.browseInfo:SetText("|cffff6666" .. tostring(err) .. "|r")
        return
    end

    local filtered = {}
    for i = 1, #items do
        local entry = items[i]
        local info = LT.Compat.GetItemInfo(entry.itemID)
        local srcJoined = table.concat(entry.sources, ", ")
        if browseFilterText == ""
            or (info.name and info.name:lower():find(browseFilterText, 1, true))
            or srcJoined:lower():find(browseFilterText, 1, true)
            or tostring(entry.itemID):find(browseFilterText, 1, true) then
            filtered[#filtered + 1] = { entry = entry, info = info, srcJoined = srcJoined }
        end
    end

    local statusLine = string.format("%s — %d/%d items shown", dKey, #filtered, meta.totalUnique)
    if meta.unresolved > 0 then
        statusLine = statusLine .. string.format(" (%d unresolved)", meta.unresolved)
    end
    if meta.incomplete then
        statusLine = statusLine .. " [shared loot partial]"
    end
    controls.browseInfo:SetText(statusLine)

    for i = 1, #filtered do
        local f = filtered[i]
        local row = ensureBrowseRow(i)
        local id = f.entry.itemID
        row.itemID = id
        row.icon:SetTexture(f.info.icon)
        local r, g, b = LT.Compat.GetQualityColor(f.info.quality)
        row.nameText:SetText(f.info.name)
        row.nameText:SetTextColor(r, g, b)
        row.srcText:SetText(f.srcJoined)

        local inList = LT.Wishlist.Has(id)
        if inList then
            row.addBtn.label:SetText("Remove")
            row.addBtn._active = true
            if type(row.addBtn.SetBackdropColor) == "function" then
                row.addBtn:SetBackdropColor(0.28, 0.22, 0.22, 1)
            end
        else
            row.addBtn.label:SetText("Add")
            row.addBtn._active = false
            if type(row.addBtn.SetBackdropColor) == "function" then
                row.addBtn:SetBackdropColor(0.16, 0.20, 0.25, 1)
            end
        end

        row.addBtn:SetScript("OnClick", function()
            if LT.Wishlist.Has(id) then
                LT.Wishlist.Remove(id)
            else
                local count = LT.Acquisition.ReadCount(id)
                local label = dKey .. " — " .. f.srcJoined
                local goal, _, isNew = LT.Wishlist.Add(id, f.entry.sourceKey, label, count)
                if isNew and goal and goal.alreadyOwnedOnAdd then
                    LT.Compat.Print(f.info.name .. " is already in your bags (" .. tostring(count) .. "). Mark obtained manually if desired.")
                end
            end
            UI.Refresh()
        end)
        row:Show()
    end

    for i = #filtered + 1, #browseRows do
        browseRows[i]:Hide()
    end
    controls.browseContent:SetHeight(math.max(40, #filtered * ROW_HEIGHT))
end

local function ensureMineRow(index)
    if mineRows[index] then
        return mineRows[index]
    end
    local row = createStyledFrame("Frame", nil, controls.mineContent)
    row:SetSize(506, ROW_HEIGHT + 4)
    row:SetPoint("TOPLEFT", 2, -((index - 1) * (ROW_HEIGHT + 6)))
    applyPanelBackdrop(row, 0.12, 0.14, 0.18, 0.9, 0.22, 0.26, 0.32, 0.8)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", 6, 0)
    row.icon = icon

    local hit = CreateFrame("Button", nil, row)
    hit:SetPoint("TOPLEFT", 4, -2)
    hit:SetPoint("BOTTOMRIGHT", -138, 2)
    hit:SetScript("OnEnter", function()
        showItemTooltip(row, row.itemID)
    end)
    hit:SetScript("OnLeave", hideItemTooltip)

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
    nameText:SetPoint("RIGHT", -142, 0)
    nameText:SetJustifyH("LEFT")
    row.nameText = nameText

    local metaText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    metaText:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 1)
    metaText:SetPoint("RIGHT", -142, 0)
    metaText:SetJustifyH("LEFT")
    row.metaText = metaText

    local actionBtn = createFlatButton(row, 84, 22, "Obtained", nil)
    actionBtn:SetPoint("RIGHT", -34, 0)
    row.actionBtn = actionBtn

    local delBtn = createFlatButton(row, 24, 22, "X", nil)
    delBtn:SetPoint("RIGHT", -6, 0)
    row.delBtn = delBtn

    mineRows[index] = row
    return row
end

function UI.RefreshMine()
    if not mainFrame then
        return
    end
    for key, btn in pairs(controls.mineFilterBtns) do
        btn._active = (key == mineFilterMode)
        if type(btn.SetBackdropColor) == "function" then
            if btn._active then
                btn:SetBackdropColor(0.18, 0.38, 0.38, 1)
            else
                btn:SetBackdropColor(0.16, 0.20, 0.25, 1)
            end
        end
    end

    local allGoals = LT.Wishlist.List()
    local pendingCount, obtainedCount = 0, 0
    local shown = {}
    for i = 1, #allGoals do
        local g = allGoals[i]
        if g.state == "obtained" then
            obtainedCount = obtainedCount + 1
        else
            pendingCount = pendingCount + 1
        end
        if mineFilterMode == "all"
            or (mineFilterMode == "pending" and g.state ~= "obtained")
            or (mineFilterMode == "obtained" and g.state == "obtained") then
            shown[#shown + 1] = g
        end
    end

    controls.mineSummary:SetText(string.format("Total: %d (%d pending, %d obtained). Bag count is shown separately from completion.", #allGoals, pendingCount, obtainedCount))

    for i = 1, #shown do
        local goal = shown[i]
        local row = ensureMineRow(i)
        local id = goal.itemID
        local info = LT.Compat.GetItemInfo(id)
        row.itemID = id
        row.icon:SetTexture(info.icon)
        local r, g, b = LT.Compat.GetQualityColor(info.quality)
        row.nameText:SetText(info.name)
        row.nameText:SetTextColor(r, g, b)

        local statusBadge
        if goal.state == "obtained" then
            local via = (goal.evidence == "inventory") and "Auto" or "Manual"
            statusBadge = "|cff58e08cObtained (" .. via .. ")|r"
        else
            statusBadge = "|cffffcc44Pending|r"
            if goal.alreadyOwnedOnAdd then
                statusBadge = statusBadge .. " |cffaaaaaa[Owned on add]|r"
            end
        end

        local ownedStr = (type(goal.observedCount) == "number") and tostring(goal.observedCount) or "?"
        local srcStr = formatSourceList(goal.sources, goal.sourceLabels)
        row.metaText:SetText(statusBadge .. "  |  Owned: " .. ownedStr .. "  |  " .. srcStr)

        if goal.state == "obtained" then
            row.actionBtn.label:SetText("Reset")
            row.actionBtn:SetScript("OnClick", function()
                local count = LT.Acquisition.ReadCount(id)
                LT.Wishlist.Reset(id, count)
                UI.Refresh()
            end)
        else
            row.actionBtn.label:SetText("Obtained")
            row.actionBtn:SetScript("OnClick", function()
                local count = LT.Acquisition.ReadCount(id)
                LT.Wishlist.MarkObtained(id, "manual", count)
                UI.Refresh()
            end)
        end

        row.delBtn:SetScript("OnClick", function()
            LT.Wishlist.Remove(id)
            UI.Refresh()
        end)

        row:Show()
    end

    for i = #shown + 1, #mineRows do
        mineRows[i]:Hide()
    end
    controls.mineContent:SetHeight(math.max(40, #shown * (ROW_HEIGHT + 6)))
end

local function ensurePartyRow(index)
    if partyRows[index] then
        return partyRows[index]
    end
    local row = createStyledFrame("Frame", nil, controls.partyContent)
    row:SetSize(506, ROW_HEIGHT + 4)
    row:SetPoint("TOPLEFT", 2, -((index - 1) * (ROW_HEIGHT + 6)))
    applyPanelBackdrop(row, 0.12, 0.14, 0.18, 0.9, 0.22, 0.26, 0.32, 0.8)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("LEFT", 6, 0)
    row.icon = icon

    local hit = CreateFrame("Button", nil, row)
    hit:SetAllPoints(row)
    hit:SetScript("OnEnter", function()
        showItemTooltip(row, row.itemID)
    end)
    hit:SetScript("OnLeave", hideItemTooltip)

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
    nameText:SetPoint("RIGHT", -8, 0)
    nameText:SetJustifyH("LEFT")
    row.nameText = nameText

    local ownersText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ownersText:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 1)
    ownersText:SetPoint("RIGHT", -8, 0)
    ownersText:SetJustifyH("LEFT")
    row.ownersText = ownersText

    partyRows[index] = row
    return row
end

function UI.RefreshParty()
    if not mainFrame then
        return
    end
    local sharing = LT.Storage.GetSharingEnabled()
    controls.shareCheck:SetChecked(sharing)

    if not LT.PartySync then
        controls.partyStatus:SetText("PartySync module unavailable.")
        controls.partyMembers:SetText("")
        return
    end

    local st = LT.PartySync.GetStatus()
    local chLabel = st.channel or "Solo (no party)"
    local combatNote = st.inCombat and " | In Combat (deferred)" or ""
    controls.partyStatus:SetText(string.format("Channel: %s | Prefix: %s%s | Live sync unverified", chLabel, tostring(st.prefixStatus), combatNote))

    local peers = LT.PartySync.GetPeers()
    if #peers == 0 then
        controls.partyMembers:SetText("Party members: Solo (join a 5-player party to sync).")
    else
        local parts = {}
        for i = 1, #peers do
            local p = peers[i]
            parts[#parts + 1] = p.name .. " [" .. tostring(p.status) .. "]"
        end
        controls.partyMembers:SetText("Peers: " .. table.concat(parts, "  |  "))
    end

    local summary = LT.PartySync.GetGroupItemSummary()
    for i = 1, #summary do
        local entry = summary[i]
        local row = ensurePartyRow(i)
        local info = LT.Compat.GetItemInfo(entry.itemID)
        row.itemID = entry.itemID
        row.icon:SetTexture(info.icon)
        local r, g, b = LT.Compat.GetQualityColor(info.quality)
        row.nameText:SetText(info.name)
        row.nameText:SetTextColor(r, g, b)

        local segments = {}
        if #entry.pending > 0 then
            segments[#segments + 1] = "|cffffcc44Need:|r " .. table.concat(entry.pending, ", ")
        end
        if #entry.obtained > 0 then
            segments[#segments + 1] = "|cff58e08cObtained:|r " .. table.concat(entry.obtained, ", ")
        end
        row.ownersText:SetText(table.concat(segments, "   |   "))
        row:Show()
    end

    for i = #summary + 1, #partyRows do
        partyRows[i]:Hide()
    end
    controls.partyContent:SetHeight(math.max(40, #summary * (ROW_HEIGHT + 6)))
end

function UI.Refresh()
    if not mainFrame then
        return
    end
    local count = #LT.Wishlist.List()
    if tabButtons.mine then
        tabButtons.mine.label:SetText("Mine (" .. tostring(count) .. ")")
    end
    if not mainFrame:IsShown() then
        return
    end
    if activeTab == "browse" then
        UI.RefreshBrowse()
    elseif activeTab == "mine" then
        UI.RefreshMine()
    elseif activeTab == "party" then
        UI.RefreshParty()
    end
end

function UI.Init()
    if mainFrame or type(CreateFrame) ~= "function" then
        return
    end

    local f = createStyledFrame("Frame", "LootTogetherFrame", UIParent)
    f:SetSize(560, 470)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        if LT.Storage and point then
            LT.Storage.SetWindowPosition(point, x or 0, y or 0)
        end
    end)

    local pos = LT.Storage and LT.Storage.GetWindowPosition() or { point = "CENTER", x = 0, y = 0 }
    f:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)
    applyPanelBackdrop(f, 0.08, 0.10, 0.13, 0.96, 0.35, 0.55, 0.55, 1)

    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "LootTogetherFrame")
    end

    -- Header
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("|cff71d5c8LootTogether|r")

    local subtitle = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    subtitle:SetPoint("LEFT", title, "RIGHT", 10, -1)
    subtitle:SetText("Personal Wishlist & Party Sync")

    local closeBtn = createFlatButton(f, 24, 22, "X", function() f:Hide() end)
    closeBtn:SetPoint("TOPRIGHT", -10, -10)

    -- Tabs
    local tabSpecs = {
        { key = "browse", label = "Browse" },
        { key = "mine", label = "Mine (0)" },
        { key = "party", label = "Party" },
    }
    local prevTab = nil
    for i = 1, #tabSpecs do
        local spec = tabSpecs[i]
        local btn = createFlatButton(f, 100, 24, spec.label, function() setTab(spec.key) end)
        if not prevTab then
            btn:SetPoint("TOPLEFT", 12, -38)
        else
            btn:SetPoint("LEFT", prevTab, "RIGHT", 6, 0)
        end
        tabButtons[spec.key] = btn
        prevTab = btn
    end

    -- Body container
    local body = createStyledFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", 10, -66)
    body:SetPoint("BOTTOMRIGHT", -10, 10)
    applyPanelBackdrop(body, 0.10, 0.12, 0.16, 0.92, 0.24, 0.30, 0.36, 1)

    tabPanels.browse = buildBrowseTab(body)
    tabPanels.mine = buildMineTab(body)
    tabPanels.party = buildPartyTab(body)

    mainFrame = f
    f:Hide()
    setTab("browse")
end

function UI.Show()
    if not mainFrame then
        UI.Init()
    end
    if mainFrame then
        mainFrame:Show()
        UI.Refresh()
    end
end

function UI.Hide()
    if mainFrame then
        mainFrame:Hide()
    end
end

function UI.Toggle()
    if not mainFrame then
        UI.Init()
    end
    if not mainFrame then
        return
    end
    if mainFrame:IsShown() then
        mainFrame:Hide()
    else
        mainFrame:Show()
        UI.Refresh()
    end
end
