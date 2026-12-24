local stub = require("stub")
local Fake = require("fake_padbars")
local ABW = require("abworld")

-- Daylight UI's look on the rest of the controller HUD (PadHud.lua): its switch,
-- the upgrade that keeps a profile from before on the game's look, and the one
-- question that offers the controller bars and HUD to that profile's player.

local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

-- opts.ab: action bar settings to start from; opts.db: a whole saved table from
-- an earlier session (a relog); opts.pad = false: a mouse player.
local function setup(opts)
    opts = opts or {}
    local DUI = stub.Load({ actionbars = true, before = function()
        ABW.newWorld({ ab = opts.ab })
        if opts.db then
            _G.DaylightUIDB = opts.db
        else
            DaylightUIDB.general = { padFeatures = true }
        end
        Fake.Install()
        Fake.GamePad()
        controller(opts.pad ~= false)
        _G.InputIconTextureState = { Normal = "normal" }
        _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key) return { normal = "glyph-" .. key } end }
    end })
    stub.RunTimers()
    return DUI
end

local function done()
    _G.GamepadMode, _G.InputUtil, _G.GamepadActionBarStyleUtil, _G.GamepadMainActionBarFrame = nil, nil, nil, nil
    _G.InputIconTextureState, _G.InputIconTextureSetUtility, _G.C_GamePad = nil, nil, nil
end

local function AB() return stub.actionbars end
local function PH() return AB().PadHud end

local function enterWorld()
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
end

-- The offer, when it's the question showing.
local function offer()
    local spec = DaylightUI.Widgets.Asking()
    return spec ~= nil and spec.key == PH().OFFER_KEY and spec or nil
end

-- A profile from the last release: two upgrade steps done.
local function old() return { barsUpgrade = 2 } end

-- The saved table as the game writes it at logout, for the next session.
local function relog()
    stub.FireEvent("PLAYER_LOGOUT")
    local db = DaylightUIDB
    done()
    return db
end

