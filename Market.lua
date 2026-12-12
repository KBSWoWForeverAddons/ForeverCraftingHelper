-- Forever Crafting Helper: AH price scanner, Auctionator bridge, and multi-profession crafting optimizer.
-- Supports Tailoring (bolts <-> cloth), Mining/Blacksmithing/Engineering (bars <-> ore, multi-step alloys),
-- Engineering parts (multi-level parts <-> bars/cloth/stone/ore), and Leatherworking (upgrading leathers & curing hides).

local ADDON_NAME, FCH = ...

local Market = {}
FCH.Market = Market

-- Standard crafting supplies sold by NPC trade goods / profession vendors.
-- These are excluded from AH scans, AH searches, and Est. AH Total so vendor gouge prices never mislead.
Market.VENDOR_ITEMS = {
    -- Tailoring threads & dyes
    [2320]  = "Coarse Thread",
    [2321]  = "Fine Thread",
    [4291]  = "Silken Thread",
    [8343]  = "Heavy Silken Thread",
    [14341] = "Rune Thread",
    [2324]  = "Bleach",
    [2325]  = "Black Dye",
    [2604]  = "Red Dye",
    [2605]  = "Green Dye",
    [4340]  = "Gray Dye",
    [4341]  = "Yellow Dye",
    [4342]  = "Purple Dye",
    [6260]  = "Blue Dye",
    [6261]  = "Cerulean Dye",
    [10290] = "Pink Dye",
    -- Blacksmithing / Smelting / Engineering vendor supplies
    [3857]  = "Coal",
    [2880]  = "Weak Flux",
    [3466]  = "Strong Flux",
    [18567] = "Elemental Flux",
    [4470]  = "Simple Wood",
    [11291] = "Star Wood",
    [4399]  = "Wooden Stock",
    [4400]  = "Heavy Stock",
    -- Leatherworking
    [4289]  = "Salt",
    -- Alchemy vials
    [3371]  = "Empty Vial",
    [3372]  = "Leaded Vial",
    [8925]  = "Crystal Vial",
    [18256] = "Imbued Vial",
    -- Cooking spices & water
    [159]   = "Refreshing Spring Water",
    [2678]  = "Mild Spices",
    [2692]  = "Hot Spices",
    [3713]  = "Soothing Spices",
    -- Enchanting rods (vendor base rods)
    [6217]  = "Copper Rod",
    [6338]  = "Silver Rod",
    [11128] = "Golden Rod",
    [11144] = "Truesilver Rod",
    [16206] = "Arcanite Rod",
    -- Inscription / Misc
    [10648] = "Blank Parchment",
}

Market.VENDOR_BY_NAME = {}
for id, vName in pairs(Market.VENDOR_ITEMS) do
    Market.VENDOR_BY_NAME[vName:lower()] = id
end

function Market.IsVendorItem(itemID, name)
    if itemID and Market.VENDOR_ITEMS[itemID] then
        return true
    end
    if name and Market.VENDOR_BY_NAME[name:lower()] then
        return true
    end
    return false
end

-- Check whether the current character knows how to craft the given itemID/name
function Market.KnowsCraft(itemID, name)
    local known = FCH.charDB and FCH.charDB.knownCrafts
    if not known then return false end
    if itemID and known[itemID] then
        return true
    end
    if name and known[name:lower()] then
        return true
    end
    return false
end

