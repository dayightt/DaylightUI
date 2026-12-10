local stub = require("stub")

-- The border glow on the pieces that draw their own shadow: the portrait's
-- ring (set into the frame, on its own, classic), shaped action buttons and
-- aura icons. Nameplates are in test_nameplates_late.

local BLUE, PINK = { 0.184, 0.420, 1.000 }, { 1.000, 0.227, 0.549 }
local function twoColorAccent(DUI)
    DUI:Set("general", "accent", "customGradient")
    DUI:Set("general", "accentGradient.count", 2)
    DUI:Set("general", "accentGradient.c1", { BLUE[1], BLUE[2], BLUE[3] })
    DUI:Set("general", "accentGradient.c2", { PINK[1], PINK[2], PINK[3] })
end
local function rgbOf(tex)
    local r, g, b, a = tex:GetVertexColor()
    return { r, g, b }, a
end
local function glowOn(DUI, style)
    DUI:Set("general", "glow", style or "soft")
    stub.RunTimers()
end

local function player(DUI, ns)
    local f = ns.frames.player
    ns.UF.UpdateAll(f, true)
    return f
end

T.test("ring: a portrait's join glows in its side's end color", function()
    local DUI, ns = stub.Load({ module = true })
    twoColorAccent(DUI)
    stub.RunTimers()
    local f = player(DUI, ns)
    local j = ns.Socket.Join(f)
    T.truthy(j, "the player's portrait is set into its frame")
    local shadowColor, shadowA = rgbOf(j.shadow)
    T.truthy(j.shadow:IsShown())
    glowOn(DUI)
    ns.UF.UpdateAll(f, true)
    T.truthy(j.glow and j.glow:IsShown(), "the ring glows")
    T.falsy(j.shadow:IsShown(), "in the shadow's place")
    local c, a = rgbOf(j.glow)
    T.rgb(c, BLUE, "a ring on the left takes the left end")
    T.near(a, 0.5, 1e-6)
    local half = j.outline:GetHeight() / 2
    local px = DUI.Pixel.Px(f, 8)
    T.near(j.glow:GetHeight(), 2 * (half + px), 1e-6, "reaches 8 px past the ring")
    T.rgb(rgbOf(j.outline), BLUE, "the ring itself is lit")
    T.rgb(rgbOf(j.band), BLUE, "its band too")
    glowOn(DUI, "off")
    ns.UF.UpdateAll(f, true)
    T.falsy(j.glow:IsShown())
    T.truthy(j.shadow:IsShown(), "the shadow is back")
    local c2, a2 = rgbOf(j.shadow)
    T.rgb(c2, shadowColor); T.near(a2, shadowA, 1e-6, "exactly as before")
end)

T.test("ring, neon: a tight halo and, with Neon core line raised, its core art", function()
    local DUI, ns = stub.Load({ module = true })
    glowOn(DUI, "neon")
    local f = player(DUI, ns)
    local j = ns.Socket.Join(f)
    T.truthy(j.glowTight and j.glowTight:IsShown(), "tight halo")
    T.falsy(j.core:IsShown() or j.coreCover:IsShown() or j.coreUnder:IsShown(), "no white line by default")
    DUI:Set("general", "glowCore", 0.7)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(j.core and j.core:IsShown(), "core line")
    local c, a = rgbOf(j.core)
    T.rgb(c, { 1, 1, 1 }); T.near(a, 0.7, 1e-6)
    -- White under the ring's own color one pixel smaller: a one-pixel line,
    -- inside the ring's edge, in the ring's own art.
    local one = DUI.Pixel.Px(f, 1)
    T.eq(j.core.__texture, j.outline.__texture, "the ring's own shape")
    T.near(j.core:GetHeight() - j.coreCover:GetHeight(), 2 * one, 1e-6, "one pixel wide")
    T.truthy(j.core:GetHeight() < j.outline:GetHeight(), "inside the ring's edge")
    T.truthy(j.coreCover:IsShown() and j.coreUnder:IsShown())
    T.rgb(rgbOf(j.coreCover), rgbOf(j.coreHeavy and j.band or j.outline), "the cover in the ring's own color")
    glowOn(DUI, "soft")
    ns.UF.UpdateAll(f, true)
    T.falsy(j.glowTight:IsShown()); T.falsy(j.core:IsShown()); T.falsy(j.coreCover:IsShown())
end)

T.test("ring: a detached portrait's own ring glows the same", function()
    local DUI, ns = stub.Load({ module = true })
    glowOn(DUI)
    local f = player(DUI, ns)
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    local own = f.portrait.own
    T.eq(ns.Socket.Join(f), own)
    T.truthy(own.glow and own.glow:IsShown(), "its own ring glows")
    T.falsy(own.shadow:IsShown())
end)

-- A portrait's glow in every shape and look: soft art of the ring's own shape,
-- reaching the glow's size past the ring and no further.
local RING_SHAPES = { { "round", "disc" }, { "square", "square" }, { "angled", "angled%-[lr]" } }
local RING_LOOKS = {
    { "set into the frame", function() end, function(f, ns) return ns.Socket.Join(f).glow end },
    { "on its own", function(DUI) DUI:Set("UnitFrames", "player.portraitAt", "free") end,
      function(f) return f.portrait.own.glow end },
    { "classic", function(DUI) DUI:Set("UnitFrames", "player.portraitLook", "classic") end,
      function(f) return f.portrait.shadow end },
}
local function ringGlowCase(shape, pattern, look, box)
    local DUI, ns = stub.Load({ module = true })
    DUI:Set("UnitFrames", "player.portraitShape", shape)
    if box then DUI:Set("UnitFrames", "player.portraitBox", box) end
    look[2](DUI)
    glowOn(DUI)
    local f = player(DUI, ns)
    local ring = ns.UF.RingShape(f, DUI:Get("UnitFrames", "player"))
    local tex = look[3](f, ns)
    T.truthy(tex and tex:IsShown(), "the ring glows")
    local px = DUI.Pixel.Px(f, 8)
    T.near(tex:GetHeight(), 2 * (ring.half + px), 1e-6, "8 px past the ring, top and bottom")
    T.near(tex:GetWidth(), 2 * (ring.half + px) + 2 * ring.wide, 1e-6, "and at the sides")
    local file = tostring(tex.__texture)
    T.truthy(file:find("halo%-" .. pattern .. "%-%d+%.png"), "the halo of its shape, got " .. file)
    T.eq(file, DUI.ShellGlow.RingArt(ring.shapeArt, ring.half, px), "the one drawn for this ring and reach")
