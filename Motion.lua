-- Shared animation helpers. Three speeds, ease-out, and one switch
-- (general.motion): when it's off every helper jumps straight to its end
-- state. Only Daylight UI's own regions are animated.

local _, DUI = ...

local Motion = {}
DUI.Motion = Motion

Motion.FAST, Motion.NORMAL, Motion.SLOW = 0.12, 0.2, 0.4
Motion.CLOSE = 0.3 -- fading out only
Motion.GHOST_EDGE = 0.1 -- a ghost's border is heavier than its background, so it fades first

function Motion.On()
    local g = DUI.DB and DUI.DB.General and DUI.DB.General()
    return not (g and g.motion == false)
end

-- The animated glow styles a player picks from (main buttons, the nameplate target
-- outline, the Cooldown Manager), drawn by Widgets' W.GlowAround. Kept here so the
-- options list, built before the widgets load, knows them.
Motion.GLOW_STYLES = { circle = "Circling", comet = "Comet", breathe = "Breathing", twinkle = "Twinkle", shine = "Shine" }
Motion.GLOW_STYLE_ORDER = { "circle", "comet", "breathe", "twinkle", "shine" }

-- Window motions: how Daylight UI's windows open and close. Glide is Daylight UI's
-- own; other addons add theirs (API.md "Window motions"), picked in General
-- (`windowMotion`). A motion only shapes the move: the times stay Daylight UI's
-- (Feel.OPEN, Feel.CLOSE, Motion.NORMAL, Motion.CLOSE), so every window keeps
-- one rhythm, and Motion effects off still snaps.
Motion.WINDOW_MOTIONS = { glide = { label = "Glide" } }
Motion.WINDOW_MOTION_ORDER = { "glide" }
Motion.MOTION_REACH = 200   -- px, the farthest a motion may move a window from its spot