-- General crafting conversion table:
-- key = crafted itemID
-- outputQty = how many of crafted itemID one craft produces
-- ingredients = list of { itemID, name, count }
Market.CRAFT_RECIPES = {
    -- ===================== TAILORING (Bolts) =====================
    [2996] = { name = "Bolt of Linen Cloth",  outputQty = 1, prof = "Tailoring",
        ingredients = { { itemID = 2589,  name = "Linen Cloth",     count = 2 } } },
    [2997] = { name = "Bolt of Woolen Cloth", outputQty = 1, prof = "Tailoring",
        ingredients = { { itemID = 2592,  name = "Wool Cloth",      count = 3 } } },
    [4305] = { name = "Bolt of Silk Cloth",   outputQty = 1, prof = "Tailoring",
        ingredients = { { itemID = 4306,  name = "Silk Cloth",      count = 4 } } },
    [4339] = { name = "Bolt of Mageweave",    outputQty = 1, prof = "Tailoring",
        ingredients = { { itemID = 4338,  name = "Mageweave Cloth", count = 5 } } },
    [14048] = { name = "Bolt of Runecloth",   outputQty = 1, prof = "Tailoring",
        ingredients = { { itemID = 14047, name = "Runecloth",       count = 5 } } },

    -- ===================== SMELTING / BARS (Mining, BS, Eng) =====================
    [2840] = { name = "Copper Bar",     outputQty = 1, prof = "Smelting",
        ingredients = { { itemID = 2770,  name = "Copper Ore",     count = 1 } } },
    [3576] = { name = "Tin Bar",        outputQty = 1, prof = "Smelting",
        ingredients = { { itemID = 2771,  name = "Tin Ore",        count = 1 } } },
    [2841] = { name = "Bronze Bar",     outputQty = 2, prof = "Smelting",
        ingredients = {
            { itemID = 2840, name = "Copper Bar", count = 1 },
            { itemID = 3576, name = "Tin Bar",    count = 1 },
        } },
    [2842] = { name = "Silver Bar",     outputQty = 1, prof = "Smelting",
        ingredients = { { itemID = 2775,  name = "Silver Ore",     count = 1 } } },
    [3575] = { name = "Iron Bar",       outputQty = 1, prof = "Smelting",
        ingredients = { { itemID = 2772,  name = "Iron Ore",       count = 1 } } },
    [3577] = { name = "Gold Bar",       outputQty = 1, prof = "Smelting",
        ingredients = { { itemID = 2776,  name = "Gold Ore",       count = 1 } } },
    [3859] = { name = "Steel Bar",      outputQty = 1, prof = "Smelting",
        ingredients = {
            { itemID = 3575, name = "Iron Bar", count = 1 },
            { itemID = 3857, name = "Coal",     count = 1 },
        } },
    [3860] = { name = "Mithril Bar",    outputQty = 1, prof = "Smelting",
        ingredients = { { itemID = 3858,  name = "Mithril Ore",    count = 1 } } },
    [6037] = { name = "Truesilver Bar", outputQty = 1, prof = "Smelting",
        ingredients = { { itemID = 7911,  name = "Truesilver Ore", count = 1 } } },
    [12359] = { name = "Thorium Bar",   outputQty = 1, prof = "Smelting",
        ingredients = { { itemID = 10620, name = "Thorium Ore",    count = 1 } } },
    [11371] = { name = "Dark Iron Bar", outputQty = 1, prof = "Smelting",
        ingredients = { { itemID = 11370, name = "Dark Iron Ore",  count = 8 } } },

    -- ===================== BLACKSMITHING (Grinding Stones) =====================
    [3470] = { name = "Rough Grinding Stone",   outputQty = 1, prof = "Blacksmithing",
        ingredients = { { itemID = 2835,  name = "Rough Stone",  count = 2 } } },
    [3478] = { name = "Coarse Grinding Stone",  outputQty = 1, prof = "Blacksmithing",
        ingredients = { { itemID = 2836,  name = "Coarse Stone", count = 2 } } },
    [3486] = { name = "Heavy Grinding Stone",   outputQty = 1, prof = "Blacksmithing",
        ingredients = { { itemID = 2838,  name = "Heavy Stone",  count = 3 } } },
    [7966] = { name = "Solid Grinding Stone",   outputQty = 1, prof = "Blacksmithing",
        ingredients = { { itemID = 7912,  name = "Solid Stone",  count = 4 } } },
    [12644] = { name = "Dense Grinding Stone",  outputQty = 1, prof = "Blacksmithing",
        ingredients = { { itemID = 12365, name = "Dense Stone",  count = 4 } } },

    -- ===================== ENGINEERING PARTS =====================
    [4357] = { name = "Rough Blasting Powder",   outputQty = 1, prof = "Engineering",
        ingredients = { { itemID = 2835,  name = "Rough Stone",  count = 1 } } },
    [4364] = { name = "Coarse Blasting Powder",  outputQty = 1, prof = "Engineering",
        ingredients = { { itemID = 2836,  name = "Coarse Stone", count = 1 } } },
    [4377] = { name = "Heavy Blasting Powder",   outputQty = 1, prof = "Engineering",
        ingredients = { { itemID = 2838,  name = "Heavy Stone",  count = 1 } } },
    [10505] = { name = "Solid Blasting Powder",  outputQty = 1, prof = "Engineering",
        ingredients = { { itemID = 7912,  name = "Solid Stone",  count = 2 } } },
    [15992] = { name = "Dense Blasting Powder",  outputQty = 1, prof = "Engineering",
        ingredients = { { itemID = 12365, name = "Dense Stone",  count = 2 } } },
    [4359] = { name = "Handful of Copper Bolts", outputQty = 1, prof = "Engineering",
        ingredients = { { itemID = 2840,  name = "Copper Bar",   count = 1 } } },
    [4361] = { name = "Copper Tube",             outputQty = 1, prof = "Engineering",
        ingredients = {
            { itemID = 2840, name = "Copper Bar", count = 2 },
            { itemID = 2880, name = "Weak Flux",  count = 1 },
        } },
    [7191] = { name = "Fused Wiring",            outputQty = 1, prof = "Engineering",
        ingredients = {
            { itemID = 2840, name = "Copper Bar",             count = 3 },
            { itemID = 4364, name = "Coarse Blasting Powder", count = 2 },
        } },
    [4363] = { name = "Copper Modulator",        outputQty = 1, prof = "Engineering",
        ingredients = {
            { itemID = 4359, name = "Handful of Copper Bolts", count = 2 },
            { itemID = 2840, name = "Copper Bar",              count = 1 },
            { itemID = 2589, name = "Linen Cloth",             count = 2 },
        } },
    [4371] = { name = "Bronze Tube",             outputQty = 1, prof = "Engineering",
        ingredients = {
            { itemID = 2841, name = "Bronze Bar", count = 2 },
            { itemID = 2880, name = "Weak Flux",  count = 1 },
        } },
    [4375] = { name = "Whirring Bronze Gizmo",   outputQty = 1, prof = "Engineering",
        ingredients = {
            { itemID = 2841, name = "Bronze Bar", count = 2 },
            { itemID = 2592, name = "Wool Cloth", count = 1 },
        } },
    [4382] = { name = "Bronze Framework",        outputQty = 1, prof = "Engineering",
        ingredients = {
            { itemID = 2841, name = "Bronze Bar",     count = 2 },
            { itemID = 2319, name = "Medium Leather", count = 1 },
            { itemID = 2592, name = "Wool Cloth",     count = 1 },
        } },
    [4387] = { name = "Iron Strut",              outputQty = 1, prof = "Engineering",
        ingredients = { { itemID = 3575, name = "Iron Bar", count = 2 } } },
    [10558] = { name = "Gold Power Core",        outputQty = 3, prof = "Engineering",
        ingredients = { { itemID = 3577, name = "Gold Bar", count = 1 } } },
    [4404] = { name = "Silver Contact",          outputQty = 5, prof = "Engineering",
        ingredients = { { itemID = 2842, name = "Silver Bar", count = 1 } } },
    [4389] = { name = "Gyrochronatom",           outputQty = 1, prof = "Engineering",
        ingredients = {
            { itemID = 3575,  name = "Iron Bar",        count = 1 },
            { itemID = 10558, name = "Gold Power Core", count = 1 },
        } },
    [10560] = { name = "Unstable Trigger",       outputQty = 1, prof = "Engineering",
        ingredients = {
            { itemID = 3860,  name = "Mithril Bar",           count = 1 },
            { itemID = 4338,  name = "Mageweave Cloth",       count = 1 },
            { itemID = 10505, name = "Solid Blasting Powder", count = 1 },
        } },
    [10559] = { name = "Mithril Tube",           outputQty = 1, prof = "Engineering",
        ingredients = { { itemID = 3860, name = "Mithril Bar", count = 3 } } },
    [10561] = { name = "Mithril Casing",         outputQty = 1, prof = "Engineering",
        ingredients = { { itemID = 3860, name = "Mithril Bar", count = 3 } } },
    [15994] = { name = "Thorium Widget",         outputQty = 1, prof = "Engineering",
        ingredients = {
            { itemID = 12359, name = "Thorium Bar", count = 3 },
            { itemID = 14047, name = "Runecloth",   count = 1 },
        } },
    [16000] = { name = "Thorium Tube",           outputQty = 1, prof = "Engineering",
        ingredients = { { itemID = 12359, name = "Thorium Bar", count = 6 } } },
    [16006] = { name = "Delicate Arcanite Converter", outputQty = 1, prof = "Engineering",
        ingredients = {
            { itemID = 12360, name = "Arcanite Bar",         count = 1 },
            { itemID = 14227, name = "Ironweb Spider Silk",  count = 1 },
        } },
    [18631] = { name = "Truesilver Transformer", outputQty = 1, prof = "Engineering",
        ingredients = {
            { itemID = 6037, name = "Truesilver Bar",  count = 2 },
            { itemID = 7067, name = "Elemental Earth", count = 2 },
            { itemID = 7069, name = "Elemental Air",   count = 1 },
        } },

    -- ===================== LEATHERWORKING (Leathers & Cured Hides) =====================
    [2319] = { name = "Medium Leather",    outputQty = 1, prof = "Leatherworking",
        ingredients = { { itemID = 2318, name = "Light Leather",  count = 4 } } },
    [4234] = { name = "Heavy Leather",     outputQty = 1, prof = "Leatherworking",
        ingredients = { { itemID = 2319, name = "Medium Leather", count = 5 } } },
    [4304] = { name = "Thick Leather",     outputQty = 1, prof = "Leatherworking",
        ingredients = { { itemID = 4234, name = "Heavy Leather",  count = 6 } } },
    [8170] = { name = "Rugged Leather",    outputQty = 1, prof = "Leatherworking",
        ingredients = { { itemID = 4304, name = "Thick Leather",  count = 6 } } },
    [4231] = { name = "Cured Light Hide",  outputQty = 1, prof = "Leatherworking",
        ingredients = {
            { itemID = 783,  name = "Light Hide", count = 1 },
            { itemID = 4289, name = "Salt",       count = 1 },
        } },
    [4233] = { name = "Cured Medium Hide", outputQty = 1, prof = "Leatherworking",
        ingredients = {
            { itemID = 4232, name = "Medium Hide", count = 1 },
            { itemID = 4289, name = "Salt",        count = 1 },
        } },
    [4236] = { name = "Cured Heavy Hide",  outputQty = 1, prof = "Leatherworking",
        ingredients = {
            { itemID = 4235, name = "Heavy Hide", count = 1 },
            { itemID = 4289, name = "Salt",       count = 1 },
        } },
    [8172] = { name = "Cured Thick Hide",  outputQty = 1, prof = "Leatherworking",
        ingredients = {
            { itemID = 8169, name = "Thick Hide",    count = 1 },
            { itemID = 8150, name = "Deeprock Salt", count = 1 },
        } },
    [15407] = { name = "Cured Rugged Hide", outputQty = 1, prof = "Leatherworking",
        ingredients = {
            { itemID = 8171,  name = "Rugged Hide",           count = 1 },
            { itemID = 15409, name = "Refined Deeprock Salt", count = 1 },
        } },
}

