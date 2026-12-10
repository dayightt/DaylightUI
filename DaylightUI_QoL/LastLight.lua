-- Last light. When you die a warm shade closes in around your character, a soft
-- pool of light breathes there, motes drift up and the bars and unit frames fade
-- out (Fade.Hush, alpha only). Coming back to life opens it again with a ring of
-- light. A short title plays at the fall and at the return.
--
-- The game's own Release Spirit, corpse and resurrect pop-ups are left alone: the
-- shade sits at BACKGROUND strata and takes no clicks, so it darkens the world,
-- never the UI over it.
--
-- In a group or an instance the light only half closes and nothing fades, so a
-- raid can still see its frames. A ghost gets that open light too: at full
-- strength the screen is almost black and you couldn't see to run back.
--
-- One frame, its OnUpdate only runs while it's shown, and it hides when you're alive.

local _, ns = ...
local DUI = DaylightUI
local secret = DUI.IsSecret
local L = DUI.L
local Motion = DUI.Motion

local LastLight = {
    -- The shade: warm near-black, its rim this dark.
    SHADE = { 0.086, 0.043, 0.020 },
    RIM = 0.75,
    BELOW = 0.08,       -- the light's middle sits this share of the screen's height under its middle
    OPEN = 0.90,        -- the art's radius at level 0, a share of the screen's width
    TIGHT = 0.42,       -- and at level 1 (dead)
    BREATHE = 2,        -- px either way the edge breathes while dead
    -- The light version: a group, an instance, or a ghost running back (faint
    -- and still then: no motes, no breathing, the pool dimmed with the shade).
    LIGHT_LEVEL = 0.25,
    LIGHT_RIM = 0.3,
    -- The pool of light round you.
    POOL = { 1, 0.75, 0.47 },
    POOL_SIZE = 0.22,   -- its radius, a share of the width
    POOL_ALPHA = 0.14,
    FLASH = 0.5,        -- the pool's alpha at the return's halfway flash
    -- Motes drifting up.
    MOTES = 26,
    MOTE = { 1, 0.85, 0.63 },
    MOTE_SPREAD = 0.19, -- born within this share of the width either side of the middle
    MOTE_RISE = 0.63,   -- and rising this share of the height
    MOTE_FROM = 0.12,   -- they start this share of the height under the light's middle
    MOTE_ALPHA = 0.55,
    MOTE_START = 0.5,   -- s after dying before the first one
    RATE = 2,           -- a second
    SWAY = 10,          -- px
    -- The ring that opens the screen again.
    RING = 0.62,        -- its final radius, a share of the width
    RING_AT = 0.86,     -- where the ring sits in its art (scene-ring.png), in the player's accent
    -- Times, s.
    FALL = 2.0,
    RETURN = 1.8,
    SETTLE = 1.2,       -- a ghost's light easing open, or the light changing while dead
    T1_IN = 0.9, T1_FADE = 1.0, T1_OUT = 3.5,
    T2_IN = 0.4, T2_FADE = 0.7, T2_HOLD = 2.0,
    PREVIEW_HOLD = 6,   -- the preview's return comes this long after its fall
    -- The titles: the level-up's sizes.
    LABEL = 13, NAME = 36, LINE = 2, LINE_WIDTH = 260,
    TITLE_Y = 0.12,     -- the titles sit this share of the height over the middle, clear of the game's pop-up
    HUSH = { "ActionBars.", "UnitFrames.", "Buffs." },
    MOVER = "qol.lastlight",
    TEST_PART = "lastlight",
    VIGNETTE = DUI.MEDIA .. "scene-vignette.png",
    RING_ART = DUI.MEDIA .. "scene-ring.png",
    GLOW = DUI.MEDIA .. "char-glow.png",
}
LastLight.Random = math.random   -- tests fix it
ns.LastLight = LastLight
ns.features[#ns.features + 1] = LastLight

local mod, f, holder, t, wired
LastLight.state = "alive"   -- alive | dead
-- The light now: level 0 (open) to 1 (closed round you), dark = the rim's alpha.
LastLight.light = { level = 0, dark = 0 }
local light = LastLight.light
local ease = { from = { 0, 0 }, to = { 0, 0 }, t = 0, dur = 0 }
local clock, spawnDebt = 0, 0
local diedAt, backAt        -- clock at the fall and the return
local titleKind             -- "fall" | "back" | "sample" | nil
local titleAt               -- clock the title's beat started
local preview, run = false, 0
local hushed = false
local stir = 1              -- how much the light breathes: eases to 0 while a ghost runs back
local ghost = false

local function enabled() return mod ~= nil and mod.db ~= nil and mod.db.lastLight == true end

-- A yes/no from the game, or nil when it can't be read (secret or refused).
local function ask(fn)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, "player")
    if not ok or secret(v) then return nil end
    return v == true
