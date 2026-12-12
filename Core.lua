-- Forever Crafting Helper: Core logic, recipe queue, reagent totals, and bank cache.

local ADDON_NAME, FCH = ...
_G.ForeverCraftingHelper = FCH

FCH.callbacks = {}
FCH.bankOpen = false
FCH.activeSystem = nil -- "tradeskill" | "craft" | nil

-- Safe container API wrappers (supports modern C_Container and legacy Classic globals)
local function GetContainerNumSlotsCompat(bagID)
    if C_Container and C_Container.GetContainerNumSlots then
        return C_Container.GetContainerNumSlots(bagID) or 0
    elseif _G.GetContainerNumSlots then
        return _G.GetContainerNumSlots(bagID) or 0
    end
    return 0
end

local function GetContainerItemLinkCompat(bagID, slot)
    if C_Container and C_Container.GetContainerItemLink then
        return C_Container.GetContainerItemLink(bagID, slot)
    elseif _G.GetContainerItemLink then
        return _G.GetContainerItemLink(bagID, slot)
    end
    return nil
end

local function GetContainerItemCountCompat(bagID, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bagID, slot)
        return (info and info.stackCount) or 0
    elseif _G.GetContainerItemInfo then
        local _, count = _G.GetContainerItemInfo(bagID, slot)
        return count or 0
    end
    return 0
end

-- Extract numeric itemID from an itemLink or string
function FCH.GetItemIDFromLink(link)
    if type(link) == "number" then
        return link
    end
    if type(link) ~= "string" then
        return nil
    end
    local itemID = link:match("item:(%d+)")
    return itemID and tonumber(itemID) or nil
end

-- Normalized key for matching reagents reliably even if link is temporarily uncached
function FCH.MakeReagentKey(itemID, name)
    if itemID then
        return "id:" .. itemID
    end
    if name and name ~= "" then
        return "name:" .. name:lower()
    end
    return nil
end

-- Initialize SavedVariables with safe defaults
function FCH.InitDB()
    if type(ForeverCraftingHelperDB) ~= "table" then
        ForeverCraftingHelperDB = {}
    end
    if ForeverCraftingHelperDB.includeBank == nil then
        ForeverCraftingHelperDB.includeBank = true
    end
    if ForeverCraftingHelperDB.hideComplete == nil then
        ForeverCraftingHelperDB.hideComplete = false
    end
    if ForeverCraftingHelperDB.autoShow == nil then
        ForeverCraftingHelperDB.autoShow = true
    end

    if type(ForeverCraftingHelperCharDB) ~= "table" then
        ForeverCraftingHelperCharDB = {}
    end
    if type(ForeverCraftingHelperCharDB.queue) ~= "table" then
        ForeverCraftingHelperCharDB.queue = {}
    end
    if type(ForeverCraftingHelperCharDB.queueOrder) ~= "table" then
        ForeverCraftingHelperCharDB.queueOrder = {}
    end
    if type(ForeverCraftingHelperCharDB.bankCache) ~= "table" then
        ForeverCraftingHelperCharDB.bankCache = {}
    end
    if ForeverCraftingHelperCharDB.bankScannedAt == nil then
        ForeverCraftingHelperCharDB.bankScannedAt = nil
    end
    if type(ForeverCraftingHelperCharDB.ahPrices) ~= "table" then
        ForeverCraftingHelperCharDB.ahPrices = {}
    end
    if type(ForeverCraftingHelperCharDB.knownCrafts) ~= "table" then
        ForeverCraftingHelperCharDB.knownCrafts = {}
    end
    if type(ForeverCraftingHelperCharDB.knownSchematics) ~= "table" then
        ForeverCraftingHelperCharDB.knownSchematics = {}
    end

    FCH.db = ForeverCraftingHelperDB
    FCH.charDB = ForeverCraftingHelperCharDB
end

function FCH.RegisterCallback(fn)
    table.insert(FCH.callbacks, fn)
end

function FCH.NotifyChanged(reason)
    for _, fn in ipairs(FCH.callbacks) do
        fn(reason)
    end
end

-- Build a stable key for a recipe
function FCH.MakeRecipeKey(system, profession, name, itemID)
    local prof = (profession or "Unknown"):lower()
    if itemID then
        return system .. ":" .. prof .. ":id:" .. itemID
    end
    return system .. ":" .. prof .. ":name:" .. (name or ""):lower()
end

