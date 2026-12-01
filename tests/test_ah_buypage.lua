local AHW = require("ahworld")
local stub = require("stub")

-- The Buy tab (DaylightUI_AuctionHouse/BuyPage.lua) on the fake auction
-- house, in the window as the game opens it: a search fills one row per item
-- cheapest first, a category browses, a picked commodity opens its price steps
-- and buys in the game's two clicks, gear in one, a price far over usual asks
-- once more, favorites and recent searches are saved, suggestions come from
-- the items seen, and the first-visit card moves the panes down.

local RKEY = "US-PvE"
local RUNECLOTH, BOLT, HELM, SWORD = 14047, 14048, 20001, 2207
local PATTERN_HIGH, PATTERN_LOW = 14468, 4292
local DAY = 86400

-- The game's AuctionHouseFrame as the game drives it (test_ah_window's).
local function gameAH()
    local world = CreateFrame("Frame")
    world:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
    world:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
    world:SetScript("OnEvent", function(_, event, kind)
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

-- The game's categories in the shape of Blizzard_AuctionData.lua: a parent's
-- filters hold its children's (AddFilter passes each up).
local function fakeCategories()
    local function f(c, s, i) return { classID = c, subClassID = s, inventoryType = i } end
    _G.TOKEN_FILTER_LABEL = "WoW Token"
    _G.AuctionCategories = {
        { name = "Weapons", filters = { f(2, 7) }, subCategories = { { name = "Swords", filters = { f(2, 7) } } } },
        { name = "Armor", filters = { f(4, 4, 1) }, subCategories = {
            { name = "Plate", filters = { f(4, 4, 1) } } } },
        { name = "Trade Goods", filters = { f(7, 5) }, subCategories = {
            { name = "Cloth", filters = { f(7, 5) } } } },
        { name = "Recipes", filters = { f(9) }, subCategories = {
            { name = "Tailoring", filters = { f(9, 2) } } } },
        { name = "WoW Token", filters = {} },
    }
end

-- The mockup's Runecloth (60 at 1g 05s, 200 at 1g 18s, 340 at 1g 40s), a
-- bolt, a helm at 311% of usual, two swords.
local function auctions()
    return {
        { itemID = RUNECLOTH, name = "Runecloth", count = 60, buyout = 60 * 10500, level = 50, classID = 7, subClassID = 5 },
        { itemID = RUNECLOTH, name = "Runecloth", count = 200, buyout = 200 * 11800, level = 50, classID = 7, subClassID = 5 },
        { itemID = RUNECLOTH, name = "Runecloth", count = 340, buyout = 340 * 14000, level = 50, classID = 7, subClassID = 5 },
        { itemID = BOLT, name = "Bolt of Runecloth", count = 80, buyout = 80 * 65000, level = 55, classID = 7, subClassID = 5 },
        { itemID = HELM, name = "Lionheart Helm", count = 1, buyout = 420000, quality = 4, level = 60, itemLevel = 65,
          classID = 4, subClassID = 4, inventoryType = 1, owner = "Brann" },
        { itemID = SWORD, name = "Short Sword", count = 1, buyout = 9000, quality = 2, level = 10,
          classID = 2, subClassID = 7, owner = "Brann" },
        { itemID = SWORD, name = "Short Sword", count = 1, buyout = 12000, quality = 2, level = 10,
          classID = 2, subClassID = 7, owner = "Mira" },
    }
end

local function seed(A, key, unit, days)
    local now = A.Game.Now()
    for d = 1, days do A.Store.Record(RKEY, key, unit, 1, now - d * DAY) end
end

-- One frame of the world: timers, then the follower's look.
local function frame(n)
    for _ = 1, n or 1 do
        AHW.Frame()
        DaylightUI.Win.Followers.Tick()
    end
end

-- The tween driver run for `s` seconds (glides, fades).
local function tween(A, s)
    local d = DaylightUI.Motion.Driver()
    if d then stub.RunOnUpdate(d, s or 1) end
end

-- opts.offer: leave the first-visit card wanted (no full scan, not offered).
local function load(opts)
    opts = opts or {}
    local spec = { auctions = opts.auctions or auctions(), commodities = { [RUNECLOTH] = true, [BOLT] = true },
        favorites = opts.favorites }
    for k, v in pairs(opts.spec or {}) do spec[k] = v end
    local _, A = AHW.Load(spec, {
        prices = opts.prices,
        before = function()
            _G.AuctionHouseFrame = nil
            gameAH()
            fakeCategories()
            if opts.guid then _G.UnitGUID = function(u) if u == "player" then return opts.guid end end end
        end,
    })
    A.Replicate.SETTLE, A.Replicate.EMPTY_WAIT = 0, 0
    seed(A, tostring(RUNECLOTH), 16200, 10)   -- usual 1g 62s
    seed(A, tostring(HELM), 135000, 6)
    seed(A, tostring(SWORD), 10000, 6)
    if not opts.offer then A.Store.MarkOffered(RKEY) end
    AHW.Open()
    frame()
    local page = A.Window.frame.pages.buy
    -- The fake game doesn't lay frames out from their anchors: the sizes the
    -- client gives the right pane and the table's view (960 x 563 page).
    page.right:SetSize(709, 563)
    page.table.view:SetSize(677, 563 - A.BuyPage.TABLE_TOP - DaylightUI.Widgets.COLUMN_H - 2 - A.BuyPage.FOOT)
    page.table:Layout()
    return A, page
end

local function plain(text)
    return ((text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end
local function textOf(fs) return plain(stub.Text(fs) or "") end

local function enter(box, text)
    box:SetText(text)
    box:GetScript("OnEnterPressed")(box)
end

local function quiet()
    AHW.Advance(5)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end

local function kinds(t)
    local out = {}
    for i, r in ipairs(t.rows) do out[i] = r.kind end
    return table.concat(out, ",")
end

-- The left pane's row or line whose words are `text`.
local function leftRow(A, text)
    for _, b in ipairs(A.BuyPage.Left.pane.stack.used) do
        local words = b.spec and b.spec.text or (b.lineSpec and b.lineSpec.text)
        if b:IsShown() and words and plain(words) == text then return b end
    end
    error("no left row " .. text)
end

local function menuRow(key)
    for i = 1, 20 do
        local r = DaylightUI.Widgets.MenuRow(i)
        if r and r:IsShown() and r.key == key then return r end
    end
    error("no menu row " .. tostring(key))
end

local function lastQuery()
    local log = AHW.Log("SendBrowseQuery")
    return log[#log] and log[#log][1]
end

local function has(list, v)
    for _, x in ipairs(list or {}) do if x == v then return true end end
    return false
end

T.test("ah buy page: Lvl is the level to wear it, not the item level", function()
    local _, page = load()
    enter(page.box, "lionheart")
    AHW.Settle()
    T.eq(page.table.rows[1].itemID, HELM)
    T.eq(textOf(page.table:Row(1).cells.level), "60", "required level, item level is 65")
end)

-- The game's own window shows the skill a recipe needs in that column
-- (Recipes' detail column) and sorts by it.
T.test("ah buy page: recipes show the skill they need, sortable", function()
    local list = auctions()
    list[#list + 1] = { itemID = PATTERN_HIGH, name = "Pattern: Runecloth Bag", count = 1, buyout = 50000,
        level = 1, classID = 9, subClassID = 2, skill = 260 }
    list[#list + 1] = { itemID = PATTERN_LOW, name = "Pattern: Green Woolen Bag", count = 1, buyout = 90000,
        level = 1, classID = 9, subClassID = 2, skill = 95, skillLate = true }
    local A, page = load({ auctions = list })
    local t = page.table
    leftRow(A, "Recipes"):Click()
    AHW.Settle()
    T.eq(textOf(t.head.cells.level.text), "Skill", "the game's word for Recipes")
    T.eq(#t.rows, 2)
    T.eq(t.rows[1].itemID, PATTERN_HIGH, "cheapest first")
    T.eq(textOf(t:Row(1).cells.level), "260")
    T.eq(textOf(t:Row(2).cells.level), "", "the server hasn't sent it yet")
    AHW.SendExtra(PATTERN_LOW)
    frame()
    T.eq(textOf(t:Row(2).cells.level), "95", "filled when it arrives")
    t.head.cells.level:Click()
    frame()
    T.eq(t.rows[1].itemID, PATTERN_LOW, "lowest skill first")
    T.eq(t.rows[2].itemID, PATTERN_HIGH)
    enter(page.box, "lionheart")
    leftRow(A, "Recipes"):Click()   -- unpick: search everywhere
    AHW.Settle()
    T.eq(textOf(t.head.cells.level.text), "Lvl", "back to the level to use it")
    quiet()
end)

T.test("ah buy page: a search fills one row per item, cheapest first", function()
    local A, page = load()
    local Ink = DaylightUI.Style.INK
    T.truthy(page.note:IsShown(), "the empty words before any search")
    T.eq(textOf(page.note), "Pick a category on the left, or type a name.")
    enter(page.box, "runecloth")
    AHW.Settle()
    T.eq(AHW.Calls("SendBrowseQuery"), 1)
    T.eq(lastQuery().searchString, "runecloth")
    local t = page.table
    T.eq(#t.rows, 2)
    T.eq(t.rows[1].itemID, RUNECLOTH, "1g 05s first")
    T.eq(t.rows[2].itemID, BOLT)
    T.eq(t.head.sortId, "unit")
    T.falsy(t.head.descending)
    local b = t:Row(1)
    T.eq(textOf(b.name), "Runecloth")
    T.eq(textOf(b.cells.qty), "600")
    T.eq(textOf(b.cells.level), "50")
    T.eq(t.rows[1].usual, 16200, "usual from the days before today")
    T.eq(textOf(b.cells.pct), "65%")
    T.rgb({ b.cells.pct:GetTextColor() }, Ink.GOOD, "a deal")
    T.eq(textOf(t:Row(2).cells.usual), "6 50", "first seen today: today's cheapest is all it has")
    T.eq(textOf(t:Row(2).cells.pct), "100%")
    T.truthy(textOf(page.stat):find("2 items", 1, true), textOf(page.stat))
    tween(A)
    T.falsy(page.note:IsShown(), "no empty words over rows")
    -- a click on a column sorts by it, again flips it
    page.table.head.cells.unit:Click()
    T.eq(t.rows[1].itemID, BOLT, "dearest first")
    -- typing alone never searches
    page.box:SetText("linen")
    T.eq(AHW.Calls("SendBrowseQuery"), 1)
    -- nothing found
    enter(page.box, "linen")
    AHW.Settle()
    tween(A)
    T.eq(#t.rows, 0)
    T.eq(textOf(page.note), "No items match.")
    quiet()
end)

T.test("ah buy page: a category browses the game's own filters", function()
    local A, page = load()
    local Left = A.BuyPage.Left
    T.eq(Left.mode, "browse")
    for _, b in ipairs(Left.pane.stack.used) do
        T.falsy(b:IsShown() and b.spec and b.spec.text == "WoW Token", "the token has nothing to browse")
    end
    leftRow(A, "Trade Goods"):Click()
    T.truthy(Left.expanded["trade-goods"], "it opens")
    AHW.Settle()
    local q = lastQuery()
    T.eq(q.searchString, "")
    T.eq(q.itemClassFilters[1].classID, 7)
    T.eq(q.itemClassFilters[1].subClassID, 5)
    T.eq(#page.table.rows, 2, "the cloth, not the helm")
    leftRow(A, "Cloth"):Click()
    AHW.Settle()
    T.eq(A.BuyPage.state.query.path, "trade-goods/cloth")
    T.eq(textOf(page.where), "Trade Goods / Cloth")
    T.eq(page.box:GetText() or "", "", "a category isn't words in the box")
    -- the filter row goes with it: poor and common switched off leave the cloth out
    page.rarity:Click()
    menuRow("f6"):Click()
    menuRow("f7"):Click()
    AHW.Settle()
    q = lastQuery()
    T.falsy(has(q.filters, 6) or has(q.filters, 7), "no poor or common")
    T.truthy(has(q.filters, 8) and has(q.filters, 12), "uncommon up to artifact")
    T.eq(textOf(page.rarity.text), "Filters 2")
    T.eq(q.itemClassFilters[1].classID, 7, "still the category")
    T.eq(#page.table.rows, 0)
    page.usable:Click()
    AHW.Settle()
    T.truthy(has(lastQuery().filters, 2), "UsableOnly")
    enter(page.from, "50")
    AHW.Settle()
    T.eq(lastQuery().minLevel, 50)
    quiet()
end)

-- Like the game's filter menu: each quality its own switch, the game's other
-- filters beside them, and Reset back to the defaults.
T.test("ah buy page: each filter switches on its own, as in the game's menu", function()
    local A, page = load()
    C_AuctionHouse.GetFilterGroups = function()
        return { { category = 1, filters = { 2, 4 } }, { category = 2, filters = { 6, 7, 8, 9, 10, 11, 12 } } }
    end
    enter(page.box, "runecloth")
    AHW.Settle()
    page.rarity:Click()
    menuRow("f9"):Click()   -- rare off, epic still on
    menuRow("f4"):Click()   -- upgrades only
    AHW.Settle()
    local q = lastQuery()
    T.truthy(has(q.filters, 8) and has(q.filters, 10), "uncommon and epic")
    T.falsy(has(q.filters, 9), "not rare")
    T.truthy(has(q.filters, 4), "UpgradesOnly")
    T.falsy(has(q.filters, 2), "Usable has its own chip")
    T.eq(textOf(page.rarity.text), "Filters 2")
    menuRow("reset"):Click()
    AHW.Settle()
    q = lastQuery()
    T.truthy(has(q.filters, 9), "every quality again")
    T.falsy(has(q.filters, 4))
    T.eq(textOf(page.rarity.text), "Filters")
    quiet()
end)

-- The game's own AH searches the typed words inside the picked category, and
-- a click on the picked category again unpicks it.
T.test("ah buy page: words typed with a category picked search inside it", function()
    local A, page = load()
    local BP = A.BuyPage
    leftRow(A, "Trade Goods"):Click()
    AHW.Settle()
    leftRow(A, "Cloth"):Click()
    AHW.Settle()
    enter(page.box, "lionheart")
    AHW.Settle()
    local q = lastQuery()
    T.eq(q.searchString, "lionheart")
    T.truthy(q.itemClassFilters and q.itemClassFilters[1].classID == 7, "still in Trade Goods / Cloth")
    T.eq(#page.table.rows, 0, "the helm isn't cloth")
    T.eq(BP.state.query.path, "trade-goods/cloth")
    T.eq(textOf(page.where), "Trade Goods / Cloth")
    -- the recent list keeps both
    T.eq(BP.Recent()[1].text, "lionheart")
    T.eq(BP.Recent()[1].path, "trade-goods/cloth")
    -- the box emptied: Enter browses the category again
    enter(page.box, "")
    AHW.Settle()
    T.eq(lastQuery().searchString, "")
    T.eq(#page.table.rows, 2)
    -- words again, still in Cloth
    enter(page.box, "bolt")
    AHW.Settle()
    T.eq(#page.table.rows, 1)
    -- a click on the picked one goes up to its parent, then to none
    leftRow(A, "Cloth"):Click()
    AHW.Settle()
    T.eq(BP.state.query.path, "trade-goods")
    T.eq(lastQuery().searchString, "bolt")
    leftRow(A, "Trade Goods"):Click()
    AHW.Advance(0.2)   -- its rows fade out first
    AHW.Settle()
    T.falsy(BP.state.query.path, "no category left")
    T.falsy(BP.Left.expanded["trade-goods"], "and it shuts")
    T.eq(textOf(page.where), "")
    T.eq(lastQuery().searchString, "bolt")
    T.falsy(lastQuery().itemClassFilters, "everywhere now")
    -- with nothing typed, unpicking the last category clears the results
    page.box:SetText("")
    leftRow(A, "Trade Goods"):Click()
    AHW.Settle()
    leftRow(A, "Trade Goods"):Click()
    AHW.Advance(0.2)
    AHW.Settle()
    T.falsy(BP.state.query, "nothing to search")
    T.eq(#page.table.rows, 0)
    -- a favorite or a shift-clicked link searches everywhere
    leftRow(A, "Trade Goods"):Click()
    AHW.Settle()
    BP.Submit("lionheart", true)
    AHW.Settle()
    T.falsy(BP.state.query.path)
    T.eq(#page.table.rows, 1)
    quiet()
end)

T.test("ah buy page: a commodity opens its steps, then the game's two clicks buy", function()
    local A, page = load()
    local BP = A.BuyPage
    enter(page.box, "runecloth")
    AHW.Settle()
    local t = page.table
    local row = t.rows[1]
    t:Row(1):Click()
    T.eq(BP.state.open, row)
    AHW.Settle()
    T.eq(kinds(t), "line,step,step,step,why,line")
    T.truthy(t.growing, "the steps and why glide open")
    tween(A, 1)
    T.isnil(t.growing)
    T.eq(textOf(t:Row(2).name), "60 at this price")
    T.eq(textOf(t:Row(2).cells.pct), "65%")
    local why = plain(t.rows[5].text)
    T.truthy(why:find("The cheapest 60 are", 1, true), why)
    T.truthy(why:find("65% of usual", 1, true), why)
    T.truthy(why:find("for the last 10 days", 1, true) or why:find("each of the 10 days", 1, true), why)
    T.truthy(why:find("so 260 would cost about", 1, true), why)
    local buy = page.foot.buttons[1]
    T.eq(textOf(buy.text), "Buy 1", "starts at one, as the game's window does")
    T.truthy(page.amount:IsShown(), "the amount box")
    T.eq(page.amount:GetText(), "1")
    -- a click on a step: up to and through it
    t:Row(3):Click()
    T.eq(textOf(buy.text), "Buy 260")
    BP.SetAmount(60)
    -- the first click asks the game for the price
    buy:Click()
    T.eq(AHW.Calls("StartCommoditiesPurchase"), 1, "asked inside the click")
    buy:Click()   -- a double-click's second half
    AHW.Settle()
    T.truthy(textOf(buy.text):find("Confirm 63", 1, true), textOf(buy.text))
    T.eq(AHW.Calls("ConfirmCommoditiesPurchase"), 0, "nothing bought on the first click, nor by a double-click")
    buy:Click()
    T.eq(AHW.Calls("ConfirmCommoditiesPurchase"), 1)
    AHW.Settle()
    tween(A, 1)
    T.eq(textOf(page.stat), "Bought 60 Runecloth.")
    T.rgb({ page.stat:GetTextColor() }, DaylightUI.Style.INK.GOOD)
    T.eq(row.qty, 540, "the row searched again")
    T.eq(row.unit, 11800, "the 60 at 1g 05s are gone")
    T.eq(textOf(buy.text), "Buy 1", "back to one after a purchase")
    -- picked again: shut
    t:Row(1):Click()
    tween(A, 1)
    T.eq(kinds(t), "line,line")
    T.isnil(BP.state.open)
    quiet()
end)

T.test("ah buy page: a moved quote is refused and shown again", function()
    local A, page = load()
    local BP = A.BuyPage
    enter(page.box, "runecloth")
    AHW.Settle()
    page.table:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    local buy = page.foot.buttons[1]
    BP.SetAmount(60)
    buy:Click()
    AHW.Settle()
    AHW.Advance(BP.CONFIRM_WAIT + 0.01)
    -- the price moves while the player looks
    stub.FireEvent("COMMODITY_PRICE_UPDATED", 10600, 636000)
    T.truthy(textOf(buy.text):find("Confirm 63", 1, true), textOf(buy.text))
    T.truthy(textOf(buy.text):find("the price went up", 1, true), textOf(buy.text))
    T.eq(AHW.Calls("ConfirmCommoditiesPurchase"), 0)
    -- Cancel drops the quote
    page.foot.buttons[2]:Click()
    T.eq(AHW.Calls("CancelCommoditiesPurchase"), 1)
    T.eq(textOf(buy.text), "Buy 60")
    quiet()
end)

T.test("ah buy page: gear buys in one click", function()
    local A, page = load()
    enter(page.box, "short sword")
    AHW.Settle()
    local t = page.table
    T.eq(#t.rows, 1)
    t:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    T.eq(kinds(t), "line,step,step,why", "two auctions to pick from")
    T.truthy(textOf(t:Row(2).name):find("Brann", 1, true), textOf(t:Row(2).name))
    local buy = page.foot.buttons[1]
    T.eq(textOf(buy.text), "Buy for 90")
    T.falsy(page.amount:IsShown(), "no amount for gear")
    -- the dearer one picked
    t:Row(3):Click()
    T.eq(textOf(buy.text), "Buy for 1 20")
    t:Row(2):Click()
    buy:Click()
    T.eq(AHW.Calls("PlaceBid"), 1, "one click buys")
    AHW.Settle()
    tween(A, 1)
    T.eq(textOf(page.stat), "Bought 1 Short Sword.")
    T.eq(#t.rows[1].steps, 1, "searched again: one left")
    quiet()
end)

-- The game's window lists gear that only takes bids, and bids on any
-- auction that takes them.
T.test("ah buy page: gear takes bids, bid-only auctions included", function()
    local list = auctions()
    list[7].minBid, list[7].bid = 10500, 10000   -- Mira's 1g 20s sword has a bid of 1g
    list[#list + 1] = { itemID = SWORD, name = "Short Sword", count = 1, buyout = 0, minBid = 3000, quality = 2,
        level = 10, classID = 2, subClassID = 7, owner = "Kel" }
    local A, page = load({ auctions = list })
    enter(page.box, "short sword")
    AHW.Settle()
    local t = page.table
    t:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    T.eq(kinds(t), "line,step,step,step,why", "the bid-only one is listed")
    T.truthy(textOf(t:Row(3).name):find("bid 1", 1, true), textOf(t:Row(3).name))
    T.truthy(textOf(t:Row(4).name):find("bids from 30", 1, true), textOf(t:Row(4).name))
    T.eq(textOf(t:Row(4).cells.unit), "bids only")
    local foot = page.foot.buttons
    T.eq(textOf(foot[1].text), "Buy for 90", "the cheapest buyout first")
    T.falsy(page.bid:IsShown(), "Brann's takes no bids")
    -- Mira's: Buy or Bid
    t:Row(3):Click()
    tween(A, 1)
    T.eq(textOf(foot[2].text), "Bid")
    T.truthy(page.bid:IsShown())
    T.eq(page.bid:GetText(), "1g 5s", "the least next bid")
    page.bid:SetText("1g 50s")
    foot[2]:Click()
    T.eq(AHW.Calls("PlaceBid"), 0, "at or over the buyout isn't a bid")
    T.eq(textOf(page.stat), "That's the buyout or more: buy it out instead.")
    -- Kel's: bids only
    t:Row(4):Click()
    tween(A, 1)
    T.eq(textOf(foot[1].text), "Bid")
    T.eq(page.bid:GetText(), "30s")
    foot[1]:Click()
    local log = AHW.Log("PlaceBid")
    T.eq(log[1][2], 3000)
    AHW.Settle()
    tween(A, 1)
    T.truthy(textOf(page.stat):find("It's yours by mail if no one bids more.", 1, true), textOf(page.stat))
    quiet()
end)

-- The game's headers sort on the server: a list cut at its last page asks
-- again in the new order, so the right rows come.
T.test("ah buy page: a cut-off list sorts on the server", function()
    local A, page = load()
    enter(page.box, "runecloth")
    AHW.Settle()
    local sorts = lastQuery().sorts
    T.eq(#sorts, 1)
    T.eq(sorts[1].sortOrder, 0, "price, as the game's window starts")
    local t = page.table
    t.head.cells.name:Click()
    AHW.Settle()
    T.eq(AHW.Calls("SendBrowseQuery"), 1, "the whole list is here: sorted in place")
    A.BuyPage.state.capped = "cut"
    t.head.cells.level:Click()
    AHW.Settle()
    T.eq(AHW.Calls("SendBrowseQuery"), 2, "asked again")
    sorts = lastQuery().sorts
    T.eq(sorts[1].sortOrder, 2, "by level")
    T.falsy(sorts[1].reverseSort)
    T.eq(sorts[2].sortOrder, 0, "then price")
    quiet()
end)

T.test("ah buy page: a max price leaves out dearer items, exact name is a switch", function()
    local A, page = load()
    enter(page.box, "runecloth")
    AHW.Settle()
    T.eq(#page.table.rows, 2)
    page.maxPrice:SetText("2g")
    page.maxPrice:GetScript("OnEnterPressed")(page.maxPrice)
    AHW.Settle()
    T.eq(#page.table.rows, 1, "the bolt at 6g 50s is left out")
    T.eq(page.table.rows[1].itemID, RUNECLOTH)
    page.maxPrice:SetText("lots")
    page.maxPrice:GetScript("OnEnterPressed")(page.maxPrice)
    T.truthy(textOf(page.stat):find("Type a price like", 1, true), textOf(page.stat))
    T.eq(page.maxPrice:GetText(), "2g", "the last good price stays")
    page.rarity:Click()
    menuRow("f5"):Click()
    AHW.Settle()
    T.truthy(has(lastQuery().filters, 5), "ExactMatch sent")
    quiet()
end)

T.test("ah buy page: far over usual asks once more", function()
    local A, page = load()
    local Ink = DaylightUI.Style.INK
    enter(page.box, "lionheart")
    AHW.Settle()
    local t = page.table
    T.eq(textOf(t:Row(1).cells.pct), "311%")
    T.rgb({ t:Row(1).cells.pct:GetTextColor() }, Ink.WARN)
    t:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    T.eq(kinds(t), "line,why", "one up: no step to pick")
    local why = plain(t.rows[2].text)
    T.truthy(why:find("One up, buyout 42", 1, true), why)
    T.truthy(why:find("311% of usual", 1, true), why)
    T.truthy(why:find("different roll", 1, true), why)
    local buy = page.foot.buttons[1]
    T.eq(textOf(buy.text), "Buy for 42")
    buy:Click()
    T.eq(textOf(buy.text), "311% of usual: click again")
    T.rgb({ buy.text:GetTextColor() }, Ink.WARN)
    T.eq(AHW.Calls("PlaceBid"), 0, "the first click only asks")
    buy:Click()   -- a double-click
    T.eq(AHW.Calls("PlaceBid"), 0, "a double-click buys nothing")
    AHW.Advance(DaylightUI.Widgets.CONFIRM_GAP + 0.01)
    buy:Click()
    T.eq(AHW.Calls("PlaceBid"), 1, "the second click buys")
    AHW.Settle()
    T.eq(textOf(page.stat), "Bought 1 Lionheart Helm.")
    quiet()
end)

T.test("ah buy page: favorites and recent searches are saved", function()
    local A, page = load()
    local BP, Left = A.BuyPage, A.BuyPage.Left
    enter(page.box, "runecloth")
    AHW.Settle()
    leftRow(A, "Trade Goods"):Click()
    AHW.Settle()
    enter(page.box, "Runecloth")
    AHW.Settle()
    local recent = DaylightUIAuctionDB.recent
    T.eq(#recent, 2, "the same search twice is one")
    T.eq(recent[1].text, "Runecloth", "newest first")
    T.eq(recent[1].path, "trade-goods", "the words in the category")
    T.eq(recent[2].text, "runecloth")
    T.falsy(recent[2].path)
    page.box:SetText("")
    Left.Show("recent")
    leftRow(A, "Runecloth in Trade Goods"):Click()
    AHW.Settle()
    T.eq(BP.state.query.path, "trade-goods", "a recent search goes back to its category")
    T.eq(page.box:GetText(), "Runecloth")
    leftRow(A, "runecloth"):Click()
    AHW.Settle()
    T.falsy(BP.state.query.path, "and one made everywhere searches everywhere")
    -- a result's right-click: on the favorites
    enter(page.box, "runecloth")
    AHW.Settle()
    page.table:Row(1):Click("RightButton")
    menuRow("fav"):Click()
    T.deq(DaylightUIAuctionDB.favorites, { RUNECLOTH })
    T.truthy(BP.IsFavorite(RUNECLOTH))
    Left.Show("favorites")
    local fav = leftRow(A, "Runecloth")
    -- a click searches it and opens its row
    enter(page.box, "lionheart")
    AHW.Settle()
    fav:Click()
    AHW.Settle()
    T.eq(page.box:GetText(), "Runecloth")
    T.eq(BP.state.open and BP.state.open.itemID, RUNECLOTH)
    -- a right-click takes it off
    fav:Click("RightButton")
    menuRow("off"):Click()
    T.deq(DaylightUIAuctionDB.favorites, {})
    quiet()
end)

-- The game's own favorites: one search lists them all with their prices (its
-- star button), a star set in its window shows here, and one set here goes to it.
T.test("ah buy page: favorites are the game's too", function()
    local A, page = load({ favorites = { HELM } })
    local BP, Left = A.BuyPage, A.BuyPage.Left
    Left.Show("favorites")
    local before = AHW.Calls("SearchForFavorites")
    leftRow(A, "Search all favorites"):Click()
    AHW.Settle()
    T.eq(AHW.Calls("SearchForFavorites"), before + 1)
    T.eq(#page.table.rows, 1)
    T.eq(page.table.rows[1].itemID, HELM)
    T.truthy(BP.IsFavorite(HELM), "the game's star is one here too")
    T.eq(textOf(page.where), "Favorites")
    T.eq(#(DaylightUIAuctionDB.recent or {}), 0, "not a recent search")
    enter(page.box, "runecloth")
    AHW.Settle()
    page.table:Row(1):Click("RightButton")
    menuRow("fav"):Click()
    local log = AHW.Log("SetFavoriteItem")
    T.eq(#log, 1, "sent to the game's favorites")
    T.eq(log[1][1].itemID, RUNECLOTH)
    T.eq(log[1][2], true)
    quiet()
end)

T.test("ah buy page: suggestions come from the items seen", function()
    local A, page = load()
    local BP = A.BuyPage
    enter(page.box, "runecloth")
    AHW.Settle()
    T.isnil(BP.Suggest("r"), "one letter suggests nothing")
    BP.Suggest("rune")   -- starts the index, a slice a frame
    AHW.Settle()
    local list = BP.Suggest("rune")
    T.truthy(list and #list == 2, "Runecloth and Bolt of Runecloth")
    T.eq(list[1].insert, "Runecloth", "names starting with it first")
    T.eq(list[2].insert, "Bolt of Runecloth")
    T.truthy(list[2].label:find("|r", 1, true), "the typed part in the accent")
    T.isnil(BP.Suggest("runecloth"), "a whole name typed: Enter searches")
    -- Enter searches what's typed, even with names listed
    page.box:SetText("rune")
    page.complete:Refresh("rune")
    page.box:GetScript("OnEnterPressed")(page.box)
    AHW.Settle()
    T.eq(lastQuery().searchString, "rune")
    quiet()
end)

T.test("ah buy page: a row the game hasn't loaded gets its name when it comes", function()
    local FEL = 14256
    local list = auctions()
    list[#list + 1] = { itemID = FEL, name = "Felcloth", count = 42, buyout = 42 * 21000, cached = false,
        classID = 7, subClassID = 5 }
    local A, page = load({ auctions = list })
    enter(page.box, "cloth")
    AHW.Frame()
    AHW.Step()
    for _ = 1, 5 do AHW.Frame() end
    local t = page.table
    local fel
    for _, r in ipairs(t.rows) do if r.itemID == FEL then fel = r end end
    T.truthy(fel, "the row shows before its name")
    T.isnil(fel.name)
    AHW.Settle()
    T.eq(fel.name, "Felcloth", "named once the game loaded it")
    quiet()
end)

T.test("ah buy page: the first-visit card moves the right pane down, eased", function()
    local A, page = load({ offer = true })
    local BP = A.BuyPage
    T.truthy(A.Window.OfferWanted())
    T.eq(BP.shift, A.Window.OFFER_H + BP.ROOM_GAP, "under the card")
    local _, _, _, x, y = page.right:GetPoint(1)
    T.eq(x, BP.LEFT_W + 1, "beside the categories")
    local _, _, _, cx = A.Window.Offer():GetPoint(1)
    T.eq(cx, BP.LEFT_W + 1 + A.Window.OFFER_EDGE, "the card sits over the right pane only")
    _, _, _, _, y = page.left:GetPoint(1)
    T.eq(y, 0, "the categories stay put")
    _, _, _, _, y = page.right:GetPoint(1)
    T.eq(y, -(A.Window.OFFER_H + BP.ROOM_GAP))
    A.Window.Offer().later:Click()
    T.eq(BP.shift, 0)
    tween(A, 1)
    _, _, _, _, y = page.right:GetPoint(1)
    T.eq(y, 0, "back up once the card goes")
    quiet()
end)

-- ---------------------------------------------------------------------
-- Smooth and safe: no needless searches, refused jumps, a quote that runs out
-- ---------------------------------------------------------------------

T.test("ah buy page: max price filters the rows in hand, no new search", function()
    local A, page = load()
    enter(page.box, "runecloth")
    AHW.Settle()
    local sent = AHW.Calls("SendBrowseQuery")
    page.maxPrice:SetText("2g")
    page.maxPrice:GetScript("OnEnterPressed")(page.maxPrice)
    T.eq(#page.table.rows, 1, "the bolt is left out at once")
    page.maxPrice:SetText("")
    page.maxPrice:GetScript("OnEnterPressed")(page.maxPrice)
    T.eq(#page.table.rows, 2, "and comes back")
    T.eq(AHW.Calls("SendBrowseQuery"), sent, "nothing asked of the server")
    quiet()
end)

T.test("ah buy page: a quote far over the list is refused and the prices asked again", function()
    local A, page = load()
    local BP = A.BuyPage
    enter(page.box, "runecloth")
    AHW.Settle()
    page.table:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    local buy = page.foot.buttons[1]
    BP.SetAmount(60)
    buy:Click()
    T.eq(AHW.Log("StartCommoditiesPurchase")[1][3], 10500, "the unit price sent rounded up, as the game's frame does")
    AHW.Settle()
    AHW.Advance(BP.CONFIRM_WAIT + 0.01)
    stub.FireEvent("COMMODITY_PRICE_UPDATED", 12000, 720000)   -- 14% over
    T.eq(AHW.Calls("CancelCommoditiesPurchase"), 1, "the quote let go")
    T.isnil(BP.state.quote)
    T.truthy(textOf(page.stat):find("price went up", 1, true), textOf(page.stat))
    AHW.Settle()
    T.eq(AHW.Calls("RefreshCommoditySearchResults"), 1, "the steps asked again, as the game refreshes")
    T.eq(AHW.Calls("ConfirmCommoditiesPurchase"), 0, "nothing bought")
    quiet()
end)

T.test("ah buy page: a held quote counts down and lets go at the end", function()
    local A, page = load({ spec = { quoteSeconds = 8 } })
    local BP = A.BuyPage
    enter(page.box, "runecloth")
    AHW.Settle()
    page.table:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    local buy = page.foot.buttons[1]
    buy:Click()
    AHW.Settle()
    AHW.Advance(2)
    T.truthy(textOf(buy.text):find(" s", 1, true), "the seconds left show: " .. textOf(buy.text))
    AHW.Advance(8)
    T.isnil(BP.state.quote, "the quote ran out")
    T.truthy(textOf(page.stat):find("ran out", 1, true), textOf(page.stat))
    T.eq(textOf(buy.text), "Buy 1")
    quiet()
end)

T.test("ah buy page: the buttons rest while the Auction House is busy, and the key buys", function()
    local A, page = load()
    local BP = A.BuyPage
    enter(page.box, "runecloth")
    AHW.Settle()
    page.table:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    local buy = page.foot.buttons[1]
    A.Post.Owned(function() end)   -- something else out on the line
    T.truthy(buy.spec.off, "a click now would be refused")
    AHW.Settle()
    T.falsy(buy.spec.off, "free again")
    BP.Key()
    T.eq(AHW.Calls("StartCommoditiesPurchase"), 1, "the key is the main button")
    quiet()
end)

T.test("ah buy page: suggestions never make the game load names, and learn them as they come", function()
    local LATE = 30001
    local A, page = load({ auctions = (function()
        local list = auctions()
        list[#list + 1] = { itemID = LATE, name = "Runeweave Sash", count = 1, buyout = 500, cached = false }
        return list
    end)() })
    A.Store.Record(RKEY, tostring(LATE), 500, 1, A.Game.Now())
    A.BuyPage.Suggest("rune")   -- starts the build
    for _ = 1, 200 do AHW.Frame() end
    local function names()
        local out = {}
        for _, s in ipairs(A.BuyPage.Suggest("rune") or {}) do out[#out + 1] = s.insert end
        return table.concat(out, ",")
    end
    T.falsy(names():find("Sash", 1, true), "not loaded: left out, not asked for: " .. names())
    AHW.Cache(LATE)
    T.truthy(names():find("Runeweave Sash", 1, true), "in once the game loaded it: " .. names())
    quiet()
end)

-- The suggestions' index as { lower name, name, itemID } lines, in order.
local function indexLines(BP)
    local out = {}
    for i, e in ipairs(BP.nameIndex.entries) do out[i] = e[1] .. "|" .. e[2] .. "|" .. tostring(e[3]) end
    return out
end

-- A capital or a big browse sends hundreds of item events a second: each name
-- the index missed is only noted, and they all go in together the next time
-- the box needs them, ending exactly as a fresh build of the same names.
-- The world of a storm: N named items the ruleset knows, a third of them
-- held by the game and in the suggestions' index (built), the rest plus a
-- different-case copy of "Bolt of Runecloth" not loaded yet (`storm`).
local STORM_FIRST, STORM_DUP, STORM_LAST = 40000, 45001, 45002
local function stormWorld(N)
    local items = { [STORM_DUP] = { name = "BOLT OF RUNECLOTH" }, [STORM_LAST] = { name = "Zzz Last" } }
    for i = 1, N do
        items[STORM_FIRST + i] = { name = string.format("Rune %04d %s", (i * 7919) % 10000, i % 2 == 0 and "Cloth" or "Hide") }
    end
    local A = load({ spec = { items = items } })
    local storm = {}
    A.Store.Record(RKEY, tostring(BOLT), 65000, 1, A.Game.Now())
    for i = 1, N do
        if i % 3 ~= 1 then   -- a third the game holds already
            AHW.state.uncached[STORM_FIRST + i] = true
            storm[#storm + 1] = STORM_FIRST + i
        end
        A.Store.Record(RKEY, tostring(STORM_FIRST + i), 100, 1, A.Game.Now())
    end
    AHW.state.uncached[STORM_DUP] = true
    storm[#storm + 1] = STORM_DUP
    A.Store.Record(RKEY, tostring(STORM_DUP), 100, 1, A.Game.Now())
    A.BuyPage.Suggest("rune")
    AHW.Settle()
    return A, A.BuyPage, storm, items
end

T.test("ah buy page: a storm of arriving names joins the suggestions in one merge, as a fresh build would", function()
    local LAST = STORM_LAST
    local A, BP, storm = stormWorld(600)
    local idx = BP.nameIndex
    local before, merges = #idx.entries, idx.merges or 0
    for _, id in ipairs(storm) do AHW.Cache(id) end
    T.eq(#idx.entries, before, "nothing moved while the names came")
    local function suggested()
        local out = {}
        for _, s in ipairs(BP.Suggest("rune") or {}) do out[#out + 1] = s.insert end
        return table.concat(out, ",")
    end
    local lazy = suggested()
    T.eq(idx.merges, merges + 1, "one merge for every name that came")
    T.eq(#idx.entries, before + #storm - 1, "each came once, the copy of a name already in left out")
    local lines = indexLines(BP)
    local bolts = 0
    for _, line in ipairs(lines) do
        if line:find("^bolt of runecloth|") then
            bolts = bolts + 1
            T.eq(line, "bolt of runecloth|Bolt of Runecloth|" .. BOLT, "the name already in stays")
        end
    end
    T.eq(bolts, 1)
    -- the same names built from scratch: one more item known starts a build
    A.Store.Record(RKEY, tostring(LAST), 100, 1, A.Game.Now())
    BP.Suggest("rune")
    AHW.Settle()
    local fresh = {}
    for _, line in ipairs(indexLines(BP)) do
        if not line:find("^zzz last|") and not line:find("^bolt of runecloth|") then fresh[#fresh + 1] = line end
    end
    local kept = {}
    for _, line in ipairs(lines) do
        if not line:find("^bolt of runecloth|") then kept[#kept + 1] = line end
    end
    T.eq(#kept, #fresh)
    T.eq(table.concat(kept, "\n"), table.concat(fresh, "\n"), "the same names in the same order")
    T.eq(suggested(), lazy, "the same suggestions")
    quiet()
end)

-- A big merge stops when the frame's time is out and goes on next frame;
-- meanwhile every name is still found, from the index and the names not in
-- it yet, and the suggestions are the ones the finished merge gives.
T.test("ah buy page: a big merge of arriving names stays within the frame's time, and finds every name meanwhile", function()
    local A, BP, storm, items = stormWorld(1500)
    local idx = BP.nameIndex
    local before = #idx.entries
    for _, id in ipairs(storm) do AHW.Cache(id) end
    local prefixes = { "rune", "rune 1", "rune 5", "rune 9", "rune 99", "cloth", "hide", "bolt" }
    local function suggested(typed)
        local out = {}
        for _, s in ipairs(BP.Suggest(typed) or {}) do out[#out + 1] = s.insert .. "=" .. plain(s.label) end
        return table.concat(out, ",")
    end
    local look = _G.debugprofilestop
    local ms = 0
    _G.debugprofilestop = function() ms = ms + 10; return ms end   -- every look: 10 ms later
    BP.Suggest("rune")
    T.truthy(BP.IndexMerging(), "still merging after the frame's time")
    local midway, found = {}, 0
    for k, typed in ipairs(prefixes) do midway[k] = suggested(typed) end
    for _, id in ipairs(storm) do
        local want = id == STORM_DUP and BOLT or id
        if BP.IndexFind(items[id].name) == want then found = found + 1 end
    end
    T.eq(found, #storm, "every name found while the merge is under way")
    local frames = 0
    while BP.IndexMerging() do AHW.Frame(); frames = frames + 1 end
    _G.debugprofilestop = look
    T.truthy(frames > 1, "spread over frames: " .. frames)
    T.eq(#idx.entries, before + #storm - 1)
    local lines = indexLines(BP)
    for k = 2, #lines do T.truthy(lines[k - 1] < lines[k], "sorted, each once: " .. lines[k]) end
    for k, typed in ipairs(prefixes) do T.eq(midway[k], suggested(typed), "the same suggestions for " .. typed) end
    quiet()
end)

-- A lookup for another ruleset's index (the tooltip's) reads it as it is and
-- leaves the names that came for the build of the ruleset in play.
T.test("ah buy page: a name lookup never merges into an index built for another ruleset", function()
    local A, BP, storm, items = stormWorld(60)
    local idx = BP.nameIndex
    local before, merges = #idx.entries, idx.merges or 0
    for _, id in ipairs(storm) do AHW.Cache(id) end
    local key = A.Ruleset.Key
    A.Ruleset.Key = function() return "US-PvP" end
    T.eq(BP.IndexFind("Bolt of Runecloth"), BOLT, "names it holds are still found")
    T.isnil(BP.IndexFind(items[storm[1]].name), "the arrivals wait")
    T.eq(idx.merges or 0, merges, "no merge")
    T.eq(#idx.entries, before)
    A.Ruleset.Key = key
    T.eq(BP.IndexFind(items[storm[1]].name), storm[1], "in once its own ruleset reads it")
    quiet()
end)

-- A name that arrives while a build is still reading joins too: the build
-- had already noted it missing, and the index it hands over keeps that list.
T.test("ah buy page: a name that arrives while the suggestions are being built still joins them", function()
    local LATE = 30001
    local A = load({ auctions = (function()
        local list = auctions()
        list[#list + 1] = { itemID = LATE, name = "Runeweave Sash", count = 1, buyout = 500, cached = false }
        return list
    end)() })
    A.Store.Record(RKEY, tostring(LATE), 500, 1, A.Game.Now())
    A.BuyPage.Suggest("rune")   -- starts the build
    AHW.Frame()                 -- its first slice reads the names: the sash isn't loaded
    T.truthy(A.BuyPage.IndexBuilding(), "still building")
    AHW.Cache(LATE)
    AHW.Settle()
    local out = {}
    for _, s in ipairs(A.BuyPage.Suggest("rune") or {}) do out[#out + 1] = s.insert end
    T.truthy(table.concat(out, ","):find("Runeweave Sash", 1, true), table.concat(out, ","))
    quiet()
end)

-- The build's merge passes stop when the frame's time is out, like its reads.
T.test("ah buy page: building the suggestions merges within the frame's time", function()
    local items, N = {}, 2000
    for i = 1, N do items[50000 + i] = { name = "Name " .. i } end
    local A = load({ spec = { items = items } })
    local BP = A.BuyPage
    local look = _G.debugprofilestop
    -- frames of merging only: the names read at no cost, then the clock as given
    local function mergeFrames(clock)
        BP.Suggest("zz")
        _G.debugprofilestop = function() return 0 end
        while BP.IndexBuilding() and BP.IndexBuilding().pos <= #BP.IndexBuilding().keys do AHW.Frame() end
        _G.debugprofilestop = clock
        local n = 0
        while BP.IndexBuilding() do AHW.Frame(); n = n + 1 end
        _G.debugprofilestop = look
        return n
    end
    for i = 1, N / 2 do A.Store.Record(RKEY, tostring(50000 + i), 100, 1, A.Game.Now()) end
    local fast = mergeFrames(function() return 0 end)
    for i = N / 2 + 1, N do A.Store.Record(RKEY, tostring(50000 + i), 100, 1, A.Game.Now()) end
    local ms = 0
    local slow = mergeFrames(function() ms = ms + 10; return ms end)   -- every look: 10 ms later
    T.truthy(slow > fast * 2, "a pair a frame once the time is out: " .. fast .. " then " .. slow)
    local names = 0
    for _, e in ipairs(BP.nameIndex.entries) do if e[2]:find("^Name ") then names = names + 1 end end
    T.eq(names, N)
    quiet()
end)

T.test("ah buy page: Confirm takes the click as soon as its total shows, a double-click on Buy still can't buy", function()
    local A, page = load({ spec = { step = 0.5 } })
    enter(page.box, "runecloth")
    AHW.Settle()
    page.table:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    local buy = page.foot.buttons[1]
    buy:Click()
    buy:Click()   -- the double-click's second half, before the answer
    T.eq(AHW.Calls("ConfirmCommoditiesPurchase"), 0)
    AHW.Settle()   -- the total shows half a second after the click
    T.falsy(buy.spec.off, "lit at once: no wait after the total shows")
    buy:Click()
    T.eq(AHW.Calls("ConfirmCommoditiesPurchase"), 1, "two clicks bought it")
    quiet()
end)

T.test("ah buy page: on a controller the D-pad steps the amount, and Y opens a row's menu by the row", function()
    local A, page = load()
    local BP = A.BuyPage
    local nop = function() end
    _G.GamepadMode = { FrameControlsManager = { FrameShown = nop, FrameHidden = nop,
        HandlePopupShown = nop, HandlePopupHide = nop } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    enter(page.box, "runecloth")
    AHW.Settle()
    local t = page.table
    local line = t:Row(1)
    local more = line.padMore(line)
    T.truthy(more, "Y on an item row: its menu")
    more(line)
    T.eq(DaylightUI.Widgets.menuOwner, line, "opened by the row, not where the hidden mouse is")
    menuRow("fav")
    DaylightUI.Widgets.CloseMenu()
    line:Click()
    AHW.Settle()
    tween(A, 1)
    T.isnil(t:Row(2).padMore(t:Row(2)), "a price step has no menu")
    local box = page.amount
    box.OnSmartNavClick()
    local right = _G[stub.overrides.PADDRIGHT.click]
    right:GetScript("OnClick")(right, "LeftButton", true)
    right:GetScript("OnClick")(right, "LeftButton", false)
    T.eq(BP.state.amount, 2, "one more")
    T.eq(page.amount:GetText(), "2")
    box.OnSmartNavDeselect()
    T.eq(stub.overrides.PADDRIGHT, nil, "moving away puts it down")
    _G.GamepadMode, _G.InputUtil = nil, nil
    quiet()
end)

-- Gear's auctions come a page at a time, dearest first as seen in game: the
-- steps still read cheapest first, and the pick moves to the cheapest as
-- cheaper pages come, however the list above is sorted.
T.test("ah buy page: gear steps start at the cheapest, whatever came first", function()
    local list = auctions()
    local function sword(buyout, owner)
        list[#list + 1] = { itemID = SWORD, name = "Short Sword", count = 1, buyout = buyout, quality = 2,
            level = 10, classID = 2, subClassID = 7, owner = owner }
    end
    -- the dear ones first, as the server answered in game
    table.remove(list, 7); table.remove(list, 6)
    sword(402493, "Saronite"); sword(492244, "Aeai"); sword(2497, "Lilith"); sword(3000, "Jiayi")
    sword(3597, "Inside"); sword(5097, "Nomo"); sword(6700, "Cashby")
    local A, page = load({ auctions = list, spec = { page = 2, dearFirst = true } })
    enter(page.box, "short sword")
    AHW.Settle()
    local t = page.table
    t.head.cells.unit:Click()   -- price, dearest first
    t:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    local order = {}
    for i = 2, 8 do order[#order + 1] = textOf(t:Row(i).name):match("^(%a+)") end
    T.eq(table.concat(order, ","), "Lilith,Jiayi,Inside,Nomo,Cashby,Saronite,Aeai")
    T.eq(textOf(page.foot.buttons[1].text), "Buy for 24 97")
    -- one the player clicks stays picked when the auctions are searched again
    t:Row(7):Click()
    T.eq(textOf(page.foot.buttons[1].text), "Buy for 40 24 93")
    A.BuyPage.OpenRow(t.rows[1], true)
    AHW.Settle()
    tween(A, 1)
    T.eq(textOf(page.foot.buttons[1].text), "Buy for 40 24 93", "the clicked one kept")
    quiet()
end)

-- A GameTooltip that keeps its lines, owner and item, for reading back.
local function fakeTip()
    local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
    tip.rows = {}
    function tip:SetOwner(o) self.owner = o; self.rows = {} end
    function tip:IsOwned(o) return self.owner == o end
    function tip:ClearLines() self.rows = {} end
    function tip:NumLines() return #self.rows end
    function tip:SetHyperlink(link) self.link = link; self.rows[#self.rows + 1] = "item " .. tostring(link) end
    function tip:SetItemKey(id) self.rows[#self.rows + 1] = "item " .. tostring(id) end
    function tip:AddLine(text) self.rows[#self.rows + 1] = plain(text) end
    function tip:AddDoubleLine(l, r) self.rows[#self.rows + 1] = plain(l) .. " " .. plain(r) end
    _G.GameTooltip = tip
    return tip
end
local function tipText() return table.concat(GameTooltip.rows, " | ") end

-- The game's price rows add who sells, how long is left and your bid under the
-- item (AuctionHouseUtil.AddAuctionHouseTooltipInfo).
T.test("ah buy page: a price row's hover says who sells it, the time left and your bid", function()
    local list = auctions()
    list[7].minBid, list[7].bid, list[7].bidder = 12500, 12000, "me"   -- Mira's sword: you hold the bid
    list[#list + 1] = { itemID = RUNECLOTH, name = "Runecloth", count = 40, buyout = 40 * 10500, level = 50,
        classID = 7, subClassID = 5, owner = "Kel" }
    local A, page = load({ auctions = list })
    fakeTip()
    enter(page.box, "short sword")
    AHW.Settle()
    local t = page.table
    t:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    stub.MouseEnter(t.shown[3])
    local text = tipText()
    T.truthy(text:find("Seller Mira", 1, true), text)
    T.truthy(text:find("Time left", 1, true), text)
    T.truthy(text:find("You're the highest bidder", 1, true), text)
    stub.MouseLeave(t.shown[3])
    stub.MouseEnter(t.shown[2])
    T.falsy(tipText():find("highest bidder", 1, true), "Brann's has no bid of yours")
    stub.MouseLeave(t.shown[2])

    enter(page.box, "runecloth")
    AHW.Settle()
    t:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    stub.MouseEnter(t.shown[2])
    text = tipText()
    T.truthy(text:find("Sellers Seller, Kel", 1, true), "both sellers of the cheapest price: " .. text)
    quiet()
end)

-- The game rings its coin sound when a purchase goes through; Daylight UI plays
-- its own soft one there, and nothing for a buy that didn't happen.
T.test("ah buy page: a purchase that went through plays the soft done sound", function()
    local A, page = load()
    local played = {}
    local old = DaylightUI.Sound.Play
    DaylightUI.Sound.Play = function(name, ...) played[#played + 1] = name; return old(name, ...) end
    enter(page.box, "short sword")
    AHW.Settle()
    local t = page.table
    t:Row(1):Click()
    AHW.Settle()
    tween(A, 1)
    t:Row(2):Click()
    played = {}
    page.foot.buttons[1]:Click()
    AHW.Settle()
    DaylightUI.Sound.Play = old
    local n = 0
    for _, s in ipairs(played) do if s == "done" then n = n + 1 end end
    T.eq(n, 1, "one soft sound for the purchase: " .. table.concat(played, ","))
    quiet()
end)

-- The game keeps its filters per character (g_auctionHouseFilters,
-- SavedVariablesPerCharacter) and its column sort for everyone
-- (g_auctionHouseSortsBySearchContext): both survive a /reload.
T.test("ah buy page: filters stay with the character and the sort stays, through a reload", function()
    local A, page = load({ guid = "Player-1-AAA" })
    page.usable:Click()
    page.from:SetText("20")
    page.from:GetScript("OnEnterPressed")(page.from)
    page.table.opts.onSort("pct", true)
    local saved = DaylightUIAuctionDB
    A, page = load({ guid = "Player-1-AAA", prices = saved })
    T.truthy(A.BuyPage.state.filters.usable, "Usable kept")
    T.eq(A.BuyPage.state.filters.minLevel, 20, "the level range kept")
    T.eq(page.from:GetText(), "20", "and shown")
    T.eq(A.BuyPage.state.sort.id, "pct", "the sort kept")
    T.truthy(A.BuyPage.state.sort.desc)
    A = load({ guid = "Player-1-BBB", prices = DaylightUIAuctionDB })
    T.falsy(A.BuyPage.state.filters.usable, "another character has its own filters")
    T.isnil(A.BuyPage.state.filters.minLevel)
    T.eq(A.BuyPage.state.sort.id, "pct", "the sort is everyone's")
    quiet()
end)
