-- Forever Crafting Helper: Crafting window checkboxes & side shopping list panel.

local _, FCH = ...

local BACKDROP_TEMPLATE = BackdropTemplateMixin and "BackdropTemplate" or nil

local PANEL_WIDTH = 290
local PANEL_HEIGHT = 480
local QUEUE_ROW_HEIGHT = 24
local REAGENT_ROW_HEIGHT = 28

local panel
local tradeSkillCheckboxes = {}
local craftCheckboxes = {}
local tradeSkillToggleBtn
local craftToggleBtn
local tradeSkillHooked = false
local tradeSkillScrollBoxHooked = false
local tradeSkillSelectionHooked = false
local craftHooked = false
local userClosedPanel = false

local queueRowPool = {}
local reagentRowPool = {}

-- Helper to apply a clean Classic-style dark backdrop
local function ApplyPanelBackdrop(frame, bgAlpha)
    if not frame.SetBackdrop then return end
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(0.06, 0.06, 0.08, bgAlpha or 0.94)
    frame:SetBackdropBorderColor(0.75, 0.62, 0.30, 0.95)
end

local function ApplySectionBackdrop(frame)
    if not frame.SetBackdrop then return end
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = false,
        edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    frame:SetBackdropColor(0.03, 0.03, 0.04, 0.72)
    frame:SetBackdropBorderColor(0.45, 0.38, 0.22, 0.75)
end

-- Create a small clickable button
local function CreateMiniButton(parent, width, height, text, onClick)
    local btn = CreateFrame("Button", nil, parent, BACKDROP_TEMPLATE)
    btn:SetSize(width, height)
    if btn.SetBackdrop then
        btn:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 8,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        btn:SetBackdropColor(0.18, 0.16, 0.12, 0.95)
        btn:SetBackdropBorderColor(0.65, 0.54, 0.28, 0.9)
    end
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(text)
    btn.label = fs
    btn:SetScript("OnEnter", function(self)
        if self.SetBackdropColor then
            self:SetBackdropColor(0.32, 0.27, 0.18, 1)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if self.SetBackdropColor then
            self:SetBackdropColor(0.18, 0.16, 0.12, 0.95)
        end
    end)
    btn:SetScript("OnClick", onClick)
    return btn
end

-- Anchor the panel next to the active crafting frame, or at the user's saved position
function FCH.AnchorPanel()
    if not panel then return end
    panel:ClearAllPoints()
    panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    if FCH.db and FCH.db.panelPoint then
        local p = FCH.db.panelPoint
        panel:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    elseif ProfessionsFrame and ProfessionsFrame:IsShown() then
        -- Leave room for the right-side profession tabs on WoW Forever's ProfessionsFrame
        panel:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", 46, -16)
    elseif TradeSkillFrame and TradeSkillFrame:IsShown() then
        panel:SetPoint("TOPLEFT", TradeSkillFrame, "TOPRIGHT", 46, -16)
    elseif CraftFrame and CraftFrame:IsShown() then
        panel:SetPoint("TOPLEFT", CraftFrame, "TOPRIGHT", -30, -12)
    else
        panel:SetPoint("CENTER", UIParent, "CENTER", 260, 40)
    end
    FCH.UpdateLayout()
end

function FCH.UpdateLayout()
    if not panel then return end
    local totalH = panel:GetHeight()
    local queueH = math.floor(math.max(96, math.min(148, totalH * 0.30)))
    panel.queueBox:SetHeight(queueH)
end

