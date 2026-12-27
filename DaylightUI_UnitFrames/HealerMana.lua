-- Healer mana: a small list with a bar for each healer in your group, so you
-- see when to wait before a pull. You aren't on it, your own mana is on your
-- frame. The rows keep the group's order: in a fight other players' mana is
-- secret, so it can be drawn but never sorted or compared.

local _, ns = ...
local DUI = DaylightUI
local Style, Motion, Pixel = DUI.Style, DUI.Motion, DUI.Pixel
local UF = ns.UF
local L = DUI.L
local isSecret = DUI.IsSecret

local HM = {}
ns.HealerMana = HM

HM.KEY = "unitframes.healermana"
HM.HOME = { "LEFT", nil, "LEFT", 24, -170 }
HM.MAX = 8                   -- the most healers listed
HM.ROOM = 3                  -- rows the unlock handle covers
HM.LEAN = 8 / 18             -- the angled end's width for the bar's height
HM.EASE = 0.04               -- mana above the low mark over which the red comes in
HM.LOW = { { 0.353, 0.082, 0.071 }, { 0.847, 0.345, 0.290 } }
HM.LOW_TEXT = { 1, 0.69, 0.65 }
HM.SAMPLES = {
    { name = "Lift", class = "PRIEST", mana = 0.82 },
    { name = "Rock", class = "DRUID", mana = 0.41 },
    { name = "Peet", class = "SHAMAN", mana = 0.12 },
}

local MANA = Enum.PowerType and Enum.PowerType.Mana or 0
local holder, rows, cfg
local units = {}
local fighting = false

local function plain(v) if isSecret(v) then return nil end return v end

-- The two curves for the low mark: how much the red bar shows, and the
-- percent's color. Made again when the mark changes.
local curves = {}
local function lowCurves(low)
    if curves.low == low then return curves.alpha, curves.color end
    curves.low, curves.alpha, curves.color = low, nil, nil
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and C_CurveUtil.CreateColorCurve and CreateColor) then return end
    local linear = Enum.LuaCurveType and Enum.LuaCurveType.Linear
    local a, c = C_CurveUtil.CreateCurve(), C_CurveUtil.CreateColorCurve()
    if linear then a:SetType(linear); c:SetType(linear) end
    local v, t = Style.INK.VALUE, HM.LOW_TEXT
    local red, white = CreateColor(t[1], t[2], t[3], 1), CreateColor(v[1], v[2], v[3], 1)
    local past = math.min(1, low + HM.EASE)
    a:AddPoint(0, 1); a:AddPoint(low, 1); a:AddPoint(past, 0)
    c:AddPoint(0, red); c:AddPoint(low, red); c:AddPoint(past, white)
    if past < 1 then a:AddPoint(1, 0); c:AddPoint(1, white) end
    curves.alpha, curves.color = a, c
    return a, c
end

local function lowMark() return math.max(0, math.min(100, tonumber(cfg and cfg.low) or 30)) / 100 end

-- Mana

local function word(r, text)
    r.value:SetText(text)
    Style.InkText(r.value, "OFF")
    r.bar:SetAlpha(0.35)
    r.low:SetAlpha(0)
end

local function paintSample(r, s)
    Style.SetBarRange(r.bar, 0, 1)
    Style.SetBarRange(r.low, 0, 1)
    r.bar:SetValue(s.mana)
    r.low:SetValue(s.mana)
    r.bar:SetAlpha(1)
    local low = s.mana <= lowMark()
    r.low:SetAlpha(low and 1 or 0)
    r.value:SetFormattedText("%.0f%%", s.mana * 100)
    if low then DUI.Palette.Paint(r.value, "SetTextColor", HM.LOW_TEXT, 1) else Style.InkText(r.value, "VALUE") end
end

local function paintMana(r, instant)
    if r.sample then return paintSample(r, r.sample) end
    local u = r.unit
    if not u then return end
    if plain(UnitIsConnected(u)) == false then return word(r, PLAYER_OFFLINE or L["Offline"]) end
    if plain(UnitIsDeadOrGhost(u)) == true then return word(r, DEAD or L["Dead"]) end
    local cur, max = UnitPower(u, MANA), UnitPowerMax(u, MANA)
    for _, bar in ipairs({ r.bar, r.low }) do
        Style.SetBarRange(bar, 0, max)
        Style.SetBarValue(bar, cur, instant)
    end
    r.bar:SetAlpha(1)
    r.value:SetFormattedText("%.0f%%", UnitPowerPercent(u, MANA, false, CurveConstants.ScaleTo100))
    local alpha, color = lowCurves(lowMark())
    if not alpha then
        r.low:SetAlpha(0)
        return Style.InkText(r.value, "VALUE")
    end
    r.low:SetAlpha(UnitPowerPercent(u, MANA, false, alpha))
    r.value:SetTextColor(UnitPowerPercent(u, MANA, false, color):GetRGB())
