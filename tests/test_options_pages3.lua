-- The Supporters and What's new pages in the options window: the podium,
-- Monthly supporters, Top 10 and Also supporting cards with the Ko-fi button,
-- and one card per version with every note line tagged New, Improved or Fixed.
-- Both flow their cards in columns on a wide window, as every page does.
local stub = require("stub")

-- The fake game doesn't lay frames out, so a frame's box is worked out from
-- its anchors, in px from the page's own top left (y up, as the client's).
local root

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
local function topOf(f)
    local y, cur = 0, f
    for _ = 1, 40 do
        if cur == root then return y end
        local p, rel, rp, _, oy = pointOf(cur, "TOP")
        if not p then return nil end
        rel = rel or cur:GetParent()
        y = y + vOff(rp, rel:GetHeight()) + (oy or 0) - vOff(p, cur:GetHeight())
        cur = rel
    end
end
local function leftOf(f)
    local x, cur = 0, f
    for _ = 1, 40 do
        if cur == root then return x end
        local p, rel, rp, ox = pointOf(cur, "LEFT")
        if not p then return nil end
        rel = rel or cur:GetParent()
        x = x + hOff(rp, rel:GetWidth()) + (ox or 0) - hOff(p, cur:GetWidth())
        cur = rel
    end
end
local function rightOf(f) return leftOf(f) + f:GetWidth() end
local function bottomOf(f) return topOf(f) - f:GetHeight() end

local function settle(DUI)
    stub.RunTimers()
    for _ = 1, 80 do
        local d = DUI.Motion.Driver()
        if not d or not d:GetScript("OnUpdate") then return end
        stub.RunOnUpdate(d, 0.05)
    end
end

-- Runs fn with the fake game measuring text by the letter, so wrapped lines
-- have a height; puts the old measure back even when fn fails.
local function measured(fn)
    local before = stub.measure
    stub.measure = stub.PixelMeasure(7, 16)
    local ok, err = pcall(fn)
    stub.measure = before
    if not ok then error(err, 0) end
end

local function rect(f)
    return leftOf(f), rightOf(f), topOf(f), bottomOf(f)
end

-- Two shown frames overlap when their boxes share more than a pixel.
local function overlaps(a, b)
    local al, ar, at, ab = rect(a)
    local bl, br, bt, bb = rect(b)
    if not (al and bl) then return false end
    return al < br - 1 and bl < ar - 1 and ab < bt - 1 and bb < at - 1
end

local function inside(f, box)
    local l, r, t, b = rect(f)
    local L, R, Tp, B = rect(box)
    return l >= L - 0.5 and r <= R + 0.5 and t <= Tp + 0.5 and b >= B - 0.5
end