local function copyOf(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copyOf(v) end
    return out
end

T.test("padhud: a new profile has the controller HUD on and is never asked", function()
    local DUI = setup()
    T.eq(DUI:Get("ActionBars", "padHud.enabled"), true)
    T.isnil(DUI:Get("ActionBars", "padOffer"), "no mark")
    T.truthy(PH().On())
    T.truthy(DUI.Pad.HudOn())
    enterWorld()
    T.isnil(offer(), "not asked")
    T.isnil(DUI:Get("ActionBars", "padOffer"))
    done()
end)

T.test("padhud: an old profile keeps the game's controller HUD and bars: both pinned off, the offer marked", function()
    -- Loaded once for the module's own upgrade function.
    setup()
    local up = AB()
    local steps = #up.BARS_UPGRADE
    -- Sparse: only what differed from the defaults, as saved.
    local p = { modules = { ActionBars = { barsUpgrade = 2 } } }
    up.UpgradeBars(p)
    local ab = p.modules.ActionBars
    T.eq(ab.padHud.enabled, false, "the HUD pinned off")
    T.eq(ab.padBars.enabled, false, "the bars pinned off")
    T.eq(ab.padOffer, true, "the offer marked")
    T.eq(ab.barsUpgrade, steps)
    -- With tables already there: their other keys are kept.
    p = { modules = { ActionBars = { barsUpgrade = 2, padBars = { heldSize = 150 }, padHud = { enabled = true, other = 7 } } } }
    up.UpgradeBars(p)
    ab = p.modules.ActionBars
    T.eq(ab.padBars.heldSize, 150); T.eq(ab.padBars.enabled, false)
    T.eq(ab.padHud.other, 7); T.eq(ab.padHud.enabled, false)
    T.eq(ab.padOffer, true)
    -- Full: every setting filled in, as a profile read through the defaults.
    local full = copyOf(up.DEFAULTS)
    full.barsUpgrade = 2
    p = { modules = { ActionBars = full } }
    up.UpgradeBars(p)
    T.eq(full.padHud.enabled, false); T.eq(full.padBars.enabled, false); T.eq(full.padOffer, true)
    T.eq(full.padBars.flash, up.DEFAULTS.padBars.flash, "nothing else changes")
    -- The saved profile from the last release.
    local data = require("release_data")
    local snap = copyOf(data.saved.profileData["DPS/Tank"])
    -- Since 3.0 it has taken these steps already: put back to how 2.8 saved it.
    local saved = snap.modules.ActionBars
    saved.barsUpgrade, saved.padHud, saved.padBars, saved.padOffer = 2, nil, nil, nil
    up.UpgradeBars(snap)
    T.eq(snap.modules.ActionBars.padHud.enabled, false)
    T.eq(snap.modules.ActionBars.padBars.enabled, false)
    T.eq(snap.modules.ActionBars.padOffer, true)
    -- A step never runs twice: the answer's clearing stays.
    snap.modules.ActionBars.padOffer = nil
    up.UpgradeBars(snap)
    T.isnil(snap.modules.ActionBars.padOffer)
    -- A brand new profile gets neither.
    p = { modules = {} }
    up.UpgradeBars(p)
    T.isnil(p.modules.ActionBars.padHud); T.isnil(p.modules.ActionBars.padOffer)
    T.isnil(p.modules.ActionBars.padBars)
    done()
    -- And in play: the old profile logs in on the game's look.
    local DUI = setup({ ab = old() })
    T.eq(DUI:Get("ActionBars", "padHud.enabled"), false)
    T.falsy(PH().On()); T.falsy(DUI.Pad.HudOn())
    T.falsy(AB().PadBars.On())
    done()
end)

T.test("padhud: the offer: a controller player in a marked profile is asked once", function()
    local DUI = setup({ ab = old() })
    T.isnil(offer(), "not before entering the world")
    enterWorld()
    local spec = offer()
    T.truthy(spec, "asked")
    T.truthy(string.find(spec.text, "controller HUD", 1, true))
    T.truthy(string.find(spec.text, "/dui › Controller › Action Bars", 1, true), "says where to change it")
    T.eq(spec.yes, "Use them"); T.eq(spec.no, "Keep the game's")
    -- Still up after another loading screen and a controller switch: one question, not a second.
    enterWorld()
    stub.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
    stub.RunTimers()
    T.eq(offer(), spec)
    DUI.Widgets.Answer(false)
    enterWorld()
    T.isnil(offer(), "never twice")
    done()
end)

T.test("padhud: the offer: yes switches the bars and the HUD on and clears the mark", function()
    local DUI = setup({ ab = old() })
    enterWorld()
    T.truthy(offer())
    local heard = 0
    DUI.On("PadHudChanged", function() heard = heard + 1 end)
    DUI.Widgets.Answer(true)
    stub.RunTimers()
    T.isnil(offer())
    T.eq(DUI:Get("ActionBars", "padBars.enabled"), true)
    T.eq(DUI:Get("ActionBars", "padHud.enabled"), true)
    T.isnil(DUI:Get("ActionBars", "padOffer"))
    T.truthy(AB().PadBars.On()); T.truthy(PH().On())
    T.truthy(AB().PadBars.holder and AB().PadBars.holder:IsShown(), "the bars show at once")
    T.truthy(heard >= 1, "the HUD's pieces are told")
    local db = relog()
    DUI = setup({ db = db })
    enterWorld()
    T.isnil(offer(), "not asked at the next login")
    T.eq(DUI:Get("ActionBars", "padHud.enabled"), true)
    done()
end)

T.test("padhud: the offer: no changes nothing and never asks again", function()
    local DUI = setup({ ab = old() })
    enterWorld()
    T.truthy(offer())
    DUI.Widgets.Answer(false)
    stub.RunTimers()
    T.isnil(offer())
    T.eq(DUI:Get("ActionBars", "padBars.enabled"), false)
    T.eq(DUI:Get("ActionBars", "padHud.enabled"), false)
    T.isnil(DUI:Get("ActionBars", "padOffer"), "the answer is kept")
    T.falsy(AB().PadBars.On()); T.falsy(PH().On())
    local db = relog()
    DUI = setup({ db = db })
    enterWorld()
    T.isnil(offer(), "not asked at the next login")
    T.eq(DUI:Get("ActionBars", "padHud.enabled"), false)
    done()
end)

T.test("padhud: the offer: closed without an answer changes nothing and asks again next login", function()
    local DUI = setup({ ab = old() })
    enterWorld()
    T.truthy(offer())
    DUI.Widgets.CloseAsk()
    stub.RunTimers()
    T.isnil(offer())
    T.eq(DUI:Get("ActionBars", "padBars.enabled"), false)
    T.eq(DUI:Get("ActionBars", "padHud.enabled"), false)
    T.eq(DUI:Get("ActionBars", "padOffer"), true, "the mark stays")
    enterWorld()
    T.isnil(offer(), "not twice in one session")
    local db = relog()
    DUI = setup({ db = db })
    enterWorld()
    -- Another login question may be ahead of it; the offer waits its turn.
    for _ = 1, 5 do
        local spec = DUI.Widgets.Asking()
        if not spec or spec.key == PH().OFFER_KEY then break end
        DUI.Widgets.CloseAsk()
        stub.RunTimers()
    end
    T.truthy(offer(), "asked again at the next login")
    done()
end)

T.test("padhud: the offer: a mouse player is never asked and the mark stays", function()
    local DUI = setup({ ab = old(), pad = false })
    enterWorld()
    T.isnil(offer())
    T.eq(DUI:Get("ActionBars", "padOffer"), true)
    T.eq(DUI:Get("ActionBars", "padHud.enabled"), false)
    -- The controller switched on later in the session asks then.
    controller(true)
    stub.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
    stub.RunTimers()
    T.truthy(offer(), "asked once the controller is on")
    done()
end)

T.test("padhud: the offer: waits for the fight to end", function()
    local DUI = setup({ ab = old() })
    stub.EnterCombat()
    enterWorld()
    T.isnil(offer(), "not in a fight")
    controller(true)
    stub.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 0, 1)
    stub.RunTimers()
    T.isnil(offer(), "still not")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(offer(), "asked when it ends")
    DUI.Widgets.Answer(false)
    T.isnil(offer(), "once")
    done()
end)