end

local function paintName(r)
    local s = r.sample
    local name, class
    if s then
        name, class = s.name, s.class
    elseif r.unit then
        name, class = DUI.UnitName(r.unit, "raid"), select(2, UnitClass(r.unit))
    end
    if type(name) == "nil" then name = "" end
    r.name:SetText(name)
    r.name:SetTextColor(Style.ClassTextColor(class))
end

-- Rows

local function onEvent(r, event, _, power)
    if event == "UNIT_POWER_UPDATE" and power ~= "MANA" then return end
    if event == "UNIT_NAME_UPDATE" then return paintName(r) end
    paintMana(r)
end

local EVENTS = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_NAME_UPDATE" }

local function makeRow()
    local r = CreateFrame("Frame", nil, holder)
    r.shellOpts = {}
    Style.Shell(r, r.shellOpts)
    r.bar = Style.Bar(r)
    -- The low color lies over the bar with the same mana, shown by the curve.
    r.low = Style.Bar(r)
    Style.BarBack(r.low):Hide()
    r.low:SetAllPoints(r.bar)
    r.low:SetFrameLevel(r.bar:GetFrameLevel() + 1)
    r.over = CreateFrame("Frame", nil, r)
    r.over:SetAllPoints(r)
    r.over:SetFrameLevel(r.bar:GetFrameLevel() + 4)
    r.name = Style.Text(r.over, Style.SIZE.small, "LEFT")
    r.name:SetWordWrap(false)
    r.value = Style.Text(r.over, Style.SIZE.small, "RIGHT")
    r:SetScript("OnEvent", onEvent)
    r:Hide()
    return r
end

local function watch(r, unit)
    if r.watching == unit then return end
    r.watching = unit
    r:UnregisterAllEvents()
    if not unit then return end
    for _, e in ipairs(EVENTS) do r:RegisterUnitEvent(e, unit) end
end

local function rowTall() return (tonumber(cfg.height) or 18) + 2 * holder.edge end

local function place(r, y)
    r.y = y
    local at = cfg.growUp and "BOTTOMLEFT" or "TOPLEFT"
    r:ClearAllPoints()
    r:SetPoint(at, holder, at, 0, cfg.growUp and y or -y)
end

-- A row's size, look and texts. Only from Layout and for a row just made.
local function dress(r)
    local h, tall, T = tonumber(cfg.height) or 18, rowTall(), holder.edge
    UF.WriteShell(Style.GetShell(r), UF.OwnShell(cfg), cfg.shell)
    r:SetSize(tonumber(cfg.width) or 190, tall)
    local cut = Pixel.Snap(r, tall * HM.LEAN)
    Style.Slant(r, "right", cut)
    r.bar:ClearAllPoints()
    r.bar:SetPoint("TOPLEFT", r, "TOPLEFT", T, -T)
    r.bar:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -T, T)
    Style.AngleFill(r.bar, "right", cut * h / tall)
    Style.AngleFill(r.low, "right", cut * h / tall)
    DUI.Gradients.Paint(r.bar, "MANA")
    local lo, hi = HM.LOW[1], HM.LOW[2]
    r.low:SetStatusBarColor(1, 1, 1, 1)
    r.low:GetStatusBarTexture():SetGradient(DUI.Gradients.Orientation(), CreateColor(lo[1], lo[2], lo[3], 1),
        CreateColor(hi[1], hi[2], hi[3], 1))
    local size = math.max(6, tonumber(cfg.textSize) or Style.SIZE.body)
    Style.SetTextSize(r.name, size)
    Style.SetTextSize(r.value, size)
    r.value:ClearAllPoints()
    r.value:SetPoint("RIGHT", r.bar, "RIGHT", -cut, 0)
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", r.bar, "LEFT", 7, 0)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
end

-- Glides a row already up to its spot, or fades a new one in there. A changed
-- setting (fresh) places it at once.
local function show(r, y, fresh)
    local up = r:IsShown() and r.y and not r.leaving
    r.leaving = nil
    if up and not fresh and r.y == y then return end
    Motion.Tween(r, up and r.y or y, y, fresh and 0 or Motion.NORMAL, function(v) place(r, v) end)
    if up then return end
    r:Show()
    Motion.Tween(r.over, 0, 1, Motion.FAST, function(a) r:SetAlpha(a) end)
