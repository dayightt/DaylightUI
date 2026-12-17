local AHW = require("ahworld")
local stub = require("stub")

-- The price lines the Auction House addon adds to item tooltips: the game's
-- post-call over a tooltip, prices read from the store under the ruleset.

local HERB = 2449
local NOW = 1700000000
local post

-- The game's tooltip data processor and an item tooltip with its lines, as
-- the client keeps them (TextLeftN font strings by the tooltip's name).
local function tipWorld()
    post = {}
    Enum.TooltipDataType = Enum.TooltipDataType or {}
    Enum.TooltipDataType.Item = 0
    Enum.TooltipDataType.Spell = 1
    _G.TooltipDataProcessor = {
        AddTooltipPostCall = function(kind, fn)
            post[kind] = post[kind] or {}
            table.insert(post[kind], fn)
        end,
    }
    for _, name in ipairs({ "GameTooltip", "ItemRefTooltip" }) do
        local tip = CreateFrame("GameTooltip", name, UIParent)
        tip.__rows = {}
        function tip:NumLines() return #self.__rows end
        local function put(self, left, right, color)
            local i = #self.__rows + 1
            local fs = _G[name .. "TextLeft" .. i] or self:CreateFontString(name .. "TextLeft" .. i)
            _G[name .. "TextLeft" .. i] = fs
            fs:SetText(left)
            local rs = _G[name .. "TextRight" .. i] or self:CreateFontString(name .. "TextRight" .. i)
            _G[name .. "TextRight" .. i] = rs
            rs:SetText(right)
            self.__rows[i] = { left = left, right = right, color = color }
        end
        function tip:AddLine(text, r, g, b) put(self, text, nil, { r, g, b }) end
        function tip:AddDoubleLine(l, rt, r, g, b, rr, rg, rb) put(self, l, rt, { r, g, b, rr, rg, rb }) end
        function tip:ClearLines() self.__rows = {} end
        function tip:GetItem() return nil, self.__link end
        _G[name] = tip
    end
end

local function load(opts)
    opts = opts or {}
    local M = AHW.Mog({
        ah = opts.ah,
        before = function()
            stub.SetTime(NOW)
            tipWorld()
            if opts.mogul then _G.DaylightMogul = {} end
        end,
    })
    _G.DaylightMogul = nil
    return M
end

-- The game filling the tooltip with an item: cleared, its own lines, then
-- the post-calls.
local function fill(link, stack)
    local tip = GameTooltip
    tip:ClearLines()
    tip.__link = link
    tip:AddLine("Peacebloom")
    tip.info = stack and { getterName = "GetBagItem", getterArgs = { 0, 1 } } or nil
    local data = { type = 0, hyperlink = link }
    for _, fn in ipairs(post[0] or {}) do fn(tip, data) end
    return tip.__rows
end

local function link(id) return "|cffffffff|Hitem:" .. id .. "::::::::60::::::::|h[Peacebloom]|h|r" end

local function lefts(rows)
    local out = {}
    for i = 2, #rows do out[#out + 1] = rows[i].left end
    return out
end

T.test("ah tooltip: price, usual and age for an item seen at the AH", function()
    local M = load()
    M.Store.Record("US-PvE", tostring(HERB), 105, 60, NOW - 2 * 3600)
    T.deq(lefts(fill(link(HERB))), { "Auction", "Seen 2 h ago" }, "the usual price is off by default")
    local setting = M.Setting
    M.Setting = function(key) if key == "tooltipUsual" then return true end return setting(key) end
    local rows = fill(link(HERB))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.deq(lefts(rows), { "Auction", "Usual", "Seen 2 h ago" })
    T.truthy(rows[2].right:find("05", 1, true), "the price in our coins: " .. tostring(rows[2].right))
    local INK = DaylightUI.Style.INK
    T.deq({ rows[3].color[1], rows[3].color[2], rows[3].color[3] }, { INK.LABEL[1], INK.LABEL[2], INK.LABEL[3] }, "Usual in the label color")
end)

T.test("ah tooltip: nothing for an item never seen, or with no ruleset", function()
    local M = load()
    T.deq(lefts(fill(link(HERB))), {})
    T.isnil(M.Tooltip.Lines(link(HERB), false, 1))
end)

-- Like the game's own sell price line: the whole stack at rest, one item with
-- Shift, so the Auction and Vendor lines always agree.
T.test("ah tooltip: a stack is priced whole, Shift prices one, as the vendor line", function()
    local M = load()
    M.Store.Record("US-PvE", tostring(HERB), 100, 60, NOW - 120)
    _G.C_Container = { GetContainerItemInfo = function() return { stackCount = 20 } end }
    local rows = fill(link(HERB), true)
    T.deq(lefts(rows), { "Auction, stack of 20", "Seen 2 min ago  ·  Shift: one item" })
    T.eq(rows[2].right, DaylightUI.Widgets.Money(2000), "the whole stack without Shift")
    stub.shift = true
    rows = fill(link(HERB), true)
    stub.shift = nil
    T.deq(lefts(rows), { "Auction", "Seen 2 min ago" }, "one item with Shift reads plain, as the Vendor line")
    T.eq(rows[2].right, DaylightUI.Widgets.Money(100), "one item with Shift")
end)

T.test("ah tooltip: a combined bag stack is priced as the tile shows", function()
    -- The bags show 20 + 20 + 11 of an item as one tile of 51; the tooltip's
    -- slot is only the first 20.
    local M = load()
    M.Store.Record("US-PvE", tostring(HERB), 100, 60, NOW - 120)
    _G.C_Container = { GetContainerItemInfo = function() return { stackCount = 20 } end }
    local tile = { dluiCount = 51 }
    local getOwner = GameTooltip.GetOwner
    GameTooltip.GetOwner = function() return tile end
    local rows = fill(link(HERB), true)
    GameTooltip.GetOwner = getOwner
    T.eq(rows[2].right, DaylightUI.Widgets.Money(5100), "51 of them, as the tile says")
end)

T.test("ah tooltip: the lines go in once when the post-call runs twice", function()
    local M = load()
    M.Store.Record("US-PvE", tostring(HERB), 100, 60, NOW)
    fill(link(HERB))
    M.Tooltip.OnItem(GameTooltip, { hyperlink = link(HERB) })
    T.deq(lefts(GameTooltip.__rows), { "Auction", "Seen 1 min ago" })
end)

-- Seen by a player: Auctionator labels its line "Auction" too, and that hid
-- Daylight UI's lines until Shift renamed Auctionator's to "Auction x20".
T.test("ah tooltip: another addon's Auction line doesn't hide these", function()
    local M = load()
    M.Store.Record("US-PvE", tostring(HERB), 100, 60, NOW)
    local tip = GameTooltip
    tip:ClearLines()
    tip.__link = link(HERB)
    tip:AddLine("Peacebloom")
    tip:AddDoubleLine("Auction", "49s")
    for _, fn in ipairs(post[0] or {}) do fn(tip, { type = 0, hyperlink = link(HERB) }) end
    T.deq(lefts(tip.__rows), { "Auction", "Auction", "Seen 1 min ago" })
    T.eq(tip.__rows[3].right, DaylightUI.Widgets.Money(100), "Daylight UI's own price after Auctionator's")
end)

T.test("ah tooltip: a stack's Usual line names the count too", function()
    local M = load()
    M.Store.Record("US-PvE", tostring(HERB), 100, 60, NOW)
    M.Setting = function() return true end
    _G.C_Container = { GetContainerItemInfo = function() return { stackCount = 20 } end }
    T.deq(lefts(fill(link(HERB), true)), { "Auction, stack of 20", "Usual, stack of 20", "Seen 1 min ago  ·  Shift: one item" })
    stub.shift = true
    local rows = fill(link(HERB), true)
    stub.shift = nil
    T.deq(lefts(rows), { "Auction", "Usual", "Seen 1 min ago" })
end)

-- Seen by a player: a recipe's tooltip showed the auction price of the item it
-- makes. The recipe's data link names the crafted item; its id is the recipe's.
T.test("ah tooltip: a recipe shows its own price, not the crafted item's", function()
    local M = load()
    local RECIPE, MADE = 8395, 8204
    M.Store.Record("US-PvE", tostring(RECIPE), 1380, 5, NOW)
    M.Store.Record("US-PvE", tostring(MADE), 22098, 5, NOW)
    local tip = GameTooltip
    tip:ClearLines()
    tip.__link = link(MADE)
    tip:AddLine("Pattern: Tough Scorpid Helm")
    local data = { type = 0, id = RECIPE, hyperlink = link(MADE) }
    for _, fn in ipairs(post[0] or {}) do fn(tip, data) end
    T.deq(lefts(tip.__rows), { "Auction", "Seen 1 min ago" })
    T.eq(tip.__rows[2].right, DaylightUI.Widgets.Money(1380), "the recipe's price")
    -- An item's own link (a suffix kept) still wins over its bare id.
    T.deq(lefts(fill(link(MADE))), { "Auction", "Seen 1 min ago" })
    T.eq(GameTooltip.__rows[2].right, DaylightUI.Widgets.Money(22098))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ah tooltip: no line while DaylightMogul owns the Auction House", function()
    local M = load({ mogul = true })
    T.eq(M.mogul, true)
    T.eq(DaylightUI.ahMogul, true)
    M.Store.Record("US-PvE", tostring(HERB), 100, 60, NOW)
    T.deq(lefts(fill(link(HERB))), {})
end)

T.test("ah tooltip: a suffix never seen at the AH gets no price of the plain item", function()
    local M = load()
    local getInfo = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(id)
        if id == 7429 then return "Bandit Cinch" end
        if getInfo then return getInfo(id) end
    end
    M.Store.Record("US-PvE", "7429", 100, 1, NOW)
    local unplaced = "|cff1eff00|Hitem:7429::::::::60::::::::|h[Bandit Cinch of the Monkey]|h|r"
    T.deq(lefts(fill(unplaced)), {})
    C_Item.GetItemInfo = getInfo
end)

T.test("ah tooltip: the options switch the price lines off one by one", function()
    local M = load()
    M.Store.Record("US-PvE", tostring(HERB), 100, 60, NOW - 120)
    _G.C_Container = { GetContainerItemInfo = function() return { stackCount = 20 } end }
    local off = {}
    M.Setting = function(key) if off[key] then return false end return true end
    off.tooltipUsual = true
    T.deq(lefts(fill(link(HERB), true)), { "Auction, stack of 20", "Seen 2 min ago  ·  Shift: one item" })
    off.tooltipAge = true
    T.deq(lefts(fill(link(HERB), true)), { "Auction, stack of 20", "Shift: one item" })
    off.tooltipStack = true
    T.deq(lefts(fill(link(HERB), true)), { "Auction, each" }, "one item while the Vendor line prices the stack: it says so")
    stub.shift = true
    local rows = fill(link(HERB), true)
    stub.shift = nil
    T.deq(lefts(rows), { "Auction" }, "Shift: both lines one item, plain")
    T.eq(rows[2].right, DaylightUI.Widgets.Money(100), "one item, Shift or not, with the stack switch off")
    off.tooltip = true
    T.deq(lefts(fill(link(HERB), true)), {})
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A Waylaid Crate lists the bundles that fill it in its use text; each one
-- priced from what its herb last cost, even with no price for the crate.
local CRATE = "Use: Fill the crate with any bundle from the following list:\n- 20 Peacebloom\n- 20 Silverleaf\n- 10 Briarthorn"

local function fillCrate(M, useText)
    local tip = GameTooltip
    tip:ClearLines()
    tip.__link = "|cffffffff|Hitem:240001::::::::60::::::::|h[Waylaid Crate]|h|r"
    tip:AddLine("Waylaid Crate: Apprentice Herbs")
    tip:AddLine(useText)
    local data = { type = 0, hyperlink = tip.__link }
    for _, fn in ipairs(post[0] or {}) do fn(tip, data) end
    return tip.__rows
end

local function withNames(names, fn)
    local get = C_Item.GetItemInfoInstant
    C_Item.GetItemInfoInstant = function(x)
        if names[x] then return names[x] end
        return get(x)
    end
    fn()
    C_Item.GetItemInfoInstant = get
end

T.test("ah tooltip: a crate prices each bundle that fills it", function()
    local M = load()
    M.Store.Record("US-PvE", "2447", 10, 60, NOW)   -- Peacebloom
    M.Store.Record("US-PvE", "765", 8, 60, NOW)     -- Silverleaf
    withNames({ Peacebloom = 2447, Silverleaf = 765, Briarthorn = 2450 }, function()
        local rows = fillCrate(M, CRATE)
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
        T.deq(lefts(rows), { CRATE, "Cheapest to fill", "20 Peacebloom", "20 Silverleaf", "10 Briarthorn" })
        local W = DaylightUI.Widgets
        T.eq(rows[3].right, W.Money(160), "the cheapest bundle's total")
        T.eq(rows[4].right, W.Money(200))
        T.eq(rows[5].right, W.Money(160))
        T.eq(rows[6].right, "no price yet")
        M.Tooltip.OnItem(GameTooltip, { hyperlink = GameTooltip.__link })
        T.eq(#GameTooltip.__rows, 6, "the lines go in once")
    end)
end)

-- The game finds an item by name only once it has loaded that item, so a
-- miner's crate of herbs never listed its prices (a player's report). Names a
-- full scan read are kept and used instead.
T.test("ah tooltip: a crate finds bundles the game hasn't loaded by names a scan read", function()
    local M = load()
    M.Store.Record("US-PvE", "2840", 30, 60, NOW)   -- Copper Bar
    M.Items.LearnName("Copper Bar", 2840)
    local rows = fillCrate(M, "Use: Fill the crate with any bundle from the following list:\n- 10 Copper Bar")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(rows[3] and rows[3].left, "Cheapest to fill")
    T.eq(rows[3].right, DaylightUI.Widgets.Money(300))
end)

T.test("ah tooltip: dash lines naming no known item add nothing", function()
    local M = load()
    T.deq(lefts(fillCrate(M, "Use: something\n- 3 made up things")), { "Use: something\n- 3 made up things" })
end)

-- A recipe's spell tooltip (a recipe linked in chat): its reagents from the
-- game's schematic, the cost added under the game's lines.
local ENCHANT = 13890
local function fillRecipe(M, spellID, schematics)
    Enum.TooltipDataType.Spell = 1
    Enum.TradeskillRecipeType = Enum.TradeskillRecipeType or { Item = 1, Enchant = 3 }
    C_TradeSkillUI = C_TradeSkillUI or {}
    C_TradeSkillUI.GetRecipeSchematic = function(id)
        local s = schematics[id]
        local slots = {}
        for i, m in ipairs(s and s.mats or {}) do
            slots[i] = { reagents = { { itemID = m[1] } }, quantityRequired = m[2], required = true, hiddenInCraftingForm = false }
        end
        return { recipeID = id, reagentSlotSchematics = slots, outputItemID = s and s.out,
                 recipeType = s and (s.out and Enum.TradeskillRecipeType.Item or Enum.TradeskillRecipeType.Enchant) }
    end
    local tip = ItemRefTooltip
    tip:ClearLines()
    tip:AddLine("Enchanting: Enchant Weapon - Recovery")
    for _, fn in ipairs(post[1] or {}) do fn(tip, { type = 1, id = spellID }) end
    return tip.__rows
end

T.test("ah tooltip: a linked enchant adds up its reagents at their cheapest", function()
    local M = load()
    M.Store.Record("US-PvE", "11176", 300, 60, NOW)    -- 3s each at the AH
    M.Store.Record("US-PvE", "2775", 500, 60, NOW)
    M.DB.Vendor()[2775] = 200                          -- a vendor sells it cheaper
    local rows = fillRecipe(M, ENCHANT, { [ENCHANT] = { mats = { { 11176, 6 }, { 2775, 4 } } } })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.deq(lefts(rows), { "Enchant cost" })
    T.eq(rows[2].right, DaylightUI.Widgets.Money(6 * 300 + 4 * 200), "the vendor's price wins when lower")
    M.Tooltip.OnSpell(ItemRefTooltip, { id = ENCHANT })
    T.eq(#ItemRefTooltip.__rows, 2, "the line goes in once")
end)

T.test("ah tooltip: a reagent with no price names itself and holds the total", function()
    local M = load()
    M.Store.Record("US-PvE", "11176", 300, 60, NOW)
    local rows = fillRecipe(M, ENCHANT, { [ENCHANT] = { mats = { { 11176, 6 }, { 2775, 4 } } } })
    T.eq(rows[2].left, "Enchant cost")
    T.eq(rows[2].right, "no price yet")
    T.truthy(rows[3].left:find("^No price yet for "), rows[3].left)
    T.eq(#rows, 3, "the priced reagent isn't named")
end)

T.test("ah tooltip: a recipe that makes an item says cost to make; a plain spell adds nothing", function()
    local M = load()
    M.Store.Record("US-PvE", "2840", 100, 60, NOW)
    local rows = fillRecipe(M, 2662, { [2662] = { out = 2852, mats = { { 2840, 3 } } } })
    T.deq(lefts(rows), { "Cost to make" })
    T.eq(rows[2].right, DaylightUI.Widgets.Money(300))
    T.deq(lefts(fillRecipe(M, 133, {})), {}, "Fireball has no reagents")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Speed: the game fills a hovered item's tooltip again every 0.2 s.

T.test("ah tooltip speed: the same item's price lines are built once, until a price or a setting changes", function()
    local M = load()
    M.Store.Record("US-PvE", tostring(HERB), 100, 60, NOW - 120)
    local keys, key = 0, M.Items.Key
    M.Items.Key = function(...) keys = keys + 1; return key(...) end
    for _ = 1, 5 do fill(link(HERB)) end
    T.eq(keys, 1, "five refills, one read")
    M.Store.Record("US-PvE", tostring(HERB), 90, 60, NOW)
    local rows = fill(link(HERB))
    T.eq(rows[2].right, DaylightUI.Widgets.Money(90), "a new price shows at once")
    local setting = M.Setting
    M.Setting = function(k) if k == "tooltipAge" then return false end return setting(k) end
    T.deq(lefts(fill(link(HERB))), { "Auction" }, "a setting shows at once")
    M.Setting = setting
    M.Items.Key = key
end)

T.test("ah tooltip speed: refilling a priced item's tooltip makes no garbage", function()
    local M = load()
    M.Store.Record("US-PvE", tostring(HERB), 100, 60, NOW - 120)
    local l = link(HERB)
    local kb = require("helpers").garbageMadeBy(function() M.Tooltip.Lines(l, false, 1) end, 200)
    T.truthy(kb < 2, "price lines: " .. kb .. " KB")
    local lines = { "Peacebloom", "Requires Level 5", "Sell Price: 1 copper" }
    kb = require("helpers").garbageMadeBy(function() M.Tooltip.FillLines(lines) end, 200)
    T.truthy(kb < 2, "no bundle lines: " .. kb .. " KB")
end)

-- Disenchant value: for a character who knows Disenchant, what a green, blue
-- or epic weapon or armor piece gives on average, at its materials' prices.

local DE = 13262
local VEST, BLADE, CLOTH = 9001, 9002, 9003
local SOUL_DUST, GREATER_ASTRAL, LARGE_GLIMMERING = 11083, 11082, 11084
local GEAR = { items = {
    [VEST] = { name = "Scouting Vest", quality = 2, level = 28, classID = 4 },
    [BLADE] = { name = "Glinting Blade", quality = 3, level = 28, classID = 2 },
    [CLOTH] = { name = "Linen Cloth", quality = 2, level = 28, classID = 7 },
    [SOUL_DUST] = { name = "Soul Dust" }, [GREATER_ASTRAL] = { name = "Greater Astral Essence" },
    [LARGE_GLIMMERING] = { name = "Large Glimmering Shard" },
} }

local function enchanter(prices)
    local M = load({ ah = GEAR })
    stub.knownSpells[DE] = true
    for id, price in pairs(prices or {}) do M.Store.Record("US-PvE", tostring(id), price, 5, NOW - 60) end
    return M
end

local ALL = { [SOUL_DUST] = 400, [GREATER_ASTRAL] = 1000, [LARGE_GLIMMERING] = 2000 }

T.test("ah tooltip: a green's disenchant value from its materials' prices", function()
    enchanter(ALL)
    -- Never seen at the AH itself (soulbound gear): the line stands alone.
    local rows = fill(link(VEST))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.deq(lefts(rows), { "Disenchant" }, "one line")
    -- 1.125 Soul Dust + 0.3 Greater Astral Essence + 0.05 Large Glimmering Shard
    T.eq(rows[2].right, DaylightUI.Widgets.Money(850))
    local INK = DaylightUI.Style.INK
    T.deq({ rows[2].color[1], rows[2].color[2], rows[2].color[3] }, { INK.TEXT[1], INK.TEXT[2], INK.TEXT[3] })
    rows = fill(link(VEST))
    T.deq(lefts(rows), { "Disenchant" }, "a refill adds it once")
end)

T.test("ah tooltip: the disenchant line sits between the auction price and its age", function()
    local M = enchanter(ALL)
    M.Store.Record("US-PvE", tostring(VEST), 5000, 1, NOW - 2 * 3600)
    T.deq(lefts(fill(link(VEST))), { "Auction", "Disenchant", "Seen 2 h ago" })
end)

T.test("ah tooltip: a blue gives its shard", function()
    enchanter(ALL)
    local rows = fill(link(BLADE))
    T.deq(lefts(rows), { "Disenchant" })
    T.eq(rows[2].right, DaylightUI.Widgets.Money(2000))
end)

T.test("ah tooltip: no disenchant line without the Disenchant spell", function()
    enchanter(ALL)
    stub.knownSpells[DE] = nil
    T.deq(lefts(fill(link(VEST))), {})
end)

T.test("ah tooltip: no disenchant line on what can't be disenchanted", function()
    enchanter(ALL)
    T.deq(lefts(fill(link(CLOTH))), {}, "a green that isn't a weapon or armor")
    T.deq(lefts(fill(link(HERB))), {}, "an item the game hasn't loaded")
end)

T.test("ah tooltip: a material with no price yet says so instead of part of the value", function()
    enchanter({ [SOUL_DUST] = 400, [GREATER_ASTRAL] = 1000 })
    local rows = fill(link(VEST))
    T.deq(lefts(rows), { "Disenchant" })
    T.eq(rows[2].right, "no price yet")
    local INK = DaylightUI.Style.INK
    T.deq({ rows[2].color[4], rows[2].color[5], rows[2].color[6] }, { INK.OFF[1], INK.OFF[2], INK.OFF[3] })
end)

T.test("ah tooltip: the disenchant line has its own switch, under the tooltip switch, and goes with Mogul", function()
    local M = enchanter(ALL)
    local setting = M.Setting
    M.Setting = function(k) if k == "tooltipDisenchant" then return false end return setting(k) end
    T.deq(lefts(fill(link(VEST))), {}, "its own switch")
    M.Setting = function(k) if k == "tooltip" then return false end return setting(k) end
    T.deq(lefts(fill(link(VEST))), {}, "the tooltip switch")
    M.Setting = setting
    T.deq(lefts(fill(link(VEST))), { "Disenchant" })
    M.mogul = true
    T.deq(lefts(fill(link(VEST))), {}, "Mogul owns the tooltip lines")
    M.mogul = nil
end)

T.test("ah tooltip: a new material price shows at once", function()
    local M = enchanter(ALL)
    fill(link(VEST))
    M.Store.Record("US-PvE", tostring(SOUL_DUST), 800, 5, NOW)
    T.eq(fill(link(VEST))[2].right, DaylightUI.Widgets.Money(1300))
end)

T.test("ah disenchant table: every classic item level has its materials", function()
    local M = load()
    local D = M.Disenchant
    T.isnil(D.Mats(2, 4, 4), "under the lowest level")
    T.isnil(D.Mats(1, 30, 4), "a white")
    T.isnil(D.Mats(5, 60, 4), "a legendary")
    T.isnil(D.Mats(2, 30, 7), "not gear")
    for level = 6, 65 do
        T.truthy(D.Mats(2, level, 4), "green armor " .. level)
        T.truthy(D.Mats(2, level, 2), "green weapon " .. level)
    end
    for level = 11, 65 do T.truthy(D.Mats(3, level, 2), "blue " .. level) end
    for level = 40, 80 do T.truthy(D.Mats(4, level, 4), "epic " .. level) end
    -- armor gives mostly dust, a weapon mostly essence
    local armor, weapon = D.Mats(2, 28, 4), D.Mats(2, 28, 2)
    T.deq({ armor[3], armor[4], armor[5], armor[6] }, { 11083, 1.125, 11082, 0.3 })
    T.deq({ weapon[3], weapon[4], weapon[5], weapon[6] }, { 11083, 0.3, 11082, 1.125 })
end)
