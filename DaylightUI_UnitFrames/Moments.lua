-- Short light effects on the unit frames for moments a player notices:
-- - combat starting: a light runs along the top edge of each frame and tile
--   in turn (your portrait ring already fills red)
-- - combat ending: the same, slower and warmer
-- - your target or focus dying: a soft ash-colored breath rises off the frame
--   and fades, and DEAD fades in instead of snapping
-- - a ready check: a tile that answers ready shines once in the good color,
--   and when everyone is ready one light ripples across all of them
-- Only lights of its own, on a small frame over each body. Nothing protected
-- moves and nothing a fight needs waits for them. Motion off disables all of it.

local _, ns = ...
local DUI = DaylightUI
local isSecret = DUI.IsSecret
local Motion = DUI.Motion
local Style = DUI.Style
local Pixel = DUI.Pixel

local Moments = {}
ns.Moments = Moments

Moments.FILE = DUI.MEDIA .. "glow.png"
Moments.BAND = 0.4          -- the light's width, as a share of the frame's
Moments.STEP = 0.035        -- seconds between one frame's light and the next
Moments.STEPS_MAX = 0.5     -- the whole ripple always starts within this (a 40-player raid)
Moments.PULL = { dur = 0.5, alpha = 0.9 }               -- a fight starting
Moments.CALM = { dur = 0.9, alpha = 0.55 }              -- combat ending: slower, softer
Moments.READY = { dur = 0.6, alpha = 0.35 }             -- one tile answering ready
Moments.ALL_READY = { dur = 0.6, alpha = 0.5 }          -- everyone ready
Moments.BREATH = 0.9        -- seconds the last breath takes to rise and fade
Moments.BREATH_RISE = 10    -- px it rises
Moments.BREATH_ALPHA = 0.45

-- A small frame over the body holding a light, made on first use (or ahead,
-- Moments.Prepare).
-- "edge" is a thin strip along the top, "body" covers the whole frame.
local function holder(f, kind)
    f.moments = f.moments or {}
    local h = f.moments[kind]
    if h then
        -- Made ahead of the first fight (Moments.Prepare), so the frame's level
        -- is read again here, where it was first read when lights were made on use.
        if h.level ~= f:GetFrameLevel() then
            h.level = f:GetFrameLevel()
            h:SetFrameLevel(h.level + 8)
        end
        return h
    end
    h = CreateFrame("Frame", nil, f)
    h.level = f:GetFrameLevel()
    h:SetFrameLevel(h.level + 8)
    if kind == "edge" then
        h:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        h:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
        h:SetHeight(1)
    else
        h:SetAllPoints(f)
    end
    local t = h:CreateTexture(nil, "OVERLAY")
    t:SetTexture(DUI.Art(Moments.FILE))
    t:SetBlendMode("ADD")
    t:Hide()
    h.light = t
    f.moments[kind] = h
    return h
end

-- One light across one frame. look: { dur, alpha }; color: { r, g, b }.
local function sweep(f, kind, look, color)
    local h = holder(f, kind)
    local w, H = f:GetWidth() or 0, f:GetHeight() or 0
    if w <= 0 then return end
    local t = h.light
    t:SetHeight(kind == "edge" and Pixel.Px(f, 3) or H * 1.2)
    Motion.Sweep(t, h, { width = w * Moments.BAND, dur = look.dur, alpha = look.alpha, color = color,
        inset = w * Moments.BAND * 0.25 })
end

-- Frames that can take a light now: Daylight UI's, shown, and not samples.
local function live(f)
    return f and not f.test and f:IsVisible()
end

