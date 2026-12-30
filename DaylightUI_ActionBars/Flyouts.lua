-- The tray a grouped spell (poisons, portals, blessings) opens from a bar.
--
-- The game's own tray can't be used from Daylight UI's buttons. A click there
-- makes the game read the button's "popup" field, and an addon wrote that field,
-- so the game trusts nothing it does after it and refuses to cast what the tray
-- holds. This tray is made of plain secure buttons, opened by a secure snippet, so
-- it also works in a fight. What each group holds is written on it outside one.
--
-- It follows the game's tray (Blizzard_ActionBar SpellFlyout.lua): known spells
-- only, the highest rank of each, no empty Call Pet slots; a second click, a cast,
-- another bar button, Escape or a page change closes it.

local _, ns = ...
local DUI = DaylightUI

local Flyouts = {}
ns.Flyouts = Flyouts

Flyouts.SCALE = 0.8     -- of the button it opens on
Flyouts.GAP = 4         -- between its buttons
Flyouts.EDGE = 6        -- from the button to the first one
Flyouts.SLOTS = 180     -- action slots looked through for groups

local tray
local made = {}         -- its buttons
local shownSpell = {}   -- spell -> what it is right now (an override)

local function call(fn, ...)
    if type(fn) == "function" then return fn(...) end
end

-- A click on a bar button. Returns false to stop the button's own click.
Flyouts.ON_CLICK = [[
    if self:GetAttribute("type") ~= "action" then return end
    local kind, id = GetActionInfo(self:GetAttribute("action"))
    local open = owner:IsShown() and owner:GetAttribute("dui-on") == self:GetName()
    owner:Hide()
    if kind ~= "flyout" or owner:GetAttribute("dui-holding") then return end
    local n = owner:GetAttribute("n-" .. id) or 0
    if open or n == 0 then return false end
    local base, gap, edge = owner:GetAttribute("dui-base"), owner:GetAttribute("dui-gap"), owner:GetAttribute("dui-edge")
    local dir = self:GetAttribute("flyoutDirection") or "UP"
    local from, to, dx, dy = "BOTTOM", "TOP", 0, 1
    if dir == "DOWN" then from, to, dx, dy = "TOP", "BOTTOM", 0, -1
    elseif dir == "LEFT" then from, to, dx, dy = "RIGHT", "LEFT", -1, 0
    elseif dir == "RIGHT" then from, to, dx, dy = "LEFT", "RIGHT", 1, 0 end
    for i = 1, owner:GetAttribute("dui-made") do
        local b = owner:GetFrameRef("b" .. i)
        if i <= n then
            local far = edge + (i - 1) * (base + gap)
            b:SetAttribute("spell", owner:GetAttribute("s-" .. id .. "-" .. i))
            b:ClearAllPoints()
            b:SetPoint(from, owner, from, dx * far, dy * far)
            b:Show()
        else
            b:Hide()
        end
    end
    local long = edge + n * (base + gap) - gap
    owner:SetParent(self)
    owner:SetScale(self:GetWidth() * owner:GetAttribute("dui-scale") / base)
    owner:SetWidth(dx == 0 and base or long)
    owner:SetHeight(dx == 0 and long or base)
    owner:ClearAllPoints()
    owner:SetPoint(from, self, to, 0, 0)
    owner:SetAttribute("dui-on", self:GetName())
    owner:SetAttribute("dui-count", n)
    owner:SetBindingClick(true, "ESCAPE", "DaylightUIFlyoutClose")
    owner:Show()
    return false
]]
-- A pick closes it, a link into chat doesn't.
Flyouts.ON_PICK = [[ if not IsModifiedClick("CHATLINK") then owner:Hide() end ]]
-- Also when the bar under it goes: it isn't open when the bar comes back.
Flyouts.ON_HIDE = [[ self:ClearBindings() self:Hide() ]]
Flyouts.ON_PAGE = [[ self:Hide() ]]
Flyouts.PAGES = "[vehicleui]v;[overridebar]o;[possessbar]p;[shapeshift]s;[bar:2]2;[bar:3]3;[bar:4]4;[bar:5]5;[bar:6]6;"
    .. "[bonusbar:1]b1;[bonusbar:2]b2;[bonusbar:3]b3;[bonusbar:4]b4;[bonusbar:5]b5;1"

-- ---------------------------------------------------------------------
-- What a group holds
-- ---------------------------------------------------------------------