-- The switch's page, read from the module's own list so a hidden page is still found.
local function row()
    for _, page in ipairs(AB().OPTIONS.pages) do
        for _, group in ipairs(page.groups or {}) do
            for _, item in ipairs(group.items or {}) do
                if item.key == "padHud.enabled" then return item, group, "ActionBars." .. page.id end
            end
        end
    end
end

T.test("padhud: the switch only shows with the controller UI on", function()
    local DUI = setup({ pad = false })
    local item, group, id = row()
    T.eq(id, "ActionBars.controllerhud", "the switch is on Controller > HUD")
    T.eq(group.label, "Daylight UI controller HUD")
    T.eq(item.label, "Daylight UI controller HUD")
    T.truthy(string.find(item.search, "radial", 1, true))
    T.isnil(DUI.Options.GetPage(id), "its page is hidden for a mouse player")
    controller(true)
    local page = DUI.Options.GetPage(id)
    T.truthy(page, "shown with the controller UI on")
    T.eq(page.section, "Controller")
    T.eq(page.label, "HUD")
    -- Nothing of it is left on the Action Bars page.
    for _, g in ipairs(DUI.Options.GetPage("ActionBars.bars").groups) do
        T.truthy(g ~= group, "not on Action Bars > Action Bars")
    end
    done()
end)

T.test("padhud: PadHudChanged fires on the setting and on PadChanged", function()
    local DUI = setup()
    local heard = 0
    DUI.On("PadHudChanged", function() heard = heard + 1 end)
    DUI:Set("ActionBars", "padHud.enabled", false)
    T.eq(heard, 1, "on the setting")
    T.falsy(PH().On()); T.falsy(DUI.Pad.HudOn())
    DUI:Set("ActionBars", "padBars.sets.left.restSize", 80)
    T.eq(heard, 1, "not on another setting")
    DUI:Set("ActionBars", "padHud.enabled", true)
    T.eq(heard, 2)
    controller(false)
    stub.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 0)
    T.eq(heard, 3, "on PadChanged")
    T.falsy(PH().On(), "off with the controller UI off")
    -- With the action bars off, the Skins' question says no.
    controller(true)
    local mod = DUI:GetModule("ActionBars")
    mod.enabled = false
    T.falsy(DUI.Pad.HudOn())
    mod.enabled = true
    T.truthy(DUI.Pad.HudOn())
    done()
end)

-- The swing ring and the page marks (PadHud.lua). The game's frames come from
-- tests/fake_padhud.lua, built before Daylight UI loads, as in game.
local HF = require("fake_padhud")

