-- What an arena opponent has beside their frame on retail, as on the game's own:
-- their crowd control trinket and its cooldown, the crowd control on them, and the
-- game's tray of diminishing returns. Also the rows for an opponent with no unit
-- to show: their spec before the match starts, and while they're out of sight.
--
-- In a match almost everything here is secret, so it goes straight into the
-- setters and is never compared.

local _, ns = ...
local DUI = DaylightUI
local Style, Motion = DUI.Style, DUI.Motion
local isSecret = DUI.IsSecret
local UF, Auras, Arena = ns.UF, ns.Auras, ns.Arena

local AP = {}
ns.ArenaParts = AP

AP.CC_GAP = 6          -- between the frame's left end and the crowd control icon
AP.TRINKET_GAP = 24    -- between the portrait ring and the trinket, clear of the level badge
AP.DR_X, AP.DR_Y = 2, -4
AP.TRAY_ICON = 26      -- the game's own icon size in its tray
AP.SHADE = 0.45        -- how dark a spec row's bar gets at its left end
AP.UNSEEN = 0.55       -- how solid an opponent out of sight is (the game's own number)

if not DUI.IS_RETAIL then return end

local I = "Interface\\Icons\\"
AP.SAMPLES = {
    trinket = { icon = I .. "INV_Jewelry_TrinketPVP_01", left = 74, of = 120 },
    cc = { { icon = I .. "Spell_Nature_Polymorph", time = "6s", dispel = "Magic", left = 0.4 } },
    dr = { { icon = I .. "Spell_Frost_Stun", left = 11, of = 16 }, { icon = I .. "Spell_Nature_Polymorph", left = 5, of = 16 } },
}

local function db() return ns.module and ns.module.db end
local function num(v) return tonumber(v) or 0 end
local function pvp(name) return C_PvP and C_PvP[name] end

-- A square icon in Daylight UI's look with the game's countdown on it.
local function icon(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:EnableMouse(false)
    Style.Shell(f, { lean = true, borderPx = 2 })
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints(f)
    Style.CropIcon(f.icon)
    f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.cd:SetAllPoints(f)
    f.cd:SetDrawEdge(false)
    if f.cd.SetDrawBling then f.cd:SetDrawBling(false) end
    f.cd:EnableMouse(false)
    Auras.StyleSwipe(f.cd, true)
    f:Hide()
    return f
end

local function sampleIcon(f, s)
    f.icon:SetTexture(s.icon)
    f.cd:SetCooldown(GetTime() - (s.of - s.left), s.of)
    f:Show()
end

-- Trinket -------------------------------------------------------------

local function trinketCooldown(t)
    local get = pvp("GetArenaCrowdControlDuration")
    local d = get and get(t.unit)
    if type(d) ~= "nil" then t.cd:SetCooldownFromDurationObject(d, true) else t.cd:Clear() end
end

-- spell may be secret, and then it's a real one.
local function trinketSpell(t, spell)
    if type(spell) == "nil" or (not isSecret(spell) and spell <= 0) then
        t.has = false
        t:Hide()
        return
    end
    t.has = true
    t.icon:SetTexture((C_Spell.GetSpellTexture(spell)))
    trinketCooldown(t)
    t:SetShown(t.on == true)
end

function AP.RefreshTrinket(b)
    local t = b.trinket
    if not t or not t.unit or b.test or not UnitExists(t.unit) then return end
    local get, ask = pvp("GetArenaCrowdControlInfo"), pvp("RequestCrowdControlSpell")
    trinketSpell(t, get and get(t.unit))
    if ask then ask(t.unit) end   -- answered by ARENA_CROWD_CONTROL_SPELL_UPDATE
end

local function makeTrinket(b, unit)
    local t = icon(b)
    b.trinket, t.unit = t, unit
    if not unit then return t end
    t:RegisterUnitEvent("ARENA_CROWD_CONTROL_SPELL_UPDATE", unit)
    t:RegisterEvent("ARENA_COOLDOWNS_UPDATE")
    t:SetScript("OnEvent", function(self, event, _, spell)
        if b.test then return end
        if event == "ARENA_COOLDOWNS_UPDATE" then
            if self.has then trinketCooldown(self) end
        else
            trinketSpell(self, spell)
        end
    end)
    b:HookScript("OnShow", function() AP.RefreshTrinket(b) end)
    return t
end

-- Crowd control -------------------------------------------------------

local function makeCC(b, unit, cfg)
    local h = CreateFrame("Frame", nil, b)
    b.cc = h
    if not unit then
        h.box = Auras.Plain(h)
    else
        h.box = Auras.OneIcon(h, "gcc", unit, "DaylightUI" .. (unit:gsub("^a", "A")) .. "Control", cfg.size)
        if h.box then ns.FadeWith(b, h.box) end
    end
    return h
end

-- Diminishing returns -------------------------------------------------

-- The tray can only be the game's: what it tracks is secret in a match, and only
-- the game's own code can sort it. So its tray is moved here, and keeps itself.
-- What shows or hides it is always this holder's parent, the game's unit watch:
-- shown from addon code the tray would run its setup as addon code, and stop.
function AP.ClaimTrays()
    local game = _G.CompactArenaFrame
    local members = type(game) == "table" and game.memberUnitFrames
    if type(members) ~= "table" then return end
    DUI.AfterCombat(function()
        for i, b in ipairs(Arena.buttons) do
            local tray = type(members[i]) == "table" and members[i].SpellDiminishStatusTray
            if type(tray) == "table" and b.dr and b.dr.tray ~= tray then
                b.dr.tray = tray
                tray:SetParent(b.dr)
                tray:ClearAllPoints()
                tray:SetPoint("TOPLEFT", b.dr, "TOPLEFT", 0, 0)
            end
        end
        local d = db()
        if d then
            for _, b in ipairs(Arena.buttons) do AP.SizeTray(b, d.arena) end
        end
    end, "unitframes:arenaTrays")
end

function AP.SizeTray(b, cfg)
    local tray = b.dr and b.dr.tray
    if not tray then return end
    local s = num(cfg.dr.size) / AP.TRAY_ICON
    if s > 0 and tray:GetScale() ~= s then tray:SetScale(s) end
end

-- Layout --------------------------------------------------------------

-- How far the icons stand out past each end, for a cast bar beside the frame.
local function room(b, cfg)
    local r = b.sideRoom or {}
    b.sideRoom = r
    r.left = cfg.cc.show and math.max(0, AP.CC_GAP + num(cfg.cc.size) - num(cfg.cc.x)) or 0
    r.right = cfg.trinket.show and math.max(0, AP.TRINKET_GAP + num(cfg.trinket.size) + num(cfg.trinket.x)) or 0
end

-- Every icon of frame b from the settings. unit nil: a sample frame, whose
-- icons never listen to a real one. Out of combat only (Stack:Layout).
function AP.Layout(b, d, unit)
    local cfg = d.arena
    room(b, cfg)
    local t = b.trinket or makeTrinket(b, unit)
    t.on = cfg.trinket.show == true
    t:SetSize(num(cfg.trinket.size), num(cfg.trinket.size))
    t:ClearAllPoints()
    t:SetPoint("LEFT", b, "RIGHT", (b.ringReach or 0) + AP.TRINKET_GAP + num(cfg.trinket.x), num(cfg.trinket.y))
    Style.Shell(t, { lean = true, borderPx = 2 })
    if not t.on then t:Hide() elseif t.has then t:Show() end

    local h = b.cc or (cfg.cc.show or not unit) and makeCC(b, unit, cfg.cc)
    if h then
        local s = num(cfg.cc.size)
        h:SetSize(s, s)
        h:ClearAllPoints()
        h:SetPoint("RIGHT", b, "LEFT", -AP.CC_GAP + num(cfg.cc.x), num(cfg.cc.y))
        if h.box then Auras.SizeOneIcon(h.box, h, s, cfg.cc.show == true) end
    end

    local dr = b.dr
    if not dr then
        dr = CreateFrame("Frame", nil, b)
        dr:SetSize(1, 1)
        b.dr = dr
    end
    local _, drop = ns.Stacks.AuraRoom(d, "arena")
    dr:ClearAllPoints()
    dr:SetPoint("TOPLEFT", b, "BOTTOMLEFT", AP.DR_X + num(cfg.dr.x), AP.DR_Y - (b.foot or 0) - drop + num(cfg.dr.y))
    AP.SizeTray(b, cfg)
end

-- Samples -------------------------------------------------------------

function AP.ShowSample(b, d)
    local cfg = d.arena
    if cfg.trinket.show then sampleIcon(b.trinket, AP.SAMPLES.trinket) else b.trinket:Hide() end
    if b.cc and b.cc.box then
        Auras.SampleOneIcon(b.cc.box, AP.SAMPLES.cc, cfg.cc.show == true)
    end
    b.drSamples = b.drSamples or {}
    local s = num(cfg.dr.size)
    for i, one in ipairs(AP.SAMPLES.dr) do
        -- On the frame itself: the tray's holder is hidden while samples show.
        local f = b.drSamples[i] or icon(b)
        b.drSamples[i] = f
        f:SetSize(s, s)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", b.dr, "TOPLEFT", (i - 1) * (s + 2), 0)
        f.cd:SetHideCountdownNumbers(s < 20)
        if cfg.dr.show then sampleIcon(f, one) else f:Hide() end
    end
end

function AP.HideSample(b)
    if b.trinket then
        b.trinket.has = false
        b.trinket.cd:Clear()
        b.trinket:Hide()
    end
    if b.cc and b.cc.box then Auras.SampleOneIcon(b.cc.box, nil) end
    for _, f in ipairs(b.drSamples or {}) do f:Hide() end
    if not b.test then AP.RefreshTrinket(b) end
end

-- Spec and out of sight rows ------------------------------------------

AP.rows = {}

-- What a row shows: "prep" (before the match), "unseen", or nil.
function AP.RowState(i, d)
    if not Arena:On(d) then return nil end
    local isArena, active, complete, state = pvp("IsMatchConsideredArena"), pvp("IsMatchActive"), pvp("IsMatchComplete"), pvp("GetActiveMatchState")
    if not (isArena and active and complete and state) or not isArena() then return nil end
    local over = complete()
    if not (active() or over) then return nil end
    local n = GetNumArenaOpponentSpecs and GetNumArenaOpponentSpecs() or 0
    if n == 0 then n = GetNumArenaOpponents and GetNumArenaOpponents() or 0 end
    if i > n then return nil end
    if state() ~= Enum.PvPMatchState.Engaged and not over then
        return d.arena.showPrep and "prep" or nil
    end
    local b = Arena.buttons[i]
    if b:IsShown() then return nil end
    return d.arena.showUnseen and "unseen" or nil
end

-- Built like the frame it stands in for, but a plain one: it comes and goes in
-- the middle of a fight.
local function makeRow(i)
    local spec = Arena.Spec(i)
    spec.marker, spec.range = nil, nil
    local f = CreateFrame("Button", nil, Arena.holder)
    f:EnableMouse(false)
    UF.Build(f, spec)
    f.layerPreview = true
    -- The opponent's class color over the bar's fill, written by the game's numbers.
    -- A gradient refuses a secret color, so a shade over it gives the bar its depth.
    local tint = f.health:CreateTexture(nil, "ARTWORK", nil, 1)
    Style.FollowFill(f.health, tint)
    f.tint = tint
    local shade = f.health:CreateTexture(nil, "ARTWORK", nil, 2)
    shade:SetTexture("Interface\\Buttons\\WHITE8x8")
    shade:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, AP.SHADE), CreateColor(0, 0, 0, 0))
    Style.FollowFill(f.health, shade)
    f.role = f.overlay:CreateTexture(nil, "OVERLAY")
    f.role:SetSize(12, 12)
    f:Hide()
    AP.rows[i] = f
    return f
