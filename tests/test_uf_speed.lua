local stub = require("stub")
local H = require("helpers")

-- Work the unit frames did that a player never saw: the same shape laid out
-- again, timers and colors made per light or per paint, a burst of events each
-- redrawing everything. Each test counts the waste its fix removed.

local function login(before)
    local DUI, ns = stub.Load({ module = true, before = before })
    stub.RunTimers()
    return DUI, ns
end

-- The motion kit's shared driver, n frames at 60 a second.
local function frames(DUI, n)
    for _ = 1, n do
        local d = DUI.Motion.Driver()
        if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 1 / 60) end
    end
end

-- Calls of Style.LayoutShell for one shell, until the returned function is called.
local function countLayouts(shell)
    local Style = DaylightUI.Style
    local real, n = Style.LayoutShell, 0
    Style.LayoutShell = function(s, ...)
        if s == shell then n = n + 1 end
        return real(s, ...)
    end
    return function()
        Style.LayoutShell = real
        return n
    end
end

-- New color objects made until the returned function is called.
local function countColors()
    local real, n = _G.CreateColor, 0
    _G.CreateColor = function(...)
        n = n + 1
        return real(...)
    end
    return function()
        _G.CreateColor = real
        return n
    end
end

-- Runs the cast bar's slide to its end; returns the frames it took.
local function slide(h)
    local n = 0
    while h.slide.driver:IsShown() and n < 200 do
        stub.RunOnUpdate(h.slide.driver, 1 / 60)
        n = n + 1
    end
    return n
end

local function cast(name)
    stub.units.player = stub.units.player or { name = "Me", isPlayer = true, class = "MAGE" }
    stub.units.player.cast = name and { name = name, notInterruptible = false, duration = stub.Duration(2) } or nil
    stub.FireEvent(name and "UNIT_SPELLCAST_START" or "UNIT_SPELLCAST_STOP", "player")
end

