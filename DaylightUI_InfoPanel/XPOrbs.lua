-- XP orbs: when you gain experience, a ring of orbs blooms, settles, then
-- streams into the XP bar. It starts where the gain came from when that can be
-- told (the quest giver's reward line, or where the cursor last hovered the
-- mob), else at a spot above the middle of the screen. The fill steps up as each orb lands; the last one sweeps a
-- light over the gained piece and shows the "+N".
--
-- A kill whose mob had a nameplate blooms on the corpse itself. The client
-- won't say where a plate is, but a frame may be anchored to one: the orbs
-- bloom and hold on a small frame hung off the plate, leave along the stream
-- and fade out, then fade back in on the screen on their way to the bar. The
-- screen half flies from the cursor's guess, so a bad guess only moves where
-- they reappear, while nothing is drawn.
--
-- What a gain was and where it started is XPSource.lua's. Everything here is
-- one frame over the screen with pooled textures and one OnUpdate, which stops
-- as soon as the last orb, spark and ring are gone.

local _, ns = ...
local DUI = DaylightUI
local Style = DUI.Style

local XPOrbs = {}
ns.XPOrbs = XPOrbs

local M = DUI.Motion
XPOrbs.MAX = 30             -- orbs in one burst
XPOrbs.ALIVE = 120          -- orbs on screen at once, every burst together
XPOrbs.NO_TRAILS = 80       -- past this many alive, new bursts fly without trails
XPOrbs.RING = { 16, 16 }    -- each orb's ring radius: from, plus up to
XPOrbs.SQUASH = 0.8         -- the ring is a little wider than tall
XPOrbs.WIDEN, XPOrbs.WIDE_CAP = 1.6, 64   -- an unknown spot: the ring spreads wider
XPOrbs.BORN = { 6, 5 }      -- orbs are born this far around the spot
XPOrbs.SHIVER = { 0.8, 18 } -- px and speed of the shiver while they hold
-- The bow, as shares of the way to the bar, so a stream across the whole
-- screen curves like a short one: each orb first leaves along its own
-- direction, then comes in from the screen's middle.
XPOrbs.OUT = { 0.3, 0.23 }
XPOrbs.PULL = 0.6
XPOrbs.EDGE = 12            -- the bow stays this far inside the screen
XPOrbs.SIZE = { 4.5, 2.5 }  -- core radius at size 1: from, plus up to
XPOrbs.HALO = 2.2           -- the glow's radius, in core radii
XPOrbs.CORE = 0.8           -- the white core's radius, in core radii
XPOrbs.LIFT = 0.4           -- the core's color, this far toward white
XPOrbs.TRAIL = { { 0.03, 0.45, 0.85 }, { 0.06, 0.30, 0.70 }, { 0.09, 0.15, 0.55 } }  -- seconds behind, alpha, size
XPOrbs.SPARK = { 2, 8, 0.8 }           -- landing ring radius from, to, alpha
XPOrbs.SOURCE = { 8, 6, 42, 32, 0.6 }  -- the spot's ring: from w, h to w, h (radii), alpha
-- The hand-off, as shares of the flight: the plate copy fades out between the
-- first two, the screen copy fades in between the last two.
XPOrbs.HANDOFF = { 0.15, 0.38, 0.46, 0.62 }
-- How far below the plate's bottom the body is: a + b / max(zoom, c), the
-- camera zoom in yards (fitted in game by the XP Orbs addon).
XPOrbs.BODY = { 5, 175, 5 }

local GLOW = DUI.MEDIA .. "glow.png"
local RINGTEX = DUI.MEDIA .. "cursor-ring-thin.png"

XPOrbs.bursts = {}
XPOrbs.owed = 0      -- XP the bar holds back until its orbs land
XPOrbs.landed = 0
XPOrbs.textures = {}
-- Free textures, one pool per layer: the screen's, or a preview's own.
local pools = {}