-- Create a compact numeric EditBox for entering craft quantities directly
local function CreateQtyBox(parent, width, height, onCommit)
    local box = CreateFrame("EditBox", nil, parent, BACKDROP_TEMPLATE)
    box:SetSize(width, height)
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(4)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetJustifyH("CENTER")
    box:SetTextInsets(2, 2, 0, 0)
    if box.SetBackdrop then
        box:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 8,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        box:SetBackdropColor(0.05, 0.05, 0.06, 0.95)
        box:SetBackdropBorderColor(0.55, 0.46, 0.24, 0.9)
    end
    box:SetScript("OnEditFocusGained", function(self)
        self.savedText = self:GetText()
        self:HighlightText()
    end)
    box:SetScript("OnEscapePressed", function(self)
        if self.savedText then
            self:SetText(self.savedText)
        end
        self:ClearFocus()
    end)
    box:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        local val = tonumber(self:GetText())
        if onCommit then
            onCommit(self, val)
        end
    end)
    box:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Craft Quantity", 1, 0.82, 0)
        GameTooltip:AddLine("Click and type how many to craft (e.g. 10).", 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    return box
end

-- Acquire or create a row frame for the queued recipes list
local function GetQueueRow(parent, index)
    local row = queueRowPool[index]
    if row then return row end

    row = CreateFrame("Frame", nil, parent)
    row:SetHeight(QUEUE_ROW_HEIGHT)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.removeBtn = CreateMiniButton(row, 18, 18, "x", function(self)
        if self.recipeKey then
            local entry = FCH.GetQueuedRecipe(self.recipeKey)
            if entry then
                FCH.SetRecipeQueued(entry, false)
            end
        end
    end)
    row.removeBtn:SetPoint("RIGHT", -2, 0)
    row.removeBtn.label:SetTextColor(1, 0.45, 0.45)

    row.plusBtn = CreateMiniButton(row, 18, 18, "+", function(self)
        if self.recipeKey then
            FCH.AdjustRecipeQty(self.recipeKey, 1)
        end
    end)
    row.plusBtn:SetPoint("RIGHT", row.removeBtn, "LEFT", -2, 0)

    row.qtyBox = CreateQtyBox(row, 28, 18, function(self, val)
        if self.recipeKey and val ~= nil then
            FCH.SetRecipeQty(self.recipeKey, val)
        end
    end)
    row.qtyBox:SetPoint("RIGHT", row.plusBtn, "LEFT", -2, 0)

    row.minusBtn = CreateMiniButton(row, 18, 18, "-", function(self)
        if self.recipeKey then
            FCH.AdjustRecipeQty(self.recipeKey, -1)
        end
    end)
    row.minusBtn:SetPoint("RIGHT", row.qtyBox, "LEFT", -2, 0)

    row.nameBtn = CreateFrame("Button", nil, row)
    row.nameBtn:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
    row.nameBtn:SetPoint("RIGHT", row.minusBtn, "LEFT", -4, 0)
    row.nameBtn:SetHeight(QUEUE_ROW_HEIGHT)

    row.nameText = row.nameBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.nameText:SetAllPoints()
    row.nameText:SetJustifyH("LEFT")
    row.nameText:SetWordWrap(false)

    row.nameBtn:SetScript("OnEnter", function(self)
        local entry = self.entry
        if not entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if entry.link then
            GameTooltip:SetHyperlink(entry.link)
        else
            GameTooltip:SetText(entry.name or "Recipe", 1, 0.82, 0)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Queued: " .. (entry.qty or 1), 0.7, 0.9, 1)
        for _, r in ipairs(entry.reagents or {}) do
            local req = (r.count or 0) * (entry.qty or 1)
            GameTooltip:AddDoubleLine(r.name or r.key, tostring(req), 0.9, 0.9, 0.9, 1, 0.82, 0)
        end
        GameTooltip:Show()
    end)
    row.nameBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    row.nameBtn:SetScript("OnClick", function(self)
        if IsModifiedClick("CHATLINK") and self.entry and self.entry.link then
            ChatEdit_InsertLink(self.entry.link)
        end
    end)

    queueRowPool[index] = row
    return row
end

-- Acquire or create a row frame for the reagent totals list
local function GetReagentRow(parent, index)
    local row = reagentRowPool[index]
    if row then return row end

    row = CreateFrame("Button", nil, parent)
    row:SetHeight(REAGENT_ROW_HEIGHT)
    row:EnableMouse(true)
    row:RegisterForClicks("LeftButtonUp")

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(1, 1, 1, 0.03)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT", 4, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.statusText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.statusText:SetPoint("TOPRIGHT", -4, -3)
    row.statusText:SetJustifyH("RIGHT")

    row.subText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.subText:SetPoint("BOTTOMRIGHT", -4, 3)
    row.subText:SetJustifyH("RIGHT")

    row.nameText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.nameText:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.nameText:SetPoint("RIGHT", row.statusText, "LEFT", -6, 0)
    row.nameText:SetJustifyH("LEFT")
    row.nameText:SetWordWrap(false)

    row:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(1, 0.85, 0.35, 0.12)
        local data = self.data
        if not data then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if data.link then
            GameTooltip:SetHyperlink(data.link)
        else
            GameTooltip:SetText(data.name or "Reagent", 1, 1, 1)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Total Needed:", tostring(data.required), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine("In Bags:", tostring(data.bags), 0.85, 0.85, 0.85, 1, 1, 1)
        GameTooltip:AddDoubleLine(
            FCH.charDB.bankScannedAt and "In Bank:" or "In Bank (not scanned):",
            tostring(data.bank),
            0.85, 0.85, 0.85,
            FCH.charDB.bankScannedAt and 1 or 0.6,
            FCH.charDB.bankScannedAt and 1 or 0.6,
            FCH.charDB.bankScannedAt and 1 or 0.6
        )
        if data.missing > 0 then
            GameTooltip:AddDoubleLine("Need to Buy:", tostring(data.missing), 1, 0.4, 0.3, 1, 0.4, 0.3)
        else
            GameTooltip:AddDoubleLine("Need to Buy:", "0 (Ready!)", 0.3, 1, 0.4, 0.3, 1, 0.4)
        end
        if data.isVendor then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Sold by standard crafting vendors", 0.45, 0.85, 1)
            GameTooltip:AddLine("Excluded from AH scans & totals.", 0.65, 0.65, 0.65)
        elseif FCH.Market and data.unitPrice then
            GameTooltip:AddLine(" ")
            local srcLabel = (data.priceSource == "scan") and "AH scan" or "Auctionator"
            GameTooltip:AddDoubleLine("Unit Price (" .. srcLabel .. "):", FCH.Market.FormatMoney(data.unitPrice), 0.9, 0.85, 0.65, 1, 1, 1)
            if data.totalCost and data.missing > 0 then
                GameTooltip:AddDoubleLine("Est. Subtotal:", FCH.Market.FormatMoney(data.totalCost), 1, 0.82, 0, 1, 0.95, 0.7)
            end
        end
        if data.swappedFrom then
            local sw = data.swappedFrom
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(string.format("Craft %d x %s (cheaper than buying)", sw.missingQty, sw.fromName), 0.35, 1, 0.55)
            if sw.craftUnitCost then
                GameTooltip:AddDoubleLine("Craft cost (each):", FCH.Market.FormatMoney(sw.craftUnitCost), 0.8, 0.8, 0.8, 0.35, 1, 0.55)
            end
            if sw.buyUnitPrice then
                GameTooltip:AddDoubleLine("Buy price (each):", FCH.Market.FormatMoney(sw.buyUnitPrice), 0.8, 0.8, 0.8, 1, 0.65, 0.5)
            end
            if sw.savingsPerUnit and sw.savingsPerUnit > 0 then
                GameTooltip:AddDoubleLine("Saves per unit:", FCH.Market.FormatMoney(sw.savingsPerUnit), 0.35, 1, 0.55, 0.35, 1, 0.55)
            end
        elseif data.craftComparison then
            local cc = data.craftComparison
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Cheaper to buy directly (" .. (cc.prof or "Craft") .. "):", 0.75, 0.85, 1)
            if cc.buyUnitPrice then
                GameTooltip:AddDoubleLine("Buy price (each):", FCH.Market.FormatMoney(cc.buyUnitPrice), 0.8, 0.8, 0.8, 0.35, 1, 0.55)
            end
            GameTooltip:AddDoubleLine("Craft cost (each):", FCH.Market.FormatMoney(cc.craftUnitCost), 0.8, 0.8, 0.8, 1, 0.75, 0.6)
        end
        if data.sources and #data.sources > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Used by:", 0.75, 0.75, 0.75)
            for _, src in ipairs(data.sources) do
                GameTooltip:AddDoubleLine(
                    "  " .. src.recipeName .. " (x" .. src.qty .. ")",
                    tostring(src.amount),
                    0.8, 0.8, 0.8, 1, 0.82, 0
                )
            end
        end
        GameTooltip:AddLine(" ")
        if data.isVendor then
            GameTooltip:AddLine("Buy from trade goods / profession vendor", 0.45, 0.85, 1)
        elseif FCH.Market and FCH.Market.CanScanAH() and data.itemID then
            GameTooltip:AddLine("Click to search on Auction House", 0.4, 0.85, 1)
        end
        if data.link then
            GameTooltip:AddLine("Shift-click to link item in chat", 0.55, 0.55, 0.55)
        end
        GameTooltip:Show()
    end)

    row:SetScript("OnLeave", function(self)
        local data = self.data
        if data and data.missing == 0 then
            self.bg:SetColorTexture(0.1, 0.5, 0.15, 0.08)
        else
            self.bg:SetColorTexture(1, 1, 1, (self.rowIndex % 2 == 0) and 0.03 or 0.0)
        end
        GameTooltip:Hide()
    end)

    row:SetScript("OnClick", function(self)
        if IsModifiedClick("CHATLINK") and self.data and self.data.link then
            ChatEdit_InsertLink(self.data.link)
        elseif self.data and not self.data.isVendor and FCH.Market and FCH.Market.CanScanAH() and self.data.itemID then
            FCH.Market.SearchItem(self.data.itemID, self.data.missing, self.data.name)
        end
    end)

    reagentRowPool[index] = row
    return row
