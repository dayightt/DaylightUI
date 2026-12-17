local stub = require("stub")

-- DaylightUI.API's motion calls (1.32): slides, pops and number tweens on a
-- plugin's own frames, and bar animations a plugin adds for players to pick.

local function chatWith(word)
    local n = 0
    for _, m in ipairs(stub.chat) do if string.find(m, word, 1, true) then n = n + 1 end end
    return n
end

local function step(dt)
    local d = DaylightUI.Motion.Driver()
    if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, dt) end
end

local function frame()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(40, 20)
    return f
end

local function anim(g, kind)
    for _, a in ipairs({ g:GetAnimations() }) do if a:GetObjectType() == kind then return a end end
end

-- ---- Pop, SlideIn, Tween ----

T.test("motion: a second Pop or Bump takes its own size and time, not the first one's", function()
    local DUI = stub.Load()
    local M, f = DUI.Motion, frame()
    M.Pop(f, 0.6, M.FAST)
    M.Pop(f, 0.9, M.SLOW)
    local s = anim(f.__duiPop, "Scale")
    T.eq((s:GetScaleFrom()), 0.9); T.eq(s:GetDuration(), M.SLOW)
    T.eq(anim(f.__duiPop, "Alpha"):GetDuration(), M.SLOW)
    M.Bump(f, 1.3, M.SLOW)
    M.Bump(f)
    s = anim(f.__duiBump, "Scale")
    T.eq((s:GetScaleFrom()), 1.15); T.eq(s:GetDuration(), M.FAST)
end)

T.test("api motion calls: Pop and SlideIn play at the named speed and end at full alpha", function()
    local DUI = stub.Load()
    local API, f = DUI.API, frame()
    T.eq(API.Pop(f, 0.8, "SLOW"), true)
    T.truthy(f.__duiPop:IsPlaying())
    T.eq(anim(f.__duiPop, "Scale"):GetDuration(), API.Speed.SLOW)
    T.eq(API.SlideIn(f, 0, -20, "FAST", 0.1), true)
    T.falsy(f.__duiPop:IsPlaying(), "a slide takes over from a pop")
    T.truthy(f.__duiMotion.slideIn:IsPlaying())
    T.eq(f.__duiMotion.slideIn.dy, -20)
    T.eq(f:GetAlpha(), 1)
end)

T.test("api motion calls: a pop right after a fade out stays visible, a fade out right after a pop goes", function()
    local DUI = stub.Load()
    local API, f = DUI.API, frame()
    API.Fade(f, 0, "NORMAL")
    step(0.05)
    API.Pop(f)
    step(1)
    T.eq(f:GetAlpha(), 1, "the old fade is over")
    API.Fade(f, 0, "NORMAL")
    T.falsy(f.__duiPop:IsPlaying(), "a pop still playing would end by lighting the frame again")
    step(1)
    T.eq(f:GetAlpha(), 0)
    API.SlideIn(f, 10, 0)
    API.Fade(f, 0)
    T.falsy(f.__duiMotion.slideIn:IsPlaying())
end)

T.test("api motion calls: hidden mid-fade, the next alpha asked for is the one it keeps", function()
    local DUI = stub.Load()
    local API, f = DUI.API, frame()
    API.Fade(f, 0, "SLOW")
    step(0.05)
    f:Hide()
    API.Fade(f, 1)
    step(1)
    T.eq(f:GetAlpha(), 1)
    T.eq(API.Pop(f), false, "nothing to see on a hidden frame")
    T.falsy(f:IsShown(), "and it is never shown")
end)