-- Every shown frame in order: you, target, focus, pet, target of target,
-- then the group's tiles.
local ORDER = { "player", "target", "focus", "pet", "targettarget", "focustarget", "pettarget" }
local list = {}
local function frames()
    wipe(list)
    for _, u in ipairs(ORDER) do
        local f = ns.frames[u]
        if live(f) then list[#list + 1] = f end
    end
    for _, b in ns.Group.Buttons() do
        if live(b) then list[#list + 1] = b end
    end
    return list
end

-- A ripple's lights all run on one tween of the shared motion driver. A pull
-- lights every frame and tile, and one timer and one tween per light made a
-- burst of work (and garbage) on the first frame of every fight. Each light
-- still starts after its own wait and moves exactly as Motion.Sweep moves one
-- (the tween's ease-out over its own time, counted from the frame it started),
-- and a later light on the same texture takes over from the one before, as a
-- tween on that texture would.
local owner = setmetatable({}, { __mode = "k" })   -- light texture -> the ripple moving it
local spare = {}                                     -- finished ripples, to reuse
Moments.RIPPLE_SPARE = 0.25  -- seconds the ripple's tween runs past its last light's end, for late frames

-- Where a light is at eased progress e, as Motion.Sweep's step puts it.
local function place(R, i, e)
    local tex, over, inset = R.tex[i], R.over[i], R.inset[i]
    local w = over:GetWidth() or 0
    -- A frame sized by a secret has a width that can't be measured: the light
    -- just isn't shown.
    if isSecret(w) then
        tex:Hide()
        return
    end
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", over, "LEFT", inset + e * (w - 2 * inset), 0)
    local a = e < 0.15 and e / 0.15 or (e > 0.75 and (1 - e) / 0.25 or 1)
    tex:SetAlpha(R.look.alpha * a)
end

-- Starts light i at the ripple's time now (sweep's measuring, then
-- Motion.Sweep's start). false when it can't run.
local function begin(R, i, now)
    if not Motion.On() then return false end
    local f, kind = R.frames[i], R.kind
    local h = holder(f, kind)
    local w, H = f:GetWidth() or 0, f:GetHeight() or 0
    if w <= 0 then return false end
    local t = h.light
    t:SetHeight(kind == "edge" and Pixel.Px(f, 3) or H * 1.2)
    R.tex[i], R.over[i], R.inset[i], R.began[i] = t, h, w * Moments.BAND * 0.25, now
    -- A sweep of Motion's still on this texture (a tile's own ready light) ends here.
    Motion.Tween(t, 0, 0, 0)
    owner[t] = R
    t:ClearAllPoints()
    t:SetWidth(w * Moments.BAND)
    t:SetVertexColor(R.r, R.g, R.b)
    t:SetAlpha(0)
    t:Show()
    place(R, i, 0)
    return true
end

-- A light done (or never started): its slot stops counting.
local function finish(R, i)
    local t = R.tex[i]
    if t and owner[t] == R then
        owner[t] = nil
        place(R, i, 1)
        t:Hide()
    end
    R.began[i] = false
end

-- One step of the ripple's tween. The tween eases its value; the ripple needs
-- its plain time, so the ease is taken back off (as Motion.Spring does).
local function stepRipple(R, e)
    local now = R.total * (1 - (1 - math.min(1, math.max(0, e))) ^ (1 / 3))
    local dur = R.look.dur
    for i = 1, R.n do
        local b = R.began[i]
        if b == nil then
            if now >= R.at[i] then
                if not (live(R.frames[i]) and begin(R, i, now)) then R.began[i] = false end
            end
        elseif b then
            local t = R.tex[i]
            if owner[t] ~= R then
                R.began[i] = false   -- another light took this texture over
            else
                local p = (now - b) / dur
                if p >= 1 then finish(R, i) else place(R, i, 1 - (1 - p) ^ 3) end
            end
        end
    end
end

local function endRipple(R)
    for i = 1, R.n do
        if R.began[i] then finish(R, i) end
        R.frames[i], R.tex[i], R.over[i] = nil, nil, nil
    end
    R.n = 0
    spare[#spare + 1] = R
end

local function newRipple()
    local R = { frames = {}, at = {}, began = {}, tex = {}, over = {}, inset = {}, n = 0 }
    R.step = function(e) stepRipple(R, e) end
    R.done = function() endRipple(R) end
    return R
end

-- A light on each frame in turn, the whole ripple starting within STEPS_MAX.
local function ripple(all, kind, look, r, g, b)
    local n = #all
    local gap = n > 1 and math.min(Moments.STEP, Moments.STEPS_MAX / (n - 1)) or 0
    local R = table.remove(spare) or newRipple()
    R.kind, R.look, R.r, R.g, R.b, R.n = kind, look, r, g, b, n
    for i, f in ipairs(all) do
        R.frames[i] = f
        R.at[i] = gap > 0 and (i - 1) * gap or 0
        R.began[i] = nil
    end
    R.total = R.at[n] + look.dur + Moments.RIPPLE_SPARE
    -- The first light starts at once (its frame was just found shown); the
    -- tween's first step, at time 0, starts any others due now.
    if not begin(R, 1, 0) then R.began[1] = false end
    Motion.Tween(R, 0, 1, R.total, R.step, R.done)
end

-- A tile's own light (Moments.Ready) takes its texture from a ripple.
local function claim(f, kind)
    local h = f.moments and f.moments[kind]
    if h then owner[h.light] = nil end
end

-- Makes a frame's edge light now, so a pull only moves lights already there.
function Moments.Prepare(f)
    if type(f) == "table" and not f.test then holder(f, "edge") end
end

-- Combat starting (on = true) or ending: the accent, or a warm gold on the
-- way out. Dying also ends combat, and gets no warm light.
function Moments.Fight(on)
    if not Motion.On() then return end
    if not on and ns.UF.UnitState("player") then return end
    local all = frames()
    if #all == 0 then return end
    local r, g, b
    if on then r, g, b = Style.Accent() else
        local c = Style.INK.MONEY
        r, g, b = c[1], c[2], c[3]
    end
    ripple(all, "edge", on and Moments.PULL or Moments.CALM, r, g, b)
end

-- The login reveal (Fade.Reveal). Each shown frame and tile arrives as the
-- ripple reaches it. The target uses its own arrival without the fade, since
-- the reveal fades it in: fills grow from empty, the portrait pops with its
-- light, the name tab slides up. The fills sit empty from the start and only
-- grow once the frame is half visible (LOGIN_SEEN of the fade-in), otherwise
-- the client's quick glide would finish unseen. If combat starts first, the
-- real values show at once.
Moments.LOGIN_SEEN = 0.5
local function fills(f, v)
    local u = f.unitToken
    if type(u) ~= "string" or not UnitExists(u) then return end
    local hp = v or ns.UF.ShownHealth(u)
    f.health:SetValue(hp)
    ns.UF.GhostFollow(f.health, hp)
    if f.power and f.power:IsShown() then
        f.power:SetValue(v or UnitPower(u))
        ns.UF.GhostFollow(f.power, v or UnitPower(u))
    end
end

function Moments.Login()
    if not Motion.On() then return end
    local Fade = DUI.Fade
    for _, f in ipairs(frames()) do
        if f.health then
            fills(f, 0)
            C_Timer.After((Fade.RippleDelay(f) or 0) + Fade.INTRO * Moments.LOGIN_SEEN, function()
                if live(f) and not InCombatLockdown() then ns.Arrive.Start(f, nil, true) else fills(f) end
            end)
        end
    end
end
DUI.On("LoginReveal", function() Moments.Login() end)

-- The target or focus just died (not a swap to a corpse). A soft breath rises
-- off the frame and fades, and the DEAD text fades in. Returns true when DEAD
-- fades in, otherwise the caller shows it. The text fade is a manual tween,
-- not an animation group: a playing group's alpha overrides every SetAlpha,
-- which brought back the next target's hidden full-health text.
function Moments.Breath(f)
    if not Motion.On() or not live(f) then return false end
    local h = holder(f, "body")
    local t = h.light
    local w, H = f:GetWidth() or 0, f:GetHeight() or 0
    if w <= 0 then return false end
    local c = Style.INK.LABEL
    t:SetSize(w * 0.9, H * 1.4)
    DUI.Palette.Paint(t, "SetVertexColor", c, 1)
    t:ClearAllPoints()
    t:SetPoint("CENTER", h, "CENTER", 0, 0)
    t:SetAlpha(0)
    t:Show()
    h.breathKey = h.breathKey or {}
    h.breathing = true
    Motion.Tween(h.breathKey, 0, 1, Moments.BREATH, function(p)
        t:ClearAllPoints()
        t:SetPoint("CENTER", h, "CENTER", 0, p * Moments.BREATH_RISE)
    -- In quickly, out slowly, like a breath leaving.
        local a = p < 0.2 and p / 0.2 or (1 - p) / 0.8
        t:SetAlpha(Moments.BREATH_ALPHA * a)
    end, function() h.breathing = nil; t:Hide() end)
    local fs = f.percentText
    if not (fs and fs:IsShown()) then return false end
    h.textKey = h.textKey or {}
    h.textFading = true
    Motion.Tween(h.textKey, 0, 1, Motion.SLOW, function(a) fs:SetAlpha(a) end,
        function() h.textFading = nil end)
    return true
end

-- DEAD is still fading in. A health event meanwhile leaves its alpha alone.
function Moments.Breathing(f)
    local h = f.moments and f.moments.body
    return h ~= nil and h.textFading == true
end

-- A new unit on the frame. Stop the last one's breath and DEAD fade at once so
-- the new unit's text follows its own settings.
function Moments.Still(f)
    local h = f.moments and f.moments.body
    if not h then return end
    if h.textFading then
        h.textFading = nil
        Motion.Tween(h.textKey, 0, 0, 0)
    end
    if h.breathing then
        h.breathing = nil
        Motion.Tween(h.breathKey, 0, 0, 0)
        h.light:Hide()
    end
end

-- One tile answering ready: a soft light across it in the good color.
function Moments.Ready(b)
    if not Motion.On() or not b or not b:IsVisible() then return end
    local c = Style.INK.GOOD
    claim(b, "body")
    sweep(b, "body", Moments.READY, { c[1], c[2], c[3] })
end

-- Everyone answered ready: one light in the accent ripples across every shown
-- tile. tiles is optional, the ones to light for a practice check.
function Moments.AllReady(tiles)
    if not Motion.On() then return end
    local all = {}
    for _, b in ipairs(tiles or {}) do
        if b:IsVisible() then all[#all + 1] = b end
    end
    if not tiles then
        for _, b in ns.Group.Buttons() do
            if live(b) then all[#all + 1] = b end
        end
    end
    if #all == 0 then return end
    local r, g, b = Style.Accent()
    ripple(all, "body", Moments.ALL_READY, r, g, b)
end

-- Did every shown tile answer ready? A secret or missing answer counts as no.
function Moments.EveryoneReady()
    local any = false
    for _, b in ns.Group.Buttons() do
        if live(b) and type(b.unitToken) == "string" and UnitExists(b.unitToken) then
            local s = GetReadyCheckStatus(b.unitToken)
            if isSecret(s) or s ~= "ready" then return false end
            any = true
        end
    end
    return any
end
