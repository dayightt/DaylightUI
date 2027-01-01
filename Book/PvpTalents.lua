-- Retail's PvP talents: three slots in the talents page's footer and the list
-- each one picks from. War Mode can only be switched by the game's own button,
-- so the word beside the slots says whether it's on and opens the game's page.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local L = DUI.L
local Style = DUI.Style
local W = DUI.Widgets
local Win = DUI.Win
local Motion = DUI.Motion

local Pvp = {}
ns.PvpTalents = Pvp

Pvp.SLOTS = 3
Pvp.SIZE = 28
Pvp.GAP = 6
Pvp.LIST_W = 250
Pvp.ROWS = 12        -- before the list scrolls
Pvp.UNMET = { 0.9, 0.35, 0.3 }

local call = ns.TalentData.Call
local function SI() return type(C_SpecializationInfo) == "table" and C_SpecializationInfo or {} end
local function CP() return type(C_PvP) == "table" and C_PvP or {} end

function Pvp.Slot(i)
    local s = call(SI().GetPvpTalentSlotInfo, i)
    return type(s) == "table" and s or nil
end

function Pvp.Info(id)
    local t = id and call(SI().GetPvpTalentInfo, id)
    return type(t) == "table" and t or nil
end

-- The talent just picked for a slot shows at once; the server's answer settles it.
local function chosen(i)
    if Pvp.wait and Pvp.wait[i] then return Pvp.wait[i] end
    local s = Pvp.Slot(i)
    return s and s.selectedTalentID or nil
end

local function tip(owner, id, slot)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetPvpTalent(id, false, call(SI().GetActiveSpecGroup, true) or 1, slot)
    local t = Pvp.Info(id)
    if t and t.dependenciesUnmet then
        local c = Style.INK.BAD
        GameTooltip:AddLine(t.dependenciesUnmetReason or TALENT_BUTTON_TOOLTIP_PVP_TALENT_REQUIREMENT_ERROR or L["This needs another talent first."], c[1], c[2], c[3], true)
    end
    GameTooltip:Show()
end

local function link(id)
    if not (id and type(IsModifiedClick) == "function" and IsModifiedClick("CHATLINK")) then return false end
    local text = call(GetPvpTalentLink, id)
    if text then DUI.InsertLink(text) end
    return true
end

local function slotTip(b)
    local id, s = chosen(b.slot), Pvp.Slot(b.slot)
    if id then return tip(b, id, b.slot) end
    if not s then return end
    if s.enabled then return W.Tooltip(b, PVP_TALENT_SLOT or L["PvP talent slot"], PVP_TALENT_SLOT_EMPTY or L["Click to choose a PvP talent."]) end
    local level = call(SI().GetPvpTalentSlotUnlockLevel, b.slot) or s.level
    W.Tooltip(b, PVP_TALENT_SLOT or L["PvP talent slot"], string.format(PVP_TALENT_SLOT_LOCKED or L["Unlocks at level %d."], level or 0))
end

-- ---------------------------------------------------------------------
-- The list a slot picks from
-- ---------------------------------------------------------------------

function Pvp.Shown() return Pvp.view ~= nil and Motion.Shown(Pvp.view) end
function Pvp.Close() if Pvp.Shown() then Pvp.view.Close() end end

function Pvp.Pick(id)
    local i = Pvp.view and Pvp.view.slot
    local t = Pvp.Info(id)
    if not (i and t and t.unlocked) then return end
    if chosen(i) ~= id then
        if type(LearnPvpTalent) ~= "function" or not DUI.SafeCall(LearnPvpTalent, id, i) then return end
        Pvp.wait = Pvp.wait or {}
        Pvp.wait[i] = id
        local token = {}
        Pvp.token = token
        C_Timer.After(3, function()   -- refused: back to what the slot holds
            if Pvp.token == token then Pvp.wait, Pvp.token = nil, nil; Pvp.Fill() end
        end)
    end
    Pvp.Close()
    Pvp.Fill()
end