function Flyouts.Spells(id)
    local out = {}
    local _, _, count, known = call(GetFlyoutInfo, id)
    if type(count) ~= "number" or known == false then return out end
    local lastName, lastLevel
    for i = 1, count do
        local spell, now, has, name = call(GetFlyoutSlotInfo, id, i)
        local pet, petName = nil, nil
        if type(spell) == "number" then pet, petName = call(_G.GetCallPetSpellInfo, spell) end
        if type(spell) == "number" and has and not (pet and (petName == nil or petName == "")) then
            shownSpell[spell] = now
            local level = call(C_Spell and C_Spell.GetSpellLevelLearned, spell) or 0
            if name ~= nil and name == lastName then
                -- Ranks come lowest first: the higher one takes the spot.
                if level > lastLevel then out[#out], lastLevel = spell, level end
            else
                out[#out + 1] = spell
                lastName, lastLevel = name, level
            end
        end
    end
    return out
end

function Flyouts.IsGroup(btn)
    local slot = ns.Buttons.SlotOf(btn)
    return slot ~= nil and GetActionInfo(slot) == "flyout"
end

-- ---------------------------------------------------------------------
-- The buttons
-- ---------------------------------------------------------------------

local function paint(b)
    local id = b.spellID
    if type(id) ~= "number" then return end
    local S = C_Spell
    local get = S.GetSpellCooldownDuration
    local ok, d = false, nil
    if type(get) == "function" then ok, d = DUI.SafeReturn(get, id, false) end
    if ok and type(d) ~= "nil" then
        DUI.SafeCall(b.cooldown.SetCooldownFromDurationObject, b.cooldown, d, true)
    else
        b.cooldown:Clear()
    end
    b:SetChecked(call(S.IsCurrentSpell, id) == true)
    local usable, noPower = call(S.IsSpellUsable, id)
    if usable then b.icon:SetVertexColor(1, 1, 1)
    elseif noPower then b.icon:SetVertexColor(0.5, 0.5, 1)
    else b.icon:SetVertexColor(0.4, 0.4, 0.4) end
    if type(S.GetSpellDisplayCount) == "function" then b.Count:SetText(S.GetSpellDisplayCount(id, 99)) end
end

local function each(fn)
    for i = 1, tray and tray:GetAttribute("dui-count") or 0 do fn(made[i]) end
end

local function dress(b)
    b.spellID = b:GetAttribute("spell")
    b.icon:SetTexture(C_Spell.GetSpellTexture(shownSpell[b.spellID] or b.spellID))
    paint(b)
end

local function tip(self)
    if not self.spellID then return end
    if type(GameTooltip_SetDefaultAnchor) == "function" and GetCVar("UberTooltips") == "1" then
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
    else
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT", 4, 4)
    end
    DUI.SafeCall(GameTooltip.SetSpellByID, GameTooltip, self.spellID)
    GameTooltip:Show()
end

local function drag(self)
    if InCombatLockdown() or not self.spellID then return end
    if Settings.GetValue("lockActionBars") and not IsModifiedClick("PICKUPACTION") then return end
    C_Spell.PickupSpell(self.spellID)
end

-- The link key inserts the spell in chat instead of casting it.
local function link(self)
    if not IsModifiedClick("CHATLINK") or not self.spellID then return end
    local text = C_Spell.GetSpellLink(self.spellID)
    if text then DUI.InsertLink(text) end
end
local MODS = { SHIFT = "shift-", CTRL = "ctrl-", ALT = "alt-" }
local function linkKey(b)
    local mods, num = tostring(call(GetModifiedClick, "CHATLINK") or ""):match("^(.-)%-?BUTTON(%d)$")
    local at = mods and MODS[mods]
    local want = at and at .. "type" .. num or nil
    if b.linkAttr == want then return end
    if b.linkAttr then b:SetAttribute(b.linkAttr, nil) end
    if want then b:SetAttribute(want, "") end
    b.linkAttr = want
end

local function make(i)
    local b = CreateFrame("CheckButton", "DaylightUIFlyoutButton" .. i, tray, "SecureActionButtonTemplate")
    local base = ns.Shape.SMALL_BUTTON
    b:SetSize(base, base)
    b:RegisterForClicks("AnyUp")
    b:RegisterForDrag("LeftButton")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type", "spell")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:SetCheckedTexture(ns.Skin.SWIPE_FILE)
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints()
    b.Count = DUI.Style.Text(b, 12, "RIGHT")
    b:SetScript("OnEnter", tip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", drag)
    b:SetScript("PostClick", function(self) link(self); paint(self) end)
    SecureHandlerWrapScript(b, "OnClick", tray, Flyouts.ON_PICK)
    SecureHandlerSetFrameRef(tray, "b" .. i, b)
    ns.Skin.SetBar(b, "main")
    ns.Skin.Apply(b)
    b:Hide()
    made[i] = b
    return b
end

-- ---------------------------------------------------------------------
-- The tray
-- ---------------------------------------------------------------------

local function build()
    tray = CreateFrame("Frame", "DaylightUIFlyout", UIParent, "SecureHandlerShowHideTemplate,SecureHandlerStateTemplate")
    Flyouts.tray = tray
    tray:Hide()
    tray:SetSize(1, 1)
    -- On its own layer above every bar, whatever button it opens on.
    ns.Keys.LiftTray(tray)
    for k, v in pairs({ base = ns.Shape.SMALL_BUTTON, gap = Flyouts.GAP, edge = Flyouts.EDGE, scale = Flyouts.SCALE, made = 0 }) do
        tray:SetAttribute("dui-" .. k, v)
    end
    tray:SetAttribute("_onhide", Flyouts.ON_HIDE)
    tray:SetAttribute("_onstate-page", Flyouts.ON_PAGE)
    RegisterStateDriver(tray, "page", Flyouts.PAGES)
    local close = CreateFrame("Button", "DaylightUIFlyoutClose", UIParent, "SecureHandlerClickTemplate")
    SecureHandlerSetFrameRef(close, "tray", tray)
    close:SetAttribute("_onclick", [[ self:GetFrameRef("tray"):Hide() ]])
    close:RegisterForClicks("AnyUp")
    local events = { "SPELL_UPDATE_COOLDOWN", "CURRENT_SPELL_CAST_CHANGED", "SPELL_UPDATE_USABLE", "BAG_UPDATE", "SPELL_FLYOUT_UPDATE" }
    tray:HookScript("OnShow", function(self)
        self.on = self:GetParent()
        self:SetAlpha(0)
        DUI.Motion.AlphaTo(self, 1, DUI.Motion.FAST)
        each(dress)
        for _, e in ipairs(events) do self:RegisterEvent(e) end
        Flyouts.Arrow(self.on)
    end)
    tray:HookScript("OnHide", function(self)
        for _, e in ipairs(events) do self:UnregisterEvent(e) end
        if self.on then Flyouts.Arrow(self.on) end
    end)
    tray:SetScript("OnEvent", function() each(paint) end)
end

-- What every group on the bars holds, written on the tray. Out of combat.
function Flyouts.Fill()
    if not tray then return end
    local most, seen = 0, {}
    for slot = 1, Flyouts.SLOTS do
        local kind, id = GetActionInfo(slot)
        if kind == "flyout" and type(id) == "number" and not seen[id] then
            seen[id] = true
            local list = Flyouts.Spells(id)
            tray:SetAttribute("n-" .. id, #list)
            for i, spell in ipairs(list) do tray:SetAttribute("s-" .. id .. "-" .. i, spell) end
            most = math.max(most, #list)
        end
    end
    for i = #made + 1, most do make(i) end
    tray:SetAttribute("dui-made", #made)
    for _, b in ipairs(made) do linkKey(b) end
end

function Flyouts.OpenOn(btn) return tray ~= nil and tray:IsShown() and tray:GetParent() == btn end

-- Whether a bar has the tray open, so it doesn't fade away under it.
function Flyouts.OpenIn(holder)
    return tray ~= nil and tray:IsShown() and tray:GetParent():GetParent() == holder
end

-- The little arrow on a button that holds a group, drawn by the game's own code.
function Flyouts.Arrow(btn)
    btn:UpdateArrowShown()
    btn:UpdateArrowPosition()
    btn:UpdateArrowRotation()
    if btn.UpdateBorderShadow then btn:UpdateBorderShadow() end
end

local function never() end

-- The game's tray code on a bar button only draws the arrow: it never hands the
-- button the game's tray. Right after the button is made.
function Flyouts.Take(btn)
    if btn.popup then btn.popup = nil end    -- slot 1 held a group while it was made
    btn.UpdateFlyout = Flyouts.Arrow
    btn.HasPopup = Flyouts.IsGroup
    btn.IsPopupOpen = Flyouts.OpenOn
    btn.GetPopupDirection = function(self) return self:GetAttribute("flyoutDirection") or "UP" end
    btn.ClosePopup, btn.TogglePopup = never, never
end

-- Something on the mouse goes into the slot instead of opening its group.
local function holding(on)
    if InCombatLockdown() or (tray:GetAttribute("dui-holding") or false) == on then return end
    tray:SetAttribute("dui-holding", on)
end

function Flyouts.Wire(buttons)
    build()
    for _, btn in ipairs(buttons) do
        btn:HookScript("PreClick", function() holding(GetCursorInfo() ~= nil) end)
        btn:HookScript("PostClick", function() holding(false) end)
        SecureHandlerWrapScript(btn, "OnClick", tray, Flyouts.ON_CLICK)
    end
    local again = DUI.Soon(function() DUI.AfterCombat(Flyouts.Fill, "flyouts:fill") end)
    for _, e in ipairs({ "SPELLS_CHANGED", "PET_STABLE_UPDATE", "SPELL_FLYOUT_UPDATE", "UPDATE_BINDINGS" }) do
        DUI.RegisterEvent(e, again)
    end
end
