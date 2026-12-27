local stub = require("stub")

-- The time as it reads: your own cast's time is split into its whole seconds
-- and its tenths (CB.WriteTime).
local function timeText(h)
    return (h.time.__text or "") .. (h.timeFrac and h.timeFrac.__text or "")
end

-- An ended cast bar fades out (Motion.FAST) before it hides, so run the tweens.
local function fadeOut()
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 30 do if d then stub.RunOnUpdate(d, 1 / 60) end end
end

local function setup()
    local _, ns = stub.Load({ module = true, login = false })
    local h = ns.CastBar.Create("player")
    ns.CastBar.Layout(h, ns.DEFAULTS.playerCastbar)
    ns.CastBar.cfg.fill = "plain"   -- flat colors unless a test asks for the pairs
    return h, ns
end

T.test("a cast shows the bar with the client driving the fill", function()
    local h = setup()
    local d = stub.Duration(1.23)
    stub.units.player = { cast = { name = "Frostbolt", texture = 135846, notInterruptible = false, duration = d } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.truthy(h:IsShown())
    T.eq(h.bar.__timer[1].GetRemainingDuration(), 1.23, "the client's duration (a secret copy)")
    T.eq(h.bar.__timer[2], Enum.StatusBarInterpolation.Immediate)
    T.eq(h.bar.__timer[3], Enum.StatusBarTimerDirection.ElapsedTime)
    T.eq(h.text.__text, "Frostbolt")
    T.eq(h.icon.__texture, 135846)
end)

T.test("a channel drains", function()
    local h = setup()
    stub.units.player = { channel = { name = "Mind Flay", notInterruptible = false, duration = stub.Duration(2) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    T.eq(h.bar.__timer[3], Enum.StatusBarTimerDirection.RemainingTime)
end)

T.test("a mob's channel with no display name still shows its bar", function()
    local _, ns = setup()
    local t = ns.CastBar.Create("target")
    ns.CastBar.Layout(t, ns.DEFAULTS.targetCastbar)
    stub.units.target = { name = "Foe", reaction = 2, channel = { name = "Mind Flay", displayName = false, duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "target")
    T.truthy(t:IsShown(), "the channel shows")
    T.eq(stub.Text(t.text), "Mind Flay", "named by the spell when the display name is missing")
end)

-- The game hands every ordinary channel over as "Channeling" (its CHANNELING text).
T.test("a channel shows its spell's name, not the word Channeling, on every cast bar", function()
    local h, ns = setup()
    local was = _G.CHANNELING
    _G.CHANNELING = "Channeling"
    stub.units.player = { channel = { name = "Wrack", displayName = "Channeling", duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    T.eq(h.text.__text, "Wrack", "yours")
    -- A readable display name that says something is still the one shown.
    stub.units.player = { channel = { name = "Open", displayName = "Opening", duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    T.eq(h.text.__text, "Opening", "a real display name stays")
    for _, unit in ipairs({ "target", "focus" }) do
        local t = ns.CastBar.Create(unit)
        ns.CastBar.Layout(t, ns.DEFAULTS[unit .. "Castbar"])
        stub.units[unit] = { name = "Foe", reaction = 2, channel = { name = "Drain Life", displayName = "Channeling", duration = stub.Duration(3) } }
        stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", unit)
        T.eq(stub.Text(t.text), "Drain Life", unit .. " out of a fight")
        stub.EnterCombat()
        stub.SetRestriction("Encounter", true)
        T.truthy(issecretvalue((UnitChannelInfo(unit))), unit .. ": the name is secret now")
        stub.units[unit].channel.name = "Mind Flay"
        stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", unit)
        T.eq(stub.Text(t.text), "Mind Flay", unit .. " in a boss fight")
        stub.SetRestriction("Encounter", false)
        stub.LeaveCombat()
    end
    _G.CHANNELING = was
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("channel ticks: lines between a channel's ticks on your own bar only", function()
    local h, ns = setup()
    local CB = ns.CastBar
    local function shown(bar)
        local n = 0
        for _, t in ipairs(bar.tickLines or {}) do if t:IsShown() then n = n + 1 end end
        return n
    end
    h.bar:SetSize(200, 20)   -- the fake game doesn't size a bar from its anchors
    stub.units.player = { channel = { name = "Drain Life", spellID = 11700, duration = stub.Duration(5) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    T.eq(shown(h), 0, "off by default")
    CB.cfg.channelTicks = true
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    T.eq(shown(h), 4, "five ticks, four lines between them")
    stub.units.player = { cast = { name = "Shadow Bolt", duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.eq(shown(h), 0, "a plain cast has none")
    stub.units.player = { channel = { name = "Unknown", spellID = 999999, duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    T.eq(shown(h), 0, "a channel not on the list has none")
    -- Wrack, Forever's Affliction channel: 6 seconds, a hit every second.
    stub.units.player = { channel = { name = "Wrack", spellID = 1316697, duration = stub.Duration(6) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    T.eq(shown(h), 5, "Wrack: six ticks, five lines")
    local t = CB.Create("target")
    CB.Layout(t, ns.DEFAULTS.targetCastbar)
    t.bar:SetSize(200, 20)
    stub.units.target = { name = "Foe", reaction = 2, channel = { name = "Mind Flay", spellID = 15407, duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "target")
    T.eq(shown(t), 0, "only your own bar")
    CB.ShowSample(h, ns.Test.CASTS.player)
    T.eq(shown(h), 4, "the sample turns into a channel to show them")
    T.eq(h.text.__text, "Drain Life")
    CB.cfg.channelTicks = false
end)

-- A warlock wants Drain Life green and Drain Soul purple at a glance.
T.test("spell colors: your cast of a listed spell takes its color, any rank, others keep theirs", function()
    local h, ns = setup()
    local CB, Style = ns.CastBar, DaylightUI.Style
    stub.spells = { [689] = { name = "Drain Life" }, [11700] = { name = "Drain Life" }, [686] = { name = "Shadow Bolt" } }
    CB.cfg.spellColors = { { name = "drain life", color = { 0.2, 0.8, 0.3 } } }
    local function hi(bar)
        local g = bar:GetStatusBarTexture().__gradient
        return g and g[3]
    end
    local wr, wg, wb = Style.Soften(0.2, 0.8, 0.3)
    for _, id in ipairs({ 689, 11700 }) do
        stub.units.player = { channel = { name = "Drain Life", spellID = id, duration = stub.Duration(5) } }
        stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
        local c = hi(h.bar)
        T.truthy(c, "a gradient from the picked color, rank " .. id)
        T.near(c.r, wr, 1e-6); T.near(c.g, wg, 1e-6); T.near(c.b, wb, 1e-6)
    end
    stub.units.player = { cast = { name = "Shadow Bolt", spellID = 686, duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.isnil(hi(h.bar), "a spell not on the list keeps the cast color")
    T.near(h.bar:GetStatusBarTexture().__vertex[1], CB.cfg.cast[1], 1e-6)
    stub.units.player = { cast = { name = "Drain Life", spellID = 689, notInterruptible = true, duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.isnil(hi(h.bar), "can't be interrupted still wins: it's a warning")
    local t = CB.Create("target")
    CB.Layout(t, ns.DEFAULTS.targetCastbar)
    stub.units.target = { name = "Foe", reaction = 2, channel = { name = "Drain Life", spellID = 689, duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "target")
    T.isnil(hi(t.bar), "only your own bar: another unit's spell can be secret")
    -- The preview shows the last spell picked, in its color.
    CB.ShowSample(h, ns.Test.CASTS.player)
    T.eq(h.text.__text, "drain life")
    T.truthy(hi(h.bar), "the sample in the picked color")
    CB.cfg.spellColors = {}
    CB.ShowSample(h, ns.Test.CASTS.player)
    T.eq(h.text.__text, "Holy Light", "no list: the usual sample")
    T.isnil(hi(h.bar))
    stub.spells = nil
end)

T.test("spell colors: added by id or name, each in its own color, recolored and taken off", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local CB = ns.CastBar
    stub.spells = { [689] = { name = "Drain Life" }, [1120] = { name = "Drain Soul" } }
    T.eq(CB.AddSpellColor("689"), "Drain Life", "by id, the game's name kept")
    local name, why = CB.AddSpellColor("424242")
    T.isnil(name); T.truthy(why, "an id with no spell says so")
    T.eq(CB.AddSpellColor("1120"), "Drain Soul")
    local list = DUI:Get("UnitFrames", "casts.spellColors")
    T.eq(#list, 2)
    T.truthy(list[1].color[1] ~= list[2].color[1] or list[1].color[3] ~= list[2].color[3], "each starts in its own color")
    CB.AddSpellColor("689")
    list = DUI:Get("UnitFrames", "casts.spellColors")
    T.eq(#list, 2, "no second line for the same spell")
    T.eq(list[2].name, "Drain Life", "it moves last, so the preview shows it")
    CB.SetSpellColor(2, { 0.1, 0.9, 0.2 })
    T.eq(DUI:Get("UnitFrames", "casts.spellColors")[2].color[2], 0.9)
    T.eq(CB.cfg.spellColors[2].color[2], 0.9, "the bars read the saved list")
    CB.RemoveSpellColor(1)
    list = DUI:Get("UnitFrames", "casts.spellColors")
    T.eq(#list, 1); T.eq(list[1].name, "Drain Life")
    CB.RemoveSpellColor(1)
    T.eq(#DUI:Get("UnitFrames", "casts.spellColors"), 0)
    stub.spells = nil
end)

T.test("a secret interruptible flag lays the locked color over the fill, the client picks", function()
    local h, ns = setup()
    local lc = ns.CastBar.cfg.locked
    stub.units.player = { cast = { name = "X", notInterruptible = stub.Secret(true), duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.falsy(h.bar:GetStatusBarTexture().__vertexFromBoolean, "the fill keeps its own color")
    local o = h.lockTex
    T.truthy(o and o:IsShown(), "the overlay shows")
    T.eq(o.__vertex[1], lc[1]); T.eq(o.__vertex[2], lc[2]); T.eq(o.__vertex[3], lc[3])
    T.truthy(stub.Drawn(o, h.bar) > 0.99, "shown for a cast nobody can stop")
    stub.units.player = { cast = { name = "X", notInterruptible = stub.Secret(false), duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.eq(stub.Drawn(o, h.bar), 0, "hidden for one you can")
    stub.units.player = { cast = { name = "X", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.falsy(o:IsShown(), "a plain flag needs no overlay")
end)

-- An enemy's uninterruptible cast in a fight was gray over the cast color's olive
-- empty part.
T.test("a secret interruptible flag picks the empty part's color too", function()
    local h, ns = setup()
    local Style = DaylightUI.Style
    local lc, k = ns.CastBar.cfg.locked, Style.BAR_BACK_DIM
    local back = Style.BarBack(h.bar)
    -- The empty part's own color, from a cast with a plain flag.
    stub.units.player = { cast = { name = "X", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local w = { back.__vertex[1], back.__vertex[2], back.__vertex[3] }
    stub.units.player = { cast = { name = "X", notInterruptible = stub.Secret(true), duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local v = back.__vertexFromBoolean
    T.truthy(v, "the empty part's color from the secret flag")
    T.near(v[2].r, lc[1] * k, 1e-6); T.near(v[2].g, lc[2] * k, 1e-6); T.near(v[2].b, lc[3] * k, 1e-6)
    T.near(v[3].r, w[1], 1e-6); T.near(v[3].g, w[2], 1e-6); T.near(v[3].b, w[3], 1e-6)
    T.near(back.__vertex[1], lc[1] * k, 1e-6, "a locked cast shows the locked color, as the client picks it")
end)

T.test("a craft looks like any other cast, never the locked gray", function()
    local h, ns = setup()
    local lc, nc = ns.CastBar.cfg.locked, ns.CastBar.cfg.cast
    -- The client says a craft can't be interrupted.
    stub.units.player = { cast = { name = "Rough Bronze Cuirass", tradeSkill = true, notInterruptible = true,
                                   duration = stub.Duration(4.5) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local v = h.bar:GetStatusBarTexture().__vertex
    T.eq(v[1], nc[1]); T.eq(v[2], nc[2]); T.eq(v[3], nc[3])
    T.falsy(v[1] == lc[1] and v[2] == lc[2], "not the locked color")
end)

T.test("a cast that can't be interrupted uses the locked color, over class color", function()
    local h, ns = setup()
    local lc = ns.CastBar.cfg.locked
    ns.CastBar.cfg.classColor = true
    stub.units.player = { cast = { name = "X", notInterruptible = true, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local v = h.bar:GetStatusBarTexture().__vertex
    T.eq(v[1], lc[1]); T.eq(v[2], lc[2]); T.eq(v[3], lc[3])
    ns.CastBar.cfg.classColor = false
    stub.units.player = { cast = { name = "X", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.eq(h.bar:GetStatusBarTexture().__vertex[1], ns.CastBar.cfg.cast[1])
end)

T.test("a failed attempt while still casting keeps the bar up", function()
    local h = setup()
    stub.units.player = { cast = { name = "X", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    stub.FireEvent("UNIT_SPELLCAST_FAILED", "player")
    T.truthy(h:IsShown())
    stub.units.player = {}
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    fadeOut()   -- an ended cast fades out FAST first
    T.falsy(h:IsShown())
end)

-- The font's digits aren't one width, so right-aligned "1.9" and "1.1" put the
-- 1 in different spots and the seconds shook as the tenths counted down.
T.test("the time's whole seconds stand still while the tenths count down", function()
    local h = setup()
    h.bar:SetSize(200, 20)
    stub.units.player = { cast = { name = "X", notInterruptible = false, duration = stub.Duration(1.95) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    stub.RunOnUpdate(h, 0.06)
    T.eq(timeText(h), "1.9")
    local w = h.timeFrac:GetWidth()
    local p1 = { h.time:GetPoint(1) }
    T.eq(p1[2], h.timeFrac, "the seconds end where the tenths begin")
    h.duration = stub.Duration(1.15)
    stub.RunOnUpdate(h, 0.06)
    T.eq(timeText(h), "1.1")
    T.eq(h.time.__text, "1", "the seconds' own text is unchanged")
    T.eq(h.timeFrac:GetWidth(), w, "the tenths' box keeps its width")
    local fp = { h.timeFrac:GetPoint(1) }
    T.eq(fp[1], "RIGHT"); T.eq(fp[2], h.bar)
end)

-- Split in two, the time lost the font's own spacing between the seconds and
-- the dot: an outline pads each text on both sides, so "2.4" read "2 .4". The
-- seconds overlap the tenths by what one whole string saves over two pieces.
T.test("the split time reads as one number, with no gap before the dot", function()
    local h = setup()
    h.bar:SetSize(200, 20)
    local old = stub.measure
    stub.measure = function(fs) return #fs.__text * 7 + 4 end
    stub.units.player = { cast = { name = "X", notInterruptible = false, duration = stub.Duration(2.42) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    stub.RunOnUpdate(h, 0.06)
    stub.measure = old
    T.eq(timeText(h), "2.4")
    local p = { h.time:GetPoint(1) }
    T.eq(p[2], h.timeFrac)
    T.eq(p[4], 4, "the seconds slide over the padding the split added")
end)

T.test("remaining time is written on update", function()
    local h = setup()
    stub.units.player = { cast = { name = "X", notInterruptible = false, duration = stub.Duration(1.23) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    stub.RunOnUpdate(h, 0.06)
    T.eq(timeText(h), "1.2")
end)

T.test("a disabled cast bar never shows", function()
    local _, ns = stub.Load({ module = true, login = false })
    local h = ns.CastBar.Create("player")
    ns.CastBar.Layout(h, { enabled = false, width = 240, height = 18, showIcon = true })
    stub.units.player = { cast = { name = "X", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.falsy(h:IsShown())
end)

T.test("a bar placed into another bar covers it, opaque, with text that fits", function()
    local _, ns = stub.Load({ module = true, login = false })
    local target = CreateFrame("Frame", nil, UIParent)
    local power = CreateFrame("StatusBar", nil, target)
    local h = ns.CastBar.Create("target", target, power)
    ns.CastBar.Layout(h, ns.DEFAULTS.targetCastbar, ns.DEFAULTS.target)
    local p, rel = h:GetPoint(1)
    T.eq(p, "ALL"); T.eq(rel, power)
    T.truthy(h:GetFrameLevel() > power:GetFrameLevel(), "drawn over the power bar")
    T.eq(h.bg.__color[4], 1, "opaque backing")
    T.isnil(DaylightUI.Style.GetShell(h), "no border of its own")
    T.eq(h.text.__font[2], math.min(ns.DEFAULTS.targetCastbar.spell.size, ns.CastBar.FitText(ns.DEFAULTS.target.powerHeight)))
    local _, _, _, _, y = h.text:GetPoint(1)
    T.truthy(y > 0, "lifted to sit centered")
    T.isnil(h.icon)
end)

T.test("inside a frame the text takes its own size, nudge and color", function()
    local _, ns = stub.Load({ module = true, login = false })
    local target = CreateFrame("Frame", nil, UIParent)
    local h = ns.CastBar.Create("target", target, CreateFrame("StatusBar", nil, target))
    ns.CastBar.Layout(h, ns.DEFAULTS.targetCastbar, ns.DEFAULTS.target)
    local _, _, _, x0, y0 = h.text:GetPoint(1)
    local _, _, _, tx0 = h.time:GetPoint(1)
    local cfg = { enabled = true, insideTextSize = 15, insideTextX = 6, insideTextY = -9,
                  spell = { color = { 1, 0.5, 0 } }, time = { color = { 1, 0.5, 0 } } }
    ns.CastBar.Layout(h, cfg, ns.DEFAULTS.target)
    T.eq(h.text.__font[2], 15); T.eq(h.time.__font[2], 15)
    local _, _, _, x, y = h.text:GetPoint(1)
    local _, _, _, tx, ty = h.time:GetPoint(1)
    T.eq(x, x0 + 6); T.eq(y, y0 - 9); T.eq(tx, tx0 + 6); T.eq(ty, y0 - 9)
    T.eq(h.text.__textColor[2], 0.5); T.eq(h.time.__textColor[3], 0)
end)

T.test("inside a frame a text size the player picked is kept, the default fits the bar", function()
    local _, ns = stub.Load({ module = true, login = false })
    local target = CreateFrame("Frame", nil, UIParent)
    local h = ns.CastBar.Create("target", target, CreateFrame("StatusBar", nil, target))
    local fit = ns.CastBar.FitText(ns.DEFAULTS.target.powerHeight)
    ns.CastBar.Layout(h, { enabled = true, spell = { size = 20 }, time = { size = 12 } }, ns.DEFAULTS.target)
    T.eq(h.text.__font[2], 20, "the picked spell name size")
    T.eq(h.time.__font[2], math.min(12, fit), "the default time size still fits the power bar")
end)

T.test("an enemy's secret cast data goes straight to the client widgets", function()
    local _, ns = stub.Load({ module = true, login = false })
    local target = CreateFrame("Frame", nil, UIParent)
    local h = ns.CastBar.Create("target", target, CreateFrame("StatusBar", nil, target))
    ns.CastBar.Layout(h, ns.DEFAULTS.targetCastbar, ns.DEFAULTS.target)
    local name, flag = stub.Secret("Shadow Bolt"), stub.Secret(false)
    stub.units.target = { cast = { name = name, notInterruptible = flag, duration = stub.Duration(stub.Secret(1.5)) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    T.truthy(h:IsShown())
    T.eq(h.text.__text, name)
    stub.RunOnUpdate(h, 0.06)
    T.eq(h.time.__text.secretFormat, "%.1f")
end)

T.test("the time text updates at most every 0.05s", function()
    local h = setup()
    stub.units.player = { cast = { name = "X", notInterruptible = false, duration = stub.Duration(1.23) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    stub.RunOnUpdate(h, 0.02)
    stub.RunOnUpdate(h, 0.02)
    T.isnil(h.time.__text)
    stub.RunOnUpdate(h, 0.02)
    T.eq(timeText(h), "1.2")
end)

T.test("cast bars: an interrupt holds the bar a moment, red, then it goes", function()
    local h, ns = setup()
    stub.units.player = { cast = { name = "Frostbolt", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    stub.units.player = {}
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    T.truthy(h:IsShown(), "held")
    T.eq(h.text.__text, INTERRUPTED or "Interrupted")
    T.eq(h.bar:GetStatusBarTexture().__vertex[1], ns.CastBar.cfg.interrupted[1], "red")
    stub.RunTimers()
    fadeOut()   -- an ended cast fades out FAST first
    T.falsy(h:IsShown(), "then gone")
end)

-- Moving in a cast's last moments: the client calls it interrupted, the server finishes it.
local function lateMove(first)
    local h, ns = setup()
    stub.units.player = { cast = { name = "Frostbolt", spellID = 116, notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-9", 116)
    stub.units.player = {}
    if first == "success" then
        stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-9", 116)
        stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-9", 116)
    else
        stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-9", 116)
        stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-9", 116)
    end
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player", "Cast-9", 116)
    return h, ns
end

T.test("cast bars: your cast the server finished isn't shown interrupted (success first)", function()
    local h, ns = lateMove("success")
    T.falsy(h.holding, "no hold")
    T.truthy(h.text.__text ~= (INTERRUPTED or "Interrupted"), "not called interrupted")
    T.truthy(h.bar:GetStatusBarTexture().__vertex[1] ~= ns.CastBar.cfg.interrupted[1], "not red")
    fadeOut()
    T.falsy(h:IsShown(), "it leaves as a finished cast")
end)

T.test("cast bars: your cast the server finished isn't shown interrupted (interrupt first)", function()
    local h, ns = lateMove("interrupt")
    T.falsy(h.holding, "the hold is taken back")
    T.truthy(h.text.__text ~= (INTERRUPTED or "Interrupted"), "not called interrupted")
    T.truthy(h.bar:GetStatusBarTexture().__vertex[1] ~= ns.CastBar.cfg.interrupted[1], "not red")
    stub.RunTimers()
    fadeOut()
    T.falsy(h:IsShown(), "it leaves as a finished cast")
end)

T.test("cast bars: a success for another cast leaves a real interrupt red", function()
    local h, ns = setup()
    stub.units.player = { cast = { name = "Frostbolt", spellID = 116, notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-9", 116)
    stub.units.player = {}
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-9", 116)
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-10", 2139)
    T.truthy(h.holding, "still held")
    T.eq(h.text.__text, INTERRUPTED or "Interrupted")
    T.eq(h.bar:GetStatusBarTexture().__vertex[1], ns.CastBar.cfg.interrupted[1], "red")
end)

-- A channel's success comes right after it starts: an interrupt halfway is still real.
local function channelKicked(first)
    local h, ns = setup()
    stub.units.player = { channel = { name = "Mind Flay", spellID = 15407, notInterruptible = false, duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-C", 15407)
    if first == "success" then stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-C", 15407) end
    stub.units.player = {}
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-C", 15407)
    if first == "interrupt" then stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-C", 15407) end
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-C", 15407)
    return h, ns
end

T.test("cast bars: a channel interrupted after its success shows interrupted", function()
    local h, ns = channelKicked("success")
    T.truthy(h.holding, "held")
    T.eq(h.text.__text, INTERRUPTED or "Interrupted")
    T.eq(h.bar:GetStatusBarTexture().__vertex[1], ns.CastBar.cfg.interrupted[1], "red")
end)

T.test("cast bars: a success after a channel's interrupt doesn't take it back", function()
    local h, ns = channelKicked("interrupt")
    T.truthy(h.holding, "still held")
    T.eq(h.text.__text, INTERRUPTED or "Interrupted")
    T.eq(h.bar:GetStatusBarTexture().__vertex[1], ns.CastBar.cfg.interrupted[1], "red")
end)

T.test("cast bars: an earlier interrupt's timer doesn't cut a newer hold short", function()
    local h = setup()
    local holds, real = {}, C_Timer.After
    C_Timer.After = function(_, fn) holds[#holds + 1] = fn end
    local ok, err = pcall(function()
        for _ = 1, 2 do   -- kicked, a new cast at once, kicked again
            stub.units.player = { cast = { name = "Frostbolt", notInterruptible = false, duration = stub.Duration(1) } }
            stub.FireEvent("UNIT_SPELLCAST_START", "player")
            stub.units.player = {}
            stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
            stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
        end
    end)
    C_Timer.After = real
    if not ok then error(err, 0) end
    T.eq(#holds, 2)
    holds[1]()   -- the first hold's time is up
    T.truthy(h:IsShown(), "the second kick still holds")
    holds[2]()
    fadeOut()   -- an ended cast fades out FAST first
    T.falsy(h:IsShown(), "its own time up: gone")
end)

T.test("cast bars: channel color, no name, and left / total timer", function()
    local h, ns = setup()
    local cfg = {}
    for k, v in pairs(ns.DEFAULTS.casts) do cfg[k] = v end
    cfg.channel, cfg.fill = { 0, 0, 1 }, "plain"
    ns.CastBar.Configure(cfg)
    local spell, time = { show = false }, { format = "total" }
    local bar = {}
    for k, v in pairs(ns.DEFAULTS.playerCastbar) do bar[k] = v end
    bar.spell, bar.time = spell, time
    ns.CastBar.Layout(h, bar)
    local d = stub.Duration(1.2)
    d.GetTotalDuration = function() return 2.5 end
    stub.units.player = { channel = { name = "Mind Flay", duration = d } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
    T.eq(h.text.__text, "", "no spell name")
    T.eq(h.bar:GetStatusBarTexture().__vertex[3], 1, "the channel color")
    stub.RunOnUpdate(h, 0.1)
    T.eq(timeText(h), "1.2 / 2.5")
    time.show = false
    stub.RunOnUpdate(h, 0.1)
    T.eq(h.time.__text, "")
    ns.CastBar.Configure(ns.DEFAULTS.casts)
end)

T.test("cast bars: in the caster's class color when set", function()
    local h, ns = setup()
    local cfg = {}
    for k, v in pairs(ns.DEFAULTS.casts) do cfg[k] = v end
    cfg.classColor, cfg.fill = true, "plain"
    ns.CastBar.Configure(cfg)
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE",
                          cast = { name = "Frostbolt", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local r, g, b = DaylightUI.Style.ClassColor("MAGE")
    local v = h.bar:GetStatusBarTexture().__vertexFromBoolean
    local col = v and v[3] or nil
    if col then
        T.near(col.r, r, 1e-6, "the mage's color")
    else
        T.near(h.bar:GetStatusBarTexture().__vertex[1], r, 1e-6, "the mage's color")
    end
    local back = DaylightUI.Style.BarBack(h.bar).__vertex
    T.near(back[1], r * DaylightUI.Style.BAR_BACK_DIM, 1e-6, "the empty part in the same color, dimmed")
    ns.CastBar.Configure(ns.DEFAULTS.casts)
end)

T.test("cast bars: a caster whose class the game hides (battlegrounds) still shows its class color", function()
    local h, ns = setup()
    local cfg = {}
    for k, v in pairs(ns.DEFAULTS.casts) do cfg[k] = v end
    cfg.classColor, cfg.fill = true, "pair"
    ns.CastBar.Configure(cfg)
    stub.units.player = { name = "Rival", isPlayer = true, class = "MAGE", classHidden = true,
                          cast = { name = "Frostbolt", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local mage = h.classLayers and h.classLayers.MAGE
    T.truthy(mage and mage:IsShown(), "the class layers")
    T.eq(mage.__cell.__value, 8)
    T.eq(mage.__gradient[2], (DaylightUI.Gradients.Colors("MAGE")), "the mage pair")
    -- can't be interrupted: the locked color, with no layers over it
    stub.units.player.cast.notInterruptible = true
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.falsy(mage:IsShown())
    -- class color off: none
    stub.units.player.cast.notInterruptible = false
    ns.CastBar.Configure(ns.DEFAULTS.casts)
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.falsy(mage:IsShown())
end)

T.test("the target's cast bar can be its own bar, sized and moved on its own", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    T.falsy(ns.targetCastbarFree.enabled, "inside the frame by default")
    T.truthy(DUI.Movers.Get("unitframes.targetCastbar").suspended)
    DUI:Set("UnitFrames", "targetCastbar.at", "free")
    DUI:Set("UnitFrames", "targetCastbar.width", 300)
    DUI:Set("UnitFrames", "targetCastbar.height", 30)
    stub.RunTimers()
    local h = ns.targetCastbarFree
    T.truthy(h.enabled)
    T.falsy(ns.targetCastbar.enabled, "the one inside the frame steps aside")
    T.near(h:GetWidth(), 300, 1); T.near(h:GetHeight(), 30, 1)
    T.falsy(DUI.Movers.Get("unitframes.targetCastbar").suspended, "its own mover")
    stub.units.target = { name = "Mob", cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    T.truthy(h:IsShown(), "it shows the target's cast")
    T.falsy(ns.targetCastbar:IsShown())
end)

T.test("the target's cast bar has its own colors", function()
    local DUI, ns = stub.Load({ module = true })
    DUI:Set("UnitFrames", "targetCasts.cast", { 0, 0, 1 })
    DUI:Set("UnitFrames", "casts.cast", { 1, 0, 0 })
    DUI:Set("UnitFrames", "casts.fill", "plain")
    stub.RunTimers()
    stub.units.target = { name = "Mob", cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(1) } }
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE",
                          cast = { name = "Frostbolt", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local function fill(h)
        local tex = h.bar:GetStatusBarTexture()
        local v = tex.__vertexFromBoolean
        if v then return v[3].r, v[3].b end
        return tex.__vertex[1], tex.__vertex[3]
    end
    local tr, tb = fill(ns.targetCastbar)
    T.eq(tb, 1, "the target's: blue"); T.eq(tr, 0)
    local pr, pb = fill(ns.playerCastbar)
    T.eq(pr, 1, "yours: red"); T.eq(pb, 0)
end)

T.test("the focus has a cast bar: in its frame, or its own", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    stub.units.focus = { name = "Mob", cast = { name = "Heal", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "focus")
    T.truthy(ns.focusCastbar:IsShown(), "inside the focus frame")
    DUI:Set("UnitFrames", "focusCastbar.at", "free")
    stub.RunTimers()
    stub.FireEvent("UNIT_SPELLCAST_START", "focus")
    T.truthy(ns.focusCastbarFree:IsShown(), "its own bar")
    T.falsy(DUI.Movers.Get("unitframes.focusCastbar").suspended)
end)

T.test("the player cast bar attached can have a straight end", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    DUI:Set("UnitFrames", "playerCastbar.slant", false)
    stub.RunTimers()
    T.isnil(DaylightUI.Style.GetSlant(ns.playerCastbar) and DaylightUI.Style.GetSlant(ns.playerCastbar).side, "straight")
end)

T.test("a cast bar of its own can angle its left end, its right end, or both", function()
    local DUI, ns = stub.Load({ module = true })
    local Style = DaylightUI.Style
    DUI:Set("UnitFrames", "targetCastbar.at", "below")
    DUI:Set("UnitFrames", "targetCastbar.fitFrame", false)   -- at the frame's width it takes the frame's ends
    DUI:Set("UnitFrames", "targetCastbar.slantLeft", true)
    DUI:Set("UnitFrames", "targetCastbar.showIcon", true)
    stub.RunTimers()
    local h = ns.targetCastbarFree
    local sl = Style.GetSlant(h)
    T.eq(sl.side, "left", "the left end alone, like the target frame")
    local _, _, _, x = h.icon:GetPoint(1)
    T.truthy(x >= sl.cut, "the icon starts past the angle")
    DUI:Set("UnitFrames", "targetCastbar.slant", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(h).side, "both")
    DUI:Set("UnitFrames", "focusCastbar.at", "free")
    DUI:Set("UnitFrames", "focusCastbar.slantLeft", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(ns.focusCastbarFree).side, "left", "the focus's too")
    DUI:Set("UnitFrames", "playerCastbar.at", "free")
    DUI:Set("UnitFrames", "playerCastbar.slantLeft", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(ns.playerCastbar).side, "both", "yours, with its right end on by default")
end)

-- A player's report: with the icon on, the cast's first stretch filled hidden
-- behind the icon, so a cast looked like it hadn't started.
T.test("with the spell icon on, the fill starts past the icon, never under it", function()
    local DUI, ns = stub.Load({ module = true })
    DUI:Set("UnitFrames", "playerCastbar.at", "free")
    DUI:Set("UnitFrames", "playerCastbar.showIcon", true)
    DUI:Set("UnitFrames", "targetCastbar.at", "below")
    DUI:Set("UnitFrames", "targetCastbar.slantLeft", true)
    stub.RunTimers()
    for _, h in ipairs({ ns.playerCastbar, ns.targetCastbarFree }) do
        T.truthy(h.icon:IsShown(), "the icon shows")
        local _, _, _, ix = h.icon:GetPoint(1)
        local _, _, _, bx = h.bar:GetPoint(1)
        T.truthy(bx >= ix + h.icon:GetWidth() - 0.01, "the fill starts at the icon's right edge")
    end
    DUI:Set("UnitFrames", "playerCastbar.showIcon", false)
    stub.RunTimers()
    local _, _, _, bx, by = ns.playerCastbar.bar:GetPoint(1)
    T.near(bx, -by, 0.01, "no icon: the fill runs the whole bar, inside the border")
end)

-- Seen in game: a centered spell name on the target's bar sat well right of
-- the middle, since the icon's width was counted twice on the left.
T.test("with the spell icon on, a centered spell name sits in the middle of the whole bar", function()
    local DUI, ns = stub.Load({ module = true })
    DUI:Set("UnitFrames", "targetCastbar.at", "below")
    DUI:Set("UnitFrames", "targetCastbar.spell.pos", "center")
    DUI:Set("UnitFrames", "targetCastbar.time.pos", "center")
    stub.RunTimers()
    local h = ns.targetCastbarFree
    T.truthy(h.icon:IsShown(), "the icon shows")
    local _, _, _, bx = h.bar:GetPoint(1)
    local _, _, _, bx2 = h.bar:GetPoint(2)
    local _, _, _, lx = h.text:GetPoint(1)
    local _, _, _, rx = h.text:GetPoint(2)
    T.near(bx + lx, -(bx2 + rx), 0.01, "as much room on each side, measured from the bar's own ends")
    local _, _, _, tx = h.time:GetPoint(1)
    T.near(tx, (-bx2 - bx) / 2, 0.01, "the time too, at the whole bar's middle")
    -- On the left, the name starts just past the icon, not an icon's width past it.
    DUI:Set("UnitFrames", "targetCastbar.spell.pos", "left")
    stub.RunTimers()
    local _, _, _, lx2 = h.text:GetPoint(1)
    T.near(lx2, ns.CastBar.PAD, 0.01)
end)

T.test("a cast bar of its own can flip each angled end on its own", function()
    local DUI, ns = stub.Load({ module = true })
    local Style = DaylightUI.Style
    DUI:Set("UnitFrames", "playerCastbar.at", "free")
    DUI:Set("UnitFrames", "playerCastbar.slantLeft", true)
    stub.RunTimers()
    local h = ns.playerCastbar
    T.isnil(Style.GetSlant(h).under, "leaning out by default")
    DUI:Set("UnitFrames", "playerCastbar.slantUnder", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(h).under, "right", "the right end alone: a slanted box")
    DUI:Set("UnitFrames", "playerCastbar.slantUnder", false)
    DUI:Set("UnitFrames", "playerCastbar.slantUnderLeft", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(h).under, "left", "the left end alone")
    DUI:Set("UnitFrames", "playerCastbar.slantUnder", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(h).under, "both", "both ends lean under")
    DUI:Set("UnitFrames", "playerCastbar.slantLeft", false)
    stub.RunTimers()
    T.eq(Style.GetSlant(h).under, "right", "a flip on an end that isn't angled does nothing")
    DUI:Set("UnitFrames", "targetCastbar.at", "below")
    DUI:Set("UnitFrames", "targetCastbar.fitFrame", false)
    DUI:Set("UnitFrames", "targetCastbar.slantLeft", true)
    DUI:Set("UnitFrames", "targetCastbar.slantUnderLeft", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(ns.targetCastbarFree).under, "left", "the target's too")
    DUI:Set("UnitFrames", "playerCastbar.at", "below")
    stub.RunTimers()
    T.isnil(Style.GetSlant(h).under, "hung under the frame it follows the frame's angle")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a cast bar of its own can switch on its own angle; off, the shared one", function()
    local DUI, ns = stub.Load({ module = true })
    local Style = DaylightUI.Style
    DUI:Set("UnitFrames", "playerCastbar.at", "free")
    stub.RunTimers()
    local h = ns.playerCastbar
    local shared = Style.GetSlant(h).cut
    T.truthy(shared > 0, "angled by default")
    DUI:Set("UnitFrames", "playerCastbar.lean", 0.6)
    stub.RunTimers()
    T.eq(Style.GetSlant(h).cut, shared, "an angle without its switch is ignored")
    DUI:Set("UnitFrames", "playerCastbar.ownAngle", true)
    stub.RunTimers()
    T.truthy(Style.GetSlant(h).cut > shared, "steeper with its own angle")
    DUI:Set("UnitFrames", "playerCastbar.lean", 0.02)
    stub.RunTimers()
    T.truthy(Style.GetSlant(h).cut < shared, "near 0 it's nearly square, not the shared angle")
    DUI:Set("UnitFrames", "playerCastbar.ownAngle", false)
    stub.RunTimers()
    T.eq(Style.GetSlant(h).cut, shared, "switched off, the shared angle again")
    DUI:Set("UnitFrames", "targetCastbar.at", "free")
    DUI:Set("UnitFrames", "targetCastbar.slant", true)
    stub.RunTimers()
    local tShared = Style.GetSlant(ns.targetCastbarFree).cut
    DUI:Set("UnitFrames", "targetCastbar.ownAngle", true)
    DUI:Set("UnitFrames", "targetCastbar.lean", 0.6)
    stub.RunTimers()
    T.truthy(Style.GetSlant(ns.targetCastbarFree).cut > tShared, "the target's too")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a free power bar can set its own angle, and a cast bar hung under it follows", function()
    local DUI, ns = stub.Load({ module = true })
    local Style = DaylightUI.Style
    DUI:Set("UnitFrames", "player.powerAt", "free")
    DUI:Set("UnitFrames", "playerCastbar.from", "power")
    stub.RunTimers()
    local pb, h = ns.frames.player.freePower, ns.playerCastbar
    local shared, castShared = Style.GetSlant(pb).cut, Style.GetSlant(h).cut
    DUI:Set("UnitFrames", "player.powerOwnAngle", true)
    DUI:Set("UnitFrames", "player.powerLean", 0.6)
    stub.RunTimers()
    T.truthy(Style.GetSlant(pb).cut > shared, "the power bar's end is steeper")
    T.truthy(Style.GetSlant(h).cut > castShared, "the cast bar under it continues the steeper line")
    DUI:Set("UnitFrames", "player.powerOwnAngle", false)
    stub.RunTimers()
    T.eq(Style.GetSlant(pb).cut, shared, "switched off, the shared angle again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("the player's cast bar between the frames fills the gap, both ends flipped", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local pf, tf, h = ns.frames.player, ns.frames.target, ns.playerCastbar
    DUI:Set("UnitFrames", "playerCastbar.at", "middle")
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(ns.module.db.playerCastbar.at, "middle", "stays between the frames")
    T.truthy(h.middle)
    T.eq(DaylightUI.Style.GetSlant(h).under, "both", "wider at the bottom")
    local _, rel1 = h:GetPoint(1)
    local _, rel2 = h:GetPoint(2)
    T.eq(rel1, pf); T.eq(rel2, tf)
end)

T.test("upgrade step 22: a bar flipped with the old single switch flips both ends", function()
    local _, ns = stub.Load({ module = true })
    local uf = { playerCastbar = { slantUnder = true, slantUnderLeft = false },
                 focusCastbar = { slantUnder = false, slantUnderLeft = false },
                 player = { powerSlantUnder = true, powerSlantUnderLeft = false },
                 target = { powerSlantUnder = false, powerSlantUnderLeft = false } }
    ns.UPGRADE_STEPS[22](uf)
    T.eq(uf.playerCastbar.slantUnderLeft, true, "flipped before: both ends")
    T.eq(uf.focusCastbar.slantUnderLeft, false, "never flipped: untouched")
    T.eq(uf.player.powerSlantUnderLeft, true, "a power bar too")
    T.eq(uf.target.powerSlantUnderLeft, false)
    ns.UPGRADE_STEPS[22]({})
end)

T.test("upgrade step 21: a personal display angle set before the Own angle switch keeps it", function()
    local _, ns = stub.Load({ module = true })
    local own = { personal = { angle = 0.4, ownAngle = false, lean = 0.21 } }
    ns.UPGRADE_STEPS[21](own)
    T.eq(own.personal.ownAngle, true); T.eq(own.personal.lean, 0.4)
    T.eq(own.personal.angle, 0, "the older setting is spent")
    local shared = { personal = { angle = 0, ownAngle = false, lean = 0.21 } }
    ns.UPGRADE_STEPS[21](shared)
    T.eq(shared.personal.ownAngle, false, "0 meant the shared angle")
    T.eq(shared.personal.lean, 0.21, "its slider starts at the shared default")
    ns.UPGRADE_STEPS[21]({})
end)

T.test("upgrade step 20: a bar 1.9.1 moved off the spot between the frames goes back", function()
    local _, ns = stub.Load({ module = true })
    local moved = { playerCastbar = { at = "free", width = 120, slant = true, slantLeft = true, slantUnder = true } }
    ns.UPGRADE_STEPS[20](moved)
    T.eq(moved.playerCastbar.at, "middle")
    T.isnil(moved.playerCastbar.slantLeft); T.isnil(moved.playerCastbar.slantUnder)
    -- A free bar the player shaped another way stays free.
    local own = { playerCastbar = { at = "free", slantLeft = true } }
    ns.UPGRADE_STEPS[20](own)
    T.eq(own.playerCastbar.at, "free"); T.eq(own.playerCastbar.slantLeft, true)
    ns.UPGRADE_STEPS[20]({})
end)

T.test("cast bars: with the Gradients page's pairs, an interrupt gets its own pair", function()
    local h, ns = setup()
    ns.CastBar.cfg.fill = "pair"
    stub.units.player = { cast = { name = "Frostbolt", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    stub.units.player = {}
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    local lo = DaylightUI.Gradients.Colors("CAST_INTERRUPTED")
    T.near(h.bar:GetStatusBarTexture().__gradient[2].r, lo.r, 1e-6, "the interrupted pair")
    ns.CastBar.cfg.fill = "plain"
end)

T.test("upgrade step 8: a cast bar's attach switch becomes where it sits", function()
    local _, ns = stub.Load({ module = true })
    local uf = { playerCastbar = { attach = false }, targetCastbar = { attach = true }, focusCastbar = { attach = false } }
    ns.UPGRADE_STEPS[8](uf)
    T.eq(uf.playerCastbar.at, "free"); T.isnil(uf.playerCastbar.attach)
    T.isnil(uf.targetCastbar.at, "attached = the default spot"); T.isnil(uf.targetCastbar.attach)
    T.eq(uf.focusCastbar.at, "free")
    ns.UPGRADE_STEPS[8]({})
end)

T.test("the target's cast bar can sit above or below its frame, centered, with a nudge", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local h, target = ns.targetCastbarFree, ns.frames.target
    T.eq(DUI:Get("UnitFrames", "targetCastbar.at"), "power", "inside the frame by default")
    DUI:Set("UnitFrames", "targetCastbar.at", "above")
    stub.RunTimers()
    T.truthy(h.enabled); T.falsy(ns.targetCastbar.enabled, "the one inside steps aside")
    T.truthy(DUI.Movers.Get("unitframes.targetCastbar").suspended, "no mover: it follows the frame")
    local p, rel, rp, x, y = h:GetPoint(1)
    T.eq(p, "BOTTOM"); T.eq(rp, "TOP")
    T.truthy(rel == target or rel == target.tab, "over the frame (or its name tab)")
    T.eq(x, 0); T.truthy(y > 0)
    T.truthy(ns.auras.aboveLift >= h:GetHeight(), "the debuffs above move out past it")
    DUI:Set("UnitFrames", "targetCastbar.at", "below")
    stub.RunTimers()
    -- Centered under the frame's slanted bottom, not its box.
    local _, _, _, x0 = h:GetPoint(1)
    DUI:Set("UnitFrames", "targetCastbar.x", 10)
    DUI:Set("UnitFrames", "targetCastbar.y", 5)
    stub.RunTimers()
    local p2, rel2, rp2, x2, y2 = h:GetPoint(1)
    T.eq(p2, "TOP"); T.eq(rel2, target); T.eq(rp2, "BOTTOM")
    T.near(x2 - x0, 10, 0.6, "nudged sideways"); T.eq(y2, -ns.CastBar.AT_GAP + 5, "nudged")
    T.truthy(ns.auras.buffDrop >= h:GetHeight(), "the buffs below move out past it")
    stub.units.target = { name = "Mob", cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    T.truthy(h:IsShown(), "it shows the target's cast")
end)

T.test("the player's cast bar can sit above its frame; the swing timers then stand alone", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local h, f = ns.playerCastbar, ns.frames.player
    T.eq(DUI:Get("UnitFrames", "playerCastbar.at"), "below", "hung under the frame by default")
    DUI:Set("UnitFrames", "playerCastbar.at", "above")
    stub.RunTimers()
    local p, rel, rp = h:GetPoint(1)
    T.eq(p, "BOTTOM"); T.eq(rp, "TOP")
    T.truthy(rel == f or rel == f.tab, "over the frame (or its name tab)")
    T.truthy(DUI.Movers.Get("unitframes.playerCastbar").suspended)
    T.falsy(h.cfgAttach, "not hanging under the frame")
    T.near(h:GetWidth(), DUI:Get("UnitFrames", "playerCastbar.width"), 1, "its own width")
end)

T.test("the cast bar 'Where' choice offers each bar its own spots", function()
    local DUI = stub.Load({ module = true })
    local items = {}
    -- Each bar's rows are on its frame's page, under the Cast bar tab.
    for _, id in ipairs({ "player", "target", "focus", "party" }) do
        for _, g in ipairs(DUI.Options.GetPage("UnitFrames." .. id).groups) do
            if g.tab == "Cast bar" then
                for _, item in ipairs(g.items) do if item.key then items[item.key] = item end end
            end
        end
    end
    local p, t = items["playerCastbar.at"], items["targetCastbar.at"]
    T.eq(p.type, "dropdown"); T.isnil(p.values.power, "the player's has no 'inside'")
    T.truthy(p.values.below and p.values.above and p.values.free)
    T.truthy(t.values.power and t.values.above and t.values.below and t.values.free)
    T.truthy(items["focusCastbar.at"].values.power)
    T.truthy(items["targetCastbar.x"] and items["targetCastbar.y"], "a nudge")
end)

-- The blade: an interrupted enemy cast is sliced (a line across, then the bar
-- splits in two and fades).
local function settleMotion()
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 120 do
        if not (d and d:GetScript("OnUpdate")) then return end
        stub.RunOnUpdate(d, 1 / 60)
    end
end

local function step(n)
    local d = DaylightUI.Motion.Driver()
    for _ = 1, n do stub.RunOnUpdate(d, 1 / 60) end
end

local ME = "Player-1-00000001"
local function kickWorld()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    stub.units.player = stub.units.player or { name = "Tester" }
    stub.units.player.guid = ME
    stub.units.target = { name = "Mob", guid = "Creature-0-1", reaction = 2,
                          cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    -- The fake game leaves a bar sized by anchors at 0 x 0, so give it the game's size.
    ns.targetCastbar:SetSize(200, 8)
    return DUI, ns, ns.targetCastbar
end

T.test("cast bars: your interrupt slices the bar in the accent, then it splits in two and goes", function()
    local DUI, ns, h = kickWorld()
    T.truthy(h:IsShown(), "the target casts")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-1", 133, ME, nil)
    local k = h.blade
    T.truthy(k and k:IsShown(), "the line runs across")
    T.eq(k:GetParent(), ns.frames.target, "on the frame, not the bar")
    local r, g, b = DUI.Style.Accent()
    T.rgb(k.line.__vertex, { r, g, b }, "your kick: the accent")
    T.falsy(k.halves[1]:IsShown(), "the bar holds while it cuts")
    step(12)
    T.truthy(k.halves[1]:IsShown() and k.halves[2]:IsShown(), "then it splits in two")
    T.eq(h:GetAlpha(), 0, "the halves stand in for the bar")
    stub.units.target.cast = nil
    stub.RunTimers()
    settleMotion()
    T.falsy(k:IsShown(), "then it's gone")
    T.eq(h:GetAlpha(), 1, "the bar's alpha back for the next cast")
    local masks = 0
    for _, half in ipairs(k.halves) do masks = masks + #(half.edge.__masks or {}) + #(half.fill.__masks or {}) end
    T.eq(masks, 0, "no masks")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cast bars: someone else's interrupt, or a secret one, cuts in warm white", function()
    local DUI, _, h = kickWorld()
    local W = DUI.Motion.BLADE_EDGE
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-1", 133, "Player-1-00000002", nil)
    T.truthy(h.blade:IsShown())
    T.rgb(h.blade.line.__vertex, W, "someone else's: warm white")
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    -- Under restrictions the client hands the payload over as secrets.
    stub.SetRestriction("Encounter", true)
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-1", 133, ME, nil)
    stub.SetRestriction("Encounter", false)
    T.truthy(h.blade:IsShown(), "it cuts either way")
    T.rgb(h.blade.line.__vertex, W, "a secret kicker: warm white")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cast bars: a new cast or a new target ends the blade at once; the player's bar has none", function()
    local _, ns, h = kickWorld()
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-1", 133, ME, nil)
    step(12)
    T.eq(h:GetAlpha(), 0)
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    T.falsy(h.blade:IsShown(), "a new cast")
    T.eq(h:GetAlpha(), 1, "and its bar is back")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-1", 133, ME, nil)
    T.truthy(h.blade:IsShown())
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.falsy(h.blade:IsShown(), "a new target")
    T.isnil(ns.playerCastbar.blade, "never on your own bar")
    T.truthy(ns.focusCastbar.blade and ns.targetCastbarFree.blade and ns.focusCastbarFree.blade, "every other bar")
end)

T.test("cast bars: every interrupt animation plays on the target's bar and gives it back", function()
    local DUI, ns, h = kickWorld()
    local k = h.blade
    for _, style in ipairs(DUI.Motion.KICKS) do
        ns.CastBar.cfg.kickStyle = style
        stub.units.target.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) }
        stub.FireEvent("UNIT_SPELLCAST_START", "target")
        stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-1", 133, ME, nil)
        T.eq(k.style, style, style .. " plays")
        step(20)
        T.eq(h:GetAlpha(), 0, style .. ": its pieces stand in for the bar")
        stub.units.target.cast = nil
        stub.RunTimers()
        settleMotion()
        T.falsy(k:IsShown(), style .. ": then gone")
        T.eq(h:GetAlpha(), 1, style .. ": the bar's alpha back")
    end
    ns.CastBar.cfg.kickStyle = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cast bars: 'Kicked by' names who interrupted beside the target's bar; a new target hides it", function()
    local DUI, ns, h = kickWorld()
    stub.units.party1 = { name = "Valeera", isPlayer = true, class = "ROGUE", guid = "Player-1-00000002" }
    local t = h.kickTag
    T.truthy(t and not t:IsShown(), "built with the bar, hidden")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-1", 133, "Player-1-00000002", nil)
    T.truthy(t:IsShown())
    T.eq(stub.Text(t.name), "Valeera")
    T.rgb(t.name.__textColor, { DUI.Style.ClassTextColor("ROGUE") }, "in the class color")
    local _, rel = t:GetPoint(1)
    T.eq(rel, h, "beside the bar")
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.falsy(t:IsShown(), "a new target hides it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game: a frame above the tag faded by a secret (range) makes its
-- GetAlpha secret, and a second kick while the tag still showed tweened from it.
T.test("cast bars: a second kick under a secret-faded parent eases the tag without reading its alpha", function()
    local DUI, ns, h = kickWorld()
    local t = h.kickTag
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-1", 133, ME, nil)
    T.truthy(t:IsShown())
    t:GetParent():SetAlphaFromBoolean(stub.Secret(true), 1, 0.5)
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-1", 133, ME, nil)
    settleMotion()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(t:IsShown(), "the tag still shows")
    T.eq(stub.Plain(t.__alpha), 1, "eased in all the way")
end)

T.test("cast bars: with motion off there's no blade, the bar's red hold says it", function()
    local DUI, _, h = kickWorld()
    DUI:Set("general", "motion", false)
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-1", 133, ME, nil)
    T.falsy(h.blade:IsShown())
    T.truthy(h:IsShown(), "the interrupted bar holds")
    T.eq(h:GetAlpha(), 1)
end)

T.test("upgrade step 11: the three fill switches become one Fill style", function()
    local _, ns = stub.Load({ module = true })
    local uf = { casts = { pairGradient = false, gradient = true, fill = "pair" },
                 swing = { pairGradient = false, gradient = false, fill = "pair" } }
    ns.UPGRADE_STEPS[11](uf)
    T.eq(uf.casts.fill, "daylight"); T.isnil(uf.casts.gradient); T.isnil(uf.casts.pairGradient)
    T.eq(uf.swing.fill, "plain")
    uf = { casts = { gradient = true, fill = "pair" } }
    ns.UPGRADE_STEPS[11](uf)
    T.eq(uf.casts.fill, "pair", "the pair won over the Daylight gradient")
    ns.UPGRADE_STEPS[11]({})
end)

T.test("upgrade step 12: your health's Daylight switch becomes the player page's Health bar color", function()
    local _, ns = stub.Load({ module = true })
    local uf = { colors = { playerDaylight = true } }
    ns.UPGRADE_STEPS[12](uf)
    T.eq(uf.player.colorHealth, "daylight"); T.isnil(uf.colors.playerDaylight)
    uf = { colors = { playerDaylight = false }, player = { colorHealth = "class" } }
    ns.UPGRADE_STEPS[12](uf)
    T.eq(uf.player.colorHealth, "class")
end)

T.test("upgrade step 13: name length and cast text size each move to their frame or bar", function()
    local _, ns = stub.Load({ module = true })
    local uf = { colors = { nameLimit = true, nameLimitLen = 8 }, target = { nameLimitLen = 5 }, player = { nameLimitLen = 0 },
                 text = { cast = 14 }, playerCastbar = { textSize = 0 }, targetCastbar = { textSize = 16 }, swing = { textSize = 12 } }
    ns.UPGRADE_STEPS[13](uf)
    T.eq(uf.player.nameLimitLen, 8); T.eq(uf.target.nameLimitLen, 5, "its own limit stays"); T.eq(uf.raid.nameLimitLen, 8)
    T.isnil(uf.raid20, "a raid size with no setup of its own follows Raid 10's")
    T.isnil(uf.colors.nameLimit); T.isnil(uf.colors.nameLimitLen)
    T.eq(uf.playerCastbar.textSize, 14); T.eq(uf.targetCastbar.textSize, 16, "its own size stays")
    T.eq(uf.focusCastbar.textSize, 14); T.eq(uf.swing.textSize, 14); T.isnil(uf.text.cast)
    uf = { colors = { nameLimit = false, nameLimitLen = 8 }, playerCastbar = { textSize = 0 } }
    ns.UPGRADE_STEPS[13](uf)
    T.isnil(uf.player, "no limit before, none now")
    T.eq(uf.playerCastbar.textSize, 12, "the old 0 was 12")
end)

T.test("upgrade step 17: the shared spell name and timer, and each bar's text size and color, move to each bar's two texts", function()
    local _, ns = stub.Load({ module = true })
    local uf = { casts = { showName = false, timer = "total" }, playerCastbar = { textSize = 14 },
                 targetCastbar = { textColor = { 1, 0.5, 0 } } }
    ns.UPGRADE_STEPS[17](uf)
    T.eq(uf.playerCastbar.spell.size, 14); T.eq(uf.playerCastbar.time.size, 14); T.isnil(uf.playerCastbar.textSize)
    T.rgb(uf.targetCastbar.spell.color, { 1, 0.5, 0 }); T.rgb(uf.targetCastbar.time.color, { 1, 0.5, 0 })
    T.isnil(uf.targetCastbar.textColor)
    for _, key in ipairs({ "playerCastbar", "targetCastbar", "focusCastbar", "partyCastbar" }) do
        T.eq(uf[key].spell.show, false, key); T.eq(uf[key].time.format, "total", key)
    end
    T.isnil(uf.casts.showName); T.isnil(uf.casts.timer)
    uf = { casts = { timer = "none" } }
    ns.UPGRADE_STEPS[17](uf)
    T.eq(uf.focusCastbar.time.show, false)
    T.isnil(uf.focusCastbar.spell, "nothing else saved")
    uf = {}
    ns.UPGRADE_STEPS[17](uf)
    T.isnil(uf.playerCastbar, "an untouched profile gets nothing")
end)

T.test("each cast bar places, sizes and colors its spell name and time on its own", function()
    local _, ns = stub.Load({ module = true, login = false })
    local h = ns.CastBar.Create("player")
    local cfg = {}
    for k, v in pairs(ns.DEFAULTS.playerCastbar) do cfg[k] = v end
    cfg.at = "free"
    cfg.spell = { show = true, size = 15, pos = "center", x = 0, y = -2, color = { 1, 0.5, 0 } }
    cfg.time = { show = true, format = "left", size = 9, pos = "left", x = 0, y = 3, color = { 0, 1, 0 } }
    ns.CastBar.Layout(h, cfg)
    local _, _, _, x0 = h.text:GetPoint(1)
    cfg.spell.x = 4
    ns.CastBar.Layout(h, cfg)
    T.eq(h.text.__font[2], 15); T.eq(h.time.__font[2], 9)
    T.eq(h.text:GetJustifyH(), "CENTER", "centered across the bar")
    local _, _, _, x, y = h.text:GetPoint(1)
    T.eq(x, x0 + 4); T.eq(y, -2)
    local tp, _, _, _, ty = h.time:GetPoint(1)
    T.eq(tp, "LEFT"); T.eq(ty, 3)
    T.eq(h.text.__textColor[2], 0.5); T.eq(h.time.__textColor[2], 1)
    cfg.spell.show, cfg.time.format = false, "total"
    ns.CastBar.Layout(h, cfg)
    ns.CastBar.ShowSample(h, { text = "Fireball", value = 0.5 })
    T.eq(h.text.__text, "", "its own name switch")
    T.eq(timeText(h), "1.2 / 2.5", "its own timer pick")
    cfg.time.show = false
    ns.CastBar.Layout(h, cfg)
    ns.CastBar.ShowSample(h, { text = "Fireball", value = 0.5 })
    T.eq(h.time.__text, "")
end)

T.test("above or below its frame the target's cast bar is as wide as the frame, unless switched off", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local h, target = ns.targetCastbarFree, ns.frames.target
    DUI:Set("UnitFrames", "targetCastbar.at", "below")
    stub.RunTimers()
    -- The frame's width, less how far its slanted ends have come in by the bar's top.
    local function want()
        local fH = target:GetHeight()
        local k = (target.endCut or target.cut or 0) / fH
        local depth = fH + (ns.CastBar.AT_GAP + (target.foot or 0)) * h:GetEffectiveScale() / target:GetEffectiveScale()
        local n = 0
        for _, side in ipairs({ "left", "right" }) do
            if ns.UF.HasEnd(target.ends, side) and not ns.UF.FlipAt(target, side) then n = n + 1 end
        end
        return (target:GetWidth() - n * k * depth) * target:GetEffectiveScale()
    end
    T.near(h:GetWidth() * h:GetEffectiveScale(), want(), 1, "the frame's width")
    DUI:Set("UnitFrames", "target.width", 220)
    stub.RunTimers()
    T.near(h:GetWidth() * h:GetEffectiveScale(), want(), 1, "follows a wider frame")
    DUI:Set("UnitFrames", "targetCastbar.fitFrame", false)
    DUI:Set("UnitFrames", "targetCastbar.width", 300)
    stub.RunTimers()
    T.near(h:GetWidth(), 300, 1, "its own width when switched off")
    DUI:Set("UnitFrames", "targetCastbar.fitFrame", true)
    -- A player who had set a width of their own keeps it.
    local uf = { targetCastbar = { width = 260 }, focusCastbar = {} }
    ns.UPGRADE_STEPS[14](uf)
    T.eq(uf.targetCastbar.fitFrame, false); T.eq(uf.focusCastbar.fitFrame, nil)
end)

-- A player's report: below the target frame, at its width, the bar stayed
-- square while the frame's ends leaned.
T.test("above or below its frame at the frame's width, the target's cast bar leans like the frame", function()
    local DUI, ns = stub.Load({ module = true })
    local Style = DaylightUI.Style
    DUI:Set("UnitFrames", "target.portrait", "none")
    DUI:Set("UnitFrames", "target.slantOuter", true)
    DUI:Set("UnitFrames", "target.slantUnderOuter", true)
    DUI:Set("UnitFrames", "targetCastbar.at", "below")
    stub.RunTimers()
    local h, target = ns.targetCastbarFree, ns.frames.target
    local sl = Style.GetSlant(h)
    T.eq(target.ends, "both", "the frame leans at both ends")
    T.eq(sl.side, target.ends, "the bar's ends are the frame's")
    T.eq(sl.under, target.under, "flipped the same way")
    local fs = Style.GetSlant(target)
    T.near(sl.cut / h:GetHeight(), (target.endCut or target.cut) / target:GetHeight(), 0.02, "at the frame's slope")
    -- Its own width keeps its own ends.
    DUI:Set("UnitFrames", "targetCastbar.fitFrame", false)
    stub.RunTimers()
    T.isnil(Style.GetSlant(h).side, "straight, its own ends' default")
    T.truthy(fs, "the frame has a slant")
    -- The focus's the same way.
    DUI:Set("UnitFrames", "focus.portrait", "none")
    DUI:Set("UnitFrames", "focus.slantOuter", true)
    DUI:Set("UnitFrames", "focusCastbar.at", "above")
    stub.RunTimers()
    T.eq(Style.GetSlant(ns.focusCastbarFree).side, ns.frames.focus.ends, "the focus's bar leans like its frame")
end)

-- A batch of crafts (50 bandages) gets one bar for the whole batch, counting, and
-- never sliding away between two crafts. GetRemainingRecasts is the crafts after the
-- one under way (the game's own ProfessionsCrafting uses total = it + 1).
T.test("a batch of crafts is one bar over the whole batch, with its count", function()
    local h = setup()
    local left = 2
    local keptTS = rawget(_G, "C_TradeSkillUI")
    _G.C_TradeSkillUI = { GetRemainingRecasts = function() return left end }
    local function craft(n)
        local now = GetTime()
        stub.units.player = { cast = { name = "Linen Bandage", tradeSkill = true, notInterruptible = true,
            from = now * 1000, to = (now + 3) * 1000, spellID = 3275, duration = stub.Duration(3) } }
        stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-" .. n, 3275)
    end
    local function finish(n)
        stub.Advance(3)
        left = math.max(0, left - 1)
        stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. n, 3275)
        stub.units.player = {}
        stub.FireEvent("UNIT_SPELLCAST_STOP", "player", "Cast-" .. n, 3275)
    end
    craft(1)
    T.truthy(h:IsShown())
    T.near(h.bar.__timer[1]:GetTotalDuration(), 9, 0.01, "three crafts' time")
    T.eq(h.text.__text, "Linen Bandage 1/3")
    finish(1)
    T.truthy(h:IsShown(), "stays up between two crafts")
    stub.Advance(0.3)
    craft(2)
    T.eq(h.text.__text, "Linen Bandage 2/3")
    T.near(h.bar.__timer[1]:GetRemainingDuration(), 6.3, 0.01, "this one, then the last at the pace so far (gap included)")
    finish(2)
    craft(3)
    T.eq(h.text.__text, "Linen Bandage 3/3")
    finish(3)
    fadeOut()   -- an ended cast fades out FAST first
    T.falsy(h:IsShown(), "the last one done: it goes")
    -- One craft alone gets its own cast, as before.
    left = 0
    craft(4)
    T.eq(h.text.__text, "Linen Bandage")
    T.near(h.bar.__timer[1].GetRemainingDuration(), 3, 0.01)
    _G.C_TradeSkillUI = keptTS
end)

T.test("a batch of crafts ends at once when one is interrupted or none comes", function()
    local h = setup()
    local keptTS = rawget(_G, "C_TradeSkillUI")
    _G.C_TradeSkillUI = { GetRemainingRecasts = function() return 4 end }
    local now = GetTime()
    stub.units.player = { cast = { name = "Linen Bandage", tradeSkill = true, from = now * 1000,
        to = (now + 3) * 1000, spellID = 3275, duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-1", 3275)
    stub.units.player = {}
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player", "Cast-1", 3275)
    T.truthy(h.batch, "waiting for the next one")
    stub.RunTimers()
    T.eq(h.batch, nil, "none came")
    fadeOut()   -- an ended cast fades out FAST first
    T.falsy(h:IsShown())
    stub.units.player = { cast = { name = "Linen Bandage", tradeSkill = true, from = now * 1000,
        to = (now + 3) * 1000, spellID = 3275, duration = stub.Duration(3) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-2", 3275)
    T.truthy(h.batch)
    stub.units.player = {}
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-2", 3275)
    T.eq(h.batch, nil, "moved: the rest won't come")
    _G.C_TradeSkillUI = keptTS
end)

-- The client's own duration object (C_DurationUtil), handed over secret in a boss
-- fight. Its getters answer with secrets the time text can still show (the fake's
-- object used to do math on its secret fields).
T.test("a target's cast in a boss fight: the client's secret duration still writes the time", function()
    local _, ns = stub.Load({ module = true, login = false })
    local target = CreateFrame("Frame", nil, UIParent)
    local h = ns.CastBar.Create("target", target, CreateFrame("StatusBar", nil, target))
    ns.CastBar.Layout(h, ns.DEFAULTS.targetCastbar, ns.DEFAULTS.target)
    local d = C_DurationUtil.CreateDuration()
    d:SetTimeFromStart(GetTime(), 2)
    stub.units.target = { name = "Mob", reaction = 2, cast = { name = "Shadow Bolt", texture = 1, notInterruptible = false, duration = d } }
    stub.SetRestriction("Encounter", true)
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    stub.RunOnUpdate(h, 0.1)
    stub.SetRestriction("Encounter", false)
    T.eq(stub.Text(h.time), "2.0", "the time shows")
    T.truthy(type(h.time.__text) == "table", "drawn from a secret")
end)

-- Inside the target frame the cast bar was a square strip past the frame's angled
-- end, and a cast you can't interrupt was flat.
T.test("the target's cast bar inside its frame is cut to the frame's angle, as its power bar", function()
    local _, ns = stub.Load({ module = true })
    local h, f = ns.targetCastbar, ns.frames.target
    local Style = DaylightUI.Style
    -- The frame's cut, as on the power bar's empty part (its fill also has its
    -- own moving edge).
    local n = #(Style.BarBack(f.power).__masks or {})
    T.truthy(n > 0, "the power bar is cut")
    T.eq(#(h.bar:GetStatusBarTexture().__masks or {}), n, "the fill")
    T.eq(#(Style.BarBack(h.bar).__masks or {}), n, "the empty part")
    T.eq(#(h.bg.__masks or {}), n, "the backing")
end)

-- A target's cast you can't interrupt in a fight (the flag is secret, so its
-- color is laid over the fill) ran square past the bar's angled end: the
-- overlay was clipped after the bar was laid out and never got the cut.
for _, at in ipairs({ "power", "above", "below", "slide", "free" }) do
T.test("the target's can't-interrupt color wears every mask its fill wears: " .. at, function()
    local DUI, ns = stub.Load({ module = true })
    DUI:Set("UnitFrames", "targetCastbar.at", at)
    DUI:Set("UnitFrames", "targetCastbar.slant", true)
    stub.RunTimers()
    local h = at == "power" and ns.targetCastbar or ns.targetCastbarFree
    stub.units.target = { name = "Mob", cast = { name = "Fear", notInterruptible = stub.Secret(true),
                                                 duration = stub.Duration(1.5) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    local fill, o = h.bar:GetStatusBarTexture(), h.lockTex
    T.truthy(o and o:IsShown(), "the overlay shows")
    local have = {}
    for _, m in ipairs(o.__masks or {}) do have[m] = true end
    local fm = fill.__masks or {}
    T.truthy(#fm > 0, "the fill is cut")
    for i, m in ipairs(fm) do T.truthy(have[m], "the fill's mask " .. i) end
    T.eq(#(o.__masks or {}), #fm, "no more, no fewer")
    -- The frame changes size: the overlay follows the fill's new shape.
    DUI:Set("UnitFrames", "target.width", 250)
    stub.RunTimers()
    have = {}
    for _, m in ipairs(o.__masks or {}) do have[m] = true end
    for i, m in ipairs(fill.__masks or {}) do T.truthy(have[m], "after a resize, the fill's mask " .. i) end
end)
end

T.test("a cast you can't interrupt runs its own gradient", function()
    local h, ns = setup()
    ns.CastBar.cfg.fill = "pair"
    local lo = DaylightUI.Gradients.Colors("CAST_LOCKED")
    stub.units.player = { cast = { name = "X", notInterruptible = true, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local g = h.bar:GetStatusBarTexture().__gradient
    T.truthy(g, "a gradient fill")
    T.near(g[2].r, lo.r, 1e-6)
    -- A secret flag: the overlay carries the same gradient.
    stub.units.player = { cast = { name = "X", notInterruptible = stub.Secret(true), duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local o = h.lockTex
    T.truthy(o.__gradient, "the overlay is a gradient")
    T.near(o.__gradient[2].r, lo.r, 1e-6)
    T.truthy(stub.Drawn(o, h.bar) > 0.99, "and shows")
    stub.units.player = { cast = { name = "X", notInterruptible = stub.Secret(false), duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.eq(stub.Drawn(o, h.bar), 0, "a cast you can stop isn't gray")
end)

T.test("a secret can't-interrupt cast doesn't keep the Daylight gradient's colors", function()
    local h, ns = setup()
    local Style = DaylightUI.Style
    ns.CastBar.cfg.fill = "daylight"
    stub.units.player = { cast = { name = "X", notInterruptible = stub.Secret(true), duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local o = h.lockTex
    T.eq(h.bar:GetStatusBarTexture().__texture, Style.GRADIENT_FILE, "a cast you can stop keeps the gradient")
    T.eq(o.__texture, Style.BAR.fill, "the color over it isn't painted on the gradient's picture")
    T.eq(o.__vertex[1], ns.CastBar.cfg.locked[1])
    -- A bar texture of the player's own lies over the bar, so it isn't laid on twice.
    local grainOf = Style.BarGrainOf
    Style.BarGrainOf = function() return "picked", true end
    ns.CastBar.ApplyColor(h)
    Style.BarGrainOf = grainOf
    T.eq(o.__texture, "Interface\\Buttons\\WHITE8X8")
end)

-- The cast bar and swing timer in the look of a power bar moved on their own, and
-- slid out of it.
T.test("the player's cast bar and swing timer take their own border, and can slide out of the power bar standing on its own", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local Style = DUI.Style
    local h = ns.playerCastbar
    local s = Style.GetShell(h)
    T.isnil(s.opts.borderPx, "General's by default")
    DUI:Set("UnitFrames", "playerCastbar.shell.own", true)
    DUI:Set("UnitFrames", "playerCastbar.shell.borderPx", 3)
    DUI:Set("UnitFrames", "playerCastbar.shell.cornerPx", 2)
    stub.RunTimers()
    T.eq(s.opts.borderPx, 3, "its own border")
    T.eq(s.opts.cornerPx, 2, "its own corners")
    DUI:Set("UnitFrames", "swing.shell.own", true)
    DUI:Set("UnitFrames", "swing.shell.borderPx", 2)
    stub.RunTimers()
    for _, row in ipairs(ns.swing.rows) do
        T.eq(Style.GetShell(row).opts.borderPx, 2, "every swing bar's own border")
    end
    -- The target's, focus's and party's bars of their own take one too.
    DUI:Set("UnitFrames", "targetCastbar.at", "below")
    DUI:Set("UnitFrames", "targetCastbar.shell.own", true)
    DUI:Set("UnitFrames", "targetCastbar.shell.borderPx", 1)
    DUI:Set("UnitFrames", "focusCastbar.at", "free")
    DUI:Set("UnitFrames", "focusCastbar.shell.own", true)
    DUI:Set("UnitFrames", "focusCastbar.shell.borderPx", 4)
    stub.RunTimers()
    T.eq(Style.GetShell(ns.targetCastbarFree).opts.borderPx, 1, "the target's own border")
    T.eq(Style.GetShell(ns.focusCastbarFree).opts.borderPx, 4, "the focus's own border")
    T.eq(ns.DEFAULTS.partyCastbar.shell.own, false, "the party's bars have one too, off by default")
    -- Hung under the frame by default, or under the power bar on its own.
    T.eq(h.under, ns.frames.player)
    DUI:Set("UnitFrames", "player.powerAt", "free")
    DUI:Set("UnitFrames", "playerCastbar.from", "power")
    stub.RunTimers()
    local pb = ns.frames.player.freePower
    T.truthy(pb:IsShown(), "the power bar on its own")
    T.eq(h.under, pb, "slides out from under the power bar")
    T.eq(ns.swing.castbar.under, pb, "the swing timer hangs from it too")
    local clipPoint = { h.clip:GetPoint(1) }
    T.eq(clipPoint[2], pb, "its clip starts at the power bar's bottom")
    DUI:Set("UnitFrames", "player.powerSlantBoth", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(pb).side, "both", "the power bar angled at both ends")
    T.eq(Style.GetSlant(h).side, "both", "the cast bar under it follows both")
    for _, row in ipairs(ns.swing.rows) do
        if row:IsShown() then T.eq(Style.GetSlant(row).side, "both", "and the swing bars") end
    end
    DUI:Set("UnitFrames", "player.powerSlantBoth", false)
    stub.RunTimers()
    T.eq(Style.GetSlant(pb).side, "right")
    -- Flipped, the cast bar still hangs from it and leans back in from its
    -- bottom corner: a chevron.
    DUI:Set("UnitFrames", "player.powerSlantUnder", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(pb).under, "right", "the power bar's end leans under")
    T.eq(h.under, pb, "the cast bar still slides out from the power bar")
    local hs = Style.GetSlant(h)
    T.eq(hs.side, "right"); T.isnil(hs.under, "it leans the usual way")
    T.eq(hs.ref.drop.right, pb:GetHeight(), "its line starts at the power bar's bottom corner")
    DUI:Set("UnitFrames", "player.powerSlantBoth", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(pb).under, "right", "its other end keeps its own lean")
    DUI:Set("UnitFrames", "player.powerSlantUnderLeft", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(pb).under, "both", "both ends lean under")
    DUI:Set("UnitFrames", "player.powerSlantUnder", false)
    stub.RunTimers()
    T.eq(Style.GetSlant(pb).under, "left", "the left end alone")
    T.eq(h.under, pb, "either end flipped, it stays under the power bar")
    hs = Style.GetSlant(h)
    T.eq(hs.ref.drop.left, pb:GetHeight()); T.isnil(hs.ref.drop.right)
    DUI:Set("UnitFrames", "player.powerSlantUnder", true)
    -- The spell cost shade leans the same way as the fill it sits on.
    local cost, fill = pb.set.cost, pb.set.power
    local function sameAngle(why)
        local s1, c1, u1 = Style.GetFillAngle(fill)
        local s2, c2, u2 = Style.GetFillAngle(cost)
        T.eq(s2, s1, why .. ": side"); T.eq(c2, c1, why .. ": cut"); T.eq(u2, u1, why .. ": leans under")
    end
    T.eq(select(3, Style.GetFillAngle(fill)), true, "the fill leans under")
    sameAngle("leaning under")
    DUI:Set("UnitFrames", "player.reverseFill", true)
    stub.RunTimers()
    T.truthy(Style.GetFillAngle(fill), "reversed, the fill takes the other end's angle")
    sameAngle("reversed")
    DUI:Set("UnitFrames", "player.reverseFill", false)
    DUI:Set("UnitFrames", "player.powerSlantUnder", false)
    DUI:Set("UnitFrames", "player.powerSlantBoth", false)
    stub.RunTimers()
    T.isnil(Style.GetSlant(pb).under)
    T.eq(h.under, pb, "unflipped: from the power bar as before")
    T.isnil(Style.GetSlant(h).ref.drop.right, "its line from the power bar's top again")
    DUI:Set("UnitFrames", "player.powerAt", "inside")
    stub.RunTimers()
    T.eq(h.under, ns.frames.player, "the power bar back inside: under the frame again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Your interrupt (Pummel) on cooldown until cd.d ends, or ready.
local function markWorld(cd, game)
    local DUI, ns = stub.Load({ module = true, game = game })
    stub.RunTimers()
    stub.units.player = stub.units.player or { name = "Tester" }
    stub.units.player.class = "WARRIOR"
    stub.knownSpells = { [6552] = true }
    _G.GetShapeshiftForm = function() return 3 end
    local saved = { C_Spell.GetSpellCooldown, C_Spell.GetSpellCooldownDuration }
    C_Spell.GetSpellCooldown = function()
        return { isActive = cd.on == true, isOnGCD = cd.gcd, isEnabled = true, startTime = 0, duration = 0 }
    end
    C_Spell.GetSpellCooldownDuration = function() return cd.d end
    stub.FireEvent("SPELLS_CHANGED")
    local function restore()
        C_Spell.GetSpellCooldown, C_Spell.GetSpellCooldownDuration = saved[1], saved[2]
        _G.GetShapeshiftForm = nil
        stub.knownSpells = {}
    end
    return DUI, ns, restore
end

local function span(from, to, secret)
    local d = C_DurationUtil.CreateDuration()
    if secret then d:SetTimeSpan(stub.Secret(from), stub.Secret(to)) else d:SetTimeSpan(from, to) end
    return d
end

T.test("cast bars: an enemy target's cast marks where your interrupt comes back, off as shipped", function()
    local cd = { on = true }
    local DUI, ns, restore = markWorld(cd)
    T.eq(DUI:Get("UnitFrames", "casts.kickMark"), false, "off as shipped")
    local h = ns.targetCastbar
    local m = h.kickMark
    T.truthy(m, "the target's bar has one")
    T.truthy(ns.focusCastbar.kickMark and ns.targetCastbarFree.kickMark and ns.focusCastbarFree.kickMark)
    T.isnil(ns.playerCastbar and ns.playerCastbar.kickMark, "never on your own bar")
    local now = GetTime()
    cd.d = span(now - 5, now + 1)
    stub.units.target = { name = "Mob", reaction = 2, cast = { name = "Fireball", texture = 1, duration = span(now, now + 3) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    T.falsy(m.clip:IsShown(), "switched off: nothing")
    DUI:Set("UnitFrames", "casts.kickMark", true)
    stub.RunTimers()
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    T.truthy(m.clip:IsShown(), "on cooldown: the mark shows")
    T.eq(stub.Plain(m.probe:GetValue()), now + 1, "at the moment it's ready")
    local lo, hi = m.probe:GetMinMaxValues()
    T.eq(stub.Plain(lo), now); T.eq(stub.Plain(hi), now + 3, "over the cast's span")
    -- Ready: gone, back when it goes on cooldown again.
    cd.on = false
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    stub.RunTimers()
    T.falsy(m.clip:IsShown(), "ready: gone")
    cd.on = true
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    stub.RunTimers()
    T.truthy(m.clip:IsShown(), "used mid-cast: it comes back")
    -- A friendly caster: no mark.
    stub.units.target.reaction = 5
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    T.falsy(m.clip:IsShown(), "not an enemy")
    stub.units.target.reaction = 2
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    T.truthy(m.clip:IsShown())
    -- The cast ends: the mark goes with it.
    stub.units.target.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "target")
    stub.RunTimers()
    T.falsy(m.clip:IsShown(), "cast over: gone")
    restore()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cast bars: the interrupt mark shows on a target cast bar sliding out under its frame", function()
    local cd = { on = true }
    local DUI, ns, restore = markWorld(cd)
    DUI:Set("UnitFrames", "casts.kickMark", true)
    DUI:Set("UnitFrames", "targetCastbar.at", "slide")
    stub.RunTimers()
    local h = ns.targetCastbarFree
    T.truthy(h.enabled); T.falsy(ns.targetCastbar.enabled, "the one inside steps aside")
    stub.EnterCombat()
    local now = GetTime()
    cd.d = span(now - 5, now + 1, true)
    stub.units.target = { name = "Mob", reaction = 2, cast = { name = "Fireball", texture = 1, duration = span(now, now + 3, true) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    stub.RunTimers()
    T.truthy(h.duration, "the bar it shows runs on the cast's duration")
    T.truthy(h.kickMark.clip:IsShown(), "on cooldown: the mark shows on the bar that's up")
    T.falsy(ns.targetCastbar.kickMark.clip:IsShown(), "and not on the one stepped aside")
    T.eq(stub.Plain(h.kickMark.probe:GetValue()), now + 1)
    stub.units.target.cast = nil
    stub.LeaveCombat()
    restore()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("cast bars: the interrupt mark in a boss fight, every time secret, goes in whole", function()
    local cd = { on = true }
    local DUI, ns, restore = markWorld(cd)
    DUI:Set("UnitFrames", "casts.kickMark", true)
    stub.RunTimers()
    stub.EnterCombat()
    stub.SetRestriction("Encounter", true)
    local now = GetTime()
    cd.d = span(now - 5, now + 1, true)
    stub.units.focus = { name = "Boss", reaction = 2, channel = { name = "Drain Life", texture = 1, duration = span(now, now + 3, true) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "focus")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local m = ns.focusCastbar.kickMark
    T.truthy(m.clip:IsShown(), "shown")
    T.eq(stub.Plain(m.probe:GetValue()), now + 1, "the secret end time went in whole")
    stub.units.focus.channel = nil
    stub.SetRestriction("Encounter", false)
    stub.LeaveCombat()
    restore()
end)

-- A texture holds at most three masks, so the same mask added twice wastes a
-- slot. The target's and focus's cast bars sit in their power bars and are cut
-- like them, once.
T.test("cast bars inside the target and focus frames hold each mask once", function()
    local DUI, ns = stub.Load({ module = true })
    DUI:Set("UnitFrames", "target.width", 250)
    DUI:Set("UnitFrames", "focus.width", 210)
    for _, h in ipairs({ ns.targetCastbar, ns.focusCastbar }) do
        for _, tex in ipairs({ h.bg, h.bar:GetStatusBarTexture(), DUI.Style.BarBack(h.bar) }) do
            local seen = {}
            for _, m in ipairs(tex.__masks or {}) do
                T.isnil(seen[m], h.kind .. ": a mask added twice")
                seen[m] = true
            end
        end
    end
end)

T.test("a custom gradient fill: your colors on yours, the other bars' own on theirs", function()
    local DUI, ns = stub.Load({ module = true })
    DUI:Set("UnitFrames", "casts.fill", "customGradient")
    DUI:Set("UnitFrames", "casts.customGradient.count", 2)
    DUI:Set("UnitFrames", "casts.customGradient.c1", { 1, 0, 0 })
    DUI:Set("UnitFrames", "targetCasts.customGradient.count", 2)
    DUI:Set("UnitFrames", "targetCasts.customGradient.c1", { 0, 0, 1 })
    stub.RunTimers()
    stub.units.target = { name = "Mob", cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(1) } }
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE",
                          cast = { name = "Frostbolt", notInterruptible = false, duration = stub.Duration(1) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local function first(h) return DUI.Style.FillColors(h.bar:GetStatusBarTexture())[3] end
    T.eq(first(ns.playerCastbar), DUI.Gradients.Stops(DUI:Get("UnitFrames", "casts.customGradient"))[1][3], "yours starts red")
    T.truthy(first(ns.targetCastbar) > 0.5, "the target's starts blue")
    T.truthy(ns.playerCastbar.bar:GetStatusBarTexture().__gradient, "two colors: the fill's own gradient")

    -- An interrupt shows its own color, with no gradient left over it.
    DUI:Set("UnitFrames", "casts.customGradient.count", 3)
    stub.RunTimers()
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    ns.CastBar.Interrupted(ns.playerCastbar)
    local c = DUI:Get("UnitFrames", "casts.interrupted")
    T.eq(DUI.Style.FillColors(ns.playerCastbar.bar:GetStatusBarTexture())[1], c[1], "the interrupted color")
    T.isnil(DUI.Style.FillStops(ns.playerCastbar.bar:GetStatusBarTexture()), "the gradient's colors gone")
end)

T.test("a cast bar inside a frame fades the power text while it shows, never a free one", function()
    local _, ns = stub.Load({ module = true, login = false })
    local f = CreateFrame("Frame", nil, UIParent)
    f.power = CreateFrame("StatusBar", nil, f)
    f.power:SetStatusBarTexture([[Interface\Buttons\WHITE8x8]])
    f.powerText = f:CreateFontString(nil, "OVERLAY")
    local h = ns.CastBar.Create("target", f, f.power)
    T.eq(f.powerText:GetAlpha(), 1)
    h:Show()
    T.eq(f.powerText:GetAlpha(), 0, "faded under the spell name")
    h:Hide()
    T.eq(f.powerText:GetAlpha(), 1, "back when the cast ends")
    local g = CreateFrame("Frame", nil, UIParent)
    g.powerText = g:CreateFontString(nil, "OVERLAY")
    local free = ns.CastBar.Create("target")
    free:Show()
    T.eq(g.powerText:GetAlpha(), 1)
end)

-- A player's report: the target's power text came back over a mount being
-- summoned, now and then. Every power change wrote the text's alpha back to 1
-- (or to the full-power fade) under the cast bar.
T.test("the target's power text stays hidden under its cast bar through power changes and target swaps", function()
    local DUI, ns = stub.Load({ module = true })
    DUI:Set("UnitFrames", "target.showPowerText", true)
    stub.RunTimers()
    local f = _G.DaylightUIFrame_target
    local h = ns.targetCastbar
    stub.units.target = { name = "Rider", reaction = 4, power = 2600, powerMax = 2600,
        cast = { name = "Black Skeletal Horse", duration = stub.Duration(1.5) } }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.UnitWatch()
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    T.truthy(h:IsVisible(), "the cast shows inside the frame")
    T.truthy(f.powerText:IsShown(), "the power text is on")
    T.eq(f.powerText:GetAlpha(), 0, "hidden under the spell name")
    stub.FireEvent("UNIT_POWER_FREQUENT", "target", "MANA")
    T.eq(f.powerText:GetAlpha(), 0, "a power change keeps it hidden")
    stub.FireEvent("UNIT_MAXPOWER", "target", "MANA")
    stub.FireEvent("UNIT_DISPLAYPOWER", "target")
    T.eq(f.powerText:GetAlpha(), 0, "so does a new max or power type")
    -- A swap to another caster: the bar stays up, the frame redraws.
    stub.units.target = { name = "Other", reaction = 4, power = 100, powerMax = 2600,
        cast = { name = "Frostbolt", duration = stub.Duration(2) } }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.UnitWatch()
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    T.eq(f.powerText:GetAlpha(), 0, "a target swap mid-cast keeps it hidden")
    DUI:Set("UnitFrames", "target.hideFullPower", true)
    stub.RunTimers()
    stub.FireEvent("UNIT_POWER_FREQUENT", "target", "MANA")
    T.eq(f.powerText:GetAlpha(), 0, "the full-power fade doesn't bring it back either")
    DUI:Set("UnitFrames", "target.hideFullPower", false)
    stub.RunTimers()
    -- The cast ends: the text comes back and power changes show it again.
    stub.units.target.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "target")
    fadeOut()
    T.falsy(h:IsShown(), "the bar is gone")
    T.eq(f.powerText:GetAlpha(), 1, "back when the cast ends")
    stub.FireEvent("UNIT_POWER_FREQUENT", "target", "MANA")
    T.eq(f.powerText:GetAlpha(), 1, "and stays back")
    -- The target goes away mid-cast.
    stub.units.target.cast = { name = "Frostbolt", duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "target")
    T.eq(f.powerText:GetAlpha(), 0)
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.UnitWatch()
    stub.RunTimers()
    stub.units.target = { name = "Third", reaction = 4, power = 50, powerMax = 100 }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.UnitWatch()
    stub.RunTimers()
    T.falsy(h:IsShown())
    T.eq(f.powerText:GetAlpha(), 1, "a new target with no cast shows its power text")
end)

-- A player's report: with the player frame set to fade, a cast bar hung under it
-- went behind it. A frame that fades as one picture (Fade's whole mode, drawn to
-- its own buffer) draws over a bar hung on its layer one step above it, so while
-- a cast bar hangs under a frame that frame fades piece by piece instead.
T.test("a frame with your cast bar hung under it or on its own never fades as one picture, and does again with the bar off", function()
    local DUI, ns = stub.Load({ module = true })
    local f = ns.frames.player
    function f:SetFlattensRenderLayers(on) self.flat = on end
    function f:SetIsFrameBuffer(on) self.buffer = on end
    local F = DUI.Fade
    local function settle()
        stub.RunTimers()
        for _ = 1, 3 do
            F.Step()
            for _ = 1, 60 do stub.RunOnUpdate(F.driver, 1 / 60) end
            stub.RunTimers()
        end
    end
    DUI:Set("UnitFrames", "player.fade", { mode = "ooc", alpha = 0.3, delay = 0 })
    DUI:Set("UnitFrames", "playerCastbar.at", "below")
    settle()
    T.truthy(ns.playerCastbar.column, "the bar hangs under the frame")
    T.falsy(f.buffer, "faded with a bar hung under it: piece by piece")
    -- A player's report after 2.2.6: a cast bar moved off on its own still went
    -- behind. A frame drawn to its own buffer covered it wherever it stood, its
    -- layer picked higher or not, so any cast bar of yours keeps it off.
    DUI:Set("UnitFrames", "playerCastbar.at", "free")
    DUI:Set("UnitFrames", "playerCastbar.strata", "HIGH")
    settle()
    T.falsy(ns.playerCastbar.column, "the bar stands on its own")
    T.eq(ns.playerCastbar:GetFrameStrata(), "HIGH", "in the layer picked for it")
    T.falsy(f.buffer, "the bar on its own: the frame still fades piece by piece")
    DUI:Set("UnitFrames", "player.powerAt", "free")
    settle()
    local pb = f.freePower
    T.truthy(pb, "the power bar on its own")
    function pb:SetFlattensRenderLayers(on) self.flat = on end
    function pb:SetIsFrameBuffer(on) self.buffer = on end
    DUI:Set("UnitFrames", "player.fade", { mode = "ooc", alpha = 0.2, delay = 0 })
    settle()
    T.falsy(pb.buffer, "and so do the pieces that fade with it")
    DUI:Set("UnitFrames", "player.powerAt", "inside")
    DUI:Set("UnitFrames", "playerCastbar.at", "below")
    settle()
    T.falsy(f.buffer, "hung again: piece by piece")
    DUI:Set("UnitFrames", "playerCastbar.enabled", false)
    settle()
    T.eq(f.buffer, true, "no cast bar at all: one picture")
    T.eq(pb.buffer, true, "its power bar too")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bar ends: under a flipped player end the hung cast bar and swing bars lean back in, while sliding", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local Style = DUI.Style
    DUI:Set("UnitFrames", "player.slantUnder", true)
    DUI:Set("UnitFrames", "swing.attach", true)
    stub.RunTimers()
    local f, h = ns.frames.player, ns.playerCastbar
    T.eq(h.under, f)
    T.eq(Style.GetSlant(f).under, "right", "the player's right end flipped")
    local fH = f:GetHeight()
    -- Mid-slide and settled, its line starts at the frame's bottom corner.
    stub.units.player = stub.units.player or { name = "Me", isPlayer = true, class = "MAGE" }
    stub.units.player.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    for i = 1, 3 do
        local d = DaylightUI.Motion.Driver()
        if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 1 / 60) end
        local sl = Style.GetSlant(h)
        T.eq(sl.side, "right", "step " .. i)
        T.isnil(sl.under, "step " .. i .. ": it leans the usual way, top corner out")
        T.eq(sl.ref.drop.right, fH, "step " .. i .. ": from the frame's bottom corner")
    end
    -- The fill's edge leans the usual way too.
    local edge, _, under = Style.GetFillAngle(h.bar)
    T.eq(edge, "right"); T.falsy(under)
    for _, row in ipairs(ns.swing.rows) do
        local sl = Style.GetSlant(row)
        if row:IsShown() and sl and sl.ref then
            T.eq(sl.ref.drop.right, fH, "the swing bars carry on the same line")
        end
    end
    -- Back to the usual end: its line from the frame's top again.
    DUI:Set("UnitFrames", "player.slantUnder", false)
    stub.RunTimers()
    T.isnil(Style.GetSlant(h).ref.drop.right)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("bar ends: a cast bar's end menus write its switches, each end on its own", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local O = DUI.Options
    -- Each frame's page carries its cast bar's card.
    local rows, pageOf = {}, {}
    for id in O.Pages() do
        local page = O.GetPage(id)
        for _, g in ipairs(page and page.groups or {}) do
            for _, it in ipairs(g.items or {}) do
                if it.ends then rows[it.label], pageOf[it.label] = it, page end
            end
        end
    end
    local function set(label, v) O.Set(pageOf[label], rows[label], v) end
    for _, who in ipairs({ "Your cast bar", "Target cast bar", "Focus cast bar", "Party cast bar" }) do
        T.truthy(rows[who .. " left end"] and rows[who .. " right end"], who .. ": both end menus")
    end
    T.falsy(rows["Your cast bar flip right end"], "no flip switches left")
    -- The target's bar above the frame: \--/ is the left end usual, the right end usual.
    DUI:Set("UnitFrames", "targetCastbar.at", "above")
    DUI:Set("UnitFrames", "targetCastbar.fitFrame", false)   -- at the frame's width it wears the frame's ends
    set("Target cast bar left end", "slash")
    set("Target cast bar right end", "backslash")
    stub.RunTimers()
    local sl = DUI.Style.GetSlant(ns.targetCastbarFree)
    T.eq(sl.side, "both"); T.eq(sl.under, "both", "/--\\")
end)

-- A cast bar under its frame leans like the frame until it's given its own angle.
T.test("under its frame a cast bar can lean at its own angle", function()
    local DUI, ns = stub.Load({ module = true })
    local Style = DaylightUI.Style
    stub.RunTimers()
    local function set(k, v) DUI:Set("UnitFrames", k, v); stub.RunTimers() end
    local function hungSlope(h) return Style.GetSlant(h).cut / h.column.ref.height end
    local h, pf = ns.playerCastbar, ns.frames.player
    T.truthy(h.column, "yours hangs under the frame by default")
    local frameK = pf.endCut / pf:GetHeight()
    T.near(hungSlope(h), frameK, 0.001, "it follows the frame's angle")
    set("playerCastbar.lean", 0.8)
    T.near(hungSlope(h), frameK, 0.001, "a lean without its switch is ignored")
    -- Its own angle makes it a box of its own, cut over its own height.
    local function ownCut(b) return DaylightUI.Pixel.Snap(b, b.column.height * b.column.own.k) end
    set("playerCastbar.ownAngle", true)
    T.eq(h.column.own.k, 0.8)
    T.eq(Style.GetSlant(h).cut, ownCut(h), "its own angle under the frame")
    -- The target's, sliding out under its frame, with an angled end of its own.
    set("targetCastbar.at", "slide")
    set("targetCastbar.slantLeft", true)
    set("targetCastbar.ownAngle", true)
    set("targetCastbar.lean", 0.7)
    local t = ns.targetCastbarFree
    T.truthy(t.column, "the target's slides out under its frame")
    T.eq(t.column.own.k, 0.7)
    T.eq(Style.GetSlant(t).cut, ownCut(t), "the target's own angle under the frame")
    -- Below the frame, matching it.
    set("targetCastbar.at", "below")
    set("targetCastbar.fitFrame", true)
    set("targetCastbar.lean", 0.5)
    T.isnil(t.column)
    T.eq(Style.GetSlant(t).cut, DaylightUI.Pixel.Snap(t, t:GetHeight() * 0.5), "matching the frame, at its own angle")
    set("targetCastbar.ownAngle", false)
    local tf = ns.frames.target
    T.eq(Style.GetSlant(t).cut, DaylightUI.Pixel.Snap(t, t:GetHeight() * tf.endCut / tf:GetHeight()), "following, the frame's angle")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- With its own angle on, a cast bar under its frame takes its own end menus
-- too; following, it keeps the frame's ends.
T.test("under its frame a cast bar with its own angle takes its own ends", function()
    local DUI, ns = stub.Load({ module = true })
    local Style = DaylightUI.Style
    stub.RunTimers()
    local function set(k, v) DUI:Set("UnitFrames", k, v); stub.RunTimers() end
    local h = ns.playerCastbar
    T.truthy(h.column, "yours hangs under the frame")
    local before = Style.GetSlant(h).side
    set("playerCastbar.slantLeft", true)
    T.eq(Style.GetSlant(h).side, before, "following, its own end menus change nothing")
    set("playerCastbar.ownAngle", true)
    T.eq(Style.GetSlant(h).side, "both", "its own: both ends angled")
    set("playerCastbar.slantUnderLeft", true)
    T.eq(Style.GetSlant(h).under, "left", "its own left end flips")
    set("playerCastbar.slant", false)
    set("playerCastbar.slantLeft", false)
    local sl = Style.GetSlant(h)
    T.truthy(not sl or not sl.side or sl.cut == 0, "both straight: square")
    -- The target's, matching its frame below it, and sliding out under it.
    set("targetCastbar.at", "below")
    set("targetCastbar.fitFrame", true)
    set("targetCastbar.ownAngle", true)
    set("targetCastbar.slant", true)
    set("targetCastbar.slantLeft", true)
    T.eq(Style.GetSlant(ns.targetCastbarFree).side, "both", "matching the frame, its own ends")
    set("targetCastbar.at", "slide")
    T.eq(Style.GetSlant(ns.targetCastbarFree).side, "both", "sliding out, its own ends")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- With its own angle a cast bar under its frame is a box of its own, so it
-- must start under the frame's angled bottom corners, not out at the frame's
-- top corners where the bar would stick out past the frame's edge.
T.test("a cast bar of its own shape fits under its frame's angled ends", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local function set(k, v) DUI:Set("UnitFrames", k, v); stub.RunTimers() end
    set("player.portrait", "none")
    set("player.slantOuter", true)
    set("playerCastbar.ownAngle", true)
    set("playerCastbar.lean", 0.5)
    set("playerCastbar.slantLeft", true)
    local h, f = ns.playerCastbar, ns.frames.player
    T.truthy(h.column and h.column.own, "hung, its own shape")
    T.eq(f.ends, "both", "the frame has both ends angled")
    local k = (f.endCut or f.cut) / f:GetHeight()
    local depth = f:GetHeight() - h.column.lift
    local inset = k * depth
    T.truthy(inset > 1, "the frame's ends cut in")
    local _, rel, _, x = h:GetPoint(1)
    T.eq(rel, f)
    T.near(x, inset, 0.6, "its left starts under the frame's edge")
    T.near(h:GetWidth(), f:GetWidth() - 2 * inset, 0.6, "its right ends under the frame's edge")
    -- The swing bars hung under it take the same box.
    set("swing.enabled", true)
    local sw = ns.swing
    T.truthy(type(sw) == "table" and sw.column, "the swing bars hang under it")
    T.near(sw:GetWidth(), h:GetWidth(), 0.6, "the swing bars are as wide as it")
    -- Below the frame, matching it, the target's fits under its bottom corners too.
    set("target.portrait", "none")
    set("target.slantOuter", true)
    set("targetCastbar.at", "below")
    set("targetCastbar.fitFrame", true)
    set("targetCastbar.ownAngle", true)
    set("targetCastbar.lean", 0.5)
    local t, tf = ns.targetCastbarFree, ns.frames.target
    T.eq(tf.ends, "both", "the target frame has both ends angled")
    local tc = tf.endCut or tf.cut
    T.near(t:GetWidth(), tf:GetWidth() - 2 * tc, 1.1, "as wide as the frame's bottom")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game: under the player frame the bar's angled end carries on the
-- frame's slope, so this far down it sits well inside the bar. The fill still
-- ran to the bar's border, its last stretch filled out of sight behind the
-- angle, and the bar looked full with a good part of the cast still to go.
T.test("a full cast bar under its frame ends at the angled edge", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local function set(k, v) DUI:Set("UnitFrames", k, v); stub.RunTimers() end
    local h, f = ns.playerCastbar, ns.frames.player
    local function check(label)
        local c = h.column
        T.truthy(c and not c.own, label .. ": hung, following the frame's angle")
        local sl = DaylightUI.Style.GetSlant(h)
        T.truthy(sl and sl.ref and (sl.side == "right" or sl.side == "both"), label .. ": its right end is angled")
        local k = sl.cut / sl.ref.height
        local B = c.T
        local drop = c.height * (1 - h.slide.p)
        -- Where the edge's inner line is at the fill's top, in from the bar's right.
        local top = c.fH - c.lift - drop + B
        local want = B * math.sqrt(1 + k * k) + k * top
        T.truthy(want - B > 2, label .. ": the edge is well inside the bar")
        local _, _, _, x = h.bar:GetPoint(2)
        T.near(-x, want, 0.01, label .. ": a full fill ends at the edge, not behind it")
    end
    check("default")
    -- Sliding out under the frame the edge moves; the fill follows it.
    h.slide:Jump(0.5)
    ns.CastBar.Hang(h)
    check("half out")
    h.slide:Jump(1)
    ns.CastBar.Hang(h)
    set("playerCastbar.height", 40)
    check("a taller bar")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game: below its frame and as wide as it, the target's bar wears the
-- frame's angled end, but started out at the frame's top corner. Hanging lower
-- than the frame's bottom, its slant sat well outside the frame's edge, so the
-- bar stuck out past the frame. It now starts where the frame's slant carries
-- on to at the bar's top, so the two read as one line.
T.test("a cast bar below its frame carries on the frame's angled edge", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local function set(k, v) DUI:Set("UnitFrames", k, v); stub.RunTimers() end
    set("target.portrait", "none")
    set("target.slantOuter", true)
    set("targetCastbar.at", "below")
    set("targetCastbar.fitFrame", true)
    set("targetCastbar.ownAngle", false)
    local t, tf = ns.targetCastbarFree, ns.frames.target
    T.isnil(t.column, "below, not hung")
    local fH = tf:GetHeight()
    local k = (tf.endCut or tf.cut) / fH
    local depth = fH + ns.CastBar.AT_GAP + (tf.foot or 0)
    local function inset(side)
        if not ns.UF.HasEnd(tf.ends, side) or ns.UF.FlipAt(tf, side) then return 0 end
        return k * depth
    end
    local l, r = inset("left"), inset("right")
    T.truthy(l + r > 5, "the frame's ends cut in by the bar's top")
    T.near(t:GetWidth(), tf:GetWidth() - l - r, 1.1, "no wider than the frame's slant at its top")
    local _, _, _, x = t:GetPoint(1)
    T.near(x, (l - r) / 2, 0.6, "shifted to sit under the frame")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Instant casts (casts.instant): your bar comes out full on a spell with no
-- cast time and empties over the global cooldown (Forever's GCD spell 29515).
-- state.on = the GCD is running; state.secret = its start and length secret,
-- as in a fight under restrictions (isActive never is).
local GCD = 29515
local function gcdWorld(state)
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local saved = { C_Spell.GetSpellCooldown, C_Spell.GetSpellCooldownDuration, C_Spell.IsAutoRepeatSpell,
                    C_Spell.GetSpellTexture, stub.spells }
    stub.spells = { [2136] = { name = "Fire Blast" }, [1449] = { name = "Arcane Explosion" }, [133] = { name = "Fireball" },
                    [75] = { name = "Auto Shot" }, [5019] = { name = "Shoot" }, [2687] = { name = "Bloodrage" },
                    [5143] = { name = "Arcane Missiles" } }
    C_Spell.GetSpellCooldown = function(id)
        local on = id == GCD and state.on == true
        local s, l = on and GetTime() or 0, on and 1.5 or 0
        if state.secret then s, l = stub.Secret(s), stub.Secret(l) end
        return { isActive = on, isEnabled = true, startTime = s, duration = l }
    end
    C_Spell.GetSpellCooldownDuration = function(id)
        if id ~= GCD or state.on ~= true then return nil end
        local d = C_DurationUtil.CreateDuration()
        d:SetTimeSpan(GetTime(), GetTime() + 1.5)
        return d
    end
    C_Spell.IsAutoRepeatSpell = function(id) return id == 75 or id == 5019 end
    C_Spell.GetSpellTexture = function(id) return 1000 + id end
    stub.units.player = stub.units.player or { name = "Tester" }
    stub.units.player.cast, stub.units.player.channel = nil, nil
    local sweeps = 0
    local sweep = DUI.Motion.Sweep
    local w = { DUI = DUI, ns = ns, h = ns.playerCastbar, state = state }
    -- Only the light on your bar counts: other pieces sweep too.
    DUI.Motion.Sweep = function(tex, ...)
        if tex == w.h.light then sweeps = sweeps + 1 end
        return sweep(tex, ...)
    end
    local n = 0
    function w.sweeps() return sweeps end
    -- An instant goes off: the GCD starts, then the client says it succeeded.
    function w.press(id, guid)
        n = n + 1
        state.on = true
        stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", guid or ("Cast-" .. n), id)
    end
    function w.tick(seconds)
        local d = DUI.Motion.Driver()
        for _ = 1, math.ceil((seconds or 0.1) / 0.05) do
            stub.Advance(0.05)
            stub.RunOnUpdate(w.h, 0.06)
            if d then stub.RunOnUpdate(d, 0.05) end
            if w.h.slide.driver:IsShown() then stub.RunOnUpdate(w.h.slide.driver, 0.05) end
        end
    end
    function w.restore()
        C_Spell.GetSpellCooldown, C_Spell.GetSpellCooldownDuration, C_Spell.IsAutoRepeatSpell = saved[1], saved[2], saved[3]
        C_Spell.GetSpellTexture, stub.spells = saved[4], saved[5]
        DUI.Motion.Sweep = sweep
    end
    return w
end

local function lit(h) return h.light ~= nil and h.light:IsShown() end

T.test("instant casts: off as shipped, and a 2.7 profile shows nothing on an instant", function()
    local w = gcdWorld({})
    T.eq(w.DUI:Get("UnitFrames", "casts.instant"), false, "off for everyone")
    w.press(2136)
    T.falsy(w.h:IsShown(), "an instant leaves the bar away")
    T.eq(w.sweeps(), 0)
    w.restore()
end)

T.test("instant casts: an instant slides your bar out full, then it empties over the global cooldown", function()
    local w = gcdWorld({})
    w.DUI:Set("UnitFrames", "casts.instant", true)
    stub.RunTimers()
    local h = w.h
    w.press(2136)
    T.truthy(h:IsShown(), "it comes out")
    T.eq(h.slide.goal, 1, "sliding out from under your frame")
    T.eq(h.bar.__timer[3], Enum.StatusBarTimerDirection.RemainingTime, "full, then emptying")
    T.eq(h.bar.__timer[2], Enum.StatusBarInterpolation.Immediate, "at once")
    T.near(h.bar.__timer[1]:GetTotalDuration(), 1.5, 1e-6, "over the global cooldown")
    T.eq(stub.Text(h.text), "Fire Blast")
    T.eq(timeText(h), "", "no time: a global cooldown is too short to read")
    T.eq(w.sweeps(), 1, "a light runs across it")
    T.truthy(lit(h))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    w.restore()
end)

T.test("instant casts: back to back the bar stays out and fills again", function()
    local w = gcdWorld({})
    w.DUI:Set("UnitFrames", "casts.instant", true)
    stub.RunTimers()
    local h = w.h
    w.press(2136)
    w.tick(1.45)
    -- The GCD ends and the queued spell goes off a moment later.
    w.state.on = false
    w.tick(0.05)
    T.eq(h.slide.goal, 1, "no slide back in the moment between two")
    w.press(1449)
    T.eq(h.slide.goal, 1)
    T.truthy(h:IsShown())
    T.eq(stub.Text(h.text), "Arcane Explosion")
    T.eq(h.bar.__timer[2], Enum.StatusBarInterpolation.ExponentialEaseOut, "refills with an ease")
    T.eq(h.bar.__timer[3], Enum.StatusBarTimerDirection.RemainingTime)
    T.eq(w.sweeps(), 2, "the light runs again")
    w.restore()
end)

T.test("instant casts: the global cooldown ends, the bar slides back", function()
    local w = gcdWorld({})
    w.DUI:Set("UnitFrames", "casts.instant", true)
    stub.RunTimers()
    local h = w.h
    w.press(2136)
    w.tick(1.5)
    w.state.on = false
    w.tick(0.4)
    T.eq(h.slide.goal, 0, "back under your frame")
    T.isnil(h.instant)
    w.tick(0.5)
    T.falsy(h:IsShown(), "and away")
    w.restore()
end)

T.test("instant casts: a hard cast is never shown as an instant, and takes over at once", function()
    local w = gcdWorld({})
    w.DUI:Set("UnitFrames", "casts.instant", true)
    stub.RunTimers()
    local h = w.h
    local you = stub.units.player
    you.cast = { name = "Fireball", spellID = 133, duration = stub.Duration(3) }
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-F", 133)
    T.eq(h.bar.__timer[3], Enum.StatusBarTimerDirection.ElapsedTime)
    w.tick(3)
    -- Its cast may already be gone by the time the client says it succeeded.
    you.cast = nil
    w.press(133, "Cast-F")
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player", "Cast-F", 133)
    T.isnil(h.instant, "a cast's own success isn't an instant")
    T.eq(w.sweeps(), 0)
    T.eq(h.slide.goal, 0, "it slides back as a cast does")
    -- An instant, then a cast mid-GCD: the cast wins at once.
    w.tick(1)
    w.press(2136)
    T.truthy(h.instant)
    you.cast = { name = "Fireball", spellID = 133, duration = stub.Duration(3) }
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-G", 133)
    T.isnil(h.instant)
    T.eq(h.bar.__timer[3], Enum.StatusBarTimerDirection.ElapsedTime, "fills up as a cast")
    T.eq(h.bar.__timer[2], Enum.StatusBarInterpolation.Immediate)
    T.eq(stub.Text(h.text), "Fireball")
    T.falsy(lit(h), "no light on a cast")
    w.restore()
end)

T.test("instant casts: a channel whose success comes first shows as a channel", function()
    local w = gcdWorld({})
    w.DUI:Set("UnitFrames", "casts.instant", true)
    stub.RunTimers()
    local h = w.h
    w.press(5143, "Cast-M")
    stub.units.player.channel = { name = "Arcane Missiles", spellID = 5143, duration = stub.Duration(5) }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-M", 5143)
    T.isnil(h.instant)
    T.eq(stub.Text(h.text), "Arcane Missiles")
    T.eq(h.bar.__timer[3], Enum.StatusBarTimerDirection.RemainingTime)
    T.falsy(lit(h), "the light goes with it")
    -- Ending the channel mid-GCD doesn't turn it into an instant.
    stub.units.player.channel = nil
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-M", 5143)
    T.isnil(h.instant)
    T.eq(h.slide.goal, 0)
    w.restore()
end)

T.test("instant casts: Auto Shot, wand shots and spells off the global cooldown show nothing", function()
    local w = gcdWorld({})
    w.DUI:Set("UnitFrames", "casts.instant", true)
    stub.RunTimers()
    local h = w.h
    w.press(75)
    w.press(5019)
    T.falsy(h:IsShown(), "auto-repeat shots never")
    w.state.on = false
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-B", 2687)
    T.falsy(h:IsShown(), "no global cooldown: nothing")
    w.press(2136)
    w.tick(0.4)
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-C", 2687)
    T.eq(stub.Text(h.text), "Fire Blast", "one pressed early in the GCD leaves the bar as it is")
    T.eq(w.sweeps(), 1)
    w.restore()
end)

T.test("instant casts: in a PvP match with the cooldown secret it still drains", function()
    local w = gcdWorld({ secret = true })
    w.DUI:Set("UnitFrames", "casts.instant", true)
    stub.RunTimers()
    stub.EnterCombat()
    stub.SetRestriction("PvPMatch", true)
    local h = w.h
    w.press(2136)
    T.truthy(h:IsShown())
    T.eq(h.bar.__timer[3], Enum.StatusBarTimerDirection.RemainingTime)
    w.tick(1.5)
    w.state.on = false
    w.tick(0.4)
    T.eq(h.slide.goal, 0, "the end is found without reading a secret")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.SetRestriction("PvPMatch", false)
    w.restore()
end)

T.test("instant casts: never over the fishing water, test mode or a turned off cast bar", function()
    local w = gcdWorld({})
    w.DUI:Set("UnitFrames", "casts.instant", true)
    stub.RunTimers()
    local h, CB = w.h, w.ns.CastBar
    w.DUI.Fire("CastElsewhere", true)
    w.press(2136)
    T.falsy(h:IsShown(), "the fishing water shows your cast")
    w.DUI.Fire("CastElsewhere", false)
    w.tick(1.6)
    CB.ShowSample(h, w.ns.Test.CASTS.player)
    w.press(2136)
    T.eq(stub.Text(h.text), "Holy Light", "test mode's sample stays")
    CB.HideSample(h)
    w.tick(1.6)
    w.state.on = false
    w.tick(0.5)
    w.DUI:Set("UnitFrames", "playerCastbar.enabled", false)
    stub.RunTimers()
    w.press(2136)
    T.falsy(h:IsShown(), "your cast bar turned off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    w.restore()
end)

T.test("instant casts: the Cast Bars page switch turns it on and off at once", function()
    local w = gcdWorld({})
    local DUI, ns, h = w.DUI, w.ns, w.h
    local row = DUI.Options.FindRow("UnitFrames", "casts.instant")
    T.truthy(row, "a row on the Cast Bars page")
    T.eq(row.item.label, "Show instant casts")
    T.truthy(row.item.search and row.item.search:find("global cooldown"), "found by global cooldown")
    -- The page's sample plays one when it's switched on.
    local s = ns.PageSample.NewCasts(UIParent)
    s.Refresh(400, 200)
    local bar = s.bars.player
    T.eq(bar.bar.__timer, nil, "a frozen sample while off")
    DUI.Options.Set(row.page, row.item, true)
    stub.RunTimers()
    T.eq(DUI:Get("UnitFrames", "casts.instant"), true)
    s.Refresh(400, 200)
    T.eq(bar.bar.__timer and bar.bar.__timer[3], Enum.StatusBarTimerDirection.RemainingTime, "the sample drains")
    T.truthy(lit(bar), "with its light")
    w.press(2136)
    T.truthy(h:IsShown(), "on at once")
    DUI.Options.Set(row.page, row.item, false)
    stub.RunTimers()
    T.isnil(h.instant, "off while one shows: it goes")
    T.falsy(h:IsShown() and h:GetAlpha() > 0, "at once, as any setting change puts a bar away")
    w.restore()
end)

T.test("instant casts: Fills up runs the bar the way a cast goes", function()
    local w = gcdWorld({})
    local DUI, h = w.DUI, w.h
    T.eq(DUI:Get("UnitFrames", "casts.instantFill"), "drain", "empties from full as shipped")
    local row = DUI.Options.FindRow("UnitFrames", "casts.instantFill")
    T.truthy(row, "a row under Show instant casts")
    DUI:Set("UnitFrames", "casts.instant", true)
    DUI:Set("UnitFrames", "casts.instantFill", "fill")
    stub.RunTimers()
    w.press(2136)
    T.eq(h.bar.__timer[3], Enum.StatusBarTimerDirection.ElapsedTime, "fills up")
    T.eq(w.sweeps(), 1, "the light still marks it as an instant")
    w.tick(1.45)
    w.state.on = false
    w.tick(0.05)
    w.press(1449)
    T.eq(h.bar.__timer[2], Enum.StatusBarInterpolation.Immediate, "back to back it starts over from empty")
    T.eq(h.bar.__timer[3], Enum.StatusBarTimerDirection.ElapsedTime)
    -- The page's sample and the guide's preview go the same way.
    local s = w.ns.PageSample.NewCasts(UIParent)
    s.Refresh(400, 200)
    w.ns.CastBar.PlayInstant(s.bars.player)
    T.eq(s.bars.player.bar.__timer[3], Enum.StatusBarTimerDirection.ElapsedTime)
    w.restore()
end)

-- The latency zone (casts.latency): the part of your bar the fill reaches last,
-- as wide as your delay to the server.
local function lagWorld()
    local h, ns = setup()
    local CB = ns.CastBar
    local saved = rawget(_G, "GetNetStats")
    local w = { h = h, ns = ns, CB = CB }
    -- Its share of the bar and which end it hangs from, or nil when hidden.
    function w.zone(bar)
        local z = (bar or h).lagZone
        if not (z and z:IsShown()) then return nil end
        return (bar or h).lagShare, z:GetReverseFill() and "right" or "left"
    end
    -- A cast of len seconds, sent lag seconds before it starts (no send: nil),
    -- after the one before it ended.
    function w.cast(len, lag, channel)
        if lag then
            stub.units.player = {}
            stub.FireEvent("UNIT_SPELLCAST_SENT", "player", "", "guid", 116)
            stub.Advance(lag)
        end
        local now = GetTime() * 1000
        local c = { name = "Frostbolt", from = now, to = now + len * 1000, duration = stub.Duration(len) }
        if channel then
            stub.units.player = { channel = c }
            stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "guid", 116)
        else
            stub.units.player = { cast = c }
            stub.FireEvent("UNIT_SPELLCAST_START", "player", "guid", 116)
        end
    end
    function w.restore() _G.GetNetStats = saved end
    return w
end

T.test("latency zone: off by default, nothing on your bar", function()
    local w = lagWorld()
    T.eq(w.ns.DEFAULTS.casts.latency, false, "off as shipped")
    w.cast(2, 0.2)
    T.truthy(w.h:IsShown())
    T.isnil(w.zone(), "no zone")
    w.restore()
end)

T.test("latency zone: the send-to-start delay over the cast's length, at the far end", function()
    local w = lagWorld()
    w.CB.cfg.latency = true
    w.cast(2, 0.2)
    local share, side = w.zone()
    T.near(share, 0.1, 1e-6, "0.2 s of a 2 s cast")
    T.eq(side, "right", "where the fill ends")
    T.eq(w.h.lagZone:GetParent(), w.h.bar, "over the fill's area")
    -- A pushback re-asks the cast: the same delay over its new length.
    stub.units.player.cast.to = stub.units.player.cast.from + 4000
    stub.FireEvent("UNIT_SPELLCAST_DELAYED", "player")
    T.near((w.zone()), 0.05, 1e-6, "kept for the cast, over its longer length")
    w.restore()
end)

T.test("latency zone: a bar filling right to left has it on the left", function()
    local w = lagWorld()
    w.CB.cfg.latency = true
    local cfg = {}
    for k, v in pairs(w.ns.DEFAULTS.playerCastbar) do cfg[k] = v end
    cfg.reverseFill = true
    w.CB.Layout(w.h, cfg)
    w.cast(2, 0.2)
    local share, side = w.zone()
    T.near(share, 0.1, 1e-6)
    T.eq(side, "left", "where a reversed fill ends")
    w.cast(2, 0.2, true)
    T.eq(select(2, w.zone()), "right", "a reversed channel drains toward the right")
    w.restore()
end)

T.test("latency zone: a channel has it where it drains last, its start", function()
    local w = lagWorld()
    w.CB.cfg.latency = true
    w.cast(3, 0.3, true)
    local share, side = w.zone()
    T.near(share, 0.1, 1e-6)
    T.eq(side, "left", "the start side: a channel drains toward it")
    w.restore()
end)

T.test("latency zone: with no send to go by, the game's world latency", function()
    local w = lagWorld()
    w.CB.cfg.latency = true
    _G.GetNetStats = function() return 0, 0, 40, 150 end
    w.cast(1.5)
    T.near((w.zone()), 0.1, 1e-6, "150 ms of a 1.5 s cast")
    -- A send too long before the start isn't this cast's.
    w.cast(1.5, 3)
    T.near((w.zone()), 0.1, 1e-6, "a stale send is ignored")
    -- The send is used once: the next cast with none falls back again.
    w.cast(1.5, 0.3)
    T.near((w.zone()), 0.2, 1e-6)
    w.cast(1.5)
    T.near((w.zone()), 0.1, 1e-6)
    _G.GetNetStats = nil
    w.cast(1.2)
    T.near((w.zone()), w.CB.PING_FALLBACK / 1.2, 1e-6, "no latency from the game: a typical one")
    w.restore()
end)

-- A spell pressed during a cast waits in the queue until that cast ends: the
-- wait is no delay of yours, so the game's latency stands in.
T.test("latency zone: a spell queued during a cast isn't timed from its send", function()
    local w = lagWorld()
    w.CB.cfg.latency = true
    _G.GetNetStats = function() return 0, 0, 40, 150 end
    w.cast(1.5, 0.3)
    T.near((w.zone()), 0.2, 1e-6, "a fresh send is timed")
    -- Queued 0.4 s before the cast ends, started right after it.
    stub.Advance(1.1)
    stub.FireEvent("UNIT_SPELLCAST_SENT", "player", "", "guid2", 116)
    stub.Advance(0.4)
    stub.units.player = {}
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    w.cast(1.5)
    T.near((w.zone()), 0.1, 1e-6, "world latency, not the 0.4 s wait in the queue")
    -- The same during a channel.
    w.cast(3, 0.3, true)
    stub.FireEvent("UNIT_SPELLCAST_SENT", "player", "", "guid3", 116)
    stub.Advance(0.5)
    stub.units.player = {}
    w.cast(1.5)
    T.near((w.zone()), 0.1, 1e-6, "queued behind a channel")
    w.restore()
end)

T.test("latency zone: a lag spike covers at most half the bar", function()
    local w = lagWorld()
    w.CB.cfg.latency = true
    w.cast(2, 1.5)
    T.near((w.zone()), w.CB.LAG_MAX, 1e-6, "capped")
    T.eq(w.CB.LAG_MAX, 0.5)
    w.restore()
end)

-- At the end of a cast the bar fades out as it is, fill and all: the zone fades
-- with it instead of vanishing first.
T.test("latency zone: fades out with the bar after a cast, goes at once when the bar changes", function()
    local w = lagWorld()
    local h = w.h
    w.CB.cfg.latency = true
    w.cast(2, 0.2)
    T.truthy(w.zone())
    stub.units.player = {}
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    T.truthy(h:IsShown(), "the bar is fading out")
    T.near((w.zone()), 0.1, 1e-6, "the zone fades with it")
    fadeOut()
    T.falsy(h:IsShown(), "faded away")
    T.falsy(h.lagZone:IsVisible(), "the zone with it")
    -- A failed cast fades the same way.
    w.cast(2, 0.2)
    stub.units.player = {}
    stub.FireEvent("UNIT_SPELLCAST_FAILED", "player")
    T.truthy(w.zone(), "kept while a failed cast fades")
    -- The next cast sets it afresh, here without one.
    w.CB.cfg.latency = false
    w.cast(2, 0.2)
    T.isnil(w.zone(), "replaced by the next cast's")
    w.CB.cfg.latency = true
    -- Interrupted, the bar turns full and red: the zone goes at once.
    w.cast(2, 0.2)
    w.CB.cfg.flash = true
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    T.isnil(w.zone(), "interrupted: the bar is full and red")
    -- Put away by a setting (not a cast ending): at once.
    stub.RunTimers()
    w.cast(2, 0.2)
    h.enabled = false
    w.CB.Refresh(h)
    T.isnil(w.zone(), "the bar switched off")
    w.restore()
end)

T.test("latency zone: never on another unit's bar", function()
    local w = lagWorld()
    w.CB.cfg.latency = true
    local CB = w.CB
    for _, unit in ipairs({ "target", "focus" }) do
        local t = CB.Create(unit)
        CB.Layout(t, w.ns.DEFAULTS[unit .. "Castbar"])
        stub.FireEvent("UNIT_SPELLCAST_SENT", "player", "", "guid", 116)
        stub.Advance(0.2)
        local now = GetTime() * 1000
        stub.units[unit] = { name = "Foe", reaction = 2, cast = { name = "Shadow Bolt", from = now, to = now + 2000, duration = stub.Duration(2) } }
        stub.FireEvent("UNIT_SPELLCAST_START", unit)
        T.truthy(t:IsShown(), unit .. "'s cast shows")
        T.isnil(w.zone(t), "no zone on the " .. unit .. "'s bar")
        T.isnil(t.lag)
    end
    w.restore()
end)

T.test("latency zone: your sample shows it when on", function()
    local w = lagWorld()
    local CB = w.CB
    CB.ShowSample(w.h, w.ns.Test.CASTS.player)
    T.isnil(w.zone(), "off: none")
    CB.cfg.latency = true
    CB.ShowSample(w.h, w.ns.Test.CASTS.player)
    local share, side = w.zone()
    T.near(share, CB.LAG_SAMPLE, 1e-6)
    T.eq(side, "right")
    CB.cfg.channelTicks = true
    CB.ShowSample(w.h, w.ns.Test.CASTS.player)
    T.eq(select(2, w.zone()), "left", "the channel sample has it at its start")
    CB.PlayInstant(w.h)
    T.isnil(w.zone(), "an instant's preview has none")
    CB.cfg.channelTicks = false
    w.restore()
end)

T.test("latency zone: an option on the Cast Bars page, off, with a color", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    local row = DUI.Options.FindRow("UnitFrames", "casts.latency")
    T.truthy(row, "a row on the Cast Bars page")
    T.eq(row.item.label, "Latency zone")
    T.eq(row.item.since, "3.0.4", "NEW in the release it ships in")
    T.eq(DUI:Get("UnitFrames", "casts.latency"), false)
    local color = DUI.Options.FindRow("UnitFrames", "casts.latencyColor")
    T.truthy(color and color.item.alpha, "a color with its opacity")
    T.eq(color.item.since, "3.0.4")
    local c = DUI:Get("UnitFrames", "casts.latencyColor")
    T.eq(#c, 4)
    local get = function(k) return DUI:Get("UnitFrames", k) end
    T.truthy(color.item.disabled(get), "the color waits for the zone")
    DUI:Set("UnitFrames", "casts.latency", true)
    T.falsy(color.item.disabled(get))
end)

T.test("latency zone: its color is the interrupted red, kept only in the settings", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local CB = ns.CastBar
    local d = ns.DEFAULTS.casts
    for i = 1, 3 do T.eq(d.latencyColor[i], d.interrupted[i], "the interrupted cast's red") end
    T.eq(d.latencyColor[4], 0.5, "half see-through")
    T.isnil(CB.LATENCY_COLOR, "no copy of the default in CastBar.lua")
    T.eq(CB.cfg.latencyColor, DUI:Get("UnitFrames", "casts.latencyColor"), "the settings fill it in")
    -- A picked color is what the zone wears.
    DUI:Set("UnitFrames", "casts.latency", true)
    DUI:Set("UnitFrames", "casts.latencyColor", { 0.1, 0.2, 0.3, 0.4 })
    local h = CB.Create("player")
    CB.Layout(h, ns.DEFAULTS.playerCastbar)
    local now = GetTime() * 1000
    stub.units.player = { cast = { name = "Frostbolt", from = now, to = now + 2000, duration = stub.Duration(2) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "guid", 116)
    T.truthy(h.lagZone and h.lagZone:IsShown(), "drawn")
    local r, g, b, a = h.lagZone:GetStatusBarTexture():GetVertexColor()
    T.near(r, 0.1, 1e-6); T.near(g, 0.2, 1e-6); T.near(b, 0.3, 1e-6); T.near(a, 0.4, 1e-6)
end)

T.test("latency zone: a channel's tick lines draw one level over it", function()
    local w = lagWorld()
    w.CB.cfg.latency, w.CB.cfg.channelTicks = true, true
    w.h.bar:SetSize(285, 27)   -- the fake game doesn't size a bar from its anchors
    stub.units.player = {}
    stub.FireEvent("UNIT_SPELLCAST_SENT", "player", "", "guid", 11700)
    stub.Advance(0.3)
    local now = GetTime() * 1000
    stub.units.player = { channel = { name = "Drain Life", spellID = 11700, from = now, to = now + 5000, duration = stub.Duration(5) } }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "guid", 11700)
    T.truthy(w.zone(), "the zone shows")
    T.truthy(w.h.tickLines and w.h.tickLines[1]:IsShown(), "the ticks show")
    T.eq(w.h.tickFrame:GetFrameLevel(), w.h.lagZone:GetFrameLevel() + 1, "a tick near the end stays seen")
    w.restore()
end)

-- The zone is cut to the bar's angled ends like the empty part it lies over,
-- wherever the bar sits: hung under the frame, between the frames, on its own.
-- Each texture's parent makes its own masks, so they're compared by where they
-- sit and what they show.
local function maskSigs(tex)
    local out = {}
    for _, m in ipairs(tex.__masks or {}) do
        local parts = { tostring(m.__texture) }
        for _, pt in ipairs(m.__points or {}) do
            for _, v in ipairs(pt) do parts[#parts + 1] = tostring(v) end
        end
        out[#out + 1] = table.concat(parts, "|")
    end
    table.sort(out)
    return table.concat(out, "\n")
end
for _, at in ipairs({ "below", "middle", "free" }) do
T.test("latency zone: cut like the bar's empty part: " .. at, function()
    local DUI, ns = stub.Load({ module = true })
    DUI:Set("UnitFrames", "casts.latency", true)
    DUI:Set("UnitFrames", "playerCastbar.at", at)
    DUI:Set("UnitFrames", "playerCastbar.slant", true)
    DUI:Set("UnitFrames", "playerCastbar.slantLeft", true)
    stub.RunTimers()
    local h = ns.playerCastbar
    local now = GetTime() * 1000
    stub.units.player = { cast = { name = "Frostbolt", from = now, to = now + 2000, duration = stub.Duration(2) } }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    local z = h.lagZone
    T.truthy(z and z:IsShown(), "the zone shows")
    local tex, back = z:GetStatusBarTexture(), DUI.Style.BarBack(h.bar)
    T.truthy(#(back.__masks or {}) > 0, "the empty part is cut")
    T.eq(maskSigs(tex), maskSigs(back), "the same cuts")
    -- A new width re-cuts it with the bar.
    DUI:Set("UnitFrames", "player.width", 260)
    stub.RunTimers()
    T.eq(maskSigs(tex), maskSigs(back), "after a resize")
end)
end

T.test("latency zone: its inner edge at the fill tip's angle, met all at once", function()
    local w = lagWorld()
    w.CB.cfg.latency = true
    local h, CB, Style = w.h, w.CB, DaylightUI.Style
    h.bar:SetWidth(285)
    local fSide, c, fUnder = Style.GetFillAngle(h.bar)
    T.eq(fSide, "right", "your fill's tip leans like its right end by default")
    T.truthy(c > 0)
    _G.GetNetStats = function() return 0, 0, 40, 79 end
    w.cast(3, 0.079)
    T.near((w.zone()), 0.079 / 3, 1e-6, "the delay's share")
    -- The tip's leading corner reaches the zone a cut early, so it starts a cut further in.
    T.near(h.lagZone:GetValue(), (0.079 / 3 * 285 + c) / 285, 1e-6, "one cut wider than the delay")
    local zSide, zc, zUnder = Style.GetFillAngle(h.lagZone)
    T.eq(zSide, "left", "its inner edge faces the tip")
    T.eq(zc, c, "at the tip's angle")
    T.eq(zUnder, not fUnder, "mirrored, so the two lines run parallel")
    -- A channel drains toward its zone: the same edge as the tip, no wider.
    w.cast(3, 0.079, true)
    T.near(h.lagZone:GetValue(), 0.079 / 3, 1e-6)
    zSide, zc, zUnder = Style.GetFillAngle(h.lagZone)
    T.eq(zSide, "right")
    T.eq(zUnder, fUnder)
    -- A delay a pixel wide still draws the least zone.
    _G.GetNetStats = function() return 0, 0, 5, 5 end
    w.cast(10, 0.005)
    T.near(h.lagZone:GetValue(), (CB.LAG_MIN_PX + c) / 285, 1e-6, "never thinner than LAG_MIN_PX")
    w.restore()
end)

T.test("latency zone: a cast started the same frame it was sent uses your world latency", function()
    local w = lagWorld()
    w.CB.cfg.latency = true
    _G.GetNetStats = function() return 0, 0, 40, 79 end
    w.cast(3, 0)
    T.truthy(w.h.lagZone:IsShown(), "drawn, not a zero-wide zone")
    T.near((w.zone()), 0.079 / 3, 1e-6, "79 ms of a 3 s cast")
    -- A longer measured wait than your ping still counts.
    w.cast(2, 0.2)
    T.near((w.zone()), 0.1, 1e-6)
    w.restore()
end)

-- Seen in game: with the player frame sized up in unlock mode, the cast bar
-- sliding out from under it stopped short of the frame's right end. The layout
-- gave it the frame's size, then the movers put its own size back over it.
T.test("a bar hung under a resized frame keeps that frame's size, after a refresh and right as the frame is resized", function()
    local DUI, ns = stub.Load({ module = true })
    stub.RunTimers()
    local function set(k, v) DUI:Set("UnitFrames", k, v); stub.RunTimers() end
    local M = DUI.Movers
    set("swing.enabled", true)
    set("targetCastbar.at", "slide")
    set("focusCastbar.at", "slide")
    local pairsOf = {
        { ns.playerCastbar, ns.frames.player, "your cast bar" }, { ns.swing, ns.frames.player, "the swing timer" },
        { ns.targetCastbarFree, ns.frames.target, "the target's cast bar" },
        { ns.focusCastbarFree, ns.frames.focus, "the focus's cast bar" },
    }
    local function same(when)
        for _, p in ipairs(pairsOf) do
            T.near(p[1]:GetScale(), p[2]:GetScale(), 0.001, p[3] .. " is the frame's size " .. when)
            T.near(p[1]:GetWidth() * p[1]:GetScale(), p[2]:GetWidth() * p[2]:GetScale(), 0.6,
                p[3] .. " reaches the frame's end " .. when)
        end
    end
    T.truthy(ns.playerCastbar.column, "yours hangs under the frame")
    for _, u in ipairs({ "player", "target", "focus" }) do M.SetPieceScale("unitframes." .. u, 1.1) end
    stub.RunTimers()
    T.near(ns.frames.player:GetScale(), 1.1, 0.001)
    same("right as it's resized")
    M.ApplyAll()
    same("after the movers run")
    set("player.width", 240)
    same("after a refresh")
    -- A size saved for the bar itself only counts on its own.
    M.SetPieceScale("unitframes.playerCastbar", 1.5)
    same("with a size of its own saved")
    set("playerCastbar.at", "middle")
    T.near(ns.playerCastbar:GetScale(), 1.1, 0.001, "between the frames it's the player frame's size")
    set("playerCastbar.at", "free")
    T.near(ns.playerCastbar:GetScale(), 1.5, 0.001, "on its own, its own size")
    M.SetPieceScale("unitframes.player", 1.3)
    T.near(ns.playerCastbar:GetScale(), 1.5, 0.001, "and the frame's no longer reaches it")
    -- Under a power bar standing on its own it takes that bar's size.
    set("playerCastbar.at", "below")
    set("player.powerAt", "free")
    set("playerCastbar.from", "power")
    local pb = ns.frames.player.freePower
    M.SetPieceScale(pb.moverKey, 1.2)
    stub.RunTimers()
    T.eq(ns.playerCastbar.under, pb)
    T.near(ns.playerCastbar:GetScale(), 1.2, 0.001, "under the power bar it's the power bar's size")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Interrupt colors on the target's and focus's bars (casts.kickColor).
local function lookWorld(cd, game)
    local DUI, ns, restore = markWorld(cd, game)
    _G.C_CurveUtil = _G.C_CurveUtil or {}
    _G.C_CurveUtil.EvaluateColorValueFromBoolean = function(v, t, f)
        local out = stub.Plain(v) and t or f
        return issecretvalue(v) and stub.Secret(out) or out
    end
    local function showing(tex)
        if tex == nil then return false end
        -- What fades it on its own bar, not the frame's own fade around both.
        local parent = tex:GetParent()
        local onBar = parent:GetParent()
        local gated = onBar == ns.targetCastbar.bar or onBar == ns.focusCastbar.bar
        return stub.Drawn(tex, gated and onBar or parent) > 0.99
    end
    local function cast(u, ni, reaction)
        local unit = { name = "Mob", reaction = reaction or 2,
            cast = { name = "Fireball", texture = 1, notInterruptible = ni, duration = stub.Duration(2) } }
        stub.units[u] = unit
        stub.FireEvent("UNIT_SPELLCAST_START", u)
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
    local function used(on)
        cd.on = on
        stub.FireEvent("SPELL_UPDATE_COOLDOWN")
        settleMotion()
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
    return DUI, ns, restore, showing, cast, used
end

for _, game in ipairs({ "forever", "retail" }) do
    T.test("cast bars, " .. game .. ": interrupt colors turn an enemy's cast blue while yours cools down", function()
        local cd = { on = false }
        local DUI, ns, restore, showing, cast, used = lookWorld(cd, game)
        local h, f = ns.targetCastbar, ns.focusCastbar
        T.isnil(ns.playerCastbar and ns.playerCastbar.look, "never on your own bar")
        cd.on = true
        cast("target", false)
        T.falsy(showing(h.look.wait), "off until switched on")
        cd.on = false
        DUI:Set("UnitFrames", "casts.kickColor", true)
        stub.RunTimers()
        used(false)
        cast("target", false); cast("focus", false)
        T.falsy(showing(h.look.wait), "ready: the usual color")
        used(true)
        T.truthy(showing(h.look.wait)); T.truthy(showing(f.look.wait), "both bars at once")
        used(false)
        T.falsy(showing(h.look.wait)); T.falsy(showing(f.look.wait), "back: the usual color")
        used(true)
        cast("target", false, 5)
        T.falsy(showing(h.look.wait), "a friend's cast: never")
        -- One that can't be interrupted keeps its own gray.
        cast("target", true)
        T.falsy(showing(h.look.wait), "plain: gray, not blue")
        T.eq(showing(h.look.icon), game == "retail", "the lock on retail only")
        cast("target", false)
        T.truthy(showing(h.look.wait))
        T.falsy(showing(h.look.icon))
        stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", 1, 1, "Player-1")
        T.falsy(showing(h.look.wait), "interrupted: plain red")
        DUI:Set("UnitFrames", "casts.kickColor", nil)
        restore()
    end)
end

T.test("cast bars, retail: interrupt colors in a boss fight, everything secret", function()
    local cd = { on = true }
    local DUI, ns, restore, showing, cast, used = lookWorld(cd, "retail")
    DUI:Set("UnitFrames", "casts.kickColor", true)
    stub.RunTimers()
    local h = ns.targetCastbar
    stub.EnterCombat()
    stub.SetRestriction("Encounter", true)
    cast("target", stub.Secret(true))
    T.truthy(showing(h.look.icon), "the lock")
    T.eq(stub.Plain(h.look.room:GetValue()), 1, "with room for it")
    T.truthy(showing(h.lockTex), "gray over the blue")
    T.truthy(select(2, h.lockTex:GetDrawLayer()) > select(2, h.look.wait:GetDrawLayer()))
    cast("target", stub.Secret(false))
    T.falsy(showing(h.look.icon)); T.falsy(showing(h.lockTex)); T.truthy(showing(h.look.wait), "blue")
    T.eq(stub.Plain(h.look.room:GetValue()), 0)
    local _, rel = h.text:GetPoint(1)
    T.eq(rel, h.look.room:GetStatusBarTexture(), "the name hangs off the lock's room")
    used(false)
    T.falsy(showing(h.look.wait))
    stub.SetRestriction("Encounter", false)
    stub.LeaveCombat()
    restore()
end)

T.test("cast bars: interrupt colors leave the empty part of the bar as they found it", function()
    local cd = { on = false }
    local DUI, ns, restore, showing, cast, used = lookWorld(cd, "retail")
    DUI:Set("UnitFrames", "casts.kickColor", true)
    stub.RunTimers()
    local h = ns.targetCastbar
    local back = DUI.Style.BarBack(h.bar)
    cast("target", false)
    local r, g, b = back:GetVertexColor()
    used(true)
    local r2, _, b2 = back:GetVertexColor()
    T.truthy(b2 > r2, "blue, dimmed")
    used(false)
    T.deq({ back:GetVertexColor() }, { r, g, b, select(4, back:GetVertexColor()) }, "back as it was")
    T.falsy(showing(h.look.wait))
    restore()
end)

T.test("cast bars: test mode's sample cast shows the cooldown blue, and a real cast after it doesn't", function()
    local cd = { on = false }
    local DUI, ns, restore, showing, cast = lookWorld(cd)
    DUI:Set("UnitFrames", "casts.kickColor", true)
    stub.RunTimers()
    local h = ns.targetCastbar
    ns.CastBar.ShowSample(h, { text = "Fireball", value = 0.4, icon = 1, kick = 0.8 })
    T.truthy(showing(h.look.wait))
    ns.CastBar.HideSample(h)
    cast("target", false)
    T.falsy(showing(h.look.wait), "yours is ready")
    restore()
end)
