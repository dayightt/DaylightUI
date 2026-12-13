-- Ignite: when your frame's glows turn red in a fight, the red runs out from
-- the portrait along the glow like a lit fuse, a spark at its front. When the
-- fight ends it cools from the far end back to the portrait, embers flickering
-- out. Only the glows move: the outline follows them when the glow lights it
-- (Light the border), and keeps its own colors when it doesn't.
-- Nothing here is game state: the fight's color is plain (UF.ApplyThreat).

local _, ns = ...
local DUI = DaylightUI
local Style, Motion = DUI.Style, DUI.Motion

local Ignite = {}
ns.Ignite = Ignite

-- Where the front starts past the portrait's middle, and how far it runs
-- past the frame's far end, in shares of the frame's width.
Ignite.LEAD = 0.08
Ignite.PAST = 0.2
Ignite.PAST_COOL = 0.1
Ignite.PORTRAIT_AT = 0.13   -- a portrait's middle when the frame can't be measured
Ignite.EMBERS = 0.45

local function clamp(v) return v < 0 and 0 or (v > 1 and 1 or v) end

-- One color stays one table for both ends, so it's painted as one color.
local function copyPair(lo, hi)
    local l = { lo[1], lo[2], lo[3] }
    return { lo = l, hi = lo == hi and l or { hi[1], hi[2], hi[3] } }
end

-- Between own (k 0) and red (k 1) through the spark's color: a straight
-- blend of two colors far apart (teal and red) passes through a dull gray.
local function mix(out, a, b, k)
    local spark = DUI.ShellGlow.FUSE_SPARK
    local from, to = a, spark
    if k >= 0.5 then from, to, k = spark, b, k * 2 - 1 else k = k * 2 end
    out[1] = from[1] + (to[1] - from[1]) * k
    out[2] = from[2] + (to[2] - from[2]) * k
    out[3] = from[3] + (to[3] - from[3]) * k
end

-- A pair between own and red, each end its own share, written into out
-- (kept per run, so nothing is made each frame).
local function blend(out, own, red, kl, kh)
    mix(out.lo, own.lo, red, kl)
    if out.hi ~= out.lo then mix(out.hi, own.hi, red, kh) end
    return out
end

-- A pair to blend into, one color or two like own.
local function pairLike(own)
    local lo = { 0, 0, 0 }
    return { lo = lo, hi = own.lo == own.hi and lo or { 0, 0, 0 } }
end

local function screenLeft(w)
    local left = w.GetLeft and w:GetLeft()
    local k = w.GetEffectiveScale and w:GetEffectiveScale()
    if type(left) ~= "number" or type(k) ~= "number" then return nil end
    return left * k, k
end

-- Where the portrait's middle sits along the frame (a share of its width),
-- and which way the red runs from it (1 rightward, -1 leftward).
local function portraitAt(f, s)
    local p = f.portrait
    if not (p and p:IsShown()) then return 0, 1 end
    local left, k = screenLeft(s)
    local cx = p.GetCenter and p:GetCenter()
    local pk = p.GetEffectiveScale and p:GetEffectiveScale()
    local w = DUI.ShellGlow.Width(s)
    if not left or type(cx) ~= "number" or type(pk) ~= "number" or not w or w <= 0 then
        return Ignite.PORTRAIT_AT, 1
    end
    local at = (cx * pk - left) / (w * k)
    at = math.max(-0.5, math.min(1.5, at))
    return at, at > 0.5 and -1 or 1
end

-- The lit border's share of red at each end, from where the front is (pos,
-- a share of the shell's width, counted from the side it starts on): the near
-- end catches as the front leaves, the far end as it arrives.
Ignite.CATCH = 0.3
local function litShares(x, w, run)
    if w <= 0 then return 1, 1 end
    local pos = x / w
    if run.dir == -1 then pos = 1 - pos end
    local from = run.dir == 1 and run.start or 1 - run.start
    local near = clamp((pos - from) / Ignite.CATCH)
    local far = clamp((pos - (1 - Ignite.CATCH)) / Ignite.CATCH)
    if run.dir == 1 then return near, far end
    return far, near
end