end

-- In a group or inside an instance: the light version, no hush.
local function shared()
    if type(IsInGroup) == "function" and IsInGroup() == true then return true end
    if type(IsInInstance) == "function" then
        local inside = IsInInstance()
        if inside == true then return true end
    end
    return false
end

-- A battleground or arena: no titles over the fight.
local function pvp()
    if type(IsInInstance) ~= "function" then return false end
    local _, kind = IsInInstance()
    return kind == "pvp" or kind == "arena"
end

----------------------------------------------------------------------------
-- The picture
----------------------------------------------------------------------------

local function smooth(p) return 0.5 - 0.5 * math.cos(math.pi * p) end

local function glow(parent, layer, sub)
    local x = parent:CreateTexture(nil, layer, nil, sub)
    x:SetTexture(DUI.Art(LastLight.GLOW))
    x:SetBlendMode("ADD")
    return x
end

local step

local function build()
    if f then return f end
    local S = LastLight.SHADE
    f = CreateFrame("Frame", "DaylightUILastLight", UIParent)
    f:SetAllPoints(UIParent)
    f:SetFrameStrata("BACKGROUND")
    f:SetFrameLevel(0)
    f:EnableMouse(false)
    f:Hide()
    f.vignette = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    f.vignette:SetTexture(DUI.Art(LastLight.VIGNETTE))
    DUI.Palette.Paint(f.vignette, "SetVertexColor", S, 1)
    -- The round art's square ends inside the screen while dead: plain shade fills the rest.
    f.sides = {}
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
        local x = f:CreateTexture(nil, "BACKGROUND", nil, 0)
        DUI.Palette.Paint(x, "SetColorTexture", S, 1)
        x:Hide()
        f.sides[side] = x
    end
    f.pool = glow(f, "BACKGROUND", 1)
    DUI.Palette.Paint(f.pool, "SetVertexColor", LastLight.POOL, 1)
    f.pool:SetAlpha(0)
    f.motes = {}
    for i = 1, LastLight.MOTES do
        local x = glow(f, "ARTWORK", 0)
        DUI.Palette.Paint(x, "SetVertexColor", LastLight.MOTE, 1)
        x:Hide()
        f.motes[i] = { tex = x }
    end
    f.ring = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.ring:SetTexture(DUI.Art(LastLight.RING_ART))
    f.ring:SetBlendMode("ADD")
    f.ring:Hide()
    f:SetScript("OnUpdate", function(_, dt) step(dt) end)
    return f
end