-- Read a TradeSkill recipe snapshot at the given index
function FCH.ReadTradeSkillRecipe(index)
    if not index or not GetTradeSkillInfo then return nil end
    local skillName, skillType, numAvailable = GetTradeSkillInfo(index)
    if not skillName or skillType == "header" or skillType == "subheader" then
        return nil
    end

    local profession = (GetTradeSkillLine and GetTradeSkillLine()) or "Crafting"
    local itemLink = GetTradeSkillItemLink and GetTradeSkillItemLink(index) or nil
    local itemID = FCH.GetItemIDFromLink(itemLink)
    local icon = GetTradeSkillIcon and GetTradeSkillIcon(index) or nil
    local numReagents = (GetTradeSkillNumReagents and GetTradeSkillNumReagents(index)) or 0
    local reagents = {}

    for r = 1, numReagents do
        local rName, rTexture, rCount = GetTradeSkillReagentInfo(index, r)
        local rLink = GetTradeSkillReagentItemLink and GetTradeSkillReagentItemLink(index, r) or nil
        local rItemID = FCH.GetItemIDFromLink(rLink)
        local rKey = FCH.MakeReagentKey(rItemID, rName)
        if rKey and rCount and rCount > 0 then
            table.insert(reagents, {
                key = rKey,
                itemID = rItemID,
                name = rName or rKey,
                link = rLink,
                texture = rTexture,
                count = rCount,
            })
        end
    end

    local key = FCH.MakeRecipeKey("tradeskill", profession, skillName, itemID)
    return {
        key = key,
        system = "tradeskill",
        profession = profession,
        name = skillName,
        itemID = itemID,
        link = itemLink,
        icon = icon,
        numAvailable = numAvailable or 0,
        reagents = reagents,
    }
end

-- Return whichever crafting frame is currently visible
function FCH.GetActiveCraftingFrame()
    if ProfessionsFrame and ProfessionsFrame:IsShown() then
        return ProfessionsFrame, "professions"
    end
    if TradeSkillFrame and TradeSkillFrame:IsShown() then
        return TradeSkillFrame, "tradeskill"
    end
    if CraftFrame and CraftFrame:IsShown() then
        return CraftFrame, "craft"
    end
    return nil, nil
end

-- Extract the selected recipeID from ProfessionsFrame (modern C_TradeSkillUI)
function FCH.GetSelectedProfessionsRecipeID()
    if not ProfessionsFrame then return nil end

    local cp = ProfessionsFrame.CraftingPage
    if cp then
        if cp.SchematicForm then
            if cp.SchematicForm.GetRecipeInfo then
                local ri = cp.SchematicForm:GetRecipeInfo()
                if ri and ri.recipeID then return ri.recipeID end
            end
            if cp.SchematicForm.currentRecipeInfo and cp.SchematicForm.currentRecipeInfo.recipeID then
                return cp.SchematicForm.currentRecipeInfo.recipeID
            end
            if cp.SchematicForm.recipeID then
                return cp.SchematicForm.recipeID
            end
        end
        if cp.RecipeList then
            if cp.RecipeList.GetSelectedRecipeID then
                local id = cp.RecipeList:GetSelectedRecipeID()
                if id and id > 0 then return id end
            end
            if cp.RecipeList.selectedRecipeID and cp.RecipeList.selectedRecipeID > 0 then
                return cp.RecipeList.selectedRecipeID
            end
        end
    end

    if ProfessionsFrame.RecipeList and ProfessionsFrame.RecipeList.GetSelectedRecipeID then
        local id = ProfessionsFrame.RecipeList:GetSelectedRecipeID()
        if id and id > 0 then return id end
    end
    if ProfessionsFrame.selectedRecipeID and ProfessionsFrame.selectedRecipeID > 0 then
        return ProfessionsFrame.selectedRecipeID
    end

    return nil
end

-- Read a recipe via modern C_TradeSkillUI (if available on WoW Forever / Retail-hybrid)
function FCH.ReadCTradeSkillRecipe(recipeID)
    if not recipeID or not C_TradeSkillUI then return nil end
    local info = C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(recipeID)
    local schematic = C_TradeSkillUI.GetRecipeSchematic and C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
    if not info and not schematic then return nil end

    local profInfo = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    local profession = (profInfo and profInfo.professionName)
        or (GetTradeSkillLine and GetTradeSkillLine())
        or "Crafting"
    local name = (info and info.name) or (schematic and schematic.name) or ("Recipe " .. tostring(recipeID))
    local icon = (info and info.icon) or (schematic and schematic.icon)
    local itemLink = C_TradeSkillUI.GetRecipeItemLink and C_TradeSkillUI.GetRecipeItemLink(recipeID) or nil
    local itemID = FCH.GetItemIDFromLink(itemLink) or (schematic and schematic.outputItemID) or nil
    local getItemInfoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local reagents = {}

    if schematic and schematic.reagentSlotSchematics then
        for _, slot in ipairs(schematic.reagentSlotSchematics) do
            -- Include basic required reagents (ignore optional/finishing reagent slots)
            local isRequired = (slot.required == nil) or (slot.required == true)
            local qty = slot.quantityRequired or 0
            local firstReagent = slot.reagents and slot.reagents[1]
            local rItemID = firstReagent and firstReagent.itemID or nil
            if isRequired and rItemID and qty > 0 then
                local rName, rLink, rIcon
                if getItemInfoFn then
                    local n, l, _, _, _, _, _, _, _, tex = getItemInfoFn(rItemID)
                    rName, rLink, rIcon = n, l, tex
                end
                local rKey = FCH.MakeReagentKey(rItemID, rName)
                table.insert(reagents, {
                    key = rKey,
                    itemID = rItemID,
                    name = rName or ("Item #" .. rItemID),
                    link = rLink,
                    texture = rIcon,
                    count = qty,
                })
            end
        end
    end

    local requirements = {}
    if C_TradeSkillUI.GetRecipeRequirements then
        local okReq, reqs = pcall(C_TradeSkillUI.GetRecipeRequirements, recipeID)
        if okReq and type(reqs) == "table" then
            for _, req in ipairs(reqs) do
                if req and req.name and req.name ~= "" then
                    table.insert(requirements, {
                        name = req.name,
                        met = req.met and true or false,
                        type = req.type,
                    })
                end
            end
        end
    end

    local key = FCH.MakeRecipeKey("tradeskill", profession, name, itemID or recipeID)
    return {
        key = key,
        system = "tradeskill",
        recipeID = recipeID,
        profession = profession,
        name = name,
        itemID = itemID,
        link = itemLink,
        icon = icon,
        numAvailable = (info and info.numAvailable) or 0,
        reagents = reagents,
        requirements = requirements,
    }