-- Fallback lookup by lowercased item name
Market.RECIPE_BY_NAME = {}
for id, rec in pairs(Market.CRAFT_RECIPES) do
    Market.RECIPE_BY_NAME[rec.name:lower()] = id
end

function Market.GetCraftRecipe(itemID, name)
    -- 1. Prefer live scanned schematics from the character's open/visited profession windows
    local schematics = FCH.charDB and FCH.charDB.knownSchematics
    if schematics and itemID and schematics[itemID] then
        return itemID, schematics[itemID]
    end
    -- 2. Fallback to static Classic/Forever baseline recipes
    if itemID and Market.CRAFT_RECIPES[itemID] then
        return itemID, Market.CRAFT_RECIPES[itemID]
    end
    if name then
        local id = Market.RECIPE_BY_NAME[name:lower()]
        if id then
            return id, Market.CRAFT_RECIPES[id]
        end
    end
    return nil, nil
end

-- Recursively collect all sub-ingredient itemIDs for AH scanning (with cycle protection)
function Market.CollectSubItemIDs(itemID, name, addFn, visited, depth)
    depth = depth or 0
    if depth > 6 then return end
    visited = visited or {}
    local recID, rec = Market.GetCraftRecipe(itemID, name)
    if not recID or not rec or visited[recID] then return end
    if not Market.KnowsCraft(recID, rec.name) then return end
    visited[recID] = true
    for _, ing in ipairs(rec.ingredients) do
        if not Market.IsVendorItem(ing.itemID, ing.name) then
            addFn(ing.itemID, ing.name)
            Market.CollectSubItemIDs(ing.itemID, ing.name, addFn, visited, depth + 1)
        end
    end
