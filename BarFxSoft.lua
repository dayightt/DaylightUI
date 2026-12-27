-- The soft styles: Slosh (water), Molten (soft lava) and Cinders (soft
-- embers). The fill stays a plain, readable bar: its color, its edge and its
-- value are untouched. The life sits in soft light inside it, at its surface
-- and at its end. Every layer is anchored to the fill and cut by its masks,
-- so nothing reaches past where a bar ends. At rest the client runs every
-- motion (animation groups); a hit or a heal is a short tween. Nothing reads
-- the bar's value.

local _, DUI = ...
local Style, BarFx, L = DUI.Style, DUI.BarFx, DUI.L
local M = DUI.MEDIA

BarFx.GLOW = M .. "barfx-glow.png"       -- a glow rising toward the end
BarFx.DEPTH = M .. "barfx-depth.png"     -- sheen on top, shade below
BarFx.BAND = M .. "barfx-band.png"       -- the band a heal runs along the fill
BarFx.BLOOM = M .. "barfx-bloom.png"     -- a round light on the end, fading straight from its middle
BarFx.HOT = { 1, 0.93, 0.70 }            -- the second color is mixed toward this to light with
BarFx.HOT_MIX = 0.6
BarFx.SHADE_MAX = 0.34                   -- the darkest any layer makes the fill
BarFx.BLOOM_SPAN = 3                     -- the bloom on the end, in bar heights
BarFx.CINDERS_GLOW = 5                   -- how far back the end's glow reaches, in bar heights
BarFx.MOLTEN_GLOW = 4
-- The motes' sheet: 272 frames, 8 a row, over 9 s (about 30 a second; 128
-- frames over 18 s stepped too slowly and looked choppy in game).
BarFx.CINDERS_LOOP, BarFx.CINDERS_FRAMES, BarFx.CINDERS_COLS = 9, 272, 8
-- Its rows down the whole image: empty ones after the last frame make the
-- sheet a power of two tall, since some clients draw an odd-sized image as a
-- green box.
BarFx.CINDERS_ROWS = 64
BarFx.MOTES_REST = 0.5                   -- the motes' sheet peaks at twice what shows at rest
-- The pattern tiles' widths: the client repeats a tile at its file's width
-- (seen in game), so each is drawn as wide as one repeat (tools/make_barfx.py).
BarFx.TILE_WIDE, BarFx.TILE_THIN = 256, 128

local WHITE, BLACK = { 1, 1, 1 }, { 0, 0, 0 }
local Mix, Pin, Lean = BarFx.Mix, BarFx.Pin, BarFx.Lean

local function hotOf(s, hi) return Mix(hi, BarFx.HOT, BarFx.White(s, BarFx.HOT_MIX)) end

-- Picked colors (BarFx.Picked): the first one, for the layers that take it.
-- The bar's own colors: the second, as everywhere else.
local function firstOf(s, lo, hi)
    if BarFx.Picked(s) and lo then return lo end
    return hi
end

-- ---- What every soft style is made of ----