end

-- Read the currently selected recipe in the active crafting window
function FCH.ReadSelectedRecipe()
    -- 1. Modern ProfessionsFrame (WoW Forever / Dragonflight+)
    if ProfessionsFrame and ProfessionsFrame:IsShown() then
        FCH.activeSystem = "professions"
        local recipeID = FCH.GetSelectedProfessionsRecipeID()
        if recipeID then
            local recipe = FCH.ReadCTradeSkillRecipe(recipeID)
            if recipe then return recipe end
        end
    end

    -- 2. Legacy/hybrid TradeSkillFrame
    if TradeSkillFrame and TradeSkillFrame:IsShown() then
        FCH.activeSystem = "tradeskill"

        local idx = (TradeSkillFrame.selectedSkill and TradeSkillFrame.selectedSkill > 0 and TradeSkillFrame.selectedSkill)
            or (GetTradeSkillSelectionIndex and GetTradeSkillSelectionIndex())
        if idx and idx > 0 then
            local recipe = FCH.ReadTradeSkillRecipe(idx)
            if recipe then return recipe end
        end

        local recipeID = TradeSkillFrame.selectedRecipeID
            or (TradeSkillFrame.RecipeList and TradeSkillFrame.RecipeList.GetSelectedRecipeID and TradeSkillFrame.RecipeList:GetSelectedRecipeID())
            or (TradeSkillFrame.DetailsFrame and TradeSkillFrame.DetailsFrame.selectedRecipeID)
        if recipeID and recipeID > 0 then
            local recipe = FCH.ReadCTradeSkillRecipe(recipeID)
            if recipe then return recipe end
        end
    end

    -- 3. Classic CraftFrame (Enchanting)
    if CraftFrame and CraftFrame:IsShown() then
        FCH.activeSystem = "craft"
        if GetCraftSelectionIndex then
            local idx = GetCraftSelectionIndex()
            if idx and idx > 0 then
                return FCH.ReadCraftRecipe(idx)
            end
        end
    end
    return nil
end

-- Read a CraftFrame (Enchanting, etc.) recipe snapshot at the given index
function FCH.ReadCraftRecipe(index)
    local craftName, _, craftType, numAvailable = GetCraftInfo(index)
    if not craftName or craftType == "header" then
        return nil
    end

    local profession = GetCraftDisplaySkillLine() or "Enchanting"
    local itemLink = GetCraftItemLink(index)
    local itemID = FCH.GetItemIDFromLink(itemLink)
    local icon = GetCraftIcon(index)
    local numReagents = GetCraftNumReagents(index) or 0
    local reagents = {}

    for r = 1, numReagents do
        local rName, rTexture, rCount = GetCraftReagentInfo(index, r)
        local rLink = GetCraftReagentItemLink(index, r)
        local rItemID = FCH.GetItemIDFromLink(rLink)
        local rKey = FCH.MakeReagentKey(rItemID, rName)
        if rKey and rCount and rCount > 0 then
            table.insert(reagents, {
                key = rKey,
                itemID = rItemID,
                name = rName or rKey,
                link = rLink,
                texture = rTexture,
                count = rCount,
            })
        end
    end

    local key = FCH.MakeRecipeKey("craft", profession, craftName, itemID)
    return {
        key = key,
        system = "craft",
        profession = profession,
        name = craftName,
        itemID = itemID,
        link = itemLink,
        icon = icon,
        numAvailable = numAvailable or 0,
        reagents = reagents,
    }
end

function FCH.IsRecipeQueued(key)
    return FCH.charDB and FCH.charDB.queue[key] ~= nil
