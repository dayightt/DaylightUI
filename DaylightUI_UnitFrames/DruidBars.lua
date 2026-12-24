-- Druid form bars (unitframes "druid" settings, its own options page and
-- unlock handle). A bar for each form you're not in, showing what that form
-- will START with: the Rage Bear Form gives (Furor's sure part, and the chance
-- below rank 5 as a faint extension) and the Energy Cat Form gives back
-- (FormModel.lua). The client's own Rage and Energy outside their forms reset
-- on a shift, so they are never shown. In Bear or Cat Form a mana bar too.
-- Three layouts: hung under the player frame, over its right half, or form
-- icons above it; attached to the frame or moved on their own.
-- Power values may be secret (in a fight, under restrictions): they only go to
-- StatusBar and FontString setters, never into math or comparisons.

local _, ns = ...
local DUI = DaylightUI
local Style, Pixel, Motion, Health = DUI.Style, DUI.Pixel, DUI.Motion, DUI.Health
local Model = ns.FormModel
local L = DUI.L

local Bars = {}
ns.DruidBars = Bars

local isSecret = DUI.IsSecret

Bars.KEY = "unitframes.druidBars"
Bars.SLOT = "uf.druid"
Bars.FONT = "uf.druid.font"
DUI.Media.RegisterBar(Bars.SLOT, "UnitFrames", "druid.media.bar", "druid.media.barBack", ns.UF.MEDIA.player.bars.power)
DUI.Media.RegisterSlot(Bars.FONT, "UnitFrames", "druid.media.font", "font", ns.UF.MEDIA.player.fonts.power)

Bars.CAT_FORM = 768
Bars.BEAR_FORMS = { 9634, 5487 }   -- Dire Bear Form first
Bars.FUROR = 17056                 -- one talent on Forever, its values scale with the rank
-- Rows in stacking order. kind: the form whose power it is.
Bars.POWERS = {
    { key = "mana", id = 0, token = "MANA" },
    { key = "rage", id = 1, token = "RAGE", kind = "bear", spell = 5487 },
    { key = "energy", id = 3, token = "ENERGY", kind = "cat", spell = 768 },
}
local KIND_OF = { [1] = "bear", [3] = "cat" }
Bars.LAYOUTS = { "under", "over", "pills" }
-- The old bars' spot over the frame's right half (Over), and the detached default.
Bars.OVER = { "BOTTOMRIGHT", "TOPRIGHT", -8, 6 }
Bars.HOME = { "TOP", "DaylightUIFrame_player", "BOTTOM", 0, -60 }
Bars.OVER_WIDTH, Bars.PILL_WIDTH = 94, 47
Bars.PILL_GAP = 6
Bars.TICK = 0.1     -- while Cat Form's energy is still climbing back
Bars.TEXT_FORMATS = { value = "Value (34)", percent = "Percent (34%)", valuemax = "Value / max (34 / 100)",
                      both = "Value and percent (34 | 34%)" }
Bars.TEXT_ORDER = { "value", "percent", "valuemax", "both" }

local holder, rows, cfg, player
local state = { kind = nil, lastEnergy = 0, energy = Model.NewEnergyState(), knows = {}, max = {} }
Bars.state = state
local ticker

-- Saved per character: the stored Energy and the clock, the Furor rank last read.
local function saved()
    local c = DUI.DB.Character()
    if type(c) ~= "table" then return {} end
    if type(c.druidForms) ~= "table" then c.druidForms = {} end
    return c.druidForms
end

local function isDruid()
    local _, class = UnitClass("player")
    return class == "DRUID"
end

-- Whether the bars are in use. They predict what Forever's forms start with,
-- so they never turn on on retail, whatever the profile says.
local function active()
    return not DUI.IS_RETAIL and type(cfg) == "table" and cfg.enabled ~= false and isDruid()
end

