-- Where a retail stat starts giving less: past each breakpoint a point of its
-- rating is worth less than before. Only what your rating gives counts, not what
-- talents, buffs or your class add on top. No frames here.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
if not DUI.IS_RETAIL then ns.Breakpoints = false; return end   -- false, not missing: Module.lua lists it

local Breakpoints = {}
ns.Breakpoints = Breakpoints

-- The game's own curves (GlobalCurve and CurvePoint in its data, 12.1.7): the
-- percent a rating would give if nothing were lost, and the percent it gives.
local MAIN = { { 0, 0 }, { 30, 30 }, { 40, 39 }, { 50, 47 }, { 60, 54 }, { 80, 66 }, { 100, 76 }, { 200, 126 } }
local MINOR = { { 0, 0 }, { 10, 10 }, { 15, 14 }, { 20, 17 }, { 25, 19 }, { 100, 49 } }
Breakpoints.CURVE = { crit = MAIN, haste = MAIN, mastery = MAIN, versatility = MAIN, leech = MINOR, avoidance = MINOR, speed = MINOR }
Breakpoints.LISTED = 3   -- the hover lists this many, and always the next one

-- What a point is worth on the stretch after curve point i, in percent.
local function worth(curve, i)
    local a, b = curve[i], curve[i + 1]
    return math.floor(100 * (b[2] - a[2]) / (b[1] - a[1]) + 0.5)
end

-- The stretch a percent from rating is on.
local function stretch(curve, gear)
    local at = 1
    -- The game's percent can land a hair under a breakpoint it has reached.
    for i = 2, #curve - 1 do if gear >= curve[i][2] - 0.0001 then at = i end end
    return at
end

-- What a point of this stat is worth now in percent, 100 before the first
-- breakpoint; nil for a stat without any, or never read yet.
function Breakpoints.Worth(row)
    local curve = Breakpoints.CURVE[row.id]
    if not curve or not row.gear then return nil end
    return worth(curve, stretch(curve, row.gear))
end

-- Your whole percent with this much from rating instead of what you have. Haste
-- multiplies with whatever else speeds you up; the others add up.
local function total(row, gear)
    local scale, now = row.scale or 1, row.values[1]
    if row.id == "haste" then return ((1 + now / 100) / (1 + row.gear / 100) * (1 + gear / 100) - 1) * 100 end
    return now + (gear - row.gear) * scale
end

-- The hover's numbers: { gear, worth, need, list = { { total, worth, past } } }.
-- need: the rating still missing to the next breakpoint. nil while they're hidden.
function Breakpoints.Read(row)
    local curve = Breakpoints.CURVE[row.id]
    if not curve or not row.gear or row.secret or row.stale or not row.values then return nil end
    local at = stretch(curve, row.gear)
    local out = { gear = row.gear * (row.scale or 1), worth = worth(curve, at), list = {} }
    local a, b = curve[at], curve[at + 1]
    -- The percent this rating would give with nothing lost.
    local full = a[1] + (row.gear - a[2]) * (b[1] - a[1]) / (b[2] - a[2])
    if at < #curve - 1 and full > 0 and (row.rating or 0) > 0 then
        out.need = math.max(1, math.ceil(row.rating * (b[1] / full - 1)))
    end
    for i = 2, math.min(#curve - 1, math.max(Breakpoints.LISTED + 1, at + 1)) do
        out.list[#out.list + 1] = { total = total(row, curve[i][2]), worth = worth(curve, i), past = i <= at }
    end
    return out
end