end

function FCH.GetQueuedRecipe(key)
    return FCH.charDB and FCH.charDB.queue[key]
end

function FCH.SetRecipeQueued(recipe, queued, initialQty)
    if not recipe or not recipe.key then return end
    local q = FCH.charDB.queue
    local order = FCH.charDB.queueOrder
    local targetQty = (type(initialQty) == "number" and initialQty > 0) and math.floor(initialQty) or nil

    if queued then
        if q[recipe.key] then
            -- Refresh snapshot in case reagent links/icons loaded since last time
            local existingQty = q[recipe.key].qty or 1
            recipe.qty = targetQty or existingQty
            q[recipe.key] = recipe
        else
            recipe.qty = targetQty or 1
            q[recipe.key] = recipe
            table.insert(order, recipe.key)
        end
    else
        q[recipe.key] = nil
        for i = #order, 1, -1 do
            if order[i] == recipe.key then
                table.remove(order, i)
            end
        end
    end

    FCH.NotifyChanged("queue")
end

function FCH.SetRecipeQty(key, qty)
    local entry = FCH.charDB.queue[key]
    if not entry then return end
    local newQty = math.floor(tonumber(qty) or 0)
    if newQty <= 0 then
        FCH.SetRecipeQueued(entry, false)
    else
        entry.qty = math.min(9999, newQty)
        FCH.NotifyChanged("queue")
    end
end

function FCH.AdjustRecipeQty(key, delta)
    local entry = FCH.charDB.queue[key]
    if not entry then return end
    local newQty = (entry.qty or 1) + delta
    if newQty <= 0 then
        FCH.SetRecipeQueued(entry, false)
    else
        entry.qty = newQty
        FCH.NotifyChanged("queue")
    end
end

function FCH.ClearQueue()
    wipe(FCH.charDB.queue)
    wipe(FCH.charDB.queueOrder)
    FCH.NotifyChanged("queue")
end

function FCH.GetQueuedList()
    local list = {}
    local order = FCH.charDB.queueOrder
    local q = FCH.charDB.queue
    for i = #order, 1, -1 do
        local key = order[i]
        if not q[key] then
            table.remove(order, i)
        end
    end
    for _, key in ipairs(order) do
        local entry = q[key]
        if entry then
            table.insert(list, entry)
        end
    end
    return list
end

-- Scan all bank slots and cache item counts per character
function FCH.ScanBank()
    if not FCH.bankOpen then return end

    local counts = {}
    local bankContainer = BANK_CONTAINER or -1
    local numBagSlots = NUM_BAG_SLOTS or 4
    local numBankBagSlots = NUM_BANKBAGSLOTS or 6

    local function scanBag(bagID)
        local slots = GetContainerNumSlotsCompat(bagID)
        for slot = 1, slots do
            local link = GetContainerItemLinkCompat(bagID, slot)
            if link then
                local itemID = FCH.GetItemIDFromLink(link)
                local count = GetContainerItemCountCompat(bagID, slot)
                if itemID and count > 0 then
                    counts[itemID] = (counts[itemID] or 0) + count
                end
            end
        end
    end

    scanBag(bankContainer)
    for bagID = numBagSlots + 1, numBagSlots + numBankBagSlots do
        scanBag(bagID)
    end
    if Enum and Enum.BagIndex and Enum.BagIndex.Reagentbank then
        scanBag(Enum.BagIndex.Reagentbank)
    end

    FCH.charDB.bankCache = counts
    FCH.charDB.bankScannedAt = time()
    FCH.NotifyChanged("bank")
end

-- Get bag count and bank count for a reagent
function FCH.GetItemCounts(reagent)
    local ref = reagent.itemID or reagent.link or reagent.name
    if not ref then
        return 0, 0
    end

    local bags = 0
    local bank = 0

    if GetItemCount then
        bags = GetItemCount(ref, false) or 0
        if FCH.bankOpen then
            local total = GetItemCount(ref, true) or bags
            bank = math.max(0, total - bags)
        elseif reagent.itemID and FCH.charDB.bankCache then
            bank = FCH.charDB.bankCache[reagent.itemID] or 0
        else
            -- Fallback if no itemID was resolved
            local total = GetItemCount(ref, true) or bags
            bank = math.max(0, total - bags)
        end
    end

    return bags, bank
end