-- Each frame of the slide the bar's angled end meets the frame's edge at a new
-- spot, so its shell is laid out again. Showing it, then asking it to slide to
-- where it already is, laid the same shape out twice more each cast.
T.test("speed: a cast lays the hung bar's shell out once to show it and once per slide step", function()
    local DUI, ns = login()
    local h, f = ns.playerCastbar, ns.frames.player
    T.truthy(h.column, "hung under the player frame")
    T.truthy(f:IsVisible(), "the frame shows, so the bar slides")
    local stop = countLayouts(DUI.Style.GetShell(h))
    cast("Fireball")
    local out = slide(h)
    T.truthy(out > 2, "it slid out over several frames")
    cast(nil)
    local back = slide(h)
    T.truthy(back > 2, "and back")
    T.falsy(h:IsShown(), "put away under the frame")
    local n = stop()
    print(string.format("  (one cast: %d shell layouts over %d slide steps)", n, out + back))
    T.eq(n, out + back + 1, "one layout to show it, one per step")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Every stop, failed or interrupted cast event of a bar already put away moved
-- it to the end of its slide again and re-laid its whole shell, and the swing
-- bars under it too.
T.test("speed: stop events on a bar already put away lay nothing out; it gets its shape back when it shows", function()
    local DUI, ns = login()
    local h = ns.playerCastbar
    cast("Fireball"); slide(h)
    cast(nil); slide(h)
    T.falsy(h:IsShown())
    local moved, realMoved = 0, h.moved
    if realMoved then h.moved = function(...) moved = moved + 1; return realMoved(...) end end
    local stop = countLayouts(DUI.Style.GetShell(h))
    for _ = 1, 5 do stub.FireEvent("UNIT_SPELLCAST_FAILED", "player") end
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    T.eq(stop(), 0, "no shell layout for a hidden bar")
    T.eq(moved, 0, "nor for what hangs under it")
    h.moved = realMoved
    -- Shown again, its shape is the one for where it starts its slide.
    cast("Frostbolt")
    local c, sl = h.column, DUI.Style.GetSlant(h)
    T.truthy(sl and sl.ref, "it continues the frame's edge")
    T.near(sl.ref.height, c.fH + c.height - c.lift - c.height * (1 - h.slide.p), 0.001,
        "measured from where it sits now")
    slide(h)
    sl = DUI.Style.GetSlant(h)
    T.near(sl.ref.height, c.fH + c.height - c.lift, 0.001, "and where it settles")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A pull lit every frame and tile with a timer and a tween of its own each,
-- and the lights' frames were made on the first pull.
T.test("speed: a fight's lights are made ahead and run on one tween, a beat apart", function()
    local DUI, ns = login(function()
        stub.units.target = { name = "Defias Pillager", isPlayer = false, reaction = 2, level = 32,
                              health = 72, maxHealth = 100, power = 40, maxPower = 100 }
    end)
    frames(DUI, 90)
    local player, target = ns.frames.player, ns.frames.target
    T.truthy(player.moments and player.moments.edge, "your frame's light is there before any fight")
    T.truthy(target.moments and target.moments.edge, "the target's too")
    local timers, tweens = 0, 0
    local realAfter, realTween = C_Timer.After, DUI.Motion.Tween
    C_Timer.After = function(...) timers = timers + 1; return realAfter(...) end
    DUI.Motion.Tween = function(key, from, to, dur, ...)
        if type(dur) == "number" and dur > 0 then tweens = tweens + 1 end
        return realTween(key, from, to, dur, ...)
    end
    ns.Moments.Fight(true)
    C_Timer.After, DUI.Motion.Tween = realAfter, realTween
    T.eq(timers, 0, "no timer per light")
    T.eq(tweens, 1, "one tween for the whole ripple")
    local lit, later = player.moments.edge.light, target.moments.edge.light
    T.truthy(lit:IsShown(), "on you at once")
    T.falsy(later:IsShown(), "the target waits its turn")
    frames(DUI, 3)
    T.truthy(later:IsShown(), "and lights a beat later")
    local r = DUI.Style.Accent()
    T.near((later:GetVertexColor()), r, 0.001, "in the accent")
    frames(DUI, 90)
    T.falsy(lit:IsShown(), "gone once it has run")
    T.falsy(later:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A cast you can't interrupt in a boss fight (a secret flag) made two color
-- objects for the bar's empty part on every paint.
T.test("speed: a secret can't-interrupt flag paints the empty part with no new colors", function()
    local _, ns = stub.Load({ module = true, login = false })
    local CB = ns.CastBar
    local h = CB.Create("player")
    CB.Layout(h, ns.DEFAULTS.playerCastbar)
    CB.cfg.fill = "plain"
    stub.units.player = { cast = { name = "X", notInterruptible = stub.Secret(true), duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.truthy(DaylightUI.Style.BarBack(h.bar).__vertexFromBoolean, "the empty part follows the flag")
    local made = countColors()
    for _ = 1, 10 do CB.ApplyColor(h) end
    T.eq(made(), 0, "the bar's two colors are refilled")
    local v = DaylightUI.Style.BarBack(h.bar).__vertexFromBoolean
    local lc, k = CB.cfg.locked, DaylightUI.Style.BAR_BACK_DIM
    T.near(v[2].r, lc[1] * k, 1e-6, "still the locked color, dimmed")
end)

-- The portrait ring's two-color looks and the card backdrop made new color
-- objects on every paint (every unit change, every style change).
T.test("speed: the ring and the card backdrop repaint with no new colors", function()
    local DUI, ns = login()
    local UF = ns.UF
    DUI:Set("UnitFrames", "player.portraitRing", "dark")
    stub.RunTimers()
    local f = ns.frames.player
    T.truthy(f.portrait and f.portrait:IsShown(), "your portrait shows")
    UF.PaintRing(f)
    local made = countColors()
    for _ = 1, 10 do UF.PaintRing(f) end
    T.eq(made(), 0, "the dark ring's pair is refilled")
    if not f.backdrop then UF.CreateBackdrop(f) end
    f.backdropMode = "class"
    f.backdrop:Show()
    UF.UpdateBackdrop(f)
    made = countColors()
    for _ = 1, 10 do UF.UpdateBackdrop(f) end
    T.eq(made(), 0, "the backdrop's wash and fade keep theirs")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The range fade paints each frame and tile five times a second; one with no
-- parts fading with it made an empty table each time.
T.test("speed: a range paint makes no garbage for a frame with no parts fading with it", function()
    local _, ns = login()
    local f = ns.frames.player
    ns.UF.UpdateRange(f)
    T.truthy(f.rangeRead, "the range was read")
    local kids = f.fadeKids
    f.fadeKids = nil
    local without = H.garbageMadeBy(function() ns.UF.PaintFade(f, 1) end, 300)
    f.fadeKids = {}
    local with = H.garbageMadeBy(function() ns.UF.PaintFade(f, 1) end, 300)
    f.fadeKids = kids
    T.truthy(without <= with + 1, string.format("%.1f KB without parts, %.1f KB with an empty list", without, with))
end)

-- Marking mobs in a row sends a burst of marker updates; each one asked every
-- frame and tile.
T.test("speed: a burst of raid marker updates is one pass on the next frame", function()
    local _, ns = login()
    local real, n = ns.UF.UpdateMarker, 0
    ns.UF.UpdateMarker = function(...) n = n + 1; return real(...) end
    stub.FireEvent("RAID_TARGET_UPDATE")
    stub.RunTimers()
    local one = n
    T.truthy(one > 0, "the frames were asked")
    n = 0
    for _ = 1, 5 do stub.FireEvent("RAID_TARGET_UPDATE") end
    stub.RunTimers()
    ns.UF.UpdateMarker = real
    T.eq(n, one, "five updates, one pass")
end)

-- Group changes re-park the game's hidden frames; a filling raid sent dozens.
T.test("speed: the game's frames are parked again once a frame, however many roster updates arrive", function()
    local _, ns = login()
    local B = ns.Blizzard
    local real, n = B.Repark, 0
    B.Repark = function(...) n = n + 1; return real(...) end
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    T.eq(n, 1, "a roster update parks them again")
    n = 0
    for _ = 1, 5 do stub.FireEvent("GROUP_ROSTER_UPDATE") end
    stub.RunTimers()
    B.Repark = real
    T.eq(n, 1, "five, once")
end)

-- The status pass (resting, leader, level up) asked every icon of every frame to
-- fade to where it already rested.
T.test("speed: the status pass leaves icons already where they belong", function()
    local DUI, ns = login()
    stub.FireEvent("PLAYER_UPDATE_RESTING")
    stub.RunTimers()
    frames(DUI, 90)
    local icons = {}
    for _, f in pairs(ns.frames) do
        if f.status then for _, t in pairs(f.status.icons) do icons[t] = true end end
    end
    T.truthy(next(icons), "some frame has status icons")
    local real, n = DUI.Motion.AlphaTo, 0
    DUI.Motion.AlphaTo = function(region, ...)
        if icons[region] then n = n + 1 end
        return real(region, ...)
    end
    stub.FireEvent("PLAYER_UPDATE_RESTING")
    stub.RunTimers()
    DUI.Motion.AlphaTo = real
    T.eq(n, 0, "nothing changed: no fades started")
    -- A change still eases in.
    stub.resting = true
    n = 0
    DUI.Motion.AlphaTo = function(region, ...)
        if icons[region] then n = n + 1 end
        return real(region, ...)
    end
    stub.FireEvent("PLAYER_UPDATE_RESTING")
    stub.RunTimers()
    DUI.Motion.AlphaTo = real
    stub.resting = nil
    T.truthy(n > 0, "resting: the icon fades in")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Your target changing asks every group tile whether it's the one; each change
-- made a new fade step for the tile's outline.
T.test("speed: a tile's target outline fades with the same step every time", function()
    local DUI, ns = login()
    local b = CreateFrame("Button", "DaylightUIRaidHeaderUnitButton1", ns.Raid.header)
    b:SetAttribute("unit", "raid3")
    stub.units.raid3 = { name = "Teft", isPlayer = true, class = "WARRIOR", health = 40, maxHealth = 80 }
    ns.Raid.header.initialConfigFunction(ns.Raid.header, b:GetName())
    T.truthy(b.targetMark and b.markOn, "the tile has its outline")
    local steps = {}
    local realTween, realIs = DUI.Motion.Tween, _G.UnitIsUnit
    DUI.Motion.Tween = function(key, from, to, dur, step, ...)
        if type(key) == "string" and key:find("^tmark:") and step then steps[#steps + 1] = step end
        return realTween(key, from, to, dur, step, ...)
    end
    local on = false
    _G.UnitIsUnit = function(a, c) if c == "target" then return on end return realIs(a, c) end
    for _ = 1, 3 do
        on = not on
        ns.GroupParts.UpdateTargetMark(b)
    end
    DUI.Motion.Tween, _G.UnitIsUnit = realTween, realIs
    T.eq(#steps, 3, "three changes, three fades")
    T.truthy(steps[1] == steps[2] and steps[2] == steps[3], "one step, made once")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A raid growing past 10 (or 20) whose new size follows Raid 10's setup laid
-- all forty tiles out again for the same look; only the holder's room changes.
T.test("speed: a raid crossing 10 with the same setup resizes its holder, not every tile", function()
    local _, ns = login()
    stub.SetGroup(true, true, 8)
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    T.eq(ns.Raid.laidSize, 10)
    local real, n = ns.Raid.Layout, 0
    ns.Raid.Layout = function(...) n = n + 1; return real(...) end
    stub.SetGroup(true, true, 14)
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    ns.Raid.Layout = real
    T.eq(n, 0, "no tile laid out again")
    T.eq(ns.Raid.laidSize, 20, "the raid of 14 runs the 20-player size")
    local w, ht = ns.Raid.holder:GetSize()
    ns.Raid.LayoutNow(ns.module.db)
    local w2, h2 = ns.Raid.holder:GetSize()
    T.near(w, w2, 0.01, "the holder as wide as a whole layout makes it")
    T.near(ht, h2, 0.01, "and as tall")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A filling raid sends many roster updates; each one re-placed the leader
-- tools and laid both their shells out again.
T.test("speed: a roster update that changes nothing for the leader tools leaves them in place", function()
    local _, ns = stub.Load({ module = true, before = function()
        stub.units.player = { name = "Me", class = "PRIEST", isPlayer = true, leader = true }
        stub.SetGroup(true, true, 10)
    end })
    stub.RunTimers()
    local L = ns.Leader
    T.truthy(L.tab and L.tab:IsShown(), "the leader's tab")
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    local real, n = L.Place, 0
    L.Place = function(...) n = n + 1; return real(...) end
    for _ = 1, 3 do stub.FireEvent("GROUP_ROSTER_UPDATE") end
    stub.RunTimers()
    T.eq(n, 0, "nothing changed: not placed again")
    -- No longer leading: placed again, and the tab goes.
    stub.units.player.leader = false
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    L.Place = real
    T.eq(n, 1, "a change places it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The druid bars predict Cat and Bear Form ten times a second while Cat's
-- energy climbs back; each prediction was a new table.
T.test("speed: the form predictions fill a table they're handed", function()
    local _, ns = stub.Load({ module = true, login = false })
    local M = ns.FormModel
    local s = M.NewEnergyState()
    M.Transition(s, nil, "cat", 100, 0)
    M.Transition(s, "cat", "caster", 100, 50)
    local into = {}
    T.eq(M.PredictEnergy(s, 3, 104, 100, into), into, "the same table back")
    T.eq(into.value, M.PredictEnergy(s, 3, 104, 100).value, "the same answer")
    T.eq(M.PredictEnergy(s, 0, 104, 100, into), into)
    T.eq(into.value, 0, "refilled, not left over")
    local rage = {}
    T.eq(M.PredictRage(3, 100, rage), rage)
    T.eq(rage.possible, M.PredictRage(3, 100).possible)
end)

-- A join reorders the tiles, handing most of them someone else. The client's
-- containers re-read every aura when given a new unit, and each tile read them
-- all a second time straight after: twice the work on every tile at once.
T.test("speed: a tile handed someone else reads each aura row once", function()
    local _, ns = login()
    local h = ns.Raid.header
    stub.units.raid3 = { name = "Teft", isPlayer = true, class = "WARRIOR", health = 40, maxHealth = 80 }
    stub.units.raid4 = { name = "Lift", isPlayer = true, class = "PRIEST", health = 40, maxHealth = 80 }
    local b = CreateFrame("Button", "DaylightUIRaidHeaderUnitButton1", h)
    b:SetAttribute("unit", "raid3")
    h.initialConfigFunction(h, b:GetName())
    stub.RunTimers()
    local rows = {}
    for _, c in pairs({ b.dispel, b.tint, b.glowBox }) do rows[#rows + 1] = c end
    for _, c in ns.AuraGroups.Containers(b.auraSet) do rows[#rows + 1] = c end
    for _, c in pairs(b.auraSet.ind or {}) do if not c.plain then rows[#rows + 1] = c end end
    T.truthy(#rows >= 3, "the tile has aura rows")
    local before = {}
    for i, c in ipairs(rows) do before[i] = c.__refreshes or 0 end
    b:SetAttribute("unit", "raid4")
    for i, c in ipairs(rows) do
        T.eq((c.__refreshes or 0) - before[i], 1, "row " .. i .. " read once")
        T.eq(c:GetUnit(), "raid4")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