T.test("api motion calls: motion off lands at once; bad and secret arguments are refused", function()
    local DUI = stub.Load()
    local API, f = DUI.API, frame()
    local secret = stub.Secret(5)
    T.eq(API.SlideIn(f, secret, 0), false)
    T.eq(API.SlideIn(f, 0, 0, secret), true, "a speed it can't use is the normal one")
    T.eq(API.SlideIn(nil, 0, 0), false)
    T.eq(API.Pop(f, secret), true)
    local me = API.For("Neon")
    T.eq(me.Tween("a", secret, 1, "FAST", function() end), false)
    T.eq(me.Tween("a", 0, 1, "FAST"), false, "no step")
    DUI:Set("general", "motion", false)
    f:SetAlpha(0)
    API.SlideIn(f, 30, 0)
    T.eq(f:GetAlpha(), 1)
    local last, done
    T.eq(me.Tween("a", 0, 1, "SLOW", function(v) last = v end, function() done = true end), true)
    T.eq(last, 1); T.eq(done, true)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api tween: runs to its end, replaces its own key and never another addon's or Daylight UI's", function()
    local DUI = stub.Load()
    local a, b, f = DUI.API.For("Neon"), DUI.API.For("Other"), frame()
    local got = {}
    local function to(k) return function(v) got[k] = v end end
    a.Tween("x", 0, 10, "NORMAL", to("old"))
    a.Tween("x", 0, 20, "NORMAL", to("a"))
    b.Tween("x", 0, 30, "NORMAL", to("b"))
    a.Tween(f, 0, 40, "NORMAL", to("frame"))
    DUI.Motion.Tween(f, 0, 50, DUI.Motion.NORMAL, to("core"))
    step(1)
    T.eq(got.old, 0, "replaced"); T.eq(got.a, 20); T.eq(got.b, 30); T.eq(got.frame, 40); T.eq(got.core, 50)
end)

T.test("api tween: a step that errors is reported under the addon's name", function()
    local DUI = stub.Load()
    DUI.API.For("Neon").Tween("x", 0, 1, "FAST", function() error("boom-tween") end)
    step(1)
    T.truthy(#stub.errors >= 1 and string.find(stub.errors[1], "Neon", 1, true), "named")
end)

-- ---- Bar animations ----

local function newBar(DUI, w, h)
    local bar = DUI.Style.Bar(UIParent)
    bar:SetSize(w or 180, h or 20)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0.6)
    DUI.Style.AngleFill(bar, "right", 8)
    DUI.Gradients.PaintUnit(bar, "player")
    return bar
end

local function pulse(log, extra)
    local spec = { label = "Pulse",
        build = function(m)
            log.built = (log.built or 0) + 1
            m.glow, m.tip, m.hit = m:Layer(nil, "ADD"), m:Tip(3), m:Layer(nil, "ADD")
            m.hit:SetAlpha(0)
            m.loop = m:Loop()
            m.loop:CreateAnimation("Alpha"):SetTarget(m.glow)
            log.m = m
        end,
        layout = function(m) log.w, log.h, log.left = m.width, m.height, m.left end,
        paint = function(m, lo, hi, strength)
            log.paints = (log.paints or 0) + 1
            log.lo, log.hi, log.strength = lo, hi, strength
            m.glow:SetVertexColor(hi[1], hi[2], hi[3], strength)
        end,
        react = function(m, heal, size) log.heal, log.size = heal, size; m:Flash(m.hit, 0.8) end }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return spec
end

local function follow(DUI, bar, cfg, unit)
    DUI.BarFx.Track(bar, "health", nil, unit or "player", nil, DUI.BarFx.Reader(function() return cfg end))
end