-- Adds or updates a motion. spec: label, open(m, t), close(m, t), owner.
function Motion.AddWindowMotion(key, spec)
    if not Motion.WINDOW_MOTIONS[key] then Motion.WINDOW_MOTION_ORDER[#Motion.WINDOW_MOTION_ORDER + 1] = key end
    Motion.WINDOW_MOTIONS[key] = { label = spec.label, open = spec.open, close = spec.close, owner = spec.owner }
end

-- The motion to use now, or nil for Glide (also when motion is off, or the
-- picked one is gone or broke; the saved pick is kept).
function Motion.PickedWindowMotion()
    if not Motion.On() then return nil end
    local g = DUI.DB and DUI.DB.General and DUI.DB.General()
    local key = g and g.windowMotion
    local st = key and key ~= "glide" and Motion.WINDOW_MOTIONS[key]
    if st and not st.broken then return st end
    return nil
end

-- What a motion's function is handed: m:Alpha(a), m:Offset(dx, dy), m.width,
-- m.height. moves: false for a window that only fades (bags, the options
-- window): moving those each frame costs frame rate, so Offset does nothing.
local function motionHandle(frame, moves, nudge)
    local m = frame.__duiMotionHandle
    if not m then
        m = {}
        function m:Alpha(a)
            if type(a) ~= "number" then return end
            frame:SetAlpha(math.max(0, math.min(1, a)))
        end
        function m:Offset(dx, dy)
            if not m.moves or not m.nudge then return end
            local R = Motion.MOTION_REACH
            dx = type(dx) == "number" and math.max(-R, math.min(R, dx)) or 0
            dy = type(dy) == "number" and math.max(-R, math.min(R, dy)) or 0
            m.nudge(frame, dx, dy)
        end
        frame.__duiMotionHandle = m
    end
    m.moves, m.nudge = moves, nudge
    m.width, m.height = frame:GetWidth(), frame:GetHeight()
    return m
end

-- One step of a motion: way is "open" or "close", t its eased share (0 to 1).
-- Returns false once the motion broke (it's said once and Glide is used after).
function Motion.StepWindowMotion(st, frame, way, t, moves, nudge)
    local fn = st[way]
    if type(fn) ~= "function" then
        -- A motion with only one way: the other is a plain fade.
        frame:SetAlpha(way == "open" and t or 1 - t)
        return true
    end
    local ok = DUI.SafeCallAs(st.owner or "a window motion", fn, motionHandle(frame, moves, nudge), t)
    if not ok and not st.broken then
        st.broken = true
        if DUI.Print then
            DUI.Print(string.format(DUI.L["%s: its window motion stopped working, so windows glide again."], st.owner or "?"))
        end
    end
    return ok
end

-- A dropdown's values and order: first = { key, name } leads, then "none" named
-- none (when given), then the styles.
function Motion.GlowChoices(none, first)
    local values, order = {}, {}
    if first then values[first[1]], order[1] = first[2], first[1] end
    if none then values.none = none; order[#order + 1] = "none" end
    for _, k in ipairs(Motion.GLOW_STYLE_ORDER) do values[k] = Motion.GLOW_STYLES[k]; order[#order + 1] = k end
    return values, order
end

-- Each region keeps its own animation groups, created once and reused.
local function group(region, key)
    region.__duiMotion = region.__duiMotion or {}
    local g = region.__duiMotion[key]
    if g then g:Stop() else
        g = region:CreateAnimationGroup()
        region.__duiMotion[key] = g
    end
    return g
end

local function alphaAnim(g, from, to, dur, delay)
    g:SetToFinalAlpha(true)
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(from)
    a:SetToAlpha(to)
    a:SetDuration(dur)
    if delay then a:SetStartDelay(delay) end
    a:SetSmoothing("OUT")
    return a
end

-- A window's fade is stepped by hand with SetAlpha on the window kit's driver,
-- never an alpha animation: starting one makes the client walk every frame
-- under the window at once, about 28 ms on a full bag (a stutter on each open),
-- where a SetAlpha costs a fraction of a millisecond. Each frame's fade runs
-- under a stand-in key of its own, so the kit settling the frame's own moves
-- (a layout) never cuts the fade short.
local fadeKeys = setmetatable({}, { __mode = "k" })
local function fadeKey(frame)
    local k = fadeKeys[frame]
    if not k then k = {}; fadeKeys[frame] = k end
    return k
end
local function feel() return DUI.Win and DUI.Win.Feel end

-- A window fade in or out still running.
function Motion.Fading(frame)
    local k, Feel = fadeKeys[frame], feel()
    return k ~= nil and Feel ~= nil and Feel.Moving(k)
end

-- Runs a window fade to its end now (a fade out hides the window).
function Motion.SettleFade(frame)
    local k, Feel = fadeKeys[frame], feel()
    if k and Feel then Feel.Settle(k) end
end

-- Stops a fade in still stepping, where it is (another fade takes over).
local function stopSteps(frame)
    local k, Feel = fadeKeys[frame], feel()
    if k and Feel then Feel.Cancel(k, "appear") end
end

-- A long list or a big panel fading in from clear, stepped like a window's fade
-- and for the same reason: Motion.Fade and Motion.SlideIn start an alpha
-- animation, which walks every row under it at once.
local function endListFade(frame)
    local k, Feel = fadeKeys[frame], feel()
    if not (k and k.list and Feel) then return end
    k.list = nil
    Feel.Cancel(k, "list")
    frame:SetAlpha(1)
end

function Motion.FadeList(frame, dur)
    local Feel = feel()
    if not Feel then frame:SetAlpha(1); return end
    local k = fadeKey(frame)
    k.list = true
    Feel.Run(k, "list", 0, 1, dur or Motion.NORMAL, "sine", function(a) frame:SetAlpha(a) end,
        function() k.list = nil end)
end

-- An alpha fade that holds its end value. One group per region, reused (a new
-- one per call piled up on lines that fade often). A fade still playing stops.
function Motion.Fade(region, from, to, dur, delay)
    stopSteps(region)
    endListFade(region)
    if not Motion.On() then region:SetAlpha(to); return end
    local g = group(region, "fade")
    local a = g.__alpha
    if not a then
        g:SetToFinalAlpha(true)
        a = g:CreateAnimation("Alpha")
        a:SetSmoothing("OUT")
        g.__alpha = a
    end
    a:SetFromAlpha(from)
    a:SetToAlpha(to)
    a:SetDuration(dur or Motion.NORMAL)
    a:SetStartDelay(delay or 0)
    region:SetAlpha(to)
    g:Play()
    return g
end

-- Scale from `from` up to 1 while fading in.
function Motion.Pop(region, from, dur)
    region:SetAlpha(1)
    if not Motion.On() then return end
    dur = dur or Motion.NORMAL
    from = from or 0.6
    local g = region.__duiPop
    if g then g:Stop() else
        g = region:CreateAnimationGroup()
        g.grow = g:CreateAnimation("Scale")
        g.grow:SetScaleTo(1, 1)
        g.grow:SetSmoothing("OUT")
        g.fade = alphaAnim(g, 0, 1, dur)
        region.__duiPop = g
    end
    g.grow:SetScaleFrom(from, from)
    g.grow:SetDuration(dur)
    g.fade:SetDuration(dur)
    g:Play()
end

-- Scale from `from` back to 1 without touching alpha: a nudge on something
-- already shown.
function Motion.Bump(region, from, dur)
    if not Motion.On() then return end
    from = from or 1.15
    local g = region.__duiBump
    if g then g:Stop() else
        g = region:CreateAnimationGroup()
        g.grow = g:CreateAnimation("Scale")
        g.grow:SetScaleTo(1, 1)
        g.grow:SetSmoothing("OUT")
        region.__duiBump = g
    end
    g.grow:SetScaleFrom(from, from)
    g.grow:SetDuration(dur or Motion.FAST)
    g:Play()
end

-- One second of a big countdown number: it eases in from `pop` times its size
-- over `inDur`, holds, and shrinks to `shrink` while fading over the last
-- `outDur`. into is how far through the second it is (0 to 1). Returns the
-- scale and alpha to set; with motion off it stands still.
Motion.BEAT = { pop = 1.25, shrink = 0.85, inDur = Motion.FAST, outDur = 0.15 }
function Motion.Beat(into, pop, shrink, inDur, outDur)
    if not Motion.On() then return 1, 1 end
    local B = Motion.BEAT
    pop, shrink = pop or B.pop, shrink or B.shrink
    inDur, outDur = inDur or B.inDur, outDur or B.outDur
    local function ease(p)
        if p <= 0 then return 0 end
        if p >= 1 then return 1 end
        return 1 - (1 - p) ^ 3
    end
    if into < inDur then
        local e = ease(into / inDur)
        return pop - (pop - 1) * e, e
    elseif into > 1 - outDur then
        local e = ease((into - (1 - outDur)) / outDur)
        return 1 - (1 - shrink) * e, 1 - e
    end
    return 1, 1
end

-- Full alpha fading to nothing.
function Motion.Flash(texture, dur)
    if not Motion.On() then texture:Hide(); return end
    local g = texture.__duiFlash
    if g then g:Stop() else
        g = texture:CreateAnimationGroup()
        alphaAnim(g, 1, 0, dur or Motion.NORMAL)
        g:SetScript("OnFinished", function() texture:Hide() end)
        texture.__duiFlash = g
    end
    texture:SetAlpha(1)
    texture:Show()
    g:Play()
end

-- Fade in plus a lift of `rise` px (visual only, the frame never moves). Only
-- lift small windows: the client re-places every child on each frame of the
-- lift, so a window full of buttons (bags with 100+ slots) dropped about 10
-- fps. The bags only fade.
function Motion.Appear(frame, rise)
    frame:SetAlpha(1)
    if not Motion.On() then return end
    local st = Motion.PickedWindowMotion()
    local Feel = DUI.Win and DUI.Win.Feel
    if st and Feel then
        frame:SetAlpha(0)
        Feel.Run(frame, "pluginMotion", 0, 1, Motion.NORMAL, "cubic", function(t)
            if not Motion.StepWindowMotion(st, frame, "open", t, false) then
                Feel.Cancel(frame, "pluginMotion")
                frame:SetAlpha(1)
            end
        end, function() frame:SetAlpha(1) end)
        return
    end
    if Feel then
        local k = fadeKey(frame)
        Feel.Cancel(k, "vanish")
        frame:SetAlpha(0)
        Feel.Run(k, "appear", 0, 1, Motion.NORMAL, "sine", function(a) frame:SetAlpha(a) end)
    end
    if rise and rise ~= 0 then
        local lift = group(frame, "appearLift")
        if not lift.__built then
            local t = lift:CreateAnimation("Translation")
            t:SetOffset(0, -rise)
            t:SetDuration(Motion.NORMAL)
            t:SetSmoothing("OUT")
            lift.__built = true
        end
        lift:Play(true) -- reversed: from `rise` px low up to rest
    end
end

-- Closing: fade out over CLOSE, then Hide. A window counts as closed from the
-- start of the fade (Motion.Shown), and showing it again mid-fade (via
-- Motion.Window's hooks) cancels the fade at full alpha.
function Motion.Vanish(frame)
    if not frame:IsShown() or frame.__duiVanishing then return end
    if DUI.Sound then DUI.Sound.Play("close", frame.duiGameSounds and frame.duiGameSounds.close) end
    if DUI.Pad then DUI.Pad.Leaving(frame) end   -- before the Hide, see Pad.Leaving
    if not Motion.On() then frame:Hide(); return end
    frame.__duiVanishing = true
    -- Escape is free again the moment the window starts to close.
    if frame.__duiEsc then frame.__duiEsc:Hide() end
    local m = frame.__duiMotion
    if m and m.appearLift then m.appearLift:Stop() end
    local Feel = feel()
    if Feel then Feel.Cancel(fadeKey(frame), "appear") end
    local st = Motion.PickedWindowMotion()
    if st and Feel then
        local function gone()
            if not frame.__duiVanishing then return end
            frame.__duiVanishing = nil
            frame:Hide()
            frame:SetAlpha(1)
        end
        Feel.Run(frame, "pluginMotion", 0, 1, Motion.CLOSE, "both", function(t)
            if not Motion.StepWindowMotion(st, frame, "close", t, false) then
                Feel.Cancel(frame, "pluginMotion")
                gone()
            end
        end, gone)
        return
    end
    local function gone()
        if not frame.__duiVanishing then return end
        frame.__duiVanishing = nil
        frame:Hide()
        frame:SetAlpha(1)
    end
    if not Feel then return gone() end
    Feel.Run(fadeKey(frame), "vanish", 1, 0, Motion.CLOSE, "sine", function(a) frame:SetAlpha(a) end, gone)
end

-- Shown and not on its way out. Toggles should ask this.
function Motion.Shown(frame)
    return frame:IsShown() and not frame.__duiVanishing
end

local function cancel(frame)
    if not frame.__duiVanishing then return end
    frame.__duiVanishing = nil
    local Feel = feel()
    if Feel then
        Feel.Cancel(fadeKey(frame), "vanish")
        Feel.Cancel(frame, "pluginMotion")
    end
    frame:SetAlpha(1)
    if frame.__duiEsc then frame.__duiEsc:Show() end
    if DUI.Pad then DUI.Pad.Returning(frame) end
end

-- A tiny hidden stand-in in UISpecialFrames for one of Daylight UI's windows.
-- The game's Escape hides every shown frame on that list, and so does losing
-- control of the character (fear, a stun), in a fight too, when a window's own
-- keys are off. Shown while the window is open; its OnHide calls close() when
-- the game hid it. Motion.EscapeShown(esc, false) hides it without closing.
local escapes = 0
function Motion.EscapeFor(close)
    escapes = escapes + 1
    local name = "DaylightUIEscape" .. escapes
    local esc = CreateFrame("Frame", name, UIParent)
    esc:SetSize(1, 1)
    esc:EnableMouse(false)
    esc:Hide()
    -- Hidden along with its parent (Alt+Z hides the whole UI) isn't Escape.
    esc:SetScript("OnHide", function(self)
        if not self:IsShown() and not self.quiet then close() end
    end)
    tinsert(UISpecialFrames, name)
    return esc
end

function Motion.EscapeShown(esc, on)
    if on then esc:Show(); return end
    esc.quiet = true
    esc:Hide()
    esc.quiet = nil
end

-- Wires one of Daylight UI's windows once: it Appears on show (with a `rise` px lift,
-- or fade only), and Escape fades it out through a stand-in (Motion.EscapeFor).
-- With ownEscape the window handles Escape itself (the setup guide), so there's
-- no stand-in.
function Motion.Window(frame, rise, ownEscape)
    if frame.__duiWired then return end
    frame.__duiWired = true
    local esc
    if not ownEscape then
        esc = Motion.EscapeFor(function() Motion.Vanish(frame) end)
        frame.__duiEsc = esc
        if frame:IsShown() then esc:Show() end
    end
    if DUI.Pad then DUI.Pad.Follow(frame, function() Motion.Vanish(frame) end) end
    frame:HookScript("OnShow", function(self)
        -- The whole UI came back (Alt+Z) during the fade out: it goes on closing.
        -- Shown on purpose, the Show hook below stops the fade.
        if self.__duiVanishing then return end
        if esc then esc:Show() end
        if DUI.Sound then DUI.Sound.Play("open", self.duiGameSounds and self.duiGameSounds.open) end
        Motion.Appear(self, rise)
    end)
    frame:HookScript("OnHide", function(self)
        if self.__duiVanishing then
            self.__duiVanishing = nil
            local Feel = feel()
            if Feel then
                Feel.Cancel(fadeKey(self), "vanish")
                Feel.Cancel(self, "pluginMotion")
            end
            self:SetAlpha(1)
            -- Hidden along with the whole UI mid-fade: it was closing, so it stays closed.
            if self:IsShown() then self:Hide() end
        end
        if esc then esc:Hide() end
    end)
    -- Shown again while still fading out fires no OnShow, so hook Show.
    hooksecurefunc(frame, "Show", cancel)
    hooksecurefunc(frame, "SetShown", function(self, on) if on then cancel(self) end end)
end

-- The game's own windows: fade in only, out of combat, never touching their
-- Hide. Their alpha is stepped each frame from clear up to its previous value
-- (the way the game fades its own map as you move), never with an alpha
-- animation. An animation on a game window loses whatever the window does to
-- its own parts while it plays (the world map's picture, shown once loaded,
-- stayed hidden; the game menu's button art, hidden as buttons were created,
-- came back). If anything else sets the window's alpha meanwhile (the map
-- fading itself) it wins and the fade stops. Closed mid-fade, the alpha is
-- restored.
local fading = setmetatable({}, { __mode = "k" }) -- window -> its fade
-- Game windows that already have the OnHide hook (tracked here, not on the frame).
local fadeWired = setmetatable({}, { __mode = "k" })

-- GetAlpha can return a value slightly off what was set.
local ALPHA_SLACK = 0.02

local function endFade(frame)
    local s = fading[frame]
    if not s then return end
    fading[frame] = nil
    s.over = true
    if math.abs(frame:GetAlpha() - s.last) <= ALPHA_SLACK then frame:SetAlpha(s.target) end
end

-- No fade for a secret alpha.
function Motion.FadeIn(frame)
    if not Motion.On() or (InCombatLockdown and InCombatLockdown()) then return end
    if frame.IsForbidden and frame:IsForbidden() then return end
    local old = fading[frame]
    local target = old and old.target or frame:GetAlpha()
    if DUI.IsSecret(target) then return end
    if old then old.over = true end
    if not fadeWired[frame] then
        fadeWired[frame] = true
        frame:HookScript("OnHide", endFade)
    end
    local s = { target = target, last = frame:GetAlpha(), steps = 0 }
    fading[frame] = s
    Motion.Tween(s, 0, target, Motion.NORMAL, function(a)
        if s.over then return end
        s.steps = s.steps + 1
        local now = frame:GetAlpha()
        -- Another addon's OnShow running after this one may put the window back
        -- to its own alpha in the same frame (OpenMap does on its first open).
        -- That's where the fade is heading anyway, so it carries on.
        local putBack = s.steps == 2 and not DUI.IsSecret(now) and math.abs(now - target) <= ALPHA_SLACK
        if not putBack and math.abs(now - s.last) > ALPHA_SLACK then
            s.over = true -- someone else owns it now
            fading[frame] = nil
            return
        end
        -- Combat started mid-fade. Nothing of the game's fades in combat, so jump to
        -- its own alpha.
        if InCombatLockdown and InCombatLockdown() then
            endFade(frame)
            return
        end
        s.last = a
        frame:SetAlpha(a)
    end, function()
        if fading[frame] == s then fading[frame] = nil end
    end)
end

function Motion.FadingIn(frame)
    return fading[frame] ~= nil
end

-- Game windows can't be held open to fade out (their Hide is the game's), so
-- a ghost does it: an empty copy of the window's frame, in the same spot,
-- fading out over CLOSE. Nothing of the game's is touched, only read.
-- dress(ghost) styles a new ghost once (the skin's window look). Call from
-- the window's OnHide.
-- unhooked: leaves the window without an OnShow hook, for one that mustn't run
-- addon code as it opens. Reopened mid-fade, the ghost then finishes under it.
local ghosts = {}
function Motion.Ghost(frame, dress, unhooked)
    if not Motion.On() then return end
    -- Still shown, so only the UI around it was hidden (Alt+Z), not closed.
    if frame:IsShown() or not UIParent:IsVisible() then return end
    if frame.IsForbidden and frame:IsForbidden() then return end
    -- Already faded out by the game itself (the loot window). A ghost would
    -- briefly bring it back at full alpha.
    if frame:GetAlpha() <= ALPHA_SLACK then return end
    -- Never visible at all (under a transparent parent, like the window kit's veil).
    if frame.GetEffectiveAlpha and frame:GetEffectiveAlpha() <= ALPHA_SLACK then return end
    local l, b, w, h = frame:GetRect()
    if not (l and b and w and h) or w <= 0 or h <= 0 then return end
    local g = ghosts[frame]
    if not g then
        g = CreateFrame("Frame", nil, UIParent)
        g:EnableMouse(false)
        g:Hide()
        -- dress returns the border, one of the ghost's frames, which fades over
        -- GHOST_EDGE (at the same alpha a heavy border lingers after the background).
        -- Fade a frame, never individual textures: a texture's own alpha fade lost
        -- its tint in game (a gradient border flashed white).
        local ok, edge = false, nil
        if dress then
            ok = DUI.SafeCall(function() edge = dress(g) end)
        end
        if ok and type(edge) == "table" and edge.CreateAnimationGroup then
            g.edge = edge
            alphaAnim(group(edge, "ghostEdge"), 1, 0, Motion.GHOST_EDGE)
        end
        local fade = g:CreateAnimationGroup()
        alphaAnim(fade, 1, 0, Motion.CLOSE)
        fade:SetScript("OnFinished", function() g:Hide() end)
        g.fade = fade
        ghosts[frame] = g
        -- Reopened mid-fade: the real window is back, so the ghost goes.
        if not unhooked then frame:HookScript("OnShow", function() fade:Stop(); g:Hide() end) end
    end
    local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    g:SetFrameStrata(frame:GetFrameStrata())
    g:SetFrameLevel(frame:GetFrameLevel())
    g:ClearAllPoints()
    g:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * s, b * s)
    g:SetSize(w * s, h * s)
    g.fade:Stop()
    g:SetAlpha(1)
    if g.edge then
        local ef = g.edge.__duiMotion.ghostEdge
        ef:Stop()
        g.edge:SetAlpha(1)
        ef:Play()
    end
    g:Show()
    g.fade:Play()
end

-- Number tweens share one driver. A new tween on a key replaces the old one.
local tweens, driver = {}, nil

-- A step or done callback that errors is reported (DUI.SafeCall, so BugSack
-- sees it and repeats are only counted) and the tween goes on.
local function run(fn, ...)
    if fn then DUI.SafeCall(fn, ...) end
end

-- Iterate over a copy, since a step or done may start, replace or end tweens,
-- and modifying a table under pairs breaks it ("invalid key to 'next'").
local walkKeys, walkTweens = {}, {}

local function tick(self, dt)
    local n = 0
    for key, tw in pairs(tweens) do
        n = n + 1
        walkKeys[n], walkTweens[n] = key, tw
    end
    for i = 1, n do
        local key, tw = walkKeys[i], walkTweens[i]
        walkKeys[i], walkTweens[i] = nil, nil
        -- Ended or replaced by an earlier tween's callback, so skip it.
        if tweens[key] == tw then
            tw.t = tw.t + dt * (tw.rate or 1)
            local p = tw.t / tw.dur
            if p >= 1 then
                tweens[key] = nil
                run(tw.step, tw.to)
                run(tw.done)
            else
                local e = 1 - (1 - p) ^ 3
                run(tw.step, tw.from + (tw.to - tw.from) * e)
            end
        end
    end
    if next(tweens) == nil then self:SetScript("OnUpdate", nil) end
end

function Motion.Tween(key, from, to, dur, step, done)
    dur = dur or Motion.NORMAL
    if not Motion.On() or dur <= 0 or from == to then
        tweens[key] = nil
        run(step, to)
        run(done)
        return
    end
    driver = driver or CreateFrame("Frame")
    tweens[key] = { from = from, to = to, dur = dur, t = 0, step = step, done = done }
    run(step, from)
    driver:SetScript("OnUpdate", tick)
end

-- A tween from 0 to 1 that runs a little past its end and settles back
-- (step gets the value, up to about 1.1): something springing into place.
function Motion.Spring(key, dur, step, done)
    Motion.Tween(key, 0, 1, dur or Motion.NORMAL, function(e)
        -- Tween eases out; take its plain progress back and apply a back-out curve.
        local p = 1 - (1 - math.min(1, math.max(0, e))) ^ (1 / 3)
        local s, q = 1.70158, p - 1
        step(1 + (s + 1) * q * q * q + s * q * q)
    end, done)
end

-- A plain clock for a move that shapes its own curves (a fuse running along a
-- glow): step gets the seconds so far and the plain progress (0 to 1).
function Motion.Clock(key, dur, step, done)
    Motion.Tween(key, 0, 1, dur, function(e)
        local p = 1 - (1 - math.min(1, math.max(0, e))) ^ (1 / 3)
        step(p * dur, p)
    end, done)
end

-- Runs a tween or clock on key `rate` times faster from now until it ends (8
-- by default): an opening the player cuts into by acting lands at once
-- instead of holding them back. Returns true when one was running.
Motion.HURRY = 8
function Motion.Hurry(key, rate)
    local tw = tweens[key]
    if not tw then return false end
    tw.rate = math.max(tw.rate or 1, rate or Motion.HURRY)
    return true
end

-- Whether a tween or clock still runs on key.
function Motion.Running(key) return tweens[key] ~= nil end

-- A line drawn in from its left end. line is a texture the caller anchors by
-- its LEFT; it is shown at p (0 to 1) of width, its colors staying where they
-- sit on the whole line (from and to, { r, g, b, a }, the ends of the full
-- line). head (optional) is a bright spot riding its front: it fades in over
-- the first 10% and out over the last 15%. A plain placer, so a scene with one
-- clock can lay it at any moment; Motion.DrawIn plays it on its own.
Motion.DRAW_HEAD_IN, Motion.DRAW_HEAD_OUT = 0.1, 0.15
local drawMid = { 0, 0, 0, 0 }
function Motion.DrawAt(line, p, width, from, to, head, headAlpha)
    p = p < 0 and 0 or p > 1 and 1 or p
    line:SetWidth(math.max(0.01, width * p))
    line:SetShown(p > 0)
    if from and to then
        for i = 1, 4 do drawMid[i] = (from[i] or 1) + ((to[i] or 1) - (from[i] or 1)) * p end
        DUI.Style.Gradient(line, "HORIZONTAL", from[1], from[2], from[3], from[4] or 1,
            drawMid[1], drawMid[2], drawMid[3], drawMid[4])
    end
    if head then
        local a = 0
        if p > 0 and p < 1 then
            a = math.min(1, p / Motion.DRAW_HEAD_IN, (1 - p) / Motion.DRAW_HEAD_OUT)
        end
        head:ClearAllPoints()
        head:SetPoint("CENTER", line, "RIGHT", 0, 0)
        head:SetAlpha(a * (headAlpha or 1))
        head:SetShown(a > 0)
    end
end

-- Plays Motion.DrawAt over dur (SLOW by default), eased in and out. opts:
-- width (the full line), from, to, head, headAlpha, dur, delay, key, done.
-- With motion off the line lands whole at once.
function Motion.DrawIn(line, opts)
    opts = opts or {}
    local key = opts.key or line
    local function at(p) Motion.DrawAt(line, p, opts.width, opts.from, opts.to, opts.head, opts.headAlpha) end
    if not Motion.On() then
        Motion.Tween(key, 0, 0, 0)
        at(1)
        if opts.done then opts.done() end
        return
    end
    local dur, delay = opts.dur or Motion.SLOW, opts.delay or 0
    at(0)
    Motion.Clock(key, delay + dur, function(s)
        at(Motion.InOut(math.max(0, math.min(1, (s - delay) / dur))))
    end, opts.done)
end

-- Ease in and out (cubic): slow away, quick through the middle, slow to rest.
function Motion.InOut(p)
    if p < 0.5 then return 4 * p * p * p end
    local q = -2 * p + 2
    return 1 - q * q * q / 2
end

-- Ease out (cubic): quick away, settling into place.
function Motion.Out(p)
    return 1 - (1 - p) ^ 3
end

-- The shared tween driver (nil until the first tween). Tests run it.
function Motion.Driver() return driver end

-- Overshoot and settle: p (0 to 1) eased so it runs a little past 1 and comes
-- back, ending exactly at 1. s is how far past (1.9 by default, about 10%).
Motion.BACK = 1.9
function Motion.Back(p, s)
    s = s or Motion.BACK
    if p >= 1 then return 1 end
    local q = p - 1
    return 1 + (s + 1) * q * q * q + s * q * q
end

-- A rock: step(v) is handed v tipping out to amp over FAST, swinging back a
-- third past level over SLOW, then settling at 0 over SLOW, like water
-- sloshing back. Asked again for the same key, it starts from where it is.
-- With motion off it goes straight to level.
Motion.ROCK_BACK = 0.35
local rockAt = {}
function Motion.Rock(key, amp, step)
    if not Motion.On() then
        rockAt[key] = nil
        Motion.Tween(key, 0, 0, 0, step)
        return
    end
    local function set(v) rockAt[key] = v; step(v) end
    local back = -Motion.ROCK_BACK * amp
    Motion.Tween(key, rockAt[key] or 0, amp, Motion.FAST, set, function()
        Motion.Tween(key, amp, back, Motion.SLOW, set, function()
            Motion.Tween(key, back, 0, Motion.SLOW, set, function() rockAt[key] = nil end)
        end)
    end)
end

-- Eases one of Daylight UI's regions to an alpha from wherever it is, stepped by hand
-- (no animation group, so nothing else's alpha on it is lost). Going up from
-- hidden it shows at 0 first. With hide, it's hidden once it reaches 0.
-- Asked for the same goal while already heading there, it carries on, unless
-- dur is 0: a snap always lands at once (a recycled plate's cast bar). Motion
-- off or a secret alpha goes straight there.
-- Each region keeps one key with its step and done made once, reading the goal
-- off the key: this runs from per-event paths (a cast bar, a mark), and two new
-- closures a call were steady garbage.
local function alphaKey(region)
    local key = region.__duiAlphaKey
    if key and key.step then return key end
    -- A key someone else left without its steps gets them, or the next tween
    -- would paint nothing and leave the region where it stood.
    key = key or {}
    key.step = function(a) region:SetAlpha(a) end
    key.done = function()
        key.goal = nil
        if key.hide and key.to <= 0 then region:Hide() end
    end
    region.__duiAlphaKey = key
    return key
end

function Motion.AlphaTo(region, to, dur, hide)
    local key = alphaKey(region)
    local shown = region:IsShown()
    if to > 0 and not shown then
        region:SetAlpha(0)
        region:Show()
    elseif to <= 0 and hide and not shown then
        Motion.Tween(key, 0, 0, 0)
        key.goal = nil
        return
    end
    local from = region:GetAlpha()
    if DUI.IsSecret(from) then from = to end
    local snap = type(dur) == "number" and dur <= 0
    -- Already on its way there: let it finish. Only while a tween really runs,
    -- so a goal left behind never strands the region short of it.
    if key.goal == to and from ~= to and not snap and tweens[key] then return end
    key.goal, key.to, key.hide = to, to, hide
    Motion.Tween(key, from, to, dur or Motion.FAST, key.step, key.done)
end

-- Stops a Pop or SlideIn still playing on a region: each ends by lighting it,
-- which would undo a fade out started meanwhile.
function Motion.StopEntrance(region)
    endListFade(region)
    if region.__duiPop then region.__duiPop:Stop() end
    local m = region.__duiMotion
    if m and m.slideIn then m.slideIn:Stop() end
end

-- Puts a region at an alpha now, shown or not, ending whatever was still
-- moving it.
function Motion.HoldAlpha(region, a)
    Motion.StopEntrance(region)
    local key = region.__duiAlphaKey
    if key then
        Motion.Tween(key, 0, 0, 0)
        key.goal = nil
    end
    region:SetAlpha(a)
end

-- Counts a number from what this text last showed up to `to`, writing each
-- step as fmt(n): whole numbers on the way, the exact value at the end. The
-- first number, nil, a secret, or motion off writes fmt(to) at once. Returns
-- true when it counts.
function Motion.CountTo(fs, to, fmt, dur)
    local key = fs.__duiCountKey
    if not key then
        key = {}
        -- Made once per text, reading the goal and format off the key.
        key.step = function(v)
            local goal = key.to
            fs:SetText(key.fmt(v == goal and goal or math.floor(v + 0.5)))
        end
        fs.__duiCountKey = key
    end
    local from = key.shown
    local plain = type(to) == "number" and not DUI.IsSecret(to)
    key.shown = plain and to or nil
    if not plain or type(from) ~= "number" or from == to or not Motion.On() then
        Motion.Tween(key, 0, 0, 0)
        fs:SetText(fmt(to))
        return false
    end
    key.to, key.fmt = to, fmt
    Motion.Tween(key, from, to, dur or Motion.NORMAL, key.step)
    return true
end

-- A light that runs once across `over` from left to right. `tex` is one of Daylight UI's
-- textures (an additive band). It fades in and out at the ends, so it needs
-- no mask. opts: width, dur (0.5), alpha (peak, 1), color {r,g,b}, inset (px
-- kept clear at both ends), key (tween key, default tex), done, inside (the
-- light is cut off at the frame's own edges instead of running past them: for
-- a frame with no mask or clipping frame to stop it, such as a straight end).
-- Does nothing with motion off.
function Motion.Sweep(tex, over, opts)
    opts = opts or {}
    if not Motion.On() then return end
    local inset, peak = opts.inset or 0, opts.alpha or 1
    tex:ClearAllPoints()
    if opts.width then tex:SetWidth(opts.width) end
    local full = opts.width or tex:GetWidth() or 0
    if opts.inside then tex:SetTexCoord(0, 1, 0, 1) end
    local c = opts.color
    if c then tex:SetVertexColor(c[1], c[2], c[3]) end
    tex:SetAlpha(0)
    tex:Show()
    Motion.Tween(opts.key or tex, 0, 1, opts.dur or 0.5, function(p)
        local w = over:GetWidth() or 0
        -- A frame sized by a secret (a bar's fill under a secret value) has a
        -- secret width that can't be measured: the light just isn't shown.
        if DUI.IsSecret(w) then
            tex:Hide()
            return
        end
        tex:ClearAllPoints()
        local x = inset + (opts.reverse and 1 - p or p) * (w - 2 * inset)
        local a = p < 0.15 and p / 0.15 or (p > 0.75 and (1 - p) / 0.25 or 1)
        if opts.inside and full > 0 then
            -- Only the part of the light over the frame is drawn, the texture
            -- cropped to match, so it keeps its shape as it leaves an edge.
            local from = x - full / 2
            local l, r = math.max(0, from), math.min(w, from + full)
            if r - l < 1 then
                tex:SetAlpha(0)
                return
            end
            tex:SetPoint("LEFT", over, "LEFT", l, 0)
            tex:SetWidth(r - l)
            tex:SetTexCoord((l - from) / full, (r - from) / full, 0, 1)
        else
            tex:SetPoint("CENTER", over, "LEFT", x, 0)
        end
        tex:SetAlpha(peak * a)
    end, function()
        tex:Hide()
        if opts.inside and full > 0 then
            tex:SetWidth(full)
            tex:SetTexCoord(0, 1, 0, 1)
        end
        if opts.done then opts.done() end
    end)
end

-- A light that runs round a frame's edge for as long as it's on, the way the
-- game spins a light round a pet spell set to autocast. The client moves it (a
-- looping Translation group, four legs), so no Lua runs while it goes round.
-- With motion off it rests at the middle of the top edge.
--   local run = Motion.EdgeRun(frame, { size = 12, lap = 2.4 })
--   run.Set(true, { r, g, b })   -- on, in this color (read the accent when calling)
--   run.Set(false)
Motion.EDGE_LAP = Motion.SLOW * 6   -- seconds for one round
function Motion.EdgeRun(frame, opts)
    opts = opts or {}
    local run = {}
    local light = frame:CreateTexture(nil, "OVERLAY", nil, 6)
    light:SetTexture(DUI.MEDIA .. "glow.png")
    light:SetBlendMode("ADD")
    local size = opts.size or 12
    light:SetSize(size, size)
    light:Hide()
    local g = light:CreateAnimationGroup()
    g:SetLooping("REPEAT")
    local legs = {}
    for i = 1, 4 do
        legs[i] = g:CreateAnimation("Translation")
        legs[i]:SetOrder(i)
    end
    run.light, run.group = light, g
    function run.Set(on, color)
        if not on then
            g:Stop()
            light:Hide()
            run.on = nil
            return
        end
        if color then light:SetVertexColor(color[1], color[2], color[3]) end
        light:SetAlpha(opts.alpha or 1)
        light:Show()
        local w, h = frame:GetWidth() or 0, frame:GetHeight() or 0
        light:ClearAllPoints()
        if not Motion.On() or w <= 0 or h <= 0 then
            g:Stop()
            light:SetPoint("CENTER", frame, "TOP", 0, 0)
            run.on = true
            return
        end
        if run.on and g:IsPlaying() and run.w == w and run.h == h then return end
        run.on, run.w, run.h = true, w, h
        g:Stop()
        light:SetPoint("CENTER", frame, "TOPLEFT", 0, 0)
        -- Each leg takes its share of the lap, so the light keeps one speed.
        local lap, round = opts.lap or Motion.EDGE_LAP, 2 * (w + h)
        local steps = { { w, 0, w }, { 0, -h, h }, { -w, 0, w }, { 0, h, h } }
        for i, s in ipairs(steps) do
            legs[i]:SetOffset(s[1], s[2])
            legs[i]:SetDuration(lap * s[3] / round)
        end
        g:Play()
    end
    return run
end

-- Sliders: something tucked away (p 0) coming out (p 1) and back, eased in and
-- out, turning around from wherever it is if the goal changes partway.
-- apply(sl) places it where p says, done(sl) runs on arrival. Each slider has
-- its own driver frame, shown only while moving (a child of opts.parent, so
-- it stops when that's hidden).
local Slider = {}
Slider.__index = Slider

local function smooth(t) return t * t * (3 - 2 * t) end

-- opts: p (start position, default 1 = out), dur (seconds), parent, done.
function Motion.Slider(apply, opts)
    opts = opts or {}
    local p = opts.p or 1
    local sl = setmetatable({ p = p, goal = p, dur = opts.dur or Motion.NORMAL,
        apply = apply, done = opts.done }, Slider)
    sl.driver = CreateFrame("Frame", nil, opts.parent or UIParent)
    sl.driver:Hide()
    sl.driver:SetScript("OnUpdate", function(_, dt) sl:Tick(dt or 0) end)
    return sl
end

function Slider:Moving() return self.t ~= nil end

-- Jumps straight to p and stays (not an arrival, so no done).
function Slider:Jump(p)
    self.p, self.goal, self.t = p, p, nil
    self.driver:Hide()
    if self.apply then self.apply(self) end
end

-- Heads toward goal from wherever it is. If already there or heading there,
-- it carries on. Motion off goes straight there.
function Slider:To(goal)
    if goal == self.goal and (self.t or self.p == goal) then return end
    if not Motion.On() or self.dur <= 0 then
        self:Jump(goal)
        if self.done then self.done(self) end
        return
    end
    self.from, self.goal, self.t = self.p, goal, 0
    self.driver:Show()
    if self.apply then self.apply(self) end
end

function Slider:Tick(dt)
    if not self.t then self.driver:Hide(); return end
    self.t = math.min(1, self.t + dt / self.dur)
    self.p = self.from + (self.goal - self.from) * smooth(self.t)
    if self.t >= 1 then
        self.p, self.t = self.goal, nil
        self.driver:Hide()
    end
    if self.apply then self.apply(self) end
    if not self.t and self.done then self.done(self) end
end

-- Coming in from the side: fades in while gliding from dx, dy px away back to
-- rest (visual only, the frame never moves). Same per-frame cost as Appear's
-- lift, so keep it short. delay holds it invisible that long first (rows
-- arriving one after another).
function Motion.SlideIn(frame, dx, dy, dur, delay)
    if not Motion.On() then return end
    dur = dur or Motion.NORMAL
    local g = group(frame, "slideIn")
    if not g.__built then
        local hide = g:CreateAnimation("Alpha") -- invisible while it jumps away
        hide:SetFromAlpha(0)
        hide:SetToAlpha(0)
        hide:SetDuration(0)
        hide:SetOrder(1)
        g.jump = g:CreateAnimation("Translation")
        g.jump:SetDuration(0)
        g.jump:SetOrder(1)
        g.move = g:CreateAnimation("Translation")
        g.move:SetOrder(2)
        g.move:SetSmoothing("OUT")
        g.fade = g:CreateAnimation("Alpha")
        g.fade:SetFromAlpha(0)
        g.fade:SetToAlpha(1)
        g.fade:SetOrder(2)
        g.hide = hide
        g.__built = true
    end
    g.dx, g.dy, g.delay = dx, dy, delay or 0
    -- Only invisible while waiting. A 0 s alpha step at 0 can leave the frame
    -- invisible for good when the group plays again (seen in game on the
    -- donators page's first-place card, which has no delay, on the page's second
    -- open). Without a wait the fade below starts it from 0.
    local wait = g.delay > 0 and 0 or 1
    g.hide:SetFromAlpha(wait)
    g.hide:SetToAlpha(wait)
    g.hide:SetDuration(g.delay)
    g.jump:SetOffset(dx, dy)
    g.move:SetOffset(-dx, -dy)
    g.move:SetDuration(dur)
    g.fade:SetDuration(dur)
    g:Play()
end

-- Motion.SlideIn for a long list or a big panel: the same glide, with the fade
-- stepped (Motion.FadeList). A frame uses one of the two, never both.
function Motion.SlideListIn(frame, dx, dy, dur)
    -- Switched off halfway through the last one: it must not stay faint.
    if not Motion.On() then endListFade(frame); return end
    dur = dur or Motion.NORMAL
    local g = group(frame, "slideIn")
    if not g.__built then
        g.jump = g:CreateAnimation("Translation")
        g.jump:SetDuration(0)
        g.jump:SetOrder(1)
        g.move = g:CreateAnimation("Translation")
        g.move:SetOrder(2)
        g.move:SetSmoothing("OUT")
        g.__built = true
    end
    g.dx, g.dy = dx, dy
    g.jump:SetOffset(dx, dy)
    g.move:SetOffset(-dx, -dy)
    g.move:SetDuration(dur)
    g:Play()
    Motion.FadeList(frame, dur)
end

-- Something already shown moving to a new spot: drawn dx, dy px away (where
-- it was), gliding back to rest, alpha untouched. Visual only.
function Motion.Glide(frame, dx, dy, dur)
    if not Motion.On() then return end
    local g = group(frame, "glide")
    if not g.__built then
        g.jump = g:CreateAnimation("Translation")
        g.jump:SetDuration(0)
        g.jump:SetOrder(1)
        g.move = g:CreateAnimation("Translation")
        g.move:SetOrder(2)
        g.move:SetSmoothing("OUT")
        g.__built = true
    end
    g.dx, g.dy = dx, dy
    g.jump:SetOffset(dx, dy)
    g.move:SetOffset(-dx, -dy)
    g.move:SetDuration(dur or Motion.NORMAL)
    g:Play()
end

-- Back at rest at once. Stops a SlideIn or Glide still playing.
function Motion.Settle(frame)
    endListFade(frame)
    local m = frame.__duiMotion
    if not m then return end
    if m.slideIn then m.slideIn:Stop() end
    if m.glide then m.glide:Stop() end
end

-- A picked wash moving to its new row. tex normally covers owner
-- (SetAllPoints); it starts dTop, dBottom, dLeft, dRight off owner's edges (UI
-- units, + is up or right: where the old pick was) and each edge eases home.
-- The edges on the side it travels toward lead (FAST), the others follow
-- (NORMAL), so the wash stretches toward the new row and settles there. It ends
-- exactly on SetAllPoints(owner). Motion off lands at once.
local function stretchHome(tex, s)
    if s.lead then Motion.Tween(s.lead, 0, 0, 0) end
    if s.trail then Motion.Tween(s.trail, 0, 0, 0) end
    s.running = nil
    tex:ClearAllPoints()
    tex:SetAllPoints(s.owner or tex:GetParent())
end

function Motion.Stretch(tex, owner, dTop, dBottom, dLeft, dRight)
    local s = tex.__duiStretch
    if not s then s = { lead = {}, trail = {} }; tex.__duiStretch = s end
    s.owner = owner
    dTop, dBottom, dLeft, dRight = dTop or 0, dBottom or 0, dLeft or 0, dRight or 0
    if not Motion.On() or (dTop == 0 and dBottom == 0 and dLeft == 0 and dRight == 0) then
        stretchHome(tex, s)
        return
    end
    s.t, s.b, s.l, s.r = dTop, dBottom, dLeft, dRight
    s.running = true
    local function place()
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", owner, "TOPLEFT", s.l, s.t)
        tex:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", s.r, s.b)
    end
    -- The old spot above means it travels down, so the bottom edge leads; old
    -- spot on the left means it travels right, so the right edge leads.
    local down = dTop > 0 or (dTop == 0 and dBottom > 0)
    local right = dLeft < 0 or (dLeft == 0 and dRight < 0)
    local left = 2
    local function arrived()
        left = left - 1
        if left == 0 then stretchHome(tex, s) end
    end
    Motion.Tween(s.lead, 1, 0, Motion.FAST, function(k)
        if down then s.b = dBottom * k else s.t = dTop * k end
        if right then s.r = dRight * k else s.l = dLeft * k end
        place()
    end, arrived)
    Motion.Tween(s.trail, 1, 0, Motion.NORMAL, function(k)
        if down then s.t = dTop * k else s.b = dBottom * k end
        if right then s.l = dLeft * k else s.r = dRight * k end
        place()
    end, arrived)
end

-- Where a stretching texture's edges are now, off its owner's (top, bottom,
-- left, right), or nil when it is at rest.
function Motion.Stretching(tex)
    local s = tex.__duiStretch
    if s and s.running then return s.t, s.b, s.l, s.r end
end

-- A stretch still playing jumps to its end.
function Motion.StretchLand(tex)
    local s = tex.__duiStretch
    if s and s.running then stretchHome(tex, s) end
end

-- Words that change lift through: the old ones rise SWAP_LIFT px as they fade
-- (FAST), the new ones come up from SWAP_LIFT px below and settle (NORMAL,
-- SWAP_DELAY later). The new words are written at once, so anything laid out
-- from the text (a button fitting its label) sees them straight away; only the
-- drawing moves. The client moves both (animation groups), since the text's
-- owner may re-anchor it at any time.
Motion.SWAP_LIFT, Motion.SWAP_DELAY = 3, 0.04

-- A plain string worth animating: not secret, no escape codes (a color, a texture).
local function plainWords(s)
    return type(s) == "string" and not DUI.IsSecret(s) and s ~= "" and not string.find(s, "|", 1, true)
end

-- Reads every value off a region; nil when any is secret.
local function readPlain(...)
    for i = 1, select("#", ...) do
        if DUI.IsSecret((select(i, ...))) then return nil end
    end
    return true
end

local function stopSwap(fs)
    local m = fs.__duiMotion
    if m and m.swapIn then m.swapIn:Stop() end
    local ghost = fs.__duiGhost
    if ghost then
        if ghost.__duiSwapOut then ghost.__duiSwapOut:Stop() end
        ghost:Hide()
    end
end

-- The ghost: one copy of the text, made once, dressed like the text at each swap.
-- Returns nil when anything about the text reads secret.
local function dressGhost(fs, words)
    local parent = fs:GetParent()
    if not parent then return end
    local file, size, flags = fs:GetFont()
    local r, g, b, a = fs:GetTextColor()
    local layer, sub = fs:GetDrawLayer()
    local n = fs:GetNumPoints() or 0
    if not file or not readPlain(r, g, b, a, n) then return end
    local points = {}
    for i = 1, n do
        local p = { fs:GetPoint(i) }
        if not readPlain(p[4], p[5]) then return end
        points[i] = p
    end
    local w = n <= 1 and fs:GetWidth() or nil
    if w ~= nil and not readPlain(w) then return end
    local ghost = fs.__duiGhost
    if not ghost then
        ghost = parent:CreateFontString(nil, layer or "ARTWORK")
        fs.__duiGhost = ghost
        DUI.Style.OwnDots(ghost)
        local out = ghost:CreateAnimationGroup()
        local rise = out:CreateAnimation("Translation")
        rise:SetOffset(0, Motion.SWAP_LIFT)
        rise:SetDuration(Motion.FAST)
        rise:SetSmoothing("OUT")
        local fade = out:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0)
        fade:SetDuration(Motion.FAST)
        fade:SetSmoothing("OUT")
        out:SetScript("OnFinished", function() ghost:Hide() end)
        ghost.__duiSwapOut, ghost.__duiSwapFade = out, fade
    end
    ghost:SetDrawLayer(layer or "ARTWORK", sub)
    ghost:SetFont(file, size, flags)
    DUI.Style.FollowDots(ghost, file)
    ghost:SetTextColor(r, g, b, a)
    local sr, sg, sb, sa = fs:GetShadowColor()
    if type(sr) == "number" and readPlain(sr, sg, sb, sa) then ghost:SetShadowColor(sr, sg, sb, sa) end
    local sx, sy = fs:GetShadowOffset()
    if type(sx) == "number" and readPlain(sx, sy) then ghost:SetShadowOffset(sx, sy) end
    ghost:SetJustifyH(fs:GetJustifyH() or "CENTER")
    if fs.GetJustifyV then ghost:SetJustifyV(fs:GetJustifyV() or "MIDDLE") end
    ghost:SetWordWrap(fs:CanWordWrap() == true)
    ghost:SetSpacing(fs:GetSpacing() or 0)
    ghost:ClearAllPoints()
    for i = 1, n do
        local p = points[i]
        ghost:SetPoint(p[1], p[2], p[3], p[4], p[5])
    end
    if w then ghost:SetWidth(w) end
    ghost:SetText(words)
    return ghost
end

function Motion.Swap(fs, text)
    if type(text) == "nil" then text = "" end
    local old = fs:GetText()
    -- The same words again (a repaint on hover) leave a lift that is playing alone.
    if type(old) == "string" and type(text) == "string" and not DUI.IsSecret(old) and not DUI.IsSecret(text)
        and old == text then return end
    stopSwap(fs)
    fs:SetText(text)
    if not Motion.On() or fs:IsVisible() ~= true then return end
    -- Check the old words first: comparing with a secret would error.
    if not plainWords(old) or not plainWords(text) or old == text then return end
    -- Both settle at the text's own alpha (a dimmed label stays dimmed).
    local own = fs:GetAlpha()
    if type(own) ~= "number" or DUI.IsSecret(own) then return end
    local ghost = dressGhost(fs, old)
    if not ghost then return end
    ghost:SetAlpha(own)
    ghost.__duiSwapFade:SetFromAlpha(own)
    ghost:Show()
    ghost.__duiSwapOut:Play()
    local g = group(fs, "swapIn")
    if not g.__built then
        -- Drawn low and clear while it waits, then up and in.
        local jump = g:CreateAnimation("Translation")
        jump:SetOffset(0, -Motion.SWAP_LIFT)
        jump:SetDuration(0)
        jump:SetOrder(1)
        local hold = g:CreateAnimation("Alpha")
        hold:SetFromAlpha(0)
        hold:SetToAlpha(0)
        hold:SetDuration(Motion.SWAP_DELAY)
        hold:SetOrder(1)
        local up = g:CreateAnimation("Translation")
        up:SetOffset(0, Motion.SWAP_LIFT)
        up:SetDuration(Motion.NORMAL)
        up:SetSmoothing("OUT")
        up:SetOrder(2)
        local fade = g:CreateAnimation("Alpha")
        fade:SetFromAlpha(0)
        fade:SetDuration(Motion.NORMAL)
        fade:SetSmoothing("OUT")
        fade:SetOrder(2)
        g.fade = fade
        g.__built = true
    end
    g.fade:SetToAlpha(own)
    g:Play()
end

-- A text easing to a new color (a Style.INK color or any { r, g, b }) over dur,
-- FAST by default, from the color it shows now; called again on the way, it
-- turns round from there. It ends painted through the palette like
-- W.TextColor, so a palette change later still repaints it. Hidden, motion
-- off or a color that can't be read: at once.
function Motion.InkTo(fs, c, dur)
    if fs.__duiInk == c then return end
    fs.__duiInk = c
    local key = fs.__duiInkKey
    if not key then key = {}; fs.__duiInkKey = key end
    local function land() DUI.Palette.Paint(fs, "SetTextColor", c) end
    local r, g, b = fs:GetTextColor()
    if not Motion.On() or fs:IsVisible() ~= true or not readPlain(r, g, b) then
        Motion.Tween(key, 0, 0, 0)
        return land()
    end
    local r1, g1, b1 = c[1], c[2], c[3]
    Motion.Tween(key, 0, 1, dur or Motion.FAST, function(p)
        fs:SetTextColor(r + (r1 - r) * p, g + (g1 - g) * p, b + (b1 - b) * p, c[4] or 1)
    end, land)
end

-- Small counts roll, like an odometer: only the characters that changed move,
-- lined up from the right ("9/10" to "10/10" keeps "/10" still). A count going
-- up brings its new digit up from below, going down from above, one text height
-- over NORMAL, inside a clipped holder. The new digit arrives as warm light
-- (ROLL_LIGHT) and cools to the text's own color over SLOW, and the whole number
-- gives a small bump. The real text is written at once (layout sees it) and only
-- hidden while the roll draws it. Gold and item levels keep CountTo.
Motion.ROLL_LIGHT = { 1, 0.91, 0.745 }

-- A count's characters and the color code each wears (nil: the text's own), or
-- nil when it holds any other escape (a texture, a link) and can't be rolled.
local function chars(s)
    local out, colors = {}, {}
    local color, i, n = nil, 1, #s
    while i <= n do
        if string.sub(s, i, i) == "|" then
            local hex = string.match(s, "^|c(%x%x%x%x%x%x%x%x)", i)
            if hex then
                color, i = hex, i + 10
            elseif string.sub(s, i + 1, i + 1) == "r" then
                color, i = nil, i + 2
            else
                return nil
            end
        else
            local ch = string.match(s, "^[%z\1-\127\194-\244][\128-\191]*", i) or string.sub(s, i, i)
            out[#out + 1] = ch
            colors[#out] = color
            i = i + #ch
        end
    end
    return out, colors
end

local function hexColor(hex)
    return tonumber(string.sub(hex, 3, 4), 16) / 255, tonumber(string.sub(hex, 5, 6), 16) / 255,
        tonumber(string.sub(hex, 7, 8), 16) / 255
end

-- Old and new characters paired up: { old = i?, new = j?, same }. Lined up from
-- the right ("9/10" to "10/10" keeps "/10" still), or from the left when that
-- keeps more still ("Requests" to "Requests 2"). Each roll pairs the two
-- strings it has, so a count that got shorter lines up with the next one
-- (10/10, 3/10, 4/10). Returns nil for a string that can't be rolled.
function Motion.RollPairs(old, new)
    local a, ac = chars(old)
    local b, bc = chars(new)
    if not (a and b) then return nil end
    -- The same character in another color only takes the new color: it doesn't roll.
    local function same(i, j)
        return a[i] ~= nil and a[i] == b[j]
    end
    local right, left, kr, kl = {}, {}, 0, 0
    for k = 0, math.max(#a, #b) - 1 do
        local i, j = #a - k, #b - k
        local eq = same(i, j)
        if eq then kr = kr + 1 end
        right[#right + 1] = { old = i >= 1 and i or nil, new = j >= 1 and j or nil, same = eq }
        local li, lj = k + 1, k + 1
        local leq = same(li, lj)
        if leq then kl = kl + 1 end
        left[#left + 1] = { old = li <= #a and li or nil, new = lj <= #b and lj or nil, same = leq }
    end
    return kl > kr and left or right, a, b, ac, bc
end

local function landRoll(fs)
    local r = fs.__duiRoll
    if not (r and r.running) then return end
    r.running = nil
    Motion.Tween(r.key, 0, 0, 0)
    r.holder:Hide()
    fs:SetAlpha(r.own)
end
Motion.RollLand = landRoll

local function rollPiece(r, n)
    local p = r.pieces[n]
    if not p then
        p = r.holder:CreateFontString(nil, "ARTWORK")
        p:SetWordWrap(false)
        p:SetJustifyH("LEFT")
        r.pieces[n] = p
        DUI.Style.OwnDots(p)
    end
    p:SetFont(r.file, r.size, r.flags)
    DUI.Style.FollowDots(p, r.file)
    if r.shadow then
        p:SetShadowColor(r.shadow[1], r.shadow[2], r.shadow[3], r.shadow[4])
        p:SetShadowOffset(r.shadow[5], r.shadow[6])
    end
    p:Show()
    return p
end

-- How wide a run of characters is, in the text's font.
local function widthOf(r, list, upTo)
    if upTo < 1 then return 0 end
    r.ruler:SetText(table.concat(list, "", 1, upTo))
    local w = r.ruler:GetStringWidth()
    return type(w) == "number" and not DUI.IsSecret(w) and w or 0
end

-- who: who the count belongs to, for a text reused for something else (a pooled
-- tracker line): a count of something new is written at once. up: the count grew
-- (worked out from the first number when nil). Returns true when it rolls.
function Motion.Roll(fs, text, up, who)
    if type(text) == "nil" then text = "" end
    local same = who == nil or fs.__duiRollWho == who
    local r = fs.__duiRoll
    -- The same count written again (a refill) lets a roll that is playing carry on.
    if same and r and r.running and not DUI.IsSecret(text) and text == r.to then return true end
    landRoll(fs)
    local old = fs:GetText()
    fs.__duiRollWho = who
    fs:SetText(text)
    if not same or not Motion.On() or fs:IsVisible() ~= true then return false end
    -- Plain strings only; color codes are kept, any other escape is written as it is.
    if type(old) ~= "string" or DUI.IsSecret(old) or old == "" or type(text) ~= "string"
        or DUI.IsSecret(text) or text == "" or old == text then return false end
    local list, a, b, ac, bc = Motion.RollPairs(old, text)
    if not list then return false end
    local moving = false
    for _, pr in ipairs(list) do if not pr.same then moving = true; break end end
    if not moving then return false end   -- only a color changed
    local own, parent = fs:GetAlpha(), fs:GetParent()
    local file, size, flags = fs:GetFont()
    local newW, rectW, h = fs:GetStringWidth(), fs:GetWidth(), fs:GetStringHeight()
    if not (parent and file) or not readPlain(own, newW, rectW, h) or type(newW) ~= "number" then return false end
    if type(h) ~= "number" or h <= 0 then h = size or 12 end
    if not r then
        r = { key = {}, pieces = {} }
        r.holder = CreateFrame("Frame", nil, parent)
        r.holder:SetClipsChildren(true)
        r.holder:EnableMouse(false)
        r.ruler = r.holder:CreateFontString(nil, "ARTWORK")
        r.ruler:SetAlpha(0)
        DUI.Style.OwnDots(r.ruler)
        fs.__duiRoll = r
    end
    r.file, r.size, r.flags = file, size, flags
    r.ruler:SetFont(file, size, flags)
    DUI.Style.FollowDots(r.ruler, file)
    local sr, sg, sb, sa = fs:GetShadowColor()
    local sx, sy = fs:GetShadowOffset()
    r.shadow = type(sr) == "number" and type(sx) == "number" and readPlain(sr, sg, sb, sa, sx, sy)
        and { sr, sg, sb, sa, sx, sy } or nil
    local oldW = widthOf(r, a, #a)
    if up == nil then
        local o, n = tonumber(string.match(old, "%d+")), tonumber(string.match(text, "%d+"))
        up = not (o and n and n < o)
    end
    -- Where a string w wide starts from the text's left edge: a text of a set
    -- width places it by its justify, one sized to its words keeps the side it
    -- is anchored by still.
    local fixed = type(rectW) == "number" and rectW > newW + 0.5
    local justify = fs:GetJustifyH() or "CENTER"
    local point = fs:GetPoint(1)
    point = type(point) == "string" and point or "CENTER"
    local span = fixed and rectW or newW
    local function lead(w)
        local side = fixed and justify or (point:find("LEFT") and "LEFT") or (point:find("RIGHT") and "RIGHT") or "CENTER"
        if side == "LEFT" then return 0 elseif side == "RIGHT" then return span - w end
        return (span - w) / 2
    end
    local oldAt, newAt = lead(oldW), lead(newW)
    local padL = math.ceil(math.max(0, -oldAt)) + 1
    local padR = math.ceil(math.max(0, oldAt + oldW - span)) + 1
    local holder = r.holder
    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT", fs, "TOPLEFT", -padL, 0)
    holder:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT", padR, 0)
    -- Each piece: its characters, x from where it was to where it goes, y the
    -- same, and whether it fades out (an old digit) or cools from light (a new one).
    -- A run of characters that stay ("Making ", "/10") is one piece, so it keeps
    -- the font's spacing between its letters: drawn one by one, a pair the font
    -- tucks together ("Ma") stood apart until the roll landed.
    local dir = up and 1 or -1
    local jobs, n = {}, 0
    local runs = {}   -- the still runs, by the new index of their last character
    table.sort(list, function(p, q) return (p.new or math.huge) < (q.new or math.huge) end)
    for _, pr in ipairs(list) do
        local nx = pr.new and padL + newAt + widthOf(r, b, pr.new - 1)
        local ox = pr.old and padL + oldAt + widthOf(r, a, pr.old - 1)
        local run = pr.same and runs[pr.new - 1]
        if run and run.lastOld == pr.old - 1 and run.hex == bc[pr.new] then
            run.text = run.text .. b[pr.new]
            run.lastOld = pr.old
            run.p:SetText(run.text)
            runs[pr.new - 1], runs[pr.new] = nil, run
        elseif pr.same then
            n = n + 1
            jobs[n] = { p = rollPiece(r, n), x0 = ox, x1 = nx, y0 = 0, y1 = 0, hex = bc[pr.new],
                text = b[pr.new], lastOld = pr.old }
            jobs[n].p:SetText(b[pr.new])
            runs[pr.new] = jobs[n]
        else
            if pr.old then
                n = n + 1
                jobs[n] = { p = rollPiece(r, n), x0 = ox, x1 = ox, y0 = 0, y1 = dir * h, out = true, hex = ac[pr.old] }
                jobs[n].p:SetText(a[pr.old])
            end
            if pr.new then
                n = n + 1
                jobs[n] = { p = rollPiece(r, n), x0 = nx, x1 = nx, y0 = -dir * h, y1 = 0, lit = true, hex = bc[pr.new] }
                jobs[n].p:SetText(b[pr.new])
            end
        end
    end
    for i = n + 1, #r.pieces do r.pieces[i]:Hide() end
    r.own, r.running, r.jobs, r.to = own, true, jobs, text
    fs:SetAlpha(0)
    holder:SetAlpha(1)
    holder:Show()
    local light = Motion.ROLL_LIGHT
    Motion.Tween(r.key, 0, 1, Motion.SLOW, function(e)
        if not r.running then return end
        -- Someone else wrote the text, or it went out of view: give it back now.
        local now = fs:GetText()
        if fs:IsVisible() ~= true or DUI.IsSecret(now) or now ~= text then landRoll(fs); return end
        local tr, tg, tb = fs:GetTextColor()
        if not readPlain(tr, tg, tb) then landRoll(fs); return end
        -- Someone set the text's alpha meanwhile (a hover dim): that is its own
        -- alpha now, worn by the pieces and given back at the end.
        local a = fs:GetAlpha()
        if type(a) == "number" and not DUI.IsSecret(a) and a > 0 then
            r.own, own = a, a
            fs:SetAlpha(0)
        end
        local t = 1 - (1 - e) ^ (1 / 3)   -- plain progress over SLOW
        local m = math.min(1, t * Motion.SLOW / Motion.NORMAL)
        local mv = 1 - (1 - m) ^ 3
        local c = math.sin(t * math.pi / 2)
        for _, j in ipairs(r.jobs) do
            local p = j.p
            p:ClearAllPoints()
            p:SetPoint("LEFT", holder, "LEFT", j.x0 + (j.x1 - j.x0) * mv, j.y0 + (j.y1 - j.y0) * mv)
            -- A character in a color code keeps that color, the rest the text's own.
            local er, eg, eb = tr, tg, tb
            if j.hex then er, eg, eb = hexColor(j.hex) end
            if j.lit then
                p:SetTextColor(light[1] + (er - light[1]) * c, light[2] + (eg - light[2]) * c, light[3] + (eb - light[3]) * c)
            else
                p:SetTextColor(er, eg, eb)
            end
            p:SetAlpha(own * (j.out and (1 - mv) or 1))
        end
    end, function() landRoll(fs) end)
    Motion.Bump(holder)
    return true
end

-- Kicks: an interrupted enemy cast (nameplates, unit frame cast bars) plays
-- one of these, picked by the player (`Motion.KICKS`):
--   blade     a bright line slices along the bar, then it splits into top and
--             bottom halves that fly apart
--   shatter   it breaks into shards that burst out and fall
--   snap      it cracks in the middle and both ends droop away
--   burn      a hot edge eats the fill back to its start, embers rising
--   rewind    the fill whips back to empty with a streak
--   shock     a burst of light from the hit, the bar jolts and fades
--   fizzle    the fill goes dark as sparks leak off it
-- The pieces are flat copies of the bar laid out in its shape
-- (`Motion.LayPiece`, the angled end leaned with SetVertexOffset, no masks).
-- Only sizes and offsets change, never scale. Built with the bar at login,
-- never during a fight.
Motion.KICKS = { "blade", "shatter", "snap", "burn", "rewind", "shock", "fizzle" }
Motion.KICK_NAMES = { blade = "Blade", shatter = "Shatter", snap = "Snap", burn = "Burn out",
    rewind = "Rewind", shock = "Shockwave", fizzle = "Fizzle" }
Motion.BLADE_CUT = 0.12 -- seconds the line takes to cross
Motion.BLADE_SPLIT = 7 -- px each half flies
Motion.BLADE_FOR = 0.85 -- total seconds (for every kick)
Motion.BLADE_EDGE = { 1, 0.96, 0.88 } -- someone else's interrupt light (yours uses the accent)
Motion.BLADE_BURST = { 1, 0.5, 0.4 } -- the glow as it breaks
Motion.KICK_SHARDS = 6      -- shatter's pieces
Motion.KICK_SPARKS = 14 -- embers and sparks
Motion.KICK_DARK = { 0.12, 0.11, 0.1 } -- fizzle's burnt-out fill
DUI.Palette.Role("motion.kickDark", Motion.KICK_DARK)   -- a theme can replace it (Palette.lua)
local WHITE8 = "Interface\\Buttons\\WHITE8x8"

-- k.pieces[i] is a frame with .edge (the border) and .fill. k.halves is the
-- first two (used by blade).
function Motion.NewBlade(parent)
    local k = CreateFrame("Frame", nil, parent)
    k:EnableMouse(false)
    k.pieces = {}
    for i = 1, Motion.KICK_SHARDS do
        local h = CreateFrame("Frame", nil, k)
        h.edge = h:CreateTexture(nil, "BORDER", nil, 0)
        h.edge:SetTexture(WHITE8)
        h.fill = h:CreateTexture(nil, "BORDER", nil, 1)
        h.fill:SetTexture(WHITE8)
        h:Hide()
        k.pieces[i] = h
    end
    k.halves = { k.pieces[1], k.pieces[2] }
    local function add(file, sub)
        local t = k:CreateTexture(nil, "OVERLAY", nil, sub)
        t:SetTexture(file)
        t:SetBlendMode("ADD")
        t:SetAlpha(0)
        return t
    end
    k.line = add(WHITE8, 6)
    k.tip = add(DUI.MEDIA .. "glow.png", 7)
    k.burst = add(DUI.MEDIA .. "glow.png", 5)
    k.flash = add(WHITE8, 4)
    k.sparks = {}
    for i = 1, Motion.KICK_SPARKS do k.sparks[i] = add(DUI.MEDIA .. "glow.png", 7) end
    k:Hide()
    return k
end

local function offsets(tex, lean, dl, dr)
    if not tex.SetVertexOffset then return end
    tex:SetVertexOffset(1, 0, dl)
    tex:SetVertexOffset(2, 0, dl)
    tex:SetVertexOffset(3, 0, dr)
    tex:SetVertexOffset(4, lean, dr)
end

-- Lays piece h over the bar's region x0..x1, y0..y1 (px from its top left) in
-- the bar's shape. shape: { right = fn(y, inset) giving the bar's right end x
-- at y down, T = border px, edge = rgb, fill = rgb }. whole gives a border all
-- around (a shard), otherwise only on the bar's own sides. noEdge / noFill
-- drop one of them.
function Motion.LayPiece(h, over, shape, x0, x1, y0, y1, whole, noEdge, noFill)
    local T = shape.T or 0
    local H = over:GetHeight()
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", over, "TOPLEFT", x0, -y0)
    h:SetSize(math.max(x1 - x0, 0.01), math.max(y1 - y0, 0.01))
    h.x0, h.y0 = x0, y0
    local function er(y) return math.min(x1, shape.right(y, 0)) - x0 end
    local e, b = h.edge, shape.edge
    e:ClearAllPoints()
    e:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
    e:SetPoint("BOTTOMRIGHT", h, "TOPLEFT", er(y0), -(y1 - y0))
    e.lean = er(y1) - er(y0)
    offsets(e, e.lean, 0, 0)
    e:SetVertexColor(b[1], b[2], b[3], 1)
    e:SetShown(T > 0 and not noEdge)
    local l = (whole or x0 <= 0) and T or 0
    local t = (whole or y0 <= 0) and T or 0
    local bt = (whole or y1 >= H) and T or 0
    local function fr(y) return math.min(x1 - (whole and T or 0), shape.right(y, T)) - x0 end
    local f, c = h.fill, shape.fill
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", h, "TOPLEFT", l, -t)
    f:SetPoint("BOTTOMRIGHT", h, "TOPLEFT", math.max(fr(y0 + t), l + 0.01), -(y1 - y0 - bt))
    f.lean = fr(y1 - bt) - fr(y0 + t)
    offsets(f, f.lean, 0, 0)
    f:SetVertexColor(c[1], c[2], c[3], 1)
    f:SetShown(not noFill)
    h:SetAlpha(1)
end

-- Tilts a laid piece: left side moved dl px up, right side dr.
local function tilt(h, dl, dr)
    offsets(h.edge, h.edge.lean or 0, dl, dr)
    offsets(h.fill, h.fill.lean or 0, dl, dr)
end

local function out3(v) return 1 - (1 - v) ^ 3 end
local function clamp(v) return v < 0 and 0 or v > 1 and 1 or v end

-- Each kick has start(k, over, W, H, shape), called once, then step(k, over,
-- s, W, H) with s the seconds elapsed. `pieces` is how many of k.pieces it shows.
local KICK = {}

KICK.blade = {
    pieces = 2,
    start = function(k, over, W, H, shape)
        local half = H / 2
        for i = 1, 2 do Motion.LayPiece(k.pieces[i], over, shape, 0, W, (i - 1) * half, i * half) end
        k.line:ClearAllPoints()
        k.line:SetPoint("LEFT", over, "LEFT", -6, 0)
        k.line:SetHeight(DUI.Pixel.Px(over, 2))
        k.tip:SetSize(26, 8)
        return true -- the bar holds while the line runs across
    end,
    step = function(k, over, s, W, H)
        local CUT, FOR, SPLIT = Motion.BLADE_CUT, Motion.BLADE_FOR, Motion.BLADE_SPLIT
        -- The cut: the line runs along the bar's middle with a glow at its tip.
        local reach = out3(clamp(s / CUT)) * (W + 12)
        local la = s < CUT and 1 or clamp(1 - (s - CUT) / 0.2)
        k.line:SetWidth(math.max(reach, 0.01))
        k.line:SetAlpha(la)
        k.tip:ClearAllPoints()
        k.tip:SetPoint("CENTER", over, "LEFT", -6 + reach, 0)
        k.tip:SetAlpha(la)
        if s < CUT then return end
        -- The split: the bar gives way to its halves, flying apart and fading.
        if not k.broken then
            k.broken = true
            over:SetAlpha(0)
            for i = 1, 2 do k.pieces[i]:Show() end
        end
        local v = out3(clamp((s - CUT) / 0.4))
        local fade = clamp(1 - (s - 0.4) / (FOR - 0.4))
        for i = 1, 2 do
            local h = k.pieces[i]
            h:SetPoint("TOPLEFT", over, "TOPLEFT", 0, -h.y0 + (i == 1 and 1 or -1) * SPLIT * v)
            h:SetAlpha(fade)
        end
        k.burst:SetSize(W * 1.3 * (0.6 + v), 10 + 18 * v)
        k.burst:SetAlpha(0.5 * (1 - v))
    end,
}

KICK.shatter = {
    pieces = Motion.KICK_SHARDS,
    start = function(k, over, W, H, shape)
        local n = Motion.KICK_SHARDS
        for i = 1, n do Motion.LayPiece(k.pieces[i], over, shape, W * (i - 1) / n, W * i / n, 0, H, true) end
    end,
    step = function(k, over, s, W, H)
        local n = Motion.KICK_SHARDS
        local v = clamp(s / Motion.BLADE_FOR)
        local fly = out3(clamp(s / 0.5))
        local fade = clamp(1 - (s - 0.25) / (Motion.BLADE_FOR - 0.25))
        for i = 1, n do
            local h = k.pieces[i]
            local c = i - (n + 1) / 2 -- offset from the middle
            local dx = c * 7 * fly
            local dy = (10 + (i % 2) * 5) * fly - 70 * v * v -- up, then falling
            h:SetPoint("TOPLEFT", over, "TOPLEFT", h.x0 + dx, -h.y0 + dy)
            local tw = c * 2.2 * fly * (i % 2 == 0 and 1 or -1)
            tilt(h, tw, -tw)
            h:SetAlpha(fade)
        end
        k.flash:SetAlpha(0.85 * clamp(1 - s / 0.12))
        k.burst:SetSize(W * (0.5 + fly), 12 + 20 * fly)
        k.burst:SetAlpha(0.45 * (1 - fly))
    end,
}

KICK.snap = {
    pieces = 2,
    start = function(k, over, W, H, shape)
        local mid = W * 0.55
        Motion.LayPiece(k.pieces[1], over, shape, 0, mid, 0, H, true)
        Motion.LayPiece(k.pieces[2], over, shape, mid, W, 0, H, true)
        k.mid = mid
        k.burst:ClearAllPoints()
        k.burst:SetPoint("CENTER", over, "TOPLEFT", mid, -H / 2)
    end,
    step = function(k, over, s, W, H)
        local v = out3(clamp(s / 0.45))
        local fade = clamp(1 - (s - 0.4) / (Motion.BLADE_FOR - 0.4))
        local drop = H * 1.1 * v
        local a, b = k.pieces[1], k.pieces[2]
        a:SetPoint("TOPLEFT", over, "TOPLEFT", -3 * v, -2 * v * v)
        b:SetPoint("TOPLEFT", over, "TOPLEFT", k.mid + 3 * v, -2 * v * v)
        tilt(a, -drop, 0) -- the left end droops from the break
        tilt(b, 0, -drop) -- and so does the right
        a:SetAlpha(fade)
        b:SetAlpha(fade)
        k.burst:SetSize(18 + 30 * v, 14 + 20 * v)
        k.burst:SetAlpha(0.8 * (1 - v))
    end,
}

-- Burn and Rewind: the border and an empty track stay (piece 1) while the
-- fill (piece 2, no border) shrinks back to the start.
local function shrinkStart(k, over, W, H, shape)
    Motion.LayPiece(k.pieces[1], over, shape, 0, W, 0, H)
    local bg = DUI.Style.BACKGROUND
    k.pieces[1].fill:SetVertexColor(bg[1], bg[2], bg[3], 1)
    k.shape = shape
    Motion.LayPiece(k.pieces[2], over, shape, 0, W, 0, H, false, true)
end

local function shrinkTo(k, over, x, H)
    if x <= 1 then k.pieces[2]:Hide(); return end
    Motion.LayPiece(k.pieces[2], over, k.shape, 0, x, 0, H, false, true)
end

KICK.burn = {
    pieces = 2,
    start = function(k, over, W, H, shape)
        shrinkStart(k, over, W, H, shape)
        k.tip:SetSize(16, H * 1.8)
        k.burnt = {}
    end,
    step = function(k, over, s, W, H)
        local v = out3(clamp(s / 0.55))
        local x = W * (1 - v)
        shrinkTo(k, over, x, H)
        k.pieces[1]:SetAlpha(clamp(1 - (s - 0.55) / (Motion.BLADE_FOR - 0.55)))
        k.tip:ClearAllPoints()
        k.tip:SetPoint("CENTER", over, "LEFT", x, 0)
        k.tip:SetAlpha(v < 1 and 0.9 or 0)
        -- Embers: each lights up where the edge passed, then rises and fades.
        for i, e in ipairs(k.sparks) do
            local born = (i - 1) / #k.sparks * 0.5
            local t = (s - born) / 0.45
            if t < 0 or t > 1 then
                e:SetAlpha(0)
            else
                k.burnt[i] = k.burnt[i] or (W * (1 - out3(clamp(born / 0.55))) + ((i * 7) % 9 - 4))
                e:ClearAllPoints()
                e:SetPoint("CENTER", over, "BOTTOMLEFT", k.burnt[i], H * 0.5 + t * (14 + (i % 3) * 5))
                e:SetSize(5, 5)
                e:SetAlpha(1 - t)
            end
        end
    end,
}

KICK.rewind = {
    pieces = 2,
    start = function(k, over, W, H, shape)
        shrinkStart(k, over, W, H, shape)
        k.line:SetHeight(math.max(H - 4, 1))
        k.tip:SetSize(22, H * 1.6)
    end,
    step = function(k, over, s, W, H)
        local v = out3(clamp(s / 0.28))
        local x = W * (1 - v)
        shrinkTo(k, over, x, H)
        k.pieces[1]:SetAlpha(clamp(1 - (s - 0.35) / (Motion.BLADE_FOR - 0.35)))
        -- The streak where the fill was, fading behind it.
        k.line:ClearAllPoints()
        k.line:SetPoint("LEFT", over, "LEFT", x, 0)
        k.line:SetWidth(math.max(W - x, 0.01))
        k.line:SetAlpha(0.7 * clamp(1 - s / 0.45))
        k.tip:ClearAllPoints()
        k.tip:SetPoint("CENTER", over, "LEFT", x, 0)
        k.tip:SetAlpha(v < 1 and 0.8 or 0)
    end,
}

KICK.shock = {
    pieces = 1,
    start = function(k, over, W, H, shape)
        Motion.LayPiece(k.pieces[1], over, shape, 0, W, 0, H)
        k.tip:ClearAllPoints()
        k.tip:SetPoint("CENTER", over, "CENTER")
    end,
    step = function(k, over, s, W, H)
        local j = s < 0.2 and math.sin(s * 90) * 3 * (1 - s / 0.2) or 0
        k.pieces[1]:SetPoint("TOPLEFT", over, "TOPLEFT", j, 0)
        k.pieces[1]:SetAlpha(clamp(1 - (s - 0.25) / 0.45))
        local v = out3(clamp(s / 0.5))
        k.burst:SetSize(W * (0.4 + 1.4 * v), H * (1 + 4 * v))
        k.burst:SetAlpha(0.7 * (1 - v))
        k.tip:SetSize(30 + 40 * v, H * (1.5 + 2 * v))
        k.tip:SetAlpha(0.9 * clamp(1 - s / 0.3))
        k.flash:SetAlpha(0.8 * clamp(1 - s / 0.1))
    end,
}

KICK.fizzle = {
    pieces = 1,
    start = function(k, over, W, H, shape)
        Motion.LayPiece(k.pieces[1], over, shape, 0, W, 0, H)
        k.from = shape.fill
    end,
    step = function(k, over, s, W, H)
        local v = out3(clamp(s / 0.6))
        local a, d = k.from, Motion.KICK_DARK
        k.pieces[1].fill:SetVertexColor(a[1] + (d[1] - a[1]) * v, a[2] + (d[2] - a[2]) * v, a[3] + (d[3] - a[3]) * v, 1)
        k.pieces[1]:SetAlpha(clamp(1 - (s - 0.5) / (Motion.BLADE_FOR - 0.5)))
        for i, e in ipairs(k.sparks) do
            local born = (i % 7) * 0.05
            local t = (s - born) / 0.6
            if t < 0 or t > 1 then
                e:SetAlpha(0)
            else
                local x = ((i * 37) % 97) / 97 * W
                e:ClearAllPoints()
                e:SetPoint("CENTER", over, "BOTTOMLEFT", x + math.sin(t * 8 + i) * 3, H * 0.6 + t * (18 + (i % 5) * 4))
                e:SetSize(4, 4)
                e:SetAlpha(0.95 * (1 - t))
            end
        end
    end,
}

-- over: the bar it plays on (hidden while its pieces stand in, restored
-- after). style: one of Motion.KICKS (unknown = blade). r, g, b: the light's
-- color. shape: see Motion.LayPiece (nil means the bar isn't laid out, so no
-- kick). Does nothing with motion off (the bar's own hold covers it).
function Motion.Kick(k, over, style, r, g, b, shape)
    if not (k and shape) or not Motion.On() then return end
    local W, H = over:GetWidth(), over:GetHeight()
    if type(W) ~= "number" or type(H) ~= "number" or W <= 0 or H <= 0 then return end
    if not KICK[style] then style = "blade" end
    local kick = KICK[style]
    Motion.Unblade(k)
    k:SetFrameStrata(over:GetFrameStrata())
    k:SetFrameLevel(over:GetFrameLevel() + 6)
    k:SetAlpha(1)
    for _, h in ipairs(k.pieces) do h:Hide() end
    for _, t in ipairs({ k.line, k.tip, k.burst, k.flash }) do t:SetAlpha(0) end
    for _, e in ipairs(k.sparks) do
        e:SetAlpha(0)
        e:SetVertexColor(r, g, b)
    end
    k.line:SetVertexColor(r, g, b)
    k.tip:SetVertexColor(r, g, b)
    k.flash:SetVertexColor(r, g, b)
    k.flash:ClearAllPoints()
    k.flash:SetAllPoints(over)
    local c = Motion.BLADE_BURST
    k.burst:SetVertexColor(c[1], c[2], c[3])
    k.burst:ClearAllPoints()
    k.burst:SetPoint("CENTER", over, "CENTER")
    k.broken = nil
    k.over = over
    k.style = style
    k:Show()
    -- The pieces replace the bar at once, unless the kick holds it a moment (the
    -- blade's cut).
    if not kick.start(k, over, W, H, shape) then
        for i = 1, kick.pieces do k.pieces[i]:Show() end
        over:SetAlpha(0)
    end
    k.gen = (k.gen or 0) + 1
    local gen, FOR = k.gen, Motion.BLADE_FOR
    -- One tween; s is the seconds elapsed (recovered from Tween's ease-out).
    Motion.Tween(k, 0, 1, FOR, function(e)
        if k.gen ~= gen then return end
        kick.step(k, over, (1 - (1 - e) ^ (1 / 3)) * FOR, W, H)
    end, function()
        if k.gen ~= gen then return end
        k:Hide()
        over:SetAlpha(1)
    end)
end

-- A new cast, a new unit, or the plate going away: end the kick at once and
-- restore the bar.
function Motion.Unblade(k)
    if not (k and k:IsShown()) then return end
    k.gen = (k.gen or 0) + 1
    Motion.Tween(k, 0, 0, 0) -- ends its tween
    k:Hide()
    if k.over then k.over:SetAlpha(1) end
end

-- Who interrupted it: a name (maybe secret, only ever passed to SetText) and a
-- class token (maybe secret or nil) from the interrupter's GUID. A unit near
-- you (group, pet, target) is resolved by token, else via the game's player
-- info. element picks whose last-names setting applies (DUI.UnitName).
function Motion.KickerName(guid, element)
    if type(guid) == "nil" then return end
    local secret = DUI.IsSecret(guid)
    if not secret and UnitTokenFromGUID then
        local u = UnitTokenFromGUID(guid)
        if type(u) == "string" and not DUI.IsSecret(u) then
            return DUI.UnitName(u, element), select(2, UnitClass(u))
        end
    end
    if not GetPlayerInfoByGUID then return end
    local ok, _, token, _, _, _, name = pcall(GetPlayerInfoByGUID, guid)
    if not ok or type(name) == "nil" then return end
    if not DUI.IsSecret(name) and name == "" then return end
    return name, token
end

-- The "Kicked by" tag: a tan label and the kicker's name in class color next
-- to an interrupted cast bar. It fades in quickly, holds KICKED_BY_FOR, then
-- fades out. The caller positions it.
Motion.KICKED_BY_FOR = 2.2
function Motion.NewKickTag(parent, font)
    local t = CreateFrame("Frame", nil, parent)
    t:EnableMouse(false)
    t:SetSize(1, 1)
    local Style = DUI.Style
    t.label = Style.Text(t, Style.SIZE.small, "LEFT", font)
    t.label:SetPoint("LEFT", t, "LEFT", 0, 0)
    t.label:SetText(DUI.L["Kicked by"])
    t.name = Style.Text(t, Style.SIZE.small, "LEFT", font)
    t.name:SetPoint("LEFT", t.label, "RIGHT", 3, 0)
    t:Hide()
    return t
end

-- Shows the tag for guid's kicker (nothing if there's no name). size is text px.
function Motion.KickTag(t, guid, element, size)
    if not t then return end
    local name, token = Motion.KickerName(guid, element)
    if type(name) == "nil" then return end
    local Style = DUI.Style
    if size then
        Style.SetTextSize(t.label, size)
        Style.SetTextSize(t.name, size)
    end
    t:SetHeight(size or Style.SIZE.small)
    t.label:SetText(DUI.L["Kicked by"])
    Style.InkText(t.label, "LABEL")
    t.name:SetText(name)
    t.name:SetTextColor(Style.ClassTextColor(token))
    t.gen = (t.gen or 0) + 1
    local gen = t.gen
    -- Start from the alpha last painted, never GetAlpha: a parent faded by a
    -- secret (range) makes that read secret, and a tween can't use it.
    local from = t:IsShown() and t.kickAlpha or 0
    local function paint(a) t.kickAlpha = a; t:SetAlpha(a) end
    t:Show()
    Motion.Tween(t, from, 1, Motion.FAST, paint)
    C_Timer.After(Motion.KICKED_BY_FOR, function()
        if t.gen ~= gen then return end
        Motion.Tween(t, 1, 0, Motion.NORMAL, paint, function()
            if t.gen == gen then t:Hide() end
        end)
    end)
end

-- A new unit or the plate going away: the tag goes at once.
function Motion.KickTagOff(t)
    if not (t and t:IsShown()) then return end
    t.gen = (t.gen or 0) + 1
    Motion.Tween(t, 0, 0, 0)
    t:Hide()
end