end

-- Format copper value into compact colored gold/silver/copper text
function Market.FormatMoney(copper)
    if not copper or copper <= 0 then
        return "|cff999999—|r"
    end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = math.floor(copper % 100)
    if g > 0 then
        return string.format("%dg %02ds", g, s)
    elseif s > 0 then
        return string.format("%ds %02dc", s, c)
    else
        return string.format("%dc", c)
    end
end

-- Check if C_AuctionHouse search API is available
function Market.CanScanAH()
    return C_AuctionHouse ~= nil
        and C_AuctionHouse.SearchForItemKeys ~= nil
        and C_AuctionHouse.MakeItemKey ~= nil
        and AuctionHouseFrame ~= nil
        and AuctionHouseFrame:IsShown()
end

-- Read price from Auctionator's API if available
function Market.GetAuctionatorPrice(itemID)
    if not itemID then return nil end
    local at = _G.Auctionator
    local v1 = at and type(at.API) == "table" and type(at.API.v1) == "table" and at.API.v1
    if not v1 or type(v1.GetAuctionPriceByItemID) ~= "function" then
        return nil
    end
    local ok, price = pcall(v1.GetAuctionPriceByItemID, ADDON_NAME, itemID)
    if ok and type(price) == "number" and price > 0 then
        return price, "auctionator"
    end
    return nil
