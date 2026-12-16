local stub = require("stub")

-- The border glow (ShellGlow.lua): a soft or neon light around every shell,
-- placed exactly where the shadow is, with its own reach, colors and blend.

local KEYS = { "TOP", "BOTTOM", "LEFT", "RIGHT", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }

-- Eight bare textures, keyed like a shell's shadow.
local function bareSet(s)
    local set = {}
    for _, k in ipairs(KEYS) do set[k] = s:CreateTexture(nil, "BACKGROUND", nil, -8) end
    return set
end

local function points(t)
    local out = {}
    for i = 1, t:GetNumPoints() do
        local p, rel, rp, x, y = t:GetPoint(i)
        out[i] = { p, rel, rp, x, y }
    end
    return out
end

local function samePlace(a, b, what)
    local pa, pb = points(a), points(b)
    T.eq(#pa, #pb, what .. ": point count")
    for i = 1, #pa do
        T.eq(pa[i][1], pb[i][1], what .. ": point " .. i)
        T.eq(pa[i][3], pb[i][3], what .. ": relative point " .. i)
        T.near(pa[i][4], pb[i][4], nil, what .. ": x " .. i)
        T.near(pa[i][5], pb[i][5], nil, what .. ": y " .. i)
    end
    T.eq(a:IsShown(), b:IsShown(), what .. ": shown")
    T.deq(a.__vertexOffsets, b.__vertexOffsets, what .. ": shear")
end

-- A ring placed with the shadow's own reach lands exactly on the shadow.
local function checkLikeShadow(DUI, s, what)
    local Style = DUI.Style
    local set = bareSet(s)
    local S = DUI.Pixel.Px(s, s.opts.shadowPx)
    Style.PlaceSoftRing(s, set, S, s.geo, Style.SHELL_ART.HALO)
    for _, k in ipairs(KEYS) do samePlace(set[k], s.shadow[k], what .. " " .. k) end
    return set
end

T.test("placement: a second ring with its own reach follows the curve, an angled end, a seam and a joined top like the shadow", function()
    local DUI = stub.Load()
    local Style = DUI.Style
    DUI:Set("general", "cornerPx", 12)
    stub.RunTimers()

    local function frame(w, h)
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(w or 200, h or 40)
        f:SetPoint("CENTER")
        return f
    end

    -- Round corners.
    local f = frame()
    local s = Style.Shell(f, { shadowPx = 10 })
    local set = checkLikeShadow(DUI, s, "round")
    T.truthy(set.TOPLEFT.__texture:find("halo%-round%-%d%.png$"), "round corners take the halo's round art")

    -- Square corners.
    local sq = Style.Shell(frame(), { shadowPx = 10, cornerPx = 0 })
    set = checkLikeShadow(DUI, sq, "square")
    -- Its solid core matches border / (border + reach), like a round one's:
    -- the glow reaches many times the border, and a bigger core showed as a
    -- bright spot past each sharp corner.
    local function coreFor(T, S) return math.floor(10 * T / (T + S) + 0.5) end
    local bpx = DUI.Pixel.Px(sq, DUI:Get("general", "borderPx"))
    T.eq(set.TOPLEFT.__texture, DUI.MEDIA .. "halo-round-" .. coreFor(bpx, DUI.Pixel.Px(sq, 10)) .. ".png",
        "square corners take the halo art with the matching core")
    local long = bareSet(sq)
    local S = DUI.Pixel.Px(sq, 22)
    Style.PlaceSoftRing(sq, long, S, sq.geo, Style.SHELL_ART.HALO)
    T.eq(long.TOPLEFT.__texture, DUI.MEDIA .. "halo-round-" .. coreFor(bpx, S) .. ".png", "a long reach: a small core")
    T.truthy(coreFor(bpx, S) < coreFor(bpx, DUI.Pixel.Px(sq, 10)), "a longer reach takes a smaller core")

    -- An angled end.
    local fa = frame()
    local sa = Style.Shell(fa, { shadowPx = 10 })
    Style.Slant(fa, "right", 12)
    checkLikeShadow(DUI, sa, "angled")

    -- An angled end leaning under.
    local fu = frame()
    local su = Style.Shell(fu, { shadowPx = 10 })
    Style.Slant(fu, "both", 12, nil, "right")
    checkLikeShadow(DUI, su, "under")

    -- A seam.
    local fs = frame()
    local ss = Style.Shell(fs, { shadowPx = 10 })
    Style.Seams(fs, true, false)
    set = checkLikeShadow(DUI, ss, "seam")
    T.falsy(set.TOP:IsShown(), "no light on a seam")

    -- A joined top (continuing another frame's angle).
    local top = frame(200, 40)
    Style.Shell(top, { shadowPx = 10 })
    Style.Slant(top, "right", 12)
    local fj = frame(200, 20)
    fj:SetPoint("TOP", top, "BOTTOM")
    local sj = Style.Shell(fj, { shadowPx = 10 })
    Style.Slant(fj, "right", 12, { frame = top, height = 60 })
    set = checkLikeShadow(DUI, sj, "joined")
    T.falsy(set.TOP:IsShown(), "no light along a joined top")
end)

-- A two-color custom gradient accent: blue on the left, pink on the right.
local BLUE, PINK = { 0.184, 0.420, 1.000 }, { 1.000, 0.227, 0.549 }
local function twoColorAccent(DUI)
    DUI:Set("general", "accent", "customGradient")
    DUI:Set("general", "accentGradient.count", 2)
    DUI:Set("general", "accentGradient.c1", { BLUE[1], BLUE[2], BLUE[3] })
    DUI:Set("general", "accentGradient.c2", { PINK[1], PINK[2], PINK[3] })
end

local function shellOn(opts, w, h)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(w or 200, h or 40)
    f:SetPoint("CENTER")
    return DaylightUI.Style.Shell(f, opts), f
end

local function rgbOf(tex)
    local r, g, b, a = tex:GetVertexColor()
    return { r, g, b }, a
end
local function gradOf(tex)
    local gr = tex.__gradient
    if not gr then return nil end
    return { gr[2].r, gr[2].g, gr[2].b }, { gr[3].r, gr[3].g, gr[3].b }, gr[2].a, gr[1]
end
-- How far a top-edge piece reaches up past the frame (its second point's y).
local function reach(tex)
    local _, _, _, _, y = tex:GetPoint(2)
    return y
end
local function anyShown(set)
    if not set then return false end
    for _, t in pairs(set) do if t:IsShown() then return true end end
    return false
end
local function glowOn(DUI, style)
    DUI:Set("general", "glow", style or "soft")
    stub.RunTimers()
end

T.test("soft: one 8 px halo at 50%, shadow hidden, nothing else added", function()
    local DUI = stub.Load()
    twoColorAccent(DUI)
    DUI:Set("general", "borderColor", "accent")
    glowOn(DUI, "soft")
    local s = shellOn()
    local u = DUI.Pixel.Px(s, 1)
    T.truthy(s.glow and s.glow.wide, "a ring is made")
    T.near(reach(s.glow.wide.TOP), 8 * u, nil, "reaches 8 px")
    local lo, hi, a = gradOf(s.glow.wide.TOP)
    T.rgb(lo, BLUE, "top's left end")
    T.rgb(hi, PINK, "top's right end")
    T.near(a, 0.5, 1e-6, "50%")
    T.eq(s.glow.wide.TOP.__texture, DUI.MEDIA .. "halo-edge.png", "the halo strip")
    T.falsy(anyShown(s.shadow), "the shadow steps aside")
    T.falsy(anyShown(s.glow.tight), "no tight halo")
    T.falsy(anyShown(s.glow.core), "no core line")
    T.eq(s.glow.wide.TOP:GetBlendMode(), "BLEND")
end)

T.test("soft: the border itself is the light, in the glow's two colors at full strength", function()
    local DUI = stub.Load()
    twoColorAccent(DUI)
    DUI:Set("general", "borderAlpha", 0.5)
    glowOn(DUI, "soft")
    -- A plain border: the whole outline is lit.
    local s = shellOn({ flat = true })
    T.rgb(rgbOf(s.border.TOPLEFT), BLUE, "top left corner")
    T.rgb(rgbOf(s.border.LEFT), BLUE, "left side")
    T.rgb(rgbOf(s.border.RIGHT), PINK, "right side")
    local lo, hi, a, o = gradOf(s.border.TOP)
    T.eq(o, "HORIZONTAL")
    T.rgb(lo, BLUE, "top runs from the left color"); T.rgb(hi, PINK, "to the right one")
    T.near(a, 1, 1e-6, "full strength, whatever Border opacity says")
    local _, sideA = rgbOf(s.border.LEFT)
    T.near(sideA, 1, 1e-6)
    -- A heavy border: its band is lit too, and the pale line along its top steps aside.
    DUI:Set("general", "borderPx", 6)
    stub.RunTimers()
    local h = shellOn()
    T.truthy(DUI.Style.IsHeavy(h), "a heavy border")
    T.rgb(rgbOf(h.border.LEFT), BLUE, "heavy: outline")
    T.rgb(rgbOf(h.band.LEFT), BLUE, "heavy: band, left")
    T.rgb(rgbOf(h.band.RIGHT), PINK, "heavy: band, right")
    lo, hi = gradOf(h.band.TOP)
    T.rgb(lo, BLUE); T.rgb(hi, PINK)
    T.falsy(h.lit:IsShown(), "no pale line over the light")
    -- One color: no sweep.
    DUI:Set("general", "glowColor", "custom")
    DUI:Set("general", "glowCustom", { 0.2, 0.9, 0.4 })
    stub.RunTimers()
    T.rgb(rgbOf(h.border.TOP), { 0.2, 0.9, 0.4 }, "one color on the top")
    T.rgb(rgbOf(h.band.RIGHT), { 0.2, 0.9, 0.4 })
    -- Off again: the border's own colors, Border opacity and the pale line are back.
    glowOn(DUI, "off")
    T.rgb(rgbOf(h.border.LEFT), DUI.Style.BORDER, "off: the dark outline")
    local _, offA = rgbOf(h.border.LEFT)
    T.near(offA, 0.5, 1e-6, "off: Border opacity again")
    T.rgb(rgbOf(h.band.LEFT), DUI.Style.BAND, "off: the band")
    T.truthy(h.lit:IsShown(), "off: the pale line is back")
end)

T.test("a border that is hidden stays hidden, and a highlight wins over the light", function()
    local DUI = stub.Load()
    twoColorAccent(DUI)
    glowOn(DUI, "soft")
    local none = shellOn({ noBorder = true })
    local _, a = rgbOf(none.border.LEFT)
    T.near(a, 0, 1e-6, "no border, no lit line")
    -- Aggro, a hover, a selection: the highlight color shows, then the light returns.
    local s = shellOn({ flat = true })
    local red = { 0.9, 0.1, 0.1 }
    DUI.Style.SetShellColors(s, red)
    T.rgb(rgbOf(s.border.LEFT), red, "the highlight")
    T.rgb(rgbOf(s.border.RIGHT), red)
    DUI.Style.SetShellColors(s, nil)
    T.rgb(rgbOf(s.border.LEFT), BLUE, "lit again")
    T.rgb(rgbOf(s.border.RIGHT), PINK)
end)

T.test("a small icon's shell is lit along its line and gets no halo", function()
    local DUI = stub.Load()
    twoColorAccent(DUI)
    glowOn(DUI, "neon")
    local s = shellOn({ lean = true, noBackground = true, noBevel = true }, 24, 24)
    T.rgb(rgbOf(s.border.LEFT), BLUE, "lit line, left")
    T.rgb(rgbOf(s.border.RIGHT), PINK, "lit line, right")
    T.falsy(s.glow and (s.glow.wide or s.glow.tight or s.glow.core), "no halo, no core")
end)

T.test("what sits inside a window stays plain: the window wears the glow", function()
    local DUI = stub.Load({ bags = true })
    twoColorAccent(DUI)
    glowOn(DUI, "soft")
    local win, wf = shellOn({ window = "Bags" }, 400, 300)
    T.truthy(win.glow and win.glow.wide.TOP:IsShown(), "the window glows")
    local card = CreateFrame("Frame", nil, wf)
    card:SetSize(100, 60); card:SetPoint("CENTER")
    local cs = DUI.Style.Shell(card, {})
    T.falsy(cs.glow and anyShown(cs.glow.wide), "a card inside it has no halo")
    T.rgb(rgbOf(cs.border.LEFT), DUI.Style.BORDER, "and keeps its own border")
end)

T.test("soft: a shell's glow ring sweeps the border's two colors, left end to right end", function()
    local DUI = stub.Load()
    twoColorAccent(DUI)
    DUI:Set("general", "borderColor", "accent")
    glowOn(DUI)
    local s = shellOn()
    local w = s.glow.wide
    T.rgb(rgbOf(w.TOPLEFT), BLUE, "top left")
    T.rgb(rgbOf(w.LEFT), BLUE, "left side")
    T.rgb(rgbOf(w.BOTTOMLEFT), BLUE, "bottom left")
    T.rgb(rgbOf(w.TOPRIGHT), PINK, "top right")
    T.rgb(rgbOf(w.RIGHT), PINK, "right side")
    local lo, hi, _, o = gradOf(w.BOTTOM)
    T.eq(o, "HORIZONTAL")
    T.rgb(lo, BLUE); T.rgb(hi, PINK)
end)

T.test("glow color: each choice", function()
    local DUI = stub.Load({ before = function() stub.units = { player = { name = "Me", isPlayer = true, class = "MAGE" } } end })
    local S = DUI.Style
    twoColorAccent(DUI)
    glowOn(DUI)
    local s = shellOn()
    local function ends()
        local lo = rgbOf(s.glow.wide.TOPLEFT)
        local hi = rgbOf(s.glow.wide.TOPRIGHT)
        return lo, hi
    end
    DUI:Set("general", "glowColor", "accent"); stub.RunTimers()
    local lo, hi = ends()
    T.rgb(lo, BLUE, "accent left"); T.rgb(hi, PINK, "accent right")
    DUI:Set("general", "glowColor", "class"); stub.RunTimers()
    lo, hi = ends()
    T.rgb(lo, { S.ClassColor("MAGE") }, "class"); T.rgb(hi, { S.ClassColor("MAGE") })
    DUI:Set("general", "glowColor", "classGradient"); stub.RunTimers()
    local cp = S.ClassPair()
    lo, hi = ends()
    T.rgb(lo, cp.lo, "class gradient left"); T.rgb(hi, cp.hi, "class gradient right")
    DUI:Set("general", "glowColor", "daylight"); stub.RunTimers()
    lo, hi = ends()
    T.rgb(lo, S.GRADIENT_SHAPE[1], "daylight left"); T.rgb(hi, S.GRADIENT_SHAPE[2], "daylight right")
    DUI:Set("general", "glowColor", "custom"); stub.RunTimers()
    lo, hi = ends()
    T.rgb(lo, DUI:Get("general", "glowCustom"), "one color"); T.rgb(hi, DUI:Get("general", "glowCustom"))
    DUI:Set("general", "glowColor", "custom2"); stub.RunTimers()
    lo, hi = ends()
    T.rgb(lo, DUI:Get("general", "glowCustom"), "two colors left"); T.rgb(hi, DUI:Get("general", "glowCustom2"), "two colors right")
    -- Gradients off: a gradient choice is one color, its middle.
    DUI:Set("general", "glowColor", "daylight")
    DUI:Set("general", "gradients.enabled", false)
    stub.RunTimers()
    if DUI.Gradients.Flat() then
        lo, hi = ends()
        T.rgb(lo, hi, "one color while Gradients are off")
    end
    -- A class that can't be read (secret, or none yet) falls back to the accent.
    DUI:Set("general", "glowColor", "class")
    stub.units.player.class = nil
    stub.RunTimers()
    DUI.Style.LayoutShell(s)
    lo, hi = ends()
    T.rgb(lo, BLUE, "no class: the accent's left end"); T.rgb(hi, PINK)
end)

T.test("match the border on the dark outline uses the accent", function()
    local DUI = stub.Load()
    twoColorAccent(DUI)
    glowOn(DUI)
    T.eq(DUI:Get("general", "borderColor"), "shell")
    local s = shellOn()
    T.rgb(rgbOf(s.glow.wide.TOPLEFT), BLUE)
    T.rgb(rgbOf(s.glow.wide.TOPRIGHT), PINK)
    -- A picked border color is matched.
    DUI:Set("general", "borderColor", "custom")
    DUI:Set("general", "borderCustom", { 0.9, 0.1, 0.1 })
    stub.RunTimers()
    T.rgb(rgbOf(s.glow.wide.TOPLEFT), { 0.9, 0.1, 0.1 })
    T.rgb(rgbOf(s.glow.wide.TOPRIGHT), { 0.9, 0.1, 0.1 })
end)

T.test("drop shadow under the glow keeps the shadow's pieces shown and painted as before", function()
    local DUI = stub.Load()
    local s = shellOn()
    local before = rgbOf(s.shadow.TOPLEFT)
    local _, beforeA = rgbOf(s.shadow.TOPLEFT)
    DUI:Set("general", "glowShadow", true)
    glowOn(DUI)
    T.truthy(s.shadow.TOP:IsShown() and s.shadow.TOPLEFT:IsShown(), "shown")
    local now, nowA = rgbOf(s.shadow.TOPLEFT)
    T.rgb(now, before); T.near(nowA, beforeA, 1e-6)
    T.truthy(s.glow.wide.TOP:IsShown(), "and the glow over it")
end)

T.test("blend: Bright is ADD, Normal is BLEND", function()
    local DUI = stub.Load()
    glowOn(DUI)
    local s = shellOn()
    DUI:Set("general", "glowBlend", "bright"); stub.RunTimers()
    for k, t in pairs(s.glow.wide) do T.eq(t:GetBlendMode(), "ADD", k) end
    DUI:Set("general", "glowBlend", "normal"); stub.RunTimers()
    for k, t in pairs(s.glow.wide) do T.eq(t:GetBlendMode(), "BLEND", k) end
end)

T.test("no glow where the design has no shadow, and a shadow size of 0 still glows", function()
    local DUI = stub.Load()
    glowOn(DUI)
    local none = shellOn({ shadowAlpha = 0 })
    T.falsy(none.glow and anyShown(none.glow.wide), "a frame drawn with no shadow gets none")
    local zero = shellOn({ shadowPx = 0 })
    T.truthy(zero.glow and zero.glow.wide.TOP:IsShown(), "a shadow size of 0 still glows")
    T.near(reach(zero.glow.wide.TOP), 8 * DUI.Pixel.Px(zero, 1), nil)
end)

T.test("a section follows General until its own Border glow says otherwise, whatever its global style", function()
    local DUI = stub.Load({ bags = true })
    glowOn(DUI)
    -- Its own look (borders, shadows) does not cut it off from General's glow.
    DUI:Set("Bags", "frameStyle.global", false)
    stub.RunTimers()
    local s = shellOn({ window = "Bags" })
    T.truthy(s.glow and s.glow.wide.TOP:IsShown(), "own look, Same as General: it glows")
    T.near(reach(s.glow.wide.TOP), 8 * DUI.Pixel.Px(s, 1), nil, "General's size")
    DUI:Set("Bags", "frameStyle.glowPart", "off")
    stub.RunTimers()
    T.falsy(anyShown(s.glow.wide), "its own: off")
    T.truthy(anyShown(s.shadow), "and its shadow is back")
    -- Its own style, with the global style back on: still its own glow.
    DUI:Set("Bags", "frameStyle.global", true)
    DUI:Set("Bags", "frameStyle.glowPart", "neon")
    DUI:Set("Bags", "frameStyle.glowPx", 20)
    DUI:Set("Bags", "frameStyle.glowColor", "custom")
    DUI:Set("Bags", "frameStyle.glowCustom", { 0.1, 0.8, 0.3 })
    stub.RunTimers()
    T.truthy(s.glow.wide.TOP:IsShown(), "its own: on")
    T.near(reach(s.glow.wide.TOP), 20 * DUI.Pixel.Px(s, 1), nil, "its own size")
    T.rgb(rgbOf(s.glow.wide.TOPLEFT), { 0.1, 0.8, 0.3 }, "its own color")
    T.truthy(s.glow.tight and s.glow.tight.TOP:IsShown(), "its own style: Neon's tight halo")
    DUI:Set("Bags", "frameStyle.glowAlpha", 0.9)
    stub.RunTimers()
    local _, a = rgbOf(s.glow.wide.TOPLEFT)
    T.near(a, 0.9, 1e-6, "a color-only key repaints")
    local g = shellOn()
    T.near(reach(g.glow.wide.TOP), 8 * DUI.Pixel.Px(g, 1), nil, "General's frames keep General's")
    -- General off: a part on its own style still glows, the rest do not.
    glowOn(DUI, "off")
    T.truthy(s.glow.wide.TOP:IsShown(), "General off: its own Neon stays")
    T.falsy(anyShown(g.glow.wide), "General off: General's frames go dark")
end)

T.test("a frame with its own border still follows General's glow; its part table decides", function()
    local DUI = stub.Load()
    twoColorAccent(DUI)
    glowOn(DUI)
    -- An own border table as the unit frames keep it: its colors, and glow keys
    -- at their defaults. Before, its `glow = "off"` cut the frame off.
    local own = { own = true, borderPx = 7, borderColor = "shell", glow = "off", glowPart = "general" }
    local s = shellOn()
    s.opts.colorsFrom, s.opts.glowFrom = own, own
    DUI.Style.LayoutShell(s)
    T.truthy(s.glow and s.glow.wide.TOP:IsShown(), "it glows with General")
    T.rgb(rgbOf(s.border.LEFT), BLUE, "and its border is lit")
    own.glowPart = "off"
    DUI.Style.LayoutShell(s)
    T.falsy(anyShown(s.glow.wide), "its own menu: off")
    T.rgb(rgbOf(s.border.LEFT), DUI.Style.BORDER, "off: its own dark border")
    own.glowPart, own.glowPx, own.glowAlpha = "soft", 6, 0.8
    DUI.Style.LayoutShell(s)
    T.near(reach(s.glow.wide.TOP), 6 * DUI.Pixel.Px(s, 1), nil, "its own size")
    local _, a = rgbOf(s.glow.wide.TOPLEFT)
    T.near(a, 0.8, 1e-6, "its own strength")
    -- A frame with an own border and no part table at all follows General too.
    local t = shellOn()
    t.opts.colorsFrom = { own = true, glow = "off" }
    DUI.Style.LayoutShell(t)
    T.truthy(t.glow and t.glow.wide.TOP:IsShown(), "no part table: General's")
end)

T.test("a cut corner's ring is cut with it", function()
    local DUI = stub.Load()
    local s, f = shellOn()
    local plain = shellOn()
    DUI.Style.CutShell(f, 10)
    DUI:Set("general", "glowCore", 0.7)
    glowOn(DUI, "neon")
    -- A masked texture is slow to draw: a shell with no cut gets none on its
    -- halos or the core's straight lines (the core's round corners are ring
    -- corners, cut like the border's own).
    for _, name in ipairs({ "wide", "tight", "core" }) do
        for k, t in pairs(plain.glow[name]) do
            if name ~= "core" or not k:find("LEFT") and not k:find("RIGHT") or k == "LEFT" or k == "RIGHT" then
                T.eq(t:GetNumMaskTextures(), 0, "no cut, no mask: " .. name .. " " .. k)
            end
        end
    end
    for _, k in ipairs({ "BOTTOM", "RIGHT", "BOTTOMRIGHT" }) do
        T.eq(s.glow.wide[k]:GetNumMaskTextures(), s.shadow[k]:GetNumMaskTextures(), "made after: " .. k)
    end
    local s2, f2 = shellOn()
    DUI.Style.CutShell(f2, 10)
    for _, k in ipairs({ "BOTTOM", "RIGHT", "BOTTOMRIGHT" }) do
        T.truthy(s2.glow.wide[k]:GetNumMaskTextures() >= 1, "cut after: " .. k)
    end
end)

T.test("a plugin shell style that hides the shadow hides the glow", function()
    local DUI = stub.Load()
    glowOn(DUI, "neon")
    DUI.Style.AddShellStyle("plain", { label = "Plain", hide = { "shadow" }, layout = function() end })
    DUI:Set("general", "shellStyle", "plain")
    stub.RunTimers()
    local s = shellOn()
    T.falsy(anyShown(s.glow.wide), "wide")
    T.falsy(anyShown(s.glow.tight), "tight")
    T.falsy(anyShown(s.glow.core), "core")
    DUI:Set("general", "shellStyle", "daylight")
    stub.RunTimers()
    T.truthy(s.glow.wide.TOP:IsShown(), "back with Daylight's")
end)

-- (A profile switch reloads the game, so in a session this is the glow
-- going off: picked Off, or a profile string applied over this one.)
T.test("glow off puts the shadow back", function()
    local DUI = stub.Load()
    glowOn(DUI, "neon")
    local s = shellOn()
    T.falsy(anyShown(s.shadow))
    glowOn(DUI, "off")
    T.falsy(anyShown(s.glow.wide), "rings hidden")
    T.falsy(anyShown(s.glow.tight))
    T.falsy(anyShown(s.glow.core))
    T.truthy(s.shadow.TOP:IsShown() and s.shadow.TOPLEFT:IsShown(), "shadow back")
end)

T.test("core alone: no modules, glows still paint", function()
    local DUI = stub.Load()
    T.isnil(DUI:GetModule("UnitFrames"))
    glowOn(DUI)
    local s = shellOn({ window = true })
    T.truthy(s.glow.wide.TOP:IsShown())
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("off: a shell from a 2.6.4 profile has no glow textures and paints its shadow exactly as before", function()
    local Check = require("release_check")
    local data = require("release_data")
    local DUI = Check.Load(data.saved)
    T.eq(DUI:Get("general", "glow"), "off")
    local s = shellOn()
    T.isnil(s.glow, "nothing made")
    T.truthy(s.shadow.TOP:IsShown())
    local _, a = rgbOf(s.shadow.TOPLEFT)
    T.near(a, DUI:Get("general", "shadowAlpha"), 1e-6)
    T.eq(s.shadow.TOP:GetBlendMode(), "BLEND")
end)

-- Neon's border is its own color like Soft's: the white line is the player's
-- to add.
T.test("neon: no white line on the border until Neon core line is raised", function()
    local DUI = stub.Load()
    glowOn(DUI, "neon")
    local s = shellOn()
    T.truthy(s.glow.wide.TOP:IsShown() and s.glow.tight.TOP:IsShown(), "both halos")
    T.falsy(anyShown(s.glow.core), "no white line")
    DUI:Set("general", "glowCore", 0.7); stub.RunTimers()
    T.truthy(anyShown(s.glow.core), "raised: the line shows")
end)

-- Neon: a wide halo, a tight one and, with its slider raised, a white core
-- line on the border.
T.test("neon: wide halo, tight halo and a 1 px core line", function()
    local DUI = stub.Load()
    DUI:Set("general", "glowCore", 0.7)
    DUI:Set("general", "heavyBorder", false)
    DUI:Set("general", "borderPx", 3)
    DUI:Set("general", "glowPx", 22)
    DUI:Set("general", "glowAlpha", 0.35)
    glowOn(DUI, "neon")
    local s = shellOn()
    local u = DUI.Pixel.Px(s, 1)
    T.near(reach(s.glow.wide.TOP), 22 * u, nil, "wide 22")
    local _, a = rgbOf(s.glow.wide.TOPLEFT)
    T.near(a, 0.35, 1e-6)
    T.near(reach(s.glow.tight.TOP), 5 * u, nil, "tight 5")
    _, a = rgbOf(s.glow.tight.TOPLEFT)
    T.near(a, 0.6, 1e-6, "tight 60%")
    local c = s.glow.core
    T.truthy(c and c.TOP:IsShown(), "a core line")
    T.near(c.TOP:GetHeight(), u, nil, "one pixel")
    local col, ca = rgbOf(c.TOP)
    T.rgb(col, { 1, 1, 1 }, "white"); T.near(ca, 0.7, 1e-6, "70%")
    local _, _, _, _, y = c.TOP:GetPoint(1)
    T.near(y, -u, nil, "on the middle of a 3 px border")
end)

T.test("neon on a heavy border: the core runs on the band's middle", function()
    local DUI = stub.Load()
    DUI:Set("general", "borderPx", 8)
    DUI:Set("general", "glowCore", 0.7)
    glowOn(DUI, "neon")
    local s = shellOn()
    local u = DUI.Pixel.Px(s, 1)
    -- band from 1 px to 7 px: its middle pixel row starts 3 px in (1 + floor((6 - 1) / 2)).
    local _, _, _, _, y = s.glow.core.TOP:GetPoint(1)
    T.near(y, -3 * u, nil, "the band's middle")
end)

T.test("neon core line at 0 and edge light at 0 hide those layers", function()
    local DUI = stub.Load()
    DUI:Set("general", "glowCore", 0.7)
    glowOn(DUI, "neon")
    local s = shellOn()
    T.truthy(anyShown(s.glow.core), "a core line")
    DUI:Set("general", "glowCore", 0); stub.RunTimers()
    T.falsy(anyShown(s.glow.core), "no core")
    DUI:Set("general", "glowTight", 0); stub.RunTimers()
    T.falsy(anyShown(s.glow.tight), "no tight halo")
    T.truthy(s.glow.wide.TOP:IsShown(), "the wide one stays")
end)

T.test("neon at an angled end: no core corner there, the core's top and bottom stop at the cut", function()
    local DUI = stub.Load()
    DUI:Set("general", "cornerPx", 12)
    DUI:Set("general", "glowCore", 0.7)
    glowOn(DUI, "neon")
    local s, f = shellOn()
    DUI.Style.Slant(f, "right", 12)
    local c = s.glow.core
    T.falsy(c.TOPRIGHT:IsShown(), "no corner at the cut")
    T.falsy(c.BOTTOMRIGHT:IsShown())
    T.falsy(c.RIGHT:IsShown(), "no side at the cut")
    T.truthy(c.TOPLEFT:IsShown(), "the square end keeps its corner")
    local _, _, _, x = c.BOTTOM:GetPoint(2)
    T.truthy(x <= -12 * 768 / 1080 + 0.01, "the bottom stops at the cut")
end)

T.test("no border, no core", function()
    local DUI = stub.Load()
    DUI:Set("general", "glowCore", 0.7)
    glowOn(DUI, "neon")
    for _, opts in ipairs({ { noBorder = true }, { borderAlpha = 0 }, { borderPx = 0 } }) do
        local s = shellOn(opts)
        T.falsy(anyShown(s.glow.core), next(opts))
        T.truthy(s.glow.wide.TOP:IsShown(), "the halos stay")
    end
end)

T.test("pixel sizes at two UI scales", function()
    for _, scale in ipairs({ 0.64, 1.0 }) do
        local DUI = stub.Load()
        UIParent:SetScale(scale)
        DUI:Set("general", "borderPx", 1)
        DUI:Set("general", "glowCore", 0.7)
        glowOn(DUI, "neon")
        local s = shellOn()
        local one = DUI.Pixel.Px(s, 1)
        T.near(s.glow.core.TOP:GetHeight(), one, 1e-6, "core one pixel at " .. scale)
        local _, _, _, _, y = s.glow.wide.TOP:GetPoint(1)
        T.near(y, 0, 1e-6, "ring starts at the frame's edge at " .. scale)
    end
end)

T.test("soft again: tight and core hide", function()
    local DUI = stub.Load()
    DUI:Set("general", "glowCore", 0.7)
    glowOn(DUI, "neon")
    local s = shellOn()
    T.truthy(anyShown(s.glow.core))
    glowOn(DUI, "soft")
    T.falsy(anyShown(s.glow.tight))
    T.falsy(anyShown(s.glow.core))
end)

-- The glow turns with the border.
T.test("match the border: a lit shell's glow takes the highlight, and gives it back", function()
    local DUI = stub.Load()
    DUI:Set("general", "accent", "custom")
    DUI:Set("general", "accentColor", { 0.2, 0.9, 0.3 })
    DUI:Set("general", "borderColor", "custom")
    DUI:Set("general", "borderCustom", { 0.5, 0.5, 0.5 })
    glowOn(DUI)
    local s = shellOn()
    T.rgb(rgbOf(s.glow.wide.TOPLEFT), { 0.5, 0.5, 0.5 })
    DUI.Style.LightShell(s)
    T.rgb(rgbOf(s.glow.wide.TOPLEFT), { DUI.Style.Accent() }, "lit")
    DUI.Style.SetShellColors(s, nil, nil)
    T.rgb(rgbOf(s.glow.wide.TOPLEFT), { 0.5, 0.5, 0.5 }, "back")
end)

T.test("a highlight color turns the whole ring; nil returns the sweep", function()
    local DUI = stub.Load()
    twoColorAccent(DUI)
    glowOn(DUI)
    local s = shellOn()
    local red = { 0.9, 0.1, 0.1 }
    DUI.Style.SetShellColors(s, red, nil)
    T.rgb(rgbOf(s.glow.wide.TOPLEFT), red)
    T.rgb(rgbOf(s.glow.wide.TOPRIGHT), red)
    T.rgb(rgbOf(s.glow.wide.TOP), red, "the strips too")
    T.isnil(s.glow.wide.TOP.__gradient, "one color, no sweep")
    DUI.Style.SetShellColors(s, nil, nil)
    T.rgb(rgbOf(s.glow.wide.TOPLEFT), BLUE)
    T.rgb(rgbOf(s.glow.wide.TOPRIGHT), PINK)
end)

T.test("any other Glow color ignores highlights", function()
    local DUI = stub.Load()
    DUI:Set("general", "glowColor", "custom")
    DUI:Set("general", "glowCustom", { 0.1, 0.8, 0.8 })
    glowOn(DUI)
    local s = shellOn()
    DUI.Style.SetShellColors(s, { 0.9, 0.1, 0.1 }, nil)
    T.rgb(rgbOf(s.glow.wide.TOPLEFT), { 0.1, 0.8, 0.8 })
end)

-- Light the border (General > Appearance > Border glow): off, the border is
-- painted as it is with no glow at all, and only the light around it is lit.
T.test("Light the border off: the border keeps its own color and opacity, and only the glow around it is lit", function()
    local DUI = stub.Load()
    local S = DUI.Style
    twoColorAccent(DUI)
    DUI:Set("general", "borderColor", "custom")
    DUI:Set("general", "borderCustom", { 0, 0, 0 })
    DUI:Set("general", "borderAlpha", 0.8)
    DUI:Set("general", "glowColor", "accent")
    stub.RunTimers()
    T.eq(DUI:Get("general", "glowLit"), true, "on until the player turns it off")
    local s = shellOn({ flat = true })
    local plain, plainA = rgbOf(s.border.LEFT)
    T.rgb(plain, { 0, 0, 0 }, "the picked border color")
    glowOn(DUI, "soft")
    T.rgb(rgbOf(s.border.LEFT), BLUE, "on: the border is the light")
    DUI:Set("general", "glowLit", false)
    stub.RunTimers()
    for _, k in ipairs({ "LEFT", "RIGHT", "TOP", "BOTTOM", "TOPLEFT", "BOTTOMRIGHT" }) do
        local c, a = rgbOf(s.border[k])
        T.rgb(c, plain, k .. ": the border's own color")
        T.near(a, plainA, 1e-6, k .. ": at Border opacity")
        T.isnil(s.border[k].__gradient, k .. ": no sweep")
    end
    T.near(plainA, 0.8, 1e-6)
    local lo, hi, a = gradOf(s.glow.wide.TOP)
    T.rgb(lo, BLUE, "the glow around it is still lit, left"); T.rgb(hi, PINK, "right")
    T.near(a, 0.5, 1e-6)
    T.rgb(rgbOf(s.glow.wide.LEFT), BLUE)
    T.falsy(anyShown(s.shadow), "and still takes the shadow's place")
    -- A highlight (hover, aggro) shows as it always did, and goes back to the border's color.
    local red = { 0.9, 0.1, 0.1 }
    S.SetShellColors(s, red)
    T.rgb(rgbOf(s.border.LEFT), red, "a highlight")
    S.SetShellColors(s, nil)
    T.rgb(rgbOf(s.border.LEFT), plain, "back to the border's own color")
    -- Match the border: the glow takes the border's picked color.
    DUI:Set("general", "glowColor", "border")
    stub.RunTimers()
    T.rgb(rgbOf(s.glow.wide.LEFT), plain, "Match the border glows in the border's color")
    DUI:Set("general", "glowColor", "accent")
    -- A heavy border: its outline, band and the pale line along the band's top.
    DUI:Set("general", "borderPx", 6)
    stub.RunTimers()
    local h = shellOn()
    T.truthy(S.IsHeavy(h), "a heavy border")
    local rb, rd = S.RestColors(h)
    T.rgb(rgbOf(h.border.LEFT), rb, "heavy: outline")
    T.rgb(rgbOf(h.band.LEFT), rd, "heavy: band, left")
    T.rgb(rgbOf(h.band.RIGHT), rd, "heavy: band, right")
    T.isnil(h.band.TOP.__gradient, "heavy: no sweep on the band")
    T.truthy(h.lit:IsShown(), "the pale line stays")
    T.rgb(rgbOf(h.glow.wide.LEFT), BLUE, "heavy: its glow is lit")
    -- On again: the border is the light.
    DUI:Set("general", "glowLit", true)
    stub.RunTimers()
    T.rgb(rgbOf(h.border.LEFT), BLUE, "on again: outline")
    T.rgb(rgbOf(h.band.RIGHT), PINK, "on again: band")
    T.falsy(h.lit:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("Light the border off: a small icon's line is plain, and Neon's layers still follow their sliders", function()
    local DUI = stub.Load()
    twoColorAccent(DUI)
    local s = shellOn({ lean = true, noBackground = true, noBevel = true }, 24, 24)
    local plain = rgbOf(s.border.LEFT)
    local big = shellOn({ flat = true })
    DUI:Set("general", "glowLit", false)
    DUI:Set("general", "glowCore", 0.7)
    glowOn(DUI, "neon")
    T.rgb(rgbOf(s.border.LEFT), plain, "no lit line")
    T.rgb(rgbOf(s.border.RIGHT), plain)
    T.falsy(s.glow and (s.glow.wide or s.glow.tight or s.glow.core), "and no halo, as before")
    T.truthy(anyShown(big.glow.wide), "a frame's wide halo")
    T.truthy(anyShown(big.glow.tight), "its tight halo")
    T.truthy(anyShown(big.glow.core), "its core line, while its slider is raised")
end)

T.test("Light the border off: a secret aggro flag rests in the border's own color", function()
    local DUI = stub.Load()
    local S = DUI.Style
    twoColorAccent(DUI)
    DUI:Set("general", "borderColor", "custom")
    DUI:Set("general", "borderCustom", { 0.2, 0.3, 0.4 })
    DUI:Set("general", "glowColor", "accent")
    glowOn(DUI, "soft")
    local s = shellOn()
    S.ShellColorsFromBoolean(s, stub.Secret(true), { 1, 0, 0 }, { 0.5, 0, 0 })
    local off = s.border.LEFT.__vertexFromBoolean[3]
    T.near(off.r, BLUE[1], 1e-6, "on: it rests in the light")
    DUI:Set("general", "glowLit", false)
    stub.RunTimers()
    S.ShellColorsFromBoolean(s, stub.Secret(true), { 1, 0, 0 }, { 0.5, 0, 0 })
    off = s.border.LEFT.__vertexFromBoolean[3]
    T.near(off.r, 0.2, 1e-6); T.near(off.g, 0.3, 1e-6); T.near(off.b, 0.4, 1e-6, "off: it rests in the picked border color")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The halo around a border whose gradient has three or more colors.
local GREEN, MID, DEEP = { 0.2, 0.9, 0.3 }, { 1, 0.4, 0.8 }, { 0.1, 0.2, 0.9 }
local function stopsAccent(DUI, count)
    DUI:Set("general", "accent", "customGradient")
    local all = count == 2 and { GREEN, DEEP } or { GREEN, MID, DEEP, MID, GREEN }
    for i, c in ipairs(all) do DUI:Set("general", "accentGradient.c" .. i, { c[1], c[2], c[3] }) end
    DUI:Set("general", "accentGradient.count", count)
    stub.RunTimers()
end
-- The pieces drawing an edge, or nil while it draws itself.
local function split(tex)
    local pieces = DaylightUI.Style.EdgePieces(tex)
    if not (pieces and pieces[1]:IsShown()) then return nil end
    return pieces
end

T.test("the halo runs through every color of a three color gradient, as its border does", function()
    local DUI = stub.Load()
    stopsAccent(DUI, 3)
    glowOn(DUI, "neon")
    local s = shellOn({ flat = true })
    for _, name in ipairs({ "wide", "tight" }) do
        local ring = s.glow[name]
        for _, key in ipairs({ "TOP", "BOTTOM" }) do
            local pieces, border = split(ring[key]), split(s.border[key])
            T.truthy(pieces and border, name .. " " .. key .. " is split like its border")
            for i, t in ipairs(pieces) do
                local lo, hi, a = gradOf(t)
                local blo, bhi = gradOf(border[i])
                T.rgb(lo, blo, "piece " .. i .. " starts on the border's color")
                T.rgb(hi, bhi, "piece " .. i .. " ends on it")
                T.near(a, DUI.ShellGlow.Of(s)[name == "wide" and "a" or "tight"], 1e-6, "the halo's own strength")
                T.eq(t.__texture, DUI.MEDIA .. "halo-edge.png", "in the halo's art, fading outward")
                T.eq(t:GetBlendMode(), ring[key]:GetBlendMode())
            end
            local _, mid = gradOf(pieces[2])
            T.rgb(mid, MID, "the middle color halfway")
            T.eq(select(4, ring[key]:GetVertexColor()), 0, "nothing under the pieces")
        end
        T.rgb(rgbOf(ring.LEFT), GREEN); T.rgb(rgbOf(ring.TOPRIGHT), DEEP)
    end
    -- Five colors use the same pieces; two or one go back to the edge itself.
    local top = s.glow.wide.TOP
    local n = s:GetNumRegions()
    stopsAccent(DUI, 5)
    local _, third = gradOf(split(top)[2])
    T.rgb(third, DEEP, "five colors: the third halfway")
    T.eq(s:GetNumRegions(), n, "no more textures")
    stopsAccent(DUI, 2)
    T.isnil(split(top), "two colors: no pieces")
    local lo, hi, a = gradOf(top)
    T.rgb(lo, GREEN); T.rgb(hi, DEEP); T.near(a, DUI.ShellGlow.Of(s).a, 1e-6)
    T.near(select(4, top:GetVertexColor()), DUI.ShellGlow.Of(s).a, 1e-6, "the edge shows again")
    stopsAccent(DUI, 3)
    T.truthy(split(top), "three again")
    -- A highlight is one color, and the glow off hides everything.
    DUI.Style.SetShellColors(s, { 1, 0, 0 })
    DUI:Set("general", "glowColor", "border")
    stub.RunTimers()
    T.isnil(split(top), "a highlight: one color")
    T.rgb(rgbOf(top), { 1, 0, 0 })
    DUI.Style.SetShellColors(s, nil)
    T.truthy(split(top), "given back")
    glowOn(DUI, "off")
    T.isnil(split(top), "off")
    T.isnil(split(s.glow.tight.BOTTOM))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a two color gradient or one color makes no halo pieces", function()
    local DUI = stub.Load()
    stopsAccent(DUI, 2)
    glowOn(DUI, "neon")
    local s = shellOn()
    DUI:Set("general", "accent", "class")
    stub.RunTimers()
    for _, name in ipairs({ "wide", "tight" }) do
        for _, key in ipairs({ "TOP", "BOTTOM" }) do
            T.isnil(DUI.Style.EdgePieces(s.glow[name][key]), name .. " " .. key)
        end
    end
end)

T.test("three colors: a cut corner, a shell style hiding the shadow and a secret aggro flag take the halo's pieces along", function()
    local DUI = stub.Load()
    stopsAccent(DUI, 3)
    DUI:Set("general", "glowColor", "border")
    glowOn(DUI, "soft")
    local s, f = shellOn()
    local w = s.glow.wide
    DUI.Style.CutShell(f, 10)
    for _, t in ipairs(split(w.BOTTOM)) do T.eq(t:GetNumMaskTextures(), 1, "cut with the corner") end
    DUI.Style.ShellColorsFromBoolean(s, stub.Secret(true), { 1, 0, 0 }, { 0.5, 0, 0 })
    DUI.ShellGlow.FromBoolean(s, stub.Secret(true), { 1, 0, 0 })
    T.truthy(s.glow.alarm, "the alarm ring is up")
    for _, t in ipairs(split(w.TOP)) do T.eq(t.__alphaFromBoolean[2], 0, "the pieces hide on aggro") end
    T.isnil(w.TOP.__alphaFromBoolean, "the clear edge under them stays clear")
    DUI.Style.PaintShellColors(s)
    DUI.Style.AddShellStyle("plain", { label = "Plain", hide = { "shadow" }, layout = function() end })
    DUI:Set("general", "shellStyle", "plain")
    stub.RunTimers()
    T.isnil(split(w.TOP), "hidden with the shadow")
    DUI:Set("general", "shellStyle", "daylight")
    stub.RunTimers()
    T.truthy(split(w.TOP), "back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("three colors: a fuse's copy of the halo keeps them ahead of the front, and the halo's own come back", function()
    local DUI = stub.Load()
    local Glow = DUI.ShellGlow
    stopsAccent(DUI, 3)
    glowOn(DUI, "neon")
    local s = shellOn()
    local red = { 1, 0, 0 }
    -- The run hands copies of the shell's own colors.
    T.eq(Glow.FuseStart(s, 1, red, red, { GREEN[1], GREEN[2], GREEN[3] }, { DEEP[1], DEEP[2], DEEP[3] }), true)
    Glow.FuseAt(s, 50, 1)
    local top = s.glow.wide.TOP
    T.isnil(split(top), "the halo's own pieces wait hidden")
    local pieces = split(s.fuse.oldWide.TOP)
    T.truthy(pieces, "ahead: every color")
    local _, mid = gradOf(pieces[2])
    T.rgb(mid, MID)
    for _, t in ipairs(pieces) do T.eq(t:GetMaskTexture(1), s.fuse.ahead, "cut at the front") end
    T.isnil(split(s.fuse.newWide.TOP), "behind: one color")
    DUI.Style.PaintShellColors(s)
    T.isnil(split(top), "a repaint on the way keeps them hidden")
    Glow.FuseEnd(s)
    T.truthy(split(top), "back at the end")
    T.isnil(split(s.fuse.oldWide.TOP), "the copies are gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