-- The game's order: usable ones first, then by level, those in another slot last.
local function sorted(slot, taken)
    local out = {}
    for _, id in ipairs(slot.availableTalentIDs or {}) do
        local t = Pvp.Info(id)
        if t then
            out[#out + 1] = { id = id, t = t, other = taken[id] and slot.selectedTalentID ~= id or false,
                level = not t.unlocked and call(SI().GetPvpTalentUnlockLevel, id) or 0 }
        end
    end
    table.sort(out, function(a, b)
        if a.t.unlocked ~= b.t.unlocked then return a.t.unlocked end
        if a.level ~= b.level then return a.level < b.level end
        if a.other ~= b.other then return b.other end
        return a.id < b.id
    end)
    return out
end

local function buildList()
    local view = ns.RetailPage.Veil(0, Pvp.Close)
    Pvp.view = view
    local box = CreateFrame("Frame", nil, view)
    box:EnableMouse(true)
    Style.Shell(box, { bgAlpha = 1 })
    view.box = box
    view.stack = Win.Parts.Stack(box, { top = 8, bottom = 8, side = 8 })
    view.stack.wide = Pvp.LIST_W - 16
    return view
end

local function row(view, e)
    local INK, here = Style.INK, chosen(view.slot) == e.id
    local color = (not e.t.unlocked or e.other) and INK.OFF or here and { Style.Accent() } or INK.VALUE
    local tag
    if not e.t.unlocked then tag = { text = tostring(e.level), color = INK.OFF }
    elseif call(SI().IsPvpTalentLocked, e.id) == true then tag = { text = NEW or L["New"], color = { Style.Accent() } } end
    local b = view.stack:Row({ id = e.id, text = e.t.name, icon = e.t.icon, color = color, tag = tag,
        iconColor = e.t.dependenciesUnmet and Pvp.UNMET or (e.other or not e.t.unlocked) and { 0.45, 0.45, 0.45 } or nil,
        onClick = function() if not link(e.id) then Pvp.Pick(e.id) end end,
        onEnter = function(self)
            -- Seen once, it's no longer new.
            if e.t.unlocked and call(SI().IsPvpTalentLocked, e.id) == true then call(SI().SetPvpTalentLocked, e.id, false) end
            tip(self, e.id, view.slot)
        end,
        onLeave = function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end })
    b.icon:SetDesaturated(not e.t.unlocked)
end

local function fillList()
    local view = Pvp.view
    local slot = Pvp.Slot(view.slot)
    if not (slot and slot.enabled) then return Pvp.Close() end
    local taken = {}
    for _, id in ipairs(call(SI().GetAllSelectedPvpTalentIDs) or {}) do taken[id] = true end
    local list = sorted(slot, taken)
    view.stack:Begin()
    for _, e in ipairs(list) do row(view, e) end
    view.stack:End()
    local most = Pvp.ROWS * (Win.Parts.ROW + 2)
    view.box:SetSize(Pvp.LIST_W, math.min(view.stack.height, most) + 16)
end

function Pvp.Open(i)
    local slot = Pvp.Slot(i)
    if not (slot and slot.enabled) then return end
    local view = Pvp.view or buildList()
    ns.RetailPage.CloseChoices()
    view.slot = i
    fillList()
    view.box:ClearAllPoints()
    view.box:SetPoint("BOTTOM", Pvp.strip.slots[i], "TOP", 0, 8)
    view.Open()
end

-- ---------------------------------------------------------------------
-- The slots
-- ---------------------------------------------------------------------

local function edge(b, c)
    b.rim:SetColorTexture(c[1], c[2], c[3], 1)
end

local function paintSlot(b)
    local T = ns.Talents
    local slot, id = Pvp.Slot(b.slot), chosen(b.slot)
    local t = Pvp.Info(id)
    local open = slot ~= nil and slot.enabled == true
    b.icon:SetTexture(t and t.icon or nil)
    b.icon:SetShown(t ~= nil)
    local c = t and t.dependenciesUnmet and Pvp.UNMET or { 1, 1, 1 }
    b.icon:SetVertexColor(c[1], c[2], c[3], 1)
    if not open then edge(b, T.LOCKED) elseif t then edge(b, T.FULL) else edge(b, T.AVAIL) end
    b.plus:SetShown(open and not t)
    -- A slot that opened with a level while you played is marked until looked at.
    if slot and not open and (UnitLevel("player") or 0) < (slot.level or 0) then b.waited = true end
    b.fresh = open and b.waited or false
    b.new:SetShown(b.fresh)
    b:SetAlpha(open and 1 or 0.5)
end