end

-- Get best known unit price for an itemID (prefers recent live AH scan, falls back to Auctionator)
function Market.GetPrice(itemID)
    if not itemID then return nil, nil, nil end
    local cache = FCH.charDB and FCH.charDB.ahPrices
    local entry = cache and cache[itemID]
    if entry and type(entry.price) == "number" and entry.price > 0 then
        if (time() - (entry.at or 0)) < 7200 then
            return entry.price, "scan", entry.qty
        end
    end
    local atPrice, atSrc = Market.GetAuctionatorPrice(itemID)
    if atPrice then
        return atPrice, atSrc, entry and entry.qty or nil
    end
    if entry and type(entry.price) == "number" and entry.price > 0 then
        return entry.price, "scan", entry.qty
    end
    return nil, nil, nil
end

-- Recursively evaluate the cheapest unit cost to acquire itemID: buy directly vs craft from sub-ingredients.
-- Returns table: { unitCost, priceSource, buyUnitPrice, craftUnitCost, shouldCraft, recipe, recipeID }
function Market.EvaluateBestUnitCost(itemID, name, visited, depth)
    depth = depth or 0
    visited = visited or {}

    local buyPrice, buySrc = Market.GetPrice(itemID)
    local result = {
        itemID = itemID,
        buyUnitPrice = buyPrice,
        priceSource = buySrc,
        unitCost = buyPrice,
        craftUnitCost = nil,
        shouldCraft = false,
    }

    if depth >= 6 then
        return result
    end

    -- Never expand vendor supplies
    if Market.IsVendorItem(itemID, name) then
        result.isVendor = true
        result.unitCost = nil
        return result
    end

    local recID, rec = Market.GetCraftRecipe(itemID, name)
    if not recID or not rec or visited[recID] then
        return result
    end

    -- Only expand sub-ingredients if the character actually knows how to craft this intermediate
    if not Market.KnowsCraft(recID, rec.name) then
        result.unlearnedCraft = true
        result.recipe = rec
        return result
    end

    local nextVisited = {}
    for k, v in pairs(visited) do nextVisited[k] = v end
    nextVisited[recID] = true

    local totalIngCost = 0
    local allPriced = true
    local hasNonVendorIng = false
    for _, ing in ipairs(rec.ingredients) do
        if Market.IsVendorItem(ing.itemID, ing.name) then
            -- Vendor supplies don't have an AH cost; keep evaluating the rest of the recipe
        else
            hasNonVendorIng = true
            local sub = Market.EvaluateBestUnitCost(ing.itemID, ing.name, nextVisited, depth + 1)
            if sub.unitCost then
                totalIngCost = totalIngCost + (sub.unitCost * ing.count)
            else
                allPriced = false
                break
            end
        end
    end

    if allPriced and hasNonVendorIng then
        local craftUnit = totalIngCost / (rec.outputQty or 1)
        result.recipe = rec
        result.recipeID = recID
        result.craftUnitCost = craftUnit
        if buyPrice == nil or craftUnit < buyPrice then
            result.shouldCraft = true
            result.unitCost = craftUnit
        end
    end

    return result