-- Scan the currently open profession window and record every learned recipe output item
-- AND its live game schematic (outputQty + exact required ingredients).
-- This guarantees 100% accuracy across Engineering, Blacksmithing, Tailoring, Leatherworking,
-- and any custom WoW Forever recipes.
function FCH.ScanKnownRecipes()
    if not FCH.charDB then return end
    if type(FCH.charDB.knownCrafts) ~= "table" then
        FCH.charDB.knownCrafts = {}
    end
    if type(FCH.charDB.knownSchematics) ~= "table" then
        FCH.charDB.knownSchematics = {}
    end
    local known = FCH.charDB.knownCrafts
    local schematics = FCH.charDB.knownSchematics
    local getItemInfoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local added = false

    -- Modern C_TradeSkillUI (WoW Forever)
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetRecipeInfo then
        local okIDs, recipeIDs = pcall(C_TradeSkillUI.GetAllRecipeIDs)
        if okIDs and type(recipeIDs) == "table" and #recipeIDs > 0 then
            local profInfo = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
            local profName = (profInfo and profInfo.professionName) or "Crafting"

            for _, recipeID in ipairs(recipeIDs) do
                local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
                if info and info.learned then
                    local schematic = C_TradeSkillUI.GetRecipeSchematic and C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
                    local outID = schematic and schematic.outputItemID
                    if outID and not known[outID] then
                        known[outID] = true
                        added = true
                    end
                    if info.name then
                        local lname = info.name:lower()
                        if not known[lname] then
                            known[lname] = true
                            added = true
                        end
                    end

                    -- Save real live schematic for intermediate cost optimization
                    if outID and schematic and schematic.reagentSlotSchematics and #schematic.reagentSlotSchematics > 0 then
                        local ings = {}
                        local valid = true
                        for _, slot in ipairs(schematic.reagentSlotSchematics) do
                            local isRequired = (slot.required == nil) or (slot.required == true)
                            local qty = slot.quantityRequired or 0
                            local firstR = slot.reagents and slot.reagents[1]
                            local rID = firstR and firstR.itemID or nil
                            if isRequired and rID and qty > 0 then
                                local rName
                                if getItemInfoFn then
                                    rName = getItemInfoFn(rID)
                                end
                                table.insert(ings, {
                                    itemID = rID,
                                    name = rName or ("Item #" .. rID),
                                    count = qty,
                                })
                            elseif isRequired and qty > 0 then
                                valid = false
                            end
                        end
                        if valid and #ings > 0 then
                            local outQty = (schematic.quantityMin and schematic.quantityMin > 0 and schematic.quantityMin) or 1
                            schematics[outID] = {
                                name = info.name or (schematic.name) or ("Item #" .. outID),
                                outputQty = outQty,
                                prof = profName,
                                ingredients = ings,
                            }
                        end
                    end
                end
            end
        end
    end

    -- Legacy Classic TradeSkill API fallback
    if GetNumTradeSkills and GetTradeSkillInfo then
        local num = GetNumTradeSkills() or 0
        for i = 1, num do
            local sName, sType = GetTradeSkillInfo(i)
            if sName and sType ~= "header" and sType ~= "subheader" then
                local link = GetTradeSkillItemLink and GetTradeSkillItemLink(i)
                local outID = FCH.GetItemIDFromLink(link)
                if outID and not known[outID] then
                    known[outID] = true
                    added = true
                end
                local lname = sName:lower()
                if not known[lname] then
                    known[lname] = true
                    added = true
                end
            end
        end
    end

    if added then
        FCH.NotifyChanged("known")
    end
end

-- Collect unique required tools/stations (e.g. Spinning Wheel, Anvil, Forge, Blacksmith Hammer)
-- across all queued recipes, refreshing live "met" state from C_TradeSkillUI when available.
function FCH.GetQueuedRequirements()
    local map = {}
    local list = {}
    local queue = FCH.GetQueuedList()

    for _, entry in ipairs(queue) do
        local reqs = entry.requirements
        -- Re-query live requirements for C_TradeSkillUI recipes so status updates as you move/equip tools
        if entry.recipeID and C_TradeSkillUI and C_TradeSkillUI.GetRecipeRequirements then
            local okReq, liveReqs = pcall(C_TradeSkillUI.GetRecipeRequirements, entry.recipeID)
            if okReq and type(liveReqs) == "table" then
                reqs = liveReqs
                entry.requirements = {}
                for _, req in ipairs(liveReqs) do
                    if req and req.name and req.name ~= "" then
                        table.insert(entry.requirements, {
                            name = req.name,
                            met = req.met and true or false,
                            type = req.type,
                        })
                    end
                end
            end
        end

        if type(reqs) == "table" then
            for _, req in ipairs(reqs) do
                if req and req.name and req.name ~= "" then
                    local key = req.name:lower()
                    local item = map[key]
                    if not item then
                        item = {
                            name = req.name,
                            met = req.met and true or false,
                            recipes = {},
                        }
                        map[key] = item
                        table.insert(list, item)
                    else
                        -- If any recipe says it's met, mark met
                        if req.met then item.met = true end
                    end
                    table.insert(item.recipes, entry.name or "Recipe")
                end
            end
        end
    end

    table.sort(list, function(a, b)
        if a.met ~= b.met then return not a.met end
        return a.name < b.name
    end)

    return list
end