T.test("api bar animation: listed with its addon's name, nothing changes until it's picked", function()
    local DUI = stub.Load()
    local log, bar = {}, newBar(DUI)
    local cfg = { style = "none" }
    follow(DUI, bar, cfg)
    local _, before = DUI.API.BarMotions()
    T.eq(DUI.API.For("Neon").AddBarMotion("pulse", pulse(log)), true)
    local values, order = DUI.API.BarMotions()
    T.eq(#order, #before + 1); T.eq(order[#order], "Neon:pulse"); T.eq(values["Neon:pulse"], "Pulse (Neon)")
    T.isnil(log.built, "not built for a bar that didn't pick it")
    T.isnil(DUI.BarFx.StyleOf(bar))
end)

T.test("api bar animation: picked, it lies in the fill, loops at the player's speed and paints his colors", function()
    local DUI = stub.Load()
    local log, bar = {}, newBar(DUI)
    DUI.API.For("Neon").AddBarMotion("pulse", pulse(log))
    local cfg = { style = "Neon:pulse", speed = 2, strength = 0.5, colors = "custom", colorA = { 1, 0, 0 }, colorB = { 0, 0, 1 } }
    follow(DUI, bar, cfg)
    local m, fill = log.m, bar:GetStatusBarTexture()
    T.eq(log.built, 1)
    T.eq(log.w, 180); T.eq(log.h, 20); T.eq(log.left, false)
    T.eq(log.strength, 0.5); T.rgb(log.lo, { 1, 0, 0 }); T.rgb(log.hi, { 0, 0, 1 })
    T.truthy(m.loop:IsPlaying()); T.eq(m.loop:GetLooping(), "REPEAT"); T.eq(m.loop:GetAnimationSpeedMultiplier(), 2)
    T.truthy(m.glow:IsShown())
    local mask = DUI.Style.GetFillMask(bar)
    for _, t in ipairs({ m.glow, m.tip }) do
        local has
        for i = 1, t:GetNumMaskTextures() do has = has or t:GetMaskTexture(i) == mask end
        T.truthy(has, "cut by the fill's angled end")
        T.truthy(t:GetNumMaskTextures() <= 3)
    end
    T.eq(m.tip:GetWidth(), 60, "three bar heights wide")
    local _, sub1 = m.glow:GetDrawLayer()
    local _, sub2 = m.hit:GetDrawLayer()
    local _, fillSub = fill:GetDrawLayer()
    T.truthy(fillSub < sub1 and sub1 < sub2 and sub2 <= DUI.BarFx.FX_SUB, "over the fill, in order, under the bar's own marks")
    cfg.style = "none"
    DUI.BarFx.Apply(bar)
    T.falsy(m.glow:IsShown()); T.falsy(m.loop:IsPlaying(), "costs nothing once another is picked")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api bar animation: a bar that picked it before its addon loaded wears it once it's added", function()
    local DUI = stub.Load()
    local log, bar = {}, newBar(DUI)
    local cfg = { style = "Neon:pulse" }
    follow(DUI, bar, cfg)
    T.isnil(DUI.BarFx.StyleOf(bar), "plain while its addon is missing")
    T.eq(cfg.style, "Neon:pulse", "the pick is kept")
    DUI.API.For("Neon").AddBarMotion("pulse", pulse(log))
    T.eq(DUI.BarFx.StyleOf(bar), "Neon:pulse")
    local first = log.m
    local log2 = {}
    DUI.API.For("Neon").AddBarMotion("pulse", pulse(log2))
    T.eq(log2.built, 1, "added again, it's built anew")
    T.falsy(first.glow:IsShown()); T.falsy(first.loop:IsPlaying(), "the old one is gone")
end)

T.test("api bar animation: secret colors light in the accent, never reach the addon", function()
    local DUI = stub.Load()
    local log, bar = {}, newBar(DUI)
    DUI.API.For("Neon").AddBarMotion("pulse", pulse(log))
    DUI.BarFx.Colors = function() return nil end   -- what it answers for a fill whose colors are secret
    follow(DUI, bar, { style = "Neon:pulse" })
    for _, c in ipairs({ log.lo, log.hi }) do
        for i = 1, 3 do T.eq(type(c[i]), "number"); T.falsy(DUI.IsSecret(c[i])) end
    end
end)

T.test("api bar animation: hits and heals reach react, and a new unit clears the flash", function()
    local DUI = stub.Load()
    local log, bar = {}, newBar(DUI)
    DUI.API.For("Neon").AddBarMotion("pulse", pulse(log))
    local cfg = { style = "Neon:pulse", reactSize = 1.5 }
    follow(DUI, bar, cfg)
    stub.FireEvent("UNIT_COMBAT", "player", "WOUND", "", stub.Secret(812), 1)
    T.eq(log.heal, false); T.eq(log.size, 1.5)
    T.near(log.m.hit:GetAlpha(), 0.8, 0.001)
    DUI.BarFx.ClearReaction(bar)
    T.eq(log.m.hit:GetAlpha(), 0)
    step(0.1)
    T.eq(log.m.hit:GetAlpha(), 0, "and it doesn't come back")
    stub.FireEvent("UNIT_COMBAT", "player", "HEAL", "", stub.Secret(812), 1)
    T.eq(log.heal, true)
    step(1)
    T.eq(log.m.hit:GetAlpha(), 0, "fades out by itself")
    cfg.react = false
    log.heal = nil
    stub.FireEvent("UNIT_COMBAT", "player", "WOUND", "", stub.Secret(812), 1)
    T.isnil(log.heal, "the player turned reactions off")
end)

T.test("api bar animation: one that errors is said once, bars go plain, the pick is kept", function()
    for _, at in ipairs({ "build", "layout", "paint", "react" }) do
        local DUI = stub.Load()
        local log = {}
        local a, b = newBar(DUI), newBar(DUI)
        DUI.API.For("Neon").AddBarMotion("bad", pulse(log, { [at] = function() error("boom-" .. at) end }))
        local cfg = { style = "Neon:bad" }
        follow(DUI, a, cfg); follow(DUI, b, cfg)
        stub.FireEvent("UNIT_COMBAT", "player", "WOUND", "", stub.Secret(812), 1)
        stub.RunTimers()
        T.isnil(DUI.BarFx.StyleOf(a), at); T.isnil(DUI.BarFx.StyleOf(b), at)
        if log.m then T.falsy(log.m.glow:IsShown(), at .. ": nothing left drawn") end
        T.eq(chatWith("bar animation stopped working"), 1, at)
        T.eq(cfg.style, "Neon:bad")
        T.eq(#stub.errors, 1, at .. ": " .. table.concat(stub.errors, "\n"))
        T.truthy(string.find(stub.errors[1], "Neon", 1, true), "names the addon")
    end
end)

T.test("api bar animation: hidden and shown again, or after a loading screen, it plays again", function()
    local DUI = stub.Load()
    local log, bar = {}, newBar(DUI)
    DUI.API.For("Neon").AddBarMotion("pulse", pulse(log))
    follow(DUI, bar, { style = "Neon:pulse" })
    log.m.loop:Stop()   -- the client stops it as the bar hides
    bar:Hide(); bar:Show()
    T.truthy(log.m.loop:IsPlaying())
    local plays = 0
    local play = log.m.loop.Play
    log.m.loop.Play = function(...) plays = plays + 1; return play(...) end
    DUI.BarFx.Restart()
    T.eq(plays, 1, "a stuck one is started over")
    DUI:Set("general", "motion", false)
    stub.RunTimers(); DUI.BarFx.Refresh()
    T.isnil(DUI.BarFx.StyleOf(bar), "motion off: plain")
end)

T.test("api bar animation: on a bar of the plugin's own, and refused without its parts", function()
    local DUI = stub.Load()
    local log, me = {}, DUI.API.For("Neon")
    T.eq(me.AddBarMotion("x", { label = "X", build = function() end }), false)
    T.eq(me.AddBarMotion("x", { label = "X", paint = function() end }), false)
    T.eq(me.AddBarMotion(nil, pulse(log)), false)
    me.AddBarMotion("pulse", pulse(log))
    T.eq(DUI.API.BarMotion(newBar(DUI), "health", "Neon:pulse", "player"), true)
    T.eq(log.built, 1)
end)
