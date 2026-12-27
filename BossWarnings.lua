-- The game's boss warnings ("Shadow Crash is coming for Navani!") in Daylight
-- UI's look: an angled panel with the ability's icon and a line running out
-- along its bottom. Up to three stack, the newest on top. The game writes the
-- sentence, and nearly all of it is secret: it is only ever handed on.

local _, DUI = ...
local Style, Motion, Pixel = DUI.Style, DUI.Motion, DUI.Pixel
local BT = DUI.BossTimeline

local BW = {}
DUI.BossWarnings = BW

DUI.DB.GENERAL_DEFAULTS.bossWarnings = {
    enabled = DUI.ForGame(false, true),
    width = 420, height = 38, textSize = 15,
    icon = true, drain = true,
    alpha = 1,
    tip = "cursor",     -- cursor | default | off
}

BW.KEY = "boss.warnings"
BW.HOME = { "TOP", nil, "TOP", 0, -40 }   -- where the game puts its most important ones
BW.MAX, BW.GAP = 3, 6
BW.CUT = 16 / 38
BW.EDGE = { 0.89, 0.325, 0.302 }
BW.TEXT = { 1, 0.604, 0.565 }
BW.LINE, BW.DRAIN = 1, 3
BW.FRAMES = { "CriticalEncounterWarnings", "MediumEncounterWarnings", "MinorEncounterWarnings" }

local function db() return DUI:Get("general", "bossWarnings") end
local function ask(name, ...)
    local fn = type(C_EncounterWarnings) == "table" and C_EncounterWarnings[name]
    if type(fn) ~= "function" then return nil end
    local ok, v = DUI.SafeReturn(fn, ...)
    if ok then return v end
end
function BW.Available() return ask("IsFeatureAvailable") == true end
function BW.On() return BW.Available() and db().enabled == true end

local holder, sampling
local stack, free = {}, {}      -- stack[1] is the newest
local listener = CreateFrame("Frame")

-- A panel

local leave
local function onEnter(p)
    local how, spell = db().tip, p.spell
    if how == "off" or type(spell) == "nil" then return end
    if how == "cursor" then GameTooltip:SetOwner(p, "ANCHOR_CURSOR_RIGHT")
    else GameTooltip_SetDefaultAnchor(GameTooltip, p) end
    -- The spell is secret, and the tooltip may refuse it.
    if pcall(GameTooltip.SetSpellByID, GameTooltip, spell) then GameTooltip:Show() else GameTooltip:Hide() end
end
local function onLeave(p)
    if GameTooltip:IsOwned(p) then GameTooltip:Hide() end
    if p.over then leave(p) end
end

-- The line runs out with the warning's time. One the mouse is on stays until
-- the mouse leaves.
local function onUpdate(p, dt)
    p.gone = p.gone + dt
    local left = math.max(0, 1 - p.gone / p.lasts)
    p.line:SetWidth(math.max(0.01, p.room * left))
    if left > 0 then return end
    p:SetScript("OnUpdate", nil)
    if p:IsMouseMotionFocus() then p.over = true else leave(p) end
end

function BW.NewPanel(parent)
    local p = CreateFrame("Frame", nil, parent)
    p.shellOpts = { borderColor = BW.EDGE, borderPx = BW.LINE, flat = true, noBevel = true, cornerPx = 0, bgAlpha = 0.95,
        glowFrom = { glowPart = "soft", glowColor = "border", glowPx = 8, glowAlpha = 0.45 } }
    Style.Shell(p, p.shellOpts)
    p.glow = p:CreateTexture(nil, "ARTWORK", nil, -1)
    p.glow:SetTexture(Style.AURA_HALO)
    p.glow:SetBlendMode("ADD")
    DUI.Palette.Paint(p.glow, "SetVertexColor", BW.EDGE, 1)
    p.icon = p:CreateTexture(nil, "ARTWORK")
    Style.CropIcon(p.icon)
    p.line = p:CreateTexture(nil, "ARTWORK", nil, 1)
    p.line:SetColorTexture(BW.EDGE[1], BW.EDGE[2], BW.EDGE[3], 1)
    Style.Clip(p, p.line, "inner")
    p.text = Style.Text(p, Style.SIZE.head, "LEFT")
    p.text:SetMaxLines(2)
    p:SetMouseClickEnabled(false)
    p:SetScript("OnEnter", onEnter)
    p:SetScript("OnLeave", onLeave)
    return p