end

local function drawRow(f, i, what)
    f.test = { name = "", reaction = 2, health = 100, healthValue = 0, power = 0, powerToken = "MANA" }
    UF.ShowSample(f)
    local util = _G.UnitFrameUtil
    local info = util and util.GetArenaOpponentSpecDisplayInfo and util.GetArenaOpponentSpecDisplayInfo(i)
    if type(info) ~= "table" then return false end
    local name = info.specName
    if what == "unseen" then
        local known = UnitName("arena" .. i)
        if type(known) ~= "nil" and (isSecret(known) or known ~= "") and UnitExists("arena" .. i) then name = known end
    end
    UF.WriteName(f, name)
    if f.percentText:IsShown() then f.percentText:SetText(info.className) end
    f.tint:SetTexture(f.health:GetStatusBarTexture():GetTexture() or "Interface\\Buttons\\WHITE8x8")
    f.tint:SetVertexColor(info.barColorR, info.barColorG, info.barColorB)
    if f.portrait and f.portrait:IsShown() then
        f.portrait.icon:SetTexture(info.specIcon)
        local c = Style.ICON_CROP
        f.portrait.icon:SetTexCoord(c[1], c[2], c[3], c[4])
    end
    f.role:ClearAllPoints()
    f.role:SetPoint("RIGHT", f.health, "RIGHT", -(f.ringInset or 0) - 6, 0)
    if util.UpdateArenaOpponentSpecDisplay then util.UpdateArenaOpponentSpecDisplay({ roleIcon = f.role }, i) end
    -- No spec known: the row is there with nothing drawn (the answer may be secret).
    local solid = what == "unseen" and AP.UNSEEN or 1
    if isSecret(info.hasSpec) then f:SetAlphaFromBoolean(info.hasSpec, solid, 0)
    else f:SetAlpha(info.hasSpec and solid or 0) end
    return true