end

-- Pending commodity quantity pre-fill when user clicks a row to buy
local pendingBuy = nil

local function TryApplyBuyQuantity()
    if not pendingBuy or not pendingBuy.qty or pendingBuy.qty <= 0 then return false end
    local ah = AuctionHouseFrame
    local display = ah and ah.CommoditiesBuyFrame and ah.CommoditiesBuyFrame.BuyDisplay
    local input = display and display.QuantityInput
    if not display or not display:IsShown() or not input or not input.SetQuantity then
        return false
    end
    pcall(input.SetQuantity, input, pendingBuy.qty)
    if ah.TriggerEvent and AuctionHouseFrameMixin and AuctionHouseFrameMixin.Event
        and AuctionHouseFrameMixin.Event.CommoditiesQuantitySelectionChanged then
        pcall(ah.TriggerEvent, ah, AuctionHouseFrameMixin.Event.CommoditiesQuantitySelectionChanged, pendingBuy.qty)
    end
    return true
end

-- Switch AH to the Buy tab, search a single item, and queue its needed quantity for auto-fill
function Market.SearchItem(itemID, wantedQty, name)
    if not itemID or not Market.CanScanAH() then
        return false
    end
    if Market.IsVendorItem(itemID, name) then
        print("|cffffd100Forever Crafting Helper:|r " .. (name or "That item") .. " is sold by standard crafting vendors — skipped AH search.")
        return false
    end
    if C_AuctionHouse.IsThrottledMessageSystemReady then
        local okR, ready = pcall(C_AuctionHouse.IsThrottledMessageSystemReady)
        if okR and ready == false then
            print("|cffffd100Forever Crafting Helper:|r Auction House is busy; try again in a moment.")
            return false
        end
    end

    local ah = AuctionHouseFrame
    if ah.SetDisplayMode and AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy then
        pcall(ah.SetDisplayMode, ah, AuctionHouseFrameDisplayMode.Buy)
    end
    if ah.TriggerEvent and AuctionHouseFrameMixin and AuctionHouseFrameMixin.Event
        and AuctionHouseFrameMixin.Event.BrowseSearchStarted then
        pcall(ah.TriggerEvent, ah, AuctionHouseFrameMixin.Event.BrowseSearchStarted)
    end

    if wantedQty and wantedQty > 0 then
        pendingBuy = { itemID = itemID, qty = wantedQty, expiresAt = GetTime() + 15 }
    else
        pendingBuy = nil
    end

    local order = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0
    local sorts = { { sortOrder = order, reverseSort = false } }
    local key = C_AuctionHouse.MakeItemKey(itemID)
    local ok = pcall(C_AuctionHouse.SearchForItemKeys, { key }, sorts)
    return ok
