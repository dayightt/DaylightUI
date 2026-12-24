-- Retail's specializations, as tabs over the talents. A tab opens its spec's
-- card, in the hero tree picker's look, with what the game's own page tells
-- (role, main stat, description, two of its spells) and the button to change to it.
-- Changing is a cast the game does; moving cuts it short.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local L = DUI.L
local Style = DUI.Style
local W = DUI.Widgets
local Motion = DUI.Motion

local Specs = {}
ns.Specs = Specs

Specs.MAX = 4            -- druids
Specs.CARD_W, Specs.CARD_H = 400, 430
Specs.ICON = 78
Specs.SPELL = 42
Specs.TAB_GAP = 24
Specs.WAIT = 12          -- seconds without an answer before the button comes back
Specs.SAMPLES = { 1, 6 } -- the two of a spec's spells the game shows

local call = ns.TalentData.Call
local function SI() return type(C_SpecializationInfo) == "table" and C_SpecializationInfo or {} end

function Specs.Current()
    local i = call(SI().GetSpecialization)
    return type(i) == "number" and i >= 1 and i <= Specs.Count() and i or nil
end

function Specs.Count()
    local _, _, classID = UnitClass("player")
    local n = classID and call(SI().GetNumSpecializationsForClassID, classID)
    return type(n) == "number" and math.min(n, Specs.MAX) or 0
end

local STATS = { [1] = "SPEC_FRAME_PRIMARY_STAT_STRENGTH", [2] = "SPEC_FRAME_PRIMARY_STAT_AGILITY", [4] = "SPEC_FRAME_PRIMARY_STAT_INTELLECT" }

