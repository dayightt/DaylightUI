local stub = require("stub")

-- Item counts under an item's tooltip (Bags > Bank and alts > Item counts on
-- tooltips): what this character's bank holds and what other characters
-- have, from what was saved, and this character's bags as they are now.

local function login()
    stub.Load({ bags = true, before = function()
        _G.Constants = _G.Constants or {}
        Constants.InventoryConstants = { NumBagSlots = 4, NumReagentBagSlots = 1 }
        _G.C_Container = {
            GetContainerNumSlots = function() return 0 end,
            SetItemSearch = function() end,
            GetContainerItemInfo = function() return nil end,
            GetContainerNumFreeSlots = function() return 0, 0 end,
            HasContainerItem = function() return false end,
        }
        _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    end })
    stub.RunTimers()
    return stub.bags
end

-- This character's bags as they are now: item id -> how many.
local function bags(ns, counts)
    ns.Bags.List = function() return { { id = 0 } } end
    ns.Bags.NumSlots = function() return #counts end
    ns.Items.InfoAt = function(_, slot)
        local c = counts[slot]
        return c and { hyperlink = "|Hitem:" .. c[1] .. "|h", stackCount = c[2] } or nil
    end
    ns.Saved.ForgetBags()
end

-- What this character's bank held the last time it was open.
local function bank(ns, items)
    local own = DaylightUI.DB.Character()
    own.inventory = own.inventory or {}
    local list = {}
    for i, it in ipairs(items) do list[i] = { "|Hitem:" .. it[1] .. "|h", it[2] } end
    own.inventory.bank = { { section = "bank", size = 8, items = list } }
    ns.Saved.ForgetCounts()
end

local function rows(ns, data)
    local out, addLine, addDouble = {}, GameTooltip.AddLine, GameTooltip.AddDoubleLine
    GameTooltip.AddLine = function(_, text) out[#out + 1] = { text } end
    GameTooltip.AddDoubleLine = function(_, l, r) out[#out + 1] = { l, r } end
    ns.Saved.OnTip(GameTooltip, data)
    GameTooltip.AddLine, GameTooltip.AddDoubleLine = addLine, addDouble
    return out
end

local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- A player with one character: 56 Silk Cloth in the bank, 20 in the bags, the
-- switch on, and nothing under the tooltip. The game's own tooltip never says
-- what the bank holds.
T.test("bags: an item in this character's bank shows its count with no other character", function()
    local ns = login()
    bags(ns, { { 4306, 20 } })
    bank(ns, { { 4306, 56 } })
    local r = rows(ns, { id = 4306 })
    T.truthy(#r > 0, "counts under the tooltip")
    local me = DaylightUI.DB.CharKey():match("^(.-)%-")
    T.eq(r[2][1], me)
    T.eq(plain(r[2][2]), "Bags 20 · Bank 56")
    T.eq(r[#r][1], "Total")
    T.eq(plain(r[#r][2]), "76")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags: an item only in this character's bags adds nothing", function()
    local ns = login()
    bags(ns, { { 4306, 20 } })
    bank(ns, {})
    T.eq(#rows(ns, { id = 4306 }), 0, "the bags are right there")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Every character carries a Hearthstone, so a list of alts under it says
-- nothing.
T.test("bags: the Hearthstone shows no counts even with alts carrying one", function()
    local ns = login()
    bags(ns, { { 6948, 1 } })
    bank(ns, { { 6948, 1 } })
    T.eq(#rows(ns, { id = 6948 }), 0, "no counts under the Hearthstone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- What the counts include (Bags > Bank and alts > Item counts).
local function rules(t)
    DaylightUI:Get("Bags", "viewer") -- make sure the table exists
    local v = stub.bags.module.db.viewer
    for k, val in pairs(t) do v[k] = val end
end

-- Another character on the same realm with a saved inventory.
local function alt(ns, name, bagItems, bankItems)
    local function list(items)
        local out = {}
        for i, it in ipairs(items or {}) do out[i] = { "|Hitem:" .. it[1] .. "|h", it[2] } end
        return { { section = "bags", size = 8, items = out } }
    end
    local chars = ns.Saved.Characters
    ns.Saved.Characters = function()
        local out = chars()
        out[#out + 1] = { key = name .. "-Realm", name = name, class = "MAGE",
                          inv = { bags = list(bagItems), bank = list(bankItems) } }
        return out
    end
    ns.Saved.ForgetCounts()
end

T.test("bags: with this character's bags on Always, a stack split over slots shows its total", function()
    local ns = login()
    bags(ns, { { 4306, 20 }, { 4306, 20 }, { 4306, 15 } })
    bank(ns, {})
    rules({ tipBags = "always" })
    local r = rows(ns, { id = 4306 })
    T.truthy(#r > 0, "counts under the tooltip")
    T.eq(plain(r[2][2]), "Bags 55")
    T.eq(r[#r][1], "Total")
    T.eq(plain(r[#r][2]), "55")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags: with this character's bags on Never, only the bank counts", function()
    local ns = login()
    bags(ns, { { 4306, 20 } })
    bank(ns, { { 4306, 56 } })
    rules({ tipBags = "off" })
    local r = rows(ns, { id = 4306 })
    T.eq(plain(r[2][2]), "Bank 56")
    T.eq(plain(r[#r][2]), "56")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags: this character's bank off leaves only the bags, which alone show nothing", function()
    local ns = login()
    bags(ns, { { 4306, 20 } })
    bank(ns, { { 4306, 56 } })
    rules({ tipBank = false })
    T.eq(#rows(ns, { id = 4306 }), 0, "nothing left but the bags")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags: other characters on Bank only skip an alt's bags", function()
    local ns = login()
    bags(ns, {})
    bank(ns, {})
    alt(ns, "Mule", { { 4306, 7 } }, { { 4306, 40 } })
    rules({ tipAlts = "bank" })
    local r = rows(ns, { id = 4306 })
    T.eq(r[2][1], "Mule")
    T.eq(plain(r[2][2]), "Bank 40")
    T.eq(plain(r[#r][2]), "40")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags: other characters Off and nothing else adds nothing", function()
    local ns = login()
    bags(ns, {})
    bank(ns, {})
    alt(ns, "Mule", { { 4306, 7 } }, { { 4306, 40 } })
    rules({ tipAlts = "off" })
    T.eq(#rows(ns, { id = 4306 }), 0, "the alt is left out")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bags: Total line off drops the last line only", function()
    local ns = login()
    bags(ns, { { 4306, 20 } })
    bank(ns, { { 4306, 56 } })
    rules({ tipTotal = false })
    local r = rows(ns, { id = 4306 })
    T.eq(plain(r[#r][2]), "Bags 20 · Bank 56")
    for _, row in ipairs(r) do T.truthy(row[1] ~= "Total", "no Total line") end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The counts are added in one of the item's post-calls, and the game shows
-- the tooltip after all of them. Showing it from here built the rich card
-- mid-refill, before the sell price was painted: the price drew the game's
-- way, then grew a frame later.
T.test("bags: adding the counts never shows the tooltip itself", function()
    local ns = login()
    bags(ns, { { 4306, 20 } })
    bank(ns, { { 4306, 56 } })
    GameTooltip:Show()
    local shows, show = 0, GameTooltip.Show
    GameTooltip.Show = function(self, ...) shows = shows + 1 return show(self, ...) end
    local r = rows(ns, { id = 4306 })
    GameTooltip.Show = show
    T.truthy(#r > 0, "counts under the tooltip")
    T.eq(shows, 0, "the game's own Show comes after the post-calls")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
