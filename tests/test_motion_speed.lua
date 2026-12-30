local stub = require("stub")
local AHW = require("ahworld")

-- Long lists fade in by stepping their alpha: an alpha animation started on one
-- makes the client walk every row under it at once. Also a scroll bar that leaves
-- a still thumb alone, and the DoT tracker keeping its ears on between casts.

-- Whether an animation group with an alpha animation ever ran on f.
local function watch(f)
    local seen, make = { ran = 0 }, f.CreateAnimationGroup
    f.CreateAnimationGroup = function(self, ...)
        local g = make(self, ...)
        local play = g.Play
        g.Play = function(s, ...) if s.__alpha then seen.ran = seen.ran + 1 end return play(s, ...) end
        return g
    end
    for _, g in pairs(f.__duiMotion or {}) do
        local play = g.Play
        g.Play = function(s, ...) if s.__alpha then seen.ran = seen.ran + 1 end return play(s, ...) end
    end
    return seen
end

local function feel(s) stub.RunOnUpdate(DaylightUI.Win.Feel.Driver(), s) end

-- Part way after half its time, whole after the rest, no alpha animation.
local function fades(f, seen, dur, what)
    T.eq(seen.ran, 0, what .. ": no alpha animation")
    T.eq(f:GetAlpha(), 0, what .. ": starts clear")
    feel(dur / 2)
    T.near(f:GetAlpha(), math.sin(math.pi / 4), 0.01, what .. ": eased, half way")
    feel(dur)
    T.eq(f:GetAlpha(), 1, what .. ": whole")
end