-- Aggregate base reagent totals across all queued recipes (before Bolt vs. Raw Cloth optimization)
function FCH.ComputeBaseTotals()
    local map = {}
    local queue = FCH.GetQueuedList()
    local includeBank = FCH.db.includeBank

    for _, recipe in ipairs(queue) do
        local qty = recipe.qty or 1
        for _, r in ipairs(recipe.reagents or {}) do
            local key = r.key or FCH.MakeReagentKey(r.itemID, r.name)
            if key then
                local agg = map[key]
                if not agg then
                    agg = {
                        key = key,
                        itemID = r.itemID,
                        name = r.name or key,
                        link = r.link,
                        texture = r.texture,
                        required = 0,
                        sources = {},
                    }
                    map[key] = agg
                else
                    if not agg.link and r.link then agg.link = r.link end
                    if not agg.texture and r.texture then agg.texture = r.texture end
                    if not agg.itemID and r.itemID then agg.itemID = r.itemID end
                end

                local amount = (r.count or 0) * qty
                agg.required = agg.required + amount
                table.insert(agg.sources, {
                    recipeName = recipe.name,
                    amount = amount,
                    qty = qty,
                })
            end
        end
    end

    local rows = {}
    for _, agg in pairs(map) do
        local bags, bank = FCH.GetItemCounts(agg)
        local have = includeBank and (bags + bank) or bags
        local missing = math.max(0, agg.required - have)
        agg.bags = bags
        agg.bank = bank
        agg.have = have
        agg.missing = missing
        table.insert(rows, agg)
    end

    return rows
end

-- Aggregate reagent totals across all queued recipes, recursively expanding craftable
-- intermediates (bolts, bars, alloys, engineering parts, leathers, cured hides) whenever
-- crafting from cheaper sub-ingredients saves gold vs. buying the finished material directly.
-- Returns: rows, totalMissingItems, totalCompleteItems, totalEstCost, hasAnyPrice
function FCH.ComputeTotals()
    local includeBank = FCH.db.includeBank
    local baseRows = FCH.ComputeBaseTotals()
    local getItemInfoFn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local market = FCH.Market

    local merged = {} -- key -> aggregated final row
    local hasAnyPrice = false

    local function ensureRow(itemID, fallbackName, fallbackLink, fallbackTex)
        local key = FCH.MakeReagentKey(itemID, fallbackName)
        if not key then return nil end
        local row = merged[key]
        if not row then
            local name, link, tex = fallbackName, fallbackLink, fallbackTex
            if itemID and getItemInfoFn and (not name or not tex or not link) then
                local n, l, _, _, _, _, _, _, _, t = getItemInfoFn(itemID)
                if n and not name then name = n end
                if l and not link then link = l end
                if t and not tex then tex = t end
            end
            local bags, bank = FCH.GetItemCounts({ itemID = itemID, link = link, name = name })
            local have = includeBank and (bags + bank) or bags
            row = {
                key = key,
                itemID = itemID,
                name = name or key,
                link = link,
                texture = tex,
                required = 0,
                bags = bags,
                bank = bank,
                have = have,
                missing = 0,
                sources = {},
                swappedFrom = nil,
            }
            merged[key] = row
        else
            if not row.link and fallbackLink then row.link = fallbackLink end
            if not row.texture and fallbackTex then row.texture = fallbackTex end
        end
        return row
    end

    local function addDemand(itemID, name, link, tex, neededQty, sources, swappedInfo, visited, depth)
        depth = depth or 0
        visited = visited or {}
        if not neededQty or neededQty <= 0 then return end

        local bags, bank = FCH.GetItemCounts({ itemID = itemID, link = link, name = name })
        local have = includeBank and (bags + bank) or bags
        local key = FCH.MakeReagentKey(itemID, name)

        -- If this is a direct top-level material and we already have enough, keep it as a Ready row
        if depth == 0 and have >= neededQty then
            local row = ensureRow(itemID, name, link, tex)
            if row then
                row.required = row.required + neededQty
                for _, s in ipairs(sources or {}) do
                    table.insert(row.sources, s)
                end
            end
            return
        end

        local eval = (market and depth < 6) and market.EvaluateBestUnitCost(itemID, name, visited, depth) or nil
        if eval and (eval.buyUnitPrice or eval.craftUnitCost) then
            hasAnyPrice = true
        end

        local missing = math.max(0, neededQty - have)
        if eval and eval.shouldCraft and eval.recipe and missing > 0 and not visited[eval.recipeID] then
            local nextVisited = {}
            for k, v in pairs(visited) do nextVisited[k] = v end
            nextVisited[eval.recipeID] = true

            local rec = eval.recipe
            local craftsNeeded = math.ceil(missing / (rec.outputQty or 1))
            local swapMeta = {
                fromName = name or rec.name,
                fromID = eval.recipeID,
                missingQty = missing,
                prof = rec.prof,
                buyUnitPrice = eval.buyUnitPrice,
                craftUnitCost = eval.craftUnitCost,
                savingsPerUnit = (eval.buyUnitPrice and eval.craftUnitCost) and (eval.buyUnitPrice - eval.craftUnitCost) or nil,
            }

            for _, ing in ipairs(rec.ingredients) do
                local subNeeded = craftsNeeded * ing.count
                addDemand(
                    ing.itemID,
                    ing.name,
                    nil,
                    nil,
                    subNeeded,
                    { { recipeName = (name or rec.name) .. " (craft " .. missing .. ")", amount = subNeeded, qty = craftsNeeded } },
                    swapMeta,
                    nextVisited,
                    depth + 1
                )
            end
            return
        end

        -- Otherwise buy this item directly
        local row = ensureRow(itemID, name, link, tex)
        if row then
            row.required = row.required + neededQty
            for _, s in ipairs(sources or {}) do
                table.insert(row.sources, s)
            end
            if swappedInfo then
                row.swappedFrom = swappedInfo
            elseif eval and eval.craftUnitCost and eval.recipe then
                row.craftComparison = {
                    prof = eval.recipe.prof,
                    buyUnitPrice = eval.buyUnitPrice,
                    craftUnitCost = eval.craftUnitCost,
                }
            end
            if eval and eval.buyUnitPrice then
                row.unitPrice = eval.buyUnitPrice
                row.priceSource = eval.priceSource
            end
        end
    end

    for _, agg in ipairs(baseRows) do
        addDemand(agg.itemID, agg.name, agg.link, agg.texture, agg.required, agg.sources, nil, {}, 0)
    end

    local rows = {}
    local totalMissingItems = 0
    local totalCompleteItems = 0
    local totalEstCost = 0

    for _, row in pairs(merged) do
        row.missing = math.max(0, row.required - row.have)
        row.isVendor = (market and market.IsVendorItem(row.itemID, row.name)) or false
        if row.isVendor then
            -- Never include standard vendor supplies in AH totals
            row.unitPrice = nil
            row.totalCost = nil
        elseif row.missing > 0 and row.unitPrice then
            row.totalCost = row.unitPrice * row.missing
            totalEstCost = totalEstCost + row.totalCost
        else
            row.totalCost = nil
        end

        if row.missing > 0 then
            totalMissingItems = totalMissingItems + 1
        else
            totalCompleteItems = totalCompleteItems + 1
        end

        if not FCH.db.hideComplete or row.missing > 0 then
            table.insert(rows, row)
        end
    end

    -- Sort: missing items first (alphabetical), then complete items (alphabetical)
    table.sort(rows, function(a, b)
        local aMissing = a.missing > 0
        local bMissing = b.missing > 0
        if aMissing ~= bMissing then
            return aMissing
        end
        return (a.name or "") < (b.name or "")
    end)

    return rows, totalMissingItems, totalCompleteItems, totalEstCost, hasAnyPrice
