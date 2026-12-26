local stub = require("stub")
local PW = require("craftworld")
local NW = require("npcworld")
local AHW = require("ahworld")
local MW = require("mailworld")
local QW = require("questworld")

-- DaylightUI.API 1.2: the vendor's tiles and the profession window reported to
-- plugins (API.lua's Report.Row / Report.Event), the same way as the unit frames.

local function frame(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        local d = DaylightUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

local function recorder(API, events)
    local log = {}
    for _, ev in ipairs(events) do
        API.On(ev, function(...) log[#log + 1] = { ev, ... } end, "Tester")
    end
    return log
end

local function only(log, ev, kind)
    local out = {}
    for _, c in ipairs(log) do
        if c[1] == ev and (not kind or c[2] == kind) then out[#out + 1] = c end
    end
    return out
end

-- ---------------------------------------------------------------------
-- Shop tiles
-- ---------------------------------------------------------------------

T.test("api windows: a vendor's tiles are made, found, told apart and styled", function()
    stub.Load({ before = NW.world({}) })
    local API = DaylightUI.API
    T.eq(API.minor, 33)
    local log = recorder(API, { "FrameMade", "FrameUnitChanged", "FrameRemoved", "FrameStyled" })
    NW.Merchant()
    frame(30)
    local made = only(log, "FrameMade", "shoptile")
    T.eq(#made, #NW.Goods(), "one per item on the shelf")
    T.eq(made[1][4], "buy:1")
    T.eq(made[1][5], false, "a real shop")
    local tile = API.GetShopTile("buy", 1)
    T.eq(tile, made[1][3])
    local tab, index, _, link = API.ShopItem(tile)
    T.eq(tab, "buy"); T.eq(index, 1)
    T.truthy(type(link) == "string" and link:find("Refreshing Spring Water", 1, true))
    T.eq(API.GetPart(tile, "name"):GetText(), "Refreshing Spring Water")
    T.truthy(API.GetPart(tile, "icon"), "the icon")
    T.isnil(API.GetPart(tile, "price"), "only the named parts")
    T.truthy(API.Attach(tile), "a holder on a tile")
    T.truthy(#only(log, "FrameStyled", "shoptile") >= #made, "styled after the fill")

    -- Bags or money change: the shelf refills and each tile is styled again, nothing remade.
    local styled = #only(log, "FrameStyled", "shoptile")
    stub.FireEvent("BAG_UPDATE_DELAYED")
    frame(3)
    T.truthy(#only(log, "FrameStyled", "shoptile") > styled, "a refill paints again")
    T.eq(#only(log, "FrameMade", "shoptile"), #made, "no tile made twice")

    -- A search leaves one, and the others let their items go.
    local page = stub.npc.Window.frame.pages.shop
    page.search:SetText("Tough Jerky")
    frame(3)
    local removed = only(log, "FrameRemoved", "shoptile")
    T.truthy(#removed >= #made - 1, "the hidden tiles let go")
    local jerky = API.GetShopTile("buy", 2)
    T.truthy(jerky, "the one left is found")
    T.eq(API.GetPart(jerky, "name"):GetText(), "Tough Jerky")
    T.isnil(API.GetShopTile("buy", 1), "a hidden one isn't")

    -- Goodbye: every tile lets go.
    stub.FireEvent("MERCHANT_CLOSED")
    frame(30)
    T.isnil(API.GetShopTile("buy", 2), "closed")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: another vendor's item at the same spot is a new occupant", function()
    stub.Load({ before = NW.world({}) })
    local API = DaylightUI.API
    NW.Merchant()
    frame(30)
    local log = recorder(API, { "FrameUnitChanged" })
    local tile = API.GetShopTile("buy", 1)
    local was = select(3, API.ShopItem(tile))
    -- The same window, the shelf read again with other goods.
    NW.Merchant({ items = { { name = "Mageweave Cloth", price = 50 }, { name = "Tough Jerky", price = 25, stack = 5 } } })
    frame(30)
    local now = API.GetShopTile("buy", 1)
    T.eq(API.GetPart(now, "name"):GetText(), "Mageweave Cloth")
    if was ~= select(3, API.ShopItem(now)) and now == tile then
        T.truthy(#only(log, "FrameUnitChanged", "shoptile") >= 1, "told it holds something else")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: shop tile calls refuse what isn't a tile", function()
    stub.Load({ before = NW.world({}) })
    local API = DaylightUI.API
    T.isnil(API.GetShopTile("sell", 1))
    T.isnil(API.GetShopTile("buy", "1"))
    T.isnil(API.ShopItem(CreateFrame("Frame")))
    T.isnil(API.GetPart(CreateFrame("Frame"), "icon"))
    T.isnil(API.GetPart(nil, "icon"))
end)

-- ---------------------------------------------------------------------
-- The profession window
-- ---------------------------------------------------------------------

T.test("api windows: the profession window tells open, profession, recipe and close", function()
    stub.Load({ before = PW.world({}) })
    local API = DaylightUI.API
    local log = recorder(API, { "CraftShown", "CraftHidden", "CraftProfessionChanged", "CraftRecipeSelected" })
    T.isnil(API.GetCraftProfession(), "shut")
    PW.Open(197)
    frame(20)
    local order = {}
    for _, c in ipairs(log) do order[#order + 1] = c[1] end
    T.eq(table.concat(order, ","), "CraftShown,CraftProfessionChanged,CraftRecipeSelected")
    T.eq(log[2][2], 197, "the skill line")
    T.eq(type(log[3][2]), "number", "the first recipe picked")
    local line, name = API.GetCraftProfession()
    T.eq(line, 197); T.eq(name, "Tailoring")

    -- A pick from outside: lit, and reported once.
    T.eq(API.SelectCraftRecipe(103), true)
    frame(3)
    local sel = only(log, "CraftRecipeSelected")
    T.eq(sel[#sel][2], 103)
    T.eq(stub.craft.Window.Picked(), 103)
    T.eq(API.SelectCraftRecipe(103), true, "again: still picked")
    T.eq(#only(log, "CraftRecipeSelected"), #sel, "and not told twice")
    T.eq(API.SelectCraftRecipe(105), false, "not learned")
    T.eq(API.SelectCraftRecipe(999), false, "not there")
    T.eq(API.SelectCraftRecipe("103"), false)

    -- Another profession.
    PW.Open(185)
    frame(20)
    local prof = only(log, "CraftProfessionChanged")
    T.eq(prof[#prof][2], 185)

    PW.Close()
    frame(20)
    T.eq(#only(log, "CraftHidden"), 1)
    T.isnil(API.GetCraftProfession())
    T.eq(API.SelectCraftRecipe(103), false, "shut")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: recipe lines are frames of their own, by recipe id", function()
    stub.Load({ before = PW.world({}) })
    local API = DaylightUI.API
    local log = recorder(API, { "FrameMade", "FrameRemoved", "FrameStyled" })
    PW.Open(197)
    frame(20)
    local made = only(log, "FrameMade", "craftrow")
    T.eq(#made, 4, "the learned recipes")
    local row = API.GetCraftRow(102)
    T.truthy(row, "found by its recipe")
    T.eq(row, stub.craft.List.lines[102])
    T.eq(API.GetPart(row, "name"):GetText(), "Bolt of Silk Cloth")
    T.truthy(API.Attach(row), "a holder on a line")
    T.truthy(#only(log, "FrameStyled", "craftrow") >= 4)
    -- A search: the hidden lines let go.
    stub.craft.List.Search("linen")
    frame(3)
    T.isnil(API.GetCraftRow(101), "hidden by the search")
    T.truthy(API.GetCraftRow(104))
    PW.Close()
    frame(20)
    T.isnil(API.GetCraftRow(104), "closed: none")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: making tells start, each one made, and stop", function()
    stub.Load({ before = PW.world({}) })
    local API = DaylightUI.API
    local log = recorder(API, { "CraftStarted", "CraftMade", "CraftStopped" })
    PW.Open(197)
    frame(20)
    API.SelectCraftRecipe(102)
    frame(3)
    local ns = stub.craft
    ns.Make.SetAmount(2)
    ns.Make.foot.buttons[1]:Click()
    PW.Cast()
    frame(2)
    PW.Cast()
    frame(5)
    local order = {}
    for _, c in ipairs(log) do order[#order + 1] = table.concat({ c[1], tostring(c[2]), tostring(c[3]), tostring(c[4]) }, ":") end
    T.eq(table.concat(order, ","), "CraftStarted:102:2:nil,CraftMade:102:1:2,CraftMade:102:2:2,CraftStopped:102:2:2")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: a docked pane opens and closes with the window, and the game makes room", function()
    stub.Load({ before = PW.world({}) })
    local API = DaylightUI.API
    local me = API.For("PaneTester")
    local pane = me.AttachCraftPane(200)
    T.truthy(pane, "a pane")
    T.eq(me.AttachCraftPane(220), pane, "one per plugin")
    T.isnil(me.AttachCraftPane(0))
    local f = stub.craft.Window.frame
    T.eq(pane:GetParent(), f, "on the window")
    T.eq(pane:GetWidth(), 220, "the new width")
    local other = API.For("Second").AttachCraftPane(100)
    local _, rel = other:GetPoint(1)
    T.eq(rel, pane, "the next one docks beside the first")
    T.eq(stub.craft.Window.PanesWidth(), 2 * stub.craft.Window.PANE_GAP + 320)
    PW.Open(197)
    frame(20)
    T.eq(pane:IsVisible(), true, "open with the window")
    PW.Close()
    frame(20)
    T.eq(pane:IsVisible(), false, "gone with it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: a pane asked for with the window switched off never shows", function()
    stub.Load({ before = PW.world({ enabled = false }) })
    local pane = DaylightUI.API.For("PaneTester").AttachCraftPane(200)
    if pane then T.eq(pane:IsVisible(), false) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ---------------------------------------------------------------------
-- Options: the font row
-- ---------------------------------------------------------------------

T.test("api windows: a plugin's font row lands, saves a key, and API.FontFile reads it", function()
    stub.Load({ login = false })
    local DUI = DaylightUI
    local API = DUI.API
    DUI.RegisterPlugin("FontPlugin", { needs = { 1, 2 } })
    DUI:RegisterModule("FontPlugin", { label = "Font Plugin", defaults = { font = "general" } })
    local row = API.FontRow("font", "Font", "The font of its window.")
    T.eq(row.type, "dropdown")
    T.eq(row.preview, "font")
    T.isnil(API.FontRow(nil, "Font"))
    API.For("FontPlugin").AddOptionsGroup("appearance", { label = "Font Plugin", items = { row } })
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    local page, card = DUI.Options.GetPage("FontPlugin.added")
    for _, g in ipairs(page.groups) do if string.find(g.label, "Font Plugin", 1, true) then card = g end end
    T.truthy(card, "landed")
    T.eq(#card.items, 1, "not left out")
    T.eq(API.FontFile(API.GetSetting("FontPlugin", "font")), DUI.Style.FONT, "general = the player's font")
    DUI.Options.Set(page, card.items[1], "expressway")
    T.eq(API.GetSetting("FontPlugin", "font"), "expressway")
    T.eq(API.FontFile("expressway"), DUI.Style.FontFileOf("expressway"))
    T.eq(API.FontFile(nil), DUI.Style.FONT)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ---------------------------------------------------------------------
-- Paint (1.3) on the vendor's tiles and the recipe lines
-- ---------------------------------------------------------------------

T.test("api windows: a painter on the vendor's tiles runs after each fill, with icon and name", function()
    stub.Load({ before = NW.world({}) })
    local API = DaylightUI.API
    local got = {}
    API.For("Neon").Paint("shoptile", function(tile, parts, info)
        got[#got + 1] = { tile, parts, info }
        parts.name:SetTextColor(1, 0, 1)
    end)
    NW.Merchant()
    frame(30)
    T.truthy(#got >= #NW.Goods(), "each tile")
    local last = got[#got]
    T.truthy(last[2].icon and last[2].name, "its pieces")
    T.eq(type(last[3]), "table", "what it holds")
    local n = #got
    stub.FireEvent("BAG_UPDATE_DELAYED")
    frame(3)
    T.truthy(#got > n, "again after a refill")
    local tile = API.GetShopTile("buy", 1)
    T.eq(API.GetPart(tile, "name"):GetTextColor(), 1, "the plugin's color on top")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: a painter on the recipe lines runs as the list fills", function()
    stub.Load({ before = PW.world({}) })
    local API = DaylightUI.API
    local ids = {}
    API.For("Neon").Paint("craftrow", function(row, parts, info) ids[#ids + 1] = info end)
    PW.Open(197)
    frame(20)
    T.truthy(#ids >= 4, "each learned recipe")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ---------------------------------------------------------------------
-- Item rows and tiles (1.31): the Auction House, the mailbox, quest items and
-- the picked recipe's result. All are reused as their list changes.
-- ---------------------------------------------------------------------

local ITEM_EVENTS = { "FrameMade", "FrameUnitChanged", "FrameRemoved", "FrameStyled" }

-- What's on show: unit -> frame, and how many. No unit may be held twice.
local function held(kind)
    local out, n = {}, 0
    for f, unit in DaylightUI.API.Frames(kind) do
        T.isnil(out[unit], "one frame a unit: " .. tostring(unit))
        T.truthy(f:IsVisible(), kind .. " " .. tostring(unit) .. " is on show")
        out[unit], n = f, n + 1
    end
    return out, n
end

local function words(f)
    return (stub.Text(DaylightUI.API.GetPart(f, "name")):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end

local function wipeLog(log) for i = #log, 1, -1 do log[i] = nil end end

-- Counts what Daylight UI works out for plugins.
local function countHolds()
    local R, n = DaylightUI.APIReport, { 0 }
    local orig = R.Holds
    R.Holds = function(...) n[1] = n[1] + 1; return orig(...) end
    return n, function() R.Holds = orig end
end

local LINEN, SILK, ICECAP, SWORD = 2589, 4306, 13467, 2207

-- The mailbox.

local LETTERS = {
    { sender = "Brannoc Ironhide", subject = "Ore money", money = 15000 },
    { sender = "Thaxton Ashby", subject = "Cloth", items = { { name = "Linen Cloth", itemID = LINEN, count = 20 } } },
    { sender = "Mira Vale", subject = "Two things", body = "Here you go.",
      items = { { name = "Silk Cloth", itemID = SILK, count = 5 }, { name = "Icecap", itemID = ICECAP, count = 2 } } },
}

local function openMail(letters)
    stub.Load({ before = MW.world({ letters = letters or LETTERS }) })
    return stub.mail
end

T.test("api windows: the inbox's letters with items are rows, by the letter's index", function()
    local ns = openMail()
    local API = DaylightUI.API
    local log = recorder(API, ITEM_EVENTS)
    MW.Open()
    frame(20)
    local rows, n = held("mailrow")
    T.eq(n, 2, "the one with only gold holds no item")
    T.eq(words(rows[2]), "Cloth"); T.eq(words(rows[3]), "Two things")
    T.truthy(API.Attach(rows[2]) and API.GetPart(rows[2], "icon"))
    T.truthy(#only(log, "FrameStyled", "mailrow") >= 2)

    -- A search leaves one: its index is still the game's.
    ns.Inbox.Search("two things")
    frame(3)
    local left, one = held("mailrow")
    T.eq(one, 1); T.eq(words(left[3]), "Two things")
    ns.Inbox.Search("")
    frame(3)

    -- The first letter goes: the rest move up one.
    wipeLog(log)
    table.remove(MW.Inbox(), 1)
    stub.FireEvent("MAIL_INBOX_UPDATE")
    frame(20)
    local moved, two = held("mailrow")
    T.eq(two, 2)
    T.eq(words(moved[1]), "Cloth"); T.eq(words(moved[2]), "Two things")
    T.truthy(#only(log, "FrameUnitChanged", "mailrow") >= 1, "told the new index")

    -- The letter at an index goes and another takes its place: told, though the
    -- index on that row is the same.
    wipeLog(log)
    table.remove(MW.Inbox(), 1)
    stub.FireEvent("MAIL_INBOX_UPDATE")
    frame(20)
    local last, only1 = held("mailrow")
    T.eq(only1, 1); T.eq(words(last[1]), "Two things")
    T.truthy(#only(log, "FrameUnitChanged", "mailrow") + #only(log, "FrameMade", "mailrow") >= 1, "a new letter at index 1")

    MW.Leave()
    frame(40)
    T.eq(select(2, held("mailrow")), 0, "shut: none")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: the open letter's items are tiles, by letter and attachment", function()
    local ns = openMail()
    local API = DaylightUI.API
    local log = recorder(API, ITEM_EVENTS)
    MW.Open()
    frame(20)
    ns.Inbox.Pick(3)
    frame(5)
    local tiles, n = held("mailitem")
    T.eq(n, 2, "its items, not its text")
    T.eq(words(tiles["3:1"]), "Silk Cloth"); T.eq(words(tiles["3:2"]), "Icecap")
    T.truthy(API.Attach(tiles["3:1"]) and API.GetPart(tiles["3:1"], "icon"))
    -- Another letter, then one with no item.
    ns.Inbox.Pick(2)
    frame(5)
    local other, one = held("mailitem")
    T.eq(one, 1); T.eq(words(other["2:1"]), "Linen Cloth")
    wipeLog(log)
    ns.Inbox.Pick(1)
    frame(5)
    T.eq(select(2, held("mailitem")), 0, "only gold in it")
    T.eq(#only(log, "FrameRemoved", "mailitem"), 1, "the tile let go")
    -- An item taken out moves the next one up.
    ns.Inbox.Pick(3)
    frame(5)
    table.remove(MW.Inbox()[3].items, 1)
    stub.FireEvent("MAIL_INBOX_UPDATE")
    frame(20)
    local after, m = held("mailitem")
    T.eq(m, 1); T.eq(words(after["3:1"]), "Icecap")
    MW.Leave()
    frame(40)
    T.eq(select(2, held("mailitem")), 0, "shut: none")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: the Send tab's items are tiles, by send slot", function()
    local ns = openMail()
    local API = DaylightUI.API
    local log = recorder(API, ITEM_EVENTS)
    MW.Open()
    frame(20)
    ns.Window.ShowTab("send")
    frame(10)
    T.eq(select(2, held("senditem")), 0, "the empty slot isn't one")
    local function attach(name, id)
        MW.Cursor({ name = name, itemID = id, count = 1 })
        ClickSendMailItemButton()
        frame(3)
    end
    attach("Linen Cloth", LINEN)
    attach("Icecap", ICECAP)
    local tiles, n = held("senditem")
    T.eq(n, 2)
    T.eq(words(tiles[1]), "Linen Cloth"); T.eq(words(tiles[2]), "Icecap")
    T.truthy(API.Attach(tiles[1]) and API.GetPart(tiles[1], "icon"))
    -- The first one taken back: the second is drawn in its place, its slot kept.
    wipeLog(log)
    ClickSendMailItemButton(1, true)
    frame(3)
    local left, one = held("senditem")
    T.eq(one, 1); T.eq(words(left[2]), "Icecap")
    T.truthy(#only(log, "FrameRemoved", "senditem") >= 1)
    ns.Window.ShowTab("inbox")
    frame(20)
    T.eq(select(2, held("senditem")), 0, "another tab: none")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Quest items.

T.test("api windows: a quest page's items are tiles in the NPC window, with their quest, type and index", function()
    stub.Load({ before = NW.world({}) })
    local API = DaylightUI.API
    local log = recorder(API, ITEM_EVENTS)
    NW.Quest("DETAIL", NW.Candles({ rewards = { { name = "Candle Stub", quality = 1, itemID = 772 } } }))
    frame(20)
    local tiles, n = held("questitem")
    T.eq(n, 4, "three to pick from, one given; not the money or experience")
    local tile = tiles["60:choice:2"]
    T.eq(words(tile), "Herbalist's Band")
    local questID, what, index, link = API.QuestItem(tile)
    T.eq(questID, 60); T.eq(what, "choice"); T.eq(index, 2)
    T.truthy(type(link) == "string" and link:find("Herbalist's Band", 1, true), tostring(link))
    T.eq(select(2, API.QuestItem(tiles["60:reward:1"])), "reward")
    T.truthy(API.Attach(tile) and API.GetPart(tile, "icon"))

    -- What it asks for, on the page before handing in.
    wipeLog(log)
    NW.Quest("PROGRESS", NW.Candles())
    frame(20)
    local asked, one = held("questitem")
    T.eq(one, 1)
    T.eq(select(2, API.QuestItem(asked["60:required:1"])), "required")
    T.truthy(#only(log, "FrameRemoved", "questitem") >= 3, "the others let go")

    -- Another quest's items in the same places.
    NW.Quest("COMPLETE", NW.Candles({ questID = 61, choices = { { name = "Mine Blade", quality = 1 } } }))
    frame(20)
    local other, m = held("questitem")
    T.eq(m, 1)
    T.eq(API.QuestItem(other["61:choice:1"]), 61)
    T.eq(words(other["61:choice:1"]), "Mine Blade")
    stub.npc.Window.Close()
    frame(40)
    T.eq(select(2, held("questitem")), 0, "shut: none")
    T.isnil(API.QuestItem(tile)); T.isnil(API.QuestItem(UIParent)); T.isnil(API.QuestItem(nil))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: the quest log's reward items are the same kind", function()
    local quests = {
        QW.quest(1, "Princess Must Die!", { zone = "Elwynn Forest", level = 10, xp = 840,
            rewards = { { name = "Stonefield Wrap", icon = 1, count = 1, quality = 2, itemID = 101 } },
            choices = { { name = "Farmhand Gloves", icon = 2, count = 1, quality = 2, itemID = 102 } } }),
        QW.quest(2, "Kobold Candles", { zone = "Elwynn Forest", level = 7 }),
    }
    stub.Load({ quests = true, before = QW.world({ quests = quests, zone = "Elwynn Forest", map = true }) })
    local API, J = DaylightUI.API, stub.quests.Journal
    recorder(API, ITEM_EVENTS)
    QW.ShowLog(true)
    stub.RunTimers()
    local function pick(id)
        for _, p in ipairs(J.frame.list.stack.pieces) do
            if p.quest and p.quest.id == id then p:Click(); frame(3); return end
        end
        error("no quest " .. id)
    end
    T.eq(select(2, held("questitem")), 0, "the list has none")
    pick(1)
    local tiles, n = held("questitem")
    T.eq(n, 2)
    T.eq(words(tiles["1:reward:1"]), "Stonefield Wrap"); T.eq(words(tiles["1:choice:1"]), "Farmhand Gloves")
    local questID, what, index = API.QuestItem(tiles["1:choice:1"])
    T.eq(questID, 1); T.eq(what, "choice"); T.eq(index, 1)
    QW.ShowLog(false)
    frame(3)
    T.eq(select(2, held("questitem")), 0, "the map shut: none")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The picked recipe's result.

T.test("api windows: the picked recipe's result is a frame, by recipe id", function()
    local profs = PW.Sample()
    profs[1].recipes[3].enchant = true   -- 103: makes no item
    stub.Load({ before = PW.world({ profs = profs }) })
    local API = DaylightUI.API
    local log = recorder(API, ITEM_EVENTS)
    PW.Open(197)
    frame(20)
    API.SelectCraftRecipe(102)
    frame(3)
    local res, n = held("craftresult")
    T.eq(n, 1, "its line, not the materials")
    T.eq(words(res[102]), "Bolt of Silk Cloth")
    T.truthy(API.Attach(res[102]) and API.GetPart(res[102], "icon"))
    wipeLog(log)
    API.SelectCraftRecipe(104)
    frame(3)
    local other, m = held("craftresult")
    T.eq(m, 1); T.eq(words(other[104]), "Bolt of Linen Cloth")
    T.truthy(#only(log, "FrameStyled", "craftresult") >= 1)
    API.SelectCraftRecipe(103)
    frame(3)
    T.eq(select(2, held("craftresult")), 0, "an enchant makes no item")
    API.SelectCraftRecipe(102)
    frame(3)
    PW.Close()
    frame(20)
    T.eq(select(2, held("craftresult")), 0, "shut: none")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: with no addon listening nothing is worked out; the first one gets what's on show", function()
    local ns = openMail()
    local holds, back = countHolds()
    MW.Open()
    frame(20)
    ns.Inbox.Pick(3)
    frame(5)
    T.eq(holds[1], 0, "nobody listens")
    local log = recorder(DaylightUI.API, { "FrameMade" })
    back()
    T.eq(#only(log, "FrameMade", "mailrow"), 2, "told what's there")
    T.eq(#only(log, "FrameMade", "mailitem"), 2)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: a painter on one item kind runs on what's on show, each fill, and wakes no other kind", function()
    local ns = openMail()
    local API = DaylightUI.API
    MW.Open()
    frame(20)
    ns.Inbox.Pick(3)
    frame(5)
    local got = {}
    API.For("Neon").Paint("mailitem", function(tile, parts, info)
        got[#got + 1] = info
        parts.name:SetTextColor(1, 0, 1)
    end)
    T.eq(#got, 2, "at once, both tiles")
    T.eq(type(got[1]), "table"); T.eq(got[1].letter, 3)
    local log = {}
    local R = DaylightUI.APIReport
    local orig = R.Holds
    R.Holds = function(kind, ...) log[kind] = true; return orig(kind, ...) end
    stub.FireEvent("MAIL_INBOX_UPDATE")
    frame(20)
    R.Holds = orig
    T.truthy(#got > 2, "again after a fill")
    T.truthy(log.mailitem); T.isnil(log.mailrow, "no one asked for the letters")
    local tile = held("mailitem")["3:1"]
    T.eq((API.GetPart(tile, "name"):GetTextColor()), 1, "the plugin's color on top")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: an addon's error on an item row leaves the window and the other addons working", function()
    local ns = openMail()
    local API = DaylightUI.API
    API.On("FrameStyled", function(kind) if kind == "mailrow" then error("plugin bug") end end, "Broken")
    local good = 0
    API.On("FrameStyled", function(kind) if kind == "mailrow" then good = good + 1 end end, "Good")
    MW.Open()
    frame(20)
    T.truthy(good >= 2, "the other addon hears both")
    T.eq(select(2, held("mailrow")), 2)
    ns.Inbox.Pick(3)
    frame(5)
    T.eq(select(2, held("mailitem")), 2, "the letter opened")
end)

-- The Auction House, last: its fake game replaces more of the client than the others'.

-- The game's AuctionHouseFrame, loaded and shown the way the game does it.
local function gameAH()
    _G.AuctionHouseFrame, _G.DaylightMogul = nil, nil
    -- The fake mailbox's purse outlives its world and has no mail state to read here.
    _G.GetMoney = function() return 0 end
    local w = CreateFrame("Frame")
    w:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
    w:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
    w:SetScript("OnEvent", function(_, event, kind)
        if kind ~= AHW.AUCTIONEER then return end
        local f = rawget(_G, "AuctionHouseFrame")
        if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
            if not f then
                f = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
                f.CloseButton = CreateFrame("Button", nil, f)
                f:Hide()
                f:SetScript("OnHide", function() C_AuctionHouse.CloseAuctionHouse() end)
                stub.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
            end
            f:Show()
        elseif f then
            f:Hide()
        end
    end)
end

local ITEM_NAMES = { [LINEN] = "Linen Cloth", [SILK] = "Silk Cloth", [ICECAP] = "Icecap", [SWORD] = "Ridge Cleaver" }

local function openAH()
    local _, A = AHW.Load({
        auctions = {
            { itemID = LINEN, name = "Linen Cloth", count = 60, buyout = 60 * 105, mine = true },
            { itemID = LINEN, name = "Linen Cloth", count = 40, buyout = 40 * 100 },
            { itemID = SILK, name = "Silk Cloth", count = 20, buyout = 20 * 50, mine = true },
            { itemID = SILK, name = "Silk Cloth", count = 200, buyout = 200 * 40 },
            { itemID = ICECAP, name = "Icecap", count = 10, buyout = 10 * 300, mine = true, sold = true },
            { itemID = SWORD, name = "Ridge Cleaver", count = 1, buyout = 7000, classID = 2 },
        },
        commodities = { [LINEN] = true, [SILK] = true, [ICECAP] = true },
    }, { before = gameAH })
    A.Replicate.SETTLE, A.Replicate.EMPTY_WAIT = 0, 0
    A.Store.MarkOffered("US-PvE")   -- no first-visit card over the rows
    AHW.Open()
    AHW.Frame()
    frame(2)
    return A
end

-- Every row handed to plugins shows the item its lookup says.
local function rowsMatch(pageName)
    local rows, n = held("auctionrow")
    for unit, f in pairs(rows) do
        local page, key, itemID, auctionID = DaylightUI.API.AuctionItem(f)
        T.eq(page, pageName)
        T.eq(type(key) == "table" and key.itemID, itemID, "the item key's item")
        T.eq(words(f), ITEM_NAMES[itemID], "the row's own name: " .. unit)
        if pageName == "mine" then T.eq(unit, "mine:" .. tostring(auctionID)) else T.isnil(auctionID) end
    end
    return rows, n
end

local function settleAH()
    for _ = 1, 3 do AHW.Settle(); frame(12) end
end

T.test("api windows: My auctions' rows follow the filter, a scroll and the window", function()
    local A = openAH()
    local API = DaylightUI.API
    local log = recorder(API, ITEM_EVENTS)
    A.Window.ShowTab("auctions")
    local page = A.Window.frame.pages.auctions
    page.table.view:SetSize(900, 400)
    page.table:Layout()
    AHW.Advance(30)
    settleAH()
    local rows, n = rowsMatch("mine")
    T.eq(n, 3, "one a row, none for the reason under the picked one")
    T.truthy(#only(log, "FrameStyled", "auctionrow") >= 3, "after the fill")
    local _, any = next(rows)
    T.truthy(API.Attach(any), "a holder on a row")
    T.truthy(API.GetPart(any, "icon"), "its icon")
    -- The key is a copy: a plugin can't change the window's own.
    local _, key = API.AuctionItem(any)
    key.itemID = 1
    rowsMatch("mine")

    -- A filter: the rows left out let go, the one left is right.
    wipeLog(log)
    page.chips.sold:Click()
    settleAH()
    local left, one = rowsMatch("mine")
    T.eq(one, 1)
    local _, sold = next(left)
    T.eq(select(3, API.AuctionItem(sold)), ICECAP)
    T.truthy(#only(log, "FrameRemoved", "auctionrow") >= 2, "the hidden rows let go")

    -- A view one row high: scrolling reuses the rows for other auctions.
    page.chips.all:Click()
    settleAH()
    page.table.view:SetSize(900, page.table:RowHeight(1) - 1)
    page.table:Scroll(0)
    local _, few = rowsMatch("mine")
    T.eq(few, 1, "only what's in view")
    local first = next((held("auctionrow")))
    page.table:Scroll(100000)
    local _, atEnd = rowsMatch("mine")
    T.eq(atEnd, 1)
    T.truthy(next((held("auctionrow"))) ~= first, "another auction in it")

    AHW.Close()
    frame(30)
    T.eq(select(2, held("auctionrow")), 0, "shut: none")
    T.isnil(API.AuctionItem(any), "and nothing to look up")
    T.isnil(API.AuctionItem(UIParent)); T.isnil(API.AuctionItem(nil)); T.isnil(API.AuctionItem("row"))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api windows: the Buy tab's rows follow a search and a sort", function()
    local A = openAH()
    local log = recorder(DaylightUI.API, ITEM_EVENTS)
    local page = A.Window.frame.pages.buy
    page.right:SetSize(709, 563)
    page.table.view:SetSize(677, 400)
    page.table:Layout()
    local function search(text)
        page.box:SetText(text)
        page.box:GetScript("OnEnterPressed")(page.box)
        settleAH()
    end
    search("cloth")
    local rows, n = rowsMatch("buy")
    T.eq(n, 2)
    T.truthy(#only(log, "FrameStyled", "auctionrow") >= 2)
    -- Sorted the other way: the same two, each still saying its own item.
    local silk
    for unit, f in pairs(rows) do if select(3, DaylightUI.API.AuctionItem(f)) == SILK then silk = unit end end
    wipeLog(log)
    page.table.head.cells.unit:Click()
    settleAH()
    local again, m = rowsMatch("buy")
    T.eq(m, 2)
    T.eq(select(3, DaylightUI.API.AuctionItem(again[silk])), SILK)
    T.truthy(#only(log, "FrameStyled", "auctionrow") >= 2, "styled again, a mark can follow")
    search("ridge")
    local _, one = rowsMatch("buy")
    T.eq(one, 1, "another search")
    search("nothing by this name")
    T.eq(select(2, held("auctionrow")), 0, "nothing found: none")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