-- true / false, or nil while the client won't say (keep the last answer).
local function knows(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local k = C_SpellBook.IsSpellKnown(id)
        if isSecret(k) then return nil end
        return k == true
    end
    return false
end

local function readKnown()
    local bear = false
    for _, id in ipairs(Bars.BEAR_FORMS) do
        local k = knows(id)
        if k == nil then bear = nil break end
        if k then bear = true break end
    end
    if bear ~= nil then state.knows.bear = bear end
    local cat = knows(Bars.CAT_FORM)
    if cat ~= nil then state.knows.cat = cat end
end

local function plain(v) if isSecret(v) then return nil end return v end

-- The spell a talent node's entry teaches, nil when it can't be read.
local function entrySpell(configID, entryID)
    local entry = C_Traits.GetEntryInfo(configID, entryID)
    local def = type(entry) == "table" and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
    return type(def) == "table" and plain(def.spellID) or nil
end

local function nodeRank(node)
    local r = plain(node.activeRank) or plain(node.ranksPurchased)
    return type(r) == "number" and r or nil
end

-- Furor's rank from the node found last time, while it still holds Furor.
-- Walking the whole tree costs hundreds of client calls, so it is done once.
local function cachedFuror(configID)
    local at = state.furorAt
    if not (at and at.config == configID) then return nil end
    local node = C_Traits.GetNodeInfo(configID, at.node)
    local entries = type(node) == "table" and type(node.entryIDs) == "table" and node.entryIDs or {}
    for _, entryID in ipairs(entries) do
        if entrySpell(configID, entryID) == Bars.FUROR then return nodeRank(node), true end
    end
    state.furorAt = nil
    return nil, false
end

-- Furor's rank from the talent tree (the node whose entry's spell is Furor),
-- read the way the game's talent frame does. nil when the tree isn't loaded or
-- can't be read; 0 when all of it reads and Furor isn't there.
function Bars.ReadFuror()
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo) then return nil end
    local configID = plain(C_ClassTalents.GetActiveConfigID())
    if type(configID) ~= "number" then return nil end
    local rank, found = cachedFuror(configID)
    if found then return rank end
    local config = C_Traits.GetConfigInfo(configID)
    if type(config) ~= "table" or type(config.treeIDs) ~= "table" or #config.treeIDs == 0 then return nil end
    local unreadable = false
    for _, treeID in ipairs(config.treeIDs) do
        local nodes = C_Traits.GetTreeNodes(treeID)
        if type(nodes) ~= "table" then unreadable = true end
        for _, nodeID in ipairs(type(nodes) == "table" and nodes or {}) do
            local node = C_Traits.GetNodeInfo(configID, nodeID)
            local entries = type(node) == "table" and type(node.entryIDs) == "table" and node.entryIDs or {}
            if #entries == 0 then unreadable = true end
            for _, entryID in ipairs(entries) do
                local spell = entrySpell(configID, entryID)
                if spell == nil then unreadable = true end
                if spell == Bars.FUROR then
                    state.furorAt = { config = configID, node = nodeID }
                    return nodeRank(node)
                end
            end
        end
    end
    if unreadable then return nil end
    return 0
end

-- The rank in use: the player's setting, else the talents, else the last read.
function Bars.FurorRank()
    local set = cfg and tonumber(cfg.furor)
    if set then return math.max(0, math.min(5, set)) end
    if state.furor ~= nil then return state.furor end
    return tonumber(saved().furor) or 0
end

local function readFuror()
    if InCombatLockdown() then return end
    local r = Bars.ReadFuror()
    if r ~= nil then
        state.furor = r
        saved().furor = r
    end
end

-- A max as a plain number for the model: the last readable one (secret in a
-- fight), 100 for Rage and Energy until one is seen.
local function plainMax(id)
    local m = UnitPowerMax("player", id)
    if not isSecret(m) and type(m) == "number" and m > 0 then state.max[id] = m end
    return state.max[id] or 100
end

-- "cat", "bear" or "caster" from the power the player's bar shows; nil while
-- the client won't say.
function Bars.Kind()
    local id = UnitPowerType("player")
    if isSecret(id) or id == nil then return nil end
    return KIND_OF[id] or "caster"
end

local function sampleEnergy()
    if state.kind == "cat" then state.lastEnergy = UnitPower("player", 3) end
end