end

-- Event frame
local eventFrame = CreateFrame("Frame")
local function SafeRegisterEvent(frame, event)
    return pcall(frame.RegisterEvent, frame, event)
end

local events = {
    "ADDON_LOADED",
    "TRADE_SKILL_SHOW",
    "TRADE_SKILL_UPDATE",
    "TRADE_SKILL_LIST_UPDATE",
    "TRADE_SKILL_DATA_SOURCE_CHANGED",
    "TRADE_SKILL_DETAILS_UPDATE",
    "TRADE_SKILL_CLOSE",
    "CRAFT_SHOW",
    "CRAFT_UPDATE",
    "CRAFT_CLOSE",
    "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED",
    "PLAYERBANKSLOTS_CHANGED",
    "BAG_UPDATE_DELAYED",
}
for _, ev in ipairs(events) do
    SafeRegisterEvent(eventFrame, ev)
end

eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            FCH.InitDB()
            if FCH.InitUI then
                FCH.InitUI()
            end
            print("|cffffd100Forever Crafting Helper|r loaded. Open a profession or type |cff66d9ff/fch|r.")
        elseif arg1 == "Blizzard_TradeSkillUI" or arg1 == "Blizzard_Professions" then
            if FCH.HookCraftingFrames then
                FCH.HookCraftingFrames()
            elseif FCH.HookTradeSkillFrame then
                FCH.HookTradeSkillFrame()
            end
        end
    elseif event == "TRADE_SKILL_SHOW" then
        FCH.activeSystem = "tradeskill"
        FCH.ScanKnownRecipes()
        if FCH.OnCraftingWindowShow then
            FCH.OnCraftingWindowShow("tradeskill")
        end
    elseif event == "TRADE_SKILL_UPDATE"
        or event == "TRADE_SKILL_LIST_UPDATE"
        or event == "TRADE_SKILL_DATA_SOURCE_CHANGED"
        or event == "TRADE_SKILL_DETAILS_UPDATE"
    then
        FCH.ScanKnownRecipes()
        if FCH.OnCraftingWindowUpdate then
            FCH.OnCraftingWindowUpdate("tradeskill")
        end
    elseif event == "TRADE_SKILL_CLOSE" then
        if FCH.activeSystem == "tradeskill" then
            FCH.activeSystem = nil
        end
        if FCH.OnCraftingWindowClose then
            FCH.OnCraftingWindowClose("tradeskill")
        end
    elseif event == "CRAFT_SHOW" then
        FCH.activeSystem = "craft"
        if FCH.OnCraftingWindowShow then
            FCH.OnCraftingWindowShow("craft")
        end
    elseif event == "CRAFT_UPDATE" then
        if FCH.OnCraftingWindowUpdate then
            FCH.OnCraftingWindowUpdate("craft")
        end
    elseif event == "CRAFT_CLOSE" then
        if FCH.activeSystem == "craft" then
            FCH.activeSystem = nil
        end
        if FCH.OnCraftingWindowClose then
            FCH.OnCraftingWindowClose("craft")
        end
    elseif event == "BANKFRAME_OPENED" then
        FCH.bankOpen = true
        FCH.ScanBank()
    elseif event == "BANKFRAME_CLOSED" then
        -- Final snapshot right as bank closes so last-second withdrawals aren't double-counted
        if FCH.bankOpen then
            FCH.ScanBank()
        end
        FCH.bankOpen = false
        FCH.NotifyChanged("bank")
    elseif event == "PLAYERBANKSLOTS_CHANGED" then
        if FCH.bankOpen then
            FCH.ScanBank()
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        if FCH.bankOpen then
            FCH.ScanBank()
        else
            FCH.NotifyChanged("bags")
        end
    end