end
for _, shape in ipairs(RING_SHAPES) do
    for _, look in ipairs(RING_LOOKS) do
        T.test("ring glow, " .. shape[1] .. " portrait " .. look[1] .. ": soft art of its shape, reaching the glow's size", function()
            ringGlowCase(shape[1], shape[2], look)
        end)
    end
end
for _, look in ipairs(RING_LOOKS) do
    T.test("ring glow, a wide square portrait " .. look[1] .. ": as wide as the box", function()
        ringGlowCase("square", "square", look, "wide")
    end)
end

T.test("ring glow art: the image whose solid part is nearest the ring's share, one on disk for every shape", function()
    local DUI = stub.Load({ module = true })
    local Glow = DUI.ShellGlow
    T.truthy(Glow.RingArt(nil, 32, 8):find("halo%-disc%-80%.png"), "32 of 40")
    T.truthy(Glow.RingArt("square", 30, 30):find("halo%-square%-50%.png"), "30 of 60")
    T.truthy(Glow.RingArt("angled-l", 40, 2):find("halo%-angled%-l%-95%.png"), "a thin glow on a big ring")
    T.truthy(Glow.RingArt("angled-r", 10, 90):find("halo%-angled%-r%-20%.png"), "never below the smallest")
    T.truthy(Glow.RingArt(nil, 31.5, 8.5):find("halo%-disc%-80%.png"), "31.5 of 40 is nearer 80 than 75")
    for _, shape in ipairs({ "disc", "square", "angled-l", "angled-r" }) do
        for _, core in ipairs(Glow.RING_CORES) do
            local name = "halo-" .. shape .. "-" .. core .. ".png"
            local h = io.open("Media/" .. name, "rb")
            T.truthy(h, name .. " exists")
            if h then h:close() end
        end
    end
end)

T.test("ring, classic look: the ring's shadow turns into the glow, and back to black 0.8 with the glow off", function()
    local DUI, ns = stub.Load({ module = true })
    twoColorAccent(DUI)
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    local f = player(DUI, ns)
    local p = f.portrait
    local w0, art0 = p.shadow:GetWidth(), p.shadow.__texture
    glowOn(DUI)
    ns.UF.UpdateAll(f, true)
    T.truthy(p.shadow:IsShown())
    local gr = p.shadow.__gradient
    T.truthy(gr, "a ring on its own sweeps the two colors")
    T.rgb({ gr[2].r, gr[2].g, gr[2].b }, BLUE, "left"); T.near(gr[2].a, 0.5, 1e-6)
    T.rgb({ gr[3].r, gr[3].g, gr[3].b }, PINK, "right")
    glowOn(DUI, "off")
    ns.UF.UpdateAll(f, true)
    T.isnil(p.shadow.__gradient, "plain again")
    local c, a = rgbOf(p.shadow)
    T.rgb(c, { 0, 0, 0 }); T.near(a, 0.8, 1e-6)
    T.near(p.shadow:GetWidth(), w0, 1e-6, "its old size")
    T.eq(p.shadow.__texture, art0, "and its old art")
end)

T.test("ring: aggro's band color still wins on the band; the glow follows it only on Match the border", function()
    local DUI, ns = stub.Load({ module = true })
    glowOn(DUI)
    local f = player(DUI, ns)
    local j = ns.Socket.Join(f)
    local red = ns.UF.THREAT_COLORS.aggro
    ns.Socket.Threat(f, red, nil)
    T.rgb(rgbOf(j.band), red, "the band")
    T.rgb(rgbOf(j.glow), red, "Match the border: the glow turns red")
    DUI:Set("general", "glowColor", "custom")
    DUI:Set("general", "glowCustom", { 0.1, 0.8, 0.8 })
    stub.RunTimers()
    ns.Socket.Threat(f, red, nil)
    T.rgb(rgbOf(j.glow), { 0.1, 0.8, 0.8 }, "any other color stays")
    -- A secret flag: the client picks the glow's color like the band's.
    DUI:Set("general", "glowColor", "border")
    stub.RunTimers()
    ns.Socket.Threat(f, nil, stub.Secret(true))
    T.truthy(j.glow.__vertexFromBoolean, "the client picks it")
end)

-- Your frame's "Red frame glow in combat" and "Red portrait glow in combat":
-- whatever the Glow color, that glow turns red in a fight and back after it.
-- Each has its own switch, apart from "Red ring in combat" (the outline).
local TEAL = { 0.1, 0.8, 0.8 }
local function redGlowWorld(set)
    local DUI, ns = stub.Load({ module = true })
    glowOn(DUI)
    DUI:Set("general", "glowColor", "custom")
    DUI:Set("general", "glowCustom", { TEAL[1], TEAL[2], TEAL[3] })
    for k, v in pairs(set or {}) do DUI:Set("UnitFrames", "player." .. k, v) end
    stub.RunTimers()
    local f = player(DUI, ns)
    return DUI, ns, f
end

-- The portrait's light: a ring set into the frame or detached has a join of
-- its own, the classic ring lights its shadow.
local function ringLight(ns, f)
    local j = f.socketOn and ns.Socket.Join(f)
    if j then return j.glow end
    return f.portrait.shadow
end

-- The portrait's own outline: its join's, or the classic ring itself.
local function ringOutline(ns, f)
    local j = f.socketOn and ns.Socket.Join(f)
    if j then return j.outline end
    return f.portrait.ring
end

-- Runs the motion kit's moves (a glow lighting up) for secs, or to their end.
local function play(secs)
    local d = DaylightUI.Motion.Driver()
    for _ = 1, math.floor((secs or 2) * 60 + 0.5) do
        if not (d and d:GetScript("OnUpdate")) then return end
        stub.RunOnUpdate(d, 1 / 60)
    end
end

-- A fight starts or ends, and the glows settle.
local function fight(on, secs)
    if on then stub.EnterCombat() else stub.LeaveCombat() end
    stub.RunTimers()
    play(secs)