-- The powers to show now, as POWERS indexes.
function Bars.Wanted()
    local out = {}
    if not active() then return out end
    local kind = state.kind or "caster"
    -- Unlocked, every bar shows so the stack can be placed.
    local all = DUI.Movers.unlocked == true
    for i, p in ipairs(Bars.POWERS) do
        local on = cfg["show" .. p.key:gsub("^%l", string.upper)] ~= false
        local mine = (p.kind == nil and kind == "caster") or p.kind == kind
        local learned = p.kind == nil or state.knows[p.kind] ~= false
        if on and learned and (all or not mine or cfg.showFormBar == true) then out[#out + 1] = i end
    end
    return out
end

-- Whether a row shows the live power (its own form, or mana) or a prediction.
local function live(p)
    return p.kind == nil or p.kind == state.kind
end

-- Text for a plain value (a prediction).
local function plainText(fs, value, max)
    local pct = max > 0 and value * 100 / max or 0
    local f = cfg.textFormat
    if f == "percent" then fs:SetFormattedText("%.0f%%", pct)
    elseif f == "valuemax" then fs:SetFormattedText("%d / %d", value, max)
    elseif f == "both" then fs:SetFormattedText("%d | %.0f%%", value, pct)
    else fs:SetFormattedText("%d", value) end
end

-- Text for a live power (may be secret): straight into SetFormattedText.
local function liveText(fs, id)
    local f = cfg.textFormat
    local pctOK = UnitPowerPercent and CurveConstants and CurveConstants.ScaleTo100
    if f == "percent" and pctOK then
        fs:SetFormattedText("%.0f%%", UnitPowerPercent("player", id, false, CurveConstants.ScaleTo100))
    elseif f == "valuemax" then
        fs:SetFormattedText("%s / %s", Health.Number(UnitPower("player", id)), Health.Number(UnitPowerMax("player", id)))
    elseif f == "both" and pctOK then
        fs:SetFormattedText("%s | %.0f%%", Health.Number(UnitPower("player", id)),
            UnitPowerPercent("player", id, false, CurveConstants.ScaleTo100))
    else
        fs:SetFormattedText("%s", Health.Number(UnitPower("player", id)))
    end
end

-- A secret stored Energy can't be added to, so Cat Form's prediction is drawn
-- from it without math: its share of the bar is a StatusBar running to
-- max / fraction fed the secret, the time-based gain is a plain piece after
-- it, and the cap clips both. The number is drawn by steps, one invisible
-- StatusBar per value whose range is that value's least base: only the
-- highest one reached is full with an empty one above it, so only its window
-- (from the next step's fill end to its own) is open and shows its number.
local NEVER = 1e9
local function step(r, value)
    local s = r.steps[value + 1]
    if not s then
        s = { th = CreateFrame("StatusBar", nil, r.secret) }
        s.th:SetAllPoints(r.bar)
        s.th:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        s.th:GetStatusBarTexture():SetAlpha(0)
        r.steps[value + 1] = s
    end
    return s
end
local function window(r, value)
    local s, above = step(r, value), step(r, value + 1)
    if not s.window then
        s.window = CreateFrame("Frame", nil, r.secret)
        s.window:SetClipsChildren(true)
        s.window:SetPoint("TOPLEFT", above.th:GetStatusBarTexture(), "TOPRIGHT", 0, 0)
        s.window:SetPoint("BOTTOMRIGHT", s.th:GetStatusBarTexture(), "BOTTOMRIGHT", 0, 0)
        s.text = Style.Text(s.window, Style.SIZE.tiny, "RIGHT", Bars.FONT)
        s.text:SetPoint("RIGHT", r.bar, "RIGHT", -3, 0)
    end
    return s
end

local function showSecretEnergy(r, p, max)
    r.bar:SetAlpha(0)
    r.secret:Show()
    local W = r.bar:GetWidth()
    if type(W) ~= "number" or W <= 0 then W = 1 end
    r.sclip:SetWidth(math.max(1, W * p.cap / max))
    r.sbase:SetMinMaxValues(0, max / p.fraction)
    r.sbase:SetValue(p.base)
    local gw = W * p.gain / max
    r.sgain:SetShown(gw > 0)
    r.sgain:SetWidth(math.max(1, gw))
    r.value:SetText("")
    local shown = r.value:IsShown()
    -- This runs on every power tick and there are a hundred steps: only what changed
    -- is set. The stored Energy can't be compared, but it only changes with a shift.
    local wrote = tostring(max) .. tostring(cfg.textFormat)
    for v = 0, math.max(p.cap + 1, #r.steps - 1) do
        local s = step(r, v)
        local least = Model.LeastBase(p, v) or NEVER
        if s.least ~= least or s.shifts ~= state.shifts then
            s.least, s.shifts = least, state.shifts
            s.th:SetMinMaxValues(least - 1, least)
            s.th:SetValue(p.base)
        end
        if v <= p.cap and shown then
            window(r, v)
            s.window:Show()
            if s.wrote ~= wrote then
                s.wrote = wrote
                plainText(s.text, v, max)
            end
        elseif s.window then
            s.window:Hide()
        end
    end
end

local function hideSecret(r)
    if r.secret then r.secret:Hide() end
    r.bar:SetAlpha(1)
end

-- The predictions, refilled each pass (the energy one ten times a second
-- while it climbs).
local rageNow, energyNow = {}, {}
local function tick() Bars.Values() end

-- Values for every shown row.
function Bars.Values(instant)
    if not rows then return end
    local rank = Bars.FurorRank()
    local growing = false
    for _, r in ipairs(rows) do
        if r.on then
            local p = r.power
            if live(p) then
                hideSecret(r)
                r.faint:Hide()
                r.bar:SetMinMaxValues(0, UnitPowerMax("player", p.id))
                Style.SetBarValue(r.bar, UnitPower("player", p.id), instant)
                if r.value:IsShown() then liveText(r.value, p.id) end
            elseif p.key == "rage" then
                hideSecret(r)
                local max = plainMax(1)
                local rage = Model.PredictRage(rank, max, rageNow)
                r.bar:SetMinMaxValues(0, max)
                Style.SetBarValue(r.bar, rage.guaranteed, instant)
                r.faint:SetMinMaxValues(0, max)
                r.faint:SetValue(rage.possible)
                r.faint:SetShown(rage.possible > rage.guaranteed)
                if r.value:IsShown() then plainText(r.value, rage.guaranteed, max) end
            else
                local max = plainMax(3)
                local pr = Model.PredictEnergy(state.energy, rank, GetTime(), max, energyNow)
                if pr.gain < pr.cap and state.kind == "caster" then growing = true end
                -- Faint: where the clock takes it, up to Furor's cap.
                r.faint:SetMinMaxValues(0, max)
                r.faint:SetValue(pr.cap)
                r.faint:SetShown(pr.gain < pr.cap and pr.cap > 0)
                if pr.value ~= nil then
                    hideSecret(r)
                    r.bar:SetMinMaxValues(0, max)
                    Style.SetBarValue(r.bar, pr.value, instant)
                    if r.value:IsShown() then plainText(r.value, pr.value, max) end
                else
                    showSecretEnergy(r, pr, max)
                end
            end
        end
    end
    -- Only while the energy row's prediction still climbs: idle otherwise.
    if growing and not ticker then
        ticker = C_Timer.NewTicker(Bars.TICK, tick)
    elseif not growing and ticker then
        ticker:Cancel()
        ticker = nil
    end
end

function Bars.Ticking() return ticker ~= nil end

-- Paints a row's colors: the power's gradient pair, or the player's plain color.
local function paint(r)
    local p = r.power
    local c = type(cfg.colors) == "table" and cfg.colors[p.key]
    for _, bar in ipairs({ r.bar, r.faint, r.sbase }) do
        if bar then
            if cfg.fill == "plain" and type(c) == "table" then
                Style.SetBarGradient(bar, false)
                Style.SetBarColor(bar, c[1], c[2], c[3])
            else
                ns.UF.PaintPower(bar, p.token, "player", player)
            end
        end
    end
    r.faint:GetStatusBarTexture():SetAlpha(tonumber(cfg.faintAlpha) or 0.3)
    if r.sgain then
        local cr, cg, cb = Style.PowerColor(p.token)
        r.sgain:SetColorTexture(cr, cg, cb, 1)
    end
    if r.rim then
        local cr, cg, cb = Style.PowerColor(p.token)
        DUI.Widgets.Tint(r.rim, { cr, cg, cb }, 0.9)
    end
end

local function makeRow(p)
    local r = CreateFrame("Frame", nil, holder)
    r.power, r.shellOpts = p, { borderPx = 1 }
    Style.Shell(r, r.shellOpts)
    r.bar = Style.Bar(r, nil, Bars.SLOT)
    -- Furor's maybe part over the fill, in the same color, faint. Its own empty
    -- part stays hidden so it never covers the fill under it.
    r.faint = Style.Bar(r, nil, Bars.SLOT)
    Style.BarBack(r.faint):Hide()
    r.faint:SetFrameLevel(r.bar:GetFrameLevel() + 1)
    r.faint:Hide()
    r.over = CreateFrame("Frame", nil, r)
    r.over:SetAllPoints(r)
    r.over:SetFrameLevel(r.bar:GetFrameLevel() + 4)
    r.label = Style.Text(r.over, Style.SIZE.tiny, "LEFT", Bars.FONT)
    Style.InkText(r.label, "LABEL")
    r.value = Style.Text(r.over, Style.SIZE.tiny, "RIGHT", Bars.FONT)
    Style.InkText(r.value, "VALUE")
    -- The form's own icon, for the Form icons layout.
    -- A round socket like the map buttons: a dark disc, the icon cut round, a
    -- rim in the power's color.
    local W = DUI.Widgets
    r.icon = CreateFrame("Frame", nil, r)
    r.disc = W.Round(r.icon, "BACKGROUND")
    r.disc:SetAllPoints(r.icon)
    W.Tint(r.disc, Style.BACKGROUND, 0.9)
    r.iconTex = r.icon:CreateTexture(nil, "ARTWORK")
    r.iconTex:SetPoint("TOPLEFT", r.icon, "TOPLEFT", 1, -1)
    r.iconTex:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", -1, 1)
    Style.CropIcon(r.iconTex)
    r.iconMask = r.icon:CreateMaskTexture()
    r.iconMask:SetTexture(DUI.Win.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    r.iconMask:SetAllPoints(r.iconTex)
    r.iconTex:AddMaskTexture(r.iconMask)
    r.rim = W.Round(r.icon, "OVERLAY", 0, true)
    r.rim:SetAllPoints(r.icon)
    local spell = p.spell or 1126
    local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(p.kind and spell or 768)
    if p.key == "mana" then tex = "Interface\\Icons\\INV_Misc_Gem_Sapphire_02" end
    if tex and not isSecret(tex) then r.iconTex:SetTexture(tex) end
    r.icon:Hide()
    if p.key == "energy" then
        r.secret = CreateFrame("Frame", nil, r)
        r.secret:SetAllPoints(r.bar)
        r.secret:SetFrameLevel(r.bar:GetFrameLevel() + 2)
        r.sclip = CreateFrame("Frame", nil, r.secret)
        r.sclip:SetClipsChildren(true)
        r.sclip:SetPoint("TOPLEFT", r.bar, "TOPLEFT", 0, 0)
        r.sclip:SetPoint("BOTTOMLEFT", r.bar, "BOTTOMLEFT", 0, 0)
        r.sbase = Style.Bar(r.sclip, nil, Bars.SLOT)
        Style.BarBack(r.sbase):Hide()
        r.sbase:SetPoint("TOPLEFT", r.bar, "TOPLEFT", 0, 0)
        r.sbase:SetPoint("BOTTOMRIGHT", r.bar, "BOTTOMRIGHT", 0, 0)
        r.sgain = r.sclip:CreateTexture(nil, "ARTWORK")
        r.sgain:SetPoint("TOPLEFT", r.sbase:GetStatusBarTexture(), "TOPRIGHT", 0, 0)
        r.sgain:SetPoint("BOTTOMLEFT", r.sbase:GetStatusBarTexture(), "BOTTOMRIGHT", 0, 0)
        r.steps = {}
        r.secret:Hide()
    end
    r:Hide()
    return r
end

-- The words on each bar: the game's own where it has them.
local function labelOf(p)
    if p.key == "mana" then return _G.MANA or L["Mana"] end
    if p.key == "rage" then return L["Bear"] end
    return L["Cat"]
end

function Bars.Create(f)
    player = f
    holder = CreateFrame("Frame", "DaylightUIDruidBars", UIParent)
    holder:SetSize(120, 14)
    holder.player = f
    holder.homeLevel = holder:GetFrameLevel()
    holder:Hide()
    rows = {}
    for i, p in ipairs(Bars.POWERS) do rows[i] = makeRow(p) end
    holder:SetScript("OnEvent", function(_, event, unit, kind)
        Bars.OnEvent(event, unit, kind)
    end)
    local s = saved()
    local away = tonumber(s.savedAt) and math.max(0, time() - s.savedAt) or 0
    state.energy = Model.Restore(s.energy, GetTime(), away)
    state.furor = tonumber(s.furor)
    DUI.On("UnlockChanged", function() Bars.Update() end)
    return holder
end

function Bars.Holder() return holder end
function Bars.ShowsMana() return rows ~= nil and rows[1].on == true and holder:IsShown() end
function Bars.Rows() return rows end

-- Keeps the energy clock and the stored Energy across a reload or logout.
function Bars.Save()
    if not holder then return end
    local snap = Model.Snapshot(state.energy, GetTime())
    if state.kind == "cat" then
        local e = state.lastEnergy
        snap.base, snap.seconds = (not isSecret(e) and tonumber(e)) or 0, 0
    end
    local s = saved()
    s.energy, s.savedAt = snap, time()
end

-- A shift (or login): the energy model moves on, the rows change.
function Bars.OnForm()
    local kind = Bars.Kind()
    if not kind or kind == state.kind then return false end
    Model.Transition(state.energy, state.kind, kind, GetTime(), state.lastEnergy)
    state.shifts = (state.shifts or 0) + 1
    state.kind = kind
    sampleEnergy()
    return true
end

function Bars.OnEvent(event, unit, kind)
    if event == "UNIT_POWER_FREQUENT" then
        if kind == "ENERGY" then sampleEnergy() end
        Bars.Values()
    elseif event == "UNIT_MAXPOWER" then
        Bars.Values(true)
    elseif event == "UNIT_DISPLAYPOWER" or event == "UPDATE_SHAPESHIFT_FORM" then
        if Bars.OnForm() then Bars.Update() end
    elseif event == "PLAYER_LOGOUT" then
        Bars.Save()
    else
        -- Spells, talents, or a fight's end. Spell events come often (a shift
        -- can send them), so only talent events and a fight's end read Furor
        -- (out of a fight only), and the rows are laid out again only when a
        -- form was learned or lost; otherwise just the values are redrawn.
        local bear, cat = state.knows.bear, state.knows.cat
        readKnown()
        local spells = event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_SKILL_LINE"
        if not spells then readFuror() end
        if state.knows.bear ~= bear or state.knows.cat ~= cat or event == "PLAYER_REGEN_ENABLED" then
            Bars.Update()
        elseif not spells then
            Bars.Values(true)
        end
    end
end

local EVENTS = { "UPDATE_SHAPESHIFT_FORM", "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_TALENT_UPDATE",
                 "TRAIT_CONFIG_UPDATED", "TRAIT_CONFIG_LIST_UPDATED", "PLAYER_REGEN_ENABLED", "PLAYER_LOGOUT" }

-- How wide the rows are for the layout (the frame's width under it, by default).
local function widthOf(layout)
    local w = tonumber(cfg.width) or 0
    if w > 0 then return w end
    if layout == "over" then return Bars.OVER_WIDTH end
    if layout == "pills" then return Bars.PILL_WIDTH end
    local fw = player and player:GetWidth()
    return (type(fw) == "number" and fw > 0) and fw or 187
end

-- The bar inside a row's border; the icon to its left for Form icons.
local function placeInside(r, T, icon)
    r.bar:ClearAllPoints()
    r.bar:SetPoint("TOPLEFT", r, "TOPLEFT", T, -T)
    r.bar:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -T, T)
    r.faint:ClearAllPoints()
    r.faint:SetAllPoints(r.bar)
    r.icon:ClearAllPoints()
    r.icon:SetShown(icon > 0)
    if icon > 0 then
        r.icon:SetSize(icon, icon)
        r.icon:SetPoint("RIGHT", r, "LEFT", -2, 0)
    end
    r.label:ClearAllPoints()
    r.label:SetPoint("LEFT", r.bar, "LEFT", 3, 0)
    r.value:ClearAllPoints()
    r.value:SetPoint("RIGHT", r.bar, "RIGHT", -3, 0)
end

-- Hung under the player frame: each row continues the frame's angled ends at
-- its depth, like the hung cast bar, and the fill stops where the edge is.
local function hang(r, depth, h, T)
    local f = player
    local fH = f:GetHeight()
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -depth)
    r:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -depth)
    r:SetHeight(h)
    r.ref = r.ref or {}
    local total = fH + depth + h
    local ends, cut = ns.UF.HangEnds(f, total, r.ref, fH)
    Style.Slant(r, ends, cut, r.ref)
    local top = fH + depth + T
    local l = math.max(0, ns.UF.HangFillInset(r.ref, ends, cut, "left", top, T))
    local rt = math.max(0, ns.UF.HangFillInset(r.ref, ends, cut, "right", top, T))
    r.bar:ClearAllPoints()
    r.bar:SetPoint("TOPLEFT", r, "TOPLEFT", T + l, -T)
    r.bar:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -T - rt, T)
    local side = f.growLeft and "left" or "right"
    Style.AngleFill(r.bar, ns.UF.HasEnd(ends, side) and side or nil, cut * (h - 2 * T) / total)
    Style.AngleFill(r.faint, ns.UF.HasEnd(ends, side) and side or nil, cut * (h - 2 * T) / total)