-- The titles: a holder for the unlock handle, the title drifting inside it.
local function buildTitle()
    if t then return t end
    local Style = DUI.Style
    holder = CreateFrame("Frame", "DaylightUILastLightHolder", UIParent)
    holder:SetSize(LastLight.LINE_WIDTH + 140, LastLight.NAME + 40)
    holder:EnableMouse(false)
    t = CreateFrame("Frame", "DaylightUILastLightTitle", holder)
    t:SetAllPoints(holder)
    t:SetFrameStrata("HIGH")
    t:EnableMouse(false)
    t:Hide()
    -- The top of the screen is free again: a held zone or reputation banner plays.
    t:SetScript("OnHide", function()
        if ns.ZoneTitle then ns.ZoneTitle.Resume() end
        if ns.RepBanner then ns.RepBanner.Resume() end
    end)
    t.name = Style.Text(t, LastLight.NAME, "CENTER")
    t.name:SetPoint("CENTER", t, "CENTER", 0, 0)
    t.label = Style.Text(t, LastLight.LABEL, "CENTER")
    t.label:SetPoint("BOTTOM", t.name, "TOP", 0, 6)
    -- The line under the name: two halves from the middle out, gone at the ends.
    t.line = {}
    t.line.left = t:CreateTexture(nil, "ARTWORK")
    t.line.left:SetColorTexture(1, 1, 1, 1)
    t.line.left:SetPoint("RIGHT", t, "CENTER", 0, -LastLight.NAME / 2 - 8)
    t.line.right = t:CreateTexture(nil, "ARTWORK")
    t.line.right:SetColorTexture(1, 1, 1, 1)
    t.line.right:SetPoint("LEFT", t, "CENTER", 0, -LastLight.NAME / 2 - 8)
    t.line.left:SetHeight(LastLight.LINE)
    t.line.right:SetHeight(LastLight.LINE)
    DUI.Movers.Register(holder, LastLight.MOVER, "Death titles", function()
        return { "CENTER", nil, "CENTER", 0, (UIParent:GetHeight() or 768) * LastLight.TITLE_Y }
    end, { active = enabled })
    return t
end

local function spreadLine(p)
    local w = math.max(1, LastLight.LINE_WIDTH * p)
    t.line.left:SetWidth(w / 2)
    t.line.right:SetWidth(w / 2)
end

-- Words and colors, read at paint time (the accent can change any time).
local function paintTitle(kind)
    local Style = DUI.Style
    local label, name
    if kind == "back" then
        label, name = L["Back on your feet"], L["Welcome back"]
    else
        label, name = L["You have fallen"], L["Rest a moment"]
    end
    Style.PaintAccentText(t.label, Style.Upper(label))
    t.name:SetText(name)
    Style.InkText(t.name, "VALUE")
    local r1, g1, b1 = Style.SplashAt(0)
    local rm, gm, bm = Style.SplashAt(0.5)
    local r2, g2, b2 = Style.SplashAt(1)
    t.line.left:SetGradient("HORIZONTAL", CreateColor(r1, g1, b1, 0), CreateColor(rm, gm, bm, 1))
    t.line.right:SetGradient("HORIZONTAL", CreateColor(rm, gm, bm, 1), CreateColor(r2, g2, b2, 0))
end

local function hideTitle()
    titleKind, titleAt = nil, nil
    if t and t:IsShown() then t:Hide() end
end

local function startTitle(kind)
    if pvp() and kind ~= "sample" then return hideTitle() end
    buildTitle()
    -- A level-up has the screen: no death title over it.
    if kind ~= "sample" and ns.LevelUp and ns.LevelUp.Showing() then return hideTitle() end
    titleKind, titleAt = kind, clock
    paintTitle(kind)
    t:SetAlpha(0)
    spreadLine(0)
end

-- A title's alpha and line at a time into its beat (nil = gone).
local function titleAt_(kind, s)
    local A = LastLight
    local inAt, fade, outAt
    if kind == "fall" then
        inAt, fade, outAt = A.T1_IN, A.T1_FADE, A.T1_OUT
    else
        inAt, fade, outAt = A.T2_IN, A.T2_FADE, A.T2_HOLD
    end
    if s < inAt then return 0, 0 end
    if s >= outAt + fade then return nil end
    if not Motion.On() then return (s < outAt) and 1 or nil, 1 end
    local a = math.min(1, (s - inAt) / fade)
    if s > outAt then a = math.min(a, 1 - (s - outAt) / fade) end
    return a, smooth(math.min(1, (s - inAt) / fade))
end

local function stepTitle()
    if not titleKind or titleKind == "sample" then return end
    local a, line = titleAt_(titleKind, clock - titleAt)
    if a == nil then return hideTitle() end
    if a > 0 and not t:IsShown() then t:Show() end
    t:SetAlpha(a)
    spreadLine(line)
end