local function makeSlot(strip, i)
    local b = CreateFrame("Button", nil, strip)
    b.slot = i
    b:SetSize(Pvp.SIZE, Pvp.SIZE)
    b:SetPoint("RIGHT", strip, "RIGHT", -(Pvp.SLOTS - i) * (Pvp.SIZE + Pvp.GAP), 0)
    b:RegisterForDrag("LeftButton")
    b.rim = b:CreateTexture(nil, "BACKGROUND")
    b.rim:SetAllPoints(b)
    b.bg = b:CreateTexture(nil, "BORDER")
    b.bg:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
    b.bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
    b.bg:SetColorTexture(Style.Warm(0.05, 0.05, 0.055, 1))
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b.bg)
    Style.CropIcon(b.icon)
    b.plus = Style.Text(b, Style.SIZE.head, "CENTER")
    b.plus:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.plus:SetText("+")
    Style.InkText(b.plus, "LABEL")
    b.new = b:CreateTexture(nil, "OVERLAY")
    b.new:SetSize(6, 6)
    b.new:SetPoint("TOPRIGHT", b, "TOPRIGHT", 2, 2)
    b.new:SetColorTexture(1, 1, 1, 1)
    b.new:Hide()
    b:SetScript("OnEnter", function(self)
        if self.fresh then self.waited, self.fresh = nil, false; self.new:Hide() end
        slotTip(self)
    end)
    b:SetScript("OnLeave", function() W.HideTooltip(); if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnClick", function(self)
        if link(chosen(self.slot)) then return end
        if Pvp.Shown() and Pvp.view.slot == self.slot then Pvp.Close() else Pvp.Open(self.slot) end
    end)
    b:SetScript("OnDragStart", function(self)
        local s = Pvp.Slot(self.slot)
        if s and s.selectedTalentID and chosen(self.slot) == s.selectedTalentID and type(PickupPvpTalent) == "function" and not InCombatLockdown() then
            DUI.SafeCall(PickupPvpTalent, s.selectedTalentID)
        end
    end)
    return b
end

local function warTip(b)
    local on = call(CP().IsWarModeDesired) == true
    W.Tooltip(b, PVP_LABEL_WAR_MODE or L["War Mode"], on and L["War Mode is on. Click to change it on the game's own page."]
        or L["War Mode is off. Click to change it on the game's own page."])
end

function Pvp.Build(page)
    local strip = CreateFrame("Frame", nil, page)
    Pvp.strip, page.pvp = strip, strip
    strip:SetPoint("RIGHT", page.actions.frame, "LEFT", -24, 0)
    strip.war = W.Link(strip)
    strip.war.SetLabel(PVP or L["PvP"])
    strip.war:SetPoint("LEFT", strip, "LEFT", 0, 0)
    strip.war:SetScript("OnClick", function() ns.Window.Lend() end)
    strip.war:HookScript("OnEnter", warTip)
    strip.war:HookScript("OnLeave", function() W.HideTooltip() end)
    strip.slots = {}
    for i = 1, Pvp.SLOTS do strip.slots[i] = makeSlot(strip, i) end
    strip:SetSize(Pvp.SLOTS * (Pvp.SIZE + Pvp.GAP) + 8 + (strip.war:GetWidth() or 0), Pvp.SIZE)
    Pvp.Fill()
end

function Pvp.Fill()
    local strip = Pvp.strip
    if not strip then return end
    for _, b in ipairs(strip.slots) do
        paintSlot(b)
        b.new:SetVertexColor(Style.Accent())
        if GameTooltip and GameTooltip:IsOwned(b) then slotTip(b) end
    end
    if Pvp.Shown() then fillList() end
end

if DUI.IS_RETAIL then
    DUI.RegisterEvent("PLAYER_PVP_TALENT_UPDATE", function()
        Pvp.wait, Pvp.token = nil, nil
        Pvp.Fill()
    end)
    for _, e in ipairs({ "WAR_MODE_STATUS_UPDATE", "PLAYER_LEVEL_CHANGED", "PLAYER_SPECIALIZATION_CHANGED" }) do
        -- A spec change comes for everyone in the group.
        DUI.RegisterEvent(e, function(_, unit)
            if e == "PLAYER_SPECIALIZATION_CHANGED" and type(unit) == "string" and unit ~= "player" then return end
            Pvp.Fill()
        end)
    end
end