function Specs.Info(i)
    local get = SI().GetSpecializationInfo
    if type(get) ~= "function" then return nil end
    local _, id, name, desc, icon, role, stat = DUI.SafeReturn(get, i, false, false, nil, UnitSex and UnitSex("player") or nil)
    if type(id) ~= "number" then return nil end
    local spells = call(SI().GetSpellsDisplay, id)
    local shown = {}
    for _, k in ipairs(Specs.SAMPLES) do
        if type(spells) == "table" and spells[k] then shown[#shown + 1] = spells[k] end
    end
    return { index = i, id = id, name = name or "", desc = type(desc) == "string" and desc or "", icon = icon, role = role,
        stat = STATS[stat] and _G[STATS[stat]] or nil, spells = shown }
end

-- Why no spec can be changed to now; true with no words for "not now".
local function blocked()
    if InCombatLockdown() then return ERR_NOT_IN_COMBAT or L["Not in combat."] end
    if Specs.casting or ns.Spend.committing then return true end
    local can, why
    if type(SI().CanPlayerUseTalentSpecUI) == "function" then can, why = SI().CanPlayerUseTalentSpecUI() end
    if can == false then return type(why) == "string" and why ~= "" and why or true end
end

local function soon() if ns.Talents then ns.Talents.Soon() end end

local function stopped()
    Specs.casting = nil
    Specs.Fill()
end

local function start(i)
    if blocked() then return Specs.Fill() end
    if DUI.Sound then DUI.Sound.Kit("UI_CLASS_TALENT_SPEC_ACTIVATE", "confirms") end
    local _, went = DUI.SafeReturn(SI().SetSpecialization, i)
    if went ~= true then return end
    local token = {}
    Specs.casting = token
    Specs.Fill()
    C_Timer.After(Specs.WAIT, function() if Specs.casting == token then stopped() end end)
end

-- Points waiting for Apply go with the spec, so they are asked about first.
function Specs.Activate(i)
    if blocked() or i == Specs.Current() then return end
    if not ns.Spend.HasChanges() then return start(i) end
    W.Ask({ key = "specChanges", text = TALENT_FRAME_CONFIRM_CLOSE or L["Changes you haven't applied will be lost. Go on?"],
        yes = CONTINUE or L["Continue"], no = CANCEL or L["Cancel"], onYes = function()
            ns.Spend.Undo()
            soon()
            start(i)
        end })
end

-- ---------------------------------------------------------------------
-- The card
-- ---------------------------------------------------------------------

local function spellButton(card, i)
    local b = CreateFrame("Button", nil, card)
    b:SetSize(Specs.SPELL, Specs.SPELL)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b)
    Style.CropIcon(b.icon)
    Style.Shell(b, { noBackground = true })
    b:SetScript("OnEnter", function(self)
        if not (GameTooltip and self.spellID) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(self.spellID)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    b:SetScript("OnClick", function(self)
        if not (type(IsModifiedClick) == "function" and IsModifiedClick("CHATLINK") and self.spellID) then return end
        local link = type(C_Spell) == "table" and C_Spell.GetSpellLink and C_Spell.GetSpellLink(self.spellID)
        if link then DUI.InsertLink(link) end
    end)
    b:SetPoint("BOTTOM", card, "BOTTOM", (i - 1.5) * (Specs.SPELL + 14), 84)
    return b
end

local function build()
    local view = ns.RetailPage.Veil(ns.Hero.DIM, Specs.Close)
    Specs.view = view
    local card = ns.Hero.Card(view, Specs.ICON)
    view.card = card
    card:SetSize(Specs.CARD_W, Specs.CARD_H)
    card:SetPoint("TOP", view, "TOP", 0, -110)
    card.rim:SetSize(Specs.ICON, Specs.ICON)
    card.rim:SetPoint("TOP", card, "TOP", 0, -20)
    Style.CropIcon(card.icon)
    card.name:SetPoint("TOP", card, "TOP", 0, -108)
    card.role = Style.Text(card, Style.SIZE.small, "CENTER")
    card.role:SetPoint("TOP", card.name, "BOTTOM", 0, -8)
    Style.InkText(card.role, "LABEL")
    card.desc:SetPoint("TOP", card.role, "BOTTOM", 0, -14)
    card.desc:SetWidth(Specs.CARD_W - 60)
    Style.InkText(card.desc, "TEXT")
    card.spells = { spellButton(card, 1), spellButton(card, 2) }
    card.button:SetScript("OnClick", function(self) if not self.off then Specs.Activate(card.index) end end)
    return view
end

function Specs.Shown() return Specs.view ~= nil and Motion.Shown(Specs.view) end

function Specs.Fill()
    local page = ns.Talents.page
    if page and page:IsVisible() then Specs.Paint(page) end
    if not Specs.Shown() then return end
    local card = Specs.view.card
    local spec = Specs.Info(card.index)
    if not spec then return Specs.Close() end
    local on = spec.index == Specs.Current()
    local ink = Style.SpecColor(spec.id)
    ns.Hero.PaintCard(card, on, ink or { Style.Accent() })
    if ink then DUI.Palette.Paint(card.name, "SetTextColor", ink) end
    card.icon:SetTexture(spec.icon)
    card.name:SetText(spec.name)
    local role = spec.role and _G[spec.role] or ""
    card.role:SetText(W.RoleText(spec.role) .. " " .. role .. (spec.stat and "  ·  " .. spec.stat or ""))
    card.desc:SetText(spec.desc)
    for i, b in ipairs(card.spells) do
        b.spellID = spec.spells[i]
        b:SetShown(b.spellID ~= nil)
        if b.spellID then b.icon:SetTexture(type(C_Spell) == "table" and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(b.spellID) or nil) end
    end
    card.state:SetShown(on)
    card.button:SetShown(not on)
    if on then
        card.state:SetText(L["Active"])
        Style.InkText(card.state, "pop")
    else
        local why = blocked()
        card.button.why = type(why) == "string" and why or nil
        card.button.SetOff(why ~= nil)
    end
end

function Specs.Open(i)
    if not Specs.Info(i) then return end
    local view = Specs.view or build()
    if ns.Hero.Shown() then ns.Hero.Close() end
    ns.RetailPage.CloseChoices()
    view.card.index = i
    local fresh = not Specs.Shown()
    if fresh then view.Open() end
    Specs.Fill()
end

function Specs.Close() if Specs.Shown() then Specs.view.Close() end end

-- ---------------------------------------------------------------------
-- The tabs
-- ---------------------------------------------------------------------

function Specs.Build(page)
    page.sets = {}
    for i = 1, Specs.MAX do
        local b = W.Tab(page, "")
        b.group = i
        b:SetScript("OnClick", function(self) Specs.Open(self.group) end)
        b:HookScript("OnEnter", function(self)
            W.Tooltip(self, self.text:GetText(), self.group == Specs.Current() and L["Your specialization now."] or L["Click to look at it, and to change to it."])
        end)
        b:HookScript("OnLeave", function() W.HideTooltip() end)
        b:Hide()
        page.sets[i] = b
    end
end

function Specs.Paint(page)
    local x, count, now = ns.Talents.EDGE + 2, Specs.Count(), Specs.Current()
    for i, b in ipairs(page.sets) do
        local spec = i <= count and Specs.Info(i)
        b:SetShown(spec and true or false)
        if spec then
            b.text:SetText(spec.name)
            b.ink = Style.SpecColor(spec.id)
            b.FitWidth(2)
            b:ClearAllPoints()
            b:SetPoint("LEFT", page, "TOPLEFT", x, -20)
            x = x + b:GetWidth() + Specs.TAB_GAP
            b.Pick(i == now, true)
        end
    end
end

if DUI.IS_RETAIL then
    DUI.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", function(_, unit)
        if unit ~= nil and unit ~= "player" then return end
        local swapped = Specs.casting ~= nil
        Specs.casting = nil
        if ns.Talents.page then ns.Talents.stale = true end
        if swapped then Specs.Close() end
        soon()
    end)
    -- The cast was cut short. Other casts of yours don't count.
    for _, e in ipairs({ "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do
        DUI.RegisterEvent(e, function(_, unit, _, spellID)
            if not Specs.casting or unit ~= "player" or DUI.IsSecret(spellID) then return end
            if type(IsSpecializationActivateSpell) == "function" and spellID and IsSpecializationActivateSpell(spellID) then stopped() end
        end)
    end
    for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        DUI.RegisterEvent(e, function() if Specs.Shown() then Specs.Fill() end end)
    end
end