end

function BW.Dress(p)
    local c = db()
    local w, h = tonumber(c.width) or 420, tonumber(c.height) or 38
    p:SetSize(w, h)
    Style.LayoutShell(Style.GetShell(p))
    local cut = Pixel.Snap(p, h * BW.CUT)
    Style.Slant(p, "right", cut)
    local T = Pixel.Px(p, BW.LINE) + 1
    local side, icon = h - 8, c.icon ~= false
    p.icon:SetShown(icon)
    p.glow:SetShown(icon)
    p.icon:SetSize(side, side)
    p.icon:ClearAllPoints()
    p.icon:SetPoint("LEFT", p, "LEFT", 4, 0)
    p.glow:ClearAllPoints()
    p.glow:SetPoint("CENTER", p.icon, "CENTER")
    p.glow:SetSize(side * 1.8, side * 1.8)
    p.line:ClearAllPoints()
    p.line:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", T, T)
    p.line:SetHeight(BW.DRAIN)
    p.line:SetShown(c.drain ~= false)
    p.room = w - 2 * T - cut
    Style.SetTextSize(p.text, tonumber(c.textSize) or Style.SIZE.head)
    p.text:ClearAllPoints()
    p.text:SetPoint("LEFT", p, "LEFT", icon and side + 16 or 12, 0)
    p.text:SetPoint("RIGHT", p, "RIGHT", -cut - 4, 0)
end

local function place(p, y)
    p.y = y
    p:ClearAllPoints()
    p:SetPoint("TOP", holder, "TOP", 0, -y)
end

local function arrange()
    local step = (tonumber(db().height) or 38) + BW.GAP
    for i, p in ipairs(stack) do
        local y = (i - 1) * step
        if p.y ~= y then Motion.Tween(p, p.y or y, y, Motion.NORMAL, function(v) place(p, v) end) end
    end
end