-- opts as setup's, plus motion = false; returns DUI and the game's frames.
local function hud(opts)
    opts = opts or {}
    local g = {}
    local DUI = stub.Load({ actionbars = true, before = function()
        ABW.newWorld({ ab = opts.ab })
        DaylightUIDB.general = { padFeatures = true }
        if opts.motion == false then DaylightUIDB.general.motion = false end
        HF.Reset()
        g.main = Fake.Install()
        Fake.GamePad()
        controller(opts.pad ~= false)
        _G.InputIconTextureState = { Normal = "normal" }
        _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key) return { normal = "glyph-" .. key } end }
        g.ret = HF.Reticle()
        g.tr, g.unit = HF.Tracker(g.main)
        g.editTr, g.edit = HF.EditFrame()
        -- What the game's frames hold before Daylight UI ever sees them.
        g.fields = {}
        local function snap(t) g.fields[t] = HF.Fields(t) end
        for _, t in ipairs({ g.ret, g.ret.SwingTimer, g.tr, g.unit, g.main, g.editTr, g.edit.PageUnit }) do snap(t) end
        for _, s in ipairs(g.tr.slots) do snap(s) end
        for _, def in ipairs(HF.RING) do snap(g.ret.SwingTimer[def[1]]) end
        g.callbacks, g.slots = g.tr.pageChangeCallbacks, g.tr.slots
    end })
    stub.RunTimers()
    g.timer = g.ret.SwingTimer
    return DUI, g
end

local function hudDone()
    done()
    _G.GamepadReticle, _G.GamepadActionBarEditFrame = nil, nil
    HF.Reset()
end

-- The motion kit's tweens for this long.
local function run(seconds)
    local d = DaylightUI.Motion.Driver()
    local left = seconds
    while left > 0 and d and d:GetScript("OnUpdate") do
        stub.RunOnUpdate(d, math.min(left, 1 / 120))
        left = left - 1 / 120
    end
end
local function tweening()
    local d = DaylightUI.Motion.Driver()
    return d ~= nil and d:GetScript("OnUpdate") ~= nil
end

-- One frame of the marks' holder, only when the client would run it: while it shows.
local function tick(tr, dt)
    local m = PH().Pips(tr)
    if m and m.holder:IsVisible() then stub.RunOnUpdate(m.holder, dt or 1 / 60) end
end

local function pip(tr, i) return PH().Pips(tr).pips[i].tex end
local function shownPips(tr)
    local n = 0
    for _, p in ipairs(PH().Pips(tr).pips) do if p.tex:IsShown() then n = n + 1 end end
    return n
end
local function leftOf(tex)
    local p = tex.__points[1]
    T.eq(p[1], "LEFT"); T.eq(p[3], "CENTER")
    return p[4]
end
local function alphaOf(tex) return select(4, tex:GetVertexColor()) end
local function colorOf(tex) local r, g, b = tex:GetVertexColor() return { r, g, b } end
-- What Style.PaintAccent gives a texture right now, to compare a pip against.
local function accentPaint()
    local ref = UIParent:CreateTexture()
    DaylightUI.Style.PaintAccent(ref, 1)
    return { ref.__vertex, ref.__gradient }
end
local function painted(tex) return { tex.__vertex, tex.__gradient } end
local function accent() local r, g, b = DaylightUI.Style.Accent() return { r, g, b } end

T.test("padhud: the swing ring's tip is the comet in the accent", function()
    local DUI, g = hud()
    local t = g.timer
    T.eq(PH().COMET, DUI.MEDIA .. "ui-swing-comet.png")
    T.eq(t.SpinnerTip:GetTexture(), PH().COMET, "the comet from login")
    T.isnil(t.SpinnerTip:GetAtlas(), "not the game's tip")
    T.deq({ t.SpinnerTip:GetTexCoord() }, { 0, 1, 0, 1 }, "the whole image, head at the top")
    T.rgb(colorOf(t.SpinnerTip), accent(), "in the accent")
    -- A swing: the game's animation runs as before and the comet stays.
    HF.Swing(g.ret, 2.6)
    T.truthy(t:IsShown(), "the game still shows the ring")
    T.eq(t.SpinnerTip:GetTexture(), PH().COMET)
    T.rgb(colorOf(t.SpinnerTip), accent())
    T.eq(t:GetWidth(), 26, "the game's size")
    T.truthy(t.FullCircleAnim:IsPlaying(), "the game's own turn carries it round")
    hudDone()
end)