local function shownOf(list)
    local out = {}
    for _, f in ipairs(list or {}) do
        if f:IsShown() then out[#out + 1] = f end
    end
    return out
end

local function noOverlap(list, what)
    for i = 1, #list do
        for j = i + 1, #list do
            T.falsy(overlaps(list[i], list[j]), what .. " " .. i .. " and " .. j .. " overlap")
        end
    end
end

local function tintOf(tex)
    if tex.__gradient then
        local a = tex.__gradient[2]
        return { a.r, a.g, a.b, a.a }
    end
    return tex.__vertex or tex.__color or { 1, 1, 1, 1 }
end

local function close(a, b) return math.abs(a - b) < 0.01 end
local function sameRGB(c, want)
    return close(c[1], want[1]) and close(c[2], want[2]) and close(c[3], want[3])
end
local function textRGB(fs)
    local r, g, b = fs:GetTextColor()
    return { r, g, b }
end
local function fontSize(fs) return fs and fs.__font and fs.__font[2] end
local function plain(s) return ((s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local MONTHLY = { "Ann", "Bo", "Cy", "Di", "Ed", "Flo", "Gus", "Hal", "Ivy", "Jo", "Kit", "Lu", "Mo", "Ned" }
local function names(n)
    local out = {}
    for i = 1, n do out[i] = "Supporter " .. i end
    return out
end

local function supporters(DUI, list, monthly)
    DUI.Donators.LIST = list
    DUI.Donators.MONTHLY = monthly
    DUI.OptionsPanel.Show("donators")
    settle(DUI)
    root = DUI.Donators.row
    return DUI.Donators.row
end

-- ---------------------------------------------------------------------
-- Supporters
-- ---------------------------------------------------------------------

T.test("the podium shows the top three in order, second and third beside first at their heights", function()
    local DUI = stub.Load()
    local row = supporters(DUI, names(12), {})
    local c = row.cards
    for place = 1, 3 do
        T.truthy(c[place]:IsShown(), "place " .. place)
        T.eq(plain(c[place].name:GetText()), "Supporter " .. place)
        T.eq(plain(c[place].rank:GetText()), "#" .. place)
        T.eq(c[place]:GetWidth(), 160, "160 wide")
    end
    T.eq(c[1]:GetHeight(), 116)
    T.eq(c[2]:GetHeight(), 92)
    T.eq(c[3]:GetHeight(), 84)
    T.truthy(rightOf(c[2]) <= leftOf(c[1]) and rightOf(c[1]) <= leftOf(c[3]), "#2, #1, #3 left to right")
    T.eq(leftOf(c[1]) - rightOf(c[2]), 12, "12 px apart")
    T.eq(bottomOf(c[2]), bottomOf(c[1]), "bottoms aligned")
    T.eq(bottomOf(c[3]), bottomOf(c[1]))
    T.eq(fontSize(c[1].name), DUI.Style.SIZE.title, "first place's name is larger")
    T.eq(fontSize(c[2].name), DUI.Style.SIZE.head)
    T.truthy(row.glow:IsShown(), "a soft glow behind first place")
end)

T.test("Monthly supporters, Top 10 and Also supporting each list the right names", function()
    local DUI = stub.Load()
    local list = names(25)
    local row = supporters(DUI, list, MONTHLY)
    local m = shownOf(row.monthly.lines)
    T.eq(#m, #MONTHLY, "every monthly supporter")
    for i, line in ipairs(m) do
        T.eq(plain(line.text:GetText()), MONTHLY[i])
        T.truthy(line.heart and line.heart:IsShown(), "a heart beside each")
    end
    local top = shownOf(row.list.lines)
    T.eq(#top, 7, "#4 to #10")
    for i, line in ipairs(top) do
        T.eq(plain(line.rank:GetText()), "#" .. (i + 3))
        T.eq(line.text:GetText(), list[i + 3])
    end
    local rest = row.rest.text:GetText() or ""
    for i = 11, 25 do T.truthy(rest:find(list[i], 1, true), list[i] .. " is under Also supporting") end
    for i = 1, 10 do
        T.falsy(rest:find(list[i] .. " ", 1, true) or rest:find(list[i] .. "|", 1, true), list[i] .. " is not")
    end
    T.truthy(rest:find(" · ", 1, true), "joined by a middle dot")
    T.eq(plain(row.monthly.head:GetText()):gsub(" ", ""), "MONTHLYSUPPORTERS")
    T.eq(plain(row.list.head:GetText()):gsub(" ", ""), "TOP10")
    T.eq(plain(row.rest.head:GetText()):gsub(" ", ""), "ALSOSUPPORTING")
end)

T.test("the cards come in today's order: podium, Monthly supporters, Top 10, Also supporting, then the Ko-fi line", function()
    local DUI = stub.Load()
    DUI.OptionsPanel.Resize(860, 560)   -- one column
    local row = supporters(DUI, names(30), MONTHLY)
    T.truthy(topOf(row.monthly) < bottomOf(row.cards[3]), "monthly under the podium")
    T.eq(bottomOf(row.cards[1]) - topOf(row.monthly), 16, "6 px under the podium, then 10")
    T.truthy(topOf(row.list) < bottomOf(row.monthly), "Top 10 under monthly")
    T.truthy(topOf(row.rest) < bottomOf(row.list), "Also supporting last")
    T.truthy(topOf(row.kofi) < bottomOf(row.rest), "the Ko-fi button under the last card")
    T.eq(bottomOf(row.rest) - topOf(row.kofi), 12, "12 px under the last card")
end)

for _, size in ipairs({ { 860, 560, 0.7, "860 x 560 at scale 0.7" }, { 1000, 680, 1, "the default size" },
                        { 1900, 900, 1, "a very wide window" } }) do
    T.test("long supporter lists flow in columns and never overlap at " .. size[4], function()
        measured(function()
            local DUI = stub.Load()
            local P = DUI.OptionsPanel
            P.SetScale(size[3])
            P.Resize(size[1], size[2])
            local row = supporters(DUI, DUI.Donators.LIST, DUI.Donators.MONTHLY)
            local W = DUI.Widgets
            local _, cols = W.ColumnWidth(P.ContentWidth())
            local cards = shownOf({ row.monthly, row.list, row.rest })
            T.eq(#cards, 3)
            noOverlap(cards, "cards")
            for _, c in ipairs(cards) do
                T.truthy(rightOf(c) <= P.ContentWidth() + 0.5, "inside the page")
                for _, line in ipairs(shownOf(c.lines)) do
                    T.truthy(inside(line, c), "a name inside its card")
                end
                noOverlap(shownOf(c.lines), "names")
            end
            T.truthy(inside(row.rest.text, row.rest), "the paragraph inside its card")
            local lefts = {}
            for _, c in ipairs(cards) do lefts[math.floor(leftOf(c) + 0.5)] = true end
            local n = 0
            for _ in pairs(lefts) do n = n + 1 end
            T.eq(n, math.min(cols, 3), "the cards take " .. math.min(cols, 3) .. " column(s)")
            if cols >= 2 then
                T.truthy(leftOf(row.list) > rightOf(row.monthly), "Top 10 beside the monthly card")
            end
            -- Names inside a card run in columns of their own, at least two in a 380 px card.
            local m = shownOf(row.monthly.lines)
            T.truthy(leftOf(m[2]) > rightOf(m[1]) - 0.5, "monthly names side by side")
            T.truthy(bottomOf(row.kofi) > bottomOf(row) - 0.5, "the Ko-fi button inside the page")
            T.eq(row:GetHeight(), math.floor(topOf(row) - bottomOf(row.kofi) + 16 + 0.5), "the page as tall as its pieces")
        end)
    end)
end

T.test("the Ko-fi button opens the Ko-fi link to copy, as before", function()
    local DUI = stub.Load()
    local row = supporters(DUI, names(5), {})
    T.truthy(row.kofi:IsShown())
    T.eq(plain(row.kofi.text:GetText()), "Support on Ko-fi")
    T.eq(row.footer:GetText(), "Thank you for making DaylightUI possible.")
    row.kofi:Click()
    local ask = DUI.Widgets.Asking()
    T.truthy(ask, "a box opens")
    T.eq(ask.input.initial, DUI.OptionsPanel.KOFI, "with the Ko-fi link")
    T.truthy(rightOf(row.kofi) > rightOf(row.footer), "right of the thank-you")
end)

T.test("no supporters yet shows the standard empty line and no podium", function()
    local DUI = stub.Load()
    local row = supporters(DUI, {}, {})
    for place = 1, 3 do T.falsy(row.cards[place]:IsShown(), "no place " .. place) end
    T.falsy(row.glow:IsShown(), "no glow")
    T.falsy(row.monthly:IsShown(), "no monthly card")
    T.falsy(row.rest:IsShown(), "no Also supporting card")
    T.truthy(row.list:IsShown() and row.list.empty:IsShown(), "the Top 10 card says so")
    T.eq(row.list.empty:GetText(), "No donators yet.")
    T.eq(fontSize(row.list.empty), DUI.Style.SIZE.body)
    T.truthy(sameRGB(textRGB(row.list.empty), DUI.Style.INK.LABEL), "in the label color")
    T.truthy(row.kofi:IsShown(), "the Ko-fi button still there")
    -- Two names: the podium only, no Top 10 card.
    row = supporters(DUI, { "One", "Two" }, {})
    T.truthy(row.cards[1]:IsShown() and row.cards[2]:IsShown())
    T.falsy(row.cards[3]:IsShown())
    T.falsy(row.list:IsShown(), "nobody for the Top 10 card")
end)

T.test("odd characters and very long names cut cleanly inside their spot", function()
    measured(function()
        local DUI = stub.Load()
        local long = "Clément aka Harlow Bloom - Forever - PvP RP and a great deal more besides"
        local list = { long, "Värsta Twisten", "riot.", "Doyal_Christopher", long .. " 2" }
        for i = 6, 12 do list[i] = "Name " .. i end
        local row = supporters(DUI, list, { long, "Värsta Twisten" })
        local first = row.cards[1]
        T.eq(plain(first.name:GetText()), long, "the whole name, cut by the box")
        T.falsy(first.name:CanWordWrap(), "one line")
        T.truthy(inside(first.name, first), "inside first place's card")
        T.eq(plain(row.cards[2].name:GetText()), "Värsta Twisten")
        local line = shownOf(row.monthly.lines)[1]
        T.falsy(line.text:CanWordWrap(), "one line")
        T.truthy(inside(line.text, line), "inside its column")
        T.truthy(line.text:GetWidth() > 0, "held to its column's width")
        local top = shownOf(row.list.lines)[2]
        T.eq(top.text:GetText(), long .. " 2")
        T.truthy(inside(top.text, row.list))
    end)
end)

-- ---------------------------------------------------------------------
-- What's new
-- ---------------------------------------------------------------------

local SAMPLE = {
    { version = "Unreleased", new = { { "Plugins", "Plugins can draw party frames" } },
      changed = { { "Controller", "Extras follow the gamepad mode" } }, fixed = { { "Buffs", "View buffs works" } } },
    { version = "2.0", date = "2026-10-01", summary = "Big one.",
      new = { { "Buffs", "A thing" } }, changed = { { "Chat", "Calmer" } }, fixed = { { "Chat", "Another thing" } } },
    { version = "1.0", date = "2026-09-01", fixed = { { "Core", "Old fix" }, { "Bags", "Older fix" } } },
}

local function news(DUI, list)
    DUI.PatchNotes = list or SAMPLE
    DUI.OptionsPanel.Show("patchnotes")
    settle(DUI)
    root = DUI.Notes.row
    return DUI.Notes.row
end

T.test("each version is a card, newest first, its lines tagged by kind in the right color", function()
    local DUI = stub.Load()
    local row = news(DUI)
    local cards = shownOf(row.cards)
    T.eq(#cards, 3)
    T.eq(cards[1].title:GetText(), "Coming next")
    T.eq(cards[2].title:GetText(), "DaylightUI 2.0")
    T.eq(cards[3].title:GetText(), "DaylightUI 1.0")
    local lines = shownOf(cards[1].lines)
    T.eq(#lines, 3, "one line per note")
    local want = { { "NEW", "new" }, { "IMPROVED", "changed" }, { "FIXED", "fixed" } }
    for i, line in ipairs(lines) do
        T.eq(plain(line.tag.text:GetText()):gsub(" ", ""), want[i][1])
        T.eq(line.tag.kind, want[i][2])
        T.eq(line.tag:GetHeight(), 18)
        T.truthy(line.tag:GetWidth() >= 74, "at least 74 wide")
    end
    local C, INK = DUI.Widgets.COLORS, DUI.Style.INK
    T.truthy(lines[1].tag.bg.__gradient, "New is filled with the Daylight gradient")
    T.truthy(sameRGB(tintOf(lines[2].tag.bg), DUI.Notes.IMPROVED_FILL), "Improved has its warm fill")
    T.truthy(sameRGB(tintOf(lines[3].tag.bg), C.control), "Fixed is plain")
    T.truthy(sameRGB(textRGB(lines[1].tag.text), DUI.Widgets.ON_LIGHT), "dark words on the gradient")
    T.truthy(sameRGB(textRGB(lines[2].tag.text), INK.LABEL))
    T.truthy(sameRGB(textRGB(lines[3].tag.text), INK.TEXT))
    T.eq(lines[1].area:GetText(), "Plugins")
    T.eq(lines[1].text:GetText(), "Plugins can draw party frames")
    T.truthy(sameRGB(textRGB(lines[1].area), INK.LABEL))
    T.truthy(sameRGB(textRGB(lines[1].text), INK.TEXT))
end)

-- Players only run tagged releases, where the unreleased list is empty: the
-- latest release is the first card and the lit one.
T.test("a release build: no card for the empty unreleased list, the latest release first, open and lit", function()
    local DUI = stub.Load()
    local list = { { version = "Unreleased" }, SAMPLE[2], SAMPLE[3] }
    local row = news(DUI, list)
    local cards = shownOf(row.cards)
    T.eq(#cards, 2, "one card per release, none for Unreleased")
    T.eq(cards[1].title:GetText(), "DaylightUI 2.0")
    T.eq(cards[1].date:GetText(), "2026-10-01")
    T.truthy(cards[1].lit, "the latest release is lit")
    T.falsy(cards[2].lit)
    T.truthy(DUI.Notes.IsOpen("2.0"), "the latest release opens")
    T.truthy(cards[1]:GetHeight() > 36, "its lines show")
    T.falsy(DUI.Notes.IsOpen("1.0"), "older versions fold")
end)

-- A development checkout with lines under Unreleased: they show first, open,
-- under the title they always had, so they can be read through in game. The
-- lit card stays the latest release.
T.test("a development checkout: the unreleased lines show first and open, the latest release stays lit", function()
    local DUI = stub.Load()
    local row = news(DUI)
    local c = row.cards[1]
    T.eq(c.title:GetText(), "Coming next")
    T.eq(c.date:GetText(), "", "no made-up date line")
    T.falsy(c.lit, "not lit: the lit card is the latest release")
    T.truthy(row.cards[2].lit, "the latest release is lit")
    T.truthy(DUI.Notes.IsOpen("Unreleased"))
    T.truthy(DUI.Notes.IsOpen("2.0"), "the latest release opens too, as before")
    T.truthy(row.cards[2]:GetHeight() > 36, "its lines show")
    T.falsy(DUI.Notes.IsOpen("1.0"), "older versions fold")
    T.eq(row.cards[3]:GetHeight(), 36, "folded to its 36 px title line")
    T.falsy(c.summary:IsShown(), "no summary on the unreleased block")
    for _, path in ipairs({ "PatchNotesUI.lua", "Locales/deDE.lua", "Locales/zhCN.lua" }) do
        local fh = assert(io.open(path, "rb"))
        local text = fh:read("*a"); fh:close()
        T.falsy(text:find("not released yet", 1, true), path .. ": the unreleased date words are gone")
    end
end)

T.test("a released version shows its summary and date; one with only fixes shows only Fixed", function()
    local DUI = stub.Load()
    local row = news(DUI, { SAMPLE[2], SAMPLE[3] })
    local c = row.cards[1]
    T.eq(c.date:GetText(), "2026-10-01")
    T.truthy(c.summary:IsShown())
    T.eq(c.summary:GetText(), "Big one.")
    T.truthy(topOf(c.summary) < bottomOf(c.title), "under its title")
    row.cards[2].head:Click()
    settle(DUI)
    local lines = shownOf(row.cards[2].lines)
    T.eq(#lines, 2)
    for _, line in ipairs(lines) do T.eq(line.tag.kind, "fixed") end
    T.falsy(row.cards[2].summary:IsShown(), "no summary line when it has none")
end)

T.test("a very long note wraps inside its card", function()
    measured(function()
        local DUI = stub.Load()
        local long = string.rep("A long note that keeps going ", 12)
        local row = news(DUI, { { version = "3.0", date = "2026-12-01", new = { { "Options", long } },
            fixed = { { "Chat", "Short" } } } })
        local c = row.cards[1]
        local lines = shownOf(c.lines)
        local text = lines[1].text
        T.truthy(text:CanWordWrap(), "it wraps")
        T.truthy(text:GetHeight() > 32, "over several lines")
        T.truthy(inside(text, c), "inside its card")
        T.truthy(inside(lines[1], c))
        T.truthy(topOf(lines[2]) <= bottomOf(lines[1]) + 0.5, "the next line starts under it")
        T.truthy(rightOf(text) <= rightOf(c) - 14 + 0.5, "14 px from the card's edge")
    end)
end)

T.test("the rail's NEW tag clears once What's new is seen, as before", function()
    local DUI = stub.Load()
    DUI.DB.Root().notesSeen = "0.0.1"
    local P = DUI.OptionsPanel
    P.Show("home")
    local b = P.GroupButton("news")
    T.truthy(b.tag:IsShown(), "NEW while unread")
    P.Show("patchnotes")
    T.falsy(DUI.Notes.IsNew())
    T.falsy(b.tag:IsShown(), "gone once seen")
    P.Show("home")
    T.falsy(b.tag:IsShown())
end)

T.test("version cards flow in columns at wide sizes and keep their column when one opens", function()
    measured(function()
        local DUI = stub.Load()
        local list = { SAMPLE[1], SAMPLE[2] }
        for i = 1, 12 do
            list[#list + 1] = { version = "1." .. (20 - i), date = "2026-09-01", fixed = { { "Core", "Fix " .. i } } }
        end
        local P = DUI.OptionsPanel
        local row = news(DUI, list)
        local cards = shownOf(row.cards)
        T.truthy(leftOf(cards[2]) > rightOf(cards[1]), "the second version beside the open first one")
        noOverlap(cards, "versions")
        local at = leftOf(cards[5])
        cards[5].head:Click()
        settle(DUI)
        T.eq(leftOf(cards[5]), at, "an opened card keeps its column")
        noOverlap(shownOf(row.cards), "versions")
        P.Resize(1900, 900)
        settle(DUI)
        local lefts, n = {}, 0
        for _, c in ipairs(shownOf(row.cards)) do
            local l = math.floor(leftOf(c) + 0.5)
            if not lefts[l] then lefts[l], n = true, n + 1 end
        end
        T.truthy(n >= 3, "three or more columns on a very wide window")
        noOverlap(shownOf(row.cards), "versions")
        P.SetScale(0.7)
        P.Resize(860, 560)
        settle(DUI)
        cards = shownOf(row.cards)
        T.eq(leftOf(cards[2]), leftOf(cards[1]), "one column at the smallest size")
        noOverlap(cards, "versions")
    end)
end)

-- ---------------------------------------------------------------------
-- Both
-- ---------------------------------------------------------------------

-- The D-pad's first stop on a page of its own is its top-left button
-- (Panel.FirstStop), and the game moves between buttons by where they sit.
local function stops(f, out)
    out = out or {}
    if f:IsObjectType("Button") and f:IsShown() and f:IsEnabled() and f:IsMouseEnabled() then out[#out + 1] = f end
    for _, child in ipairs({ f:GetChildren() }) do
        if child:IsShown() then stops(child, out) end
    end
    return out
end

T.test("the D-pad stops on each version's title from the top left, and on Supporters at the Ko-fi button", function()
    local DUI = stub.Load()
    local row = news(DUI)
    local list = stops(row)
    T.eq(#list, #shownOf(row.cards), "one stop per version, its title")
    local first = row.cards[1].head
    for _, b in ipairs(list) do
        T.truthy(topOf(b) < topOf(first) or (topOf(b) == topOf(first) and leftOf(b) >= leftOf(first)),
            "the newest version's title is the top-left stop")
        T.eq(type(b.OnSmartNavSelect), "function", "a title lights up under the D-pad")
    end
    first.OnSmartNavSelect()
    T.truthy(first.hl:IsShown(), "lit as a hover")
    first.OnSmartNavClick()
    T.falsy(DUI.Notes.IsOpen("Unreleased"), "A folds it")
    first.OnSmartNavDeselect()
    T.falsy(first.hl:IsShown())
    local s = supporters(DUI, names(12), MONTHLY)
    list = stops(s)
    T.eq(#list, 1, "Supporters has one button")
    T.eq(list[1], s.kofi)
end)

T.test("pieces ease in when a page opens, snap with motion off, and What's new runs nothing per frame once settled", function()
    local DUI = stub.Load()
    local P = DUI.OptionsPanel
    local function playing(f, key)
        local g = f.__duiMotion and f.__duiMotion[key]
        return g ~= nil and g:IsPlaying()
    end
    local function anyUpdate(f)
        if f:GetScript("OnUpdate") then return true end
        for _, child in ipairs({ f:GetChildren() }) do
            if anyUpdate(child) then return true end
        end
        return false
    end
    local s = supporters(DUI, names(20), MONTHLY)
    T.truthy(playing(s.cards[1], "slideIn"), "the podium rises in")
    T.truthy(playing(s.monthly, "fade"), "the cards fade in")
    local d = DUI.Motion.Driver()
    T.truthy(not d or not d:GetScript("OnUpdate"), "the motion driver idles")
    local n = news(DUI)
    T.truthy(playing(n.cards[1], "slideIn"), "the versions slide in")
    T.falsy(anyUpdate(n), "no per-frame work on What's new")

    DUI = stub.Load()
    DUI.DB.General().motion = false
    s = supporters(DUI, names(20), MONTHLY)
    T.falsy(playing(s.cards[1], "slideIn"), "motion off: in place at once")
    T.falsy(playing(s.monthly, "fade"))
    T.eq(s.monthly:GetAlpha(), 1)
    n = news(DUI)
    T.falsy(playing(n.cards[1], "slideIn"))
end)

-- Supporters lives while it shows: first place's glow breathes, wisps of
-- light drift up off the podium and the monthly hearts beat. One driver, only
-- while the page is on screen, never with motion off.
T.test("Supporters' glow breathes, wisps drift and hearts beat only while the page shows", function()
    local DUI = stub.Load()
    local P = DUI.OptionsPanel
    local s = supporters(DUI, names(20), MONTHLY)
    T.truthy(s.fx and s.fx:IsVisible() and s.fx:GetScript("OnUpdate"), "one driver while the page shows")
    local heart = shownOf(s.monthly.lines)[1].heart
    local glowA, sizes, wisps = {}, {}, 0
    local clock = _G.GetTime
    for i = 1, 40 do
        _G.GetTime = function() return 100 + i * 0.1 end
        stub.RunOnUpdate(s.fx, 0.1)
        glowA[select(4, s.glow:GetVertexColor()) or s.glow:GetAlpha()] = true
        sizes[heart:GetWidth()] = true
        for _, c in ipairs(s.cards) do
            for _, w in ipairs(c.wisps or {}) do
                if w.tex:IsShown() and w.tex:GetAlpha() > 0 then wisps = wisps + 1 end
            end
        end
    end
    _G.GetTime = clock
    local n = 0
    for _ in pairs(glowA) do n = n + 1 end
    T.truthy(n > 3, "the glow breathes")
    n = 0
    for _ in pairs(sizes) do n = n + 1 end
    T.truthy(n > 1, "the hearts beat")
    T.truthy(wisps > 0, "wisps drift up")
    P.Show("patchnotes")
    T.falsy(s.fx:IsVisible(), "stopped on another page")
    P.Show("donators")
    T.truthy(s.fx:IsVisible(), "back with the page")
    P.Frame():Hide()   -- where the window's close fade ends
    T.falsy(s.fx:IsVisible(), "stopped when the window closes")

    DUI = stub.Load()
    DUI.DB.General().motion = false
    s = supporters(DUI, names(20), MONTHLY)
    T.falsy(s.fx:IsVisible(), "motion off: never starts")
    T.eq(shownOf(s.monthly.lines)[1].heart:GetWidth(), 8, "hearts at rest")
    for _, c in ipairs(s.cards) do
        for _, w in ipairs(c.wisps or {}) do T.falsy(w.tex:IsShown(), "no wisps") end
    end
end)

T.test("every word on both pages goes through the translation table", function()
    local DUI = stub.Load{ locale = function(L)
        setmetatable(L, { __index = function(_, k) return "«" .. tostring(k) .. "»" end })
    end }
    local function check(f, where)
        for _, r in ipairs({ f:GetRegions() }) do
            if r.GetText and r:IsShown() and not r.english then
                local t = plain(r:GetText())
                if t:find("%a") and not t:find("^#%d+$") then
                    T.truthy(t:find("«", 1, true), where .. ": '" .. t .. "' is translated")
                end
            end
        end
        for _, child in ipairs({ f:GetChildren() }) do
            if child:IsShown() then check(child, where) end
        end
    end
    check(supporters(DUI, names(14), MONTHLY), "Supporters")
    check(news(DUI), "What's new")
end)
