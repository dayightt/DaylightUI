local stub = require("stub")

-- W.IconRow (Options/Widgets.lua): a row of icon buttons that lays itself
-- out from its right end, and the holds other code puts on a named row's
-- icons (hidden, another place, another picture or words).

local function load()
    local DUI = stub.Load()
    stub.RunTimers()
    return DUI, DUI.Widgets
end

-- An icon's right edge, in pixels left of its row's right edge.
local function spot(b) return -select(4, b:GetPoint()) end

local function three(W, opts)
    opts = opts or {}
    opts.gap = opts.gap or 6
    local row = W.IconRow(UIParent, opts)
    local want = { a = true, b = true, c = true }
    for _, k in ipairs({ "a", "b", "c" }) do
        row.Add(k, { icon = "ui-copy.png", tip = "Tip " .. k, desc = "Line " .. k,
            wanted = function() return want[k] end })
    end
    row.Layout()
    return row, want
end

T.test("icon row: icons sit left to right in the order added, from the row's right end", function()
    local _, W = load()
    local row = three(W)
    T.eq(spot(row.icons.c), 0, "the last one at the right end")
    T.eq(spot(row.icons.b), W.ICON_BUTTON + 6)
    T.eq(spot(row.icons.a), 2 * (W.ICON_BUTTON + 6))
    T.eq(row.width, 3 * W.ICON_BUTTON + 2 * 6, "as wide as its icons and the gaps between")
    T.eq(row:GetWidth(), row.width)
    T.eq(table.concat(row.Order(), " "), "a b c")
end)

T.test("icon row: an icon put first goes leftmost; a size and gap of its own are kept", function()
    local _, W = load()
    local row = W.IconRow(UIParent, { gap = 4, size = 22 })
    row.Add("x", { icon = "ui-copy.png" })
    row.Add("y", { icon = "ui-copy.png" }, true)
    row.Layout()
    T.eq(table.concat(row.Order(), " "), "y x")
    T.eq(row.icons.x:GetWidth(), 22)
    T.eq(spot(row.icons.y), 26)
    T.eq(row.width, 48)
end)

T.test("icon row: an unwanted icon leaves at once and the rest close up; wanted again, it's back", function()
    local _, W = load()
    local changes = 0
    local row, want = three(W, { onChange = function() changes = changes + 1 end })
    local before = changes
    want.b = false
    row.Layout()
    T.falsy(row.icons.b:IsShown(), "gone")
    T.eq(spot(row.icons.a), W.ICON_BUTTON + 6, "the left one moves into its place")
    T.eq(row.width, 2 * W.ICON_BUTTON + 6)
    T.eq(changes, before + 1, "the owner is told once")
    row.Layout()
    T.eq(changes, before + 1, "and not again while nothing changes")
    want.b = true
    row.Layout()
    T.truthy(row.icons.b:IsShown(), "back")
    T.eq(spot(row.icons.b), W.ICON_BUTTON + 6)
    T.eq(spot(row.icons.a), 2 * (W.ICON_BUTTON + 6))
end)

T.test("icon row: an unwanted icon that keeps its room hides but the rest stay put", function()
    local _, W = load()
    local row = W.IconRow(UIParent, { gap = 6 })
    local on = true
    row.Add("a", { icon = "ui-copy.png" })
    row.Add("b", { icon = "ui-copy.png", wanted = function() return on end, keep = true })
    row.Add("c", { icon = "ui-copy.png" })
    row.Layout()
    on = false
    row.Layout()
    T.falsy(row.icons.b:IsShown())
    T.eq(spot(row.icons.a), 2 * (W.ICON_BUTTON + 6), "its room is kept")
    T.eq(row.width, 3 * W.ICON_BUTTON + 2 * 6)
end)

T.test("icon row: with motion, a leaving icon fades out and a returning one fades in", function()
    local DUI, W = load()
    local M = DUI.Motion
    local tweens, glides = 0, 0
    local tween, glide = M.Tween, M.Glide
    M.Tween = function(...) tweens = tweens + 1 return tween(...) end
    M.Glide = function(...) glides = glides + 1 return glide(...) end
    local row, want = three(W, { motion = true })
    T.eq(tweens, 0, "the first layout is instant")
    T.eq(glides, 0)
    want.c = false
    row.Layout()
    T.eq(tweens, 1, "the leaving one fades")
    T.eq(glides, 2, "the others glide into place")
    M.Tween, M.Glide = tween, glide
    local on = M.On
    M.On = function() return false end
    row.Layout()
    want.c = true
    row.Layout()
    T.truthy(row.icons.c:IsShown())
    M.On = on
end)

