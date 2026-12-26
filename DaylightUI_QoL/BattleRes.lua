-- Battle res tracker (retail): how many battle resurrections the group has left
-- and when the next one comes, on a small icon. In a Mythic+ key and a raid's
-- boss fights the whole group shares them, and the game gives everyone the
-- shared count when asked about Rebirth, whatever their class.
--
-- The count and the time are secret there, so they go whole to a text, a bar and
-- a cooldown that take them. Gray at none works the same way: the lit icon lies
-- over a gray one, inside a window as wide as a bar holding the count.

local _, ns = ...
local DUI = DaylightUI
local Style, Motion = DUI.Style, DUI.Motion

local BattleRes = {}
ns.BattleRes = BattleRes
ns.features[#ns.features + 1] = BattleRes

BattleRes.SPELL = 20484       -- Rebirth
BattleRes.SIZE = 38
BattleRes.TEXT = 14
BattleRes.SWIPE = 0.5         -- how dark the part of the clock still to come is
BattleRes.EVERY = 1           -- seconds between looks: no event is promised for a shared charge
BattleRes.MOVER = "qol.battleres"
BattleRes.TEST_PART = "battleres"
BattleRes.HOME = { "TOPLEFT", nil, "TOPLEFT", 250, -170 }  -- above the raid frames, right of the party
BattleRes.SAMPLE = { count = 2, left = 254, total = 600 }

local mod, f, wired, ticker, fight

local function enabled() return DUI.IS_RETAIL and mod and mod.db and mod.db.battleRes == true end

local function build()
    if f then return end
    f = CreateFrame("Frame", "DaylightUIBattleRes", UIParent)
    f:SetSize(BattleRes.SIZE, BattleRes.SIZE)
    f:Hide()
    Style.Shell(f)
    local art = C_Spell.GetSpellTexture(BattleRes.SPELL)
    f.gray = f:CreateTexture(nil, "ARTWORK")
    f.gray:SetAllPoints(f)
    f.gray:SetTexture(art)
    f.gray:SetDesaturated(true)
    f.gray:SetVertexColor(0.55, 0.55, 0.55, 1)
    Style.CropIcon(f.gray)
    -- One or more: full. None: empty. Only its fill's width is used.
    f.gauge = CreateFrame("StatusBar", nil, f)
    f.gauge:SetAllPoints(f)
    f.gauge:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    f.gauge:GetStatusBarTexture():SetAlpha(0)
    f.gauge:SetMinMaxValues(0, 1)
    f.gauge:SetValue(0)
    f.window = CreateFrame("Frame", nil, f)
    f.window:SetClipsChildren(true)
    f.window:SetAllPoints(f.gauge:GetStatusBarTexture())
    f.lit = f.window:CreateTexture(nil, "ARTWORK")
    f.lit:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.lit:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    f.lit:SetTexture(art)
    Style.CropIcon(f.lit)
    -- The time until the next one.
    f.clock = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.clock:SetAllPoints(f)
    f.clock:SetFrameLevel(f:GetFrameLevel() + 3)
    f.clock:SetDrawEdge(false)
    f.clock:SetDrawBling(false)
    f.clock:SetSwipeColor(0, 0, 0, BattleRes.SWIPE)
    local rule = Style.ClockFormatter()
    if rule then DUI.SafeCall(f.clock.SetCountdownFormatter, f.clock, rule) end
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints(f)
    top:SetFrameLevel(f.clock:GetFrameLevel() + 2)
    f.count = Style.Text(top, BattleRes.TEXT, "RIGHT")
    f.count:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    DUI.Movers.Register(f, BattleRes.MOVER, "Battle res tracker", BattleRes.HOME, { active = enabled })
end

local function dress()
    Style.InkText(f.count, "VALUE")
    local time = f.clock:GetCountdownFontString()
    if type(time) == "table" then
        Style.DressText(time, BattleRes.TEXT)
        Style.InkText(time, "VALUE")
    end
end

local function sampleWanted()
    if DUI.testMode and DUI.TestPartShown(BattleRes.TEST_PART) then return true end
    return DUI.Movers.unlocked == true
end

-- A key running, or a raid's boss fight. Elsewhere there is no shared count: a
-- druid would see their own Rebirth.
local function active()
    local _, kind = GetInstanceInfo()
    if kind == "party" then return C_ChallengeMode.IsChallengeModeActive() == true end
    return kind == "raid" and fight == true
end

local function paint()
    local info = C_Spell.GetSpellCharges(BattleRes.SPELL)
    if type(info) ~= "table" or type(info.currentCharges) == "nil" then return false end
    f.count:SetText(info.currentCharges)
    f.gauge:SetValue(info.currentCharges)
    local left = info.isActive == true and C_Spell.GetSpellChargeDuration(BattleRes.SPELL) or nil
    if left then f.clock:SetCooldownFromDurationObject(left, true) else f.clock:Clear() end
    return true
end

local function paintSample()
    local s = BattleRes.SAMPLE
    f.count:SetText(s.count)
    f.gauge:SetValue(s.count)
    f.clock:SetCooldown(GetTime() - (s.total - s.left), s.total)
end

local function tick(on)
    if on and not ticker then
        ticker = C_Timer.NewTicker(BattleRes.EVERY, function() DUI.SafeCall(BattleRes.Update) end)
    elseif not on and ticker then
        ticker:Cancel()
        ticker = nil
    end
end

function BattleRes.Update()
    if not enabled() then
        tick(false)
        if f then Motion.AlphaTo(f, 0, 0, true) end
        return
    end
    local live = active()
    tick(live)
    local sample = not live and sampleWanted()
    local shown
    if live then shown = paint() elseif sample then paintSample() shown = true end
    if shown then
        Motion.AlphaTo(f, 1, Motion.FAST)
    else
        Motion.AlphaTo(f, 0, Motion.FAST, true)
    end
end

local function wire()
    if wired then return end
    wired = true
    DUI.RegisterEvent("ENCOUNTER_START", function() fight = true BattleRes.Update() end)
    DUI.RegisterEvent("ENCOUNTER_END", function() fight = false BattleRes.Update() end)
    -- A /reload in the middle of a boss fight never hears it start.
    DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function()
        fight = C_InstanceEncounter.IsEncounterInProgress() == true
        BattleRes.Update()
    end)
    for _, e in ipairs({ "CHALLENGE_MODE_START", "CHALLENGE_MODE_COMPLETED", "CHALLENGE_MODE_RESET" }) do
        DUI.RegisterEvent(e, function() BattleRes.Update() end)
    end
    DUI.RegisterEvent("SPELL_UPDATE_CHARGES", function() if ticker then BattleRes.Update() end end)
    DUI.RegisterTestPart(BattleRes.TEST_PART, "Battle res tracker", 99, enabled)
    DUI.On("TestModeChanged", BattleRes.Update)
    DUI.On("TestPartChanged", function(key) if key == BattleRes.TEST_PART then BattleRes.Update() end end)
    DUI.On("UnlockChanged", BattleRes.Update)
    DUI.On("StyleChanged", function() if f then dress() end end)
end

-- Built the first time it's switched on: most players never do.
local function apply(m)
    mod = m
    if enabled() then
        if not wired then fight = C_InstanceEncounter.IsEncounterInProgress() == true end
        build()
        dress()
        wire()
    end
    if wired then BattleRes.Update() end
end
BattleRes.Enable = apply
BattleRes.Refresh = apply