-- The shade at the current level, plus the breathing edge.
local function paintShade(breath)
    local A = LastLight
    local W = UIParent:GetWidth() or 1024
    local H = UIParent:GetHeight() or 768
    local r = W * (A.OPEN - (A.OPEN - A.TIGHT) * light.level) + breath
    local below = H * A.BELOW
    local a = light.dark
    f.vignette:ClearAllPoints()
    f.vignette:SetPoint("CENTER", f, "CENTER", 0, -below)
    f.vignette:SetSize(r * 2, r * 2)
    f.vignette:SetAlpha(a)
    -- What the art doesn't reach: the top and bottom the full width, the sides between them.
    local topH = math.max(0, H / 2 + below - r)
    local botH = math.max(0, H / 2 - below - r)
    local sideW = math.max(0, W / 2 - r)
    local midH = math.max(0, H - topH - botH)
    local s = f.sides
    s.top:ClearAllPoints()
    s.top:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    s.top:SetSize(W, topH)
    s.bottom:ClearAllPoints()
    s.bottom:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    s.bottom:SetSize(W, botH)
    s.left:ClearAllPoints()
    s.left:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -topH)
    s.left:SetSize(sideW, midH)
    s.right:ClearAllPoints()
    s.right:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -topH)
    s.right:SetSize(sideW, midH)
    s.top:SetShown(topH >= 1 and a > 0)
    s.bottom:SetShown(botH >= 1 and a > 0)
    s.left:SetShown(sideW >= 1 and midH >= 1 and a > 0)
    s.right:SetShown(sideW >= 1 and midH >= 1 and a > 0)
    for _, x in pairs(s) do x:SetAlpha(a) end
    f.w, f.h, f.below = W, H, below
end

-- A mote, born near the middle, low in the pool.
local function spawn()
    local R = LastLight.Random
    for _, m in ipairs(f.motes) do
        if not m.tex:IsShown() then
            local spread = f.w * LastLight.MOTE_SPREAD
            m.x = f.w / 2 + spread * ((R() + R()) - 1)   -- most near the middle
            m.y = f.h / 2 - f.below - f.h * LastLight.MOTE_FROM * R()
            m.rise = f.h * LastLight.MOTE_RISE
            m.life = 4 + R() * 4
            m.age = 0
            m.size = 2 + R() * 4
            m.sway, m.phase = 0.6 + R() * 1.2, R() * 6.28
            m.tex:SetSize(m.size, m.size)
            m.tex:SetAlpha(0)
            m.tex:Show()
            return
        end
    end
end

local function stepMotes(dt, presence)
    for _, m in ipairs(f.motes) do
        if m.tex:IsShown() then
            m.age = m.age + dt
            if m.age >= m.life then
                m.tex:Hide()
            else
                local p = m.age / m.life
                local x = m.x + math.sin(m.age * m.sway + m.phase) * LastLight.SWAY
                m.tex:ClearAllPoints()
                m.tex:SetPoint("CENTER", f, "BOTTOMLEFT", x, m.y + m.rise * p)
                m.tex:SetAlpha(LastLight.MOTE_ALPHA * math.sin(math.pi * p) * presence)
            end
        end
    end
end

local function anyMote()
    for _, m in ipairs(f.motes) do if m.tex:IsShown() then return true end end
    return false
end

-- The ring: grows out from the middle as it fades, the pool flashing halfway.
local function stepRing()
    if not backAt or not f.ring:IsShown() then return 0 end
    local p = (clock - backAt) / LastLight.RETURN
    if p >= 1 then
        f.ring:Hide()
        return 0
    end
    local R = f.w * LastLight.RING * smooth(p) / LastLight.RING_AT
    f.ring:ClearAllPoints()
    f.ring:SetPoint("CENTER", f, "CENTER", 0, -f.below)
    f.ring:SetSize(math.max(1, R * 2), math.max(1, R * 2))
    f.ring:SetAlpha(1 - smooth(p))
    -- The flash: up and back down around the halfway point.
    local k = (p - 0.25) / 0.5
    if k <= 0 or k >= 1 then return 0 end
    return LastLight.FLASH * math.sin(math.pi * k)
end

