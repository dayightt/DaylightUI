local stub = require("stub")

local function setMotion(on)
    DaylightUI.DB.General().motion = on
end

T.test("motion: speeds, and the switch defaults on", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    T.eq(M.FAST, 0.12); T.eq(M.NORMAL, 0.2); T.eq(M.SLOW, 0.4)
    T.eq(M.On(), true)
    setMotion(false)
    T.eq(M.On(), false)
end)

T.test("motion: off, every helper jumps to its end state", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    setMotion(false)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetAlpha(0)
    M.Fade(f, 0, 0.5, 0.2)
    T.eq(f:GetAlpha(), 0.5, "fade end")
    f:SetAlpha(0)
    M.Appear(f, 6)
    T.eq(f:GetAlpha(), 1, "appear end")
    local tex = f:CreateTexture()
    tex:Show()
    M.Flash(tex)
    T.eq(tex:IsShown(), false, "flash hidden")
    local got, done
    M.Tween("k", 0, 10, 1, function(v) got = v end, function() done = true end)
    T.eq(got, 10); T.eq(done, true)
end)

T.test("motion: an error in a tween's step or end reaches the error handler (BugSack sees it)", function()
    local DUI = stub.Load()
    setMotion(false)
    local before = #stub.errors
    DUI.Motion.Tween("broken", 0, 1, 1, function() error("step went wrong") end, function() error("done went wrong") end)
    T.eq(#stub.errors, before + 2, "both reported")
    T.truthy(tostring(stub.errors[before + 1]):find("step went wrong", 1, true))
    stub.errors = {}
end)

T.test("motion: Fade reuses one group per region and sets its end alpha", function()
    local DUI = stub.Load()
    local f = CreateFrame("Frame", nil, UIParent)
    local made = 0
    local real = f.CreateAnimationGroup
    f.CreateAnimationGroup = function(self) made = made + 1 return real(self) end
    local g1 = DUI.Motion.Fade(f, 0, 1, 0.2)
    T.eq(f:GetAlpha(), 1, "kept at its end")
    local g2 = DUI.Motion.Fade(f, 1, 0, 0.2, 0.1)
    T.eq(f:GetAlpha(), 0)
    T.eq(made, 1, "one group, reused")
    T.eq(g1, g2)
    T.eq(g2:IsPlaying(), true, "playing again")
end)

T.test("motion: Appear leaves alpha 1 and replays cleanly", function()
    local DUI = stub.Load()
    local f = CreateFrame("Frame", nil, UIParent)
    DUI.Motion.Appear(f, 6)
    DUI.Motion.Appear(f, 6)
    T.eq(DUI.Motion.Fading(f), true)
    stub.RunOnUpdate(DUI.Win.Feel.Driver(), 1)
    T.eq(f:GetAlpha(), 1)
end)

T.test("motion: a tween runs to its target and calls done once", function()
    local DUI = stub.Load()
    local driverFrame
    local last, done = nil, 0
    DUI.Motion.Tween("gold", 0, 100, 0.2, function(v) last = v end, function() done = done + 1 end)
    T.eq(last, 0)
    -- the driver is the only frame with an OnUpdate made by the kit
    for _, fr in ipairs(stub.frames or {}) do
        if fr.__scripts and fr.__scripts.OnUpdate then driverFrame = fr end
    end
    T.eq(driverFrame ~= nil, true, "driver exists")
    stub.RunOnUpdate(driverFrame, 0.1)
    T.eq(last > 0 and last < 100, true, "midway")
    stub.RunOnUpdate(driverFrame, 0.2)
    T.eq(last, 100); T.eq(done, 1)
    T.eq(driverFrame.__scripts.OnUpdate, nil, "driver idles")
end)

T.test("motion: a new tween on a key replaces the old; zero length ends at once", function()
    local DUI = stub.Load()
    local a, b, adone = nil, nil, false
    DUI.Motion.Tween("k", 0, 10, 1, function(v) a = v end, function() adone = true end)
    DUI.Motion.Tween("k", 5, 6, 1, function(v) b = v end)
    for _, fr in ipairs(stub.frames or {}) do
        if fr.__scripts and fr.__scripts.OnUpdate then stub.RunOnUpdate(fr, 2) end
    end
    T.eq(a, 0, "old never advanced"); T.eq(adone, false)
    T.eq(b, 6)
    local z
    DUI.Motion.Tween("z", 3, 3, 1, function(v) z = v end)
    T.eq(z, 3)
end)

T.test("motion: an erroring step doesn't kill the driver", function()
    local DUI = stub.Load()
    local ok
    DUI.Motion.Tween("bad", 0, 1, 0.1, function() error("boom") end)
    DUI.Motion.Tween("good", 0, 1, 0.1, function(v) ok = v end)
    for _, fr in ipairs(stub.frames or {}) do
        if fr.__scripts and fr.__scripts.OnUpdate then stub.RunOnUpdate(fr, 1) end
    end
    T.eq(ok, 1)
end)

-- Seen in game: "invalid key to 'next'" in the driver, when a finished tween
-- started new ones (the zone title's fade in after its fade out) mid-walk.
T.test("motion: a done that starts new tweens doesn't break the driver's walk", function()
    local DUI = stub.Load()
    local ends, chained = 0, 0
    for i = 1, 3 do
        DUI.Motion.Tween("first" .. i, 0, 1, 0.1, nil, function()
            ends = ends + 1
            for j = 1, 40 do
                DUI.Motion.Tween("next" .. i .. ":" .. j, 0, 1, 0.1, nil, function() chained = chained + 1 end)
            end
        end)
    end
    local d = DUI.Motion.Driver()
    T.noerror(function() stub.RunOnUpdate(d, 1) end)
    T.eq(ends, 3)
    T.eq(chained, 0, "new ones start next frame")
    stub.RunOnUpdate(d, 1)
    T.eq(chained, 120)
end)

-- Vanish: a fade out, then Hide (settling the fade stands in for time).
local function finish(f) DaylightUI.Motion.SettleFade(f) end
local function fading(f) return DaylightUI.Motion.Fading(f) end

-- What the client's Escape does: hide every shown special frame.
local function escape()
    local hid = false
    for _, n in ipairs(UISpecialFrames) do
        local fr = _G[n]
        if fr and fr:IsShown() then fr:Hide(); hid = true end
    end
    return hid
end

local function window(DUI, rise)
    local f = CreateFrame("Frame", nil, UIParent)
    f:Hide()
    DUI.Motion.Window(f, rise)
    return f
end

T.test("motion: Vanish fades, then hides at full alpha", function()
    local DUI = stub.Load()
    local f = window(DUI, 6)
    f:Show()
    DUI.Motion.Vanish(f)
    T.eq(f:IsShown(), true, "still shown while fading")
    T.eq(DUI.Motion.Shown(f), false, "counts as closed")
    T.eq(fading(f), true)
    finish(f)
    T.eq(f:IsShown(), false, "hidden after the fade")
    T.eq(f:GetAlpha(), 1, "alpha back for the next open")
end)

T.test("motion: hiding the whole UI while a window closes doesn't bring the window back", function()
    local DUI = stub.Load()
    local f = window(DUI)
    f:Show()
    DUI.Motion.Vanish(f)
    UIParent:Hide(); UIParent:Show()
    T.eq(f:IsShown(), false, "closing as the UI went: closed when it's back")
    T.eq(f:GetAlpha(), 1, "alpha back for the next open")
    -- Closed while the UI was hidden, and the UI back before the fade ended.
    f:Show()
    UIParent:Hide()
    DUI.Motion.Vanish(f)
    UIParent:Show()
    finish(f)
    T.eq(f:IsShown(), false, "the fade still ends in a hide")
    f:Show()
    T.eq(DUI.Motion.Shown(f), true, "and it opens again")
end)

T.test("motion: reopening mid-fade cancels it at full alpha", function()
    local DUI = stub.Load()
    local f = window(DUI)
    f:Show()
    DUI.Motion.Vanish(f)
    f:Show()
    T.eq(fading(f), false, "fade stopped")
    T.eq(f:GetAlpha(), 1)
    T.eq(DUI.Motion.Shown(f), true)
    finish(f)   -- a late finish must not hide it
    T.eq(f:IsShown(), true)
    -- SetShown(true) cancels too (the bags follow the game that way).
    DUI.Motion.Vanish(f)
    f:SetShown(true)
    T.eq(DUI.Motion.Shown(f), true)
    T.eq(escape(), true, "Escape works again after the reopen")
    T.eq(fading(f), true)
end)

T.test("motion: Vanish with motion off hides at once", function()
    local DUI = stub.Load()
    setMotion(false)
    local f = window(DUI, 6)
    f:Show()
    DUI.Motion.Vanish(f)
    T.eq(f:IsShown(), false)
    f:Show()
    T.eq(escape(), true)
    T.eq(f:IsShown(), false, "Escape hides at once too")
end)

T.test("motion: Escape fades the window through its stand-in", function()
    local DUI = stub.Load()
    local f = window(DUI, 6)
    T.eq(escape(), false, "closed window: Escape not taken")
    f:Show()
    T.eq(escape(), true, "Escape taken")
    T.eq(f:IsShown(), true, "fading, not gone")
    T.eq(fading(f), true)
    T.eq(escape(), false, "a second Escape is free for the game menu")
    finish(f)
    T.eq(f:IsShown(), false)
    -- A close button's fade frees Escape as well.
    f:Show()
    DUI.Motion.Vanish(f)
    T.eq(escape(), false)
end)

T.test("motion: a plain Hide mid-fade leaves a clean window", function()
    local DUI = stub.Load()
    local f = window(DUI)
    f:Show()
    DUI.Motion.Vanish(f)
    f:Hide()
    T.eq(fading(f), false)
    T.eq(f:GetAlpha(), 1, "whole again once hidden")
    f:Show()
    T.eq(DUI.Motion.Shown(f), true)
    stub.RunOnUpdate(DUI.Win.Feel.Driver(), 1)
    T.eq(f:GetAlpha(), 1, "and fades in whole")
end)

-- Starting an alpha animation on a window makes the client walk every frame
-- under it at once: about 28 ms on a full bag in game, a stutter on every open,
-- where stepping SetAlpha costs a fraction of a millisecond. Windows fade in and
-- out by hand.
T.test("motion: a window fades in and out by hand, never with an alpha animation", function()
    local DUI = stub.Load()
    local f = window(DUI)
    f:Show()
    T.isnil(f.__duiMotion and f.__duiMotion.appearFade, "no alpha animation on open")
    T.eq(f:GetAlpha(), 0, "starts clear")
    stub.RunOnUpdate(DUI.Win.Feel.Driver(), DUI.Motion.NORMAL / 2)
    T.truthy(f:GetAlpha() > 0 and f:GetAlpha() < 1, "part way: " .. f:GetAlpha())
    stub.RunOnUpdate(DUI.Win.Feel.Driver(), DUI.Motion.NORMAL)
    T.eq(f:GetAlpha(), 1, "whole")
    DUI.Motion.Vanish(f)
    T.isnil(f.__duiMotion and f.__duiMotion.vanish, "no alpha animation on close")
    stub.RunOnUpdate(DUI.Win.Feel.Driver(), DUI.Motion.CLOSE / 2)
    T.truthy(f:GetAlpha() > 0 and f:GetAlpha() < 1, "fading out: " .. f:GetAlpha())
    T.eq(f:IsShown(), true, "still shown while fading")
    stub.RunOnUpdate(DUI.Win.Feel.Driver(), DUI.Motion.CLOSE)
    T.eq(f:IsShown(), false, "hidden after the fade")
    T.eq(f:GetAlpha(), 1, "alpha back for the next open")
end)

-- The window kit settles a window's own moves when it lays out (a bag's loot
-- relayout does). That must not cut the fade short.
T.test("motion: settling a window's own moves leaves its fade running", function()
    local DUI = stub.Load()
    local f = window(DUI)
    f:Show()
    DUI.Win.Feel.Settle(f)
    T.eq(f:GetAlpha(), 0, "still fading in")
    stub.RunOnUpdate(DUI.Win.Feel.Driver(), 1)
    DUI.Motion.Vanish(f)
    DUI.Win.Feel.Settle(f)
    T.eq(f:IsShown(), true, "still fading out")
end)

-- Every OnUpdate the kit made, dt seconds on.
local function tickAll(dt)
    for _, fr in ipairs(stub.frames or {}) do
        if fr.__scripts and fr.__scripts.OnUpdate then stub.RunOnUpdate(fr, dt) end
    end
end

T.test("motion: FadeIn steps a game window's alpha up to what it was, out of combat only", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetAlpha(0.5)
    stub.combat = true
    M.FadeIn(f)
    T.eq(M.FadingIn(f), false, "nothing in combat")
    T.eq(f:GetAlpha(), 0.5)
    stub.combat = false
    M.FadeIn(f)
    T.eq(M.FadingIn(f), true)
    T.eq(f:GetAlpha(), 0, "starts clear")
    tickAll(0.1)
    T.truthy(f:GetAlpha() > 0 and f:GetAlpha() < 0.5, "midway")
    tickAll(1)
    T.eq(f:GetAlpha(), 0.5, "ends at its own alpha")
    T.eq(M.FadingIn(f), false)
end)

-- An alpha animation on a game window loses what the window does to its
-- own parts while it plays (the world map's picture stayed hidden, the game
-- menu's button art came back), so FadeIn never makes one.
T.test("motion: FadeIn plays no animation on the game's window", function()
    local DUI = stub.Load()
    local f = CreateFrame("Frame", nil, UIParent)
    local made = 0
    local real = f.CreateAnimationGroup
    f.CreateAnimationGroup = function(...) made = made + 1; return real(...) end
    DUI.Motion.FadeIn(f)
    tickAll(1)
    T.eq(made, 0)
end)

T.test("motion: FadeIn gives way when something else sets the window's alpha", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    M.FadeIn(f)
    tickAll(0.05)
    f:SetAlpha(0.8)                 -- the game's own fade (the map, moving)
    tickAll(0.05)
    T.eq(f:GetAlpha(), 0.8, "theirs wins")
    T.eq(M.FadingIn(f), false)
    tickAll(1)
    T.eq(f:GetAlpha(), 0.8, "and stays")
end)

-- OpenMap sets the world map back to full alpha once, in the OnShow of the first
-- open after a reload, right after the fade started: the map popped in instead.
T.test("motion: FadeIn keeps fading when the window is set back to its own alpha before the first step", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    M.FadeIn(f)
    f:SetAlpha(1)                   -- another addon's OnShow, same frame
    tickAll(0.05)
    T.truthy(f:GetAlpha() > 0 and f:GetAlpha() < 1, "still fading in")
    T.eq(M.FadingIn(f), true)
    tickAll(1)
    T.eq(f:GetAlpha(), 1, "ends at its own alpha")
    -- Set to something else before the first step, theirs still wins.
    local g = CreateFrame("Frame", nil, UIParent)
    M.FadeIn(g)
    g:SetAlpha(0.5)
    tickAll(0.05)
    T.eq(g:GetAlpha(), 0.5, "theirs wins")
    T.eq(M.FadingIn(g), false)
end)

T.test("motion: FadeIn started just before a fight snaps to its alpha as the fight starts", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetAlpha(0.7)
    M.FadeIn(f)
    tickAll(0.05)
    T.truthy(f:GetAlpha() < 0.7, "fading")
    stub.combat = true
    local sets, real = 0, f.SetAlpha
    tickAll(0.05)
    T.eq(f:GetAlpha(), 0.7, "at its own alpha at once")
    T.eq(M.FadingIn(f), false, "and stopped")
    f.SetAlpha = function(...) sets = sets + 1; return real(...) end
    tickAll(1)
    T.eq(sets, 0, "no more steps in the fight")
    stub.combat = false
end)

T.test("motion: FadeIn closed or reopened mid-fade keeps the window's own alpha", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetAlpha(0.6)
    M.FadeIn(f)
    tickAll(0.05)
    f:Hide()
    T.eq(f:GetAlpha(), 0.6, "closed: its alpha back")
    T.eq(M.FadingIn(f), false)
    tickAll(1)
    T.eq(f:GetAlpha(), 0.6, "the old fade stays stopped")
    f:Show()
    M.FadeIn(f)
    tickAll(0.05)
    M.FadeIn(f)                     -- again before it ended
    tickAll(1)
    T.eq(f:GetAlpha(), 0.6, "reopened: still its own")
end)

T.test("motion: Bump scales without touching alpha; off does nothing", function()
    local DUI = stub.Load()
    local tex = CreateFrame("Frame", nil, UIParent):CreateTexture()
    tex:SetAlpha(0.7)
    DUI.Motion.Bump(tex, 1.15, DUI.Motion.FAST)
    T.eq(tex.__duiBump:IsPlaying(), true)
    T.eq(tex:GetAlpha(), 0.7)
    local other = CreateFrame("Frame", nil, UIParent):CreateTexture()
    setMotion(false)
    DUI.Motion.Bump(other)
    T.isnil(other.__duiBump)
end)

-- Ghost: a game window that just closed, as our own fading copy where it was.
local function gameWindow()
    local f = CreateFrame("Frame", "TestGameWindow", UIParent)
    f.GetRect = function() return 100, 200, 300, 400 end
    f:SetScale(0.5)
    f:SetFrameStrata("HIGH")
    f:SetFrameLevel(7)
    return f
end

T.test("motion: Ghost copies a closed window's spot, scaled, and fades it out", function()
    local DUI = stub.Load()
    local f = gameWindow()
    f:Show()
    f:Hide()
    local dressed = 0
    local g
    local real = CreateFrame
    _G.CreateFrame = function(...) local fr = real(...); g = g or fr; return fr end
    DUI.Motion.Ghost(f, function() dressed = dressed + 1 end)
    _G.CreateFrame = real
    T.truthy(g, "a ghost")
    T.eq(dressed, 1, "dressed once")
    T.truthy(g:IsShown())
    T.eq(g:GetWidth(), 150, "the window's size at its scale")
    T.eq(g:GetHeight(), 200)
    local p, rel, rp, x, y = g:GetPoint(1)
    T.eq(p, "BOTTOMLEFT"); T.eq(rel, UIParent); T.eq(x, 50); T.eq(y, 100)
    T.eq(g:GetFrameStrata(), "HIGH")
    T.eq(g:GetFrameLevel(), 7)
    T.truthy(g.fade:IsPlaying())
    g.fade:GetScript("OnFinished")(g.fade)
    T.falsy(g:IsShown(), "gone after the fade")
    -- Closed again: the same ghost, not a new one or a second dressing.
    f:Show()
    f:Hide()
    DUI.Motion.Ghost(f, function() dressed = dressed + 1 end)
    T.eq(dressed, 1)
    T.truthy(g:IsShown())
    -- Opened again mid-fade: the ghost goes at once.
    f:Show()
    T.falsy(g:IsShown())
    T.falsy(g.fade:IsPlaying())
end)

T.test("motion: no Ghost for a window still shown (UI hidden around it), with motion off, or with no spot", function()
    local DUI = stub.Load()
    local made = 0
    local real = CreateFrame
    local f = gameWindow()
    _G.CreateFrame = function(...) made = made + 1; return real(...) end
    f:Show()
    DUI.Motion.Ghost(f)
    T.eq(made, 0, "still shown")
    f:Hide()
    setMotion(false)
    DUI.Motion.Ghost(f)
    T.eq(made, 0, "motion off")
    setMotion(true)
    f.GetRect = function() return nil end
    DUI.Motion.Ghost(f)
    T.eq(made, 0, "no spot")
    _G.CreateFrame = real
end)

-- The loot window fades itself out, then hides at alpha 0: a ghost would put
-- it back at full for a moment (a flash as it goes).
T.test("motion: no Ghost for a window that already faded itself out", function()
    local DUI = stub.Load()
    local made = 0
    local real = CreateFrame
    local f = gameWindow()
    f:Show()
    f:SetAlpha(0)
    f:Hide()
    _G.CreateFrame = function(...) made = made + 1; return real(...) end
    DUI.Motion.Ghost(f)
    _G.CreateFrame = real
    T.eq(made, 0, "already faded")
end)

T.test("motion: a Ghost's border (the frame dress returns) fades faster than its background", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    T.truthy(M.GHOST_EDGE < M.CLOSE, "the border goes first")
    local f = gameWindow()
    f:Show()
    f:Hide()
    local edge, tex
    M.Ghost(f, function(g)
        edge = CreateFrame("Frame", nil, g)
        tex = edge:CreateTexture()
        return edge
    end)
    T.truthy(edge.__duiMotion and edge.__duiMotion.ghostEdge:IsPlaying(), "the border frame fades on its own")
    T.falsy(tex.__duiMotion, "never a texture's own fade (it lost the texture's tint in game)")
    edge:SetAlpha(0)   -- where its fade leaves it
    -- Closed again: the border starts from full, not where it was left.
    f:Show()
    f:Hide()
    M.Ghost(f)
    T.eq(edge:GetAlpha(), 1)
    T.truthy(edge.__duiMotion.ghostEdge:IsPlaying())
end)

-- Slider: a 0..1 slide with its own driver frame, shown only while it moves.
T.test("motion: a slider eases to its goal, then calls done once", function()
    local DUI = stub.Load()
    local seen, done = {}, 0
    local sl = DUI.Motion.Slider(function(s) seen[#seen + 1] = s.p end,
        { p = 0, dur = 0.2, done = function() done = done + 1 end })
    T.eq(sl.p, 0); T.eq(sl.goal, 0)
    T.falsy(sl.driver:IsShown(), "idle until it moves")
    sl:To(1)
    T.truthy(sl.driver:IsShown())
    T.truthy(sl:Moving())
    stub.RunOnUpdate(sl.driver, 0.1)
    T.near(sl.p, 0.5, 1e-6, "eased in and out: half way at half time")
    stub.RunOnUpdate(sl.driver, 1)
    T.eq(sl.p, 1); T.falsy(sl:Moving())
    T.falsy(sl.driver:IsShown(), "stops once there")
    T.eq(done, 1)
    T.eq(seen[#seen], 1, "placed at the end")
    sl:To(1)
    T.falsy(sl.driver:IsShown(), "already there: nothing to do")
    T.eq(done, 1)
end)

T.test("motion: a slider turns round from where it is", function()
    local DUI = stub.Load()
    local sl = DUI.Motion.Slider(nil, { p = 1, dur = 0.2 })
    sl:To(0)
    stub.RunOnUpdate(sl.driver, 0.1)
    local mid = sl.p
    sl:To(1)
    T.eq(sl.p, mid, "no jump on turning round")
    stub.RunOnUpdate(sl.driver, 0.05)
    T.truthy(sl.p > mid and sl.p < 1)
    sl:To(1)
    T.truthy(sl:Moving(), "heading there already: carries on")
    stub.RunOnUpdate(sl.driver, 1)
    T.eq(sl.p, 1)
end)

T.test("motion: a slider jumps with motion off, and on Jump", function()
    local DUI = stub.Load()
    local done = 0
    local sl = DUI.Motion.Slider(nil, { dur = 0.2, done = function() done = done + 1 end })
    T.eq(sl.p, 1, "out by default")
    sl:To(0)
    sl:Jump(1)
    T.eq(sl.p, 1); T.eq(sl.goal, 1); T.falsy(sl:Moving())
    T.falsy(sl.driver:IsShown())
    T.eq(done, 0, "a jump isn't an arrival")
    setMotion(false)
    sl:To(0)
    T.eq(sl.p, 0, "motion off: straight there")
    T.falsy(sl.driver:IsShown())
    T.eq(done, 1)
end)

T.test("motion: SlideIn fades a frame in from an offset, replaying cleanly", function()
    local DUI = stub.Load()
    local f = CreateFrame("Frame", nil, UIParent)
    DUI.Motion.SlideIn(f, 0, -12)
    local g = f.__duiMotion.slideIn
    T.truthy(g:IsPlaying())
    T.eq(g.dx, 0); T.eq(g.dy, -12)
    DUI.Motion.SlideIn(f, 0, 12)
    T.eq(f.__duiMotion.slideIn, g, "the same group, reused")
    T.eq(g.dy, 12, "the new direction")
    g:Stop()
    setMotion(false)
    DUI.Motion.SlideIn(f, 0, 12)
    T.falsy(g:IsPlaying(), "motion off: no slide")
end)

T.test("motion: Sweep runs a light left to right, fading at the ends, then hides it", function()
    local DUI = stub.Load()
    local over = CreateFrame("Frame", nil, UIParent)
    over:SetSize(100, 10)
    local tex = over:CreateTexture()
    tex:Hide()
    local done = 0
    DUI.Motion.Sweep(tex, over, { width = 20, dur = 0.5, done = function() done = done + 1 end })
    T.truthy(tex:IsShown(), "shown at the start")
    local d = DUI.Motion.Driver()
    stub.RunOnUpdate(d, 0.1)
    local _, _, _, x1 = tex:GetPoint(1)
    stub.RunOnUpdate(d, 0.1)
    local _, _, _, x2 = tex:GetPoint(1)
    T.truthy(x2 > x1, "it moves right")
    stub.RunOnUpdate(d, 0.4)
    T.falsy(tex:IsShown(), "hidden at the end")
    T.eq(done, 1)
    setMotion(false)
    DUI.Motion.Sweep(tex, over)
    T.falsy(tex:IsShown(), "motion off: nothing")
end)

T.test("motion: a row hover eases to the light's own faint alpha, never solid", function()
    local DUI = stub.Load()
    local Parts = DUI.Win.Parts
    local f = CreateFrame("Frame", nil, UIParent)
    local t = f:CreateTexture(nil, "BACKGROUND")
    t:SetVertexColor(1, 1, 1, Parts.HI[4])
    t:Hide()
    Parts.Light(t, true)
    stub.RunOnUpdate(DUI.Motion.Driver(), 1)
    T.truthy(t:IsShown(), "lit")
    T.eq(t:GetAlpha(), Parts.HI[4], "eases to 0.06, not 1")
    Parts.Light(t, false)
    stub.RunOnUpdate(DUI.Motion.Driver(), 1)
    T.falsy(t:IsShown(), "out")
    Parts.Light(t, true, true)
    T.eq(t:GetAlpha(), Parts.HI[4], "instant too")
end)

T.test("motion: AlphaTo steps from where it is, shows on the way up, hides at the end on the way out", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    f:Hide()
    M.AlphaTo(f, 1, M.FAST, true)
    T.eq(f:IsShown(), true, "shown at once")
    T.eq(f:GetAlpha(), 0, "from clear")
    tickAll(0.05)
    T.truthy(f:GetAlpha() > 0 and f:GetAlpha() < 1, "midway")
    tickAll(1)
    T.eq(f:GetAlpha(), 1)
    M.AlphaTo(f, 0, M.FAST, true)
    T.eq(f:IsShown(), true, "still shown while it goes")
    tickAll(1)
    T.eq(f:IsShown(), false, "hidden once gone")
    T.eq(f:GetAlpha(), 0)
    -- Back up mid-fade: from where it is, never hidden.
    M.AlphaTo(f, 1, M.FAST, true)
    tickAll(1)
    M.AlphaTo(f, 0, M.FAST, true)
    tickAll(0.03)
    M.AlphaTo(f, 1, M.FAST, true)
    tickAll(1)
    T.eq(f:IsShown(), true); T.eq(f:GetAlpha(), 1)
    setMotion(false)
    M.AlphaTo(f, 0.35)
    T.eq(f:GetAlpha(), 0.35, "motion off: there at once")
end)

T.test("motion: AlphaTo with no time snaps at once, even while a fade to the same goal runs", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    f:Show()
    f:SetAlpha(1)
    M.AlphaTo(f, 0, M.FAST, true)
    tickAll(0.03)
    T.truthy(f:GetAlpha() > 0, "fading out")
    -- A recycled plate's cast bar: gone this frame, not after the fade.
    M.AlphaTo(f, 0, 0, true)
    T.eq(f:GetAlpha(), 0, "snapped")
    T.eq(f:IsShown(), false, "hidden at once")
    tickAll(1)
    T.eq(f:IsShown(), false, "the old fade doesn't come back")
    -- And up: a snap to 1 while a fade to 1 runs.
    M.AlphaTo(f, 1, M.FAST)
    tickAll(0.03)
    M.AlphaTo(f, 1, 0)
    T.eq(f:GetAlpha(), 1, "snapped up")
end)

T.test("motion: CountTo counts from the last shown number, the first one shown at once", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    local fs = f:CreateFontString()
    local fmt = function(n) return n and ("ilvl " .. n) or "" end
    T.eq(M.CountTo(fs, 50, fmt), false, "first: no count")
    T.eq(fs:GetText(), "ilvl 50")
    T.eq(M.CountTo(fs, 60, fmt), true)
    tickAll(0.1)
    local mid = tonumber(fs:GetText():match("%d+"))
    T.truthy(mid > 50 and mid < 60, "counting, whole numbers")
    tickAll(1)
    T.eq(fs:GetText(), "ilvl 60")
    T.eq(M.CountTo(fs, nil, fmt), false)
    T.eq(fs:GetText(), "", "no number: its text at once")
    T.eq(M.CountTo(fs, 70, fmt), false, "after no number: shown at once")
    M.CountTo(fs, 52.4, fmt)
    tickAll(1)
    T.eq(fs:GetText(), "ilvl 52.4", "ends on the exact value")
end)

T.test("Rock tips out, swings past level and settles, then lets Lua rest", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local seen, last = {}, nil
    M.Rock("surface", 4, function(v) last = v; seen[#seen + 1] = v end)
    local function run(t) for _ = 1, math.floor(t / 0.02 + 0.5) do stub.RunOnUpdate(M.Driver(), 0.02) end end
    run(M.FAST)
    T.near(last, 4, 0.01, "tipped out over FAST")
    run(M.SLOW)
    T.near(last, -0.35 * 4, 0.01, "swung a third past level")
    run(M.SLOW)
    T.eq(last, 0, "level again")
    T.isnil(M.Driver().__scripts.OnUpdate, "then no Lua runs")
    -- A second rock mid-swing starts from where it is, not from level.
    M.Rock("surface", 4, function(v) last = v end)
    run(M.FAST + M.SLOW / 2)
    local mid = last
    local first
    M.Rock("surface", -3, function(v) last = v; first = first or v end)
    T.near(first, mid, 0.001, "no jump")
    run(M.FAST + 2 * M.SLOW + 0.1)
    T.eq(last, 0)
    -- Motion off: level at once.
    setMotion(false)
    local calls = 0
    M.Rock("off", 4, function(v) calls = calls + 1; last = v end)
    T.eq(calls, 1); T.eq(last, 0)
end)

-- Motion.Stretch: a picked wash moving to its new row.
local function stretchRig()
    local DUI = stub.Load()
    local M = DUI.Motion
    local owner = CreateFrame("Button", nil, UIParent)
    owner:SetSize(300, 36)
    local tex = owner:CreateTexture()
    tex:SetAllPoints(owner)
    local function run(t)
        local n = math.floor(t / 0.02 + 1e-9)
        for _ = 1, n do stub.RunOnUpdate(M.Driver(), 0.02) end
        local rest = t - n * 0.02
        if rest > 1e-9 then stub.RunOnUpdate(M.Driver(), rest) end
    end
    local function edges()
        local top, bottom
        for i = 1, tex:GetNumPoints() do
            local p, _, _, x, y = tex:GetPoint(i)
            if p == "TOPLEFT" then top = { x, y } elseif p == "BOTTOMRIGHT" then bottom = { x, y } end
        end
        return top, bottom
    end
    return DUI, M, owner, tex, run, edges
end

T.test("Stretch: leading edge FAST, trailing NORMAL", function()
    local _, M, owner, tex, run, edges = stretchRig()
    -- The old pick was one row (36) above: it travels down, so the bottom edge leads.
    M.Stretch(tex, owner, 36, 36)
    local top, bottom = edges()
    T.eq(top[2], 36, "starts on the old row's top")
    T.eq(bottom[2], 36, "and its bottom")
    run(M.FAST / 2)
    top, bottom = edges()
    T.truthy(top[2] - bottom[2] > 0.5, "stretched mid-way: the bottom ran ahead of the top")
    run(M.FAST / 2 + 0.001)
    top, bottom = edges()
    T.near(bottom[2], 0, 1e-6, "the bottom is home after FAST")
    T.truthy(top[2] > 0.5, "the top isn't yet")
    run(M.NORMAL - M.FAST)
    T.eq(tex:GetPoint(1), "ALL", "back on all points after NORMAL")
    T.eq(tex:GetNumPoints(), 1)
    T.isnil(M.Stretching(tex), "at rest")
    -- Going up, the top leads.
    M.Stretch(tex, owner, -72, -72)
    run(M.FAST + 0.001)
    top, bottom = edges()
    T.near(top[2], 0, 1e-6, "the top is home first going up")
    T.truthy(bottom[2] < -0.5, "the bottom follows")
    -- Sideways in a grid: the old tile on the left, so the right edge leads.
    M.Stretch(tex, owner, 0, 0, -150, -150)
    run(M.FAST + 0.001)
    top, bottom = edges()
    T.near(bottom[1], 0, 1e-6, "the right edge is home first")
    T.truthy(top[1] < -0.5, "the left follows")
    run(M.NORMAL)
    T.eq(tex:GetPoint(1), "ALL")
end)

T.test("Stretch: motion off lands at once", function()
    local _, M, owner, tex, _, _ = stretchRig()
    setMotion(false)
    M.Stretch(tex, owner, 36, 36)
    T.eq(tex:GetPoint(1), "ALL", "on its row at once")
    T.isnil(M.Stretching(tex))
end)

T.test("Stretch: a land mid-way puts it home, and Stretching says where the edges are", function()
    local _, M, owner, tex, run = stretchRig()
    M.Stretch(tex, owner, 36, 36)
    run(0.05)
    local t, b = M.Stretching(tex)
    T.truthy(t > b and b > 0, "the bottom closer to home than the top")
    M.StretchLand(tex)
    T.eq(tex:GetPoint(1), "ALL")
    T.isnil(M.Stretching(tex))
    run(0.3)
    T.eq(tex:GetPoint(1), "ALL", "nothing runs on afterwards")
end)

-- Motion.Swap: changed words lift through.
local function swapRig()
    local DUI = stub.Load()
    local f = CreateFrame("Frame", nil, UIParent)
    local fs = DUI.Style.Text(f, DUI.Style.SIZE.body, "LEFT")
    fs:SetPoint("LEFT", f, "LEFT", 4, 0)
    fs:SetText("Innkeeper Farley")
    return DUI, DUI.Motion, f, fs
end

local function anims(g)
    local out = {}
    for _, a in ipairs({ g:GetAnimations() }) do out[#out + 1] = a end
    return out
end

T.test("Swap: ghost rises and fades, new text rises in", function()
    local _, M, f, fs = swapRig()
    M.Swap(fs, "Brother Danil")
    T.eq(fs:GetText(), "Brother Danil", "the new words are written at once")
    local ghost = fs.__duiGhost
    T.truthy(ghost and ghost:IsShown(), "a ghost shows the old words")
    T.eq(ghost:GetText(), "Innkeeper Farley")
    T.eq(ghost:GetParent(), f, "on the text's own parent")
    T.eq(select(4, ghost:GetPoint(1)), 4, "in the text's spot")
    local out = ghost.__duiSwapOut
    T.truthy(out:IsPlaying())
    local rise, fade
    for _, a in ipairs(anims(out)) do
        if a:GetObjectType() == "Translation" then rise = a else fade = a end
    end
    T.deq({ rise:GetOffset() }, { 0, 3 }, "rises 3")
    T.eq(rise:GetDuration(), M.FAST)
    T.eq(fade:GetFromAlpha(), 1); T.eq(fade:GetToAlpha(), 0); T.eq(fade:GetDuration(), M.FAST)
    local g = fs.__duiMotion.swapIn
    T.truthy(g:IsPlaying(), "the new words lift in")
    local wait, up, show = 0, nil, nil
    for _, a in ipairs(anims(g)) do
        if a:GetOrder() == 1 then wait = math.max(wait, a:GetDuration())
        elseif a:GetObjectType() == "Translation" then up = a else show = a end
    end
    T.eq(wait, M.SWAP_DELAY, "0.04 s later")
    T.deq({ up:GetOffset() }, { 0, 3 }, "from 3 below up to rest")
    T.eq(up:GetDuration(), M.NORMAL)
    T.eq(show:GetFromAlpha(), 0); T.eq(show:GetToAlpha(), 1); T.eq(show:GetDuration(), M.NORMAL)
end)

T.test("Swap: same words, hidden text, first text, motion off: written, nothing plays", function()
    local DUI, M, f, fs = swapRig()
    local function quiet(why)
        T.isnil(fs.__duiGhost and fs.__duiGhost:IsShown() and true or nil, why .. ": no ghost")
        local g = fs.__duiMotion and fs.__duiMotion.swapIn
        T.falsy(g and g:IsPlaying(), why .. ": no lift")
    end
    M.Swap(fs, "Innkeeper Farley")
    quiet("same words")
    fs:SetText("")
    M.Swap(fs, "Brother Danil")
    T.eq(fs:GetText(), "Brother Danil"); quiet("first words")
    f:Hide()
    M.Swap(fs, "Corina Steele")
    T.eq(fs:GetText(), "Corina Steele"); quiet("hidden")
    f:Show()
    DUI.DB.General().motion = false
    M.Swap(fs, "Innkeeper Farley")
    T.eq(fs:GetText(), "Innkeeper Farley"); quiet("motion off")
    M.Swap(fs, nil)
    T.eq(fs:GetText(), "", "nil writes nothing")
end)

T.test("Swap: a color code or texture escape is written at once", function()
    local _, M, _, fs = swapRig()
    M.Swap(fs, "|cffff0000Red|r")
    T.eq(fs:GetText(), "|cffff0000Red|r")
    T.falsy(fs.__duiGhost and fs.__duiGhost:IsShown(), "no ghost for a color code")
    M.Swap(fs, "Plain")
    T.falsy(fs.__duiGhost and fs.__duiGhost:IsShown(), "nor from one")
    M.Swap(fs, "Coin |TInterface\\MoneyFrame\\UI-GoldIcon:0|t")
    T.falsy(fs.__duiGhost and fs.__duiGhost:IsShown(), "nor for a texture")
end)

T.test("Swap: a second swap mid-way reuses the one ghost", function()
    local _, M, f, fs = swapRig()
    M.Swap(fs, "Brother Danil")
    local ghost = fs.__duiGhost
    local made = 0
    local real = f.CreateFontString
    f.CreateFontString = function(...) made = made + 1; return real(...) end
    M.Swap(fs, "Corina Steele")
    T.eq(made, 0, "no second ghost")
    T.eq(fs.__duiGhost, ghost)
    T.eq(ghost:GetText(), "Brother Danil", "it now shows the words just replaced")
    T.eq(fs:GetText(), "Corina Steele")
end)

T.test("Swap: a secret on either side is written at once, never compared", function()
    local _, M, _, fs = swapRig()
    M.Swap(fs, stub.Secret("Someone"))
    T.falsy(fs.__duiGhost and fs.__duiGhost:IsShown(), "no ghost for a secret")
    M.Swap(fs, "Plain again")
    -- As in game, a text that showed a secret keeps reading secret afterwards.
    T.eq(rawget(fs, "__text"), "Plain again")
    T.falsy(fs.__duiGhost and fs.__duiGhost:IsShown(), "nor from one")
end)

-- Motion.Roll: small counts roll, lit.
local function rollRig(text, point)
    local DUI = stub.Load()
    local f = CreateFrame("Frame", nil, UIParent)
    local fs = DUI.Style.Text(f, DUI.Style.SIZE.body, "RIGHT")
    fs:SetPoint(point or "TOPRIGHT", f, "TOPRIGHT", 0, 0)
    fs:SetText(text or "4/10")
    local M = DUI.Motion
    local function run(t)
        for _ = 1, math.floor(t / 0.02 + 0.5) do stub.RunOnUpdate(M.Driver(), 0.02) end
    end
    return DUI, M, f, fs, run
end

-- The pieces a roll draws: { text, x, y, alpha } for each shown one.
local function drawn(fs)
    local out = {}
    local r = fs.__duiRoll
    if not (r and r.holder:IsShown()) then return out end
    for _, p in ipairs(r.pieces) do
        if p:IsShown() then
            local _, _, _, x, y = p:GetPoint(1)
            out[#out + 1] = { text = p:GetText(), x = x, y = y, alpha = p:GetAlpha(), piece = p }
        end
    end
    return out
end

T.test("Roll: only changed digits move", function()
    local _, M, _, fs = rollRig("4/10")
    T.eq(M.Roll(fs, "5/10"), true, "it rolls")
    T.eq(fs:GetText(), "5/10", "the real text is written at once")
    T.eq(fs:GetAlpha(), 0, "and hidden while the roll draws it")
    local seen, moving = {}, 0
    for _, d in ipairs(drawn(fs)) do
        seen[d.text] = (seen[d.text] or 0) + 1
        if d.y ~= 0 then moving = moving + 1 end
    end
    T.eq(seen["/10"], 1, "/10 drawn once, as one piece"); T.eq(seen["/"], nil)
    T.eq(seen["4"], 1, "the old digit"); T.eq(seen["5"], 1, "the new digit")
    T.eq(moving, 1, "one rolling pair: the old digit at rest, the new one below")
    local pairs_ = M.RollPairs("4/10", "5/10")
    local changed = 0
    for _, p in ipairs(pairs_) do if not p.same then changed = changed + 1 end end
    T.eq(changed, 1)
end)

T.test("Roll: 10/10 to 3/10 lines up", function()
    local _, M, _, fs, run = rollRig("10/10")
    M.Roll(fs, "3/10")
    run(0.5)
    T.eq(fs:GetAlpha(), 1, "the text back after the roll")
    M.Roll(fs, "4/10")
    local old, new
    for _, d in ipairs(drawn(fs)) do
        if d.text == "3" then old = d elseif d.text == "4" then new = d end
    end
    T.truthy(old and new, "the 3 rolls out and the 4 in")
    T.eq(new.x, old.x, "the 4 lands in the slot that held the 3")
    for _, d in ipairs(drawn(fs)) do
        if d.text == "/10" then T.eq(d.y, 0, "/10 stays still") end
    end
    -- The pairs from the right, for the shorter count.
    local list = M.RollPairs("10/10", "3/10")
    T.eq(list[4].same, false); T.eq(list[5].new, nil, "the 1 in front has nothing to pair with")
end)

T.test("Roll: growing comes from below, shrinking from above", function()
    local _, M, _, fs, run = rollRig("4/10")
    M.Roll(fs, "5/10")
    for _, d in ipairs(drawn(fs)) do
        if d.text == "5" then T.truthy(d.y < 0, "the new digit starts below") end
    end
    run(M.NORMAL + 0.02)
    for _, d in ipairs(drawn(fs)) do
        if d.text == "5" then T.eq(d.y, 0, "and settles at rest after NORMAL") end
        if d.text == "4" then T.truthy(d.y > 0 and d.alpha < 0.01, "the old one went up and out") end
    end
    run(0.4)
    M.Roll(fs, "3/10")
    for _, d in ipairs(drawn(fs)) do
        if d.text == "3" then T.truthy(d.y > 0, "shrinking: the new digit comes from above") end
    end
    M.Roll(fs, "9/10", false)
    for _, d in ipairs(drawn(fs)) do
        if d.text == "9" then T.truthy(d.y > 0, "the caller's up wins over the numbers") end
    end
end)

T.test("Roll: the new digit starts lit and cools to the text's color", function()
    local _, M, _, fs, run = rollRig("4/10")
    M.Roll(fs, "5/10")
    fs:SetTextColor(0.5, 1, 0.5)   -- set after Roll: the color the roll heads for
    local five
    for _, d in ipairs(drawn(fs)) do if d.text == "5" then five = d.piece end end
    local r, g, b = five:GetTextColor()
    T.deq({ r, g, b }, M.ROLL_LIGHT, "warm light at first")
    run(0.02)
    for _, d in ipairs(drawn(fs)) do
        if d.text == "/" then
            local cr, cg, cb = d.piece:GetTextColor()
            T.deq({ cr, cg, cb }, { 0.5, 1, 0.5 }, "unchanged characters wear the text's color")
        end
    end
    run(M.SLOW - 0.06)
    r, g, b = five:GetTextColor()
    T.near(r, 0.5, 0.05); T.near(g, 1, 0.05); T.near(b, 0.5, 0.05)
    run(0.1)
    T.eq(fs:GetAlpha(), 1, "the text is back")
    T.falsy(fs.__duiRoll.holder:IsShown(), "the holder gone")
end)

T.test("Roll: secret, escape codes, motion off: written at once", function()
    local DUI, M, _, fs = rollRig("4/10")
    T.eq(M.Roll(fs, stub.Secret("5/10")), false)
    T.eq(fs:GetAlpha(), 1)
    local _, M2, _, fs2 = rollRig("4/10")
    T.eq(M2.Roll(fs2, "4/10 |TInterface/Icons/Coin:0|t"), false, "a texture escape is written as it is")
    T.eq(fs2:GetText(), "4/10 |TInterface/Icons/Coin:0|t")
    DaylightUI.DB.General().motion = false
    T.eq(M2.Roll(fs2, "6/10"), false)
    T.eq(fs2:GetText(), "6/10"); T.eq(fs2:GetAlpha(), 1)
    T.truthy(DUI ~= nil)
end)

T.test("Roll: hidden mid-roll gives the text back", function()
    local _, M, f, fs, run = rollRig("4/10")
    fs:SetAlpha(0.8)
    M.Roll(fs, "5/10")
    run(0.04)
    f:Hide()
    run(0.02)
    T.eq(fs:GetAlpha(), 0.8, "its own alpha, at once")
    T.falsy(fs.__duiRoll.holder:IsShown())
    f:Show()
    M.Roll(fs, "6/10")
    run(0.04)
    fs:SetText("7/10")   -- the owner writes it some other way mid-roll
    run(0.02)
    T.eq(fs:GetAlpha(), 0.8, "written by someone else: given back too")
end)

T.test("Roll: a pooled text showing something else is written at once", function()
    local _, M, _, fs = rollRig("4/10")
    M.Roll(fs, "4/10", nil, "quest A")
    T.eq(M.Roll(fs, "1/5", nil, "quest B"), false, "another objective: no roll")
    T.eq(fs:GetText(), "1/5")
    T.eq(M.Roll(fs, "2/5", nil, "quest B"), true, "the same one counting up rolls")
end)

T.test("Roll and Swap: the same words again let the move carry on", function()
    local _, M, _, fs, run = rollRig("4/10")
    M.Roll(fs, "5/10")
    run(0.04)
    T.eq(M.Roll(fs, "5/10"), true, "a refill writing the same count")
    T.eq(fs:GetAlpha(), 0, "the roll still draws it")
    T.truthy(fs.__duiRoll.holder:IsShown())
    local _, M2, _, ws = swapRig()
    M2.Swap(ws, "Brother Danil")
    M2.Swap(ws, "Brother Danil")   -- a repaint on hover
    T.truthy(ws.__duiMotion.swapIn:IsPlaying(), "the lift goes on")
    T.truthy(ws.__duiGhost:IsShown())
end)

T.test("Roll: a number in a color code keeps its color as it rolls", function()
    local _, M, _, fs, run = rollRig("Online |cff336699" .. "4|r")
    T.eq(M.Roll(fs, "Online |cff336699" .. "5|r"), true, "color codes roll")
    local five, o
    for _, d in ipairs(drawn(fs)) do
        if d.text == "5" then five = d.piece elseif d.text == "Online " then o = d end
    end
    T.truthy(five and o, "the words and the new digit drawn, the codes not")
    T.eq(o.y, 0, "the words stay still")
    run(M.SLOW - 0.02)
    local r, g, b = five:GetTextColor()
    T.near(r, 0x33 / 255, 0.03); T.near(g, 0x66 / 255, 0.03); T.near(b, 0x99 / 255, 0.03)
end)

-- Drawn one by one, a pair the font tucks together stood apart mid-roll
-- ("M aking 13 of 54" on the craft footer).
T.test("Roll: the words that stay are one piece, keeping the font's spacing", function()
    local _, M, _, fs = rollRig("Making 12 of 54", "TOPLEFT")
    -- A font that tucks "a" under "M": the pair is 3 narrower than the two apart.
    stub.measure = function(w)
        local t = w.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local _, tucked = t:gsub("Ma", "")
        return #t * 7 - tucked * 3
    end
    T.eq(M.Roll(fs, "Making 13 of 54"), true)
    local words, still = nil, 0
    for _, d in ipairs(drawn(fs)) do
        if d.text == "Making 1" then words = d end
        if d.y == 0 and #d.text > 1 then still = still + 1 end
    end
    stub.measure = nil
    T.truthy(words, "\"Making 1\" drawn as one piece, so the font spaces it")
    T.eq(still, 2, "two still pieces: \"Making 1\" and \" of 54\"")
    for _, d in ipairs(drawn(fs)) do
        T.truthy(d.text ~= "M" and d.text ~= "a", "no letter of the words drawn alone")
    end
end)

T.test("Roll: words that gain a count line up from the left", function()
    local _, M = rollRig("x")
    local list = M.RollPairs("Requests", "Requests 2")
    local moving = 0
    for _, p in ipairs(list) do if not p.same then moving = moving + 1 end end
    T.eq(moving, 2, "only the space and the 2 are new")
    list = M.RollPairs("9/10", "10/10")
    moving = 0
    for _, p in ipairs(list) do if not p.same then moving = moving + 1 end end
    T.eq(moving, 2, "a count still lines up from the right")
end)

T.test("Roll: an alpha set mid-roll (a hover dim) is worn by the roll and kept after", function()
    local _, M, _, fs, run = rollRig("4/10")
    M.Roll(fs, "5/10")
    run(0.04)
    fs:SetAlpha(0.5)
    run(0.02)
    T.eq(fs:GetAlpha(), 0, "still drawn by the roll")
    for _, d in ipairs(drawn(fs)) do if d.text == "/" then T.near(d.alpha, 0.5, 1e-6, "the pieces dim with it") end end
    run(0.5)
    T.eq(fs:GetAlpha(), 0.5, "the dim stays once the roll ends")
end)

local function runDriver(dt, steps)
    for _ = 1, steps or 1 do
        local d = DaylightUI.Motion.Driver()
        if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, dt) end
    end
end

T.test("Hurry: a clock cut into mid-way runs 8 times faster and still ends", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local key, last, done = {}, nil, false
    M.Clock(key, 1.2, function(s) last = s end, function() done = true end)
    runDriver(0.05, 2)
    T.truthy(last > 0.09 and last < 0.11, "0.1 s in, got " .. tostring(last))
    T.eq(M.Hurry(key), true, "it was running")
    T.eq(M.Running(key), true)
    runDriver(0.01, 14)
    T.eq(done, true, "landed within 0.15 s of the cut")
    T.eq(last, 1.2, "at its end")
    T.eq(M.Running(key), false)
    T.eq(M.Hurry(key), false, "nothing left to hurry")
end)

T.test("Hurry: the same clock started again plays at its own speed", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local key, last = {}, nil
    M.Clock(key, 1, function(s) last = s end)
    M.Hurry(key)
    runDriver(1, 1)
    M.Clock(key, 1, function(s) last = s end)
    runDriver(0.1, 1)
    T.truthy(last < 0.2, "a fresh run is not hurried, got " .. tostring(last))
end)

T.test("DrawIn: a line drawn from its left, colors kept in place, a head riding its front", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    local line, head = f:CreateTexture(), f:CreateTexture()
    line:SetPoint("LEFT", f, "LEFT", 0, 0)
    local from, to = { 0, 0, 1, 1 }, { 1, 0, 0, 1 }
    M.DrawAt(line, 0, 200, from, to, head)
    T.falsy(line:IsShown(), "nothing at the start")
    T.falsy(head:IsShown(), "no head yet")
    M.DrawAt(line, 0.5, 200, from, to, head)
    T.eq(line:GetWidth(), 100, "half drawn")
    T.truthy(head:IsShown() and head:GetAlpha() == 1, "the head at full mid-way")
    local _, to2, rel = head:GetPoint(1)
    T.eq(to2, line); T.eq(rel, "RIGHT")
    M.DrawAt(line, 0.95, 200, from, to, head)
    T.truthy(head:GetAlpha() > 0 and head:GetAlpha() < 0.5, "fading out near the end")
    M.DrawAt(line, 1, 200, from, to, head)
    T.eq(line:GetWidth(), 200)
    T.falsy(head:IsShown(), "gone at the end")
end)

T.test("DrawIn: plays over its time, and lands whole at once with motion off", function()
    local DUI = stub.Load()
    local M = DUI.Motion
    local f = CreateFrame("Frame", nil, UIParent)
    local line = f:CreateTexture()
    local done = false
    M.DrawIn(line, { width = 100, dur = 0.4, done = function() done = true end })
    T.falsy(line:IsShown(), "starts empty")
    runDriver(0.2, 1)
    T.truthy(line:GetWidth() > 30 and line:GetWidth() < 70, "about half way, got " .. line:GetWidth())
    runDriver(0.3, 1)
    T.eq(line:GetWidth(), 100); T.eq(done, true)
    DUI.DB.General().motion = false
    local other = f:CreateTexture()
    M.DrawIn(other, { width = 80 })
    T.eq(other:GetWidth(), 80, "motion off: whole at once")
end)
