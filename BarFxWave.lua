-- Slosh's water: a line of heights from the bar's start (x = 0) to its moving
-- end (x = 1), moved like shallow water. A wave runs along at a set speed,
-- bounces off both ends and dies down, higher ripples sooner than the long
-- swell, and the water's volume never changes. Once level it sleeps and
-- costs nothing. Pure arithmetic with no game calls, so it is the same in
-- the fake game. Heights are in bar heights, up is positive.

local _, DUI = ...
local BarFx = DUI.BarFx

local Wave = {}
BarFx.Wave = Wave

-- c: how many bar lengths a wave runs in a second. nu: damping that grows with
-- how fine a ripple is. gamma: damping of everything. SUB: the longest step
-- worked at once, for a stable result. LONGEST: a frame longer than this (a
-- hitch) is worked as this long. REST: below this much movement it is level.
Wave.C, Wave.NU, Wave.GAMMA = 2.3, 0.004, 1.6
Wave.SUB, Wave.LONGEST, Wave.REST = 1 / 240, 1 / 15, 2e-5
Wave.MAX = 3   -- no height ever goes past this, whatever happens

-- How a push spreads along the water: the share of the long swell, the one
-- that dips in the middle and the shorter ripple. A hit jolts it end to end
-- with a ripple on top; a heal is a softer swell.
Wave.HIT = { 0.9, 0, 0.45 }
DUI.Palette.Role("core.barFxWave.hit", Wave.HIT)   -- a theme can replace it (Palette.lua)
Wave.HEAL = { 0.9, 0.2, 0 }
DUI.Palette.Role("core.barFxWave.heal", Wave.HEAL)   -- a theme can replace it (Palette.lua)

local cos, pi, ceil, floor, min, max = math.cos, math.pi, math.ceil, math.floor, math.min, math.max

function Wave.New(n)
    n = max(4, floor(n or 24))
    local f = { n = n, h = {}, v = {}, a = {}, modes = {}, awake = false }
    for i = 1, n do
        f.h[i], f.v[i], f.a[i] = 0, 0, 0
        -- Measured from the end, so a push of the end comes first there.
        local x = 1 - (i - 1) / (n - 1)
        f.modes[i] = { cos(pi * x), cos(2 * pi * x), cos(3 * pi * x) }
    end
    return f
end

local function level(f)
    for i = 1, f.n do f.h[i], f.v[i] = 0, 0 end
    f.awake = false
end
Wave.Level = level

-- Pushes the water: shape is Wave.HIT or Wave.HEAL, strength how hard and
-- which way the end goes first (below 0 down).
function Wave.Kick(f, shape, strength)
    if type(strength) ~= "number" or strength == 0 then return end
    for i = 1, f.n do
        local m = f.modes[i]
        f.v[i] = f.v[i] + strength * (shape[1] * m[1] + shape[2] * m[2] + shape[3] * m[3])
    end
    f.awake = true
end

-- Moves the water on by dt seconds. Returns true while it still moves.
function Wave.Step(f, dt)
    if not f.awake then return false end
    if type(dt) ~= "number" or dt <= 0 then return true end
    dt = min(dt, Wave.LONGEST)
    local steps = ceil(dt / Wave.SUB)
    local sd = dt / steps
    local n, h, v, a = f.n, f.h, f.v, f.a
    local dx = 1 / (n - 1)
    local c2, nu, g = (Wave.C / dx) ^ 2, Wave.NU / (dx * dx), Wave.GAMMA
    for _ = 1, steps do
        -- Both ends reflect: the water past them mirrors the water inside.
        a[1] = c2 * (2 * h[2] - 2 * h[1]) + nu * (2 * v[2] - 2 * v[1]) - g * v[1]
        a[n] = c2 * (2 * h[n - 1] - 2 * h[n]) + nu * (2 * v[n - 1] - 2 * v[n]) - g * v[n]
        for i = 2, n - 1 do
            a[i] = c2 * (h[i - 1] - 2 * h[i] + h[i + 1]) + nu * (v[i - 1] - 2 * v[i] + v[i + 1]) - g * v[i]
        end
        for i = 1, n do
            v[i] = v[i] + a[i] * sd
            h[i] = h[i] + v[i] * sd
        end
    end
    -- The same amount of water: the mean stays at level.
    local sum = 0.5 * (h[1] + h[n])
    for i = 2, n - 1 do sum = sum + h[i] end
    local mean = sum * dx
    local e, lim = 0, Wave.MAX
    for i = 1, n do
        local hi = h[i] - mean
        if hi > lim then hi, v[i] = lim, 0 elseif hi < -lim then hi, v[i] = -lim, 0 end
        h[i] = hi
        e = e + hi * hi + v[i] * v[i] * 0.02
    end
    e = e / n
    -- A bad number (NaN or infinite) or water that has settled: level, asleep.
    if e ~= e or e == math.huge or e < Wave.REST then level(f) end
    return true
end

-- The height at x (0 the start, 1 the end), smooth between the points.
function Wave.Sample(f, x)
    local n, h = f.n, f.h
    if x <= 0 then return h[1] end
    if x >= 1 then return h[n] end
    local u = x * (n - 1)
    local i = floor(u) + 1
    local t = u - (i - 1)
    local p1, p2 = h[i], h[min(n, i + 1)]
    local p0 = i > 1 and h[i - 1] or 2 * p1 - p2
    local p3 = i + 2 <= n and h[i + 2] or 2 * p2 - p1
    local t2 = t * t
    return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (3 * p1 - p0 - 3 * p2 + p3) * t2 * t)
end

-- How fast the water rises or falls at x, in bar heights a second.
function Wave.Speed(f, x)
    local n, v = f.n, f.v
    if x <= 0 then return v[1] end
    if x >= 1 then return v[n] end
    local u = x * (n - 1)
    local i = floor(u) + 1
    local t = u - (i - 1)
    return v[i] + (v[min(n, i + 1)] - v[i]) * t
end