-- How many orbs a gain gets: more for a bigger share of the level, so a big
-- kill looks bigger, and even a small one reads.
function XPOrbs.Count(gain, max)
    if type(gain) ~= "number" or type(max) ~= "number" or gain <= 0 or max <= 0 then return 0 end
    local n = math.floor(3 + 5 * math.sqrt(gain / max * 100) + 0.5)
    return math.max(1, math.min(XPOrbs.MAX, n))
end

local function settings() return ns.module and ns.module.db end

-- Orbs fly with the XP gain effects and motion on, and never next to the XP
-- Orbs addon (two sets would fly).
function XPOrbs.On()
    local db = settings()
    if (db and db.xpGain == false) or not M.On() then return false end
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    return not (loaded and loaded("XPOrbs"))
end

-- ...for a gain below the level cap (reputation at the cap has none).
function XPOrbs.Wanted(d)
    return d ~= nil and not d.rep and XPOrbs.On()
end

-- The player's settings, for other addons (API.XPOrbs).
function XPOrbs.Settings()
    local db = settings()
    local o = db and db.orbs or {}
    return { on = XPOrbs.On(), size = o.size or 1, flight = o.flight or 2 * M.SLOW, color = o.color or "bar" }
end

-- Other addons hear each gain once its source is known (XPGained: amount,
-- kind, x, y, known) and each gain's last orb landing (XPOrbsLanded: amount).
local function tell(event, ...)
    local R = DUI.APIReport
    if R and R.Event then R.Event(event, ...) end
end

-- What the bar shows now: the true value less what is still flying, or, while
-- a level-up burst fills the old level, its share of the bar.
function XPOrbs.Shown(d)
    if XPOrbs.levelling then
        local _, max = ns.XP.bar:GetMinMaxValues()
        return XPOrbs.levelling.frac * (type(max) == "number" and max or d.max)
    end
    return math.max(0, d.value - XPOrbs.owed)
end

local function layer()
    local f = XPOrbs.layer
    if f then return f end
    f = CreateFrame("Frame", nil, UIParent)
    f:SetAllPoints(UIParent)
    f:SetFrameStrata("HIGH")
    XPOrbs.layer = f
    return f
end