-- The run's shells: the frame's and its name tab's, each with its own colors
-- and where it sits against the frame.
local function addShell(run, sh, red)
    local Glow = DUI.ShellGlow
    local spec = sh and Glow.Of(sh)
    if not spec then return end
    local lo, hi = Glow.Colors(spec, sh, nil)
    local own = copyPair(lo, hi)
    if not Glow.FuseStart(sh, run.dir, red, red, own.lo, own.hi) then return end
    -- The outline moves only when the glow lights it (and no highlight such
    -- as the red outline has taken it over).
    local lit = Glow.Lit(sh) ~= nil
    run.shells[#run.shells + 1] = { s = sh, own = own, lit = lit, pair = { lo = { 0, 0, 0 }, hi = { 0, 0, 0 } } }
end

local function shellX(run, e, u)
    local s = e.s
    local w = DUI.ShellGlow.Width(s)
    if run.left then
        local left, k = screenLeft(s)
        if left then return (run.left + u * run.width - left) / k, w end
    end
    return u * w, w
end

local function paintPortrait(run, k)
    local r = run.ring
    if not r then return end
    r.over = blend(r.over, r.own, run.red, k, k)
    if r.join then
        r.join.glowOver = r.over
        Style.PaintJoin(r.join, run.shell)
    else
        run.f.ringGlowOver = r.over
        ns.UF.PaintRing(run.f)
    end
end

-- One frame of the run: the front at u, spark its light (0 to 1).
local function step(run, u, spark)
    run.u = u
    local Glow = DUI.ShellGlow
    for _, e in ipairs(run.shells) do
        local x, w = shellX(run, e, u)
        Glow.FuseAt(e.s, x, spark)
        if e.lit then
            local kl, kh = litShares(x, w, run)
            e.s.opts.litOver = blend(e.pair, e.own, run.red, kl, kh)
            Style.PaintShellColors(e.s)
        end
    end
    -- The portrait catches as the front passes its middle.
    paintPortrait(run, clamp((u - run.start) * run.dir / (Ignite.LEAD + 0.02)))
end

local function finish(run)
    local f = run.f
    if f.ignite == run then f.ignite = nil end
    local Glow = DUI.ShellGlow
    for _, e in ipairs(run.shells) do
        e.s.opts.litOver = nil
        Glow.FuseEnd(e.s)
        Style.PaintShellColors(e.s)
    end
    ns.UF.SetGlows(f, f.litBody, f.litRing)
    local j = run.ring and run.ring.join
    if j and ns.Socket.Join(f) == j then Style.PaintJoin(j, run.shell) end
end

function Ignite.Running(f)
    return f.ignite ~= nil
end

-- Runs the glows from their old colors to body (the frame's and tab's glow)
-- and ring (the portrait's), each a color or nil. False when nothing runs:
-- motion off, a sample frame, a change between two colors, nothing lit.
function Ignite.Run(f, body, ring, wasBody, wasRing)
    local prev = f.ignite
    local fromU = prev and prev.u
    if prev then
        f.ignite = nil
        Motion.Tween(prev, 1, 1, 0)
        for _, e in ipairs(prev.shells) do
            e.s.opts.litOver = nil
            DUI.ShellGlow.FuseEnd(e.s)
            Style.PaintShellColors(e.s)
        end
    end
    if not Motion.On() or f.test then return false end
    local s = Style.GetShell(f)
    if not s then return false end
    -- Only a glow lighting up or going out runs; a new color swaps at once.
    local bodyMoves = (body == nil) ~= (wasBody == nil)
    local ringMoves = (ring == nil) ~= (wasRing == nil)
    if (body ~= wasBody and not bodyMoves) or (ring ~= wasRing and not ringMoves) then return false end
    if not (bodyMoves or ringMoves) then return false end
    local lighting = (body or ring) ~= nil
    local red = body or ring or wasBody or wasRing
    local at, dir = portraitAt(f, s)
    local start = at - dir * Ignite.LEAD
    local far = 0.5 + dir * (0.5 + (lighting and Ignite.PAST or Ignite.PAST_COOL))
    local run = { f = f, shell = s, red = red, dir = dir, start = start, shells = {} }
    local left, k = screenLeft(s)
    if left then run.left, run.width = left, DUI.ShellGlow.Width(s) * k end
    -- The frame's colors are final from the start: anything that repaints
    -- mid-run paints the end. Only the copies and the lit border move.
    if bodyMoves then
        addShell(run, s, red)
        if f.tab then addShell(run, Style.GetShell(f.tab), red) end
    end
    for _, e in ipairs(run.shells) do
        if e.lit then
            e.s.opts.litOver = blend(e.pair, e.own, red, lighting and 0 or 1, lighting and 0 or 1)
        end
    end
    local Glow = DUI.ShellGlow
    if ringMoves and f.portrait then
        local j = f.socketOn and ns.Socket.Join(f)
        local spec
        if j then spec = Glow.OfJoin(j, s) elseif not f.socketOn then spec = ns.UF.RingGlow(f) end
        if spec then
            local lo, hi = Glow.Colors(spec, s, nil)
            local own = copyPair(lo, hi)
            run.ring = { join = j or nil, own = own, over = pairLike(own) }
        end
    end
    if #run.shells == 0 and not run.ring then return false end
    -- Colors that don't run (a part with no glow) take their end at once.
    ns.UF.SetGlows(f, body, ring)
    f.ignite = run
    local from = fromU or (lighting and start or far)
    local to = lighting and far or start
    if lighting then
        Motion.Clock(run, Motion.SLOW + Motion.NORMAL, function(t)
            local u = from + (to - from) * Motion.Out(clamp(t / Motion.SLOW))
            step(run, u, 1 - clamp((t - Motion.SLOW) / Motion.NORMAL))
        end, function() finish(run) end)
    else
        Motion.Clock(run, Motion.SLOW, function(t, p)
            local flicker = (math.sin(t * 61) * 0.5 + 0.5) * (math.sin(t * 23) * 0.5 + 0.5)
            step(run, from + (to - from) * Motion.InOut(p), Ignite.EMBERS * flicker * (1 - p))
        end, function() finish(run) end)
    end
    return true
end
