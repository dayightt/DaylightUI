-- The options window's pages as cards flowing into columns: each column at
-- least W.COLUMN_MIN (380) wide, as many as fit sharing the page's width,
-- W.CARD_GAP (8) apart, one alone at most 620; each card goes to the shortest
-- column in the page's own order, a wide card spans them all and starts a new
-- band. A card has a title line with its own switch, a description, 30 px
-- rows; a card whose switch is off closes to its title line. Every way into a
-- row (a jump, search, the D-pad, a plugin's card) still finds it, on any
-- window size and UI scale.
local stub = require("stub")

local ALL = { "module", "actionbars", "buffs", "skins", "bags", "nameplates", "tooltip", "procs", "qol",
              "auctionhouse", "chat", "infopanel", "quests" }

-- One column alone is never wider than this.
local COLUMN_MAX = 620

local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

local function done()
    _G.GamepadMode, _G.InputUtil = nil, nil
    _G.SMART_NAV_INPUT_DIRECTION = nil
    _G.SmartNavigation_AddJumpNavigationOverride = nil
    _G.SmartNavigation_ClearJumpNavigationOverridesInDirection = nil
    stub.measure = nil
end

-- Every test clears the controller fakes even when it fails.
local function test(name, fn)
    T.test(name, function()
        local ok, err = pcall(fn)
        done()
        if not ok then error(err, 0) end
    end)
end

local function tog(key, label, extra)
    local item = { type = "toggle", key = key, label = label, desc = label .. "." }
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

local function sld(key, label, extra)
    local item = { type = "slider", key = key, label = label, desc = label .. ".", min = 100, max = 600, step = 10 }
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

-- A page of every kind of card: one with a description, one without, one
-- with its own switch on the title line (group.switch names its toggle), a
-- row hidden by another setting and a row another setting turns off.
-- At the default 796 px page (no measured text: a description is 16 tall)
-- the cards are 206, 96, 116, 66 and 66 tall and land:
--   column 1: Panel (0), Plain (214)
--   column 2: Buttons (0), Second panel (104), Extra (228)
local function listPage()
    return { id = "list", label = "List", desc = "A test page.", groups = {
        { label = "Panel", desc = "Move it in unlock mode.", items = {
            tog("zStyle", "Zephyr style"),
            tog("zMatch", "Match the info panel's size"),
            sld("zWidth", "Zephyr width", { disabled = function(get) return get("zMatch") == true end }),
            sld("zHeight", "Zephyr height"),
            tog("zGlow", "Glow behind your name", { hidden = function(get) return get("zStyle") == false end }),
        } },
        { label = "Buttons", items = { tog("zBtn", "Show the side buttons"), tog("zCopy", "Copy button") } },
        { label = "Second panel", desc = "A second box.", switch = "zSecond", items = {
            tog("zSecond", "Second panel"),
            tog("zHides", "Second panel hides"),
            sld("zSWidth", "Second width"),
        } },
        { label = "Plain", items = { tog("zPlain", "Plain switch") } },
        { label = "Extra", items = { tog("zExtra", "Extra switch") } },
    } }
end

local function tabsPage()
    return { id = "tabs", label = "Tabs", desc = "A page with tabs.", groups = {
        { label = "Size", tab = "Basics", items = { tog("tA", "Tab one") } },
        { label = "Health", items = { tog("tB", "Tab two") } },
        { label = "Words", tab = "Text", items = { tog("tC", "Tab three") } },
        { label = "Icons", tab = "Extras", items = { tog("tD", "Tab four") } },
    } }
end

-- Two narrow cards, a wide one, two narrow ones: two bands of columns.
local function bandsPage()
    return { id = "bands", label = "Bands", desc = "A page with a wide card.", groups = {
        { label = "Band A", items = { tog("bA", "Band A switch") } },
        { label = "Band B", items = { tog("bB", "Band B switch") } },
        { label = "Band wide", wide = true, items = { tog("bC", "Band wide switch") } },
        { label = "Band D", items = { tog("bD", "Band D switch") } },
        { label = "Band E", items = { tog("bE", "Band E switch") } },
    } }
end

local function defaults()
    return { zStyle = true, zMatch = false, zWidth = 400, zHeight = 180, zGlow = true, zBtn = true, zCopy = true,
             zSecond = true, zHides = true, zSWidth = 300, zPlain = true, zExtra = true,
             tA = true, tB = true, tC = true, tD = true, bA = true, bB = true, bC = true, bD = true, bE = true }
end

-- The core, the modules asked for and a test module holding the pages above.
-- opts.modules: names for stub.Load ("all" for every one). opts.pad: controller on.
local function load(opts)
    opts = opts or {}
    local spec = { login = false, before = function() controller(opts.pad == true) end }
    local list = opts.modules == "all" and ALL or opts.modules or {}
    for _, name in ipairs(list) do spec[name] = true end
    local DUI = stub.Load(spec)
    DaylightUI:RegisterModule("OptTest", { label = "List test", defaults = defaults(),
        options = { pages = { listPage(), tabsPage(), bandsPage() } } })
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    stub.RunTimers()
    return DUI, DUI.OptionsPanel
end

-- Runs every mover until nothing moves (or secs run out).
local function settle(DUI, secs)
    stub.RunTimers()
    for _ = 1, math.floor((secs or 3) / 0.05) do
        local busy = false
        for _, d in ipairs({ DUI.Motion.Driver() or false, DUI.Win.Feel.Driver() or false,
                             DUI.Widgets.FlashDriver() or false }) do
            if d and d:GetScript("OnUpdate") then
                busy = true
                stub.RunOnUpdate(d, 0.05)
            end
        end
        if not busy then return end
    end
end

-- The column layout's numbers must be there before anything here means anything.
local function columns(DUI)
    local W = DUI.Widgets
    T.eq(W.ROW_HEIGHT, 30, "30 px rows (W.ROW_HEIGHT)")
    T.eq(W.COLUMN_MIN, 380, "a column is at least 380 px (W.COLUMN_MIN)")
    T.eq(W.CARD_GAP, 8, "8 px between cards and between columns (W.CARD_GAP)")
end

-- How many columns a page this wide gets, and how wide each is.
local function grid(W, width)
    local gap = W.CARD_GAP
    local n = math.max(1, math.floor((width + gap) / (W.COLUMN_MIN + gap)))
    return n, math.min(COLUMN_MAX, (width - (n - 1) * gap) / n)
end

local function cardOf(pf, label)
    for _, card in ipairs(pf.cards) do
        if card.group.label == label or string.find(tostring(card.group.label), label, 1, true) then return card end
    end
end

local function rowOf(card, key)
    for _, row in ipairs(card.rows) do
        if row.item.key == key then return row end
    end
end

local function fontSize(fs) return fs and fs.__font and fs.__font[2] end

local function vOff(point, h)
    point = point or "TOPLEFT"
    if point:find("TOP") then return 0 elseif point:find("BOTTOM") then return -h end
    return -h / 2
end
local function hOff(point, w)
    point = point or "TOPLEFT"
    if point:find("LEFT") then return 0 elseif point:find("RIGHT") then return w end
    return w / 2
end

local function pointOf(f, side)
    if side then
        for i = 1, f:GetNumPoints() do
            local p, rel, rp, x, y = f:GetPoint(i)
            if p and p:find(side) then return p, rel, rp, x, y end
        end
    end
    return f:GetPoint(1)
end

-- f's top edge in px from root's top (negative below), following anchors.
local function topIn(f, root)
    local y, cur = 0, f
    for _ = 1, 40 do
        if cur == root then return y end
        local p, rel, rp, _, oy = pointOf(cur)
        if not p then return nil end
        rel = rel or cur:GetParent()
        if not rel then return nil end
        y = y + vOff(rp, rel:GetHeight()) + (oy or 0) - vOff(p, cur:GetHeight())
        cur = rel
    end
end

local function leftIn(f, root)
    local x, cur, side = 0, f, "LEFT"
    for _ = 1, 40 do
        if cur == root then return x end
        local p, rel, rp, ox = pointOf(cur, side)
        side = nil
        if not p then return nil end
        rel = rel or cur:GetParent()
        if not rel then return nil end
        x = x + hOff(rp, rel:GetWidth()) + (ox or 0) - hOff(p, cur:GetWidth())
        cur = rel
    end
end

-- Every shown card of the page in view, placed as the columns rule says: in
-- the page's own order, each into the shortest column so far (a tie: the
-- leftmost), right under that column's last card; a wide card across the
-- whole width under the tallest column, the columns starting again under it.
-- No card narrower than a column's least (unless the page is), none wider
-- than 620 but a wide one, no two overlapping, and the list as tall as its
-- tallest column. Returns that height.
-- kept: after a setting flipped on the page in view, cards keep the column
-- they were in (only the cards under a change move), so each card's column is
-- read from where it sits and checked to be a real column, stacked right
-- under that column's last card.
local function checkColumns(DUI, P, where, kept)
    local W = DUI.Widgets
    local gap = W.CARD_GAP
    local pf = P.PageFrame()
    local width = P.ContentWidth()
    local n, colW = grid(W, width)
    local page = DaylightUI.Options.GetPage(P.Current())
    local heights, boxes = {}, {}
    for c = 1, n do heights[c] = 0 end
    local function tallest()
        local m = 0
        for c = 1, n do m = math.max(m, heights[c]) end
        return m
    end
    local lastCol
    for i, card in ipairs(pf.cards) do
        T.eq(card.group, page.groups[i], where .. ": card " .. i .. " is the page's group " .. i)
        if card:IsShown() then
            local name = where .. ": " .. tostring(card.group.label)
            local x, y, w, col
            if card.wide then
                x, y, w = 0, tallest(), width
            elseif kept then
                col = math.floor((card.offsetX or 0) / (colW + gap) + 0.5) + 1
                T.truthy(col >= 1 and col <= n, name .. " is in one of the " .. n .. " columns")
                col = math.max(1, math.min(n, col))
                x, y, w = (col - 1) * (colW + gap), heights[col], colW
            elseif card.group.stack and lastCol then
                -- Stacked right under the card placed before it (a pick list's strip and cards).
                col = lastCol
                x, y, w = (col - 1) * (colW + gap), heights[col], colW
            else
                col = 1
                for c = 2, n do
                    if heights[c] < heights[col] then col = c end
                end
                x, y, w = (col - 1) * (colW + gap), heights[col], colW
            end
            lastCol = col
            T.near(card:GetWidth(), w, 1, name .. (card.wide and " spans every column"
                or (" is one of " .. n .. " columns' width")))
            T.near(card.offsetX or 0, x, 1.5, name .. (col and (" sits in column " .. col) or " starts at the left edge"))
            T.near(card.offsetY or 0, y, 0.5, name .. (y > 0 and " sits 8 px under the card above it" or " is at the top"))
            if not card.wide then
                if width >= W.COLUMN_MIN then
                    T.truthy(card:GetWidth() >= W.COLUMN_MIN - 0.5, name .. " is at least a column's least ("
                        .. card:GetWidth() .. ")")
                end
                T.truthy(card:GetWidth() <= COLUMN_MAX + 0.5, name .. " is at most 620 (" .. card:GetWidth() .. ")")
            end
            local h = card.goalH or card:GetHeight()
            boxes[#boxes + 1] = { name, card.offsetX or 0, card.offsetY or 0, card:GetWidth(), h }
            local below = y + h + gap
            if card.wide then
                for c = 1, n do heights[c] = below end
            else
                heights[col] = below
            end
        end
    end
    for i = 1, #boxes do
        for j = i + 1, #boxes do
            local a, b = boxes[i], boxes[j]
            local apart = a[2] + a[4] <= b[2] + 0.5 or b[2] + b[4] <= a[2] + 0.5
                or a[3] + a[5] <= b[3] + 0.5 or b[3] + b[5] <= a[3] + 0.5
            T.truthy(apart, a[1] .. " and " .. b[1] .. " do not overlap")
        end
    end
    local tall = math.max(0, tallest() - gap)
    T.truthy(pf:GetHeight() >= tall - 0.5, where .. ": the list reaches its tallest column")
    return tall
end

-- The cards under this one in its own column, top first.
local function under(pf, card)
    local out = {}
    for _, other in ipairs(pf.cards) do
        if other ~= card and other:IsShown() and math.abs((other.offsetX or 0) - (card.offsetX or 0)) < 1
            and (other.offsetY or 0) > (card.offsetY or 0) then out[#out + 1] = other end
    end
    table.sort(out, function(a, b) return a.offsetY < b.offsetY end)
    return out
end

-- ---------------------------------------------------------------------
-- Columns
-- ---------------------------------------------------------------------

test("at the default size a page's cards flow into two columns of 394, each card into the shorter one", function()
    local DUI, P = load({ modules = { "chat" } })
    columns(DUI)
    P.Show("OptTest.list")
    settle(DUI)
    T.near(P.ContentWidth(), 796, 1, "a 1000 px window's page is 796 wide")
    local pf = P.PageFrame()
    local order = {}
    for _, card in ipairs(pf.cards) do
        if card:IsShown() then order[#order + 1] = card.group.label end
    end
    T.eq(table.concat(order, ", "), "Panel, Buttons, Second panel, Plain, Extra", "the page's own order")
    checkColumns(DUI, P, "test page")
    local panel, buttons, second = cardOf(pf, "Panel"), cardOf(pf, "Buttons"), cardOf(pf, "Second panel")
    local plain, extra = cardOf(pf, "Plain"), cardOf(pf, "Extra")
    T.near(panel:GetWidth(), 394, 1, "two columns of 394")
    T.near(buttons.offsetX, 402, 1.5, "Buttons beside Panel, 8 px over")
    T.near(buttons.offsetY, 0, 0.5, "at the top")
    T.near(second.offsetX, 402, 1.5, "Second panel under the shorter Buttons")
    T.near(plain.offsetX or 0, 0, 1.5, "Plain under Panel, now the shorter column")
    T.near(extra.offsetX, 402, 1.5, "Extra back in the second column")
    P.Show("Chat.chat")
    settle(DUI)
    checkColumns(DUI, P, "Chat")
end)

test("a wider window gives a third column; a row hiding moves only the cards under it in its column", function()
    local DUI, P = load()
    columns(DUI)
    P.Show("OptTest.list")
    settle(DUI)
    local pf = P.PageFrame()
    local panel, buttons, second = cardOf(pf, "Panel"), cardOf(pf, "Buttons"), cardOf(pf, "Second panel")
    local plain, extra = cardOf(pf, "Plain"), cardOf(pf, "Extra")
    local spots = {}
    for _, card in ipairs({ panel, buttons, second, plain, extra }) do spots[card] = { card.offsetX or 0, card.offsetY } end
    DUI:Set("OptTest", "zStyle", false)   -- hides the glow row in Panel
    settle(DUI)
    local glow = rowOf(panel, "zGlow")
    T.falsy(glow:IsShown(), "the glow row hid")
    T.near(panel.offsetY, 0, 0.5, "the card it hid from stays at the top")
    T.near(plain.offsetY, spots[plain][2] - glow:GetHeight(), 0.5, "the card under it in its column moves up by the row")
    T.near(plain.offsetX or 0, spots[plain][1], 0.5, "and stays in its column")
    for _, card in ipairs({ buttons, second, extra }) do
        T.near(card.offsetY, spots[card][2], 0.5, card.group.label .. ", in the other column, stays put")
    end
    checkColumns(DUI, P, "after the row hid")
    DUI:Set("OptTest", "zStyle", true)
    P.Resize(1400, 800)
    settle(DUI)
    local n, colW = grid(DUI.Widgets, P.ContentWidth())
    T.eq(n, 3, "three columns at 1400 (" .. P.ContentWidth() .. ")")
    T.near(panel:GetWidth(), colW, 1, "sharing the width")
    T.near(second.offsetX, 2 * (colW + 8), 1.5, "Second panel in the third column")
    checkColumns(DUI, P, "1400 wide")
end)

test("a wide card spans every column and starts a new band; the cards after it fill the columns again under it", function()
    local DUI, P = load()
    columns(DUI)
    P.Show("OptTest.bands")
    settle(DUI)
    local pf = P.PageFrame()
    local a, b, wide = cardOf(pf, "Band A"), cardOf(pf, "Band B"), cardOf(pf, "Band wide")
    local d, e = cardOf(pf, "Band D"), cardOf(pf, "Band E")
    T.truthy(wide.wide, "a group asking for it is wide (card.wide)")
    T.near(a.offsetX or 0, 0, 1.5); T.near(a.offsetY, 0, 0.5, "A top left")
    T.near(b.offsetX, 402, 1.5); T.near(b.offsetY, 0, 0.5, "B beside it")
    T.near(wide.offsetX or 0, 0, 0.5, "the wide card from the left edge")
    T.near(wide:GetWidth(), 796, 0.5, "across the whole page")
    T.near(wide.offsetY, a.offsetY + a:GetHeight() + 8, 0.5, "8 px under the band above")
    local below = wide.offsetY + wide:GetHeight() + 8
    T.near(d.offsetX or 0, 0, 1.5); T.near(d.offsetY, below, 0.5, "D starts the new band on the left")
    T.near(e.offsetX, 402, 1.5); T.near(e.offsetY, below, 0.5, "E beside it")
    checkColumns(DUI, P, "bands")
    P.Show("gradients")
    settle(DUI)
    local n = 0
    for _, card in ipairs(P.PageFrame().cards) do
        if card:IsShown() and card.wide then n = n + 1 end
    end
    T.truthy(n > 0, "the color pairs' cards are wide")
    checkColumns(DUI, P, "gradients")
end)

-- ---------------------------------------------------------------------
-- The card
-- ---------------------------------------------------------------------

test("a card's title line, description and rows sit where the drawing puts them", function()
    local DUI, P = load()
    local INK, W = DUI.Style.INK, DUI.Widgets
    P.Show("OptTest.list")
    settle(DUI)
    local pf = P.PageFrame()
    local panel, buttons = cardOf(pf, "Panel"), cardOf(pf, "Buttons")
    -- The title: 15 px, white, 9 px from the top, 14 px in.
    T.eq(fontSize(panel.title), 15, "the title is 15 px (Style.SIZE.head)")
    T.rgb(panel.title.__textColor, INK.TITLE, "the title is white")
    T.near(topIn(panel.title, panel), -9, 1, "9 px over the title")
    T.near(leftIn(panel.title, panel), 14, 0.5, "14 px in")
    -- The description: 12 px in the off color, 4 px under the 18 px title line.
    T.truthy(panel.desc and panel.desc:IsShown(), "the description shows")
    T.eq(fontSize(panel.desc), 12, "the description is 12 px")
    T.rgb(panel.desc.__textColor, INK.OFF, "in the off color")
    T.near(topIn(panel.desc, panel), -(9 + 18 + 4), 1, "4 px under the title line")
    T.near(leftIn(panel.desc, panel), 14, 0.5)
    local h = panel.desc:GetStringHeight()
    h = math.max(16, math.ceil(type(h) == "number" and h or 0))
    T.near(panel.top, 9 + 18 + 4 + h + 9, 1, "rows start 9 px under the description (card.top)")
    T.near(buttons.top, 36, 1, "no description: rows start under the 36 px title line")
    -- Rows: 30 tall, a line above each, label 14 px in.
    T.eq(W.ROW_HEIGHT, 30, "W.ROW_HEIGHT")
    for _, card in ipairs({ panel, buttons }) do
        local y = card.top
        for _, row in ipairs(card.rows) do
            if row:IsShown() then
                local name = card.group.label .. " / " .. row.item.label
                T.eq(row:GetHeight(), 30, name .. " is 30 tall")
                T.near(row.offsetY, y, 0.5, name .. " right under the row before")
                T.truthy(row.line:IsShown(), name .. " has its line above, the first row too")
                T.near(leftIn(row.label, row), 14, 0.5, name .. ": label 14 px in")
                y = y + row:GetHeight()
            end
        end
        T.near(card.goalH or card:GetHeight(), y, 1, card.group.label .. " ends at its last row, no padding under it")
    end
end)

test("rows are 30 px and grow for a label that wraps", function()
    local DUI, P = load({ modules = { "module" } })
    P.Show("UnitFrames.player")
    local _, row = P.PageFrame().Find("player.width")
    T.eq(row:GetHeight(), 30)
    row.label.GetStringHeight = function() return 30 end   -- two lines
    row.Measure()
    T.truthy(row:GetHeight() > 30, "a wrapped label grows the row (" .. row:GetHeight() .. ")")
    T.truthy(row:GetHeight() >= 30 + 8, "with room above and under its two lines")
end)

test("a card's own switch sits on its title line, 14 px in, and is not also a row", function()
    local DUI, P = load()
    P.Show("OptTest.list")
    settle(DUI)
    local card = cardOf(P.PageFrame(), "Second panel")
    T.truthy(card.switch, "the card's switch (card.switch)")
    T.truthy(card.switch:IsShown(), "it shows")
    T.eq(card.switch:GetWidth(), 30, "30 wide")
    T.eq(card.switch:GetHeight(), 16, "16 tall")
    local x = leftIn(card.switch, card)
    T.near(x + 30, card:GetWidth() - 14, 0.5, "its right edge 14 px in")
    T.near(topIn(card.switch, card), -(9 + 9 - 8), 1, "centered on the 18 px title line")
    T.eq(card.switch.on, true, "on, as saved")
    T.falsy(rowOf(card, "zSecond"):IsShown(), "its setting has no row of its own")
    T.truthy(rowOf(card, "zHides"):IsShown(), "the card's other rows show")
    T.isnil(cardOf(P.PageFrame(), "Panel").switch, "a card without one has none")
    card.switch:Click()
    settle(DUI)
    T.eq(DUI:Get("OptTest", "zSecond"), false, "a click flips the setting")
end)

test("a card whose switch is off closes to its title line and switch; only the cards under it in its column move", function()
    local DUI, P = load()
    local INK = DUI.Style.INK
    columns(DUI)
    P.Show("OptTest.list")
    settle(DUI)
    local pf = P.PageFrame()
    local card, extra, plain = cardOf(pf, "Second panel"), cardOf(pf, "Extra"), cardOf(pf, "Plain")
    T.eq(under(pf, card)[1], extra, "Extra sits under Second panel in its column")
    T.falsy(math.abs((plain.offsetX or 0) - (card.offsetX or 0)) < 1, "Plain is in the other column")
    local plainY = plain.offsetY
    DUI:Set("OptTest", "zHides", false)
    DUI:Set("OptTest", "zSWidth", 250)
    settle(DUI)
    local openH = card.goalH or card:GetHeight()
    card.switch:Click()
    settle(DUI)
    T.truthy(card.closed, "closed (card.closed)")
    T.near(card:GetHeight(), 38, 0.5, "36 px inside its 1 px edges")
    T.rgb(card.title.__textColor, INK.LABEL, "the title tan")
    T.truthy(card.switch:IsShown() and card.switch.on == false, "the switch shows, off")
    T.falsy(card.desc and card.desc:IsShown(), "no description")
    for _, row in ipairs(card.rows) do T.falsy(row:IsShown(), row.item.label .. " is put away") end
    T.falsy(card.more and card.more:IsShown(), "no More line")
    T.near(extra.offsetY, card.offsetY + 38 + 8, 0.5, "the card under it moves up")
    T.near(plain.offsetY, plainY, 0.5, "the other column stays put")
    T.eq(DUI:Get("OptTest", "zHides"), false, "the rows keep their settings")
    T.eq(DUI:Get("OptTest", "zSWidth"), 250)
    checkColumns(DUI, P, "closed", true)
    card.switch:Click()
    settle(DUI)
    T.falsy(card.closed, "open again")
    T.near(card:GetHeight(), openH, 0.5, "at its old height")
    T.rgb(card.title.__textColor, INK.TITLE, "the title white again")
    T.truthy(rowOf(card, "zHides"):IsShown() and rowOf(card, "zSWidth"):IsShown(), "its rows are back")
    T.near(extra.offsetY, card.offsetY + openH + 8, 0.5, "the card under it moves back down")
    T.eq(DUI:Get("OptTest", "zHides"), false)
    T.eq(DUI:Get("OptTest", "zSWidth"), 250)
    -- Closed from a saved profile: the page opens with the card already closed.
    DUI:Set("OptTest", "zSecond", false)
    P.Show("home")
    P.Show("OptTest.list")
    T.truthy(card.closed, "opened closed")
    T.near(card:GetHeight(), 38, 0.5)
end)

test("a hidden row stays out and a row another setting turns off is dimmed", function()
    local DUI, P = load()
    local INK = DUI.Style.INK
    P.Show("OptTest.list")
    settle(DUI)
    local panel = cardOf(P.PageFrame(), "Panel")
    T.truthy(rowOf(panel, "zGlow"):IsShown(), "shown while its setting allows")
    DUI:Set("OptTest", "zStyle", false)
    settle(DUI)
    T.falsy(rowOf(panel, "zGlow"):IsShown(), "hidden: not in the list")
    local width = rowOf(panel, "zWidth")
    T.falsy(width.disabled, "awake while Match is off")
    DUI:Set("OptTest", "zMatch", true)
    settle(DUI)
    T.truthy(width.disabled, "off while Match is on")
    T.truthy(width:IsShown(), "still listed")
    local c = width.label.__textColor
    local dimText = c and math.abs(c[1] - INK.OFF[1]) < 1e-6 and math.abs(c[2] - INK.OFF[2]) < 1e-6
    T.truthy(width:GetAlpha() < 1 or dimText, "dimmed")
end)

-- ---------------------------------------------------------------------
-- Tabs, the sample, jumps, search and plugins
-- ---------------------------------------------------------------------

test("a page with tabs shows only the picked tab's cards, from the top of the columns", function()
    local DUI, P = load()
    columns(DUI)
    P.Show("OptTest.tabs")
    settle(DUI)
    local pf = P.PageFrame()
    T.truthy(P.Tabs():IsShown(), "the tab row")
    T.eq(pf.tab, "Basics")
    T.truthy(cardOf(pf, "Size"):IsShown() and cardOf(pf, "Health"):IsShown(), "Basics' two cards")
    T.isnil(cardOf(pf, "Words"), "no other tab's: not even made yet")
    T.isnil(cardOf(pf, "Icons"))
    T.near(cardOf(pf, "Health").offsetY, 0, 0.5, "Health beside Size, at the top")
    checkColumns(DUI, P, "Basics")
    P.SetTab("Text")
    settle(DUI)
    T.truthy(cardOf(pf, "Words"):IsShown())
    T.falsy(cardOf(pf, "Size"):IsShown())
    T.near(cardOf(pf, "Words").offsetY, 0, 0.5, "at the top")
    T.near(cardOf(pf, "Words").offsetX or 0, 0, 0.5, "in the first column")
    checkColumns(DUI, P, "Text")
end)

-- ---------------------------------------------------------------------
-- A tab's cards are made the first time it shows
-- ---------------------------------------------------------------------

-- A page whose rows on one tab follow a setting on another: Width is off
-- while Lazy A (Basics) is off, Lazy C (Extras) is hidden while Lazy B (Text)
-- is off.
local function lazyPage()
    return { id = "lazy", label = "Lazy", desc = "Tabs made on first pick.", groups = {
        { label = "Look", tab = "Basics", items = { tog("lA", "Lazy A") } },
        { label = "Words", tab = "Text", items = { tog("lB", "Lazy B"),
            sld("lW", "Lazy width", { disabled = function(get) return get("lA") == false end }) } },
        { label = "Icons", tab = "Extras", items = {
            tog("lC", "Lazy C", { hidden = function(get) return get("lB") == false end }), tog("lD", "Lazy D") } },
    } }
end

local function loadLazy(opts)
    opts = opts or {}
    local spec = { login = false, before = function() controller(opts.pad == true) end }
    for _, name in ipairs(opts.modules or {}) do spec[name] = true end
    local DUI = stub.Load(spec)
    DaylightUI:RegisterModule("LazyTest", { label = "Lazy test",
        defaults = { lA = true, lB = true, lW = 300, lC = true, lD = true },
        options = { pages = { lazyPage() } } })
    if opts.before then opts.before(DUI) end
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    stub.RunTimers()
    return DUI, DUI.OptionsPanel
end

-- Counts frames made while fn runs.
local function framesMade(fn)
    local n, real = 0, _G.CreateFrame
    _G.CreateFrame = function(...) n = n + 1; return real(...) end
    local ok, err = pcall(fn)
    _G.CreateFrame = real
    if not ok then error(err, 0) end
    return n
end

-- The cards made so far on a tab.
local function tabOf(pf, name)
    local list = {}
    for _, card in ipairs(pf.cards) do
        if card.tab == name then list[#list + 1] = card end
    end
    return list
end

test("opening a page with tabs makes only the picked tab's cards", function()
    local DUI, P = loadLazy({ modules = { "module" } })
    local made = framesMade(function() P.Show("UnitFrames.party"); settle(DUI) end)
    local pf = P.PageFrame()
    T.truthy(pf.tabs and #pf.tabs >= 4, "Party has tabs")
    local groups = #pf.page.groups
    T.truthy(#pf.cards < groups, "fewer cards than groups (" .. #pf.cards .. " of " .. groups .. ")")
    for _, card in ipairs(pf.cards) do T.eq(card.tab, pf.tab, card.group.label .. " is on the picked tab") end
    local rest = framesMade(function()
        for _, name in ipairs(pf.tabs) do pf.Build(name) end
    end)
    T.eq(#pf.cards, groups, "every card once every tab is made")
    T.truthy(made * 3 < made + rest, "the first click made under a third of the page (" .. made .. " of " .. made + rest .. ")")
end)

test("a tab's cards are made the first time it is picked and never again", function()
    local DUI, P = loadLazy()
    P.Show("LazyTest.lazy")
    settle(DUI)
    local pf = P.PageFrame()
    T.eq(#pf.cards, 1, "Basics only")
    P.Show("home"); settle(DUI)
    P.Show("LazyTest.lazy"); settle(DUI)
    local first = framesMade(function() P.SetTab("Text"); settle(DUI) end)
    T.truthy(first > 0, "Text's cards made on its first pick")
    T.eq(#tabOf(pf, "Text"), 1)
    T.truthy(tabOf(pf, "Text")[1]:IsShown(), "and shown")
    local again = framesMade(function()
        P.SetTab("Basics"); settle(DUI)
        P.SetTab("Text"); settle(DUI)
        P.Show("home"); settle(DUI)
        P.Show("LazyTest.lazy"); settle(DUI)
        P.SetTab("Text"); settle(DUI)
    end)
    T.eq(again, 0, "nothing made again")
    T.eq(#pf.cards, 2, "Basics and Text, Extras still not made")
end)

test("a setting changed while its tab was not in view shows its new value when the tab is picked", function()
    local DUI, P = loadLazy()
    local O = DUI.Options
    P.Show("LazyTest.lazy")
    settle(DUI)
    local pf = P.PageFrame()
    P.SetTab("Text"); settle(DUI)
    P.SetTab("Extras"); settle(DUI)
    P.SetTab("Basics"); settle(DUI)
    local words, icons = tabOf(pf, "Text")[1], tabOf(pf, "Extras")[1]
    local b = rowOf(words, "lB")
    local w = rowOf(words, "lW")
    local c = rowOf(icons, "lC")
    T.truthy(b.control.on and not w.disabled, "as they were")
    -- Set elsewhere (a module's command, the setup guide), and a rule on
    -- another tab: Lazy A off turns Width off.
    DUI:Set("LazyTest", "lB", false)
    rowOf(tabOf(pf, "Basics")[1], "lA").control:Click()
    settle(DUI)
    T.eq(DUI:Get("LazyTest", "lA"), false)
    P.SetTab("Text"); settle(DUI)
    T.falsy(b.control.on, "Lazy B reads off")
    T.truthy(b.reset:IsShown(), "with its reset arrow")
    T.truthy(w.disabled, "Width is off now that Lazy A is")
    P.SetTab("Extras"); settle(DUI)
    T.falsy(c:IsShown(), "Lazy C hidden now that Lazy B is off")
    -- Saved settings swapped in place (a profile copied in), then the window refreshed.
    P.SetTab("Basics"); settle(DUI)
    local db = DUI:GetModule("LazyTest").db
    db.lD = false
    P.Refresh(); settle(DUI)
    P.SetTab("Extras"); settle(DUI)
    T.falsy(rowOf(icons, "lD").control.on, "a profile's value shows")
    -- Reset page from Basics puts the other tabs back too.
    P.SetTab("Basics"); settle(DUI)
    P.ResetButton():Click()
    stub.Advance(1)   -- a real second click, not a double-click
    P.ResetButton():Click()
    settle(DUI)
    P.SetTab("Text"); settle(DUI)
    T.truthy(b.control.on, "reset: Lazy B on")
    T.falsy(b.reset:IsShown(), "no reset arrow")
    T.falsy(w.disabled, "Width awake")
    T.eq(O.Get(O.GetPage("LazyTest.lazy"), w.item), 300)
end)

test("showing a page made before reads only the tab in view; a card laid out from another tab is read first", function()
    local DUI, P = loadLazy()
    P.Show("LazyTest.lazy")
    settle(DUI)
    local pf = P.PageFrame()
    P.SetTab("Text"); settle(DUI)
    P.SetTab("Extras"); settle(DUI)
    P.Show("home"); settle(DUI)
    local reads = {}
    for _, card in ipairs(pf.cards) do
        local refresh = card.Refresh
        card.Refresh = function(...) reads[card.tab] = (reads[card.tab] or 0) + 1; return refresh(...) end
    end
    P.Show("LazyTest.lazy")
    settle(DUI)
    T.eq(pf.tab, "Basics")
    T.truthy((reads.Basics or 0) > 0, "Basics read")
    T.isnil(reads.Text, "Text not read")
    T.isnil(reads.Extras, "Extras not read")
    -- Design mode lays out a picked piece's card from any tab after a
    -- refresh that skipped it.
    DUI:Set("LazyTest", "lD", false)
    settle(DUI)
    local icons = tabOf(pf, "Extras")[1]
    reads.Extras = 0
    pf.SetFilter({ [icons] = true })
    pf.Layout("")
    T.truthy(icons:IsShown(), "laid out")
    T.eq(reads.Extras, 1, "read once, first")
    T.falsy(rowOf(icons, "lD").control.on, "with the value set meanwhile")
    pf.SetFilter(nil)
    P.Refresh()
end)

test("Reset page resets settings on tabs never opened", function()
    local DUI, P = loadLazy()
    DUI:Set("LazyTest", "lD", false)
    DUI:Set("LazyTest", "lW", 450)
    P.Show("LazyTest.lazy")
    settle(DUI)
    local pf = P.PageFrame()
    T.falsy(pf.Built("Extras") or pf.Built("Text"), "only Basics made")
    T.truthy(P.ResetButton():IsShown(), "Reset page offered: the page has changed settings")
    P.ResetButton():Click()
    stub.Advance(1)   -- a real second click, not a double-click
    P.ResetButton():Click()
    settle(DUI)
    T.eq(DUI:Get("LazyTest", "lD"), true, "Extras' setting reset")
    T.eq(DUI:Get("LazyTest", "lW"), 300, "Text's setting reset")
end)

test("a jump to a row on a tab not made yet makes it, opens it and lights the row", function()
    local DUI, P = loadLazy()
    P.Show("LazyTest.lazy")
    settle(DUI)
    local pf = P.PageFrame()
    T.falsy(pf.Built("Extras"))
    local lit = P.JumpTo({ "lD" })
    settle(DUI)
    T.eq(pf.tab, "Extras", "its tab opens")
    T.eq(#lit, 1, "the row lit")
    T.eq(lit[1], rowOf(tabOf(pf, "Extras")[1], "lD"))
    T.truthy(lit[1]:IsShown(), "on screen")
    -- From outside the window: the API (plugins, the setup guide, /dui words).
    P.Toggle()
    DUI.Motion.SettleFade(P.Frame())
    DUI.API.OpenOptions("LazyTest.lazy", "lW")
    settle(DUI)
    T.eq(pf.tab, "Text", "the API's jump opens Text")
    T.truthy(rowOf(tabOf(pf, "Text")[1], "lW"):IsShown())
end)

test("a plugin's card on a tab not made yet appears when the tab is picked", function()
    local DUI, P = loadLazy({ before = function(DUI)
        DaylightUI:RegisterModule("MyHeals", { label = "MyHeals", defaults = { on = false } })
    end })
    local v = DUI.API.For("MyHeals")
    T.eq(v.AddOptionsGroup("LazyTest.lazy", { label = "Heals", items = {
        { type = "toggle", key = "on", label = "Show heals", desc = "Shows the heals.", default = false } } }, "Icons"), true)
    P.Show("LazyTest.lazy")
    settle(DUI)
    local pf = P.PageFrame()
    T.isnil(cardOf(pf, "Heals"), "not made with Basics")

    P.SetTab("Extras")
    settle(DUI)
    local heals = cardOf(pf, "Heals")
    T.truthy(heals and heals:IsShown(), "made and shown with Extras")
    T.eq(heals.tab, "Extras")
    T.eq(heals.rows[1].control.on, false, "reads its setting")
end)

test("nothing is made while the window sits open", function()
    local DUI, P = loadLazy({ modules = { "module" } })
    P.Show("UnitFrames.party")
    settle(DUI)
    local made = framesMade(function()
        for _ = 1, 40 do
            stub.Advance(0.25)
            stub.RunTimers()
            settle(DUI, 0.25)
        end
    end)
    T.eq(made, 0, "no tab made in the background")
    T.eq(#P.PageFrame().cards, #(function()
        local out = {}
        for _, card in ipairs(P.PageFrame().cards) do if card.tab == P.PageFrame().tab then out[#out + 1] = card end end
        return out
    end)(), "still only the picked tab's cards")
end)

test("in controller mode a tab's cards are made off the window, then the page comes back", function()
    local DUI, P = loadLazy({ pad = true })
    P.Show("LazyTest.lazy")
    settle(DUI)
    local pf, win = P.PageFrame(), P.Frame()
    local scroll = pf:GetParent()
    local inside, real = 0, _G.CreateFrame
    _G.CreateFrame = function(kind, name, parent, ...)
        local p = parent
        while p do
            if p == win then inside = inside + 1; break end
            p = p:GetParent()
        end
        return real(kind, name, parent, ...)
    end
    local ok, err = pcall(function()
        P.SetTab("Text")
        settle(DUI)
    end)
    _G.CreateFrame = real
    if not ok then error(err, 0) end
    T.truthy(pf.Built("Text"), "Text made")
    T.eq(inside, 0, "nothing made inside the window")
    T.eq(pf:GetParent(), scroll, "the page is back in its scroll")
    T.truthy(tabOf(pf, "Text")[1]:IsVisible(), "and its new card shows")
end)

test("a page with a live sample keeps it above the columns", function()
    local DUI, P = load({ modules = { "module" } })
    columns(DUI)
    P.Show("UnitFrames.target")
    settle(DUI)
    local strip, f = P.Strip(), P.Frame()
    T.truthy(strip:IsShown(), "the sample shows")
    local scroll = P.PageFrame():GetParent()
    local s, l = topIn(strip, f), topIn(scroll, f)
    T.truthy(s and l, "both hang off the window")
    T.truthy(l <= s - strip:GetHeight() + 0.5, "the list starts under the sample (" .. l .. " vs " .. s .. ")")
    checkColumns(DUI, P, "Target")
end)

test("a jump to a setting scrolls to its row in whichever column and lights it; inside a closed card it changes nothing", function()
    local DUI, P = load()
    columns(DUI)
    P.Show("OptTest.list")
    settle(DUI)
    local pf = P.PageFrame()
    local lit = P.JumpTo({ "zPlain" })
    T.eq(#lit, 1, "the row lit")
    T.eq(lit[1], rowOf(cardOf(pf, "Plain"), "zPlain"))
    T.truthy(lit[1].flash and lit[1].flash:IsShown(), "lit up")
    local extra = cardOf(pf, "Extra")
    T.truthy((extra.offsetX or 0) > 1, "Extra is in the second column")
    lit = P.JumpTo({ "zExtra" })
    T.eq(#lit, 1, "a row in the second column lit")
    T.eq(lit[1], rowOf(extra, "zExtra"))
    T.truthy(lit[1].flash and lit[1].flash:IsShown(), "lit up")
    local scroll = pf:GetParent()
    T.truthy(scroll:GetVerticalScroll() <= extra.offsetY + 0.5, "scrolled no further than its card")
    DUI:Set("OptTest", "zSecond", false)
    settle(DUI)
    local card = cardOf(pf, "Second panel")
    T.truthy(card.closed)
    local before = #stub.errors
    lit = P.JumpTo({ "zHides" })
    for _, row in ipairs(lit) do T.truthy(row:IsShown(), "only rows on screen light") end
    T.eq(DUI:Get("OptTest", "zSecond"), false, "the card's switch is left as the player set it")
    T.truthy(card:IsShown(), "the card shows")
    T.truthy(scroll:GetVerticalScroll() <= card.offsetY + 0.5, "scrolled no further than the card")
    T.eq(#stub.errors, before, tostring(stub.errors[before + 1]))
end)

test("search results still draw live 30 px rows you can change in place", function()
    local DUI, P = load()
    P.Show("OptTest.list")
    settle(DUI)
    P.Search("zephyr")
    local res = P.Results()
    T.truthy(res:IsShown(), "the results")
    local row = res.Row("zHeight")
    T.truthy(row and row:IsShown(), "a live row for Zephyr height")
    T.eq(row:GetHeight(), 30, "30 tall, as on the page")
    local box = row.control.box
    box:SetText("250")
    box:GetScript("OnEnterPressed")(box)
    T.eq(DUI:Get("OptTest", "zHeight"), 250, "changed in place")
end)

test("a plugin's card added after a named card takes its turn in the fill order right after it", function()
    local DUI = stub.Load({ login = false, chat = true })
    DaylightUI:RegisterModule("OptTest", { label = "List test", defaults = defaults(),
        options = { pages = { listPage() } } })
    DaylightUI:RegisterModule("MyHeals", { label = "MyHeals", defaults = { on = false } })
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    stub.RunTimers()
    local P = DUI.OptionsPanel
    columns(DUI)
    local v = DUI.API.For("MyHeals")
    T.eq(v.AddOptionsGroup("OptTest.list", { label = "Heals", items = {
        { type = "toggle", key = "on", label = "Show heals", desc = "Shows the heals.", default = false } } }, "Panel"), true)
    local chatPage = DUI.Options.GetPage("Chat.chat")
    local first = chatPage.groups[1].label
    T.eq(v.AddOptionsGroup("Chat.chat", { label = "Heals", items = {
        { type = "toggle", key = "on", label = "Show heals", desc = "Shows the heals.", default = false } } }, first), true)
    for _, id in ipairs({ "OptTest.list", "Chat.chat" }) do
        P.Show(id)
        settle(DUI)
        local pf = P.PageFrame()
        local heals, at = nil, nil
        for i, card in ipairs(pf.cards) do
            if string.find(tostring(card.group.label), "Heals", 1, true) then heals, at = card, i end
        end
        T.truthy(heals, id .. ": the plugin's card")
        T.eq(at, 2, id .. ": right after the card it named")
        T.truthy(heals:IsShown(), id .. ": shown")
        checkColumns(DUI, P, id)
        if id == "OptTest.list" then
            T.near(heals.offsetX, 402, 1.5, id .. ": second in the fill order, beside Panel")
            T.near(heals.offsetY, 0, 0.5, id .. ": at the top")
        end
    end
end)

test("changing page or tab starts the list at the top; leaving a search goes back where it was", function()
    local DUI, P = load({ modules = { "module" } })
    P.Show("UnitFrames.target")
    settle(DUI)
    local scroll = P.PageFrame():GetParent()
    scroll:SetVerticalScroll(40)
    P.Search("width")
    P.Search("")
    T.eq(scroll:GetVerticalScroll(), 40, "back where it was")
    local pf = P.PageFrame()
    P.SetTab(pf.tabs[2])
    T.eq(scroll:GetVerticalScroll(), 0, "another tab: the top")
    scroll:SetVerticalScroll(40)
    P.Show("UnitFrames.player")
    T.eq(scroll:GetVerticalScroll(), 0, "another page: the top")
end)

-- ---------------------------------------------------------------------
-- Controller
-- ---------------------------------------------------------------------

test("the D-pad: stops in page order, top to bottom in each column; right and left cross to the nearest row; left of the first column the rail", function()
    local DUI, P = load({ pad = true })
    columns(DUI)
    P.Show("OptTest.list")
    settle(DUI)
    local pf = P.PageFrame()
    local rows = P.PadRows()
    T.truthy(#rows >= 9, "the page's rows are stops (" .. #rows .. ")")
    local index = {}
    for i, card in ipairs(pf.cards) do index[card] = i end
    local lastCard, lastY = 0, {}
    for i, row in ipairs(rows) do
        local card = row:GetParent()
        T.truthy((index[card] or 0) >= lastCard, "stop " .. i .. " in the page's card order")
        lastCard = index[card] or lastCard
        local col = math.floor((card.offsetX or 0) + 0.5)
        local y = (card.offsetY or 0) + (row.offsetY or 0)
        if lastY[col] then T.truthy(y > lastY[col], "stop " .. i .. " under the one before in its column") end
        lastY[col] = y
    end
    local panel, buttons = cardOf(pf, "Panel"), cardOf(pf, "Buttons")
    T.eq(rows[1], rowOf(panel, "zStyle"), "starts on the first card's first row")
    T.eq(P.FirstStop(), rows[1], "the first stop is top left")
    local jumps = {}
    _G.SMART_NAV_INPUT_DIRECTION = { RIGHT = { dirKey = "right" }, LEFT = { dirKey = "left" } }
    _G.SmartNavigation_AddJumpNavigationOverride = function(b, dir, to) jumps[b] = jumps[b] or {}; jumps[b][dir.dirKey] = to end
    _G.SmartNavigation_ClearJumpNavigationOverridesInDirection = function(b, dir) if jumps[b] then jumps[b][dir.dirKey] = nil end end
    -- Where the window lays each row out: the fake game doesn't place frames
    -- inside a scroll frame, so each row's spot comes from its card's.
    for _, r in ipairs(rows) do
        local card = r:GetParent()
        r.GetLeft = function() return 200 + (card.offsetX or 0) end
        r.GetTop = function() return 600 - ((card.offsetY or 0) + (r.offsetY or 0)) end
    end
    -- Panel's first row is 56 down; Buttons' rows 36 and 66: Copy is nearer.
    local style, copy = rowOf(panel, "zStyle"), rowOf(buttons, "zCopy")
    P.PadAim(style)
    T.eq(jumps[style] and jumps[style].right, copy, "right: the nearest row by height in the next column")
    T.eq(jumps[style] and jumps[style].left, P.RailRow("OptTest.list"), "left of the first column: the page in the rail")
    P.PadAim(copy)
    T.eq(jumps[copy] and jumps[copy].left, style, "and left comes back")
    T.isnil(jumps[copy] and jumps[copy].right, "nothing past the last column")
    -- Every row: right and left land on the nearest row of the neighboring column.
    local function nearest(r, side)
        local x, top = r:GetLeft(), r:GetTop()
        local column
        for _, o in ipairs(rows) do
            local l = o:GetLeft()
            if (l - x) * side > 20 and (not column or (l - column) * side < 0) then column = l end
        end
        if not column then return nil end
        local best, gap
        for _, o in ipairs(rows) do
            if math.abs(o:GetLeft() - column) <= 20 then
                local d = math.abs(o:GetTop() - top)
                if not best or d < gap then best, gap = o, d end
            end
        end
        return best, gap
    end
    for i, r in ipairs(rows) do
        P.PadAim(r)
        for _, side in ipairs({ 1, -1 }) do
            local want, gap = nearest(r, side)
            local got = jumps[r] and jumps[r][side == 1 and "right" or "left"]
            if want then
                T.truthy(got and math.abs(got:GetTop() - r:GetTop()) <= gap + 0.5,
                    "stop " .. i .. (side == 1 and " right" or " left") .. ": the nearest row across")
            elseif side == 1 then
                T.isnil(got, "stop " .. i .. ": nothing right of the last column")
            else
                T.eq(got, P.RailRow("OptTest.list"), "stop " .. i .. ": left of the first column is the rail")
            end
        end
    end
    local rail = P.RailRow("OptTest.list")
    P.PadAimList(rail)
    T.eq(jumps[rail] and jumps[rail].right, rows[1], "right from the rail enters the first column")
end)

-- ---------------------------------------------------------------------
-- Window sizes, scales and every page
-- ---------------------------------------------------------------------

-- Every row's label keeps room between the card's left and its control.
-- With measure on, a label also fits in the two lines a row gives it.
local function labelsFit(DUI, P, where, measure)
    local W = DUI.Widgets
    local pf = P.PageFrame()
    for _, card in ipairs(pf.cards) do
        if card:IsShown() and not card.closed then
            for _, row in ipairs(card.rows) do
                local t = row.item.type
                if row:IsShown() and row.control and t ~= "custom" and t ~= "text" then
                    local used = 2 * W.PAD + row.control:GetWidth() + W.LABEL_GAP
                    if row.extras then used = used + row.extras:GetWidth() + (W.BESIDE_GAP or 0) end
                    local room = card:GetWidth() - used
                    local name = where .. ": " .. tostring(row.item.label)
                    T.truthy(room >= 60, name .. " has " .. room .. " px for its label")
                    if measure then
                        local need = row.label:GetUnboundedStringWidth()
                        if type(need) == "number" then
                            T.truthy(need <= 2 * room, name .. " needs " .. need .. " px, two lines of " .. room)
                        end
                    end
                end
            end
        end
    end
end

local SIZE_PAGES = { "OptTest.list", "Chat.chat", "UnitFrames.party", "InfoPanel.data" }

local function everyTab(DUI, P, id, fn)
    P.Show(id)
    settle(DUI)
    local pf = P.PageFrame()
    if not pf.tabs then return fn(id) end
    for _, tab in ipairs(pf.tabs) do
        P.SetTab(tab)
        settle(DUI)
        fn(id .. ":" .. tab)
    end
end

test("an 860 x 560 window at scale 0.7 and UI scales 1 and 0.64 leave every label room beside its control", function()
    local DUI, P = load({ modules = { "module", "chat", "infopanel" } })
    columns(DUI)
    stub.measure = stub.PixelMeasure()
    DUI.DB.Root().optionsWindow = { w = 860, h = 560, scale = 0.7 }
    for _, id in ipairs(SIZE_PAGES) do
        everyTab(DUI, P, id, function(where)
            T.near(P.ContentWidth(), 860 - 2 - 158 - 44, 1, where .. ": the content width at 860")
            T.eq(grid(DUI.Widgets, P.ContentWidth()), 1, where .. ": one column, too narrow for two")
            checkColumns(DUI, P, "860 " .. where)
            labelsFit(DUI, P, "860 " .. where, true)
        end)
    end
    for _, k in ipairs({ 1, 0.64 }) do
        DUI, P = load({ modules = { "module", "chat", "infopanel" } })
        stub.measure = stub.PixelMeasure()
        stub.SetScreen(1280, 720, k)
        stub.RunTimers()
        for _, id in ipairs(SIZE_PAGES) do
            everyTab(DUI, P, id, function(where)
                checkColumns(DUI, P, k .. " " .. where)
                labelsFit(DUI, P, k .. " " .. where, true)
            end)
        end
    end
end)

local function sweep(DUI, P, where)
    local n = 0
    for id in DUI.Options.Pages() do
        -- Home draws its own page.
        if id ~= "home" then
            local before = #stub.errors
            local ok, err = pcall(everyTab, DUI, P, id, function(at)
                checkColumns(DUI, P, where .. " " .. at)
                labelsFit(DUI, P, where .. " " .. at)
            end)
            T.truthy(ok, tostring(err))
            T.eq(#stub.errors, before, where .. " " .. id .. ": " .. tostring(stub.errors[before + 1]))
            n = n + 1
        end
    end
    return n
end

test("every page of every module flows into columns: none too narrow or too wide, none overlapping", function()
    local DUI, P = load({ modules = "all" })
    columns(DUI)
    T.truthy(sweep(DUI, P, "all modules") > 60, "every page was opened")
end)

test("with every module off every page still flows into columns", function()
    local DUI, P = load()
    columns(DUI)
    T.truthy(sweep(DUI, P, "core only") > 5, "the core's pages were opened")
end)

-- How tall the page in view was before the one-list layout: the same cards
-- and rows, drawn as the window drew them then. Cards 6 px padding under
-- the last row, a 34 px title line (54 with a one-line description), 28 px
-- rows (a taller one, wrapped or custom, kept), every row not hidden by a
-- setting (the card's switch row too, no More line, no closed cards); 12 px
-- gaps; columns of at least 330, at most three; a run of narrow cards fewer
-- than the columns shares the whole width.
local function oldHeight(DUI, P)
    local W, O = DUI.Widgets, DUI.Options
    local pf = P.PageFrame()
    local page = O.GetPage(P.Current())
    local width = P.ContentWidth()
    local gap = 12
    local max = math.max(1, math.min(3, math.floor((width + gap) / (330 + gap))))
    local placed = {}
    for _, card in ipairs(pf.cards) do
        local group, h, rows = card.group, nil, 0
        if pf.tab == nil or card.tab == pf.tab then
            if group.bare then h = 0
            elseif not group.desc and (group.label or "") == "" then h = 6
            elseif not group.desc then h = 34
            else h = 32 + 14 + 8 end
            for _, row in ipairs(card.rows) do
                if not O.IsHidden(page, row.item) then
                    local rh = row:GetHeight()
                    if type(rh) ~= "number" or math.abs(rh - W.ROW_HEIGHT) < 0.5 then rh = 28 end
                    h, rows = h + rh, rows + 1
                end
            end
            h = h + (group.bare and 0 or 6)
        end
        placed[#placed + 1] = rows > 0 and { h = h, wide = W.IsWide(group, page) } or false
    end
    local heights = {}
    for c = 1, max do heights[c] = 0 end
    local function bottom()
        local m = 0
        for c = 1, max do m = math.max(m, heights[c]) end
        return m
    end
    local n, inRun = max, false
    for i, c in ipairs(placed) do
        if c then
            local full = c.wide or max == 1
            if full then
                inRun = false
            elseif not inRun then
                local count = 0
                for j = i, #placed do
                    local o = placed[j]
                    if o then
                        if o.wide then break end
                        count = count + 1
                    end
                end
                n = math.max(1, math.min(max, count))
                inRun = true
            end
            if full then
                local below = bottom() + c.h + gap
                for k = 1, max do heights[k] = below end
            else
                local col = 1
                for k = 2, n do
                    if heights[k] < heights[col] then col = k end
                end
                heights[col] = heights[col] + c.h + gap
            end
        end
    end
    return math.max(0, bottom() - gap)
end

test("at the default size no page scrolls much further than it did before the one list", function()
    local DUI, P = load({ modules = "all" })
    columns(DUI)
    local n = 0
    for id in DUI.Options.Pages() do
        if id ~= "home" then
            everyTab(DUI, P, id, function(at)
                local pf = P.PageFrame()
                local now = 0
                for _, card in ipairs(pf.cards) do
                    if card:IsShown() then
                        now = math.max(now, (card.offsetY or 0) + (card.goalH or card:GetHeight()))
                    end
                end
                local was = oldHeight(DUI, P)
                if was > 0 then
                    n = n + 1
                    T.truthy(now <= was * 1.25 + 0.5, at .. ": " .. now .. " px tall, " .. was .. " before")
                end
            end)
        end
    end
    T.truthy(n > 60, "every page was measured (" .. n .. ")")
end)

-- ---------------------------------------------------------------------
-- Motion
-- ---------------------------------------------------------------------

test("a card closing or opening by its switch glides there, and lands at once with motion off; the other column never moves", function()
    local DUI, P = load()
    local Feel, M = DUI.Win.Feel, DUI.Motion
    columns(DUI)
    P.Show("OptTest.list")
    settle(DUI)
    local pf = P.PageFrame()
    local card, below, other = cardOf(pf, "Second panel"), cardOf(pf, "Extra"), cardOf(pf, "Plain")
    local openH = card:GetHeight()
    card.switch:Click()
    T.truthy(card.closed, "closing")
    T.truthy(card:GetHeight() > 38 + 0.5, "it starts from its open height")
    T.truthy(Feel.Moving(card), "and glides")
    T.falsy(Feel.Moving(other), "the card in the other column stays still")
    settle(DUI, M.NORMAL + Feel.HEAD + 0.3)
    T.near(card:GetHeight(), 38, 0.5, "closed to its title line")
    T.falsy(Feel.Moving(below), "the card under it has settled")
    T.near(below.offsetY, card.offsetY + 38 + 8, 0.5, "right under it")
    card.switch:Click()
    T.truthy(card:GetHeight() < openH - 0.5, "opening starts from closed")
    T.truthy(Feel.Moving(card), "and glides open")
    T.falsy(Feel.Moving(other), "the other column still stays")
    settle(DUI)
    T.near(card:GetHeight(), openH, 0.5, "open")
    for _, row in ipairs(card.rows) do
        if row:IsShown() then T.eq(row:GetAlpha(), 1, row.item.label .. " is in") end
    end
    DUI.DB.General().motion = false
    card.switch:Click()
    T.near(card:GetHeight(), 38, 0.5, "motion off: closed at once")
    T.falsy(Feel.Moving(card) or Feel.Moving(below), "nothing glides")
    card.switch:Click()
    T.near(card:GetHeight(), openH, 0.5, "and open at once")
end)

test("nothing runs per frame once the page has settled", function()
    local DUI, P = load()
    P.Show("OptTest.list")
    local card = cardOf(P.PageFrame(), "Second panel")
    card.switch:Click()
    P.JumpTo({ "zPlain" })
    settle(DUI, 4)
    for name, d in pairs({ motion = DUI.Motion.Driver(), feel = DUI.Win.Feel.Driver(), flash = DUI.Widgets.FlashDriver() }) do
        T.falsy(d and d:GetScript("OnUpdate"), name .. "'s driver is idle")
    end
end)