T.test("padhud: the fill and glow art are gone and come back when switched off", function()
    local DUI, g = hud()
    local t = g.timer
    for _, key in ipairs(HF.FILL) do
        T.isnil(t[key]:GetTexture(), key .. " emptied"); T.isnil(t[key]:GetAtlas(), key .. " no atlas")
    end
    -- The game's animation sets the glow's alpha every swing: with no art it shows nothing anyway.
    HF.Swing(g.ret, 2)
    T.eq(t.LoadBarGlow:GetAlpha(), 1, "the game's alpha landed")
    T.isnil(t.LoadBarGlow:GetAtlas(), "and still nothing to see")
    DUI:Set("ActionBars", "padHud.enabled", false)
    for _, def in ipairs(HF.RING) do
        T.eq(t[def[1]]:GetAtlas(), def[3], def[1] .. " back at once")
    end
    T.deq({ t.SpinnerTip:GetTexCoord() }, { 0, 0, 0, 1, 1, 0, 1, 1 }, "the full tip's corners as they were")
    T.deq({ t.RightSideSpinnerTip:GetTexCoord() }, { 1, 0, 0, 1 }, "the right tip mirrored again")
    T.near(t.LeftSideSpinnerTip:GetRotation(), math.pi); T.near(t.RightSideSpinnerTip:GetRotation(), math.pi)
    T.rgb(colorOf(t.SpinnerTip), { 1, 1, 1 }, "the game's own color")
    -- And on again.
    DUI:Set("ActionBars", "padHud.enabled", true)
    T.eq(t.SpinnerTip:GetTexture(), PH().COMET)
    T.isnil(t.LoadBar:GetAtlas())
    -- The controller UI switched off gives the game's art back too.
    controller(false)
    stub.FireEvent("INPUT_DEVICE_INTERFACE_TRANSITION", 1, 0)
    T.eq(t.SpinnerTip:GetAtlas(), "gamepad-press&hold-spinnerTip")
    T.eq(t.LoadBar:GetAtlas(), "gamepad-press&hold-loadBar")
    hudDone()
end)

T.test("padhud: dual wield: both half tips are comets", function()
    local _, g = hud()
    local t = g.timer
    HF.DualWield(g.ret, true)
    T.falsy(t.SpinnerTip:IsShown(), "the game's full ring is put away")
    for _, key in ipairs({ "LeftSideSpinnerTip", "RightSideSpinnerTip" }) do
        T.truthy(t[key]:IsShown(), key .. " shown by the game")
        T.eq(t[key]:GetTexture(), PH().COMET, key)
        T.rgb(colorOf(t[key]), accent(), key .. " in the accent")
        T.near(t[key]:GetRotation(), math.pi, nil, key .. " keeps the game's half turn")
    end
    T.deq({ t.LeftSideSpinnerTip:GetTexCoord() }, { 0, 1, 0, 1 })
    T.deq({ t.RightSideSpinnerTip:GetTexCoord() }, { 1, 0, 0, 1 }, "mirrored like the game's, so its tail trails")
    HF.Swing(g.ret, 1.4, HF.OFF_HAND)
    T.truthy(t.LeftSideAnim:IsPlaying())
    HF.Swing(g.ret, 2.6, 1)
    T.truthy(t.RightSideAnim:IsPlaying())
    for _, key in ipairs({ "LeftSideLoadBar", "RightSideLoadBar", "LeftSideLoadBarGlow", "RightSideLoadBarGlow" }) do
        T.isnil(t[key]:GetAtlas(), key .. " emptied")
    end
    HF.DualWield(g.ret, false)
    T.eq(t.SpinnerTip:GetTexture(), PH().COMET)
    hudDone()
end)

T.test("padhud: a General accent change repaints it", function()
    local DUI, g = hud()
    local t = g.timer
    HF.HoldBoth(g.unit, true)
    tick(g.tr)
    local before = colorOf(t.SpinnerTip)
    DUI:Set("general", "accent", "custom")
    DUI:Set("general", "accentColor", { 0.1, 0.8, 0.3 })
    stub.RunTimers()
    local now = accent()
    T.truthy(math.abs(now[1] - before[1]) + math.abs(now[2] - before[2]) + math.abs(now[3] - before[3]) > 0.05,
        "the accent really changed")
    for _, key in ipairs(HF.TIPS) do T.rgb(colorOf(t[key]), now, key .. " repainted") end
    T.deq(painted(pip(g.tr, 1)), accentPaint(), "the current page's pill repainted")
    -- Switched off, a style change leaves the game's tip alone.
    DUI:Set("ActionBars", "padHud.enabled", false)
    DUI:Set("general", "accentColor", { 0.9, 0.2, 0.2 })
    stub.RunTimers()
    T.rgb(colorOf(t.SpinnerTip), { 1, 1, 1 })
    hudDone()
end)