end

-- Scanner state
local scanJob = nil
local BATCH_SIZE = 5
local TIMEOUT = 8

local function EnsurePriceCache()
    if not FCH.charDB.ahPrices then
        FCH.charDB.ahPrices = {}
    end
    return FCH.charDB.ahPrices
end

function Market.IsScanning()
    return scanJob ~= nil
end

function Market.GetStatusText()
    if not scanJob then return nil end
    return string.format("Scanning %d / %d...", scanJob.done, scanJob.total)
end

local function FinishScan(msg)
    scanJob = nil
    if msg then
        print("|cffffd100Forever Crafting Helper:|r " .. msg)
    end
    FCH.NotifyChanged("prices")
end

local function SendNextBatch()
    if not scanJob then return end
    if #scanJob.queue == 0 then
        FinishScan(string.format("AH scan complete (%d items checked).", scanJob.total))
        return
    end
    if not Market.CanScanAH() then
        FinishScan("AH scan cancelled (Auction House closed).")
        return
    end
    if C_AuctionHouse.IsThrottledMessageSystemReady then
        local ok, ready = pcall(C_AuctionHouse.IsThrottledMessageSystemReady)
        if ok and ready == false then
            scanJob.waitTimer = 0.2
            return
        end
    end

    local batch = {}
    local itemKeys = {}
    while #batch < BATCH_SIZE and #scanJob.queue > 0 do
        local id = table.remove(scanJob.queue, 1)
        table.insert(batch, id)
        table.insert(itemKeys, C_AuctionHouse.MakeItemKey(id))
    end

    scanJob.current = {}
    for _, id in ipairs(batch) do
        scanJob.current[id] = true
    end
    scanJob.currentCount = #batch
    scanJob.sentAt = GetTime()
    scanJob.waiting = true

    local order = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0
    local sorts = { { sortOrder = order, reverseSort = false } }
    local ok = pcall(C_AuctionHouse.SearchForItemKeys, itemKeys, sorts)
    if not ok then
        scanJob.done = scanJob.done + #batch
        scanJob.waiting = false
        scanJob.waitTimer = 0.2
    end
    FCH.NotifyChanged("prices")
end