T.test("icon row: a hold on a named row hides, moves and redresses an icon, and lets go again", function()
    local _, W = load()
    local row = three(W, { name = "testrow" })
    T.truthy(string.find(" " .. table.concat(W.IconRowNames(), " ") .. " ", " testrow ", 1, true))
    T.eq(W.IconRowsOf("testrow")[1], row)

    local hide = W.IconHold("testrow", "b", "hide", true, "Neon")
    T.truthy(hide)
    T.falsy(row.icons.b:IsShown(), "hidden")
    T.falsy(row.Wanted("b"))
    T.eq(spot(row.icons.a), W.ICON_BUTTON + 6, "the gap closed")
    T.eq(W.IconHeldBy("testrow", "b"), "Neon")
    T.eq(W.IconDrop(hide), true)
    T.truthy(row.icons.b:IsShown(), "back")
    T.isnil(W.IconHeldBy("testrow", "b"))

    local move = W.IconHold("testrow", "c", "place", 1, "Neon")
    T.eq(table.concat(row.Order(), " "), "c a b")
    T.eq(spot(row.icons.c), 2 * (W.ICON_BUTTON + 6))
    T.eq(spot(row.icons.b), 0)
    T.eq(table.concat(row.order, " "), "a b c", "Daylight UI's own order is kept")
    W.IconDrop(move)
    T.eq(table.concat(row.Order(), " "), "a b c")
    T.eq(spot(row.icons.c), 0)
end)

T.test("icon row: a place past the end is the end, and two moves apply in the order made", function()
    local _, W = load()
    local row = three(W, { name = "testrow" })
    W.IconHold("testrow", "a", "place", 99, "Neon")
    T.eq(table.concat(row.Order(), " "), "b c a")
    W.IconHold("testrow", "c", "place", 0, "Neon")
    T.eq(table.concat(row.Order(), " "), "c b a")
end)

T.test("icon row: a held picture and words win, and survive the icon's own swap", function()
    local _, W = load()
    local row = three(W, { name = "testrow" })
    local b = row.icons.a
    local media = DaylightUI.MEDIA
    T.eq(b.icon:GetTexture(), media .. "ui-copy.png")
    local art = W.IconHold("testrow", "a", "icon", "Interface\\AddOns\\Neon\\copy.tga", "Neon")
    T.eq(b.icon:GetTexture(), "Interface\\AddOns\\Neon\\copy.tga")
    b.SetIcon("ui-lock.png")
    T.eq(b.icon:GetTexture(), "Interface\\AddOns\\Neon\\copy.tga", "the owner's swap keeps the held picture")
    W.IconDrop(art)
    T.eq(b.icon:GetTexture(), media .. "ui-lock.png", "let go: the owner's latest picture")

    -- A function gets the owner's file, so each state can have its own.
    local seen
    local byFile = W.IconHold("testrow", "a", "icon", function(file) seen = file; return "ui-unlock.png" end, "Neon")
    T.eq(seen, "ui-lock.png")
    T.eq(b.icon:GetTexture(), media .. "ui-unlock.png", "a bare file name is one of Daylight UI's")
    W.IconDrop(byFile)

    T.eq(row.Say("a", "tip", "Own"), "Own")
    local tip = W.IconHold("testrow", "a", "tip", "Theirs", "Neon")
    T.eq(row.Say("a", "tip", "Own"), "Theirs")
    T.eq(row.Say("a", "desc", function() return "Own line" end), "Own line", "an own function is run")
    W.IconDrop(tip)
    local fn = W.IconHold("testrow", "a", "tip", function() return nil end, "Neon")
    T.eq(row.Say("a", "tip", "Own"), "Own", "a function with nothing to say leaves the owner's words")
    W.IconDrop(fn)
end)

T.test("icon row: a hold made before its row exists applies when the row is made, on every row of that name", function()
    local _, W = load()
    T.truthy(W.IconHold("later", "b", "hide", true, "Neon"))
    local one = three(W, { name = "later" })
    local two = three(W, { name = "later" })
    T.falsy(one.icons.b:IsShown())
    T.falsy(two.icons.b:IsShown())
    T.eq(spot(two.icons.a), W.ICON_BUTTON + 6)
    T.eq(#W.IconRowsOf("later"), 2)
end)

T.test("icon row: the first holder keeps an icon; the same one may change its mind", function()
    local _, W = load()
    local row = three(W, { name = "testrow" })
    local h = W.IconHold("testrow", "c", "place", 1, "Neon")
    local other, by = W.IconHold("testrow", "c", "place", 2, "Brutal")
    T.isnil(other)
    T.eq(by, "Neon")
    T.eq(W.IconHold("testrow", "c", "place", 2, "Neon"), h, "the same handle")
    T.eq(table.concat(row.Order(), " "), "a c b")
    T.truthy(W.IconHold("testrow", "c", "hide", true, "Brutal"), "another thing on the same icon is free")
    T.eq(W.IconDrop(h), true)
    T.eq(W.IconDrop(h), false, "dropped twice: nothing")
end)

T.test("icon row: a private row takes no holds and has no name", function()
    local _, W = load()
    local before = #W.IconRowNames()
    local row = three(W)
    T.eq(#W.IconRowNames(), before)
    W.IconHold("testrow", "b", "hide", true, "Neon")
    row.Layout()
    T.truthy(row.icons.b:IsShown())
end)
