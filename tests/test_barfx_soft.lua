local stub = require("stub")

-- The soft bar styles (BarFxSoft.lua): Slosh (water), Molten (soft lava) and
-- Cinders (soft embers). The fill stays a plain, readable bar; the life sits in
-- soft light inside it, at its surface and at its end.

local function setup(cfg, w, h)
    local DUI = stub.Load({})
    local Style = DUI.Style
    local bar = Style.Bar(UIParent)
    bar:SetSize(w or 200, h or 20)
    Style.AngleFill(bar, "right", 8)
    DUI.Gradients.PaintUnit(bar, "player")
    cfg = cfg or {}
    return DUI, bar, cfg, DUI.BarFx.Reader(function() return cfg end)
end

-- The textures a style lays on a bar, over its fill.
local function lights(bar)
    local fill, out = bar:GetStatusBarTexture(), {}
    local _, fillSub = fill:GetDrawLayer()
    for _, r in ipairs({ bar:GetRegions() }) do
        local layer, sub = r:GetDrawLayer()
        if r ~= fill and r:GetObjectType() == "Texture" and layer == "ARTWORK" and sub > fillSub and sub < 1 and r:IsShown() then
            out[#out + 1] = r
        end
    end
    return out
end

-- A layer's alpha as painted (its vertex color carries it, as in the client).
local function alphaOf(t) return select(4, t:GetVertexColor()) end

local SOFT = { "slosh", "molten", "cinders" }

local function media(name) return DaylightUI.MEDIA .. "barfx-" .. name .. ".png" end

-- The pattern layers: repeated along the fill, scrolled by the client.
local function patterns(bar)
    local out = {}
    for _, r in ipairs(lights(bar)) do
        if r:GetHorizTile() then out[#out + 1] = r end
    end
    return out
end

-- The scroll playing on a pattern layer, and its animation.
local function scrollOf(t)
    for _, g in ipairs({ t:GetAnimationGroups() }) do
        if g:IsPlaying() then return g, (g:GetAnimations()) end
    end
end

local function run(DUI, seconds)
    -- No driver yet when nothing has reacted (a hit on Molten lights nothing).
    if not DUI.Motion.Driver() then return end
    for _ = 1, math.floor(seconds / 0.05 + 0.5) do stub.RunOnUpdate(DUI.Motion.Driver(), 0.05) end
end

-- A PNG's width and height, read from its header.
local function pngSize(file)
    local path = file:gsub("^Interface\\AddOns\\DaylightUI\\", ""):gsub("\\", "/")
    local fh = assert(io.open(path, "rb"), path)
    local head = fh:read(24)
    fh:close()
    local function be(i) local a, b, c, d = head:byte(i, i + 3); return ((a * 256 + b) * 256 + c) * 256 + d end
    return be(17), be(21)
end
-- ---- The soft styles: Slosh (water), Molten (soft lava), Cinders (soft embers) ----

local function find(bar, file)
    for _, r in ipairs(lights(bar)) do
        if r:GetTexture() == file then return r end
    end
end

T.test("Cinders is pinned to the end like Embers, with its own soft sheet", function()
    local DUI, bar, cfg, read = setup({ style = "cinders" })
    local BarFx = DUI.BarFx
    DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
    T.eq(BarFx.StyleOf(bar), "cinders")
    local fill = bar:GetStatusBarTexture()
    local motes = find(bar, DUI.MEDIA .. "barfx-cinders.png")
    T.truthy(motes, "its own sheet of soft motes")
    T.eq(motes:GetWidth(), 20 * BarFx.SHEET_SPAN, "as wide as its art")
    T.eq(motes:GetBlendMode(), "ADD")
    local glow = find(bar, BarFx.GLOW)
    T.truthy(glow, "a glow behind the end")
    T.eq(glow:GetWidth(), 20 * BarFx.CINDERS_GLOW, "reaching five bar heights back")
    T.truthy(find(bar, BarFx.BLOOM), "a bloom on the end")
    T.truthy(find(bar, BarFx.DEPTH), "sheen and shade over the fill")
    for _, r in ipairs(lights(bar)) do
        if r:GetTexture() ~= BarFx.DEPTH then
            T.eq(r:GetNumPoints(), 2, "pinned by one side")
            local point, rel = r:GetPoint(1)
            T.eq(rel, fill, "to the fill")
            T.eq(point, "TOPRIGHT", "at its moving end")
            T.eq(r.__vertexOffsets[4][1], -8, "leaning back with the angled end")
        end
        T.truthy(r:GetBlendMode() ~= "MOD", "never MOD")
    end
    T.truthy(#lights(bar) <= 8, "at most 8 textures")
    -- Its motion is the client's: a flipbook on its own long loop.
    bar:SetSize(200, 8)
    DUI.BarFx.Apply(bar)
    T.truthy(find(bar, DUI.MEDIA .. "barfx-cinders-thin.png"), "the thin sheet on a thin bar")
    bar:SetReverseFill(true)
    DUI.Style.AngleFill(bar, "left", 4)
    local turned = find(bar, DUI.MEDIA .. "barfx-cinders-thin-l.png")
    T.truthy(turned, "turned around for a leftward bar")
    T.eq((turned:GetPoint(1)), "TOPLEFT", "pinned to the left end")
end)

T.test("Cinders brightens on a hit, swells on a heal, then lets Lua rest", function()
    local DUI, bar, cfg, read = setup({ style = "cinders", react = true })
    local BarFx = DUI.BarFx
    BarFx.Track(bar, "health", nil, "player", nil, read)
    local motes, glow, bloom = find(bar, DUI.MEDIA .. "barfx-cinders.png"), find(bar, BarFx.GLOW), find(bar, BarFx.BLOOM)
    local m0, g0, w0 = alphaOf(motes), alphaOf(glow), bloom:GetWidth()
    T.truthy(m0 > 0 and m0 < 1, "the motes rest below full, so a hit can lift them")
    BarFx.Kick(bar, -1)
    stub.RunOnUpdate(DUI.Motion.Driver(), 0.02)
    T.truthy(alphaOf(motes) > m0, "a hit lifts the motes")
    T.truthy(alphaOf(glow) > g0, "and the glow")
    T.truthy(bloom:GetWidth() > w0, "and widens the bloom")
    BarFx.Kick(bar, -1)
    BarFx.Kick(bar, 1)
    DUI.Gradients.PaintUnit(bar, "player")
    bar:Hide(); bar:Show()
    stub.RunOnUpdate(DUI.Motion.Driver(), 0.02)
    T.truthy(alphaOf(glow) > g0, "a heal lifts the glow")
    for _ = 1, 15 do stub.RunOnUpdate(DUI.Motion.Driver(), 0.1) end
    T.near(alphaOf(motes), m0, 0.001, "back to rest")
    T.near(alphaOf(glow), g0, 0.001)
    T.near(bloom:GetWidth(), w0, 0.001)
    T.isnil(DUI.Motion.Driver().__scripts.OnUpdate, "then no Lua runs")
end)

-- A health bar colored by its health has secret colors all the time, in and
-- out of a fight: the soft styles light it in the accent instead of leaving
-- every health bar still while the power bars move.
T.test("the soft styles still play on a fill whose colors are secret", function()
    for _, key in ipairs({ "cinders", "molten", "slosh" }) do
        local DUI, bar, _, read = setup({ style = key })
        DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
        T.truthy(#lights(bar) > 0, key .. ": shows with plain colors")
        local s = stub.Secret(0.5)
        DUI.Style.NoteFillRGB(bar:GetStatusBarTexture(), s, s, s)
        T.truthy(#lights(bar) > 0, key .. ": still shows with secret colors")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
end)

-- Seen in game: asked from Lua for a TextureCoordTranslation, this client hands
-- back a plain Animation with no SetOffset, so a scroll built that way errors.
T.test("the client makes no texture-scrolling animation from Lua", function()
    stub.Load({})
    local t = UIParent:CreateTexture()
    local a = t:CreateAnimationGroup():CreateAnimation("TextureCoordTranslation")
    T.eq(a:GetObjectType(), "Animation", "a plain animation")
    T.isnil(a.SetOffset, "with no SetOffset")
end)

T.test("Slosh, Molten and Cinders are in every bar's style list", function()
    local DUI = stub.Load({})
    local values, order = DUI.BarFx.Choices(true)
    local at = {}
    for i, k in ipairs(order) do at[k] = i end
    for _, key in ipairs(SOFT) do T.truthy(values[key] and at[key], key) end
    T.truthy(at.slosh < at.molten and at.molten < at.cinders, "in that order")
    T.eq(values.slosh, "Slosh"); T.eq(values.molten, "Molten"); T.eq(values.cinders, "Cinders")
end)

T.test("Molten's seams drift on their own, stay still on a hit and warm on a heal", function()
    local DUI, bar, _, read = setup({ style = "molten", react = true }, 240, 30)
    local BarFx = DUI.BarFx
    BarFx.Track(bar, "health", nil, "player", nil, read)
    T.eq(BarFx.StyleOf(bar), "molten")
    local seam, seamB, crust
    for _, r in ipairs(patterns(bar)) do
        if r:GetTexture() == media("seam") then seam = r
        elseif r:GetTexture() == media("seam-b") then seamB = r
        elseif r:GetTexture() == media("crust") then crust = r end
    end
    T.truthy(seam and seamB and crust, "two seam layers and the crust, repeated along the fill")
    T.eq(crust:GetBlendMode(), "BLEND"); T.eq(seam:GetBlendMode(), "ADD")
    for _, r in ipairs({ seam, seamB, crust }) do
        local g, a = scrollOf(r)
        T.truthy(g, "drifting: the client runs it")
        T.eq(a:GetObjectType(), "TextureCoordTranslation", "a scroll made from the XML template")
        T.eq((a:GetOffset()), -1, "one whole tile toward the end each loop")
        T.eq(g:GetLooping(), "REPEAT")
        T.eq(r:GetNumPoints(), 1, "laid over the whole fill")
    end
    local _, a = scrollOf(seam)
    T.near(a:GetDuration(), 256 / 3, 0.01, "3 px a second on a 30 px bar")
    local _, b = scrollOf(seamB)
    T.near(b:GetDuration(), 256 / 5.5, 0.01, "the second copy drifts faster, so the seams change shape")
    T.truthy(#lights(bar) <= 8, "at most 8 textures")
    local s0, b0 = alphaOf(seam), alphaOf(seamB)
    local ends = {}
    for _, r in ipairs(lights(bar)) do ends[r] = alphaOf(r) end
    BarFx.Kick(bar, -1)
    run(DUI, 0.05)
    for r, a in pairs(ends) do T.near(alphaOf(r), a, 0.001, "a hit lights nothing") end
    BarFx.Kick(bar, 1)
    run(DUI, 0.05)
    T.truthy(alphaOf(seam) > s0, "a heal warms the seams")
    run(DUI, 1.5)
    T.near(alphaOf(seam), s0, 0.001, "and they settle")
    T.isnil(DUI.Motion.Driver().__scripts.OnUpdate, "then no Lua runs")
end)

-- "very readable": nothing reaches past the fill, nothing darkens it past
-- SHADE_MAX, and a line marks the moving end.
T.test("the soft styles never hide where a bar ends", function()
    for _, key in ipairs(SOFT) do
        for _, shape in ipairs({ "angled", "square", "empty", "leftward" }) do
            local DUI, bar, _, read = setup({ style = key, react = true }, 240, 30)
            local fill = bar:GetStatusBarTexture()
            if shape == "square" then DUI.Style.AngleFill(bar, nil) end
            if shape == "empty" then bar:SetValue(0) end
            if shape == "leftward" then bar:SetReverseFill(true); DUI.Style.AngleFill(bar, "left", 8) end
            DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
            DUI.BarFx.Kick(bar, -1)
            run(DUI, 0.05)
            local endLine
            for _, r in ipairs(lights(bar)) do
                local name = key .. " " .. shape .. " " .. tostring(r:GetTexture())
                local _, rel = r:GetPoint(1)
                T.eq(rel, fill, name .. ": anchored to the fill, so it can't reach past it")
                local r1, g1, b1, a = r:GetVertexColor()
                if r:GetBlendMode() == "BLEND" and r1 + g1 + b1 == 0 then
                    T.truthy(a <= DUI.BarFx.SHADE_MAX, name .. ": never darker than SHADE_MAX")
                end
                if r:GetTexture() == DUI.BarFx.WHITE and r:GetNumPoints() == 2 then endLine = r end
                T.truthy(r:GetNumMaskTextures() <= 3, name .. ": never a fourth mask")
            end
            -- Slosh's water meets the glass at its end with no line drawn on it.
            if key == "slosh" then
                T.isnil(endLine, key .. " " .. shape .. ": no line on the end")
            else
                T.truthy(endLine, key .. " " .. shape .. ": a line on the end")
                local point = endLine and endLine:GetPoint(1)
                T.eq(point, shape == "leftward" and "TOPLEFT" or "TOPRIGHT", key .. " " .. shape .. ": on the moving end")
            end
        end
    end
end)

-- "striking, high resolution": art drawn at a bar's size or better, and the
-- patterns repeated, never stretched with the value.
T.test("the soft styles' art is drawn at a bar's real size or better", function()
    for _, key in ipairs(SOFT) do
        for _, h in ipairs({ 30, 10 }) do
            local DUI, bar, _, read = setup({ style = key }, 240, h)
            DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
            for _, r in ipairs(lights(bar)) do
                local file = r:GetTexture()
                if type(file) == "string" and file:find("barfx%-")
                    and not (file:find("glow") or file:find("band") or file:find("depth") or file:find("flare")) then
                    local _, fh = pngSize(file)
                    local B = DUI.BarFx
                    local rows = file:find("cinders") and fh / (B.CINDERS_FRAMES / B.CINDERS_COLS) or fh
                    local covers = (file:find("air") or file:find("surfglow")) and B.SLOSH_SPAN * h or h
                    T.truthy(rows >= covers, key .. " " .. h .. ": " .. file .. " has " .. rows .. " rows for " .. covers .. " px of bar")
                end
            end
            for _, r in ipairs(patterns(bar)) do
                if h < DUI.BarFx.THIN and r:GetTexture() == DUI.BarFx.BUBBLES then
                    T.eq(r:GetAlpha(), 0, key .. ": no bubbles squashed into a thin bar")
                elseif h < DUI.BarFx.THIN then T.truthy(r:GetTexture():find("%-thin"), key .. ": the thin tile on a thin bar") end
            end
            if key ~= "cinders" then T.truthy(#patterns(bar) >= 2, key .. ": its patterns repeat along the bar") end
        end
    end
end)

T.test("after a loading screen the soft styles start over", function()
    for _, key in ipairs(SOFT) do
        local DUI, bar, _, read = setup({ style = key })
        DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
        local groups = {}
        for _, r in ipairs(lights(bar)) do
            for _, g in ipairs({ r:GetAnimationGroups() }) do if g:IsPlaying() then groups[#groups + 1] = g end end
        end
        for _, g in ipairs({ bar:GetAnimationGroups() }) do if g:IsPlaying() then groups[#groups + 1] = g end end
        T.truthy(#groups > 0, key .. ": something plays")
        local stops = 0
        for _, g in ipairs(groups) do
            local stop = g.Stop
            g.Stop = function(self) stops = stops + 1; return stop(self) end
        end
        stub.FireEvent("LOADING_SCREEN_DISABLED")
        T.truthy(stops >= #groups, key .. ": every one stopped and")
        for _, g in ipairs(groups) do T.truthy(g:IsPlaying(), key .. ": played again") end
    end
end)

-- Forty raid tiles in a soft style, all hit (Molten: healed, since a hit
-- lights nothing there) in the same moment.
T.test("a raid of soft bars all hit at once runs one driver, then rests", function()
    for _, key in ipairs(SOFT) do
        local DUI = stub.Load({})
        local read = DUI.BarFx.Reader(function() return { style = key, react = true } end)
        local bars = {}
        for i = 1, 40 do
            local bar = DUI.Style.Bar(UIParent)
            bar:SetSize(80, 30)
            DUI.Style.AngleFill(bar, "right", 8)
            DUI.Gradients.PaintUnit(bar, "player")
            DUI.BarFx.Track(bar, "health", "raid", "raid" .. i, nil, read)
            bars[i] = bar
        end
        for i = 1, 40 do DUI.BarFx.Kick(bars[i], key == "molten" and 1 or -1) end
        T.truthy(DUI.Motion.Driver().__scripts.OnUpdate, key .. ": reacting")
        run(DUI, 1.5)
        T.isnil(DUI.Motion.Driver().__scripts.OnUpdate, key .. ": the driver is gone after")
    end
end)

T.test("hit, heal and hit with a repaint and a hide in between leave nothing lit or tipped", function()
    for _, key in ipairs(SOFT) do
        local DUI, bar, _, read = setup({ style = key, react = true }, 240, 30)
        DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
        local rest = {}
        for _, r in ipairs(lights(bar)) do rest[r] = { alphaOf(r), r:GetWidth() } end
        DUI.BarFx.Kick(bar, -1)
        run(DUI, 0.05)
        DUI.BarFx.Kick(bar, 1)
        DUI.Gradients.PaintUnit(bar, "player")
        bar:Hide(); bar:Show()
        DUI.BarFx.Kick(bar, -1)
        run(DUI, 2)
        for r, v in pairs(rest) do
            local name = key .. ": " .. tostring(r:GetTexture())
            T.near(alphaOf(r), v[1], 0.001, name .. " back to rest")
            T.near(r:GetWidth(), v[2], 0.001, name .. " its size too")
            for i = 1, 4 do T.eq(((r.__vertexOffsets or {})[i] or { 0, 0 })[2], 0, name .. " level") end
        end
        T.isnil(DUI.Motion.Driver().__scripts.OnUpdate, key .. ": no Lua runs")
    end
end)

T.test("a bar cut at both ends takes no fourth mask", function()
    for _, key in ipairs(SOFT) do
        local DUI, bar, _, read = setup({ style = key }, 240, 30)
        local fill = bar:GetStatusBarTexture()
        for _ = 1, 3 - fill:GetNumMaskTextures() do fill:AddMaskTexture(bar:CreateMaskTexture()) end
        DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
        T.eq(DUI.BarFx.StyleOf(bar), key)
        for _, r in ipairs(lights(bar)) do T.truthy(r:GetNumMaskTextures() <= 3, key) end
    end
end)

-- Seen in game: 128 frames over 18 s stepped about 7 times a second and the
-- motes looked choppy. A flipbook needs about 30 a second to glide.
T.test("the soft styles' flipbooks step at least 30 times a second", function()
    for _, key in ipairs(SOFT) do
        local DUI, bar, _, read = setup({ style = key }, 240, 30)
        DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
        for _, g in ipairs({ bar:GetAnimationGroups() }) do
            for _, a in ipairs({ g:GetAnimations() }) do
                if a:GetObjectType() == "FlipBook" then
                    local fps = a:GetFlipBookFrames() / a:GetDuration()
                    T.truthy(fps >= 30, key .. ": " .. string.format("%.1f", fps) .. " frames a second")
                end
            end
        end
    end
end)

-- Seen in game: Molten's end washed out to white. Its bloom was Comet's flash,
-- bright over most of its width and all of the bar's height; the mock-up's is
-- a small round light fading straight from its middle.
T.test("the soft styles' end wears the mock-up's round bloom, not Comet's flash", function()
    for _, key in ipairs({ "molten", "cinders" }) do
        local DUI, bar, _, read = setup({ style = key }, 240, 30)
        DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
        local bloom
        for _, r in ipairs(lights(bar)) do
            T.truthy(r:GetTexture() ~= DUI.BarFx.FLARE, key .. ": not Comet's flash")
            if r:GetTexture() == DUI.BarFx.BLOOM then bloom = r end
        end
        T.truthy(bloom, key .. ": its own bloom")
        T.near(bloom:GetWidth(), 30 * DUI.BarFx.BLOOM_SPAN, 0.01, key .. ": 1.5 bar heights back from the end's middle")
    end
end)

-- Seen in game: at the mock-up's strengths Molten's end washed out nearly
-- white on a player bar. Molten's and Cinders' end light rests at half of them.
T.test("Molten's and Cinders' ends glow softly, never washing the end out", function()
    for key, want in pairs({ molten = 0.20, cinders = 0.21 }) do
        local DUI, bar, _, read = setup({ style = key }, 240, 30)
        DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
        local glow, bloom
        for _, r in ipairs(lights(bar)) do
            if r:GetTexture() == DUI.BarFx.GLOW then glow = r elseif r:GetTexture() == DUI.BarFx.BLOOM then bloom = r end
        end
        T.near(alphaOf(glow), want, 0.001, key .. ": the glow")
        T.near(alphaOf(bloom), 0.30, 0.001, key .. ": the round light on the end")
    end
end)

-- The line on the end is a soft edge in the bar's own color, fading back
-- from the end, never a hard white rule (on a dark fill a white line read as
-- a scratch across the bar).
T.test("the soft styles' end line is a soft edge in the bar's color, not a white rule", function()
    for _, key in ipairs({ "molten", "cinders" }) do
        for _, reverse in ipairs({ false, true }) do
            local DUI, bar, _, read = setup({ style = key }, 240, 30)
            bar:SetReverseFill(reverse)
            DUI.Style.NoteFill(bar:GetStatusBarTexture(), { 0.5, 0.1, 0.02 }, { 0.9, 0.35, 0.1 })
            DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
            DUI.BarFx.Apply(bar)
            local where = key .. (reverse and ", filling left" or "")
            local line
            for _, r in ipairs(lights(bar)) do
                if r:GetTexture() == DUI.BarFx.WHITE then line = r end
            end
            T.truthy(line, where .. ": has its end line")
            local g = line and line.__gradient
            T.truthy(g, where .. ": the line fades instead of one flat color")
            if g then
                local back, front = g[2], g[3]
                if reverse then back, front = front, back end
                T.near(back.a, 0, 0.001, where .. ": clear on the side away from the end")
                T.truthy(front.a <= 0.6, where .. ": soft at the end, not full strength")
                T.truthy(front.b < 0.6, where .. ": keeps the fill's hue, not white")
            end
        end
    end
end)

-- Seen in game: a thin line of the fill showed along the top of Slosh's dark
-- surface. The cut that keeps a light inside its bar was the game's 8 x 8
-- white square stretched over the bar, and the client blurs a stretched
-- mask's edge by half a texel: about 1.4 px on a 22 px bar, 15 px at its ends.
T.test("the cut inside a bar is sharp to the pixel at its edges", function()
    local DUI, bar, _, read = setup({ style = "slosh" }, 360, 30)
    DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
    local fill, seen = bar:GetStatusBarTexture(), 0
    for _, r in ipairs(lights(bar)) do
        for i = 1, r:GetNumMaskTextures() do
            local m = r:GetMaskTexture(i)
            local _, rel = m:GetPoint(1)
            if rel == bar then
                seen = seen + 1
                local file = m:GetTexture()
                T.eq(file, DUI.Style.MASK_SOLID, "a large white image, not the 8 x 8 square")
                local w, h = pngSize(file)
                T.truthy(360 / w / 2 < 1 and 30 / h / 2 < 1, "half a texel stays under a pixel")
            end
        end
    end
    T.truthy(seen > 0, "the surface wears the cut")
end)

-- Flip runs each drifting pattern the other way, on a bar filling either way.
T.test("Flip direction turns Slosh's and Molten's drift around, on bars filling either way", function()
    for _, style in ipairs({ "slosh", "molten" }) do
        for _, leftward in ipairs({ false, true }) do
            local DUI, bar, cfg, read = setup({ style = style }, 240, 30)
            if leftward then bar:SetReverseFill(true); DUI.Style.AngleFill(bar, "left", 8) end
            DUI.BarFx.Track(bar, "health", nil, "player", nil, read)
            local before = {}
            for i, r in ipairs(patterns(bar)) do
                local _, a = scrollOf(r)
                before[i] = (a:GetOffset())
            end
            T.truthy(#before >= 2, style)
            cfg.flip = true
            DUI.BarFx.Apply(bar)
            for i, r in ipairs(patterns(bar)) do
                local g, a = scrollOf(r)
                T.truthy(g, style .. ": still drifting")
                T.eq((a:GetOffset()), -before[i], style .. (leftward and " (leftward)" or "") .. ": drifts the other way")
            end
        end
    end
end)

-- Slosh's water only: above the waterline the fill is cut away, so the bar's
-- own empty part shows there, whatever its texture or color.

-- ---- Slosh's water: a wave that runs along the bar, bounces and settles ----

T.test("the wave field keeps its volume, bounces and settles", function()
    local DUI = stub.Load({})
    local Wave = DUI.BarFx.Wave
    T.truthy(Wave, "the wave field")
    local f = Wave.New(24)
    T.isnil(Wave.Step(f, 0.016) or nil, "a new field sleeps")
    Wave.Kick(f, Wave.HIT, -1)
    local function mean()
        local s = 0.5 * (f.h[1] + f.h[f.n])
        for i = 2, f.n - 1 do s = s + f.h[i] end
        return s / (f.n - 1)
    end
    local t = 0
    local function run(to) while t < to - 1e-9 do Wave.Step(f, 1 / 60); t = t + 1 / 60 end end
    run(0.1)
    T.truthy(math.abs(mean()) < 1e-9, "the water's volume is kept")
    local endAt = Wave.Sample(f, 1)
    T.truthy(endAt < Wave.Sample(f, 0), "a hit pushes the far end down first")
    T.truthy(Wave.Speed(f, 1) ~= 0, "and it moves")
    -- It runs to the other end and comes back: the end that went down rises past level.
    local rose = false
    while t < 1.2 do run(t + 1 / 60); if Wave.Sample(f, 1) > 0 then rose = true end end
    T.truthy(rose, "it bounces back")
    run(4)
    T.isnil(Wave.Step(f, 1 / 60) or nil, "asleep again")
    for i = 1, f.n do T.eq(f.h[i], 0, "exactly level"); T.eq(f.v[i], 0, "and still") end
    -- A long hitch is stepped as a short frame, never blown up.
    Wave.Kick(f, Wave.HEAL, 1)
    Wave.Step(f, 1)
    for i = 1, f.n do T.truthy(math.abs(f.h[i]) < Wave.MAX, "a hitch stays in bounds") end
    -- A poisoned field is put level.
    f.h[3] = 0 / 0
    Wave.Step(f, 1 / 60)
    for i = 1, f.n do T.eq(f.h[i], 0, "a bad number is put level") end
end)

-- Slosh's glass slices, end first: { air, glow } each, only those shown.
local function slices(bar)
    local air, glow = {}, {}
    for _, r in ipairs(lights(bar)) do
        if r:GetTexture() == DaylightUI.BarFx.AIR then air[#air + 1] = r end
        if r:GetTexture() == DaylightUI.BarFx.SURFGLOW then glow[#glow + 1] = r end
    end
    -- Nearest the fill's end first.
    local function far(t) return math.abs(select(4, t:GetPoint(1))) end
    table.sort(air, function(a, b) return far(a) < far(b) end)
    table.sort(glow, function(a, b) return far(a) < far(b) end)
    return air, glow
end

-- How far a slice's side is moved up (positive) or down: its near (end) and far side.
local function lift(t, flipped)
    local o = t.__vertexOffsets or {}
    local l, r = (o[1] or { 0, 0 })[2], (o[3] or { 0, 0 })[2]
    if flipped then return l, r end
    return r, l
end

local function runWaves(DUI, seconds)
    -- The water's driver and the tweens that fade a reaction, frame by frame.
    local d, m = DUI.BarFx.WaveDriver(), DUI.Motion.Driver()
    for _ = 1, math.floor(seconds / (1 / 60) + 0.5) do
        if d.__scripts.OnUpdate then stub.RunOnUpdate(d, 1 / 60) end
        if m and m.__scripts.OnUpdate then stub.RunOnUpdate(m, 1 / 60) end
    end
end

T.test("Slosh puts no mask on the fill and animates no mask", function()
    local DUI, bar, cfg, read = setup({ style = "molten" }, 240, 30)
    local BarFx = DUI.BarFx
    local fill = bar:GetStatusBarTexture()
    BarFx.Track(bar, "health", nil, "player", nil, read)
    local own = fill:GetNumMaskTextures()
    cfg.style = "slosh"
    BarFx.Apply(bar)
    T.eq(fill:GetNumMaskTextures(), own, "the fill wears only what its own shape needs")
    BarFx.Kick(bar, -1)
    runWaves(DUI, 0.2)
    T.eq(fill:GetNumMaskTextures(), own, "a wave cuts nothing out of it either")
    for _, g in ipairs({ bar:GetAnimationGroups() }) do
        for _, a in ipairs({ g:GetAnimations() }) do
            local t = a.GetTarget and a:GetTarget()
            T.truthy(not (t and t:GetObjectType() == "MaskTexture"), "no mask is animated")
        end
    end
end)

T.test("Slosh covers the air above its water with glass, not the bar's empty part", function()
    for _, shape in ipairs({ "angled", "square", "leftward" }) do
        local DUI, bar, _, read = setup({ style = "slosh" }, 240, 30)
        local BarFx = DUI.BarFx
        if shape == "square" then DUI.Style.AngleFill(bar, nil) end
        if shape == "leftward" then bar:SetReverseFill(true); DUI.Style.AngleFill(bar, "left", 8) end
        local fill = bar:GetStatusBarTexture()
        BarFx.Track(bar, "health", nil, "player", nil, read)
        local air, glow = slices(bar)
        T.eq(#air, 12, shape .. ": a 240 x 30 bar is covered by 12 slices")
        T.eq(#glow, #air, shape .. ": each with its surface light")
        local side = shape == "leftward" and "LEFT" or "RIGHT"
        local sum = 0
        for k, t in ipairs(air) do
            local p1, rel, p2, x, y = t:GetPoint(1)
            T.eq(rel, fill, shape .. ": laid on the fill")
            T.eq(p1, "TOP" .. side); T.eq(p2, "TOP" .. side)
            T.truthy(math.abs(math.abs(x) - (k - 1) * 20) < 1e-6, shape .. ": back from the end, side by side")
            T.truthy(math.abs(y - BarFx.SLOSH_ABOVE * 30) < 1e-6, shape .. ": reaching over the bar's top")
            sum = sum + t:GetWidth()
            T.eq(t:GetBlendMode(), "BLEND", "glass, laid over")
            T.eq(select(4, t:GetVertexColor()), 1, "whole")
            T.truthy(t:GetNumMaskTextures() >= 1, shape .. ": cut by the bar's shape")
            local _, sub = t:GetDrawLayer()
            for _, c in ipairs(patterns(bar)) do T.truthy(sub > select(2, c:GetDrawLayer()), "over the light inside the water") end
        end
        T.truthy(math.abs(sum - 240) < 1e-6, shape .. ": the whole bar's length")
        for _, t in ipairs(air) do
            local near, far = lift(t)
            T.eq(near, 0); T.eq(far, 0, shape .. ": level at rest")
        end
        T.isnil(BarFx.WaveDriver().__scripts.OnUpdate, shape .. ": no Lua at rest")
    end
end)

T.test("a hit sends a wave along Slosh that bounces back and settles", function()
    for _, flipped in ipairs({ false, true }) do
        local DUI, bar, cfg, read = setup({ style = "slosh", react = true, flip = flipped }, 240, 30)
        local BarFx = DUI.BarFx
        BarFx.Track(bar, "health", nil, "player", nil, read)
        local air, glow = slices(bar)
        BarFx.Kick(bar, -1)
        T.truthy(BarFx.WaveDriver().__scripts.OnUpdate, "the water moves")
        runWaves(DUI, 0.1)
        local endNear = lift(air[1], flipped)
        local _, farFar = lift(air[#air], flipped)
        T.truthy(endNear < 0, "a hit pushes the water down at the end first")
        T.truthy(farFar > endNear, "and up at the far end")
        for k = 1, #air - 1 do
            local _, far = lift(air[k], flipped)
            local near = lift(air[k + 1], flipped)
            T.truthy(math.abs(far - near) < 1e-9, "neighbouring slices meet: one smooth surface")
        end
        for _, t in ipairs(air) do
            local a, b = lift(t, flipped)
            T.truthy(a <= BarFx.SLOSH_GAP * 30 and a >= -(BarFx.SLOSH_LOW - BarFx.SLOSH_GAP) * 30, "never past the glass")
            T.truthy(b <= BarFx.SLOSH_GAP * 30 and b >= -(BarFx.SLOSH_LOW - BarFx.SLOSH_GAP) * 30, "never past the glass")
        end
        local rose = false
        for _ = 1, 60 do
            runWaves(DUI, 1 / 60)
            if lift(air[1], flipped) > 0 then rose = true end
        end
        T.truthy(rose, "the wave comes back and lifts the end")
        runWaves(DUI, 6)
        T.isnil(BarFx.WaveDriver().__scripts.OnUpdate, "then no Lua runs")
        for _, t in ipairs(air) do
            for i = 1, 4 do T.eq(((t.__vertexOffsets or {})[i] or { 0, 0 })[2], 0, "level again") end
        end
        BarFx.Kick(bar, 1)
        runWaves(DUI, 0.1)
        T.truthy(lift(air[1], flipped) > 0, "a heal lifts the end first")
    end
end)

T.test("Slosh's bubbles rise and its foam shows only on a moving crest", function()
    local DUI, bar, _, read = setup({ style = "slosh", react = true }, 240, 30)
    local BarFx = DUI.BarFx
    BarFx.Track(bar, "health", nil, "player", nil, read)
    local bubbles = find(bar, BarFx.BUBBLES)
    T.truthy(bubbles, "bubbles in the water")
    local g, a = scrollOf(bubbles)
    T.truthy(g, "rising on their own")
    local _, v = a:GetOffset()
    T.truthy(v > 0, "upward")
    T.eq(select(1, a:GetOffset()), 0, "straight up")
    local rest = alphaOf(bubbles)
    local _, glow = slices(bar)
    local base = alphaOf(glow[1])
    for _, t in ipairs(glow) do T.eq(alphaOf(t), base, "no foam at rest") end
    BarFx.Kick(bar, -1)
    runWaves(DUI, 0.05)
    T.truthy(alphaOf(bubbles) > rest, "a hit stirs up more bubbles")
    local most = 0
    for _, t in ipairs(glow) do most = math.max(most, alphaOf(t)) end
    T.truthy(most > base, "the crest moving fastest foams")
    runWaves(DUI, 6)
    for _, t in ipairs(glow) do T.eq(alphaOf(t), base, "no foam once it settles") end
    T.eq(alphaOf(bubbles), rest, "and the bubbles calm down")
end)

T.test("Slosh's water is put level when its bar hides, its unit changes or a loading screen ends", function()
    for _, how in ipairs({ "hide", "unit", "loading", "style" }) do
        local DUI, bar, cfg, read = setup({ style = "slosh", react = true }, 240, 30)
        local BarFx = DUI.BarFx
        BarFx.Track(bar, "health", nil, "player", nil, read)
        local air = slices(bar)
        BarFx.Kick(bar, -1)
        runWaves(DUI, 0.1)
        T.truthy(lift(air[1]) ~= 0, how .. ": moving")
        if how == "hide" then bar:Hide() end
        if how == "unit" then BarFx.SetUnit(bar, "target") end
        if how == "loading" then BarFx.Restart() end
        if how == "style" then cfg.style = "molten"; BarFx.Apply(bar); cfg.style = "slosh"; BarFx.Apply(bar) end
        runWaves(DUI, 1 / 60)
        for _, t in ipairs(air) do
            for i = 1, 4 do T.eq(((t.__vertexOffsets or {})[i] or { 0, 0 })[2], 0, how .. ": level at once") end
        end
        T.isnil(BarFx.WaveDriver().__scripts.OnUpdate, how .. ": the driver stops")
    end
end)

T.test("a raid of Slosh tiles all hit at once moves its water lightly, then rests", function()
    local DUI = stub.Load({})
    local BarFx = DUI.BarFx
    local read = BarFx.Reader(function() return { style = "slosh", react = true } end)
    local bars = {}
    for i = 1, 40 do
        local bar = DUI.Style.Bar(UIParent)
        bar:SetSize(80, 30)
        DUI.Style.AngleFill(bar, "right", 8)
        DUI.Gradients.PaintUnit(bar, "player")
        BarFx.Track(bar, "health", "raid", "raid" .. i, nil, read)
        bars[i] = bar
    end
    local air = slices(bars[1])
    T.eq(#air, BarFx.SLOSH_FEWEST, "a small tile has the fewest slices")
    for i = 1, 40 do BarFx.Kick(bars[i], -1) end
    -- A frame shorter than a 30th of a second moves nothing yet.
    local d = BarFx.WaveDriver()
    local function moved()
        local n = 0
        for i = 1, 40 do
            for _, t in ipairs((slices(bars[i]))) do
                if ((t.__vertexOffsets or {})[3] or { 0, 0 })[2] ~= 0 then n = n + 1 end
            end
        end
        return n
    end
    stub.RunOnUpdate(d, 1 / 120)
    T.eq(moved(), 0, "raid tiles don't move their water every frame")
    stub.RunOnUpdate(d, 1 / 30)
    T.truthy(moved() > 0, "they do 30 times a second")
    for _ = 1, 6 * 30 do
        if not d.__scripts.OnUpdate then break end
        stub.RunOnUpdate(d, 1 / 30)
    end
    T.isnil(d.__scripts.OnUpdate, "one driver for all of them, gone once the water is level")
end)

-- Anything see-through in Slosh's glass lets the bubbles and the light in the
-- water below show up as faint rings in the bar's empty-looking top.
local function glassIsSolid(path)
    local img = require("png").read(path)
    local surf = math.floor((DaylightUI.BarFx.SLOSH_ABOVE + DaylightUI.BarFx.SLOSH_GAP) / DaylightUI.BarFx.SLOSH_SPAN * img.height)
    for y = 0, surf - 2 do
        for x = 0, img.width - 1 do
            local _, _, _, a = img:get(x, y)
            if a < 255 then return false, y, a end
        end
    end
    return true
end

T.test("Slosh's glass is solid above the water, so nothing in the water shows through it", function()
    stub.Load({})
    local ok, row, a = glassIsSolid("Media/barfx-air.png")
    T.truthy(ok, "row " .. tostring(row) .. " is only " .. tostring(a) .. " of 255")
end)