-- Start scanning all missing materials + all recursive sub-ingredients on the AH
function Market.StartScan()
    if scanJob then
        return false
    end
    if not Market.CanScanAH() then
        print("|cffffd100Forever Crafting Helper:|r Open the Auction House first to scan prices.")
        return false
    end

    local rawRows = FCH.ComputeBaseTotals and FCH.ComputeBaseTotals() or {}
    local seen = {}
    local queue = {}

    local function addID(id, name)
        if type(id) == "number" and id > 0 and not seen[id] and not Market.IsVendorItem(id, name) then
            seen[id] = true
            table.insert(queue, id)
        end
    end

    for _, row in ipairs(rawRows) do
        if row.missing > 0 and not Market.IsVendorItem(row.itemID, row.name) then
            addID(row.itemID, row.name)
            -- Only scan sub-ingredients for recipes the character actually knows
            if Market.KnowsCraft(row.itemID, row.name) then
                Market.CollectSubItemIDs(row.itemID, row.name, addID)
            end
        end
    end

    if #queue == 0 then
        print("|cffffd100Forever Crafting Helper:|r Nothing to scan — queue recipes or check missing materials.")
        return false
    end

    scanJob = {
        queue = queue,
        done = 0,
        total = #queue,
        waiting = false,
        waitTimer = 0,
        current = {},
        currentCount = 0,
    }
    SendNextBatch()
    return true
end

-- Event frame for live AH browse results + timeout ticker
local ahFrame = CreateFrame("Frame")
local function SafeRegister(ev)
    pcall(ahFrame.RegisterEvent, ahFrame, ev)
end
SafeRegister("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
SafeRegister("COMMODITY_SEARCH_RESULTS_UPDATED")
SafeRegister("AUCTION_HOUSE_CLOSED")
SafeRegister("AUCTION_HOUSE_SHOW")

ahFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "AUCTION_HOUSE_SHOW" then
        if FCH.OnAuctionHouseShow then
            FCH.OnAuctionHouseShow()
        end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        pendingBuy = nil
        if scanJob then
            FinishScan("AH scan cancelled (Auction House closed).")
        end
        if FCH.OnAuctionHouseClose then
            FCH.OnAuctionHouseClose()
        end
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        if pendingBuy and (not arg1 or arg1 == pendingBuy.itemID) then
            if C_Timer and C_Timer.After then
                C_Timer.After(0.15, function()
                    if pendingBuy and TryApplyBuyQuantity() then
                        C_Timer.After(0.45, function()
                            if pendingBuy then
                                TryApplyBuyQuantity()
                                pendingBuy = nil
                            end
                        end)
                    end
                end)
            else
                TryApplyBuyQuantity()
                pendingBuy = nil
            end
        end
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        if not scanJob or not scanJob.waiting then return end

        local results = C_AuctionHouse.GetBrowseResults and C_AuctionHouse.GetBrowseResults()
        if type(results) == "table" then
            local cache = EnsurePriceCache()
            local found = {}
            for _, res in ipairs(results) do
                local id = res and res.itemKey and res.itemKey.itemID
                if id and scanJob.current[id] then
                    local minPrice = res.minPrice
                    local totalQty = res.totalQuantity or 0
                    if minPrice and minPrice > 0 then
                        local prev = found[id]
                        if not prev or minPrice < prev.price then
                            found[id] = { price = minPrice, qty = totalQty, at = time() }
                        end
                    end
                end
            end
            for id, data in pairs(found) do
                cache[id] = data
            end
        end

        scanJob.done = scanJob.done + (scanJob.currentCount or 0)
        scanJob.waiting = false
        scanJob.waitTimer = 0.15
        FCH.NotifyChanged("prices")
    end
end)

ahFrame:SetScript("OnUpdate", function(_, elapsed)
    if not scanJob then return end
    if scanJob.waiting then
        if GetTime() - (scanJob.sentAt or 0) > TIMEOUT then
            scanJob.done = scanJob.done + (scanJob.currentCount or 0)
            scanJob.waiting = false
            scanJob.waitTimer = 0.1
            SendNextBatch()
        end
    elseif scanJob.waitTimer then
        scanJob.waitTimer = scanJob.waitTimer - elapsed
        if scanJob.waitTimer <= 0 then
            scanJob.waitTimer = nil
            SendNextBatch()
        end
    end
end)