local function texture(p, s, sub, blend)
    local t = s.bar:CreateTexture(nil, "ARTWORK", nil, sub)
    t:SetBlendMode(blend or "ADD")
    -- Laid over the fill and given its angled end, now and whenever it moves;
    -- a light pinned to the end is placed in layout instead.
    Style.FollowFill(s.bar, t)
    p.layers[#p.layers + 1] = t
    return t
end

-- A layer the fill's size, its image stretched over it.
local function over(p, s, sub, blend, file)
    local t = texture(p, s, sub, blend)
    t:SetTexture(file or BarFx.WHITE, "CLAMP", "CLAMP")
    return t
end

-- A light pinned to the fill's moving end: leaned with it and also cut to the
-- bar's rectangle, so it can't show past a nearly empty fill.
local function pinned(p, s, sub, file)
    local t = texture(p, s, sub)
    if file then t:SetTexture(file, "CLAMP", "CLAMP") end
    p.pinned[#p.pinned + 1] = t
    p.isPin[t] = true
    return t
end

-- A pattern repeated along the fill and drifting: the tile repeats at its own
-- width (never stretched with the value), and the client scrolls it one tile
-- a loop with a TextureCoordTranslation made from BarFxSoft.xml (this client
-- won't make one from Lua). Snapped to whole pixels, a slow drift jumps a
-- pixel every few frames, so it isn't. speed is px a second on a 30 px bar;
-- away drifts toward the bar's start.
local function pattern(p, s, sub, blend, name, speed, away)
    local t = texture(p, s, sub, blend)
    t:SetSnapToPixelGrid(false)
    t:SetTexelSnappingBias(0)
    t:SetHorizTile(true)
    p.patterns[#p.patterns + 1] = {
        tex = t, name = name, speed = speed, away = away == true,
        right = t:CreateAnimationGroup(nil, "DaylightUIBarFxDriftRight"),
        left = t:CreateAnimationGroup(nil, "DaylightUIBarFxDriftLeft"),
    }
    return t
end

local function group(p, s)
    local g = s.bar:CreateAnimationGroup()
    g:SetLooping("REPEAT")
    p.still[#p.still + 1] = g
    return g
end

local function flipbook(g, t, loop, frames, cols, rows)
    local a = g:CreateAnimation("FlipBook")
    a:SetTarget(t)
    a:SetDuration(loop)
    a:SetFlipBookRows(rows or frames / cols)
    a:SetFlipBookColumns(cols)
    a:SetFlipBookFrames(frames)
    a:SetFlipBookFrameWidth(0)
    a:SetFlipBookFrameHeight(0)
    return a
end

-- Every group the piece plays now: its own, and each pattern's scroll the
-- way the bar fills.
local function groupsOf(p)
    local list = {}
    for _, g in ipairs(p.still) do list[#list + 1] = g end
    for _, pat in ipairs(p.patterns) do list[#list + 1] = pat.group or pat.right end
    p.anim = list[1]
    return list
end

local function playing(s, p, on)
    local was = p.on
    p.on = on
    for _, t in ipairs(p.layers) do t:SetShown(on) end
    -- Coming on it starts over, and so it does when BarFx.Restart stopped it
    -- after a loading screen; already on (a repaint) it keeps going.
    local over = not was or (p.anim and not p.anim:IsPlaying())
    local still = #p.still
    for i, g in ipairs(groupsOf(p)) do
        if not on then
            g:Stop()
        elseif i <= still then
            BarFx.PlayLoop(s, g, over)
        else
            if over then g:Stop() end
            g:Play()
            if g.SetAnimationSpeedMultiplier then g:SetAnimationSpeedMultiplier(math.max(0.05, s.speed or 1)) end
        end
    end
end

-- A new piece, started over on show (the game stops a frame's animations
-- while it's hidden).
local function piece(s, name)
    local p = { layers = {}, pinned = {}, isPin = {}, patterns = {}, still = {}, boost = {}, active = {}, keys = {} }
    s.bar:HookScript("OnShow", function()
        if p.on and s.style == name then
            for _, g in ipairs(groupsOf(p)) do g:Stop() end
            playing(s, p, true)
        end
    end)
    return p
end

-- Where the end is: side, cut, under, thin, left.
local function endOf(s, h)
    local left = BarFx.Leftward(s)
    local _, cut, under = Style.GetFillAngle(s.bar)
    return left and "LEFT" or "RIGHT", cut or 0, under == true, h / Style.BarUnits(s.bar) < BarFx.THIN, left
end

-- The tiles for the bar's height, and how long one tile's drift takes.
local function layPatterns(s, p, h, thin, left)
    local wide = thin and BarFx.TILE_THIN or BarFx.TILE_WIDE
    -- Tiles repeat at the image's own size, so on a small-scaled bar they're scaled back up.
    local units = Style.BarUnits(s.bar)
    h = h / units
    for _, pat in ipairs(p.patterns) do
        local file = M .. "barfx-" .. pat.name .. (thin and "-thin" or "") .. ".png"
        if pat.file ~= file then
            pat.file = file
            pat.tex:SetTexture(file, "REPEAT", "REPEAT")
            pat.tex:SetHorizTile(true)
        end
        pat.tex:SetScale(units)
        local loop = wide / (pat.speed * h / 30)
        pat.right:GetAnimations():SetDuration(loop)
        pat.left:GetAnimations():SetDuration(loop)
        -- Toward the end is right on a bar drawn rightward, left on one drawn
        -- leftward (filling left, or flipped).
        local want = (pat.away == left) and pat.right or pat.left
        if pat.group ~= want then
            local was = pat.group
            pat.group = want
            if p.on then
                if was then was:Stop() end
                want:Play()
                if want.SetAnimationSpeedMultiplier then want:SetAnimationSpeedMultiplier(math.max(0.05, s.speed or 1)) end
            end
        end
    end
end

-- The line on the end: a soft edge in the bar's own color, clear where it
-- starts and lit at the end, as on Embers and the Pixel styles.
local function endLine(p)
    if p.lineColor then BarFx.SoftLine(p.line, p.lineColor, BarFx.LINE_ALPHA * (p.alpha or 1), p.flipped) end
end

-- The end Molten and Cinders share: a glow reaching back from it, a bloom on
-- it and a bright line along it. Sheen and shade lie over the whole fill.
local function softEnd(p, s, subs)
    p.depth = over(p, s, subs.depth, "BLEND", BarFx.DEPTH)
    p.glow = pinned(p, s, subs.glow, BarFx.GLOW)
    p.bloom = pinned(p, s, subs.bloom, BarFx.BLOOM)
    p.line = pinned(p, s, subs.line, BarFx.WHITE)
end

local function layEnd(s, p, h, side, cut, under, thin, left, glowSpan)
    local fill = s.bar:GetStatusBarTexture()
    if p.flipped ~= left then
        p.flipped = left
        p.glow:SetTexCoord(left and 1 or 0, left and 0 or 1, 0, 1)
        p.bloom:SetTexCoord(left and 1 or 0, left and 0 or 1, 0, 1)
    end
    local px = DUI.Pixel.Px(s.bar, 1)
    Pin(p.glow, fill, side, h * glowSpan)
    Pin(p.bloom, fill, side, h * (BarFx.BLOOM_SPAN + (p.boost.bloom or 0)))
    Pin(p.line, fill, side, thin and 2 * px or 3 * px)
    endLine(p)
    for _, t in ipairs(p.pinned) do Lean(t, side, cut, under) end
end

-- Paints every layer at its resting alpha plus what the reactions running
-- now add. rest[texture] = { color, alpha, boost key }.
local function light(p)
    local a = p.alpha or 1
    for key in pairs(p.boost) do p.boost[key] = 0 end
    for _, r in pairs(p.active) do
        for key, v in pairs(r.peaks) do p.boost[key] = (p.boost[key] or 0) + v * r.size * r.k end
    end
    for t, r in pairs(p.rest or {}) do
        local c = r[1]
        local v = math.min(1, (r[2] + (r[3] and p.boost[r[3]] or 0)) * a)
        -- Darkening never hides the fill.
        if c == BLACK then v = math.min(BarFx.SHADE_MAX, v) end
        t:SetVertexColor(c[1], c[2], c[3], v)
    end
    endLine(p)
    if p.h and p.bloom then p.bloom:SetWidth(p.h * (BarFx.BLOOM_SPAN + (p.boost.bloom or 0))) end
end

local function masks(s, p)
    local fill = s.bar:GetStatusBarTexture()
    for _, t in ipairs(p.layers) do Style.SameMasks(t, fill, p.isPin[t] == true) end
end

-- A hit or a heal: what it lights goes at once to its peak and fades back
-- over dur (SLOW unless said). One tween per kind of reaction, so a second
-- one restarts it from full and nothing is left lit. step(k) does anything
-- else that moves with it.
local function react(p, kind, peaks, size, dur, step)
    local Motion = DUI.Motion
    p.keys[kind] = p.keys[kind] or {}
    local r = { peaks = peaks, size = size, k = 1 }
    p.active[kind] = r
    Motion.Tween(p.keys[kind], 1, 0, dur or Motion.SLOW, function(k)
        r.k = k
        if step then step(k) end
        light(p)
    end, function()
        if p.active[kind] == r then p.active[kind] = nil end
    end)
end

-- The band a heal sends along the fill, start to end, fading as it goes. It
-- lies over the fill with the fill's own masks, placed by its coordinates
-- (the fill's width can't be read), about 100 px wide on a 30 px bar.
BarFx.BAND_WIDE = 100
local function band(s, p, k)
    local w, h = s.bar:GetWidth(), s.bar:GetHeight()
    if type(w) ~= "number" or w <= 0 then return end
    local half = BarFx.BAND_WIDE * h / 30 / 2 / w
    local at = p.flipped and k or 1 - k
    local l = -(at - half) / (2 * half)
    p.band:SetTexCoord(l, l + 1 / (2 * half), 0, 1)
end

-- ---- Slosh ----
-- Liquid in glass. The fill is the liquid, the bar's own colors with soft
-- light drifting in it and bubbles rising. Above its surface clear glass is
-- laid over it, so nothing is cut out of the fill. The glass comes in slices
-- along the bar, each one sheared up or down so their edges trace the
-- surface; its edge is a soft ramp inside the image, so the slices meet with
-- no step. At rest the surface lies level and only the client's animations
-- run. A hit or a heal pushes the water (BarFxWave.lua): the wave runs along
-- the bar, bounces off its ends and settles, and one shared driver moves
-- every bar's slices only while some water still moves. A crest moving fast
-- lights up as foam. The water meets the end with no line drawn on it. Nothing reads the bar's value: the slices are laid back
-- from the fill's end and the bar's own edges cut them.
BarFx.AIR = M .. "barfx-air.png"           -- the glass, down to the resting surface
BarFx.SURFGLOW = M .. "barfx-surfglow.png" -- the surface's line and the band under it
BarFx.BUBBLES = M .. "barfx-bubbles.png"
-- A slice reaches SLOSH_ABOVE bar heights over the bar's top and is
-- SLOSH_SPAN tall; the surface rests SLOSH_GAP under the top
-- (tools/make_barfx.py draws both images this way).
BarFx.SLOSH_ABOVE, BarFx.SLOSH_SPAN, BarFx.SLOSH_GAP = 0.40, 1.0, 0.26
BarFx.SLOSH_LOW = 0.62        -- the lowest the surface goes, in bar heights under the top
BarFx.SLOSH_AMP = 1.6         -- a wave's height on screen, in bar heights per unit of the field
BarFx.SLOSH_HIT, BarFx.SLOSH_HEAL = 1.6, 1.3
BarFx.SLOSH_NODES = 24
BarFx.SLOSH_FEWEST, BarFx.SLOSH_MOST = 4, 12
BarFx.SLOSH_SLICE = 0.6       -- a slice's width, in bar heights, before the count is rounded
BarFx.SLOSH_GROUP_STEP = 1 / 30 -- raid tiles and plates move their water 30 times a second
BarFx.FOAM_FROM, BarFx.FOAM_GAIN = 0.25, 0.9
BarFx.GLOW_REST = 0.8          -- the surface's light at rest; foam lifts it to full
BarFx.BUBBLES_LOOP = 4.8      -- seconds for a bubble to rise one bar height
BarFx.BUBBLES_REST = 0.55

local Wave = BarFx.Wave

-- The water moving now: piece -> its bar's state. One driver steps them all
-- and goes quiet once every surface is level.
local moving = {}
local waves = CreateFrame("Frame")
function BarFx.WaveDriver() return waves end

-- How far the surface moves (px, up positive) for a height of the field.
local function rise(p, v)
    local h = p.h
    return math.max(-(BarFx.SLOSH_LOW - BarFx.SLOSH_GAP) * h, math.min(BarFx.SLOSH_GAP * h - 2 * p.px, v * BarFx.SLOSH_AMP * h))
end

-- Puts every slice where the water is now, and lights the fast crests.
local function shear(s, p)
    local n, f = p.n or 0, p.field
    if n == 0 then return end
    local a = p.alpha or 1
    local c = p.glowColor or WHITE
    for k = 1, n do
        -- Slice k runs from the end back: its near edge is k - 1 slices from the end.
        local near = f.awake and rise(p, Wave.Sample(f, 1 - (k - 1) / n)) or 0
        local far = f.awake and rise(p, Wave.Sample(f, 1 - k / n)) or 0
        -- Corners: 1 top left, 2 bottom left, 3 top right, 4 bottom right.
        local l, r = far, near
        if p.flipped then l, r = near, far end
        local sl = p.slices[k]
        for _, t in ipairs(sl) do
            t:SetVertexOffset(1, 0, l); t:SetVertexOffset(2, 0, l)
            t:SetVertexOffset(3, 0, r); t:SetVertexOffset(4, 0, r)
        end
        local foam = 0
        if f.awake then
            local speed = math.abs(Wave.Speed(f, 1 - (k - 0.5) / n))
            foam = math.max(0, speed - BarFx.FOAM_FROM) * BarFx.FOAM_GAIN
        end
        sl[2]:SetVertexColor(c[1], c[2], c[3], math.min(1, (BarFx.GLOW_REST + foam) * a))
    end
end

local function still(s, p)
    moving[p] = nil
    Wave.Level(p.field)
    shear(s, p)
end

local function tick(self, dt)
    for p, s in pairs(moving) do
        if s.style ~= "slosh" or not p.on or not s.bar:IsVisible() then
            still(s, p)
        else
            local every = (s.where == "raid" or s.where == "plate") and BarFx.SLOSH_GROUP_STEP or 0
            p.wait = (p.wait or 0) + dt
            if p.wait >= every then
                Wave.Step(p.field, p.wait)
                p.wait = 0
                shear(s, p)
                if not p.field.awake then moving[p] = nil end
            end
        end
    end
    if next(moving) == nil then self:SetScript("OnUpdate", nil) end
end

local function push(s, p, shape, strength)
    Wave.Kick(p.field, shape, strength)
    moving[p] = s
    p.wait = 0
    waves:SetScript("OnUpdate", tick)
end

-- Makes slices until there are n, and shows only n of them.
local function slicesFor(s, p, n)
    local sub = BarFx.FILL_SUB
    for k = #p.slices + 1, n do
        local air = pinned(p, s, sub + 5, BarFx.AIR)
        air:SetBlendMode("BLEND")
        local glow = pinned(p, s, sub + 6, BarFx.SURFGLOW)
        for _, t in ipairs({ air, glow }) do
            -- Sheared by fractions of a pixel: snapped, the surface would step.
            t:SetSnapToPixelGrid(false)
            t:SetTexelSnappingBias(0)
        end
        -- The glass is the water's shape, not a light: whole at any strength.
        air:SetVertexColor(1, 1, 1, 1)
        p.slices[k] = { air, glow }
        local fill = s.bar:GetStatusBarTexture()
        Style.SameMasks(air, fill, true)
        Style.SameMasks(glow, fill, true)
    end
    for k, sl in ipairs(p.slices) do
        for _, t in ipairs(sl) do
            p.spare[t] = k > n or nil
            t:SetShown(p.on == true and k <= n)
        end
    end
    p.n = n
end

BarFx.Add("slosh", function() return L["Slosh"] end, {
    build = function(s)
        local p = piece(s, "slosh")
        p.slices, p.spare, p.rest = {}, {}, {}
        p.field = Wave.New(BarFx.SLOSH_NODES)
        local sub = BarFx.FILL_SUB
        pattern(p, s, sub + 1, "ADD", "caustic", 9)
        pattern(p, s, sub + 1, "ADD", "caustic-b", 6, true)
        p.bubbles = over(p, s, sub + 1, "ADD")
        p.bubbles:SetTexture(BarFx.BUBBLES, "REPEAT", "REPEAT")
        p.bubbles:SetHorizTile(true)
        p.bubbles:SetSnapToPixelGrid(false)
        p.bubbles:SetTexelSnappingBias(0)
        p.still[#p.still + 1] = p.bubbles:CreateAnimationGroup(nil, "DaylightUIBarFxRise")
        p.depth = over(p, s, sub + 2, "BLEND", BarFx.DEPTH)
        p.dim = over(p, s, sub + 3, "BLEND")
        p.band = over(p, s, sub + 4, "ADD", BarFx.BAND)
        -- Hidden, the water is put level: it never comes back mid-wave.
        s.bar:HookScript("OnHide", function() if moving[p] then still(s, p) end end)
        return p
    end,
    layout = function(s, p, w, h)
        local fill = s.bar:GetStatusBarTexture()
        local side, _, _, thin, left = endOf(s, h)
        p.h, p.flipped, p.px = h, left, DUI.Pixel.Px(s.bar, 1)
        layPatterns(s, p, h, thin, left)
        p.bubbles:SetScale(Style.BarUnits(s.bar))
        -- Rings drawn for a tall bar would be squashed flat in a thin one.
        p.bubbles:SetAlpha(thin and 0 or 1)
        p.still[1]:GetAnimations():SetDuration(BarFx.BUBBLES_LOOP)
        local n = math.max(BarFx.SLOSH_FEWEST, math.min(BarFx.SLOSH_MOST, math.floor(w / (h * BarFx.SLOSH_SLICE))))
        slicesFor(s, p, n)
        local sw = w / n
        local dir = side == "LEFT" and 1 or -1
        for k, sl in ipairs(p.slices) do
            for _, t in ipairs(sl) do
                t:ClearAllPoints()
                t:SetPoint("TOP" .. side, fill, "TOP" .. side, dir * (k - 1) * sw, BarFx.SLOSH_ABOVE * h)
                t:SetSize(sw, BarFx.SLOSH_SPAN * h)
            end
        end
        shear(s, p)
    end,
    show = function(s, p, on)
        if not on and moving[p] then still(s, p) end
        playing(s, p, on)
        for t in pairs(p.spare) do t:Hide() end
    end,
    paint = function(s, p, lo, hi, alpha)
        -- A fill whose colors are secret (a health bar colored by its health)
        -- takes the accent's light, like Comet: these layers only light it.
        hi = BarFx.LightOf(hi)
        masks(s, p)
        p.alpha = alpha
        p.glowColor = Mix(hi, WHITE, BarFx.White(s, 0.6))
        p.dim:SetVertexColor(0, 0, 0, 0)
        -- The light in the water stays white on the bar's own colors; picked
        -- ones tint it, the first color and the second each one pattern.
        local first, second = WHITE, WHITE
        if BarFx.Picked(s) then
            first = Mix(firstOf(s, lo, hi), WHITE, BarFx.White(s, 0.6))
            second = p.glowColor
        end
        p.rest[p.patterns[1].tex] = { first, 0.50 }
        p.rest[p.patterns[2].tex] = { second, 0.38 }
        p.rest[p.bubbles] = { WHITE, BarFx.BUBBLES_REST, "bubbles" }
        p.rest[p.depth] = { WHITE, 1 }
        p.rest[p.dim] = { BLACK, 0, "dim" }
        p.rest[p.band] = { WHITE, 0, "band" }
        light(p)
        shear(s, p)
    end,
    kick = function(s, p, dir, size)
        if dir < 0 then
            react(p, "dim", { dim = 0.22, bubbles = 0.45 }, size)
            push(s, p, Wave.HIT, -BarFx.SLOSH_HIT * size)
        else
            react(p, "band", { band = 0.35 }, size, DUI.Motion.SLOW * 2, function(k) band(s, p, k) end)
            push(s, p, Wave.HEAL, BarFx.SLOSH_HEAL * size)
        end
    end,
    clearReaction = function(s, p) still(s, p) end,
})

-- ---- Molten ----
-- Soft lava: dark crust drifting slowly with bright seams running through its
-- gaps, a second, fainter copy of the seams drifting faster so they slowly
-- change shape, and a warm end. A hit leaves it be (a flash on every hit was
-- too busy); a heal warms the seams and runs a band of heat along the fill.
local MOLTEN_HEAL = { seams = 0.30, bloom = 1.0 }

BarFx.Add("molten", function() return L["Molten"] end, {
    build = function(s)
        local p = piece(s, "molten")
        local sub = BarFx.FILL_SUB
        pattern(p, s, sub + 1, "BLEND", "crust", 3)
        pattern(p, s, sub + 2, "ADD", "seam", 3)
        pattern(p, s, sub + 2, "ADD", "seam-b", 5.5)
        softEnd(p, s, { depth = sub + 3, glow = sub + 4, bloom = sub + 5, line = sub + 6 })
        p.band = over(p, s, sub + 5, "ADD", BarFx.BAND)
        return p
    end,
    layout = function(s, p, w, h)
        local side, cut, under, thin, left = endOf(s, h)
        p.h = h
        layPatterns(s, p, h, thin, left)
        layEnd(s, p, h, side, cut, under, thin, left, BarFx.MOLTEN_GLOW)
    end,
    show = playing,
    paint = function(s, p, lo, hi, alpha)
        hi = BarFx.LightOf(hi)
        masks(s, p)
        local hot = hotOf(s, hi)
        local first = firstOf(s, lo, hi)
        p.alpha = alpha
        p.lineColor = Mix(first, WHITE, BarFx.White(s, 0.3))
        p.rest = {
            [p.patterns[1].tex] = { WHITE, 1 },   -- the crust is black in the image
            [p.patterns[2].tex] = { hot, 0.50, "seams" },
            [p.patterns[3].tex] = { hotOf(s, first), 0.20, "seamsB" },
            [p.depth] = { WHITE, 1 },
            -- The end at half the mock-up's light: at full, a player bar's end washed out white.
            [p.glow] = { hot, 0.20, "glow" },
            [p.bloom] = { hot, 0.30 },
            [p.band] = { hot, 0, "band" },
        }
        light(p)
    end,
    kick = function(s, p, dir, size)
        if dir < 0 then return end
        react(p, "flare", MOLTEN_HEAL, size)
        react(p, "band", { band = 0.40 }, size, DUI.Motion.SLOW * 2, function(k) band(s, p, k) end)
    end,
})

-- ---- Cinders ----
-- Soft round lights with no hard core drift up and back off a warm end. The
-- sheet is white, its motes peaking at twice the strength they show at rest,
-- so a hit can lift them.
local CINDERS_HIT = { glow = 0.30, motes = 0.30 / 0.68, bloom = 1.6 }
local CINDERS_HEAL = { glow = 0.20, bloom = 1.0 }

BarFx.Add("cinders", function() return L["Cinders"] end, {
    build = function(s)
        local p = piece(s, "cinders")
        local sub = BarFx.FILL_SUB
        softEnd(p, s, { depth = sub + 1, glow = sub + 2, bloom = sub + 4, line = sub + 5 })
        p.motes = pinned(p, s, sub + 3)
        flipbook(group(p, s), p.motes, BarFx.CINDERS_LOOP, BarFx.CINDERS_FRAMES, BarFx.CINDERS_COLS, BarFx.CINDERS_ROWS)
        return p
    end,
    layout = function(s, p, w, h)
        local side, cut, under, thin, left = endOf(s, h)
        p.h = h
        local art = (thin and "thin" or "tall") .. side
        if p.art ~= art then
            p.art = art
            -- CLAMP, or the game blends each edge with the far one.
            p.motes:SetTexture(BarFx.SheetFile("cinders", thin, left), "CLAMP", "CLAMP")
        end
        layEnd(s, p, h, side, cut, under, thin, left, BarFx.CINDERS_GLOW)
        Pin(p.motes, s.bar:GetStatusBarTexture(), side, h * (thin and BarFx.THIN_SPAN or BarFx.SHEET_SPAN))
    end,
    show = playing,
    paint = function(s, p, lo, hi, alpha)
        hi = BarFx.LightOf(hi)
        masks(s, p)
        local hot = hotOf(s, hi)
        local first = firstOf(s, lo, hi)
        p.alpha = alpha
        p.lineColor = Mix(first, WHITE, BarFx.White(s, 0.3))
        p.rest = {
            [p.depth] = { WHITE, 1 },
            -- The end at half the mock-up's light, like Molten's.
            [p.glow] = { hotOf(s, first), 0.21, "glow" },
            [p.motes] = { hot, BarFx.MOTES_REST, "motes" },
            [p.bloom] = { hot, 0.30 },
        }
        light(p)
    end,
    kick = function(s, p, dir, size)
        react(p, "flare", dir < 0 and CINDERS_HIT or CINDERS_HEAL, size)
    end,
})