end

-- Its own ends at its own angle (moved on its own, or a form icon's bar).
local function ownEnds(r, h, T, forced)
    local right = forced or cfg.slant == true
    local left = not forced and cfg.slantLeft == true
    local side = (right and left) and "both" or (right and "right") or (left and "left") or nil
    local under = (cfg.slantUnder and right and "right") or (cfg.slantUnderLeft and left and "left") or nil
    if forced then under = nil end
    local cut = side and Pixel.Snap(r, h * ns.UF.AngleOf(cfg.ownAngle, cfg.lean)) or 0
    Style.Slant(r, side, cut, nil, under)
    local fillTo = cfg.reverseFill and "left" or "right"
    local edge = ns.UF.HasEnd(side, fillTo) and fillTo or nil
    Style.AngleFill(r.bar, edge, cut * (h - 2 * T) / h, ns.UF.EdgeUnder and ns.UF.EdgeUnder(under, edge) or nil)
    Style.AngleFill(r.faint, edge, cut * (h - 2 * T) / h, ns.UF.EdgeUnder and ns.UF.EdgeUnder(under, edge) or nil)
end

-- Lays the rows out for what's wanted now. Rows ease in and out (FAST); a
-- shift swaps them at once, a fight never waits on it.
function Bars.Update(instant)
    if not holder then return end
    local want = Bars.Wanted()
    local layout = cfg and cfg.layout or "under"
    if layout ~= "over" and layout ~= "pills" then layout = "under" end
    local attached = cfg and cfg.attach ~= false
    local hung = attached and layout == "under" and player ~= nil
    local h = math.max(3, tonumber(cfg and cfg.height) or 6)
    local gap = math.max(0, tonumber(cfg and cfg.spacing) or 2)
    local own = ns.UF.OwnShell(cfg or {})
    local px = (own and own.borderPx) or math.max(1, math.floor((DUI.DB.General().borderPx or 2) / 2))
    local T = Pixel.Px(holder, px)
    local w = widthOf(layout)
    local icon = layout == "pills" and math.max(8, tonumber(cfg.iconSize) or 16) or 0
    local tall = h + 2 * T
    local show = {}
    for n, i in ipairs(want) do show[i] = n end
    local count = #want
    local size = math.max(6, math.min(tonumber(cfg and cfg.textSize) or Style.SIZE.tiny, tall + 4))
    for i, r in ipairs(rows) do
        local n = show[i]
        r.on = n ~= nil
        if n then
            r.leaving = nil
            r.shellOpts.borderPx = px
            if own then
                r.shellOpts.cornerPx, r.shellOpts.shadowPx = own.cornerPx, own.shadowPx
            end
            -- Its own opacity and colors while the border is its own, and its
            -- Border glow menu either way.
            r.shellOpts.borderAlpha = own and tonumber(own.borderAlpha) or nil
            r.shellOpts.colorsFrom = own
            r.shellOpts.glowFrom = type(cfg) == "table" and type(cfg.shell) == "table" and cfg.shell or nil
            Style.Shell(r, r.shellOpts)
            local slot = n - 1
            if cfg.growUp == true and not hung then slot = count - n end
            if hung then
                -- Under the frame (past Ribbon's line, f.foot), a gap between rows.
                local depth = (player.foot or 0) + gap + slot * (tall + gap)
                hang(r, depth, tall, T)
            else
                r:ClearAllPoints()
                if layout == "pills" then
                    r:SetSize(w, tall)
                    local x = slot * (icon + 2 + w + Bars.PILL_GAP) + icon + 2
                    r:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", x, math.max(0, (icon - tall) / 2))
                else
                    r:SetSize(w, tall)
                    r:SetPoint("TOP", holder, "TOP", 0, -slot * (tall + gap))
                end
                placeInside(r, T, icon)
                ownEnds(r, tall, T, layout == "pills")
            end
            if hung then
                r.icon:Hide()
                r.label:ClearAllPoints()
                r.label:SetPoint("LEFT", r.bar, "LEFT", 3, 0)
                r.value:ClearAllPoints()
                r.value:SetPoint("RIGHT", r.bar, "RIGHT", -3, 0)
            end
            r.bar:SetReverseFill(hung and player.growLeft == true or (not hung and cfg.reverseFill == true))
            r.faint:SetReverseFill(r.bar:GetReverseFill())
            r.label:SetText(labelOf(r.power))
            r.label:SetShown(cfg.showLabel ~= false and layout ~= "pills")
            r.value:SetShown(cfg.showText ~= false)
            Style.SetTextSize(r.label, size)
            Style.SetTextSize(r.value, size)
            paint(r)
            if not r:IsShown() then
                r:Show()
                if instant or InCombatLockdown() then r:SetAlpha(1) else Motion.Fade(r, 0, 1, Motion.FAST) end
            end
        elseif r:IsShown() and not r.leaving then
            if instant or InCombatLockdown() then r:Hide() else
                r.leaving = true
                Motion.Fade(r, 1, 0, Motion.FAST)
                C_Timer.After(Motion.FAST, function() if r.leaving then r:Hide(); r.leaving = nil end end)
            end
        end
    end
    -- The holder: what the unlock handle grabs, and what a moved stack hangs from.
    if hung then
        holder:ClearAllPoints()
        holder:SetPoint("TOPLEFT", player, "BOTTOMLEFT", 0, 0)
        holder:SetSize(w, math.max(1, count * tall + math.max(0, count) * gap + (player.foot or 0)))
    elseif layout == "pills" then
        holder:SetSize(math.max(1, count * (icon + 2 + w) + math.max(0, count - 1) * Bars.PILL_GAP), math.max(icon, tall))
    else
        holder:SetSize(w, math.max(1, count * tall + math.max(0, count - 1) * gap))
    end
    if attached and player and not hung then
        holder:ClearAllPoints()
        if layout == "pills" then
            local rel = (player.tab and player.tab:IsShown()) and player.tab or player
            holder:SetPoint("BOTTOMLEFT", rel, "TOPLEFT", 0, 4)
        else
            holder:SetPoint(Bars.OVER[1], player, Bars.OVER[2], Bars.OVER[3], Bars.OVER[4])
        end
    end
    -- Hung, the rows draw just under the frame's level, so the portrait ring
    -- sits over their left ends as it does over the hung cast bar. A level
    -- picked in Layers wins.
    if not holder.layerOwn then
        local level = hung and math.max(0, player:GetFrameLevel() - 1) or holder.homeLevel
        if holder:GetFrameLevel() ~= level then
            ns.UF.NoteLevels(holder)
            holder:SetFrameLevel(level)
            ns.UF.Relevel(holder)
        end
    end
    holder:SetShown(count > 0)
    Bars.Values(true)
    -- The thin mana strip on the power bar steps aside while the mana row shows.
    if player and player.altMana and ns.UF.UpdatePower then ns.UF.UpdatePower(player, true) end
    -- A shift or a spell learned changes the room the cast bar hangs past. Not
    -- from Layout: the refresh that called it lays the cast bar out next.
    if Bars.onRoom and not Bars.laying then Bars.onRoom(Bars.Room()) end
end

-- How much room the rows take under the player frame (the hung cast bar and
-- swing timers hang past it), 0 when they're anywhere else.
function Bars.Room()
    if not (holder and holder:IsShown() and cfg and cfg.attach ~= false and (cfg.layout or "under") == "under") then return 0 end
    local n = #Bars.Wanted()
    if n == 0 then return 0 end
    local T = Pixel.Px(holder, (ns.UF.OwnShell(cfg) or {}).borderPx or math.max(1, math.floor((DUI.DB.General().borderPx or 2) / 2)))
    local h = math.max(3, tonumber(cfg.height) or 6) + 2 * T
    local gap = math.max(0, tonumber(cfg.spacing) or 2)
    return n * (h + gap) + gap
end

-- Settings (druid) and events. Only a druid with them on listens.
function Bars.Layout(c)
    cfg = c
    if not holder then return end
    local on = active()
    holder:UnregisterAllEvents()
    if on then
        holder:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
        holder:RegisterUnitEvent("UNIT_MAXPOWER", "player")
        holder:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
        for _, e in ipairs(EVENTS) do holder:RegisterEvent(e) end
        readKnown()
        readFuror()
        Bars.OnForm()
    end
    local attached = on and cfg.attach ~= false
    DUI.Movers.Suspend(Bars.KEY, not on or attached)
    holder:SetScale(attached and 1 or DUI.Movers.Scale(Bars.KEY))
    Bars.laying = true
    DUI.SafeCall(Bars.Update, true)
    Bars.laying = nil
end