end

function AP.UpdateRows()
    local d = db()
    if not (d and Arena.holder) then return end
    for i, b in ipairs(Arena.buttons) do
        local what = not b.test and AP.RowState(i, d) or nil
        local f = AP.rows[i]
        if what then
            if not f then
                f = makeRow(i)
                AP.LayoutRow(i, d)
            end
            if drawRow(f, i, what) then f:Show() else f:Hide() end
        elseif f then
            f:Hide()
        end
        if f then f.what = what end
    end
end

function AP.LayoutRow(i, d)
    local f, b = AP.rows[i], Arena.buttons[i]
    if not f then return end
    f:SetSize(b:GetSize())
    UF.WearIcons(f, d.portraits)
    UF.Layout(f, d.arena, d.arenaText, true)
    f:ClearAllPoints()
    f:SetPoint("CENTER", b, "CENTER")
end

-- Hooks into the stack ------------------------------------------------

function Arena.Placed(b, d)
    AP.Layout(b, d, b.unitToken)
    if b.test then AP.ShowSample(b, d) end
    for i, one in ipairs(Arena.buttons) do
        if one == b then AP.LayoutRow(i, d) end
    end
end

-- The tray's holder goes first and comes back last, so the tray is never shown
-- or hidden by these (AP.ClaimTrays).
function Arena.Sampled(b, on)
    if on then
        b.dr:Hide()
        AP.ShowSample(b, db())
    else
        AP.HideSample(b)
    end
