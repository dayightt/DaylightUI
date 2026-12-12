-- The shared look's per-frame and per-paint work: hover traces, gradients,
-- slants asked for again, alpha and count tweens, colored text. Each test
-- counts the waste a fix took away (color objects, closures, layouts, garbage).
local stub = require("stub")
local H = require("helpers")

-- Counts the color objects made while fn runs (the client's CreateColor copies
-- ColorMixin, about 2 KB a color).
local function colorsMadeBy(fn)
    local real, made = _G.CreateColor, 0
    _G.CreateColor = function(...)
        made = made + 1
        return real(...)
    end
    local ok, err = pcall(fn)
    _G.CreateColor = real
    if not ok then error(err, 0) end
    return made
end

-- A mage logged in with the class gradient accent (the default), so the
-- accent is drawn as a gradient.
local function classLogin()
    local DUI = stub.Load()
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE" }
    DUI:Set("general", "accent", "classGradient")
    stub.RunTimers()
    return DUI
end

local function tweens(DUI, dt)
    local d = DUI.Motion.Driver()
    if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, dt) end
end

T.test("style speed: a button's hover trace makes no colors on any frame of it", function()
    local DUI = classLogin()
    T.truthy(DUI.Style.AccentPair(), "the class gradient accent")
    local b = DUI.Widgets.Button(UIParent, "Go")
    b:SetWidth(120)
    b.trace.Draw(0.1, true)
    local made = colorsMadeBy(function()
        for i = 1, 20 do b.trace.Draw(i / 20, true) end
    end)
    T.eq(made, 0, "colors made over 20 frames of the trace")
end)

