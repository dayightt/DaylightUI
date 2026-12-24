-- Your own health, power and combo points just under your character, like
-- Legion's personal resource display. That one was a nameplate on you. This
-- client has no player nameplate and no way to ask where your character is on
-- screen (the game's own display became a fixed Edit Mode frame), so the spot
-- is derived from the camera. The camera aims at your character, so your feet
-- sit straight below the screen's middle, at a drop that shrinks as you zoom
-- out. The drop grows with your model's height (race, form, mount) and the
-- over-the-shoulder camera shifts it sideways. Each new spot is eased to.
--
-- Nothing runs while the camera is still. A zoom (the game's global zoom
-- functions are hooked), mounting, a form change or a resize wakes the follow,
-- which stops once the camera settles. Not clickable and not protected, so it
-- moves, shows and fades in combat like any other addon frame.

local _, ns = ...
local DUI = DaylightUI
local Style, Pixel, Motion = DUI.Style, DUI.Pixel, DUI.Motion

local PR = {}
ns.Personal = PR

PR.KEY = "unitframes.personal"
PR.FADE = "UnitFrames.personal"

-- Camera constants. These are estimates tuned in game, since the client says
-- nothing about where the character is or how big it is.
PR.VIEW = 1.5        -- 2 tan(half the view's height) at cameraFov 90 (90 across a 4:3 screen)
PR.FEET = 2.3        -- yards from the camera's aim point down to just under a human's feet (measured off a screenshot)
PR.MIN_ZOOM = 1.5    -- closer (first person) counts as this
PR.EDGE = 0.1        -- never closer to the screen's bottom than this share of its height
PR.SHOULDER = 0.9    -- how much of the over-the-shoulder shift to follow (more overshoots)
PR.NO_CAMERA = 0.16  -- without a camera reading: this share of the screen height below the middle
PR.EASE = Motion.FAST   -- the glide toward a new spot (time constant)
PR.SETTLE = 10       -- frames the zoom must hold still before the follow stops

-- Model height relative to a human's (raceFile), shapeshift form id, mounted.
PR.RACE = { Human = 1, Dwarf = 0.8, NightElf = 1.15, Gnome = 0.55, Orc = 1.05, Scourge = 0.95, Tauren = 1.3,
            Troll = 1.15, BloodElf = 1, Draenei = 1.15,
            -- Retail's other races, placed beside the ones above by their models' heights.
            Goblin = 0.65, Worgen = 1.1, Pandaren = 1.15, Nightborne = 1.15, HighmountainTauren = 1.3, VoidElf = 1,
            LightforgedDraenei = 1.15, ZandalariTroll = 1.25, KulTiran = 1.15, DarkIronDwarf = 0.8, Vulpera = 0.65,
            MagharOrc = 1.05, Mechagnome = 0.55, Dracthyr = 1, EarthenDwarf = 0.8, Harronir = 1.1 }
PR.FORM = { [1] = 0.7, [3] = 0.85, [4] = 0.6, [5] = 1.05, [8] = 1.05, [16] = 0.75, [31] = 1.2 }
PR.MOUNTED = 1.55
PR.MOUNT_RECHECK = 0.5 -- seconds before a second look at the mounted state

PR.DOCK_GAP = 4      -- gap between the pieces stacked under the bars
PR.TEXT_MIN = 8      -- a number sized to fit its bar never goes smaller than this
PR.TEXT_PAD = 4      -- a number's gap from the bar's end

PR.POWER_POLL = 0.05   -- your power fills between the game's events, so poll while it moves
PR.POWER_REST = 1      -- s of unchanged power before the poll rests until the next power event

local isSecret = DUI.IsSecret
local function db() return ns.module and ns.module.db and ns.module.db.personal end

-- One body like the player frame: health over power in a single shell, a thin
-- line between them, one angled end across both. Either bar can be turned off
-- and the other then fills the shell alone.
local function makeBody(parent, media)
    local s = CreateFrame("Frame", nil, parent)
    s:EnableMouse(false)
    -- What the player frame's heal and shield bars read off a frame.
    s.spec, s.unitToken = { unit = "personal", slant = "right" }, "player"
    Style.Shell(s)
    Style.Slant(s, nil, 0)
    s.health = Style.Bar(s, nil, media.bars.health)
    s.power = Style.Bar(s, nil, media.bars.power)
    for _, kind in ipairs({ "health", "power" }) do
        DUI.BarFx.Track(s[kind], kind, nil, "player", nil, DUI.BarFx.Reader(function()
            local d = db()
            return d and d.barFx and d.barFx[kind]
        end))
    end
    s.separator = Style.Separator(s)
    -- Druid mana in a form, the player frame's strip.
    s.altMana = ns.UF.CreateAltMana(s, s.power, media.bars.power, true, false)
    for _, tex in ipairs({ s.health:GetStatusBarTexture(), Style.BarBack(s.health), s.power:GetStatusBarTexture(),
                           Style.BarBack(s.power), s.separator }) do
        Style.Clip(s, tex, "inner")
    end
    -- The numbers, over the bars and the cost shade.
    local over = CreateFrame("Frame", nil, s)
    over:SetAllPoints(s)
    over:EnableMouse(false)
    over:SetFrameLevel(s.health:GetFrameLevel() + 3)
    s.healthText = Style.Text(over, 11, "CENTER", media.fonts.health)
    s.powerText = Style.Text(over, 10, "CENTER", media.fonts.power)
    s.healthText:Hide()
    s.powerText:Hide()
    return s
end

-- Which ends are angled: the right one (on by default) and the left one.
-- Bars docked under it are cut the same way.
function PR.Ends(cfg)
    cfg = cfg or db()
    if not cfg then return true, false end
    return cfg.slant ~= false, cfg.slantLeft == true
end

-- Which of its ends are flipped (bottom corner out): right, left. Bars docked
-- under it keep the usual lean, so under a flipped end they point back in.
function PR.Flips(cfg)
    cfg = cfg or db()
    if not cfg then return false, false end
    return cfg.slantUnder == true, cfg.slantUnderLeft == true
end

-- How far its angled end leans: its own angle, else the shared Slant angle.
function PR.Angle()
    local cfg = db()
    return ns.UF.AngleOf(cfg and cfg.ownAngle, cfg and cfg.lean)
end

-- Lays body s out w wide: health h tall (0 for none), then power p tall (0 for
-- none), with its right and left ends angled or not. The fills run left to
-- right, so their moving edge takes the right end's angle. Returns its height
-- and the cut.
local function layBody(s, w, h, p, right, left, flipRight, flipLeft)
    local T = Pixel.Px(s, Style.BorderPx(s))
    local hh, ph = h > 0 and Pixel.Snap(s, h) or 0, p > 0 and Pixel.Snap(s, p) or 0
    local both = hh > 0 and ph > 0
    local line = both and Pixel.Px(s, Style.SEPARATOR_PX) or 0
    local H = hh + line + ph + 2 * T
    s:SetSize(2 * Pixel.Snap(s, w / 2), H)
    local cut = (right or left) and Pixel.Snap(s, H * PR.Angle()) or 0
    local ends, under = Style.EndsOf(left, flipLeft, right, flipRight)
    Style.Slant(s, ends, cut, nil, under)
    local side = right and cut > 0 and "right" or nil
    local edgeUnder = ns.UF.EdgeUnder(under, side)
    local health, power = s.health, s.power
    health:SetShown(hh > 0)
    s.healthCut = cut * hh / H
    if hh > 0 then
        health:ClearAllPoints()
        health:SetPoint("TOPLEFT", s, "TOPLEFT", T, -T)
        health:SetPoint("TOPRIGHT", s, "TOPRIGHT", -T, -T)
        health:SetHeight(hh)
        Style.AngleFill(health, side, s.healthCut, edgeUnder)
    end
    power:SetShown(ph > 0)
    s.separator:SetShown(both)
    if ph > 0 then
        power:ClearAllPoints()
        power:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", T, T)
        power:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -T, T)
        power:SetHeight(ph)
        Style.AngleFill(power, side, cut * ph / H, edgeUnder)
    end
    if both then
        s.separator:ClearAllPoints()
        s.separator:SetPoint("BOTTOMLEFT", power, "TOPLEFT", 0, 0)
        s.separator:SetPoint("BOTTOMRIGHT", power, "TOPRIGHT", 0, 0)
        s.separator:SetHeight(line)
    end
    Style.LayoutShell(Style.GetShell(s))
    ns.UF.LayGhost(health)
    ns.UF.LayGhost(power)
    return H, cut
end

-- One number on its bar: at the angled end (clear of the cut), the middle or
-- the square end. Never read back, since a text showing a secret has secret anchoring.
local function placeNumber(fs, bar, pos, endPad, y, startPad)
    fs:ClearAllPoints()
    if pos == "inner" then
        ns.UF.PlaceText(fs, "RIGHT", bar, "RIGHT", -endPad, y)
        fs:SetJustifyH("RIGHT")
    elseif pos == "outer" then
        ns.UF.PlaceText(fs, "LEFT", bar, "LEFT", startPad or PR.TEXT_PAD, y)
        fs:SetJustifyH("LEFT")
    else
        ns.UF.PlaceText(fs, "CENTER", bar, "CENTER", 0, y)
        fs:SetJustifyH("CENTER")
    end
end

local function numberSize(size, barHeight)
    size = tonumber(size) or 0
    if size > 0 then return size end
    return math.max(PR.TEXT_MIN, math.floor(barHeight * 0.85 + 0.5))
end

function PR.LayoutNumbers(h, cfg, cut, H, showHealth)
    local right, left = PR.Ends(cfg)
    local s = h.body
    local function lay(fs, bar, on, pos, size, y)
        fs:SetShown(on)
        if not on then return end
        local hh = bar:GetHeight()
        Style.SetTextSize(fs, numberSize(size, hh))
        Style.InkText(fs, "VALUE")
        local share = cut * hh / H
        placeNumber(fs, bar, pos, (right and share or 0) + PR.TEXT_PAD, y, (left and share or 0) + PR.TEXT_PAD)
    end
    lay(s.healthText, s.health, showHealth and cfg.showPercent == true, cfg.healthTextPos, cfg.healthTextSize, 0)
    lay(s.powerText, s.power, cfg.showPower ~= false and cfg.showPowerText == true, cfg.powerTextPos,
        cfg.powerTextSize, Pixel.Px(s, 1))
end

-- Whether your cast bar ("castbar") or swing bars ("swing") follow the display
-- (see PR.Dock).
function PR.Docks(kind)
    local cfg = db()
    return cfg ~= nil and cfg.enabled == true and cfg[kind] == true
end

-- Whether that bar stands on its own, the only place the display may carry it
-- from. Hung under the player frame, above it or between the frames, a bar
-- stays with the frame whatever the switch says.
function PR.OnOwn(kind)
    if kind == "castbar" then
        local cb = ns.playerCastbar
        return cb ~= nil and cb.enabled ~= false and cb.onOwn == true
    end
    local sw = ns.swing
    if not (sw and sw.enabled) then return false end
    if sw.together then return true end
    for _, row in ipairs(sw.rows or {}) do
        if row.alone then return true end
    end
    return false
end

-- Docked and on its own: the bar follows the display.
function PR.Follows(kind)
    if not kind then return PR.Follows("castbar") or PR.Follows("swing") end
    return PR.Docks(kind) and PR.OnOwn(kind)
end

-- Puts the bars and numbers on h. The real display and the options page's
-- preview are both built here, so the preview always looks like the real one.
function PR.Build(h)
    h:EnableMouse(false)
    h.body = makeBody(h, ns.UF.MEDIA.personal)
    h.healthBar, h.powerBar = h.body.health, h.body.power
    h.healthText, h.powerText = h.body.healthText, h.body.powerText
    -- What the health painting reads off a frame (UF.PaintHealth).
    h.paint = { health = h.healthBar, unitToken = "player" }
end

function PR.Create()
    local h = CreateFrame("Frame", "DaylightUIPersonal", UIParent)
    h:SetFrameStrata("LOW")
    PR.Build(h)
    h:Hide()
    PR.frame = h

    -- Its events are only on while the display is (PR.Listen, from Layout).
    h:SetScript("OnEvent", function(_, event)
        if h.test then return end
        if event == "PLAYER_TARGET_CHANGED" then
            -- Combo points belong to the target here (Combo.lua).
            if h.combo then ns.Combo.Update(h.combo, true) end
        elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
            PR.UpdateHealth(nil, event == "UNIT_HEALTH")
            -- "Only when something changes": your health changing brings it
            -- back, as it does the player frame.
            DUI.Fade.Wake(PR.FADE)
        elseif event == "UNIT_POWER_FREQUENT" then
            PR.PowerWake(true)
            PR.WakePower()
            -- Mana fills back in a form while the form's own power holds still.
            ns.UF.FeedAltMana(h.body.altMana)
            -- The poll fills the bar; only this event starts a ghost's wait.
            if h.powerBar.ghost then ns.UF.GhostHit(h.powerBar, UnitPower("player")) end
        elseif event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
            PR.UpdatePower()
        elseif event == "PLAYER_REGEN_ENABLED" then
            -- Power reads plain again after a fight: judge it from its value.
            PR.PowerWake()
        elseif event == "UNIT_HEAL_PREDICTION" or event == "UNIT_ABSORB_AMOUNT_CHANGED" then
            ns.UF.UpdatePrediction(h.body)
        elseif event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" then
            if h.body.healAbsorbsOn then ns.UF.UpdatePrediction(h.body) end
        else
            PR.UpdateShown()
        end
    end)

    -- The power poll only runs while the value moves, since your power fills
    -- smoothly between events (same as UF.PollPower).
    local poll = CreateFrame("Frame", nil, h)
    poll:Hide()
    poll:SetScript("OnUpdate", function(self, dt)
        self.wait = (self.wait or 0) - dt
        if self.wait > 0 then return end
        self.wait = PR.POWER_POLL
        PR.PollPower()
    end)
    h.poll = poll

    -- The follow runs while the camera moves (PR.Step).
    local follow = CreateFrame("Frame")
    follow:Hide()
    follow:SetScript("OnUpdate", function(_, dt) PR.Step(dt) end)
    PR.follow = follow

    local list = { h }
    -- Switched off, it has no unlock handle either.
    DUI.Movers.Register(h, PR.KEY, "Personal Display", { "TOP", nil, "CENTER", 0, -110 },
        { active = function() local cfg = db(); return cfg ~= nil and cfg.enabled == true end })
    -- Unlocking holds the display at the docked bars' resting spot; locking
    -- lets it follow the camera again, the bars with it.
    DUI.On("UnlockChanged", function()
        if PR.Follows() then
            PR.still = 0
            PR.Wake()
            PR.Dock()
        end
    end)
    -- A docked bar dropped on its own mover: that spot is its new base.
    DUI.On("MoverApplied", function(key)
        local cb, sw = ns.playerCastbar, ns.swing
        if (cb and key == cb.moverKey and PR.Docks("castbar"))
            or (key and string.find(key, "^unitframes%.swing") and PR.Docks("swing")) then
            PR.Dock()
        end
    end)
    -- The engine's own alpha, never read back from the frame. Fully faded, the
    -- power poll rests. Coming back, it starts again right away.
    DUI.Fade.Register{ key = PR.FADE, scope = "UnitFrames", path = "personal.fade",
        page = "UnitFrames.personal", frames = function() return list end, whole = true, wake = PR.Quiet,
        paint = function(f, a)
            f:SetAlpha(a)
            local gone = a <= 0
            if PR.faded and not gone then PR.faded = false; PR.WakePower()
            else PR.faded = gone end
        end }
    return h
end

-- The display's events are only on while it is, so off costs nothing. The
-- health ones only while it has a health bar.
local EVENTS = { "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED" }
local UNIT_EVENTS = { "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local HEALTH_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED",
                        "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" }
function PR.Listen(on, health)
    local h = PR.frame
    health = on and health
    if health ~= h.listeningHealth then
        h.listeningHealth = health
        for _, e in ipairs(HEALTH_EVENTS) do
            if health then h:RegisterUnitEvent(e, "player") else h:UnregisterEvent(e) end
        end
    end
    if on == h.listening then return end
    h.listening = on
    for _, e in ipairs(UNIT_EVENTS) do
        if on then h:RegisterUnitEvent(e, "player") else h:UnregisterEvent(e) end
    end
    for _, e in ipairs(EVENTS) do
        if on then h:RegisterEvent(e) else h:UnregisterEvent(e) end
    end
end

-- Where your feet are

-- The camera's distance in yards, or nil when there's no reading on this client.
function PR.Zoom()
    if type(GetCameraZoom) ~= "function" then return nil end
    local z = GetCameraZoom()
    if type(z) ~= "number" or isSecret(z) then return nil end
    return z
end

local function cvarNumber(name)
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if type(get) ~= "function" then return nil end
    local v = get(name)
    if isSecret(v) then return nil end
    return tonumber(v)
end

-- 2 tan(half the view's height), from the camera's field of view.
function PR.View()
    local fov = cvarNumber("cameraFov")
    if not fov or fov <= 0 then return PR.VIEW end
    return PR.VIEW * math.tan(math.rad(fov) / 2)
end

-- How tall your model is relative to a human's. The race can be secret under
-- the client's restrictions (UnitRace is "SecretWhenUnitIdentityRestricted"),
-- so the last plain value is kept.
function PR.Size()
    local _, race = UnitRace("player")
    if type(race) == "string" and not isSecret(race) then PR.race = race end
    local k = PR.race and PR.RACE[PR.race] or 1
    local mounted = IsMounted()
    if not isSecret(mounted) and mounted then return k * PR.MOUNTED end
    local form = type(GetShapeshiftFormID) == "function" and GetShapeshiftFormID() or nil
    if type(form) ~= "number" or isSecret(form) then return k end
    return k * (PR.FORM[form] or 1)
end

-- The spot for the display's top, as offsets from the screen's middle in
-- UIParent units, for a camera zoom (nil when none was read).
function PR.Spot(zoom, cfg)
    local H = UIParent:GetHeight()
    local nx, ny = tonumber(cfg.x) or 0, tonumber(cfg.y) or 0
    if not zoom then return nx, ny - H * PR.NO_CAMERA end
    local perYard = H / (math.max(zoom, PR.MIN_ZOOM) * PR.View())
    local drop = math.min(PR.FEET * PR.Size() * perYard, H * (0.5 - PR.EDGE))
    -- Over the shoulder the camera slides right, so you sit left of the middle.
    local side = -(cvarNumber("test_cameraOverShoulder") or 0) * PR.SHOULDER * perYard
    return side + nx, ny - drop
end

local function place(x, y)
    local h = PR.frame
    local s = h:GetScale()
    if not s or s <= 0 then s = 1 end
    h:ClearAllPoints()
    h:SetPoint("TOP", UIParent, "CENTER", x / s, y / s)
end

-- One frame of the follow: read the camera, ease toward its spot, and rest once
-- the camera has held still and the display has arrived.
function PR.Step(dt)
    local cfg = db()
    if not cfg or not PR.following then
        PR.follow:Hide()
        return
    end
    local zoom = PR.Zoom()
    if zoom == PR.lastZoom then
        PR.still = (PR.still or 0) + 1
    else
        PR.still, PR.lastZoom = 0, zoom
    end
    local tx, ty = PR.Spot(zoom, cfg)
    -- Unlocked with bars following it, it rests where they were placed, so
    -- each shows on its own spot (PR.Dock).
    local rx, ry = tonumber(cfg.followX), tonumber(cfg.followY)
    if DUI.Movers.unlocked and rx and ry and PR.Follows() then
        tx, ty = rx, ry
    end
    if not PR.x or not Motion.On() then
        PR.x, PR.y = tx, ty
    else
        local k = 1 - math.exp(-(dt or 0) / PR.EASE)
        PR.x, PR.y = PR.x + (tx - PR.x) * k, PR.y + (ty - PR.y) * k
    end
    local close = math.abs(tx - PR.x) < 0.5 and math.abs(ty - PR.y) < 0.5
    if close and PR.still >= PR.SETTLE then
        PR.x, PR.y = tx, ty
        PR.follow:Hide()
    end
    place(PR.x, PR.y)
    if PR.Docks("castbar") or PR.Docks("swing") then PR.Dock() end
end

-- Something moved the camera or changed your size, so follow until it settles.
function PR.Wake()
    if not PR.following then return end
    PR.still = 0
    PR.follow:Show()
end

-- The game's zoom functions (mouse wheel and zoom keys go through them). These
-- are global functions, never a game object's method.
local CAMERA_CALLS = { "CameraZoomIn", "CameraZoomOut", "MoveViewInStart", "MoveViewOutStart", "SetView", "ResetView" }
function PR.HookCamera()
    if PR.hooked then return end
    PR.hooked = true
    for _, name in ipairs(CAMERA_CALLS) do
        if type(_G[name]) == "function" then hooksecurefunc(name, PR.Wake) end
    end
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_MOUNT_DISPLAY_CHANGED", "UPDATE_SHAPESHIFT_FORM",
                             "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "CVAR_UPDATE" }) do
        DUI.RegisterEvent(event, PR.Wake)
    end
    -- Attacking from a mount knocks you off it with no mount event, so the mount
    -- aura going and the fight starting are watched too.
    DUI.RegisterUnitEvent("UNIT_AURA", PR.MountCheck, "player")
    DUI.RegisterEvent("PLAYER_REGEN_DISABLED", PR.MountCheck)
end

-- Wakes the follow when the mounted state really changed. The game can still
-- say mounted for a moment after the mount aura goes, so while it does, one
-- more look follows shortly after.
function PR.MountCheck()
    local mounted = IsMounted()
    if isSecret(mounted) then return end
    mounted = mounted and true or false
    if mounted ~= PR.wasMounted then
        PR.wasMounted = mounted
        PR.Wake()
    end
    if mounted and not PR.checkSoon then
        PR.checkSoon = true
        C_Timer.After(PR.MOUNT_RECHECK, function()
            PR.checkSoon = nil
            local now = IsMounted()
            if isSecret(now) or now then return end
            PR.wasMounted = false
            PR.Wake()
        end)
    end
end

-- Bars

-- hit: UNIT_HEALTH, the only update that starts a ghost's wait.
function PR.UpdateHealth(instant, hit)
    local h = PR.frame
    if not h or h.test or not h.healthBar:IsShown() then return end
    local bar = h.healthBar
    local max = UnitHealthMax("player")
    Style.SetBarRange(bar, 0, max)
    ns.UF.GhostRange(bar, max)
    local hp = UnitHealth("player")
    Style.SetBarValue(bar, hp, instant)
    if instant then
        ns.UF.GhostFollow(bar, hp)
    elseif hit then
        ns.UF.GhostHit(bar, hp)
    else
        ns.UF.GhostTrack(bar, hp)
    end
    if h.body.heals then ns.UF.UpdatePrediction(h.body, max) end
    -- The "gradient" health color follows the health, same as UF.UpdateHealth.
    ns.UF.ApplyGradient(h.paint)
    if h.healthText:IsShown() then
        local cfg = db()
        ns.UF.WriteHealth(h.healthText, cfg.healthText, "player", cfg.percentSign, cfg.hideFullHealth)
    end
end

-- Its own bar colors, or the player frame's while set to "player". Called from
-- Layout, which every setting change goes through after the player frame's
-- own layout.
function PR.ReadColors(h, cfg)
    local f, own = h.paint, ns.frames and ns.frames.player or {}
    if cfg.colorHealth == "player" then f.healthMode, f.healthCustom, f.healthStops = own.healthMode, own.healthCustom, own.healthStops
    else f.healthMode, f.healthCustom, f.healthStops = cfg.colorHealth, cfg.colorHealthCustom, cfg.colorHealthGradient end
    if cfg.colorPower == "player" then f.powerMode, f.powerCustom, f.powerStops = own.powerMode, own.powerCustom, own.powerStops
    else f.powerMode, f.powerCustom, f.powerStops = cfg.colorPower, cfg.colorPowerCustom, cfg.colorPowerGradient end
end

-- pct: a sample's health. A sample is never dead, and a health-following
-- color follows the sample's value, not yours.
function PR.PaintHealth(h, pct)
    local f = h.paint
    f.state = not pct and ns.UF.UnitState("player") or nil
    local r, g, b = ns.UF.UnitColor("player")
    if f.state then r, g, b = ns.UF.StateColor(f.state) end
    ns.UF.PaintHealth(f, r, g, b, pct)
end

function PR.UpdatePower(instant)
    local h = PR.frame
    if not h or h.test or not h.powerBar:IsShown() then return end
    local bar = h.powerBar
    local max = UnitPowerMax("player")
    bar:SetMinMaxValues(0, max)
    ns.UF.GhostRange(bar, max, true)
    local _, token = UnitPowerType("player")
    ns.UF.PaintPower(bar, token, "player", h.paint)
    ns.UF.UpdateAltMana(h.body.altMana, h.body.druidMana, token, instant)
    PR.polled = nil
    PR.FeedPower(instant)
    if bar.ghost then ns.UF.GhostToken(bar, token, UnitPower("player")) end
    PR.WakePower()
    PR.PowerWake()
end

-- Sets the value on the bar. Returns true when it moved (a secret one counts as moved).
function PR.FeedPower(instant)
    local v = UnitPower("player")
    if not isSecret(v) and v == PR.polled and not instant then return false end
    PR.polled = not isSecret(v) and v or nil
    local h = PR.frame
    Style.SetBarValue(h.powerBar, v, instant)
    if instant then ns.UF.GhostFollow(h.powerBar, v) end
    if h.powerText:IsShown() then
        local cfg = db()
        ns.UF.WritePower(h.powerText, cfg.powerFormat, "player", cfg.hideFullPower, cfg.powerPercentSign)
    end
    return true
end

function PR.PollPower()
    local h = PR.frame
    if PR.faded or not h:IsShown() or not h.powerBar:IsShown() then
        h.poll:Hide()
        return
    end
    local now = GetTime()
    if PR.FeedPower() then PR.powerMoved = now end
    if now - (PR.powerMoved or 0) > PR.POWER_REST then h.poll:Hide() end
end

-- "Only when something changes": power going up or down (mana coming back,
-- mana spent on a cast, energy filling, rage draining) brings the display back
-- and keeps it up until the power holds still. Only a real change counts, so
-- at full (or empty rage) it fades its delay later even if events keep coming.
-- Druid mana on its strip counts too. A secret value can't be compared, so
-- then the power event itself is the change (PR.Quiet).
PR.seenPower = {}
-- Keeps the last plain value in slot; true when it moved from an earlier one.
local function moved(slot, v)
    local seen = PR.seenPower
    if type(v) == "nil" or isSecret(v) then seen[slot] = nil; return false end
    local was = seen[slot]
    seen[slot] = v
    return was ~= nil and was ~= v
end

-- heard: a power event brought this (not a layout or a fight's end).
function PR.PowerWake(heard)
    local h = PR.frame
    if not h or h.test or not h:IsShown() or not h.powerBar:IsShown() then return end
    local alt, mana = h.body.altMana, nil
    if alt and alt:IsShown() then mana = UnitPower("player", 0) end
    local v = UnitPower("player")
    local a = moved("power", v)
    local b = moved("mana", mana)
    if a or b then DUI.Fade.Wake(PR.FADE) end
    if PR.HoldWhileFilling(v, mana) then
        PR.secretAt = nil
    elseif heard then
        PR.secretAt = GetTime()
    end
end

-- Keeps the display up out of a fight while the power isn't at rest (mana or
-- energy below full, rage above empty), with druid mana on its strip too:
-- after a cast the game holds mana still for five seconds, longer than most
-- delays, so a change alone let it fade mid-regen. Back at rest it waits its
-- delay (a wake). Returns false when the power reads secret and can't be
-- judged: the hold is let go and PR.Quiet takes over.

local function restless(v, max, empty)
    if type(v) == "nil" or isSecret(v) or type(max) == "nil" or isSecret(max) then return nil end
    if max <= 0 then return false end
    if empty then return v > 0 end
    return v < max
end

local function hold(on)
    if PR.filling == on then return end
    PR.filling = on
    if not on then DUI.Fade.Wake(PR.FADE) end
    DUI.Fade.Show(PR.FADE, "filling", on)
end

function PR.HoldWhileFilling(v, mana)
    local kind, token = UnitPowerType("player")
    local main, alt
    if not (isSecret(kind) or isSecret(token)) then
        main = restless(v, UnitPowerMax("player"), kind == 1 or token == "RAGE")
        -- No strip: nothing of its own to wait for. A secret strip stays nil.
        alt = false
        if type(mana) ~= "nil" then alt = restless(mana, UnitPowerMax("player", 0), false) end
    end
    if main == nil or alt == nil then
        -- A hold left on here would never be let go while the power stays secret.
        if PR.filling then hold(false) end
        return false
    end
    -- Only for "Only when something changes": the other modes fade as they always did.
    hold((main or alt) and DUI.Fade.Floats(PR.FADE))
    return true
end

-- Under the client's restrictions power reads secret (in a fight, and for
-- some players out of one too), so whether it's full or moved can't be told.
-- Each power event is the change then: mana that's short keeps changing (spent,
-- then regen ticks a few seconds apart after the five second pause) and full
-- mana goes quiet. So the display stays up ns.MANA_QUIET seconds after the last
-- one, as the player frame's full-mana wait does, then waits its delay. The
-- fade engine asks this as the area's wake.
function PR.Quiet()
    local t = PR.secretAt
    if t == nil then return false end
    if GetTime() - t > ns.MANA_QUIET then
        PR.secretAt = nil
        return false
    end
    return DUI.Fade.Floats(PR.FADE)