T.test("padhud: a mouse player's and an old profile's ring and page marks stay the game's", function()
    for _, opts in ipairs({ { pad = false }, { ab = old() } }) do
        local _, g = hud(opts)
        for _, def in ipairs(HF.RING) do T.eq(g.timer[def[1]]:GetAtlas(), def[3], def[1]) end
        T.isnil(PH().Pips(g.tr), "no pips made")
        HF.HoldBoth(g.unit, true)
        for _, s in ipairs(g.tr.slots) do T.eq(s.NormalTexture and s.NormalTexture:GetAlpha() or s.text:GetAlpha(), 1) end
        hudDone()
    end
end)

T.test("padhud: a pip per page the game shows, the current one a wide accent pill", function()
    local _, g = hud()
    local tr, P = g.tr, PH().PIP
    T.falsy(PH().Pips(tr).holder:IsVisible(), "nothing until LB+RB")
    HF.HoldBoth(g.unit, true)
    tick(tr)
    T.eq(shownPips(tr), 3, "pages 1-3; no special page")
    T.falsy(pip(tr, 4):IsShown())
    T.eq(pip(tr, 1):GetWidth(), P.wide); T.eq(pip(tr, 1):GetHeight(), P.size)
    T.eq(pip(tr, 2):GetWidth(), P.size); T.eq(pip(tr, 2):GetHeight(), P.size)
    T.eq(pip(tr, 1):GetTexture(), DaylightUI.MEDIA .. "ui-pill.png")
    T.deq(painted(pip(tr, 1)), accentPaint(), "the current one in the accent")
    T.rgb(colorOf(pip(tr, 2)), DaylightUI.Style.INK.LABEL); T.near(alphaOf(pip(tr, 2)), P.rest)
    -- Centered on the tracker, gap 5: 24 + 6 + 6 + 2 gaps.
    local total = P.wide + 2 * P.size + 2 * P.gap
    T.near(leftOf(pip(tr, 1)), -total / 2)
    T.near(leftOf(pip(tr, 2)), -total / 2 + P.wide + P.gap)
    T.near(leftOf(pip(tr, 3)), -total / 2 + P.wide + P.size + 2 * P.gap)
    T.eq(PH().Pips(tr).holder:GetParent(), tr, "on the tracker, so it shows only with it")
    -- Page 2: its pip grows and page 1's shrinks, eased.
    HF.SetPage(g.unit, 2)
    tick(tr)
    run(0.04)
    local w = pip(tr, 2):GetWidth()
    T.truthy(w > P.size and w < P.wide, "still easing: " .. tostring(w))
    run(1)
    T.eq(pip(tr, 2):GetWidth(), P.wide); T.eq(pip(tr, 1):GetWidth(), P.size)
    T.deq(painted(pip(tr, 2)), accentPaint())
    T.rgb(colorOf(pip(tr, 1)), DaylightUI.Style.INK.LABEL)
    T.near(leftOf(pip(tr, 2)), -total / 2 + P.size + P.gap, nil, "the row laid out again")
    hudDone()
end)

T.test("padhud: a disabled page's pip is dim", function()
    local _, g = hud()
    local tr, P, INK = g.tr, PH().PIP, DaylightUI.Style.INK
    HF.HoldBoth(g.unit, true)
    tick(tr)
    -- Page 3 holds nothing: the game never drew it (its state never left Disabled).
    T.falsy(tr.slots[3].DisabledTexture:IsShown(), "the game shows no picture for it")
    T.truthy(pip(tr, 3):IsShown(), "a pip all the same: the slot is there")
    T.rgb(colorOf(pip(tr, 3)), INK.OFF); T.near(alphaOf(pip(tr, 3)), P.off)
    -- Something put on it, then taken off again.
    HF.Fill(g.unit, 3, true)
    tick(tr)
    T.rgb(colorOf(pip(tr, 3)), INK.LABEL); T.near(alphaOf(pip(tr, 3)), P.rest)
    HF.Fill(g.unit, 3, false)
    tick(tr)
    T.truthy(tr.slots[3].DisabledTexture:IsShown(), "drawn disabled by the game now")
    T.rgb(colorOf(pip(tr, 3)), INK.OFF); T.near(alphaOf(pip(tr, 3)), P.off)
    T.eq(pip(tr, 3):GetWidth(), P.size)
    hudDone()
end)