T.test("style speed: a hover starts with the same draw function every time", function()
    local DUI = stub.Load()
    local b = DUI.Widgets.Button(UIParent, "Go")
    b:SetWidth(120)
    local real, steps = DUI.Motion.Tween, {}
    DUI.Motion.Tween = function(key, from, to, dur, step, done)
        if key == b.trace then steps[#steps + 1] = step end
        return real(key, from, to, dur, step, done)
    end
    for _ = 1, 2 do
        b.trace.To(true); tweens(DUI, 1)
        b.trace.To(false); tweens(DUI, 1)
    end
    DUI.Motion.Tween = real
    T.eq(#steps, 4)
    T.truthy(steps[1] == steps[3] and steps[2] == steps[4], "in and out each reuse one function")
end)

T.test("style speed: accent and Daylight fills, button paints, flashes and portrait flares repaint without new colors", function()
    local DUI = classLogin()
    local W, Style = DUI.Widgets, DUI.Style
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(100, 20)
    local tex = f:CreateTexture()
    local b = W.Button(UIParent, "Go")
    local row = CreateFrame("Frame", nil, UIParent)
    row:SetSize(100, 20)
    -- Once each first: a texture makes its two colors the first time it's painted.
    Style.PaintAccent(tex, 1)
    W.TintDaylight(tex, 1)
    b.Paint()
    W.Flash({ row })
    local driver = W.FlashDriver()
    stub.RunOnUpdate(driver, 0.01)
    local portrait = CreateFrame("Frame", nil, f)
    portrait:SetSize(40, 40)
    local glow = DUI.Win.MakeGlow(f, portrait)
    DUI.Win.PlayGlow(glow, portrait)
    local made = colorsMadeBy(function()
        for i = 1, 10 do
            Style.PaintAccent(tex, i / 10)
            W.TintDaylight(tex, i / 10)
            b.down = i % 2 == 0
            b.Paint()
            if driver:GetScript("OnUpdate") then stub.RunOnUpdate(driver, 0.01) end
        end
        DUI.Win.PlayGlow(glow, portrait)
    end)
    T.eq(made, 0, "colors made by ten repaints of each")
end)

T.test("style speed: a resting glow doesn't move its lights again on every frame", function()
    local DUI = stub.Load()
    local host = CreateFrame("Frame", nil, UIParent)
    host:SetSize(60, 40)
    DUI.Widgets.GlowAround(host, true, { style = "breathe" })
    tweens(DUI, 1)   -- its fade in
    for _ = 1, 3 do stub.RunOnUpdate(host.glowDriver, 0.02) end
    local counters = {}
    for _, pool in ipairs({ host.glowStrips, host.glowDots }) do
        for _, t in ipairs(pool) do counters[#counters + 1] = H.countCalls(t, "ClearAllPoints") end
    end
    T.truthy(#counters > 0, "the glow drew its pieces")
    for _ = 1, 5 do stub.RunOnUpdate(host.glowDriver, 0.02) end
    local moved = 0
    for _, c in ipairs(counters) do
        moved = moved + c.calls
        c.restore()
    end
    T.eq(moved, 0, "pieces re-anchored over five frames of a breathing glow")
end)

T.test("style speed: lighting a glow again keeps its color tables", function()
    local DUI = stub.Load()
    local host = CreateFrame("Frame", nil, UIParent)
    host:SetSize(60, 40)
    local W = DUI.Widgets
    W.GlowAround(host, true, { style = "circle" })
    local first = host.glowColors
    W.GlowAround(host, true, { style = "circle" })
    T.truthy(host.glowColors == first, "the same pair table")
    local lo = { 1, 0, 0 }
    W.GlowAround(host, true, { style = "circle", lo = lo })
    T.truthy(host.glowColors[1] == lo and host.glowColors[2] == lo, "a caller's own color is used as given")
end)

T.test("style speed: asking for the same slant again lays nothing out", function()
    local DUI = stub.Load()
    local Style = DUI.Style
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(200, 40)
    local s = Style.Shell(f)
    Style.Slant(f, "right", 10)
    Style.TakeLayoutCount()
    for _ = 1, 10 do Style.Slant(f, "right", 10) end
    T.eq(Style.TakeLayoutCount(), 0, "layouts for ten repeats")
    -- Anything that changes the shape still lays it out.
    Style.Slant(f, "both", 10)
    T.eq(Style.TakeLayoutCount(), 1, "a new side")
    f:SetSize(220, 40)
    Style.Slant(f, "both", 10)
    T.eq(Style.TakeLayoutCount(), 1, "a new size")
    s.opts.borderPx = 3
    Style.Slant(f, "both", 10)
    T.eq(Style.TakeLayoutCount(), 1, "an option changed in place")
    local piece = f:CreateTexture()
    Style.Clip(f, piece, "inner")
    Style.Slant(f, "both", 10)
    T.eq(Style.TakeLayoutCount(), 0, "a new clip: only its masks are laid")
    T.truthy(#piece.__masks > 0, "and the new clip is cut")
    Style.Slant(f, "both", 10)
    T.eq(Style.TakeLayoutCount(), 0, "then nothing again")
end)

-- A unit frame's name tab is fitted to each new target's name, and a loot row
-- to each item: the width changes every time, the masks hang off the corners.
T.test("style speed: a slant re-laid after a resize skips the work unless what it reads changed", function()
    local DUI = stub.Load()
    local Style = DUI.Style
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(200, 20)
    Style.Shell(f)
    Style.Slant(f, "right", 8)
    local laid, real = 0, Style.LayoutSlant
    Style.LayoutSlant = function(...) laid = laid + 1; return real(...) end
    for w = 150, 240, 30 do
        f:SetWidth(w)
        Style.RelaySlant(f)
    end
    T.eq(laid, 0, "four new widths, all wide")
    -- Narrow enough that the far end's corner pieces need its masks again.
    f:SetWidth(30)
    Style.RelaySlant(f)
    T.eq(laid, 1, "narrow: laid out")
    Style.RelaySlant(f)
    T.eq(laid, 1, "the same again: nothing")
    f:SetHeight(26)
    Style.RelaySlant(f)
    T.eq(laid, 2, "a new height")
    local piece = f:CreateTexture()
    Style.Clip(f, piece, "inner")
    Style.RelaySlant(f)
    T.eq(laid, 3, "a new clip")
    T.truthy(#(piece.__masks or {}) > 0, "and the new clip is cut")
    Style.Slant(f, "both", 8)
    laid = 0
    Style.RelaySlant(f)
    T.eq(laid, 0, "a new side, laid out by the slant itself, isn't redone")
    -- A setting changed in a fight: its repaint waits, but a re-lay meanwhile
    -- still lays out, as before.
    DUI.Fire("SettingChanged", "general", "shellStyle")
    laid = 0
    Style.RelaySlant(f)
    T.eq(laid, 1, "a look change since: laid out")
    Style.LayoutSlant = real
end)

T.test("style speed: a slant continuing another frame follows a ref changed in place", function()
    local DUI = stub.Load()
    local Style = DUI.Style
    local top = CreateFrame("Frame", nil, UIParent)
    top:SetSize(200, 40)
    local h = CreateFrame("Frame", nil, UIParent)
    h:SetSize(200, 12)
    Style.Shell(h)
    local ref = { frame = top, height = 52 }
    Style.Slant(h, "right", 12, ref)
    Style.TakeLayoutCount()
    Style.Slant(h, "right", 12, ref)
    T.eq(Style.TakeLayoutCount(), 0, "the same ref")
    ref.height = 60
    Style.Slant(h, "right", 12, ref)
    T.eq(Style.TakeLayoutCount(), 1, "its height changed in place")
    ref.drop = { right = 4 }
    Style.Slant(h, "right", 12, ref)
    T.eq(Style.TakeLayoutCount(), 1, "a drop added")
    Style.Slant(h, "right", 12, { frame = top, height = 60, drop = { right = 4 } })
    T.eq(Style.TakeLayoutCount(), 0, "a new table with the same numbers")
end)

T.test("style speed: a repaint or a look change still reaches a slanted shell", function()
    local DUI = stub.Load()
    local Style = DUI.Style
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(200, 40)
    local s = Style.Shell(f)
    Style.Slant(f, "right", 10)
    DUI:Set("general", "borderPx", 4)
    -- In a fight the repaint waits, but a slant asked for meanwhile lays out as it always did.
    Style.TakeLayoutCount()
    Style.Slant(f, "right", 10)
    T.eq(Style.TakeLayoutCount(), 1, "a setting changed since")
    stub.RunTimers()
    Style.TakeLayoutCount()
    Style.Slant(f, "right", 10)
    T.eq(Style.TakeLayoutCount(), 0, "the repaint laid it out in this shape: nothing to redo")
    DUI:Set("general", "borderPx", 3)
    Style.Slant(f, "right", 10)
    T.eq(Style.TakeLayoutCount(), 1, "a look changed since the repaint")
    Style.Slant(f, "right", 10)
    T.eq(Style.TakeLayoutCount(), 0, "and then rests")
    -- Hidden through a repaint: marked for its next show, so the slant lays it out.
    f:Hide()
    DUI.Fire("RepaintCore")
    Style.TakeLayoutCount()
    f:Show()
    Style.Slant(f, "right", 10)
    T.eq(Style.TakeLayoutCount(), 1, "laid out once, when shown")
    -- Marked, then asked for its slant before it shows: the slant lays it out.
    f:Hide()
    DUI.Fire("RepaintCore")
    Style.TakeLayoutCount()
    Style.Slant(f, "right", 10)
    T.eq(Style.TakeLayoutCount(), 1, "laid out by the slant")
end)

-- Everything a frame's tree draws with (each region's and frame's points, size,
-- shown, texture, coords, colors, blend, masks), as one string. Frames are
-- named by their place in the tree. Textures and masks are described by what
-- they hold, and each frame's are sorted, since some are made in table order.
-- Two frames built the same way compare equal only when every piece and every
-- mask on it is the same.
local SKIP = { __parent = true, __scripts = true, __events = true, __unitEvents = true, __attrs = true,
    __name = true, __level = true }
local function isRegion(w)
    local t = rawget(w, "__type")
    return t == "Texture" or t == "MaskTexture" or t == "FontString" or t == "Line"
end
local function drawState(root)
    local frames, id = {}, {}
    local function visit(w)
        frames[#frames + 1] = w
        id[w] = #frames
        for _, k in ipairs(stub.Children(w)) do
            if not isRegion(k) then visit(k) end
        end
    end
    visit(root)
    local enc
    local function fields(w, depth)
        local keys = {}
        for k in pairs(w) do
            if type(k) == "string" and k:sub(1, 2) == "__" and not SKIP[k] then keys[#keys + 1] = k end
        end
        table.sort(keys)
        local out = {}
        for _, k in ipairs(keys) do
            local v = rawget(w, k)
            if k == "__masks" then
                -- Which masks, not the order they went on in.
                local list = {}
                for i, m in ipairs(v) do list[i] = enc(m, depth) end
                table.sort(list)
                out[#out + 1] = k .. "={" .. table.concat(list, ",") .. "}"
            else
                out[#out + 1] = k .. "=" .. enc(v, depth)
            end
        end
        return table.concat(out, " ")
    end
    enc = function(v, depth)
        local t = type(v)
        if t == "number" then return string.format("%.6g", v) end
        if t == "table" then
            if rawget(v, "__type") then
                if id[v] then return "#" .. id[v] end
                if isRegion(v) and depth < 4 then return "<" .. fields(v, depth + 1) .. ">" end
                return "ext:" .. tostring(rawget(v, "__name"))
            end
            if depth > 6 then return "{...}" end
            local keys, list = {}, {}
            for k in pairs(v) do keys[#keys + 1] = k end
            local seq = #keys == #v
            if seq then
                for i = 1, #v do list[i] = enc(v[i], depth + 1) end
            else
                for _, k in ipairs(keys) do list[#list + 1] = tostring(k) .. "=" .. enc(v[k], depth + 1) end
                table.sort(list)
            end
            return "{" .. table.concat(list, ",") .. "}"
        end
        if t == "function" then return "fn" end
        return tostring(v)
    end
    local lines = {}
    for i, w in ipairs(frames) do
        local regions = {}
        for _, k in ipairs(stub.Children(w)) do
            if isRegion(k) then regions[#regions + 1] = "  " .. fields(k, 1) end
        end
        table.sort(regions)
        lines[#lines + 1] = i .. " " .. fields(w, 1) .. "\n" .. table.concat(regions, "\n")
    end
    return table.concat(lines, "\n")
end

-- The ways a shell and its angled end are made and made again across the addon.
-- Each builds one frame and returns it.
local PATTERNS = {
    { "a new straight frame", function(S, f) S.Shell(f); S.Slant(f, nil, 0) end },
    { "a new angled frame", function(S, f) S.Shell(f); S.Slant(f, "right", 10) end },
    { "a heavy frame leaning under", function(S, f) S.Shell(f, { borderPx = 5 }); S.Slant(f, "both", 8, nil, "left") end },
    { "a shell made again, then its slant", function(S, f)
        local o = { borderPx = 3, noBevel = true }
        S.Shell(f, o); S.Slant(f, "both", 8, nil, "left")
        S.Shell(f, o); S.Slant(f, "both", 8, nil, "left")
    end },
    { "a straight shell made again", function(S, f)
        S.Shell(f); S.Slant(f, nil, 0)
        S.Shell(f); S.Slant(f, nil, 0)
    end },
    { "a slant, then a clip", function(S, f)
        S.Shell(f); S.Slant(f, "right", 10)
        S.Clip(f, f:CreateTexture(), "inner"); S.Slant(f, "right", 10)
    end },
    { "a straight slant, then a clip", function(S, f)
        S.Shell(f); S.Slant(f, nil, 0)
        S.Clip(f, f:CreateTexture(), "outer", nil, "left"); S.Slant(f, nil, 0)
    end },
    { "a clip and slant before the shell", function(S, f)
        S.Clip(f, f:CreateTexture(), "outer")
        S.Slant(f, "left", 6); S.Shell(f); S.Slant(f, "left", 6)
    end },
    { "a straight end turned angled and back", function(S, f)
        S.Shell(f); S.Slant(f, nil, 0); S.Slant(f, "right", 9); S.Slant(f, nil, 0)
    end },
    { "a seam after the slant", function(S, f)
        S.Shell(f); S.Slant(f, "right", 10); S.Seams(f, true, false); S.Slant(f, "right", 10)
    end },
    { "a slant continuing another frame", function(S, f)
        local top = CreateFrame("Frame", nil, UIParent)
        top:SetSize(200, 40)
        local ref = { frame = top, height = 52, drop = { right = 4 } }
        S.Shell(f); S.Slant(f, "right", 12, ref)
        S.Shell(f); S.Slant(f, "right", 12, ref)
    end },
}

-- Builds every pattern, then runs what follows on each (a repaint, a scale change).
local function buildAll(DUI, after)
    local made = {}
    for i, p in ipairs(PATTERNS) do
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(180, 30)
        p[2](DUI.Style, f)
        made[i] = f
    end
    if after then after(DUI, made) end
    return made
end

-- What each pattern draws now, and what it draws once laid out again in full:
-- a layout that was skipped must have had nothing left to change.
local function sameAsFullLayout(DUI, made, when)
    local Style = DUI.Style
    for i, f in ipairs(made) do
        local now = drawState(f)
        Style.LayoutShell(Style.GetShell(f))
        T.eq(drawState(f), now, PATTERNS[i][1] .. when .. ": nothing left for a full layout to change")
    end
end

T.test("style speed: a shell and its slant are laid out once, not twice", function()
    local DUI = stub.Load()
    local Style = DUI.Style
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(180, 30)
    Style.TakeLayoutCount()
    Style.Shell(f)
    Style.Slant(f, nil, 0)
    T.eq(Style.TakeLayoutCount(), 1, "a new straight frame")
    Style.Shell(f)
    Style.Slant(f, nil, 0)
    T.eq(Style.TakeLayoutCount(), 1, "made again, straight")
    Style.Slant(f, "right", 10)
    T.eq(Style.TakeLayoutCount(), 1, "turned angled")
    Style.Shell(f)
    Style.Slant(f, "right", 10)
    T.eq(Style.TakeLayoutCount(), 1, "made again, angled")
    Style.Seams(f, true, false)
    Style.Slant(f, "right", 10)
    T.eq(Style.TakeLayoutCount(), 1, "a seam, then the same slant")
    DUI.Fire("RepaintCore")
    Style.Slant(f, "right", 10)
    T.eq(Style.TakeLayoutCount(), 1, "a repaint, then the same slant")
    -- A new clip only needs the masks laid: the shell's own pieces stand.
    Style.Clip(f, f:CreateTexture(), "inner")
    Style.Slant(f, "right", 10)
    T.eq(Style.TakeLayoutCount(), 0, "a new clip")
    -- What changes the shell's shape still lays it out.
    Style.Slant(f, "right", 12)
    T.eq(Style.TakeLayoutCount(), 1, "a new cut")
    f:SetHeight(34)
    Style.Slant(f, "right", 12)
    T.eq(Style.TakeLayoutCount(), 1, "a new height")
    Style.GetShell(f).opts.borderPx = 4
    Style.Slant(f, "right", 12)
    T.eq(Style.TakeLayoutCount(), 1, "an option changed in place")
end)

T.test("style speed: one layout pass draws exactly what two did", function()
    local DUI = stub.Load()
    local made = buildAll(DUI)
    T.truthy(drawState(made[1]) ~= drawState(made[2]), "the record tells a straight end from an angled one")
    sameAsFullLayout(DUI, made, "")
end)

T.test("style speed: one layout pass draws what two did after a repaint and a scale change", function()
    local DUI = stub.Load()
    local made = buildAll(DUI, function(D, list)
        D:Set("general", "borderPx", 4)
        stub.RunTimers()
        for i, f in ipairs(list) do PATTERNS[i][2](D.Style, f) end
    end)
    sameAsFullLayout(DUI, made, " after a repaint")
    UIParent:SetScale(0.8)
    DUI.Fire("RepaintCore")
    for i, f in ipairs(made) do PATTERNS[i][2](DUI.Style, f) end
    sameAsFullLayout(DUI, made, " after a scale change")
    UIParent:SetScale(1)
end)

T.test("style speed: an alpha snap or repeat makes no garbage", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    local tex = f:CreateTexture()
    M.AlphaTo(tex, 1, 0)
    local kb = H.garbageMadeBy(function()
        M.AlphaTo(tex, 0.5, 0)
        M.AlphaTo(tex, 1, 0)
    end, 500)
    T.truthy(kb < 2, "KB of garbage from 1000 snaps: " .. kb)
end)

T.test("style speed: alpha and count tweens reuse one step a region", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    local tex = f:CreateTexture()
    local fs = f:CreateFontString()
    local real, seen = M.Tween, {}
    M.Tween = function(key, from, to, dur, step, done)
        if step then seen[#seen + 1] = { key = key, step = step, done = done } end
        return real(key, from, to, dur, step, done)
    end
    M.AlphaTo(tex, 0, 0)
    M.AlphaTo(tex, 1)
    M.AlphaTo(tex, 0.2)
    M.CountTo(fs, 1, tostring)
    M.CountTo(fs, 50, tostring)
    M.CountTo(fs, 80, tostring)
    M.Tween = real
    local alpha, count = {}, {}
    for _, s in ipairs(seen) do
        if s.key == tex.__duiAlphaKey then alpha[#alpha + 1] = s end
        if s.key == fs.__duiCountKey then count[#count + 1] = s end
    end
    T.eq(#alpha, 3)
    T.truthy(alpha[1].step == alpha[3].step and alpha[1].done == alpha[3].done, "the alpha's step and done")
    T.eq(#count, 2)
    T.truthy(count[1].step == count[2].step, "the count's step")
    -- And they still land where the last call asked.
    tweens(DUI, 1)
    T.near(tex:GetAlpha(), 0.2)
    T.eq(fs:GetText(), "80")
end)

T.test("style speed: an alpha going out with hide still hides once it lands", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    local tex = f:CreateTexture()
    tex:SetAlpha(1)
    M.AlphaTo(tex, 0, M.FAST, true)
    tweens(DUI, 1)
    T.falsy(tex:IsShown(), "hidden")
    M.AlphaTo(tex, 1)
    M.AlphaTo(tex, 0)
    tweens(DUI, 1)
    T.truthy(tex:IsShown(), "a fade out without hide stays shown")
end)

T.test("style speed: coloring a tooltip sentence again makes no garbage, and follows the accent", function()
    local DUI = stub.Load()
    local Tips = DUI.Tips
    local line = "Heals you for 120 to 145 and deals 30 Fire damage, costs 50 Mana."
    local first = Tips.Numbers(line)
    local kb = H.garbageMadeBy(function() Tips.Numbers(line) end, 300)
    T.truthy(kb < 1, "KB of garbage from 300 repeats: " .. kb)
    T.eq(Tips.Numbers(line), first, "the same text")
    local other = Tips.Numbers("Lasts 12 sec.", { 1, 0, 0 })
    T.truthy(other:find("ff0000", 1, true), "the other color")
    T.truthy(Tips.Numbers("Lasts 12 sec.", { 0, 0, 1 }):find("0000ff", 1, true), "a new other color")
    DUI:Set("general", "accent", "custom")
    DUI:Set("general", "accentColor", { 0, 1, 0 })
    T.truthy(Tips.Numbers("Lasts 12 sec."):find("00ff00", 1, true), "the new accent")
end)

T.test("style speed: per-letter accent and gradient texts are kept until their colors change", function()
    local DUI = classLogin()
    local Style, G = DUI.Style, DUI.Gradients
    T.eq(Style.AccentSweep(), "class", "the default class gradient accent")
    local first = Style.AccentText("Daylight")
    local kb = H.garbageMadeBy(function()
        Style.AccentText("Daylight")
        G.Text("MAGE", "Frostbolt")
    end, 300)
    T.truthy(kb < 1, "KB of garbage from 300 repeats: " .. kb)
    local _, token = UnitClass("player")
    G.SetPair(token, { 1, 0, 0 }, { 0, 0, 1 })
    T.truthy(Style.AccentText("Daylight") ~= first, "the class pair changed")
    local plain = G.Text("MAGE", "Frostbolt")
    G.SetPair("MAGE", { 0, 1, 0 }, { 1, 1, 0 })
    local changed = G.Text("MAGE", "Frostbolt")
    T.truthy(changed ~= plain, "the gradient changed")
    DUI:Set("general", "gradients.invert", true)
    T.truthy(G.Text("MAGE", "Frostbolt") ~= changed, "inverted")
end)

T.test("style speed: copying a fill's masks, hex colors and list glides make no garbage", function()
    local DUI = stub.Load()
    local Style, Parts = DUI.Style, DUI.Win.Parts
    local bar = CreateFrame("StatusBar", nil, UIParent)
    bar:SetSize(100, 10)
    bar:SetStatusBarTexture(Style.BAR.fill)
    local fill = bar:GetStatusBarTexture()
    local layer = bar:CreateTexture()
    Style.SameMasks(layer, fill, true)
    local c = { 0.5, 0.25, 1 }
    Parts.Hex(c)
    -- The fake game's own mask reads make garbage the game's don't: count only the rest.
    local reads = H.garbageMadeBy(function()
        for i = 1, fill:GetNumMaskTextures() do fill:GetMaskTexture(i) end
        for i = layer:GetNumMaskTextures(), 1, -1 do layer:GetMaskTexture(i) end
    end, 300)
    local kb = H.garbageMadeBy(function()
        Style.SameMasks(layer, fill)
        Parts.Hex(c)
    end, 300) - reads
    T.truthy(kb < 1, "KB of garbage from 300 repeats, past the fake game's reads: " .. kb)
    T.eq(Parts.Hex(c), "|cff8040ff")
    -- A list eased twice hands each row the same placing function.
    local page = CreateFrame("Frame", nil, UIParent)
    page:SetSize(250, 400)
    local s = Parts.Stack(page)
    local function fill2()
        s:Begin()
        s:Row({ id = "a", text = "A" })
        s:Row({ id = "b", text = "B" })
        return s:End()
    end
    fill2()
    local real, steps = DUI.Motion.Tween, {}
    DUI.Motion.Tween = function(key, from, to, dur, step, done)
        steps[#steps + 1] = { key = key, step = step }
        return real(key, from, to, dur, step, done)
    end
    local pieces = fill2()
    s:Ease(s:Spots())
    s:Ease(s:Spots())
    DUI.Motion.Tween = real
    local mine = {}
    for _, st in ipairs(steps) do
        if st.key == pieces[1].glideKey then mine[#mine + 1] = st.step end
    end
    T.eq(#mine, 2)
    T.truthy(mine[1] == mine[2], "one placing function for the row")
end)

T.test("style speed: combo points repaint and flash without new colors", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    local function pips(n)
        local out = {}
        for i = 1, n do
            local bar = DUI.Style.Bar(UIParent)
            bar:SetSize(20, 8)
            out[i] = { bar = bar }
        end
        return out
    end
    local row = pips(3)
    local own = { colorMode = "customGradient", customGradient = DUI.Style.DefaultStops() }
    G.PaintCombo(row, own)
    G.PaintCombo(row, { colorMode = "gradient" })
    G.FlashCombo(row[1])
    tweens(DUI, 1)
    local made = colorsMadeBy(function()
        G.PaintCombo(row, own)
        G.PaintCombo(row, { colorMode = "gradient" })
        G.FlashCombo(row[1])
        for _ = 1, 10 do tweens(DUI, 0.03) end
    end)
    T.eq(made, 0, "colors made by two repaints and a flash")
    T.truthy(row[1].pair and row[1].pair[1], "the flash still has the pip's colors to work from")
end)