end

function Arena.Settled(b, d)
    if not b.test then b.dr:SetShown(d.arena.dr.show == true) end
end

-- What an ARENA_OPPONENT_UPDATE says about b: out of sight, the game's own frame
-- gives way to a faint one. Daylight UI's can't be hidden in a fight, so it dims.
function AP.Seen(unit, what)
    local d = db()
    for _, b in ipairs(Arena.buttons) do
        if b.unitToken == unit then
            local dim = what == "unseen" and d and d.arena.showUnseen and AP.UNSEEN or nil
            if b.dimmed ~= dim then
                b.dimmed = dim
                UF.PaintFade(b, b.fadeNow)
            end
            AP.RefreshTrinket(b)
        end
    end
    AP.UpdateRows()
end

function AP.Start()
    for _, e in ipairs({ "ARENA_PREP_OPPONENT_SPECIALIZATIONS", "PVP_MATCH_STATE_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        DUI.RegisterEvent(e, function()
            -- The game makes its arena frame once it's needed.
            if Arena:On(db()) then ns.Blizzard.HideArena() end
            AP.UpdateRows()
        end)
    end
    for _, b in ipairs(Arena.buttons) do
        b:HookScript("OnShow", AP.UpdateRows)
        b:HookScript("OnHide", AP.UpdateRows)
    end
end