T.test("padhud: the special page gets a pip only while the game shows its slot", function()
    local _, g = hud()
    local tr, P = g.tr, PH().PIP
    HF.HoldBoth(g.unit, true)
    tick(tr)
    T.falsy(pip(tr, 4):IsShown())
    HF.Special(g.unit, true)
    tick(tr)
    T.eq(shownPips(tr), 4)
    local total = P.wide + 3 * P.size + 3 * P.gap
    T.near(leftOf(pip(tr, 1)), -total / 2, nil, "the row centered again")
    HF.SetPage(g.unit, 4)
    tick(tr)
    run(1)
    T.eq(pip(tr, 4):GetWidth(), P.wide, "the special page current")
    T.deq(painted(pip(tr, 4)), accentPaint())
    -- The possess bar goes while on it: the game hides the slot and goes back to page 1.
    HF.Special(g.unit, false)
    tick(tr)
    run(1)
    T.falsy(pip(tr, 4):IsShown())
    T.eq(shownPips(tr), 3)
    T.eq(pip(tr, 1):GetWidth(), P.wide)
    T.near(leftOf(pip(tr, 1)), -(P.wide + 2 * P.size + 2 * P.gap) / 2)
    -- Let go of LB+RB with it up: the game hides the slot on the next hold if it's gone.
    HF.Special(g.unit, true)
    HF.HoldBoth(g.unit, false)
    HF.Special(g.unit, false)
    stub.now = (stub.now or 0) + 1    -- the action bar world reads its clock from here
    HF.HoldBoth(g.unit, true)
    tick(tr)
    T.falsy(pip(tr, 4):IsShown())
    hudDone()
end)

T.test("padhud: the game's numbers are unseen", function()
    local DUI, g = hud()
    local tr = g.tr
    local function art(fn)
        for _, s in ipairs(tr.slots) do
            for _, key in ipairs(PH().SLOT_ART) do if s[key] then fn(s[key], key) end end
        end
    end
    art(function(r, key) T.eq(r:GetAlpha(), 0, key) end)
    HF.HoldBoth(g.unit, true)
    HF.Special(g.unit, true)
    HF.SetPage(g.unit, 2)
    HF.SetPage(g.unit, 4)
    HF.Fill(g.unit, 3, true)
    tick(tr)
    T.truthy(tr.slots[4].ActiveHighlight:IsShown(), "the game drew its pieces")
    art(function(r, key) T.eq(r:GetAlpha(), 0, key .. " still unseen") end)
    -- Off: the game's numbers back at once, the pips gone.
    DUI:Set("ActionBars", "padHud.enabled", false)
    art(function(r, key) T.eq(r:GetAlpha(), 1, key .. " back") end)
    T.falsy(PH().Pips(tr).holder:IsShown())
    -- The Edit Action Bar's tracker too, which always shows while that window is open.
    local et = g.editTr
    DUI:Set("ActionBars", "padHud.enabled", true)
    g.edit:Show()
    tick(et)
    T.eq(shownPips(et), 3)
    T.eq(et.slots[1].SelectedTexture:GetAlpha(), 0)
    T.eq(pip(et, 1):GetWidth(), PH().PIP.wide)
    DUI:Set("ActionBars", "padHud.enabled", false)
    T.eq(et.slots[1].SelectedTexture:GetAlpha(), 1)
    hudDone()
end)