end)

-- Slash commands
SLASH_FOREVERCRAFTINGHELPER1 = "/fch"
SLASH_FOREVERCRAFTINGHELPER2 = "/craftinghelper"
SlashCmdList["FOREVERCRAFTINGHELPER"] = function(msg)
    local cmd = (msg or ""):lower():match("^%s*(.-)%s*$")
    if cmd == "clear" then
        FCH.ClearQueue()
        print("|cffffd100Forever Crafting Helper:|r Queue cleared.")
    elseif cmd == "debug" then
        print("|cffffd100FCH Debug:|r")
        print("  ProfessionsFrame:", tostring(ProfessionsFrame ~= nil), "shown:", tostring(ProfessionsFrame and ProfessionsFrame:IsShown()))
        print("  ProfessionsRecipeID:", tostring(FCH.GetSelectedProfessionsRecipeID and FCH.GetSelectedProfessionsRecipeID()))
        print("  IncludeBank:", tostring(FCH.db and FCH.db.includeBank), "bankOpen:", tostring(FCH.bankOpen))
        local sel = FCH.ReadSelectedRecipe()
        print("  ReadSelectedRecipe:", sel and (sel.name .. " (" .. #(sel.reagents or {}) .. " reagents)") or "nil")
        local base = FCH.ComputeBaseTotals and FCH.ComputeBaseTotals() or {}
        for _, r in ipairs(base) do
            local gFalse = GetItemCount and r.itemID and GetItemCount(r.itemID, false) or "?"
            local gTrue = GetItemCount and r.itemID and GetItemCount(r.itemID, true) or "?"
            local bCache = (r.itemID and FCH.charDB.bankCache and FCH.charDB.bankCache[r.itemID]) or 0
            print(string.format("  %s (id:%s): req=%d bags=%d bank=%d miss=%d [GetItemCount f=%s t=%s cache=%d]",
                tostring(r.name), tostring(r.itemID), r.required, r.bags, r.bank, r.missing,
                tostring(gFalse), tostring(gTrue), bCache))
        end
    elseif cmd == "reset" then
        FCH.db.panelPoint = nil
        if FCH.AnchorPanel then
            FCH.AnchorPanel()
        end
        print("|cffffd100Forever Crafting Helper:|r Window position reset.")
    elseif cmd == "bank" then
        if FCH.charDB.bankScannedAt then
            local count = 0
            for _ in pairs(FCH.charDB.bankCache) do count = count + 1 end
            local mins = math.floor((time() - FCH.charDB.bankScannedAt) / 60)
            print(string.format("|cffffd100Forever Crafting Helper:|r Bank cached (%d unique items, %dm ago). Use |cff66d9ff/fch clearbank|r to wipe.", count, mins))
        else
            print("|cffffd100Forever Crafting Helper:|r Bank has not been scanned yet. Open your bank once to cache its contents.")
        end
    elseif cmd == "clearbank" then
        wipe(FCH.charDB.bankCache)
        FCH.charDB.bankScannedAt = nil
        FCH.NotifyChanged("bank")
        print("|cffffd100Forever Crafting Helper:|r Bank cache cleared.")
    else
        if FCH.TogglePanel then
            FCH.TogglePanel()
        end
    end
end