function leave(p, snap)
    for i, q in ipairs(stack) do if q == p then table.remove(stack, i) break end end
    p:SetScript("OnUpdate", nil)
    p:EnableMouseMotion(false)
    p.over, p.leaving = nil, true
    Motion.AlphaTo(p, 0, snap and 0 or Motion.NORMAL, true)
    free[#free + 1] = p
    arrange()
end

local function take()
    -- One still fading out is left to finish while another is free.
    for i, p in ipairs(free) do
        if not p:IsShown() then return table.remove(free, i) end
    end
    if #free > BW.MAX then return table.remove(free, 1) end
    return BW.NewPanel(holder)
end

-- The target's name in their class color, whole: neither may be looked at.
local function targetName(info)
    local wrap = C_ColorUtil and C_ColorUtil.WrapTextInColor
    if type(info.targetGUID) == "nil" or not wrap then return info.targetName end
    local ok, out = pcall(function()
        local _, class = GetPlayerInfoByGUID(info.targetGUID)
        return wrap(info.targetName, C_ClassColor.GetClassColor(class))
    end)
    -- The name is secret: only its type may be asked, never what it is.
    if ok and type(out) ~= "nil" then return out end
    return info.targetName
end

function BW.Fill(p, info)
    p.spell = info.tooltipSpellID
    p.icon:SetTexture(info.iconFileID)
    p.text:SetFormattedText(info.text, info.casterName, targetName(info))
    if type(info.color) == "table" and not DUI.IsSecret(info.color) and info.color.GetRGB then p.text:SetTextColor(info.color:GetRGB())
    else DUI.Palette.Paint(p.text, "SetTextColor", BW.TEXT, 1) end
    p.glow:SetAlphaFromBoolean(info.isDeadly, 1, 0)
end

function BW.Show(info)
    if not holder then return end
    while #stack >= BW.MAX do leave(stack[#stack]) end
    local p = take()
    BW.Dress(p)
    BW.Fill(p, info)
    p.leaving, p.over, p.gone, p.lasts = nil, nil, 0, info.duration
    p.line:SetWidth(p.room)
    p:EnableMouseMotion(true)
    p:SetFrameLevel(holder:GetFrameLevel() + 2)
    table.insert(stack, 1, p)
    Motion.Tween(p, 0, 0, 0)
    place(p, 0)
    Motion.HoldAlpha(p, 0)
    Motion.AlphaTo(p, 1, Motion.FAST)
    -- A warning with no time stays until it's cleared.
    p:SetScript("OnUpdate", info.duration > 0 and onUpdate or nil)
    arrange()
    return p
end

function BW.ClearAll(snap)
    for i = #stack, 1, -1 do leave(stack[i], snap) end
end

local function say(p, info)
    local c = ChatTypeInfo and ChatTypeInfo.RAID_BOSS_EMOTE or { r = 1, g = 0.87, b = 0 }
    DEFAULT_CHAT_FRAME:AddMessage("|T" .. info.iconFileID .. ":20:20|t " .. p.text:GetText(), c.r, c.g, c.b, c.id)
end

local function onEvent(_, event, info)
    if event == "CLEAR_BOSS_EMOTES" then
        if not sampling then BW.ClearAll() end
        return
    end
    if sampling or not info.shouldShowWarning or ask("IsFeatureEnabled") ~= true then return end
    if info.severity < (tonumber(C_CVar.GetCVar("encounterWarningsLevel")) or 0) then return end
    local p = BW.Show(info)
    if info.shouldPlaySound then ask("PlaySound", info.severity) end
    if info.shouldShowChatMessage then DUI.SafeCall(say, p, info) end
end

DUI.WithLanguage(function()
    BW.SAMPLE = { text = DUI.L["%s is coming for %s!"], casterName = "Shadow Crash", targetName = "Navani", iconFileID = 136201,
        isDeadly = true, duration = 0, severity = 2 }
end)

local function listen(on)
    if on == (listener.on == true) then return end
    listener.on = on
    if on then
        listener:RegisterEvent("ENCOUNTER_WARNING")
        listener:RegisterEvent("CLEAR_BOSS_EMOTES")
    else listener:UnregisterAllEvents() end
end

function BW.Refresh()
    if not holder then return end
    local on = BW.On()
    listen(on)
    local c = db()
    holder:SetSize(tonumber(c.width) or 420, tonumber(c.height) or 38)
    holder:SetAlpha(tonumber(c.alpha) or 1)
    for _, p in ipairs(stack) do BW.Dress(p) end
    arrange()
    local want = on and ((DUI.testMode and DUI.TestPartShown("bosswarnings")) or DUI.Movers.unlocked) and true or false
    if want ~= (sampling == true) then
        sampling = want or nil
        BW.ClearAll(want)
        if want then BW.Show(BW.SAMPLE) end
    elseif not on then BW.ClearAll() end
    for _, name in ipairs(BW.FRAMES) do BT.PutAway(_G[name], on) end
end

function BW.Stack() return stack end

DUI.On("Login", function()
    if not BW.Available() then return end
    listener:SetScript("OnEvent", onEvent)
    holder = CreateFrame("Frame", "DaylightUIBossWarnings", UIParent)
    holder:SetSize(420, 38)
    DUI.Movers.Register(holder, BW.KEY, "Boss warnings", BW.HOME, { active = BW.On })
    DUI.RegisterTestPart("bosswarnings", "Boss warnings", 89, BW.On)
    BW.Refresh()
end)
for _, e in ipairs({ "TestModeChanged", "TestPartChanged", "UnlockChanged", "StyleChanged" }) do DUI.On(e, function() BW.Refresh() end) end
DUI.On("SettingChanged", function(scope, path, value)
    if scope ~= "general" or type(path) ~= "string" or path:sub(1, 13) ~= "bossWarnings." then return end
    if path == "bossWarnings.enabled" and value == true and holder then BT.WakeGame("combatWarningsEnabled", "encounterWarningsEnabled") end
    BW.Refresh()
end)