T.test("padhud: nothing runs while LB+RB isn't held", function()
    local _, g = hud()
    local tr = g.tr
    local tickers = #stub.tickers
    local m = PH().Pips(tr)
    T.falsy(tr:IsShown()); T.falsy(m.holder:IsVisible(), "the holder is unseen with the marks")
    T.isnil(m.holder:GetScript("OnShow"), "no script that would run inside the game's show")
    T.isnil(m.holder:GetScript("OnHide"))
    T.truthy(m.holder:GetScript("OnUpdate"), "the one look, run only while it shows")
    -- A swing starts nothing of Daylight UI's either.
    HF.Swing(g.ret, 2)
    T.isnil(g.timer:GetScript("OnUpdate"))
    T.eq(#stub.tickers, tickers, "no ticker")
    -- Held, then let go mid-change.
    HF.HoldBoth(g.unit, true)
    tick(tr)
    HF.SetPage(g.unit, 2)
    HF.HoldBoth(g.unit, false)
    T.falsy(m.holder:IsVisible())
    -- A page changed while the marks are away shows at once on the next hold.
    run(1)
    stub.now = (stub.now or 0) + 1    -- the action bar world reads its clock from here
    HF.SetPage(g.unit, 3)
    HF.HoldBoth(g.unit, true)
    tick(tr)
    T.eq(pip(tr, 3):GetWidth(), PH().PIP.wide, "snapped, not eased from an old look")
    T.eq(pip(tr, 2):GetWidth(), PH().PIP.size)
    hudDone()
end)

T.test("padhud: no field or callback was added to the game's tracker", function()
    local DUI, g = hud()
    stub.EnterCombat()
    local errors = #stub.errors
    HF.HoldBoth(g.unit, true)
    tick(g.tr)
    HF.Special(g.unit, true)
    HF.SetPage(g.unit, 2); tick(g.tr)
    HF.SetPage(g.unit, 4); tick(g.tr)
    HF.Fill(g.unit, 3, true); tick(g.tr)
    HF.Swing(g.ret, 2)
    HF.DualWield(g.ret, true)
    HF.Swing(g.ret, 1.3, HF.OFF_HAND)
    g.edit:Show(); tick(g.editTr)
    run(1)
    stub.LeaveCombat()
    stub.RunTimers()
    DUI:Set("ActionBars", "padHud.enabled", false)
    DUI:Set("ActionBars", "padHud.enabled", true)
    HF.HoldBoth(g.unit, false)
    T.eq(#stub.errors, errors, "no error in a fight: " .. table.concat(stub.errors, " | "))
    for t, before in pairs(g.fields) do
        local changed = HF.Changed(t, before)
        -- The game's own writes, made by the fake as the game makes them.
        local own = { currentPage = true, currentState = true, hasOffHand = true, isPlaying = true }
        local ours = {}
        for _, k in ipairs(changed) do if not own[k] then ours[#ours + 1] = k end end
        T.eq(table.concat(ours, ", "), "", "fields changed on a game frame")
    end
    T.eq(g.tr.pageChangeCallbacks, g.callbacks, "the same callback list")
    T.eq(#g.tr.pageChangeCallbacks, 0, "and nothing in it")
    T.eq(g.tr.slots, g.slots); T.eq(#g.tr.slots, HF.PAGES)
    T.isnil(g.tr.tempCurrentPage); T.isnil(g.unit.changingPageClickedDirButton)
    hudDone()
end)

T.test("padhud: motion off snaps", function()
    local _, g = hud({ motion = false })
    local tr, P = g.tr, PH().PIP
    HF.HoldBoth(g.unit, true)
    tick(tr)
    HF.SetPage(g.unit, 2)
    tick(tr)
    T.falsy(tweening(), "nothing eases")
    T.eq(pip(tr, 2):GetWidth(), P.wide, "at once")
    T.eq(pip(tr, 1):GetWidth(), P.size)
    T.near(leftOf(pip(tr, 2)), -(P.wide + 2 * P.size + 2 * P.gap) / 2 + P.size + P.gap)
    hudDone()
end)

T.test("padhud: the panel behind the game's controller pop-ups is on in a new profile, off in one from before it", function()
    local DUI = setup()
    T.eq(DUI:Get("ActionBars", "padHud.panels"), true, "a new profile has it")
    local up = AB()
    local steps = #up.BARS_UPGRADE
    -- A profile from before the switch: its pop-ups stay as they were.
    local p = { modules = { ActionBars = { barsUpgrade = 4 } } }
    up.UpgradeBars(p)
    T.eq(p.modules.ActionBars.padHud.panels, false, "pinned off")
    T.eq(p.modules.ActionBars.barsUpgrade, steps)
    -- One already switched on keeps it.
    p = { modules = { ActionBars = { barsUpgrade = 4, padHud = { panels = true } } } }
    up.UpgradeBars(p)
    T.eq(p.modules.ActionBars.padHud.panels, true)
    -- A brand new profile never gets the step.
    p = { modules = {} }
    up.UpgradeBars(p)
    T.isnil(p.modules.ActionBars.padHud, "left to the default (on)")
    done()
end)