end

function PR.WakePower()
    local h = PR.frame
    if not h or h.test or PR.faded or not h:IsShown() or not h.powerBar:IsShown() then return end
    PR.powerMoved = GetTime()
    h.poll:Show()
end

-- Layout and showing

-- Shown while on and alive (a ghost has no bars to watch). The fade handles
-- the rest (in combat, with a target).
function PR.UpdateShown()
    local h, cfg = PR.frame, db()
    if not h or not cfg then return end
    local state = not h.test and ns.UF.UnitState("player") or nil
    local show = cfg.enabled == true and state ~= "dead" and state ~= "ghost"
    if show and not h:IsShown() then
        h:Show()
        PR.UpdateAll()
    elseif not show then
        h:Hide()
    end
end

function PR.UpdateAll()
    if not PR.frame or PR.frame.test then return end
    PR.PaintHealth(PR.frame)
    PR.UpdateHealth(true)
    PR.UpdatePower(true)
    if PR.frame.combo then ns.Combo.Update(PR.frame.combo, true) end
end

-- The cost shade and its back-end wedge carry two masks of their own (the
-- fill's edge, and the wedge's cut) and a texture takes three. Its leading
-- edge is the power fill's, which never passes the right end, so with the
-- left end angled they only need the display's left cut.
local function clipCost(body, left)
    if not body.cost then return end
    local only = left and "left" or false
    Style.ClipSpan(body.cost:GetStatusBarTexture(), nil, nil, only)
    Style.ClipSpan(body.cost.wedge, nil, nil, only)