end

-- Refresh both scrolling lists inside the panel
function FCH.RefreshPanel()
    if not panel or not panel:IsShown() then return end

    -- Sync filter checkboxes
    panel.includeBankCheck:SetChecked(FCH.db.includeBank)
    panel.hideCompleteCheck:SetChecked(FCH.db.hideComplete)

    -- 0. Selected recipe checkbox bar
    if FCH.HookCraftingFrames then
        FCH.HookCraftingFrames()
    end
    local selected = FCH.ReadSelectedRecipe and FCH.ReadSelectedRecipe() or nil
    if panel.selectedBar then
        if selected then
            local queuedEntry = FCH.GetQueuedRecipe(selected.key)
            panel.selectedCheck:Enable()
            panel.selectedCheck:SetChecked(queuedEntry ~= nil)
            panel.selectedCheck.recipe = selected
            panel.selectedLabel:SetText(selected.name or "Selected Recipe")
            panel.selectedLabel:SetTextColor(1, 0.88, 0.45)
            if panel.selectedQtyBox then
                panel.selectedQtyBox:Enable()
                panel.selectedQtyBox.recipe = selected
                if not panel.selectedQtyBox:HasFocus() then
                    panel.selectedQtyBox:SetText(tostring(queuedEntry and queuedEntry.qty or 1))
                end
            end
        else
            panel.selectedCheck:Disable()
            panel.selectedCheck:SetChecked(false)
            panel.selectedCheck.recipe = nil
            panel.selectedLabel:SetText("Click a recipe to add it")
            panel.selectedLabel:SetTextColor(0.6, 0.6, 0.6)
            if panel.selectedQtyBox then
                panel.selectedQtyBox:Disable()
                panel.selectedQtyBox.recipe = nil
                if not panel.selectedQtyBox:HasFocus() then
                    panel.selectedQtyBox:SetText("1")
                end
            end
        end
    end

    -- 1. Queue list
    local queue = FCH.GetQueuedList()
    panel.queueTitle:SetText("Queue (" .. #queue .. ")")

    local qContent = panel.queueContent
    local qWidth = math.max(180, panel.queueScroll:GetWidth() - 4)
    qContent:SetWidth(qWidth)

    for i = 1, #queue do
        local entry = queue[i]
        local row = GetQueueRow(qContent, i)
        row:SetWidth(qWidth)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * QUEUE_ROW_HEIGHT)

        row.icon:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.nameText:SetText(entry.name or "Unknown")
        row.qtyBox.recipeKey = entry.key
        if not row.qtyBox:HasFocus() then
            row.qtyBox:SetText(tostring(entry.qty or 1))
        end
        row.nameBtn.entry = entry
        row.minusBtn.recipeKey = entry.key
        row.plusBtn.recipeKey = entry.key
        row.removeBtn.recipeKey = entry.key
        row:Show()
    end
    for i = #queue + 1, #queueRowPool do
        queueRowPool[i]:Hide()
    end
    qContent:SetHeight(math.max(1, #queue * QUEUE_ROW_HEIGHT))
    panel.queueEmpty:SetShown(#queue == 0)

    -- 2. Totals list
    local rows, missingCount, completeCount, totalEstCost, hasAnyPrice = FCH.ComputeTotals()
    local scanStatus = FCH.Market and FCH.Market.GetStatusText and FCH.Market.GetStatusText()
    if panel.scanBtn then
        if scanStatus then
            panel.scanBtn.label:SetText("...")
            panel.scanBtn:Disable()
        else
            panel.scanBtn.label:SetText("Scan AH")
            panel.scanBtn:Enable()
        end
    end

    if scanStatus then
        panel.totalsSummary:SetText("|cff66d9ff" .. scanStatus .. "|r")
    elseif #queue == 0 then
        panel.totalsSummary:SetText("")
    elseif missingCount > 0 then
        panel.totalsSummary:SetText("|cffff6b57" .. missingCount .. " to buy|r")
    else
        panel.totalsSummary:SetText("|cff4dff6bAll ready!|r")
    end

    -- Required tools / crafting stations (e.g. Spinning Wheel, Anvil, Forge, Blacksmith Hammer)
    local reqs = FCH.GetQueuedRequirements and FCH.GetQueuedRequirements() or {}
    if panel.reqLine then
        if #reqs > 0 then
            local parts = {}
            for _, req in ipairs(reqs) do
                if req.met then
                    table.insert(parts, "|cff4dff6b" .. req.name .. "|r")
                else
                    table.insert(parts, "|cffff6b57" .. req.name .. "|r")
                end
            end
            panel.reqLine:SetText("|cffffd100Requires:|r " .. table.concat(parts, ", "))
            panel.reqLine:Show()
            panel.reagentBox:ClearAllPoints()
            panel.reagentBox:SetPoint("TOPLEFT", panel.reqLine, "BOTTOMLEFT", 0, -4)
            panel.reagentBox:SetPoint("BOTTOMRIGHT", -10, 24)
        else
            panel.reqLine:Hide()
            panel.reagentBox:ClearAllPoints()
            panel.reagentBox:SetPoint("TOPLEFT", panel.includeBankCheck, "BOTTOMLEFT", 2, -4)
            panel.reagentBox:SetPoint("BOTTOMRIGHT", -10, 24)
        end
    end

    if hasAnyPrice and missingCount > 0 and FCH.Market then
        panel.bankHint:SetText("Est. AH Total: |cffffd100" .. FCH.Market.FormatMoney(totalEstCost) .. "|r")
        panel.bankHint:Show()
    elseif FCH.db.includeBank and not FCH.charDB.bankScannedAt then
        panel.bankHint:SetText("|cffffb84dBank not scanned yet — open bank once.|r")
        panel.bankHint:Show()
    else
        panel.bankHint:Hide()
    end

    local rContent = panel.reagentContent
    local rWidth = math.max(180, panel.reagentScroll:GetWidth() - 4)
    rContent:SetWidth(rWidth)

    for i = 1, #rows do
        local data = rows[i]
        local row = GetReagentRow(rContent, i)
        row.rowIndex = i
        row.data = data
        row:SetWidth(rWidth)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * REAGENT_ROW_HEIGHT)

        row.icon:SetTexture(data.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.nameText:SetText(data.name or data.key)

        if data.missing > 0 then
            local haveStr = (FCH.db.includeBank and data.bank and data.bank > 0)
                and (data.bags .. "+" .. data.bank .. "b/" .. data.required)
                or (data.have .. "/" .. data.required)
            if data.isVendor then
                row.nameText:SetTextColor(0.65, 0.88, 1)
                row.statusText:SetText("|cffff6b57Buy " .. data.missing .. "|r")
                row.subText:SetText(haveStr .. " · |cff66d9ffVendor|r")
                row.bg:SetColorTexture(0.12, 0.28, 0.42, 0.14)
            elseif data.swappedFrom then
                row.nameText:SetTextColor(0.45, 1, 0.6)
                row.statusText:SetText("|cffff6b57Buy " .. data.missing .. "|r")
                local costStr = (data.totalCost and FCH.Market) and (" · " .. FCH.Market.FormatMoney(data.totalCost)) or ""
                row.subText:SetText(haveStr .. " |cff4dff6b<C|r" .. costStr)
                row.bg:SetColorTexture(0.15, 0.45, 0.2, 0.12)
            else
                row.nameText:SetTextColor(1, 0.92, 0.72)
                row.statusText:SetText("|cffff6b57Buy " .. data.missing .. "|r")
                if data.totalCost and FCH.Market then
                    row.subText:SetText(haveStr .. " · " .. FCH.Market.FormatMoney(data.totalCost))
                else
                    row.subText:SetText(haveStr .. " have")
                end
                row.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0.0)
            end
        else
            local haveStr = (FCH.db.includeBank and data.bank and data.bank > 0)
                and (data.bags .. "+" .. data.bank .. "b/" .. data.required)
                or (data.have .. "/" .. data.required)
            row.nameText:SetTextColor(0.55, 0.95, 0.62)
            row.statusText:SetText("|cff4dff6bReady|r")
            row.subText:SetText(haveStr)
            row.bg:SetColorTexture(0.1, 0.5, 0.15, 0.08)
        end

        row:Show()
    end
    for i = #rows + 1, #reagentRowPool do
        reagentRowPool[i]:Hide()
    end
    rContent:SetHeight(math.max(1, #rows * REAGENT_ROW_HEIGHT))

    if #queue == 0 then
        panel.reagentEmpty:SetText("Check recipes in your crafting\nwindow to see total mats needed.")
        panel.reagentEmpty:Show()
    elseif #rows == 0 and completeCount > 0 then
        panel.reagentEmpty:SetText("|cff4dff6bYou have everything needed!|r")
        panel.reagentEmpty:Show()
    else
        panel.reagentEmpty:Hide()
    end
end

-- Create the main shopping list panel
local function CreatePanel()
    panel = CreateFrame("Frame", "ForeverCraftingHelperFrame", UIParent, BACKDROP_TEMPLATE)
    panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self)
        self:StartMoving()
    end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        FCH.db.panelPoint = { point, relPoint, x, y }
    end)
    ApplyPanelBackdrop(panel, 0.95)
    panel:Hide()

    -- Title
    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.title:SetPoint("TOPLEFT", 12, -10)
    panel.title:SetText("Crafting Helper")

    -- Close button
    panel.closeBtn = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    panel.closeBtn:SetPoint("TOPRIGHT", -2, -2)
    panel.closeBtn:SetScript("OnClick", function()
        userClosedPanel = true
        panel:Hide()
    end)

    -- Currently selected recipe quick-checkbox bar
    panel.selectedBar = CreateFrame("Frame", nil, panel, BACKDROP_TEMPLATE)
    panel.selectedBar:SetPoint("TOPLEFT", 10, -28)
    panel.selectedBar:SetPoint("TOPRIGHT", -10, -28)
    panel.selectedBar:SetHeight(24)
    ApplySectionBackdrop(panel.selectedBar)

    panel.selectedCheck = CreateFrame("CheckButton", "FCHSelectedRecipeCheck", panel.selectedBar, "UICheckButtonTemplate")
    panel.selectedCheck:SetSize(20, 20)
    panel.selectedCheck:SetPoint("LEFT", 3, 0)
    panel.selectedCheck:SetScript("OnClick", function(self)
        local recipe = self.recipe
        if not recipe then
            self:SetChecked(false)
            return
        end
        local checked = self:GetChecked() and true or false
        local desiredQty = panel.selectedQtyBox and tonumber(panel.selectedQtyBox:GetText()) or 1
        if not desiredQty or desiredQty < 1 then desiredQty = 1 end
        FCH.SetRecipeQueued(recipe, checked, desiredQty)
    end)

    panel.selectedQtyBox = CreateQtyBox(panel.selectedBar, 32, 18, function(self, val)
        local recipe = self.recipe
        if not recipe then return end
        if val and val > 0 then
            if FCH.IsRecipeQueued(recipe.key) then
                FCH.SetRecipeQty(recipe.key, val)
            else
                -- Typing a quantity automatically checks & queues the recipe
                FCH.SetRecipeQueued(recipe, true, val)
            end
        elseif val == 0 and FCH.IsRecipeQueued(recipe.key) then
            FCH.SetRecipeQueued(recipe, false)
        end
    end)
    panel.selectedQtyBox:SetPoint("RIGHT", -4, 0)
    panel.selectedQtyBox:SetText("1")

    panel.selectedLabel = panel.selectedBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    panel.selectedLabel:SetPoint("LEFT", panel.selectedCheck, "RIGHT", 3, 0)
    panel.selectedLabel:SetPoint("RIGHT", panel.selectedQtyBox, "LEFT", -5, 0)
    panel.selectedLabel:SetJustifyH("LEFT")
    panel.selectedLabel:SetWordWrap(false)
    panel.selectedLabel:SetText("Click a recipe to add it")

    -- Queue section header
    panel.queueTitle = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.queueTitle:SetPoint("TOPLEFT", 12, -58)
    panel.queueTitle:SetText("Queue (0)")

    panel.clearBtn = CreateMiniButton(panel, 46, 18, "Clear", function()
        FCH.ClearQueue()
    end)
    panel.clearBtn:SetPoint("TOPRIGHT", -12, -55)

    -- Queue container box
    panel.queueBox = CreateFrame("Frame", nil, panel, BACKDROP_TEMPLATE)
    panel.queueBox:SetPoint("TOPLEFT", 10, -76)
    panel.queueBox:SetPoint("TOPRIGHT", -10, -76)
    panel.queueBox:SetHeight(112)
    ApplySectionBackdrop(panel.queueBox)

    panel.queueScroll = CreateFrame("ScrollFrame", "FCHQueueScrollFrame", panel.queueBox, "UIPanelScrollFrameTemplate")
    panel.queueScroll:SetPoint("TOPLEFT", 4, -4)
    panel.queueScroll:SetPoint("BOTTOMRIGHT", -24, 4)

    panel.queueContent = CreateFrame("Frame", nil, panel.queueScroll)
    panel.queueContent:SetSize(220, 1)
    panel.queueScroll:SetScrollChild(panel.queueContent)

    panel.queueEmpty = panel.queueBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.queueEmpty:SetPoint("CENTER", 0, 0)
    panel.queueEmpty:SetText("No recipes checked yet")

    -- Totals section header
    panel.totalsTitle = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.totalsTitle:SetPoint("TOPLEFT", panel.queueBox, "BOTTOMLEFT", 2, -8)
    panel.totalsTitle:SetText("Materials Needed")

    panel.scanBtn = CreateMiniButton(panel, 58, 18, "Scan AH", function()
        if FCH.Market and FCH.Market.StartScan then
            FCH.Market.StartScan()
        end
    end)
    panel.scanBtn:SetPoint("TOPRIGHT", panel.queueBox, "BOTTOMRIGHT", 0, -5)
    panel.scanBtn:SetScript("OnEnter", function(self)
        if self.SetBackdropColor then
            self:SetBackdropColor(0.32, 0.27, 0.18, 1)
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Scan Auction House", 1, 0.82, 0)
        GameTooltip:AddLine("Scans prices for all missing reagents and\nsub-ingredients (bolts, bars, parts, leathers).", 0.9, 0.9, 0.9, true)
        GameTooltip:Show()
    end)
    panel.scanBtn:SetScript("OnLeave", function(self)
        if self.SetBackdropColor then
            self:SetBackdropColor(0.18, 0.16, 0.12, 0.95)
        end
        GameTooltip:Hide()
    end)

    panel.totalsSummary = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.totalsSummary:SetPoint("RIGHT", panel.scanBtn, "LEFT", -6, 0)

    -- Filter checkboxes row
    panel.includeBankCheck = CreateFrame("CheckButton", "FCHIncludeBankCheck", panel, "UICheckButtonTemplate")
    panel.includeBankCheck:SetSize(20, 20)
    panel.includeBankCheck:SetPoint("TOPLEFT", panel.totalsTitle, "BOTTOMLEFT", -4, -3)
    panel.includeBankCheck.text = panel.includeBankCheck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    panel.includeBankCheck.text:SetPoint("LEFT", panel.includeBankCheck, "RIGHT", 2, 0)
    panel.includeBankCheck.text:SetText("Include Bank")
    panel.includeBankCheck:SetScript("OnClick", function(self)
        FCH.db.includeBank = self:GetChecked() and true or false
        FCH.RefreshPanel()
    end)

    panel.hideCompleteCheck = CreateFrame("CheckButton", "FCHHideCompleteCheck", panel, "UICheckButtonTemplate")
    panel.hideCompleteCheck:SetSize(20, 20)
    panel.hideCompleteCheck:SetPoint("LEFT", panel.includeBankCheck.text, "RIGHT", 14, 0)
    panel.hideCompleteCheck.text = panel.hideCompleteCheck:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    panel.hideCompleteCheck.text:SetPoint("LEFT", panel.hideCompleteCheck, "RIGHT", 2, 0)
    panel.hideCompleteCheck.text:SetText("Hide Ready")
    panel.hideCompleteCheck:SetScript("OnClick", function(self)
        FCH.db.hideComplete = self:GetChecked() and true or false
        FCH.RefreshPanel()
    end)

    -- Optional tools/stations requirement line (auto-hides when none required)
    panel.reqLine = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    panel.reqLine:SetPoint("TOPLEFT", panel.includeBankCheck, "BOTTOMLEFT", 2, -3)
    panel.reqLine:SetPoint("RIGHT", -12, 0)
    panel.reqLine:SetJustifyH("LEFT")
    panel.reqLine:SetWordWrap(true)
    panel.reqLine:Hide()

    -- Optional bank hint
    panel.bankHint = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.bankHint:SetPoint("BOTTOMLEFT", 12, 9)
    panel.bankHint:SetPoint("BOTTOMRIGHT", -12, 9)
    panel.bankHint:SetJustifyH("CENTER")
    panel.bankHint:Hide()

    -- Reagents container box
    panel.reagentBox = CreateFrame("Frame", nil, panel, BACKDROP_TEMPLATE)
    panel.reagentBox:SetPoint("TOPLEFT", panel.includeBankCheck, "BOTTOMLEFT", 2, -4)
    panel.reagentBox:SetPoint("BOTTOMRIGHT", -10, 24)
    ApplySectionBackdrop(panel.reagentBox)

    panel.reagentScroll = CreateFrame("ScrollFrame", "FCHReagentScrollFrame", panel.reagentBox, "UIPanelScrollFrameTemplate")
    panel.reagentScroll:SetPoint("TOPLEFT", 4, -4)
    panel.reagentScroll:SetPoint("BOTTOMRIGHT", -24, 4)

    panel.reagentContent = CreateFrame("Frame", nil, panel.reagentScroll)
    panel.reagentContent:SetSize(220, 1)
    panel.reagentScroll:SetScrollChild(panel.reagentContent)

    panel.reagentEmpty = panel.reagentBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.reagentEmpty:SetPoint("CENTER", 0, 0)
    panel.reagentEmpty:SetJustifyH("CENTER")
    panel.reagentEmpty:SetText("Check recipes in your crafting\nwindow to see total mats needed.")

    panel:SetScript("OnShow", function()
        FCH.AnchorPanel()
        FCH.RefreshPanel()
    end)

    -- Lightweight check so clicking any recipe immediately updates the quick-add checkbox
    local elapsedAcc = 0
    local lastSelKey = nil
    panel:SetScript("OnUpdate", function(_, elapsed)
        elapsedAcc = elapsedAcc + elapsed
        if elapsedAcc < 0.25 then return end
        elapsedAcc = 0
        local activeFrame = FCH.GetActiveCraftingFrame and FCH.GetActiveCraftingFrame()
        if activeFrame then
            local sel = FCH.ReadSelectedRecipe and FCH.ReadSelectedRecipe()
            local selKey = sel and sel.key or nil
            if selKey ~= lastSelKey then
                lastSelKey = selKey
                FCH.RefreshPanel()
                FCH.UpdateProfessionsCheckboxes()
                FCH.UpdateTradeSkillCheckboxes()
            end
        end
    end)
end

-- Create or return a checkbox overlaid on a crafting row button
local function GetOrCreateRowCheckbox(pool, i, parentBtn, system)
    if pool[i] then
        return pool[i]
    end

    local cb = CreateFrame("CheckButton", nil, parentBtn, "UICheckButtonTemplate")
    cb:SetSize(18, 18)
    cb:SetPoint("RIGHT", parentBtn, "RIGHT", -2, 0)
    cb:SetFrameLevel(parentBtn:GetFrameLevel() + 5)

    cb:SetScript("OnClick", function(self)
        local index = self.recipeIndex
        if not index then return end
        local recipe
        if system == "tradeskill" then
            recipe = FCH.ReadTradeSkillRecipe(index)
        else
            recipe = FCH.ReadCraftRecipe(index)
        end
        if not recipe then return end
        local checked = self:GetChecked() and true or false
        FCH.SetRecipeQueued(recipe, checked)
        if checked and panel and not panel:IsShown() then
            userClosedPanel = false
            panel:Show()
        end
    end)

    cb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self:GetChecked() then
            GameTooltip:SetText("In Shopping List", 0.3, 1, 0.4)
            GameTooltip:AddLine("Click to remove from Crafting Helper queue.", 0.9, 0.9, 0.9, true)
        else
            GameTooltip:SetText("Add to Shopping List", 1, 0.82, 0)
            GameTooltip:AddLine("Click to include this recipe's reagents\nin your Crafting Helper totals.", 0.9, 0.9, 0.9, true)
        end
        GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    pool[i] = cb
    return cb
end

-- Resolve the TradeSkill skillIndex for a ScrollBox row button
local function ResolveScrollBoxSkillIndex(rowBtn, nameToIndex)
    if rowBtn.GetElementData then
        local data = rowBtn:GetElementData()
        if type(data) == "table" then
            if type(data.skillIndex) == "number" then return data.skillIndex end
            if type(data.index) == "number" then return data.index end
            if type(data.id) == "number" then return data.id end
            if type(data.data) == "table" and type(data.data.skillIndex) == "number" then
                return data.data.skillIndex
            end
        elseif type(data) == "number" then
            return data
        end
    end

    if rowBtn.GetID then
        local id = rowBtn:GetID()
        if id and id > 0 then
            return id
        end
    end

    -- Fallback: match displayed row text to skill index
    local label
    if rowBtn.Text and rowBtn.Text.GetText then
        label = rowBtn.Text:GetText()
    elseif rowBtn.GetText then
        label = rowBtn:GetText()
    end
    if label and label ~= "" then
        -- Strip WoW color codes and trailing "[N]" count if present
        local cleaned = label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s*%[%d+%]%s*$", ""):match("^%s*(.-)%s*$")
        if cleaned and nameToIndex[cleaned] then
            return nameToIndex[cleaned]
        end
    end

    return nil
end

-- Attach or update a checkbox directly on a ScrollBox row button
local function UpdateScrollBoxRowCheckbox(rowBtn, skillIndex, profession)
    local cb = rowBtn.fchCheck
    if not cb then
        cb = CreateFrame("CheckButton", nil, rowBtn, "UICheckButtonTemplate")
        cb:SetSize(16, 16)
        cb:SetPoint("LEFT", rowBtn, "LEFT", 4, 0)
        cb:SetFrameLevel(rowBtn:GetFrameLevel() + 10)
        cb:SetScript("OnClick", function(self)
            local index = self.recipeIndex
            if not index then return end
            local recipe = FCH.ReadTradeSkillRecipe(index)
            if not recipe then return end
            local checked = self:GetChecked() and true or false
            FCH.SetRecipeQueued(recipe, checked)
            if checked and panel and not panel:IsShown() then
                userClosedPanel = false
                panel:Show()
            end
        end)
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self:GetChecked() then
                GameTooltip:SetText("In Shopping List", 0.3, 1, 0.4)
                GameTooltip:AddLine("Click to remove from Crafting Helper queue.", 0.9, 0.9, 0.9, true)
            else
                GameTooltip:SetText("Add to Shopping List", 1, 0.82, 0)
                GameTooltip:AddLine("Click to include this recipe's reagents\nin your Crafting Helper totals.", 0.9, 0.9, 0.9, true)
            end
            GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        rowBtn.fchCheck = cb
    end

    if skillIndex then
        local skillName, skillType = GetTradeSkillInfo(skillIndex)
        if skillName and skillType ~= "header" and skillType ~= "subheader" then
            local itemID = GetTradeSkillItemLink and FCH.GetItemIDFromLink(GetTradeSkillItemLink(skillIndex)) or nil
            local key = FCH.MakeRecipeKey("tradeskill", profession, skillName, itemID)
            cb.recipeIndex = skillIndex
            cb:SetChecked(FCH.IsRecipeQueued(key))
            cb:Show()
            return
        end
    end
    cb:Hide()
end

-- Refresh checkboxes next to TradeSkillFrame recipe rows (supports both ScrollBox and legacy rows)
function FCH.UpdateTradeSkillCheckboxes()
    if not TradeSkillFrame or not TradeSkillFrame:IsShown() then return end

    local numSkills = GetNumTradeSkills and GetNumTradeSkills() or 0
    local profession = (GetTradeSkillLine and GetTradeSkillLine()) or "Crafting"

    -- Modern ScrollBox (WoW Forever)
    if TradeSkillFrame.ScrollBox and TradeSkillFrame.ScrollBox.ForEachFrame then
        local nameToIndex = {}
        for idx = 1, numSkills do
            local sName, sType = GetTradeSkillInfo(idx)
            if sName and sType ~= "header" and sType ~= "subheader" and not nameToIndex[sName] then
                nameToIndex[sName] = idx
            end
        end
        TradeSkillFrame.ScrollBox:ForEachFrame(function(rowBtn)
            if rowBtn and rowBtn:IsShown() then
                local skillIndex = ResolveScrollBoxSkillIndex(rowBtn, nameToIndex)
                UpdateScrollBoxRowCheckbox(rowBtn, skillIndex, profession)
            end
        end)
        return
    end

    -- Legacy Classic TradeSkillSkill1..N rows
    local numDisplayed = TRADE_SKILLS_DISPLAYED or 8
    local offset = FauxScrollFrame_GetOffset and FauxScrollFrame_GetOffset(TradeSkillListScrollFrame) or 0

    for i = 1, numDisplayed do
        local rowBtn = _G["TradeSkillSkill" .. i]
        if rowBtn and rowBtn:IsShown() then
            local skillIndex = i + offset
            if skillIndex <= numSkills then
                local skillName, skillType = GetTradeSkillInfo(skillIndex)
                local cb = GetOrCreateRowCheckbox(tradeSkillCheckboxes, i, rowBtn, "tradeskill")
                if skillName and skillType ~= "header" and skillType ~= "subheader" then
                    local itemID = GetTradeSkillItemLink and FCH.GetItemIDFromLink(GetTradeSkillItemLink(skillIndex)) or nil
                    local key = FCH.MakeRecipeKey("tradeskill", profession, skillName, itemID)
                    cb.recipeIndex = skillIndex
                    cb:SetChecked(FCH.IsRecipeQueued(key))
                    cb:Show()
                else
                    cb:Hide()
                end
            elseif tradeSkillCheckboxes[i] then
                tradeSkillCheckboxes[i]:Hide()
            end
        elseif tradeSkillCheckboxes[i] then
            tradeSkillCheckboxes[i]:Hide()
        end
    end
end

-- Refresh checkboxes next to CraftFrame recipe rows (Enchanting, etc.)
function FCH.UpdateCraftCheckboxes()
    if not CraftFrame or not CraftFrame:IsShown() then return end

    local numDisplayed = CRAFTS_DISPLAYED or 8
    local offset = FauxScrollFrame_GetOffset and FauxScrollFrame_GetOffset(CraftListScrollFrame) or 0
    local numCrafts = GetNumCrafts and GetNumCrafts() or 0
    local profession = GetCraftDisplaySkillLine and GetCraftDisplaySkillLine() or "Enchanting"

    for i = 1, numDisplayed do
        local rowBtn = _G["Craft" .. i]
        if rowBtn and rowBtn:IsShown() then
            local craftIndex = i + offset
            if craftIndex <= numCrafts then
                local craftName, _, craftType = GetCraftInfo(craftIndex)
                local cb = GetOrCreateRowCheckbox(craftCheckboxes, i, rowBtn, "craft")
                if craftName and craftType ~= "header" then
                    local itemID = FCH.GetItemIDFromLink(GetCraftItemLink(craftIndex))
                    local key = FCH.MakeRecipeKey("craft", profession, craftName, itemID)
                    cb.recipeIndex = craftIndex
                    cb:SetChecked(FCH.IsRecipeQueued(key))
                    cb:Show()
                else
                    cb:Hide()
                end
            elseif craftCheckboxes[i] then
                craftCheckboxes[i]:Hide()
            end
        elseif craftCheckboxes[i] then
            craftCheckboxes[i]:Hide()
        end
    end
end

-- Add a prominent "Crafting Helper" toggle button on the top-right title bar of the crafting window
-- (matching the Auction House button so it's always visible above NineSlice / TitleContainer artwork).
local function EnsureToggleButton(frame, existingBtn)
    if existingBtn then
        existingBtn:Show()
        return existingBtn
    end
    local host = frame.TitleContainer or frame
    local btn = CreateFrame("Button", nil, host, "UIPanelButtonTemplate")
    btn:SetSize(106, 20)
    if frame.CloseButton then
        btn:SetPoint("RIGHT", frame.CloseButton, "LEFT", -4, 0)
        btn:SetFrameLevel((frame.CloseButton:GetFrameLevel() or 500) + 5)
    else
        btn:SetPoint("TOPRIGHT", host, "TOPRIGHT", -28, -2)
        btn:SetFrameLevel((frame:GetFrameLevel() or 100) + 40)
    end
    btn:SetText("Crafting Helper")
    btn:SetScript("OnClick", function()
        FCH.TogglePanel()
    end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Forever Crafting Helper", 1, 0.82, 0)
        GameTooltip:AddLine("Show or hide your crafting shopping list panel.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    btn:Show()
    return btn
end

function FCH.TogglePanel()
    if not panel then return end
    if panel:IsShown() then
        userClosedPanel = true
        panel:Hide()
    else
        userClosedPanel = false
        panel:Show()
    end
end

-- Extract recipeID from a ProfessionsFrame.CraftingPage.RecipeList ScrollBox row button
local function ExtractProfessionsRowRecipeID(rowBtn)
    if not rowBtn or not rowBtn.GetElementData then return nil end
    local elementData = rowBtn:GetElementData()
    if type(elementData) ~= "table" then return nil end
    local data = elementData.data or elementData
    if type(data) ~= "table" then return nil end
    local recipeInfo = data.recipeInfo
    if type(recipeInfo) == "table" and recipeInfo.recipeID then
        return recipeInfo.recipeID
    end
    if type(data.recipeID) == "number" then
        return data.recipeID
    end
    return nil
end

-- Attach or update checkboxes on ProfessionsFrame.CraftingPage.RecipeList.ScrollBox rows
function FCH.UpdateProfessionsCheckboxes()
    if not ProfessionsFrame or not ProfessionsFrame:IsShown() then return end
    local recipeList = (ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.RecipeList) or ProfessionsFrame.RecipeList
    local scrollBox = recipeList and recipeList.ScrollBox
    if not scrollBox or not scrollBox.ForEachFrame then return end

    scrollBox:ForEachFrame(function(rowBtn)
        if not rowBtn or not rowBtn:IsShown() then return end
        local recipeID = ExtractProfessionsRowRecipeID(rowBtn)
        local cb = rowBtn.fchCheck
        if not cb then
            cb = CreateFrame("CheckButton", nil, rowBtn, "UICheckButtonTemplate")
            cb:SetSize(16, 16)
            cb:SetPoint("LEFT", rowBtn, "LEFT", 4, 0)
            cb:SetFrameLevel(rowBtn:GetFrameLevel() + 10)
            cb:SetScript("OnClick", function(self)
                local rid = self.recipeID
                if not rid then return end
                local recipe = FCH.ReadCTradeSkillRecipe(rid)
                if not recipe then return end
                local checked = self:GetChecked() and true or false
                FCH.SetRecipeQueued(recipe, checked)
                if checked and panel and not panel:IsShown() then
                    userClosedPanel = false
                    panel:Show()
                end
            end)
            cb:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if self:GetChecked() then
                    GameTooltip:SetText("In Shopping List", 0.3, 1, 0.4)
                    GameTooltip:AddLine("Click to remove from Crafting Helper queue.", 0.9, 0.9, 0.9, true)
                else
                    GameTooltip:SetText("Add to Shopping List", 1, 0.82, 0)
                    GameTooltip:AddLine("Click to include this recipe's reagents\nin your Crafting Helper totals.", 0.9, 0.9, 0.9, true)
                end
                GameTooltip:Show()
            end)
            cb:SetScript("OnLeave", function()
                GameTooltip:Hide()
            end)
            rowBtn.fchCheck = cb
        end

        if recipeID then
            local recipe = FCH.ReadCTradeSkillRecipe(recipeID)
            if recipe then
                cb.recipeID = recipeID
                cb:SetChecked(FCH.IsRecipeQueued(recipe.key))
                cb:Show()
            else
                cb:Hide()
            end
        else
            cb:Hide()
        end
    end)
end

local professionsToggleBtn
local professionsScrollBoxHooked = false

function FCH.HookProfessionsFrame()
    if not ProfessionsFrame then return end
    professionsToggleBtn = EnsureToggleButton(ProfessionsFrame, professionsToggleBtn)
    local recipeList = (ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.RecipeList) or ProfessionsFrame.RecipeList
    if recipeList and recipeList.ScrollBox and recipeList.ScrollBox.Update and not professionsScrollBoxHooked then
        hooksecurefunc(recipeList.ScrollBox, "Update", FCH.UpdateProfessionsCheckboxes)
        professionsScrollBoxHooked = true
    end
    local schematicForm = ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
    if schematicForm and schematicForm.Init and not schematicForm.fchInitHooked then
        hooksecurefunc(schematicForm, "Init", function()
            FCH.UpdateProfessionsCheckboxes()
            FCH.RefreshPanel()
        end)
        schematicForm.fchInitHooked = true
    end
    if not ProfessionsFrame.fchShowHooked then
        ProfessionsFrame:HookScript("OnShow", function()
            FCH.activeSystem = "professions"
            FCH.OnCraftingWindowShow("professions")
        end)
        ProfessionsFrame:HookScript("OnHide", function()
            if FCH.activeSystem == "professions" then
                FCH.activeSystem = nil
            end
            FCH.OnCraftingWindowClose("professions")
        end)
        ProfessionsFrame.fchShowHooked = true
    end
end

function FCH.HookCraftingFrames()
    if ProfessionsFrame then
        FCH.HookProfessionsFrame()
    end
    if TradeSkillFrame then
        FCH.HookTradeSkillFrame()
    end
end

function FCH.HookTradeSkillFrame()
    if not TradeSkillFrame then return end
    tradeSkillToggleBtn = EnsureToggleButton(TradeSkillFrame, tradeSkillToggleBtn)
    if not tradeSkillHooked and TradeSkillFrame_Update then
        hooksecurefunc("TradeSkillFrame_Update", FCH.UpdateTradeSkillCheckboxes)
        tradeSkillHooked = true
    end
    if not tradeSkillSelectionHooked and TradeSkillFrame_SetSelection then
        hooksecurefunc("TradeSkillFrame_SetSelection", function()
            FCH.UpdateTradeSkillCheckboxes()
            FCH.RefreshPanel()
        end)
        tradeSkillSelectionHooked = true
    end
    if not tradeSkillScrollBoxHooked and TradeSkillFrame.ScrollBox and TradeSkillFrame.ScrollBox.Update then
        hooksecurefunc(TradeSkillFrame.ScrollBox, "Update", FCH.UpdateTradeSkillCheckboxes)
        tradeSkillScrollBoxHooked = true
    end
    if not TradeSkillFrame.fchShowHooked then
        TradeSkillFrame:HookScript("OnShow", function()
            FCH.activeSystem = "tradeskill"
            FCH.OnCraftingWindowShow("tradeskill")
        end)
        TradeSkillFrame:HookScript("OnHide", function()
            if FCH.activeSystem == "tradeskill" then
                FCH.activeSystem = nil
            end
            FCH.OnCraftingWindowClose("tradeskill")
        end)
        TradeSkillFrame.fchShowHooked = true
    end
end

function FCH.OnCraftingWindowShow(system)
    if system == "professions" or ProfessionsFrame then
        FCH.HookProfessionsFrame()
        FCH.UpdateProfessionsCheckboxes()
    end
    if system == "tradeskill" and TradeSkillFrame then
        FCH.HookTradeSkillFrame()
        FCH.UpdateTradeSkillCheckboxes()
    elseif system == "craft" and CraftFrame then
        craftToggleBtn = EnsureToggleButton(CraftFrame, craftToggleBtn)
        if not craftHooked and CraftFrame_Update then
            hooksecurefunc("CraftFrame_Update", FCH.UpdateCraftCheckboxes)
            craftHooked = true
        end
        FCH.UpdateCraftCheckboxes()
    end

    if FCH.db.autoShow and not userClosedPanel and panel then
        panel:Show()
    elseif panel and panel:IsShown() then
        FCH.AnchorPanel()
        FCH.RefreshPanel()
    end
end

function FCH.OnCraftingWindowUpdate(system)
    if ProfessionsFrame and ProfessionsFrame:IsShown() then
        FCH.UpdateProfessionsCheckboxes()
    end
    if system == "tradeskill" then
        FCH.UpdateTradeSkillCheckboxes()
    elseif system == "craft" then
        FCH.UpdateCraftCheckboxes()
    end
    FCH.RefreshPanel()
end

function FCH.OnCraftingWindowClose(system)
    if panel and panel:IsShown() then
        -- Keep the panel open if the Auction House is open with queued recipes
        if not (AuctionHouseFrame and AuctionHouseFrame:IsShown() and #FCH.GetQueuedList() > 0) then
            panel:Hide()
        end
    end
    -- Reset so next time a crafting window opens, the helper pops up again automatically
    userClosedPanel = false
end

local ahToggleBtn

local function PositionAHToggleButton()
    if not ahToggleBtn or not AuctionHouseFrame then return end
    local ah = AuctionHouseFrame
    ahToggleBtn:ClearAllPoints()
    local fwcBtn = _G.FWC_AuctionToggleBtn
    if fwcBtn and fwcBtn:IsShown() then
        ahToggleBtn:SetPoint("RIGHT", fwcBtn, "LEFT", -4, 0)
        ahToggleBtn:SetFrameLevel((fwcBtn:GetFrameLevel() or 500) + 1)
    elseif ah.CloseButton then
        ahToggleBtn:SetPoint("RIGHT", ah.CloseButton, "LEFT", -4, 0)
        ahToggleBtn:SetFrameLevel((ah.CloseButton:GetFrameLevel() or 500) + 5)
    else
        ahToggleBtn:SetPoint("TOPRIGHT", ah.TitleContainer or ah, "TOPRIGHT", -28, -2)
        ahToggleBtn:SetFrameLevel(520)
    end
end

local function EnsureAHToggleButton()
    if not AuctionHouseFrame then return nil end
    if ahToggleBtn then
        PositionAHToggleButton()
        ahToggleBtn:Show()
        return ahToggleBtn
    end
    local ah = AuctionHouseFrame
    local parent = ah.TitleContainer or ah
    local btn = CreateFrame("Button", "FCH_AuctionToggleBtn", parent, "UIPanelButtonTemplate")
    btn:SetSize(106, 20)
    btn:SetText("Crafting Helper")
    btn:SetScript("OnClick", function()
        FCH.TogglePanel()
    end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Forever Crafting Helper", 1, 0.82, 0)
        GameTooltip:AddLine("Show or hide your crafting shopping list panel.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    ahToggleBtn = btn
    PositionAHToggleButton()
    btn:Show()
    return btn
end

function FCH.OnAuctionHouseShow()
    EnsureAHToggleButton()
    -- Re-check anchor on the next frame in case Writs & Crates creates its button right after us
    if C_Timer and C_Timer.After then
        C_Timer.After(0, PositionAHToggleButton)
    end
    if panel and #FCH.GetQueuedList() > 0 then
        panel:Show()
        FCH.RefreshPanel()
    end
end

function FCH.OnAuctionHouseClose()
    FCH.RefreshPanel()
end

function FCH.InitUI()
    CreatePanel()
    FCH.HookCraftingFrames()
    if AuctionHouseFrame then
        EnsureAHToggleButton()
    end
    FCH.RegisterCallback(function()
        FCH.UpdateProfessionsCheckboxes()
        FCH.UpdateTradeSkillCheckboxes()
        FCH.UpdateCraftCheckboxes()
        FCH.RefreshPanel()
    end)
end