local function texture(file, on)
    on = on or layer()
    local pool = pools[on]
    if not pool then pool = {}; pools[on] = pool end
    local t = table.remove(pool)
    if not t then
        t = on:CreateTexture(nil, "OVERLAY")
        t.pool, t.layer = pool, on
        XPOrbs.textures[#XPOrbs.textures + 1] = t
    end
    t:SetTexture(DUI.Art(file))
    t:SetBlendMode("ADD")
    t:SetAlpha(1)
    t:Show()
    return t
end

local function release(t)
    if not t then return end
    t:Hide()
    t.pool[#t.pool + 1] = t
end

-- x, y from the layer's bottom left, or from its middle on a plate's frame.
local function place(t, x, y, w, h)
    t:ClearAllPoints()
    t:SetPoint("CENTER", t.layer, t.layer.origin or "BOTTOMLEFT", x, y)
    t:SetSize(w, h or w)
end

-- Shown at a, or hidden at none: a hidden texture costs nothing to draw.
local function show(t, x, y, w, a)
    if a <= 0 then t:Hide(); return end
    t:Show()
    t:SetAlpha(a)
    place(t, x, y, w)
end

-- How far below the plate the body is, by the camera's zoom.
local function bodyBelow()
    local B = XPOrbs.BODY
    local z = type(GetCameraZoom) == "function" and GetCameraZoom() or nil
    if type(z) ~= "number" or DUI.IsSecret(z) then z = 15 end
    return B[1] + B[2] / math.max(z, B[3])
end

-- A small frame hung off a plate by one point, so it follows the plate (and
-- stays where it was once the plate is gone). Nothing ever measures it: the
-- client refuses to, for anything anchored to a plate.
local spares = {}
local function hangOn(plate)
    local f = table.remove(spares)
    if not f then
        f = CreateFrame("Frame", nil, layer())
        f.origin = "CENTER"
        f:SetSize(1, 1)
    end
    f:ClearAllPoints()
    local ok = DUI.SafeCall(f.SetPoint, f, "CENTER", plate, "BOTTOM", 0, -bodyBelow())
    if not ok then
        f:ClearAllPoints()
        spares[#spares + 1] = f
        return nil
    end
    f:Show()
    return f
end

local function letGo(b)
    local f = b.pop
    if not f or b.popGone then return end
    b.popGone = true
    f:Hide()
    f:ClearAllPoints()
    spares[#spares + 1] = f
end

-- An orb's alpha on the plate and on the screen at t into its burst.
local function handoff(o, t, flight)
    if t < o.leave then return 1, 0 end
    local H, p = XPOrbs.HANDOFF, (t - o.leave) / flight
    local plate = 1 - math.max(0, math.min(1, (p - H[1]) / (H[2] - H[1])))
    return plate, math.max(0, math.min(1, (p - H[3]) / (H[4] - H[3])))
end

local function alive()
    local n = 0
    for _, b in ipairs(XPOrbs.bursts) do n = n + (b.n - b.landed) end
    return n
end

-- The bursts flying into the real bar, leaving out previews'.
local function screenBursts()
    local n = 0
    for _, b in ipairs(XPOrbs.bursts) do if not b.preview then n = n + 1 end end
    return n
end

local function lift(c, k)
    local w = Style.INK.VALUE
    return { c[1] + (w[1] - c[1]) * k, c[2] + (w[2] - c[2]) * k, c[3] + (w[3] - c[3]) * k }
end

-- An orb's color at t (0 = the first orb, 1 = the last), by the player's
-- pick (orbs.color): the bar's own colors, the accent, the Daylight gradient,
-- the class gradient, the class color or one color.
function XPOrbs.ColorAt(t)
    local cfg = settings()
    local mode = cfg and cfg.orbs and cfg.orbs.color or "bar"
    if mode == "accent" then return Style.AccentAt(t) end
    if mode == "daylight" then return Style.SweepAt(t) end
    if mode == "gradient" or mode == "class" then
        local G = DUI.Gradients
        local key = G.KeyFor("player")
        if mode == "class" then
            local _, token = UnitClass("player")
            if not DUI.IsSecret(token) then return Style.ClassColor(token) end
        elseif G.Has(key) then
            local lo, hi = G.PaintRGB(key)
            return lo[1] + (hi[1] - lo[1]) * t, lo[2] + (hi[2] - lo[2]) * t, lo[3] + (hi[3] - lo[3]) * t
        end
    end
    if mode == "custom" then
        local c = cfg.orbs.custom
        if type(c) == "table" and type(c[1]) == "number" then return c[1], c[2], c[3] end
    end
    return ns.XP.ColorAt(t)
end

-- The player's size and flight time: K stretches the hold, the stagger and
-- the flight together (1 at SLOW flights).
local function look()
    local cfg = settings()
    local o = cfg and cfg.orbs or {}
    local size = type(o.size) == "number" and o.size or 1
    local flight = type(o.flight) == "number" and o.flight or 2 * M.SLOW
    return size, flight, flight / M.SLOW
end

-- Where the fill ends now: the orbs aim there, and it moves as they land.
local function target()
    local XP = ns.XP
    local bar = XP.bar
    -- The client eases the fill itself; aim at the edge it draws now.
    local v = type(bar.GetInterpolatedValue) == "function" and bar:GetInterpolatedValue() or bar:GetValue()
    if DUI.IsSecret(v) or type(v) ~= "number" then return nil end
    return XP.LandAt(v)
end

local function bez(a, b, c, d, t)
    local u = 1 - t
    return u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d
end

-- An orb's spot `t` seconds into its burst; nil before it exists, and true as
-- a third value once it has landed.
local function spot(b, o, t, tx, ty)
    if t < 0 then return nil end
    if t < o.leave then
        -- Out from where it was born to its ring spot, a little past and back.
        local bloom = M.Back(math.min(1, t / M.NORMAL))
        local sh = XPOrbs.SHIVER
        return o.sx + (o.rx - o.sx) * bloom + math.sin(t * sh[2] + o.i) * sh[1], o.sy + (o.ry - o.sy) * bloom
    end
    local p = (t - o.leave) / b.flight
    if p >= 1 then return tx, ty, true end
    local s = p * p * (3 - 2 * p)
    local e = 0.35 * s + 0.65 * p * p * p
    local d = math.sqrt((tx - o.rx) ^ 2 + (ty - o.ry) ^ 2)
    local W, H, m = b.w, b.h, XPOrbs.EDGE
    local cx = math.max(m, math.min(W - m, o.rx + o.dx * XPOrbs.OUT[1] * d))
    local cy = math.max(m, math.min(H - m, o.ry + o.dy * XPOrbs.OUT[2] * d))
    local qx = math.max(m, math.min(W - m, tx + b.ux * XPOrbs.PULL * d))
    local qy = math.max(m, math.min(H - m, ty + b.uy * XPOrbs.PULL * d))
    return bez(o.rx, cx, qx, tx, e), bez(o.ry, cy, qy, ty, e)
end

-- The bar gives the orbs its value back as they land.
local function settleBar()
    local XP = ns.XP
    local d = XP.Read()
    if d and not d.rep then Style.SetBarValue(XP.bar, XPOrbs.Shown(d)) end
end

local function startDriver()
    layer():SetScript("OnUpdate", function(_, dt) XPOrbs.Step(dt) end)
end

local function releaseOrb(o)
    release(o.halo); release(o.core); release(o.ph); release(o.pc)
    for _, g in ipairs(o.ghosts) do release(g) end
    for _, g in ipairs(o.pghosts) do release(g) end
    o.halo, o.core, o.ph, o.pc, o.ghosts, o.pghosts = nil, nil, nil, nil, {}, {}
end

local function finish(b)
    release(b.ring)
    b.ring = nil
    for _, o in ipairs(b.orbs) do releaseOrb(o) end
    letGo(b)
end

-- The game gave a plate to another unit: whatever blooms on it fades at once.
function XPOrbs.PlateReused(plate)
    for _, b in ipairs(XPOrbs.bursts) do
        if b.plate == plate and not b.reused then b.reused = b.t end
    end
end

-- One frame of every burst.
function XPOrbs.Step(dt)
    local rx, ry = target()
    if not rx and screenBursts() > 0 then XPOrbs.Drop() end
    local busy = false
    for bi = #XPOrbs.bursts, 1, -1 do
        local b = XPOrbs.bursts[bi]
        -- A preview's burst aims at its own bar, and ends alone when that is gone.
        local tx, ty = rx, ry
        if b.aim then tx, ty = b.aim() end
        if not tx then
            finish(b)
            for _, k in ipairs(b.sparks) do release(k.tex) end
            b.sparks = {}
            table.remove(XPOrbs.bursts, bi)
            b = nil
        end
        if b then
        local W, H = (b.layer or UIParent):GetWidth() or 0, (b.layer or UIParent):GetHeight() or 0
        b.t = b.t + dt
        local t = b.t
        -- The bow's pull: from the bar toward the middle of the screen.
        local mx, my = W / 2 - tx, H / 2 - ty
        local len = math.sqrt(mx * mx + my * my)
        if len > 0 then b.ux, b.uy = mx / len, my / len else b.ux, b.uy = 0, 1 end
        b.w, b.h = W, H
        -- What blooms on a plate fades fast once the game gives it away.
        local fade = b.reused and math.max(0, 1 - (t - b.reused) / M.FAST) or 1
        local px, py = b.pop and b.x or 0, b.pop and b.y or 0
        if b.ring then
            local s, p = XPOrbs.SOURCE, t / (M.SLOW * math.max(1, b.flight / M.SLOW))
            if p >= 1 then release(b.ring); b.ring = nil
            else
                local e = 1 - (1 - p) ^ 3
                place(b.ring, b.x - px, b.y - py, 2 * (s[1] + (s[3] - s[1]) * e), 2 * (s[2] + (s[4] - s[2]) * e))
                b.ring:SetAlpha(s[5] * (1 - p) * fade)
            end
        end
        for _, o in ipairs(b.orbs) do
            if not o.done then
                local x, y, landed = spot(b, o, t, tx, ty)
                if landed then
                    o.done = true
                    releaseOrb(o)
                    b.landed = b.landed + 1
                    b.sparks[#b.sparks + 1] = { tex = texture(RINGTEX, b.layer), t = t, x = tx, y = ty }
                    if b.onLand then
                        DUI.SafeCall(b.onLand, b)
                    else
                        XPOrbs.landed = XPOrbs.landed + 1
                        if b.level then b.level.frac = math.min(1, b.level.frac + b.step)
                        elseif not b.cosmetic then XPOrbs.owed = math.max(0, XPOrbs.owed - b.step) end
                        settleBar()
                    end
                    if b.landed == b.n then XPOrbs.Done(b) end
                elseif x then
                    -- On a plate the same path is drawn less the guess, so it
                    -- starts on the plate; the screen copy takes over midway.
                    local pa, sa = 0, 1
                    if b.pop then pa, sa = handoff(o, t, b.flight) end
                    show(o.halo, x, y, 2 * XPOrbs.HALO * o.r, sa)
                    show(o.core, x, y, 2 * XPOrbs.CORE * o.r, sa)
                    if b.pop then
                        show(o.ph, x - px, y - py, 2 * XPOrbs.HALO * o.r, pa * fade)
                        show(o.pc, x - px, y - py, 2 * XPOrbs.CORE * o.r, pa * fade)
                    end
                    for k, g in ipairs(o.ghosts) do
                        local spec = XPOrbs.TRAIL[k]
                        local gt = t - spec[1] * b.k
                        local pg = o.pghosts[k]
                        if gt > o.leave then
                            local gx, gy = spot(b, o, gt, tx, ty)
                            local w = 2 * XPOrbs.HALO * o.r * spec[3]
                            local gp, gs = 0, 1
                            if b.pop then gp, gs = handoff(o, gt, b.flight) end
                            show(g, gx, gy, w, spec[2] * gs)
                            if pg then show(pg, gx - px, gy - py, w, spec[2] * gp * fade) end
                        else
                            g:Hide()
                            if pg then pg:Hide() end
                        end
                    end
                end
            end
        end
        for i = #b.sparks, 1, -1 do
            local k = b.sparks[i]
            local p = (t - k.t) / M.NORMAL
            if p >= 1 then release(k.tex); table.remove(b.sparks, i)
            else
                local s = XPOrbs.SPARK
                place(k.tex, k.x, k.y, 2 * (s[1] + (s[2] - s[1]) * p))
                k.tex:SetAlpha(s[3] * (1 - p))
            end
        end
        if b.landed == b.n and not b.ring and #b.sparks == 0 then
            letGo(b)
            table.remove(XPOrbs.bursts, bi)
        else
            busy = true
        end
        end
    end
    if not busy then
        XPOrbs.layer:SetScript("OnUpdate", nil)
        XPOrbs.landed = 0
    end
end

-- The last orb of a burst is home.
function XPOrbs.Done(b)
    local G = ns.XPGain
    if b.preview then return end
    if b.plugin then return end
    if b.level then
        XPOrbs.levelling = nil
        G.LevelSweep()
    elseif not b.cosmetic then
        G.Landed(b.from, b.to, b.max, b.gain)
    end
    tell("XPOrbsLanded", b.gain)
end

-- A burst for a gain, from src (XPSource's answer).
-- opts (a preview's): layer = the frame it draws on, aim() = its bar's fill
-- edge in that frame's units, onLand(b) = an orb is home.
local function burst(g, src, opts)
    opts = opts or {}
    local on = opts.layer
    local aim = opts.aim or target
    local n = g.count or XPOrbs.Count(g.gain, g.max)
    local room = XPOrbs.ALIVE - alive()
    if n > room then n = math.max(math.min(3, n), room) end
    if n <= 0 then return end
    local trails = alive() < XPOrbs.NO_TRAILS
    local x, y = src.x, src.y
    local size, flight, K = look()
    -- Only a gain's own burst on the screen blooms on a plate, never a preview's.
    local pop = not on and type(src.plate) == "table" and hangOn(src.plate) or nil
    local b = { x = x, y = y, t = 0, n = n, landed = 0, orbs = {}, sparks = {}, step = g.gain / n, plugin = g.plugin,
                pop = pop, plate = pop and src.plate or nil,
                from = g.from, to = g.to, max = g.max, gain = g.gain, level = g.level, flight = flight, k = K,
                layer = on, aim = opts.aim, onLand = opts.onLand, preview = opts.aim ~= nil,
                ux = 0, uy = 1, w = (on or UIParent):GetWidth() or 0, h = (on or UIParent):GetHeight() or 0 }
    if g.level then b.step = (1 - g.level.frac) / n end
    local XP = ns.XP
    local restedN = 0
    if type(src.bonus) == "number" and src.bonus > 0 then
        restedN = math.floor(n * math.min(1, src.bonus / g.gain) + 0.5)
    end
    local tx, ty = aim()
    local wide = not src.known and not pop
    for i = 1, n do
        local a = (i - 1) / n * 2 * math.pi + math.random() * 0.4
        local r = XPOrbs.RING[1] + math.random() * XPOrbs.RING[2]
        local rxr = wide and math.min(XPOrbs.WIDE_CAP, r * XPOrbs.WIDEN) or r
        local rested = math.floor(i * restedN / n) > math.floor((i - 1) * restedN / n)
        local color = rested and { XP.RESTED[1], XP.RESTED[2], XP.RESTED[3] }
            or { XPOrbs.ColorAt(n > 1 and (i - 1) / (n - 1) or 0) }
        local o = { i = i, rested = rested, color = color, r = (XPOrbs.SIZE[1] + math.random() * XPOrbs.SIZE[2]) * size,
            sx = x + (math.random() - 0.5) * 2 * XPOrbs.BORN[1], sy = y + (math.random() - 0.5) * 2 * XPOrbs.BORN[2],
            rx = x + math.cos(a) * rxr, ry = y + math.sin(a) * r * XPOrbs.SQUASH,
            dx = math.cos(a), dy = math.sin(a), ghosts = {}, pghosts = {} }
        local c = lift(color, XPOrbs.LIFT)
        -- Each orb is drawn once on the screen and, blooming on a plate, once
        -- on the plate's frame: the screen copy then waits hidden.
        for _, where in ipairs(pop and { on or layer(), pop } or { on or layer() }) do
            local onPlate = where == pop
            local halo, core = texture(GLOW, where), texture(GLOW, where)
            DUI.Palette.Paint(halo, "SetVertexColor", color, 1)
            DUI.Palette.Paint(core, "SetVertexColor", c, 1)
            if onPlate then o.ph, o.pc = halo, core
            else
                o.halo, o.core = halo, core
                if pop then halo:Hide(); core:Hide() end
            end
            if trails then
                for k = 1, #XPOrbs.TRAIL do
                    local gtex = texture(GLOW, where)
                    DUI.Palette.Paint(gtex, "SetVertexColor", color, 1)
                    gtex:Hide()
                    if onPlate then o.pghosts[k] = gtex else o.ghosts[k] = gtex end
                end
            end
        end
        b.orbs[i] = o
    end
    -- They leave nearest the bar first, all gone within NORMAL after the hold.
    local order = {}
    for i, o in ipairs(b.orbs) do order[i] = o end
    if tx then
        table.sort(order, function(p, q)
            local dp = (p.rx - tx) ^ 2 + (p.ry - ty) ^ 2
            local dq = (q.rx - tx) ^ 2 + (q.ry - ty) ^ 2
            if dp ~= dq then return dp < dq end
            return p.i < q.i
        end)
    end
    -- They hold a moment once the ring has settled, then leave one by one;
    -- slower flights hold and spread out in step.
    for rank, o in ipairs(order) do o.leave = M.NORMAL + M.FAST * K + (rank - 1) * M.NORMAL * K / n end
    b.ring = texture(RINGTEX, pop or on)
    local hi = { XPOrbs.ColorAt(1) }
    DUI.Palette.Paint(b.ring, "SetVertexColor", hi, 1)
    XPOrbs.bursts[#XPOrbs.bursts + 1] = b
    if not b.preview and screenBursts() == 1 then XPOrbs.landed = 0 end
    startDriver()
end

-- A gain for the orbs to carry. g = { from, to, max, gain, levelUp, restedDrop }.
-- The bar holds back what they carry until they land.
function XPOrbs.Gain(g)
    XPOrbs.gen = XPOrbs.gen or 0
    local gen = XPOrbs.gen
    if g.levelUp then
        -- Earlier bursts still fly, but the bar they were filling is gone.
        for _, b in ipairs(XPOrbs.bursts) do b.cosmetic = true end
        XPOrbs.owed = 0
        g.level = { frac = math.max(0, math.min(1, g.from / g.max)) }
        XPOrbs.levelling = g.level
    else
        XPOrbs.owed = XPOrbs.owed + g.gain
    end
    ns.XPSource.Resolve(g.gain, function(src)
        if gen ~= XPOrbs.gen then return end
        if not target() then XPOrbs.Drop(); return end
        burst(g, src)
        tell("XPGained", g.gain, src.kind, src.x, src.y, src.known == true)
    end, g.restedDrop)
end

-- A burst of another addon's (API: me.ShowXPOrbs): count orbs from (x, y) in
-- UIParent units into the bar. It only looks: the bar keeps its value and no
-- event fires. False while the orbs are off or the bar isn't on screen.
function XPOrbs.Show(x, y, count)
    if type(x) ~= "number" or type(y) ~= "number" or not XPOrbs.On() or not target() then return false end
    local n = math.max(1, math.min(XPOrbs.MAX, math.floor(tonumber(count) or 12)))
    burst({ gain = 0, max = 1, count = n, plugin = true }, { x = x, y = y, known = true })
    return true
end

-- Ends every burst at once: the bar shows the true value, nothing is left drawn.
function XPOrbs.Drop()
    XPOrbs.gen = (XPOrbs.gen or 0) + 1
    local had = XPOrbs.owed > 0 or XPOrbs.levelling ~= nil
    -- A preview's bursts fly on: they don't fill the real bar.
    for i = #XPOrbs.bursts, 1, -1 do
        local b = XPOrbs.bursts[i]
        if not b.preview then
            had = true
            finish(b)
            for _, k in ipairs(b.sparks) do release(k.tex) end
            table.remove(XPOrbs.bursts, i)
        end
    end
    XPOrbs.owed, XPOrbs.levelling, XPOrbs.landed = 0, nil, 0
    if XPOrbs.layer and #XPOrbs.bursts == 0 then XPOrbs.layer:SetScript("OnUpdate", nil) end
    ns.XPSource.Drop()
    return had
end

-- A preview for the setup guide and the What's New page: a sample XP bar in
-- the bar's own colors, and every few seconds a burst that blooms above it and
-- streams in, the fill stepping up as each orb lands. It draws on its own
-- layer, so it sits in its card at the card's scale, and plays only while it
-- shows: a hidden preview's bursts end on the next frame.
XPOrbs.PREVIEW_EVERY = 2.6   -- s between bursts
XPOrbs.PREVIEW_ORBS = 12
XPOrbs.PREVIEW_GAIN = 0.12   -- each burst's share of the bar
XPOrbs.PREVIEW_START, XPOrbs.PREVIEW_FULL = 0.2, 0.85  -- the fill starts here, and starts over past FULL
XPOrbs.PREVIEW_BAR = 11      -- the panel's bar height
XPOrbs.PREVIEW_PAD = 4       -- the bar's frame around it
-- Where each burst blooms, as shares of the box from its bottom left, in turn.
XPOrbs.PREVIEW_SPOTS = { { 0.24, 0.66 }, { 0.72, 0.74 }, { 0.48, 0.6 } }

-- still: the bar alone, as it is with the orbs off.
function XPOrbs.Preview(parent, still)
    local box = CreateFrame("Frame", nil, parent)
    box.still = still == true
    box.holder = CreateFrame("Frame", nil, box)
    box.holder:SetHeight(XPOrbs.PREVIEW_BAR + 2 * XPOrbs.PREVIEW_PAD)
    box.holder:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 0, 0)
    box.holder:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0)
    Style.Shell(box.holder)
    box.bar = Style.Bar(box.holder, nil, ns.MEDIA.bars.xp)
    box.bar:SetPoint("TOPLEFT", box.holder, "TOPLEFT", XPOrbs.PREVIEW_PAD, -XPOrbs.PREVIEW_PAD)
    box.bar:SetPoint("BOTTOMRIGHT", box.holder, "BOTTOMRIGHT", -XPOrbs.PREVIEW_PAD, XPOrbs.PREVIEW_PAD)
    box.layer = CreateFrame("Frame", nil, box)
    box.layer:SetAllPoints(box)
    box.layer:SetFrameLevel(box.holder:GetFrameLevel() + 10)
    box.value, box.turn = XPOrbs.PREVIEW_START, 0
    box.bar:SetValue(box.value)

    -- Painted as the bar paints experience (even at the level cap, where the
    -- panel's shows reputation), each time it shows: the player can change it.
    function box.Paint()
        ns.XP.Paint({ color = ns.XP.COLOR }, box.bar)
    end

    -- The fill's edge, in the layer's units, from the preview's own layout
    -- (the bar runs along its bottom); nil once the preview is hidden.
    local function aim()
        local w = box:GetWidth()
        if not box:IsVisible() or type(w) ~= "number" or w <= 0 then return nil end
        local lo, hi = box.bar:GetMinMaxValues()
        local v = box.bar:GetValue()
        local p = (hi > lo) and math.max(0, math.min(1, (v - lo) / (hi - lo))) or 0
        local pad = XPOrbs.PREVIEW_PAD
        return pad + (w - 2 * pad) * p, pad + XPOrbs.PREVIEW_BAR / 2
    end

    local function land(b)
        box.value = math.min(1, box.value + b.step)
        Style.SetBarValue(box.bar, box.value)
    end

    function box.Fire()
        if box.still or not box:IsVisible() or not M.On() then return end
        if box.value >= XPOrbs.PREVIEW_FULL then
            box.value = XPOrbs.PREVIEW_START
            Style.SetBarValue(box.bar, box.value)
        end
        box.turn = box.turn % #XPOrbs.PREVIEW_SPOTS + 1
        local s = XPOrbs.PREVIEW_SPOTS[box.turn]
        local w, h = box:GetWidth() or 0, box:GetHeight() or 0
        burst({ gain = XPOrbs.PREVIEW_GAIN, max = 1, count = XPOrbs.PREVIEW_ORBS },
            { x = w * s[1], y = h * s[2], known = true },
            { layer = box.layer, aim = aim, onLand = land })
    end

    box:SetScript("OnShow", function()
        box.Paint()
        if box.still then return end
        if box.ticker then box.ticker:Cancel() end
        box.ticker = C_Timer.NewTicker(XPOrbs.PREVIEW_EVERY, box.Fire)
        C_Timer.After(M.SLOW, box.Fire)
    end)
    box:SetScript("OnHide", function()
        if box.ticker then box.ticker:Cancel(); box.ticker = nil end
    end)
    box.Paint()
    return box
end