local function easeTo(level, dark, dur)
    if not Motion.On() or dur <= 0 then
        light.level, light.dark = level, dark
        ease.from[1], ease.from[2] = level, dark
        ease.to[1], ease.to[2] = level, dark
        ease.t, ease.dur = 0, 0
        return
    end
    ease.from[1], ease.from[2] = light.level, light.dark
    ease.to[1], ease.to[2] = level, dark
    ease.t, ease.dur = 0, dur
end

local function hideAll()
    if not f then return end
    for _, m in ipairs(f.motes) do m.tex:Hide() end
    f.ring:Hide()
    f.pool:SetAlpha(0)
    light.level, light.dark = 0, 0
    easeTo(0, 0, 0)
    backAt, diedAt = nil, nil
    f:Hide()
end

step = function(dt)
    clock = clock + dt
    if ease.dur > 0 and (light.level ~= ease.to[1] or light.dark ~= ease.to[2]) then
        ease.t = ease.t + dt
        local p = math.min(1, ease.t / ease.dur)
        local k = smooth(p)
        light.level = p >= 1 and ease.to[1] or ease.from[1] + (ease.to[1] - ease.from[1]) * k
        light.dark = p >= 1 and ease.to[2] or ease.from[2] + (ease.to[2] - ease.from[2]) * k
    end
    local moving = Motion.On()
    local dead = LastLight.state == "dead"
    -- Breathing: three slow waves never in step, so it never pulses.
    local breath, glowK = 0, 1
    local still = ghost
    stir = still and math.max(0, stir - dt / LastLight.SETTLE) or math.min(1, stir + dt / LastLight.SETTLE)
    if moving and dead and stir > 0 then
        breath = stir * LastLight.BREATHE * (0.55 * math.sin(clock * 0.83) + 0.3 * math.sin(clock * 1.37 + 1.1) + 0.15 * math.sin(clock * 2.21 + 2.3))
        glowK = 1 + stir * (0.04 * math.sin(clock * 1.07 + 0.6) + 0.025 * math.sin(clock * 1.71 + 2.9) + 0.015 * math.sin(clock * 0.53))
    end
    paintShade(breath)
    -- The pool and motes follow the shade's darkness: faint shade, faint glow.
    local presence = math.min(1, light.dark / LastLight.RIM)
    local flash = 0
    if moving then
        if dead and not still and clock - (diedAt or clock) >= LastLight.MOTE_START then
            spawnDebt = spawnDebt + LastLight.RATE * dt
            while spawnDebt >= 1 do
                spawnDebt = spawnDebt - 1
                spawn()
            end
        end
        stepMotes(dt, math.max(presence, dead and 0 or 1))
        flash = stepRing()
    end
    local W = f.w
    f.pool:ClearAllPoints()
    f.pool:SetPoint("CENTER", f, "CENTER", 0, -f.below)
    f.pool:SetSize(W * LastLight.POOL_SIZE * 2, W * LastLight.POOL_SIZE * 2)
    f.pool:SetAlpha(math.max(LastLight.POOL_ALPHA * presence * glowK, flash))
    stepTitle()
    if not dead and light.level == 0 and light.dark == 0 and not f.ring:IsShown()
        and not anyMote() and not titleKind then
        hideAll()
    end
end

----------------------------------------------------------------------------
-- The beats
----------------------------------------------------------------------------

-- Where the light goes while dead: closed round you, or the light version.
local function target()
    if ghost or shared() then return LastLight.LIGHT_LEVEL, LastLight.LIGHT_RIM end
    return 1, LastLight.RIM
end

local function setHush(on, snap)
    if on and not hushed then
        hushed = true
        DUI.Fade.Hush("lastlight", LastLight.HUSH, snap)
    elseif not on and hushed then
        hushed = false
        DUI.Fade.Unhush("lastlight", snap)
    end
end

local function showFrame()
    build()
    if not f:IsShown() then
        clock, spawnDebt = 0, 0
        f:Show()
    end
end

-- You died (quiet: a reload or loading screen, the scene shows settled).
function LastLight.Fall(isPreview, quiet)
    showFrame()
    run = run + 1
    preview = isPreview == true
    LastLight.state = "dead"
    diedAt, backAt = clock, nil
    stir = ghost and 0 or 1
    f.ring:Hide()
    local level, dark = target()
    easeTo(level, dark, quiet and 0 or LastLight.FALL)
    setHush(not shared() or preview, quiet)
    if quiet then
        diedAt = clock - LastLight.MOTE_START
        hideTitle()
    else
        startTitle("fall")
    end
    step(0)