T.test("motion speed: a list fades and slides in by stepping its alpha, and is cut short where the old one was", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    local seen = watch(f)
    M.FadeList(f, M.FAST)
    fades(f, seen, M.FAST, "fade")
    M.SlideListIn(f, 0, -12, M.NORMAL)
    local g = f.__duiMotion.slideIn
    T.truthy(g:IsPlaying(), "the glide is the client's, as before")
    T.eq(g.dy, -12)
    fades(f, seen, M.NORMAL, "slide")
    -- Asked again half way: from the start, on the same group.
    M.SlideListIn(f, 0, 12, M.NORMAL); feel(M.NORMAL / 2)
    M.SlideListIn(f, 0, 12, M.NORMAL)
    T.eq(f:GetAlpha(), 0); T.eq(f.__duiMotion.slideIn, g)
    for name, stop in pairs({
        StopEntrance = function() M.StopEntrance(f) end, Settle = function() M.Settle(f) end,
        Fade = function() M.Fade(f, 0, 1, M.FAST) end,
    }) do
        M.SlideListIn(f, 0, 12, M.NORMAL); feel(M.NORMAL / 2)
        stop()
        T.eq(f:GetAlpha(), 1, name .. " ends it whole")
        f:SetAlpha(0.3); feel(0.01)
        T.eq(f:GetAlpha(), 0.3, name .. ": nothing steps it any more")
    end
    M.FadeList(f, M.FAST)
    M.HoldAlpha(f, 0.5); feel(0.01)
    T.eq(f:GetAlpha(), 0.5, "HoldAlpha wins")
    -- Hidden half way, it's whole for the next time.
    M.FadeList(f, M.FAST); feel(M.FAST / 2)
    f:Hide(); feel(M.FAST); f:Show()
    T.eq(f:GetAlpha(), 1)
    DUI.DB.General().motion = false
    f.__duiMotion.slideIn:Stop()
    M.FadeList(f, M.FAST)
    T.eq(f:GetAlpha(), 1, "motion off: there at once")
    M.SlideListIn(f, 0, 12)
    T.eq(f:GetAlpha(), 1)
    T.falsy(f.__duiMotion.slideIn:IsPlaying(), "motion off: no slide")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("motion speed: a dropdown list and the search results come in without an alpha animation", function()
    local DUI = stub.Load({ module = true })
    local W, M, P = DUI.Widgets, DUI.Motion, DUI.OptionsPanel
    local owner = CreateFrame("Button", nil, UIParent)
    owner:SetSize(150, 26)
    W.OpenMenu(owner, { "a" }, { a = "Apple" }, "a", function() end)
    -- The menu is the row's nearest parent that slid in.
    local menu = W.MenuRow(1)
    while menu and not (menu.__duiMotion and menu.__duiMotion.slideIn) do menu = menu:GetParent() end
    T.truthy(menu, "the menu slides in")
    local seen = watch(menu)
    T.falsy(menu.__duiMotion.slideIn.__alpha, "its group holds no alpha")
    W.CloseMenu()
    W.OpenMenu(owner, { "a" }, { a = "Apple" }, "a", function() end)
    fades(menu, seen, M.FAST, "menu")
    W.OpenMenu(owner, { "a", "b" }, { a = "Apple", b = "Pear" }, "a", function() end)
    T.eq(menu:GetAlpha(), 1, "redrawn while open: stays put")
    W.CloseMenu()

    P.Show("appearance")
    local res = P.Results()
    seen = watch(res)
    P.Search("wi")
    fades(res, seen, M.NORMAL, "results")
    P.Search("wid")
    T.eq(res:GetAlpha(), 1, "another letter doesn't replay it")
    P.Search("")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's own window, which the auctioneer opens and Daylight UI's follows.
local function gameAH()
    local world = CreateFrame("Frame")
    world:RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
    world:SetScript("OnEvent", function(_, _, kind)
        if kind ~= AHW.AUCTIONEER then return end
        local f = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
        f.CloseButton = CreateFrame("Button", nil, f)
        f:Hide()
        stub.FireEvent("ADDON_LOADED", "Blizzard_AuctionHouseUI")
        f:Show()
    end)
end

T.test("motion speed: the auction house's results and left list fade in without an alpha animation", function()
    local _, A = AHW.Load({ auctions = { { itemID = 14047, name = "Runecloth", count = 60, buyout = 630000, level = 50, classID = 7, subClassID = 5 } } },
        { before = function() _G.AuctionHouseFrame = nil; gameAH(); _G.AuctionCategories = {} end })
    AHW.Open()
    AHW.Frame(); DaylightUI.Win.Followers.Tick()
    for _ = 1, 40 do feel(0.05) end
    local M, BP = DaylightUI.Motion, A.BuyPage
    local view, list = A.Window.frame.pages.buy.table.view, BP.Left.pane.stack.scroll
    T.truthy(view:IsVisible() and list:IsVisible(), "open")
    local a, b = watch(view), watch(list)
    BP.Rebuild(false)
    fades(view, a, M.FAST, "results")
    BP.Rebuild(true)
    T.eq(view:GetAlpha(), 1, "a refill in place doesn't fade")
    BP.Left.Show("recent")
    fades(list, b, M.FAST, "left list")
end)

-- A list of `high` in a view of 100, its bar as tall.
local function scroller(high)
    local host = CreateFrame("Frame", nil, UIParent)
    local sf = CreateFrame("ScrollFrame", nil, host)
    sf:SetHeight(100)
    local child = CreateFrame("Frame", nil, sf)
    child:SetHeight(high)
    sf:SetScrollChild(child)
    local bar = DaylightUI.Widgets.Scroll(sf)
    bar:SetHeight(100)
    return sf, bar, child
end

T.test("motion speed: a scroll bar's thumb is placed again only when it moved", function()
    stub.Load()
    local sf, bar, child = scroller(400)
    local placed, set = 0, bar.thumb.SetPoint
    bar.thumb.SetPoint = function(...) placed = placed + 1; return set(...) end
    bar.Update()
    placed = 0
    for _ = 1, 20 do stub.RunOnUpdate(bar, 1) end
    T.eq(placed, 0, "twenty polls with nothing moved")
    local function y() return (select(5, bar.thumb:GetPoint(1))) end
    T.near(y(), 0, 0.01)
    sf:SetVerticalScroll(300); stub.RunOnUpdate(bar, 1)
    T.near(y(), -75, 0.01, "scrolled to the end")
    child:SetHeight(200); stub.RunOnUpdate(bar, 1)
    T.near(bar.thumb:GetHeight(), 50, 0.01, "a shorter list: a longer thumb")
    T.near(y(), -50, 0.01)
    bar:SetHeight(200); stub.RunOnUpdate(bar, 1)
    T.near(bar.thumb:GetHeight(), 100, 0.01, "a taller bar")
    child:SetHeight(80); stub.RunOnUpdate(bar, 1)
    child:SetHeight(200); stub.RunOnUpdate(bar, 1)
    T.near(y(), 0, 0.01, "back at the top after a list too short to scroll")
end)

-- Your DoTs (Dots.lua, Forever only).
local CLAW, COR = 1082, 172
local casts = 0

local function dots()
    local DUI = stub.Load({ before = function()
        stub.units.player = { name = "Me", isPlayer = true, class = "DRUID", guid = "Player-1" }
        stub.units.target = { name = "Kobold", reaction = 2, guid = "Creature-1", health = 300, maxHealth = 300 }
        stub.spells = {
            [CLAW] = { name = "Claw", desc = "Claw the enemy, causing 27 additional damage.  Awards 1 combo point." },
            [COR] = { name = "Corruption", desc = "Corrupts the target, causing 40 Shadow damage over 12 sec." },
        }
    end })
    DUI.Dots.Want("unitframes", true)
    DUI.Dots.Forget()
    return DUI.Dots
end

local function cast(id)
    casts = casts + 1
    stub.FireEvent("UNIT_SPELLCAST_SENT", "player", "", "Cast-s" .. casts, id)
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-s" .. casts, id)
end

local function pass(seconds)
    for _ = 1, seconds * 10 do stub.Advance(0.1); stub.RunTickers() end
end

local function listeners()
    local out = {}
    for _, f in ipairs(stub.frames) do
        local fn = f.__events and f.__events.UNIT_COMBAT and f.__scripts.OnEvent
        if fn and debug.getinfo(fn, "S").source:find("Dots.lua", 1, true) then out[#out + 1] = f end
    end
    return out
end

T.test("motion speed: builders in a fight don't switch the DoT tracker's frames off and on, its end does", function()
    local D = dots()
    stub.EnterCombat()
    cast(CLAW)
    local frames, switches = listeners(), 0
    T.truthy(#frames > 0)
    for _, f in ipairs(frames) do
        local on, off = f.RegisterUnitEvent, f.UnregisterEvent
        f.RegisterUnitEvent = function(...) switches = switches + 1; return on(...) end
        f.UnregisterEvent = function(...) switches = switches + 1; return off(...) end
    end
    for _ = 1, 5 do pass(2); cast(CLAW) end
    T.eq(switches, 0, "five builders two seconds apart")
    -- The hits heard meanwhile cost no more than the first look.
    pass(1)
    local real, looked = UnitGUID, 0
    _G.UnitGUID = function(...) looked = looked + 1; return real(...) end
    for _ = 1, 10 do stub.FireEvent("UNIT_COMBAT", "target", "WOUND", "", 100, 1) end
    _G.UnitGUID = real
    T.eq(looked, 0, "nothing read from them")
    -- A DoT cast now is followed as ever.
    cast(COR)
    T.eq(D.Left("target"), 40)
    stub.Advance(3)
    stub.FireEvent("UNIT_COMBAT", "target", "WOUND", "", 10, 32)
    T.eq(D.Left("target"), 30, "its tick counts")
    D.Forget()
    T.eq(#listeners(), 0, "forgotten: off at once")

    cast(CLAW)
    pass(7)
    T.eq(#listeners(), 0, "nothing cast for a while: off, still in the fight")
    cast(CLAW)
    pass(1)
    T.truthy(#listeners() > 0)
    stub.LeaveCombat()
    pass(1)
    T.eq(#listeners(), 0, "the fight over: off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