end

T.test("Red glow in combat: both off for every profile, and a fight leaves every glow in its own color", function()
    local DUI, ns, f = redGlowWorld()
    T.eq(DUI:Get("UnitFrames", "player.threatGlow"), false, "frame glow off")
    T.eq(DUI:Get("UnitFrames", "player.threatRingGlow"), false, "portrait glow off")
    fight(true)
    local s = DUI.Style.GetShell(f)
    T.rgb(rgbOf(s.glow.wide.LEFT), TEAL, "the frame's glow keeps its color")
    T.truthy(ringLight(ns, f):IsShown(), "the portrait glows")
    T.rgb(rgbOf(ringLight(ns, f)), TEAL, "in its own color")
    T.eq(#stub.errors, 0)
end)

for _, case in ipairs({
    { "set into the frame", {} },
    { "detached", { portraitAt = "free" } },
    { "classic ring", { portraitLook = "classic" } },
}) do
    T.test("Red portrait glow in combat, " .. case[1] .. ": only the portrait's glow turns red, the frame stays as it is", function()
        local set = { threatRingGlow = true, showThreat = false }
        for k, v in pairs(case[2]) do set[k] = v end
        local DUI, ns, f = redGlowWorld(set)
        local red = ns.UF.THREAT_COLORS.aggro
        local s = DUI.Style.GetShell(f)
        local light = ringLight(ns, f)
        T.truthy(light:IsShown(), "the portrait glows")
        T.rgb(rgbOf(light), TEAL, "its own color out of a fight")
        fight(true)
        T.rgb(rgbOf(ringLight(ns, f)), red, "red in the fight")
        T.rgb(rgbOf(ringOutline(ns, f)), red, "the glow lights the ring, so it turns red with it")
        T.rgb(rgbOf(s.glow.wide.LEFT), TEAL, "the frame's glow keeps its color")
        T.isnil(s.opts.borderColor, "the frame's outline stays normal")
        T.rgb(rgbOf(s.border.LEFT), TEAL, "still lit by its own glow")
        fight(false)
        T.rgb(rgbOf(ringLight(ns, f)), TEAL, "back after the fight")
        T.eq(#stub.errors, 0)
    end)
end

T.test("Red frame glow in combat: the frame's glow and its name tab's turn red, the portrait's stays", function()
    local DUI, ns, f = redGlowWorld({ threatGlow = true, showThreat = false })
    local red = ns.UF.THREAT_COLORS.aggro
    local s = DUI.Style.GetShell(f)
    local ts = f.tab and f.tab:IsShown() and DUI.Style.GetShell(f.tab)
    T.truthy(ts and ts.glow and ts.glow.on, "the name tab glows")
    fight(true)
    T.rgb(rgbOf(s.glow.wide.LEFT), red, "the frame's glow is red")
    T.rgb(rgbOf(ts.glow.wide.LEFT), red, "the tab's too")
    T.rgb(rgbOf(s.border.LEFT), red, "the glow lights the outline, so it turns red with it")
    T.rgb(rgbOf(ts.border.LEFT), red, "the tab's outline too")
    T.rgb(rgbOf(ringLight(ns, f)), TEAL, "the portrait's keeps its color")
    fight(false)
    T.rgb(rgbOf(s.glow.wide.LEFT), TEAL, "back after the fight")
    T.rgb(rgbOf(ts.glow.wide.LEFT), TEAL, "the tab's too")
    T.eq(#stub.errors, 0)
end)

for _, case in ipairs({ { "set into the frame", {} }, { "detached", { portraitAt = "free" } }, { "classic ring", { portraitLook = "classic" } } }) do
    T.test("Red glow in combat with Light the border off, portrait " .. case[1] .. ": only the light turns red, every outline keeps its color", function()
        local set = { threatGlow = true, threatRingGlow = true, showThreat = false }
        for k, v in pairs(case[2]) do set[k] = v end
        local DUI, ns, f = redGlowWorld(set)
        DUI:Set("general", "glowLit", false)
        stub.RunTimers()
        ns.UF.UpdateAll(f, true)
        local red = ns.UF.THREAT_COLORS.aggro
        local s = DUI.Style.GetShell(f)
        local outline = rgbOf(s.border.LEFT)
        fight(true)
        T.rgb(rgbOf(s.glow.wide.LEFT), red, "the frame's light is red")
        T.rgb(rgbOf(ringLight(ns, f)), red, "the portrait's light is red")
        T.rgb(rgbOf(s.border.LEFT), outline, "the outline keeps its own color")
        local ring = rgbOf(ringOutline(ns, f))
        T.falsy(math.abs(ring[1] - red[1]) < 0.01 and math.abs(ring[2] - red[2]) < 0.01, "the ring isn't red")
        fight(false)
        T.rgb(rgbOf(s.glow.wide.LEFT), TEAL, "back after the fight")
        T.rgb(rgbOf(ringOutline(ns, f)), ring, "the ring looks the same as in the fight")
        T.eq(#stub.errors, 0)
    end)
end

T.test("Red glow in combat: turned on or off mid-fight, it shows once the fight ends; with the outline on too, all three are red", function()
    local DUI, ns, f = redGlowWorld()
    local red = ns.UF.THREAT_COLORS.aggro
    local s = DUI.Style.GetShell(f)
    fight(true)
    DUI:Set("UnitFrames", "player.threatGlow", true)
    DUI:Set("UnitFrames", "player.threatRingGlow", true)
    stub.RunTimers()
    fight(false)
    T.rgb(rgbOf(s.glow.wide.LEFT), TEAL, "out of the fight, its own color")
    fight(true)
    T.rgb(rgbOf(s.glow.wide.LEFT), red, "the next fight: red")
    T.rgb(rgbOf(ringLight(ns, f)), red, "the portrait's too")
    T.rgb(rgbOf(s.border.LEFT), red, "the outline, from Red ring in combat")
    DUI:Set("UnitFrames", "player.threatGlow", false)
    stub.RunTimers()
    fight(false)
    fight(true)
    T.rgb(rgbOf(s.glow.wide.LEFT), TEAL, "switched off: its own color in the next fight")
    T.rgb(rgbOf(ringLight(ns, f)), red, "the portrait's still red")
    T.eq(#stub.errors, 0)
end)

-- Ignite: the red runs out from the portrait along the glow like a lit fuse,
-- and cools back to it after the fight. Copies of the glow's rings, masked to
-- each side of a moving front, draw it; the shell's own rings wait hidden.
local function front(s)
    local m = s.fuse.behind
    local _, _, _, x = m:GetPoint(1)
    local _, _, _, x2 = m:GetPoint(2)
    return (x + x2) / 2
end

local function near(a, b) return math.abs(a[1] - b[1]) < 0.01 and math.abs(a[2] - b[2]) < 0.01 and math.abs(a[3] - b[3]) < 0.01 end

T.test("Ignite: a fight's red runs from the portrait along the frame's glow, a spark at its front, then rests red", function()
    local DUI, ns, f = redGlowWorld({ threatGlow = true, showThreat = false })
    local red = ns.UF.THREAT_COLORS.aggro
    local s = DUI.Style.GetShell(f)
    local w = DaylightUI.ShellGlow.Width(s)
    fight(true, 0)
    T.truthy(s.fuse and s.fuse.on, "a fuse runs")
    T.falsy(s.glow.wide.LEFT:IsShown(), "the glow's own ring waits hidden")
    T.truthy(s.fuse.newWide.LEFT:IsShown() and s.fuse.oldWide.LEFT:IsShown(), "its copies draw it")
    T.rgb(rgbOf(s.fuse.newWide.LEFT), red, "red behind the front")
    T.rgb(rgbOf(s.fuse.oldWide.LEFT), TEAL, "its own color ahead")
    local x0 = front(s)
    T.truthy(x0 > 0 and x0 < w * 0.2, "it starts at the portrait")
    play(0.1)
    local x1 = front(s)
    T.truthy(x1 > x0 + w * 0.3, "it runs along quickly")
    local _, spark = rgbOf(s.fuse.spark.TOP)
    T.truthy(spark > 0, "a spark lights its front")
    T.truthy(x1 < w, "still on its way")
    local border = rgbOf(s.border.LEFT)
    T.falsy(near(border, red) and near(border, TEAL), "the lit outline is catching too")
    play(0.3)
    T.truthy(front(s) >= w, "it reaches past the far end")
    play()
    T.falsy(s.fuse.on, "the fuse is done")
    T.truthy(s.glow.wide.LEFT:IsShown(), "the glow's own ring is back")
    T.falsy(s.fuse.newWide.LEFT:IsShown() or s.fuse.spark.TOP:IsShown(), "the copies are gone")
    T.rgb(rgbOf(s.glow.wide.LEFT), red, "red at rest")
    T.rgb(rgbOf(s.border.LEFT), red, "the lit outline too")
    T.isnil(s.opts.litOver, "nothing left part way")
    T.eq(#stub.errors, 0)
end)

T.test("Ignite: after the fight the red cools from the far end back to the portrait", function()
    local DUI, ns, f = redGlowWorld({ threatGlow = true, showThreat = false })
    local red = ns.UF.THREAT_COLORS.aggro
    local s = DUI.Style.GetShell(f)
    local w = DaylightUI.ShellGlow.Width(s)
    fight(true)
    fight(false, 0)
    T.truthy(s.fuse.on, "a fuse runs back")
    T.rgb(rgbOf(s.fuse.newWide.LEFT), red, "red behind the front")
    T.rgb(rgbOf(s.fuse.oldWide.LEFT), TEAL, "its own color where it has cooled")
    local x0 = front(s)
    T.truthy(x0 >= w, "it starts at the far end")
    play(0.2)
    local x1 = front(s)
    T.truthy(x1 < x0 and x1 > 0, "it moves back toward the portrait")
    play()
    T.falsy(s.fuse.on, "done")
    T.rgb(rgbOf(s.glow.wide.LEFT), TEAL, "its own color at rest")
    T.rgb(rgbOf(s.border.LEFT), TEAL, "the outline too")
    T.eq(#stub.errors, 0)
end)

T.test("Ignite: a fight that ends while the red is still running cools from where it got to", function()
    local DUI, ns, f = redGlowWorld({ threatGlow = true, showThreat = false })
    local s = DUI.Style.GetShell(f)
    local w = DaylightUI.ShellGlow.Width(s)
    fight(true, 0.05)
    local x = front(s)
    T.truthy(x < w, "part way")
    fight(false, 0)
    T.truthy(math.abs(front(s) - x) < 1, "the cooling starts where the red was, no jump")
    play()
    T.rgb(rgbOf(s.glow.wide.LEFT), TEAL, "its own color at rest")
    fight(true, 0)
    fight(false, 0)
    fight(true)
    T.rgb(rgbOf(s.glow.wide.LEFT), ns.UF.THREAT_COLORS.aggro, "in and out at once still rests on the last")
    T.falsy(s.fuse.on)
    T.eq(#stub.errors, 0)
end)

T.test("Ignite: threat updates and a new layout while it runs change nothing it ends on", function()
    local DUI, ns, f = redGlowWorld({ threatGlow = true, threatRingGlow = true, showThreat = false })
    local red = ns.UF.THREAT_COLORS.aggro
    local s = DUI.Style.GetShell(f)
    fight(true, 0.05)
    local x = front(s)
    ns.UF.ApplyThreat(f, "aggro")
    ns.UF.ApplyThreat(f, "aggro")
    T.truthy(s.fuse.on and front(s) == x, "a repeat of the same color leaves the run alone")
    ns.UF.UpdateAll(f, true)
    play(1 / 60)
    T.falsy(s.glow.wide.LEFT:IsShown(), "a layout's ring is hidden again at the next step: the copies draw it")
    play()
    T.truthy(s.glow.wide.LEFT:IsShown(), "the glow's own ring back at the end")
    T.rgb(rgbOf(s.glow.wide.LEFT), red)
    T.rgb(rgbOf(ringLight(ns, f)), red)
    for _, k in ipairs({ "newWide", "oldWide", "spark" }) do
        for _, tex in pairs(s.fuse[k]) do T.falsy(tex:IsShown(), k .. " hidden") end
    end
    T.eq(#stub.errors, 0)
end)

T.test("Ignite with Light the border off: only the light runs, the outline never changes", function()
    local DUI, ns, f = redGlowWorld({ threatGlow = true, threatRingGlow = true, showThreat = false })
    DUI:Set("general", "glowLit", false)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    local red = ns.UF.THREAT_COLORS.aggro
    local s = DUI.Style.GetShell(f)
    local outline = rgbOf(s.border.LEFT)
    fight(true, 0)
    T.truthy(s.fuse and s.fuse.on, "the light still runs")
    for _ = 1, 6 do
        play(0.05)
        T.rgb(rgbOf(s.border.LEFT), outline, "the outline keeps its color all the way")
    end
    play()
    T.rgb(rgbOf(s.glow.wide.LEFT), red, "the light rests red")
    fight(false, 0.1)
    T.rgb(rgbOf(s.border.LEFT), outline, "and on the way back")
    play()
    T.rgb(rgbOf(s.glow.wide.LEFT), TEAL)
    T.eq(#stub.errors, 0)
end)

for _, case in ipairs({ { "set into the frame", {} }, { "detached", { portraitAt = "free" } }, { "classic ring", { portraitLook = "classic" } } }) do
    T.test("Ignite, portrait " .. case[1] .. ": the portrait's glow catches first and cools last", function()
        local set = { threatRingGlow = true, showThreat = false }
        for k, v in pairs(case[2]) do set[k] = v end
        local DUI, ns, f = redGlowWorld(set)
        local red = ns.UF.THREAT_COLORS.aggro
        fight(true, 0)
        T.rgb(rgbOf(ringLight(ns, f)), TEAL, "not yet: the spark is just leaving it")
        play(0.1)
        T.rgb(rgbOf(ringLight(ns, f)), red, "lit as the front passes")
        play()
        fight(false, 0.15)
        T.rgb(rgbOf(ringLight(ns, f)), red, "still red while the far end cools")
        play()
        T.rgb(rgbOf(ringLight(ns, f)), TEAL, "cooled last")
        T.eq(#stub.errors, 0)
    end)
end

T.test("Ignite with motion off: the glows swap at once", function()
    local DUI, ns, f = redGlowWorld({ threatGlow = true, threatRingGlow = true, showThreat = false })
    DUI:Set("general", "motion", false)
    stub.RunTimers()
    local red = ns.UF.THREAT_COLORS.aggro
    local s = DUI.Style.GetShell(f)
    fight(true, 0)
    T.falsy(s.fuse and s.fuse.on, "no fuse")
    T.truthy(s.glow.wide.LEFT:IsShown())
    T.rgb(rgbOf(s.glow.wide.LEFT), red, "red at once")
    T.rgb(rgbOf(ringLight(ns, f)), red, "the portrait's too")
    fight(false, 0)
    T.rgb(rgbOf(s.glow.wide.LEFT), TEAL, "back at once")
    T.eq(#stub.errors, 0)
end)

local ABW = require("abworld")
local SHAPES = { "circle", "diamond", "hexagon", "octagon", "shield" }

T.test("shaped buttons: the shape's border and shadow sweep the glow's two colors; off, or the bar's Border glow Off, it is black at the shadow's opacity as before", function()
    local DUI = stub.Load({ actionbars = true, before = function() ABW.world() end })
    twoColorAccent(DUI)
    local Skin = stub.actionbars.Skin
    local b = _G.DaylightUIBar1Button2
    local parts = Skin.GetParts(b)
    for _, shape in ipairs(SHAPES) do
        DUI:Set("ActionBars", "look.shape", shape)
        glowOn(DUI, "off")
        local c, a = rgbOf(parts.shapeShadow)
        T.rgb(c, { 0, 0, 0 }, shape .. ": black")
        T.near(a, DUI:Get("general", "shadowAlpha"), 1e-6, shape .. ": the shadow's opacity")
        T.isnil(parts.shapeShadow.__gradient)
        local w0 = parts.shapeShadow:GetWidth()
        glowOn(DUI, "soft")
        local gr = parts.shapeShadow.__gradient
        T.truthy(gr, shape .. ": swept")
        T.rgb({ gr[2].r, gr[2].g, gr[2].b }, BLUE, shape .. ": left")
        T.rgb({ gr[3].r, gr[3].g, gr[3].b }, PINK, shape .. ": right")
        T.near(gr[2].a, 0.5, 1e-6)
        T.truthy(parts.shapeShadow:GetWidth() >= w0, shape .. ": reaches out")
        local ring = parts.shapeOuter.__gradient
        T.truthy(ring, shape .. ": the border itself is lit")
        T.rgb({ ring[2].r, ring[2].g, ring[2].b }, BLUE, shape .. ": border left")
        T.near(ring[2].a, 1, 1e-6)
        DUI:Set("ActionBars", "barLooks.main.glowPart", "off")
        stub.RunTimers()
        c, a = rgbOf(parts.shapeShadow)
        T.isnil(parts.shapeShadow.__gradient, shape .. ": the bar's own Off: plain")
        T.rgb(c, { 0, 0, 0 })
        T.isnil(parts.shapeOuter.__gradient, shape .. ": its border plain again")
        DUI:Set("ActionBars", "barLooks.main.glowPart", nil)
        stub.RunTimers()
    end
end)

T.test("square buttons: each bar has its own Border glow (Same as General, Off, its own style)", function()
    local DUI = stub.Load({ actionbars = true, before = function() ABW.world() end })
    twoColorAccent(DUI)
    local Skin = stub.actionbars.Skin
    local b, other = _G.DaylightUIBar1Button2, _G.DaylightUIBar2Button2
    local s, so = Skin.GetParts(b).back, Skin.GetParts(other).back
    local plain = rgbOf(s.border.LEFT)
    -- General off, this bar Neon: only this bar glows, at its own size.
    DUI:Set("ActionBars", "barLooks.main.glowPart", "neon")
    DUI:Set("ActionBars", "barLooks.main.glowPx", 20)
    stub.RunTimers()
    T.truthy(s.glow and s.glow.wide.TOP:IsShown(), "the bar's own Neon glows with General off")
    local _, _, _, _, up = s.glow.wide.TOP:GetPoint(2)
    T.near(up, DUI.Pixel.Px(s, 20), 1e-6, "at its own size")
    T.rgb(rgbOf(s.border.LEFT), BLUE, "its border is the light")
    T.falsy(so.glow and so.glow.wide.TOP:IsShown(), "another bar stays plain")
    -- General on, this bar Off: every bar but this one.
    DUI:Set("ActionBars", "barLooks.main.glowPart", "off")
    glowOn(DUI)
    T.falsy(s.glow.wide.TOP:IsShown(), "Off: no glow")
    T.truthy(s.shadow.TOP:IsShown(), "the plain shadow")
    T.rgb(rgbOf(s.border.LEFT), plain, "and the plain border")
    T.truthy(so.glow and so.glow.wide.TOP:IsShown(), "the other bar follows General")
end)

T.test("a bar background with a border wears the glow, and its buttons stay plain", function()
    local DUI = stub.Load({ actionbars = true, before = function() ABW.world() end })
    twoColorAccent(DUI)
    local Skin, Bars = stub.actionbars.Skin, stub.actionbars.Bars
    glowOn(DUI)
    local s = Skin.GetParts(_G.DaylightUIBar1Button2).back
    T.truthy(s.glow and s.glow.wide.TOP:IsShown(), "no background: the buttons glow")
    DUI:Set("ActionBars", "look.back", true)
    stub.RunTimers()
    Bars.PaintBacks()
    local panel = Bars.backs.main and Bars.backs.main.shell
    T.truthy(panel and panel.glow and panel.glow.wide.TOP:IsShown(), "the background glows")
    T.rgb(rgbOf(panel.border.LEFT), BLUE, "its border is the light")
    T.falsy(s.glow.wide.TOP:IsShown(), "the buttons on it stay plain")
    T.truthy(s.shadow.TOP:IsShown())
end)

T.test("aura buttons: a small icon's line is lit, with no halo around it", function()
    local _, ns = stub.Load({ module = true })
    local DUI = DaylightUI
    twoColorAccent(DUI)
    glowOn(DUI)
    local btn = ns.auras.buffs.__groups.buffs.button
    local s = DUI.Style.GetShell(btn)
    T.rgb(rgbOf(s.border.LEFT), BLUE, "a target buff's line, left")
    T.rgb(rgbOf(s.border.RIGHT), PINK, "right")
    T.falsy(s.glow and s.glow.wide, "no halo")
end)

T.test("each unit frame piece has its own Border glow: the body, the portrait's ring, the power bar and the icons", function()
    local DUI, ns = stub.Load({ module = true })
    twoColorAccent(DUI)
    stub.RunTimers()
    local f = player(DUI, ns)
    local body = DUI.Style.GetShell(f)
    local j = ns.Socket.Join(f)
    -- General off: only the ring, by its own menu.
    DUI:Set("UnitFrames", "player.glowPortrait.glowPart", "neon")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(j.glow and j.glow:IsShown(), "the ring's own Neon glows with General off")
    T.falsy(body.glow and body.glow.on, "the body stays plain")
    -- General on, the ring Off: the body glows, the ring doesn't.
    DUI:Set("UnitFrames", "player.glowPortrait.glowPart", "off")
    glowOn(DUI)
    ns.UF.UpdateAll(f, true)
    T.truthy(body.glow and body.glow.wide.TOP:IsShown(), "the body follows General")
    T.falsy(j.glow:IsShown(), "the ring's own Off keeps it plain")
    T.truthy(j.shadow:IsShown(), "with its shadow")
    -- The body Off, everything else following General.
    DUI:Set("UnitFrames", "player.glowPortrait.glowPart", "general")
    DUI:Set("UnitFrames", "player.shell.glowPart", "off")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.falsy(body.glow.wide.TOP:IsShown(), "the body's own Off")
    T.truthy(j.glow:IsShown(), "the ring still follows General")
    -- The power bar on its own.
    DUI:Set("UnitFrames", "player.powerAt", "free")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    local ps = DUI.Style.GetShell(f.freePower)
    T.truthy(ps and ps.glow and ps.glow.wide.TOP:IsShown(), "a power bar on its own follows General")
    DUI:Set("UnitFrames", "player.glowPower.glowPart", "off")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.falsy(ps.glow.wide.TOP:IsShown(), "and its own Off keeps it plain")
    -- The icons.
    local btn = ns.auras.buffs.__groups.buffs.button
    local s = DUI.Style.GetShell(btn)
    T.rgb(rgbOf(s.border.LEFT), BLUE, "a target buff's line is lit")
    DUI:Set("UnitFrames", "targetAuras.iconBorder.glowPart", "off")
    stub.RunTimers()
    T.rgb(rgbOf(s.border.LEFT), DUI.Style.BORDER, "the icons' own Off: the plain line")
end)

T.test("a glow slider held down doesn't lay out the aura buttons at every step", function()
    local _, ns = stub.Load({ module = true })
    local DUI = DaylightUI
    twoColorAccent(DUI)
    glowOn(DUI)
    local Style = DUI.Style
    local s = Style.GetShell(ns.auras.buffs.__groups.buffs.button)
    local real, laid = Style.LayoutShell, 0
    Style.LayoutShell = function(sh, ...)
        if sh == s then laid = laid + 1 end
        return real(sh, ...)
    end
    -- General's Glow size, dragged across its whole range.
    DUI.Options.sliderHeld = true
    for px = 2, 32 do DUI:Set("general", "glowPx", px) end
    T.eq(laid, 0, "General's Glow size: nothing at each step")
    stub.RunTimers()
    T.eq(laid, 0, "nor while it's still held")
    DUI.Options.sliderHeld = false
    DUI.FlushHeldStyle()
    stub.RunTimers()
    T.eq(laid, 1, "once, when it's let go")
    -- Another part's slider is not the icons' business.
    DUI:Set("UnitFrames", "player.shell.glowPart", "neon")
    stub.RunTimers()
    laid = 0
    DUI.Options.sliderHeld = true
    for px = 2, 32 do DUI:Set("UnitFrames", "player.shell.glowPx", px) end
    for a = 1, 19 do DUI:Set("UnitFrames", "player.shell.glowAlpha", a / 20) end
    DUI.Options.sliderHeld = false
    DUI.FlushHeldStyle()
    stub.RunTimers()
    T.eq(laid, 0, "the frame's own Glow size and strength never touch the icons")
    -- A change that is theirs still reaches them.
    DUI:Set("general", "glow", "off")
    stub.RunTimers()
    T.rgb(rgbOf(s.border.LEFT), Style.BORDER, "the glow switched off: the plain line")
    Style.LayoutShell = real
end)

-- A pair as the glow draws it: its dark end lifted toward the light one.
local function liftedPair(DUI, key)
    local lo, hi = DUI.Gradients.RGB(key)
    local k = DUI.Style.CLASS_LIFT
    return { lo[1] + (hi[1] - lo[1]) * k, lo[2] + (hi[2] - lo[2]) * k, lo[3] + (hi[3] - lo[3]) * k }, hi
end

T.test("Glow color, the unit's class or reaction: the target and its portrait glow in the target's own pair, and follow a new target", function()
    local DUI, ns = stub.Load({ module = true })
    stub.units.target = { name = "Defias Thug", health = 640, maxHealth = 1000, reaction = 2, level = 20,
                          power = 40, maxPower = 100 }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    for _, part in ipairs({ "shell", "glowPortrait" }) do
        DUI:Set("UnitFrames", "target." .. part .. ".glowPart", "neon")
        DUI:Set("UnitFrames", "target." .. part .. ".glowColor", "unit")
    end
    stub.RunTimers()
    local f = ns.frames.target
    ns.UF.UpdateAll(f, true)
    local s = DUI.Style.GetShell(f)
    local j = ns.Socket.Join(f)
    T.truthy(j, "the target's portrait is set into its frame")
    -- A hostile mob: the hostile pair, left end to right end.
    local lo, hi = liftedPair(DUI, "HOSTILE")
    T.truthy(s.glow and s.glow.on, "the target's body glows with General off")
    T.rgb(rgbOf(s.border.LEFT), lo, "hostile: the left end")
    T.rgb(rgbOf(s.border.RIGHT), hi, "the right end")
    T.rgb(rgbOf(s.glow.wide.LEFT), lo, "the light around it too")
    T.truthy(j.glow:IsShown(), "the ring glows")
    T.rgb(rgbOf(j.glow), j.side == "right" and hi or lo, "the ring in its end of the same pair")
    T.rgb(rgbOf(j.outline), j.side == "right" and hi or lo, "the ring itself")
    -- Nothing else glows.
    local ps = DUI.Style.GetShell(ns.frames.player)
    T.falsy(ps.glow and ps.glow.on, "the player's frame stays plain")
    -- A new target, a mage: her class pair, with nothing laid out again.
    stub.units.target = { name = "Jaina", class = "MAGE", isPlayer = true, health = 900, maxHealth = 1000, reaction = 5,
                          level = 20, power = 80, maxPower = 100 }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.RunTimers()
    lo, hi = liftedPair(DUI, "MAGE")
    T.rgb(rgbOf(s.border.LEFT), lo, "a mage: the left end")
    T.rgb(rgbOf(s.border.RIGHT), hi, "the right end")
    T.rgb(rgbOf(s.glow.wide.RIGHT), hi, "the light around it")
    T.rgb(rgbOf(j.glow), j.side == "right" and hi or lo, "the ring follows")
    -- In a fight too: the colors are painted, nothing protected moves.
    stub.EnterCombat()
    stub.units.target = { name = "Defias Thug", health = 640, maxHealth = 1000, reaction = 2, level = 20,
                          power = 40, maxPower = 100 }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    lo, hi = liftedPair(DUI, "HOSTILE")
    T.rgb(rgbOf(s.border.LEFT), lo, "swapped in a fight: at once")
    T.rgb(rgbOf(j.glow), j.side == "right" and hi or lo, "the ring too")
    T.eq(#stub.errors, 0)
end)

T.test("Glow color, the unit's class or reaction: a class the game hides glows in the accent", function()
    local DUI, ns = stub.Load({ module = true })
    twoColorAccent(DUI)
    DUI:Set("UnitFrames", "target.shell.glowPart", "soft")
    DUI:Set("UnitFrames", "target.shell.glowColor", "unit")
    stub.RunTimers()
    stub.SetRestriction("PvPMatch", true)
    stub.units.target = { name = "Enemy", class = "MAGE", isPlayer = true, health = 900, maxHealth = 1000, reaction = 2,
                          level = 20, power = 80, maxPower = 100, classHidden = true }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local s = DUI.Style.GetShell(ns.frames.target)
    T.eq(ns.UF.GradientKey(ns.frames.target), "FALLBACK", "the class can't be read")
    T.truthy(s.glow and s.glow.on, "it still glows")
    T.rgb(rgbOf(s.border.LEFT), BLUE, "in the accent: its left end")
    T.rgb(rgbOf(s.border.RIGHT), PINK, "its right end")
    T.eq(#stub.errors, 0)
end)

T.test("the Cooldown Manager's own Border glow reaches its bars as well as its icons", function()
    local LW = require("cdmlayoutworld")
    local DUI, AB, ess, bars = LW.rowsWorld()
    twoColorAccent(DUI)
    glowOn(DUI, "neon")
    local CD = AB.Cooldowns
    local icon, bar = CD.Parts(ess[1]).shell, CD.Parts(bars[1]).barShell
    T.truthy(icon.glow and icon.glow.on, "an icon glows with General")
    T.truthy(bar.glow and bar.glow.on, "a bar's border too")
    DUI:Set("ActionBars", "barLooks.cdm.glowPart", "off")
    stub.RunTimers()
    T.falsy(icon.glow.on, "Off: the icon goes plain")
    T.falsy(bar.glow.on, "and the bar's border")
    T.falsy(bar.glow.wide.TOP:IsShown(), "its light is put away")
    T.rgb(rgbOf(bar.border.LEFT), DUI.Style.BORDER, "its line is the plain border again")
    DUI:Set("ActionBars", "barLooks.cdm.glowPart", nil)
    stub.RunTimers()
    T.truthy(icon.glow.on, "following General again: the icon")
    T.truthy(bar.glow.on, "and the bar")
    T.eq(#stub.errors, 0)
end)

-- Light the border off (General > Appearance > Border glow): every piece that
-- draws its own border keeps that border as it is with no glow, and its light
-- still glows around it.
local function sameColor(tex, c, a, what)
    local got, ga = rgbOf(tex)
    T.rgb(got, c, what)
    T.near(ga, a, 1e-6, what .. ": strength")
end

T.test("Light the border off, ring: a portrait set into its frame keeps the frame's border color, and its light glows", function()
    local DUI, ns = stub.Load({ module = true })
    twoColorAccent(DUI)
    stub.RunTimers()
    local f = player(DUI, ns)
    local j = ns.Socket.Join(f)
    local outline, outlineA = rgbOf(j.outline)
    local band, bandA = rgbOf(j.band)
    local gap, gapA = rgbOf(f.socket.gap)
    DUI:Set("general", "glowLit", false)
    glowOn(DUI)
    ns.UF.UpdateAll(f, true)
    T.truthy(j.glow and j.glow:IsShown(), "the ring glows")
    local c, a = rgbOf(j.glow)
    T.rgb(c, BLUE, "in the glow's color"); T.near(a, 0.5, 1e-6)
    sameColor(j.outline, outline, outlineA, "the ring's outline as with no glow")
    sameColor(j.band, band, bandA, "its band")
    sameColor(f.socket.gap, gap, gapA, "its border inside the bar")
    T.falsy(j.litNow, "not lit")
    DUI:Set("general", "glowLit", true)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.rgb(rgbOf(j.outline), BLUE, "on again: the ring itself is lit")
    T.rgb(rgbOf(f.socket.gap), BLUE, "and its border inside the bar")
end)

T.test("Light the border off, ring: a detached portrait's ring and the classic ring keep their own colors", function()
    local DUI, ns = stub.Load({ module = true })
    -- A player to draw: a frame with no unit never paints its ring.
    stub.SetUnits({ player = { name = "Me", class = "WARRIOR", isPlayer = true, health = 10, maxHealth = 10 } })
    twoColorAccent(DUI)
    local f = player(DUI, ns)
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    local own = f.portrait.own
    local outline, outlineA = rgbOf(own.outline)
    local outlineSweep = own.outline.__gradient
    DUI:Set("general", "glowLit", false)
    glowOn(DUI)
    ns.UF.UpdateAll(f, true)
    T.truthy(own.glow and own.glow:IsShown(), "its own ring glows")
    T.truthy(own.glow.__gradient, "a ring on its own sweeps its light")
    sameColor(own.outline, outline, outlineA, "detached: the ring as with no glow")
    T.eq(own.outline.__gradient ~= nil, outlineSweep ~= nil, "detached: no sweep added to the ring")
    -- The classic ring.
    glowOn(DUI, "off")
    DUI:Set("UnitFrames", "player.portraitAt", nil)
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    local p = f.portrait
    local ring, ringA = rgbOf(p.ring)
    local art, sweep = p.ring.__texture, p.ring.__gradient
    glowOn(DUI)
    ns.UF.UpdateAll(f, true)
    local gr = p.shadow.__gradient
    T.truthy(gr, "classic: its light sweeps the two colors")
    T.rgb({ gr[2].r, gr[2].g, gr[2].b }, BLUE, "left"); T.near(gr[2].a, 0.5, 1e-6)
    T.rgb({ gr[3].r, gr[3].g, gr[3].b }, PINK, "right")
    sameColor(p.ring, ring, ringA, "classic: the ring as with no glow")
    T.eq(p.ring.__texture, art, "classic: the ring's own art")
    T.eq(p.ring.__gradient ~= nil, sweep ~= nil, "classic: the ring's own fill, swept or not")
    if sweep then T.near(p.ring.__gradient[2].r, sweep[2].r, 1e-6, "classic: the same sweep") end
    DUI:Set("general", "glowLit", true)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    local lit = p.ring.__gradient
    T.truthy(lit, "on again: the ring itself is lit")
    T.rgb({ lit[2].r, lit[2].g, lit[2].b }, BLUE)
end)

T.test("Light the border off, shaped buttons: the shape's border keeps its color and its light sweeps the glow's", function()
    local DUI = stub.Load({ actionbars = true, before = function() ABW.world() end })
    twoColorAccent(DUI)
    local Skin = stub.actionbars.Skin
    local parts = Skin.GetParts(_G.DaylightUIBar1Button2)
    for _, shape in ipairs(SHAPES) do
        DUI:Set("ActionBars", "look.shape", shape)
        DUI:Set("general", "glowLit", true)
        glowOn(DUI, "off")
        local outer, outerA = rgbOf(parts.shapeOuter)
        local band, bandA = rgbOf(parts.shapeBand)
        DUI:Set("general", "glowLit", false)
        glowOn(DUI, "soft")
        local gr = parts.shapeShadow.__gradient
        T.truthy(gr, shape .. ": its light is swept")
        T.rgb({ gr[2].r, gr[2].g, gr[2].b }, BLUE, shape .. ": left")
        T.isnil(parts.shapeOuter.__gradient, shape .. ": the border isn't lit")
        sameColor(parts.shapeOuter, outer, outerA, shape .. ": the border as with no glow")
        T.isnil(parts.shapeBand.__gradient, shape .. ": nor its band")
        sameColor(parts.shapeBand, band, bandA, shape .. ": the band as with no glow")
    end
end)

T.test("Light the border off, aura buttons: a small icon's line goes plain and lights again with the switch", function()
    local _, ns = stub.Load({ module = true })
    local DUI = DaylightUI
    twoColorAccent(DUI)
    stub.RunTimers()
    local btn = ns.auras.buffs.__groups.buffs.button
    local s = DUI.Style.GetShell(btn)
    local plain = rgbOf(s.border.LEFT)
    glowOn(DUI)
    T.rgb(rgbOf(s.border.LEFT), BLUE, "on: a target buff's line is lit")
    DUI:Set("general", "glowLit", false)
    stub.RunTimers()
    T.rgb(rgbOf(s.border.LEFT), plain, "off: plain, left")
    T.rgb(rgbOf(s.border.RIGHT), plain, "off: plain, right")
    DUI:Set("general", "glowLit", true)
    stub.RunTimers()
    T.rgb(rgbOf(s.border.RIGHT), PINK, "on again: lit")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