end

-- Back to life (snap: at once, no ring or title).
function LastLight.Return(snap)
    if LastLight.state ~= "dead" then return end
    run = run + 1
    preview = false
    LastLight.state = "alive"
    setHush(false, snap)
    if not f then return end
    if snap then
        hideTitle()
        return hideAll()
    end
    backAt = clock
    easeTo(0, 0, LastLight.RETURN)
    if Motion.On() then
        -- The accent, read now: the player can change it any time.
        DUI.Style.PaintAccent(f.ring, 1)
        f.ring:Show()
        stepRing()
    end
    startTitle("back")
    step(0)
end

-- Up on screen (the zone title and reputation banner wait for it).
function LastLight.Showing()
    return t ~= nil and t:IsShown() and titleKind ~= nil and titleKind ~= "sample"
end

-- A level-up takes the screen: the title steps aside, the light stays.
function LastLight.StopTitle()
    if titleKind ~= "sample" then hideTitle() end
end

-- A look at whether you're dead; quiet = login, reload or loading screen.
function LastLight.Check(quiet)
    if preview then return end
    if not enabled() then return LastLight.Return(true) end
    local dead = ask(UnitIsDeadOrGhost)
    if dead == nil then return end
    local isGhost = ask(UnitIsGhost)
    local feign = ask(UnitIsFeignDeath)
    if feign then dead = false end
    if dead then
        ghost = isGhost == true
        if LastLight.state ~= "dead" then
            LastLight.Fall(false, quiet)
        else
            -- Released, a loading screen, joined a group: ease to the new light.
            local level, dark = target()
            if level ~= ease.to[1] or dark ~= ease.to[2] then
                easeTo(level, dark, quiet and 0 or LastLight.SETTLE)
            end
            setHush(not shared(), quiet)
        end
    else
        ghost = false
        LastLight.Return(quiet)
    end
end

function LastLight.Preview()
    if LastLight.state == "dead" and not preview then return end
    LastLight.Fall(true)
    local id = run
    C_Timer.After(LastLight.PREVIEW_HOLD, function()
        if id == run and preview then LastLight.Return() end
    end)
end

-- The title standing still as a sample in unlock or test mode, so a player can
-- see and place it.
local function sampleWanted()
    if not enabled() then return false end
    if DUI.testMode and DUI.TestPartShown(LastLight.TEST_PART) then return true end
    return DUI.Movers ~= nil and DUI.Movers.unlocked == true
end

function LastLight.UpdateSample()
    if sampleWanted() then
        if titleKind and titleKind ~= "sample" then return end
        buildTitle()
        titleKind, titleAt = "sample", clock
        paintTitle("fall")
        spreadLine(1)
        t:SetAlpha(1)
        t:Show()
    elseif titleKind == "sample" then
        hideTitle()
    end
end

local function wire()
    if wired then return end
    wired = true
    for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
        DUI.RegisterEvent(event, function() LastLight.Check() end)
    end
    DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function() LastLight.Check(true) end)
    DUI.RegisterCommand("lastlight", LastLight.Preview, L["/dui lastlight - preview the death and return scene"])
    DUI.RegisterTestPart(LastLight.TEST_PART, "Death titles", 98, enabled)
    DUI.On("TestModeChanged", LastLight.UpdateSample)
    DUI.On("TestPartChanged", function(key) if key == LastLight.TEST_PART then LastLight.UpdateSample() end end)
    DUI.On("UnlockChanged", LastLight.UpdateSample)
end

function LastLight.Enable(m)
    mod = m
    wire()
    -- The unlock handle needs the holder from the start.
    buildTitle()
    LastLight.Check(true)
end

function LastLight.Refresh(m)
    mod = m
    if not enabled() then
        preview = false
        LastLight.Return(true)
        if titleKind == "sample" then hideTitle() end
    else
        LastLight.Check(true)
    end
end