end

-- Lays out a display (the real one or the page's preview) from the settings:
-- colors, border, bars, numbers, heal bars. made: create the heal bars if
-- they're wanted and missing. Returns the angled side, the power bar's height
-- (0 for none), the height, the cut and whether it has a health bar.
function PR.Shape(h, cfg, made)
    PR.ReadColors(h, cfg)
    ns.UF.ApplyShell(h.body, cfg)
    local right, left = PR.Ends(cfg)
    local side = right and "right" or nil
    clipCost(h.body, left)
    local w = tonumber(cfg.width) or 150
    local p = cfg.showPower ~= false and (tonumber(cfg.powerHeight) or 5) or 0
    -- Never both off, since a display with no bars would be an empty shell.
    local showHealth = cfg.showHealth ~= false or p <= 0
    local flipRight, flipLeft = PR.Flips(cfg)
    local H, cut = layBody(h.body, w, showHealth and (tonumber(cfg.height) or 10) or 0, p, right, left, flipRight, flipLeft)
    h.body:ClearAllPoints()
    h.body:SetPoint("TOP", h, "TOP", 0, 0)
    h:SetSize(h.body:GetWidth(), H)
    h.cut, h.foot, h.cutSide = cut, 0, (left and not right) and "left" or "right"
    PR.LayoutNumbers(h, cfg, cut, H, showHealth)
    -- Druid mana rides on the power bar, so it goes when the bar does.
    h.body.druidMana = p > 0 and cfg.druidMana ~= false
    if p > 0 then ns.UF.LayoutAltMana(h.body.altMana, h.body.power, p) else h.body.altMana:Hide() end
    -- Incoming heals and shields, using the player frame's bars and colors.
    local body = h.body
    body.predictHeals = showHealth and cfg.predictHeals ~= false
    body.predictAbsorbs = showHealth and cfg.predictAbsorbs ~= false
    if made and showHealth and not body.heals then ns.UF.CreatePrediction(body) end
    if body.heals then ns.UF.LayoutPrediction(body) end
    return side, p, H, cut, showHealth
end

-- The combo row's own settings, from the display's.
function PR.LayoutCombo(h, cfg)
    if not h.combo then return end
    local cc = {}
    for k, v in pairs(ns.module.db.combo) do cc[k] = v end
    cc.enabled = cfg.combo ~= false
    cc.anchor, cc.side, cc.align = "target", "below", "inner"
    cc.stretch = cfg.comboStretch ~= false
    cc.size = tonumber(cfg.comboSize) or cc.size
    cc.height = tonumber(cfg.comboHeight) or 0
    cc.x, cc.y = tonumber(cfg.comboX) or 0, tonumber(cfg.comboY) or 0
    -- Its pips lean like the display's own ends (flipped or not), not the
    -- target's row. Their inner end is the right one unless only the left is
    -- angled (the row then starts from the left, h.cutSide).
    local right, left = PR.Ends(cfg)
    local flipRight, flipLeft = PR.Flips(cfg)
    local leftInner = left and not right
    cc.slant = right or left
    cc.slantUnder = (leftInner and flipLeft) or (right and flipRight) or false
    cc.slantOuter = (not leftInner and left) or false
    cc.slantUnderOuter = (cc.slantOuter and flipLeft) or false
    ns.Combo.Layout(h.combo, cc)
    -- Docked bars stack past the row, wherever it was nudged up or down.
    h.comboReach = cc.enabled and math.max(0, PR.DOCK_GAP + ns.Combo.Height(cc) - cc.y) or 0
end

function PR.Layout(cfg)
    local h = PR.frame
    if not h or not cfg then return end
    h:SetScale(DUI.Movers.Scale(PR.KEY))
    -- Heal bars made the first time the display is on with a health bar.
    local side, p, H, cut, showHealth = PR.Shape(h, cfg, cfg.enabled)
    -- The spell cost shade, the player frame's own (set on the Player page),
    -- created the first time the display is on.
    local body = h.body
    if cfg.enabled and not body.cost then
        ns.UF.CreateCost(body, { slant = true })
        clipCost(body, select(2, PR.Ends(cfg)))
    end
    if body.cost then
        ns.UF.LayoutCost(body, ns.module.db.player)
        if not cfg.enabled or p <= 0 then
            body.costPreview = false
            body.cost:Hide()
        end
    end
    -- Its own combo row, created the first time the display is on (nil except
    -- for rogues and druids), so it costs nothing while off.
    if cfg.enabled and not h.comboMade then
        h.comboMade = true
        h.combo = ns.Combo.Create(h)
    end
    PR.LayoutCombo(h, cfg)
    PR.Listen(cfg.enabled == true, showHealth)
    PR.following = cfg.enabled == true and cfg.follow ~= "fixed"
    DUI.Movers.Suspend(PR.KEY, PR.following)
    if PR.following then
        -- The camera calls are only watched once the display follows you.
        PR.HookCamera()
        PR.x = nil
        PR.Step(0)
        PR.Wake()
    else
        PR.follow:Hide()
    end
    PR.UpdateShown()
    if h.test then PR.ShowSample()
    elseif h:IsShown() then PR.UpdateAll() end
end

-- Docked bars on their own follow the display. Each keeps its own look and the
-- spot it was given on its own mover, and moves by however far the display has
-- moved since then. personal.followX and followY hold where the display stood
-- when that spot was given: in unlock mode the display holds still there, so
-- every such bar shows and drags on its own spot, and once locked they ride
-- along with the camera again.
--
-- A bar hung under the player frame, above it or between the frames belongs to
-- the frame and never follows, whatever the switches say.

-- How far the display has moved from its resting spot, in UIParent units.
function PR.Delta()
    local cfg = db()
    if not (cfg and PR.following and PR.x and not DUI.Movers.unlocked) then return 0, 0 end
    local rx, ry = tonumber(cfg.followX), tonumber(cfg.followY)
    if not (rx and ry) then return 0, 0 end
    return PR.x - rx, PR.y - ry
end

-- What a bar on its own is moved by: "cast" (the cast bar) or "swing" (the
-- swing bars, as a group or one alone).
function PR.ShiftOf(part)
    local on
    if part == "cast" then on = PR.Follows("castbar")
    elseif part == "swing" then on = PR.Follows("swing") end
    if not on then return 0, 0 end
    return PR.Delta()
end

-- dx, dy (UIParent units) in f's own units, for its SetPoint offsets.
function PR.ShiftFor(part, f)
    local dx, dy = PR.ShiftOf(part)
    if dx == 0 and dy == 0 then return 0, 0 end
    local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return dx / r, dy / r
end

-- Moves a frame placed by someone else (its mover, the layout) by part's
-- shift. Its own points are read as the base whenever they're not the ones set
-- here last, so a new layout or a drop on its mover becomes the new base.
local function carry(f, part)
    if not f then return end
    local dx, dy = PR.ShiftFor(part, f)
    local was = f.carried
    local n = f:GetNumPoints()
    local same = was ~= nil and #was == n
    local now = {}
    for i = 1, n do
        local p, rel, rp, x, y = f:GetPoint(i)
        if isSecret(x) or isSecret(y) then return end
        now[i] = { p, rel, rp, x or 0, y or 0 }
        local w = same and was[i]
        if not (w and w[1] == p and w[2] == rel and w[3] == rp
                and math.abs(w[4] - now[i][4]) < 0.01 and math.abs(w[5] - now[i][5]) < 0.01) then
            same = false
        end
    end
    local base = same and f.carryBase or now
    if n == 0 then return end
    f.carryBase = base
    if not same and dx == 0 and dy == 0 then
        f.carried = now
        return
    end
    f:ClearAllPoints()
    local set = {}
    for i, b in ipairs(base) do
        set[i] = { b[1], b[2], b[3], b[4] + dx, b[5] + dy }
        f:SetPoint(b[1], b[2], b[3], b[4] + dx, b[5] + dy)
    end
    f.carried = set
end
PR.Carry = carry

-- Puts every docked bar where it belongs now. Runs after their layouts, on a
-- drop, and on each frame the display follows the camera.
function PR.Dock()
    local h, cfg = PR.frame, db()
    if not (h and cfg) then return end
    -- The first bar to follow takes the display's spot now as its rest, so
    -- nothing jumps when it's switched on.
    if PR.Follows() and PR.following and PR.x and not DUI.Movers.unlocked
        and not (tonumber(cfg.followX) and tonumber(cfg.followY)) then
        cfg.followX, cfg.followY = PR.x, PR.y
        DUI.DB.Keep()
    end
    -- Only bars on their own are carried. One that isn't (any more) was just
    -- placed by its own layout, by the player frame.
    local cb, sw = ns.playerCastbar, ns.swing
    if cb and cb.onOwn then carry(cb, "cast") end
    if sw then
        if sw.together then carry(sw, "swing") end
        for _, row in ipairs(sw.rows or {}) do
            if row.alone and row.pod then carry(row.pod, "swing") end
        end
    end
    if PR.auras then PR.auras.buffDrop = h.comboReach or 0 end
end

-- Your buffs and debuffs on the display. Their containers are created the
-- first time a row is turned on, so players who leave them off pay nothing
-- (same as ns.PlacePlayerAuras). A row under the bars clears what's docked there.
function PR.PlaceAuras()
    local h, cfg = PR.frame, db()
    local a = cfg and cfg.auras
    if not (h and a) then return end
    if not PR.auras and cfg.enabled and (a.debuffs or a.buffs) then
        PR.auras = ns.Auras.Create(h, "right", "player", a)
    end
    if not PR.auras then return end
    PR.Dock()
    ns.Auras.Apply(PR.auras, a)
    ns.Auras.Place(PR.auras, h, cfg)
end

-- Test mode and the options page: sample values on the live display

PR.SAMPLE = { health = 72, healthValue = 3600, power = 58, powerValue = 1856, mana = 64, combo = 3, heals = 10, absorbs = 18, overshield = 26, healAbsorbs = 6 }

function PR.ShowSample()
    local h, cfg = PR.frame, db()
    if not h or not cfg or not cfg.enabled then return end
    h.test = true
    h:Show()
    PR.FillSample(h, cfg)
    if PR.auras then ns.Auras.ShowSample(PR.auras, h, cfg.auras, ns.Test.AURAS) end
end

-- The sample values on a display: the real one in test mode, or the options
-- page's preview. Plain numbers of ours, never mixed with your real ones.
function PR.FillSample(h, cfg)
    local s = PR.SAMPLE
    PR.PaintHealth(h, s.health)
    Style.SetBarRange(h.healthBar, 0, 100)
    Style.SetBarValue(h.healthBar, s.health, true)
    ns.UF.GhostSample(h.healthBar, 100, s.health)
    local body = h.body
    if body.heals then
        ns.UF.SamplePrediction(body, s)
    end
    local bar = h.powerBar
    local _, token = UnitPowerType("player")
    ns.UF.PaintPower(bar, token, "player", h.paint)
    bar:SetMinMaxValues(0, 100)
    Style.SetBarValue(bar, s.power, true)
    -- A druid in a form sees the sample mana strip too.
    if bar:IsShown() and ns.UF.UpdateAltMana(body.altMana, body.druidMana, token, true) then
        body.altMana:SetMinMaxValues(0, 100)
        Style.SetBarValue(body.altMana, s.mana, true)
    end
    ns.UF.GhostSample(bar, 100, s.power, true)
    ns.UF.WriteSampleHealth(h.healthText, cfg.healthText, s.health, s.healthValue, cfg.percentSign, cfg.hideFullHealth)
    ns.UF.WriteSamplePower(h.powerText, cfg.powerFormat, s.power, s.powerValue, cfg.powerPercentSign, nil, token)
    if h.combo then ns.Combo.ShowSample(h.combo, s.combo) end
end

function PR.HideSample()
    local h = PR.frame
    if not h or not h.test then return end
    h.test = nil
    if h.combo then ns.Combo.HideSample(h.combo) end
    if PR.auras then ns.Auras.HideSample(PR.auras) end
    h:Hide()
    PR.UpdateShown()
end

DUI.RegisterTestPart("personal", "Personal display", 45, function()
    local cfg = db()
    return cfg ~= nil and cfg.enabled == true
end)

-- The layout editor shows the display while a group it edits follows it. One switched off stays hidden.
DUI.On("RevealFrame", function(key, on)
    if key ~= PR.KEY then return end
    local cfg = db()
    DUI.Fade.Show(PR.FADE, "cdm", on and cfg ~= nil and cfg.enabled == true)
end)