end

local function leave(r)
    watch(r, nil)
    if not r:IsShown() or r.leaving then return end
    r.leaving = true
    Motion.Tween(r.over, r:GetAlpha(), 0, Motion.FAST, function(a) r:SetAlpha(a) end, function()
        if not r.leaving then return end
        r.leaving, r.unit, r.sample, r.y = nil, nil, nil, nil
        r:Hide()
    end)
end

-- Who

local function healer(u)
    return UnitExists(u) and plain(UnitGroupRolesAssigned(u)) == "HEALER" and plain(UnitIsUnit(u, "player")) ~= true
end

-- The healers' unit tokens in the group's order, none where the settings
-- keep the list away.
function HM.Healers()
    wipe(units)
    if not (cfg and cfg.enabled) or (cfg.onlyCombat and not fighting) then return units end
    local raid = IsInRaid()
    if not raid and not IsInGroup() then return units end
    if cfg.showIn == "party" and raid or cfg.showIn == "raid" and not raid then return units end
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        if healer(u) then units[#units + 1] = u end
        if #units == HM.MAX then break end
    end
    return units
end

local function sampling() return HM.testing and cfg and cfg.enabled end

-- Lays the rows out for who heals now. fresh: every row is painted again.
function HM.Update(fresh)
    if not holder then return end
    local samples = sampling() and HM.SAMPLES or nil
    local list = samples or HM.Healers()
    local step = rowTall() + (tonumber(cfg.spacing) or 0)
    for i = 1, math.max(#list, #rows) do
        local who, r = list[i], rows[i]
        if who and not r then
            r = makeRow()
            rows[i] = r
            dress(r)
        end
        if who then
            local unit, sample = not samples and who or nil, samples and who or nil
            local new = fresh or r.unit ~= unit or r.sample ~= sample or not r:IsShown()
            r.unit, r.sample = unit, sample
            watch(r, unit)
            -- A token can hold someone else after the roster moved.
            paintName(r)
            paintMana(r, new)
            show(r, (i - 1) * step, fresh)
        else
            leave(r)
        end
    end
end

function HM.Rows() return rows or {} end

function HM.Create()
    holder = CreateFrame("Frame", "DaylightUIHealerMana", UIParent)
    HM.holder, rows = holder, {}
    holder:SetSize(190, 90)
    holder.edge = 0
    DUI.Movers.Register(holder, HM.KEY, "Healer Mana", HM.HOME, { active = function() return cfg ~= nil and cfg.enabled == true end })
    -- It leaves with the unit frames while they're hushed, by a campfire.
    local list = { holder }
    DUI.Fade.Register{ key = "UnitFrames.healermana", scope = "UnitFrames", page = "UnitFrames.party",
        frames = function() return list end, float = false }
    -- A filling raid sends these by the dozen: once a frame is enough.
    local waiting = false
    local function later()
        if waiting then return end
        waiting = true
        C_Timer.After(0, function() waiting = false; HM.Update() end)
    end
    for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "PLAYER_ENTERING_WORLD" }) do
        DUI.RegisterEvent(e, later)
    end
    DUI.RegisterEvent("PLAYER_REGEN_DISABLED", function() fighting = true; HM.Update() end)
    DUI.RegisterEvent("PLAYER_REGEN_ENABLED", function() fighting = false; HM.Update() end)
end

function HM.Layout(db)
    if not holder or type(db) ~= "table" then return end
    cfg = db
    fighting = InCombatLockdown() and true or false
    local own = UF.OwnShell(cfg)
    holder.edge = Pixel.Px(holder, own and tonumber(own.borderPx) or DUI.DB.General().borderPx)
    local tall, gap = rowTall(), tonumber(cfg.spacing) or 0
    holder:SetSize(tonumber(cfg.width) or 190, HM.ROOM * tall + (HM.ROOM - 1) * gap)
    for _, r in ipairs(rows) do dress(r) end
    HM.Update(true)
end

function HM.ShowSample() HM.testing = true; HM.Update(true) end
function HM.HideSample() HM.testing = nil; HM.Update(true) end

DUI.RegisterTestPart("healermana", "Healer mana", 65, function()
    local d = ns.module and ns.module.db
    return d ~= nil and d.healerMana.enabled == true
end)
