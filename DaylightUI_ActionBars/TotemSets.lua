-- Every totem set at once (setting bars.totem.sets). The game's totem bar shows
-- one of a shaman's three sets and switches between them with its summon button;
-- here each set the shaman can call gets its own row in the totem bar's holder:
-- [Call] [Earth] [Fire] [Water] [Air], set 1 on top, Totemic Recall at the end of
-- the first row. The game's bar is parked meanwhile.
--
-- The totems are Daylight UI's own action buttons (Buttons.Make) on the game's
-- totem slots: a set's four slots sit in an action page of their own
-- (C_ActionBar.GetMultiCastBarIndex), slot = (set - 1) * 4 + totem slot on that
-- page, as the game's buttons work it out (SecureTemplates.lua CalculateAction,
-- MultiCastActionBarFrame.lua). A right-click opens the element's list of totems:
-- secure buttons of the game's "multispell" action, which put the picked totem
-- in the clicked row's slot (SetMultiCastSpell), opened by a secure snippet so
-- it works in a fight.

local _, ns = ...
local DUI = DaylightUI

local Sets = {}
ns.TotemSets = Sets

-- The game's own numbers, read from its globals when it has them.
Sets.SUMMON = { 66842, 66843, 66844 }   -- TOTEM_MULTI_CAST_SUMMON_SPELLS
Sets.RECALL = 36936                     -- TOTEM_MULTI_CAST_RECALL_SPELLS[1]
Sets.ORDER = { 2, 1, 3, 4 }             -- SHAMAN_TOTEM_PRIORITIES: earth, fire, water, air
Sets.PER = 4                            -- NUM_MULTI_CAST_BUTTONS_PER_PAGE
Sets.LIST_GAP = 2                       -- between the list's buttons and the totem it opens over

local function summons() return _G.TOTEM_MULTI_CAST_SUMMON_SPELLS or Sets.SUMMON end
local function recall()
    local t = _G.TOTEM_MULTI_CAST_RECALL_SPELLS
    return type(t) == "table" and t[1] or Sets.RECALL
end
local function order() return _G.SHAMAN_TOTEM_PRIORITIES or Sets.ORDER end

local built                 -- the frames, once made
local rows = {}             -- rows[set] = { frame, call, totems[col] }
local lists = {}            -- lists[totem slot] = the pick list for that element
local spellButtons = {}     -- the call buttons and recall
local shownRows, shownCols = 0, 0

function Sets.On()
    if not ns.Totems.IsShaman() then return false end
    local cfg = ns.Shape.Config("totem")
    return type(cfg) == "table" and cfg.sets == true
end

-- Whether the shaman has this spell in the spellbook, as the game's summon button
-- asks (MultiCastSummonSpellButton_Update).
function Sets.Known(spell)
    local book = C_SpellBook and C_SpellBook.IsSpellInSpellBook
    if type(book) ~= "function" then return false end
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    local ok, yes = DUI.SafeReturn(book, spell, bank, false)
    return ok and yes == true
end

-- The action page the totem slots live on, or nil. A page one of Daylight UI's
-- bars or bar 1's forms already use (1-10, bars 6-8's 13-15) is refused: on it the
-- totem buttons would show and cast that bar's spells instead.
function Sets.Page()
    local get = C_ActionBar and C_ActionBar.GetMultiCastBarIndex
    if type(get) ~= "function" then return nil end
    local ok, page = DUI.SafeReturn(get)
    if not ok or type(page) ~= "number" or DUI.IsSecret(page) or page ~= math.floor(page) or page <= 10 then return nil end
    for _, def in ipairs(ns.Bars and ns.Bars.DEFS or {}) do
        if def.kind == "action" and def.page == page then return nil end
    end
    return page
end

-- The totems known for an element, as the game lists them.
function Sets.Spells(slot)
    if type(GetMultiCastTotemSpells) ~= "function" then return {} end
    local out = { DUI.SafeReturn(GetMultiCastTotemSpells, slot) }
    table.remove(out, 1)
    for i = #out, 1, -1 do
        if type(out[i]) ~= "number" then table.remove(out, i) end
    end
    return out
end

-- A right-click on a totem (or the slot's list already open from it) toggles its
-- element's list over it, after closing any other. The list's buttons read the
-- slot from the list (useparent-action), so one list serves every row.
Sets.ON_OPEN = [[
    if button ~= "RightButton" then return end
    local el, action = self:GetAttribute("dui-element"), self:GetAttribute("dui-action")
    if not el or not action then return false end
    local list = owner:GetFrameRef("list" .. el)
    local open = list and list:IsShown() and list:GetAttribute("action") == action
    for i = 1, 4 do
        local other = owner:GetFrameRef("list" .. i)
        if other then other:Hide() end
    end
    if open or not list then return false end
    list:SetAttribute("action", action)
    list:ClearAllPoints()
    list:SetPoint("BOTTOM", self, "TOP", 0, 2)
    list:Show()
    return false
]]
-- A pick closes its list.
Sets.ON_PICK = [[
    local list = owner:GetFrameRef("list" .. self:GetAttribute("dui-element"))
    if list then list:Hide() end
]]

local function hideTip() if GameTooltip then GameTooltip:Hide() end end
local function spellTip(self)
    local id = self.spellID
    if not (GameTooltip and type(id) == "number") then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if id == 0 then
        GameTooltip:SetText(_G.MULTI_CAST_TOOLTIP_NO_TOTEM or DUI.L["No totem"])
    else
        DUI.SafeCall(GameTooltip.SetSpellByID, GameTooltip, id)
    end
    GameTooltip:Show()
end

-- A plain secure button with an icon and a cooldown, for the calls, recall and the
-- lists' choices. Clicks act on release, like the bars' buttons.
local function spellButton(name, parent, kind, spell)
    local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
    local base = ns.Shape.SMALL_BUTTON
    b:SetSize(base, base)
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("type", kind)
    b:SetAttribute("spell", spell)
    b.spellID = spell
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints()
    b:SetScript("OnEnter", spellTip)
    b:SetScript("OnLeave", hideTip)
    return b
end

local function paintSpell(b)
    local id = b.spellID
    if type(id) ~= "number" or id == 0 then
        b.icon:SetTexture(nil)
        return
    end
    local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
    b.icon:SetTexture(DUI.Art(tex))
end

-- The calls' and recall's cooldowns, through the client's duration object (the
-- times are secret in a fight).
local function paintCooldown(b)
    local get = C_Spell and C_Spell.GetSpellCooldownDuration
    local cd = b.cooldown
    if type(get) ~= "function" or not cd then return end
    local ok, d = DUI.SafeReturn(get, b.spellID, false)
    if ok and type(d) ~= "nil" and type(cd.SetCooldownFromDurationObject) == "function" then
        DUI.SafeCall(cd.SetCooldownFromDurationObject, cd, d, true)
    elseif cd.Clear then
        cd:Clear()
    end
end

function Sets.PaintSpells()
    for _, b in ipairs(spellButtons) do
        if b:IsShown() then paintCooldown(b) end
    end
end

-- The list's "no totem" choice shows as an empty slot, as on the game's list.
local function isNone(b) return b.spellID == 0 end

-- A small tab over a totem while the mouse is on it: the list opens from there
-- (right-click), as the game's open arrow does. It never takes the mouse, so the
-- row above stays clickable, and it only changes alpha, so a fight is no problem.
local function addHint(b)
    local W, Style, T = DUI.Widgets, DUI.Style, ns.Totems
    local tab = CreateFrame("Frame", nil, b)
    tab:SetSize(T.TAB[1], T.TAB[2])
    tab:SetPoint("BOTTOM", b, "TOP", 0, 1)
    tab:EnableMouse(false)
    tab:SetFrameLevel(b:GetFrameLevel() + 5)
    Style.Shell(tab)
    tab.chev = W.Icon(tab, "ui-chevron.png", T.ARROW, Style.INK.LABEL, "OVERLAY")
    tab.chev:SetPoint("CENTER", tab, "CENTER", 0, 0)
    tab.chev:SetRotation(T.ARROWS.Open)
    tab:SetAlpha(0)
    b.listHint = tab
    b:HookScript("OnEnter", function()
        if not tab.open then DUI.Motion.AlphaTo(tab, 1, DUI.Motion.FAST) end
    end)
    b:HookScript("OnLeave", function()
        if not tab.open then DUI.Motion.AlphaTo(tab, 0, DUI.Motion.FAST) end
    end)
end

-- While a list is open over a totem, that totem's tab steps aside: the list sits
-- where the tab was.
local function markOpen(slot)
    local list = lists[slot]
    local action = list and list:IsShown() and list:GetAttribute("action")
    for _, row in pairs(rows) do
        for _, b in ipairs(row.totems) do
            local tab = b.listHint
            if tab and b:GetAttribute("dui-element") == slot then
                local open = action ~= nil and b:GetAttribute("dui-action") == action
                tab.open = open or nil
                if open or not b:IsMouseOver() then DUI.Motion.AlphaTo(tab, 0, DUI.Motion.FAST) end
            end
        end
    end
end

local function makeList(slot, header)
    local list = CreateFrame("Frame", "DaylightUITotemPick" .. slot, UIParent, "SecureHandlerBaseTemplate")
    list:SetFrameStrata("DIALOG")
    list:SetSize(1, 1)
    list:Hide()
    list.buttons = {}
    list.slot = slot
    list:HookScript("OnShow", function(self)
        self:SetAlpha(0)
        DUI.Motion.AlphaTo(self, 1, DUI.Motion.FAST)
        markOpen(slot)
    end)
    list:HookScript("OnHide", function() markOpen(slot) end)
    SecureHandlerSetFrameRef(header, "list" .. slot, list)
    lists[slot] = list
    return list
end

local function pickButton(list, i, header)
    local b = list.buttons[i]
    if b then return b end
    b = spellButton("DaylightUITotemPick" .. list.slot .. "Button" .. i, list, "multispell", 0)
    b:SetAttribute("useparent-action", true)
    b:SetAttribute("dui-element", list.slot)
    SecureHandlerWrapScript(b, "OnClick", header, Sets.ON_PICK)
    ns.Skin.SetBar(b, "totem")
    ns.Skin.SetEmptyTest(b, isNone)
    ns.Skin.Apply(b)
    list.buttons[i] = b
    return b
end

-- One element's choices, "no totem" first at the bottom, then its totems upward.
-- Out of combat: a new totem learned in a fight joins after it.
local function fillList(slot, s, pad)
    local list = lists[slot]
    if not list then return end
    local spells = Sets.Spells(slot)
    local base = ns.Shape.SMALL_BUTTON
    local step = base + pad / s
    local n = #spells + 1
    for i = 1, math.max(n, #list.buttons) do
        if i <= n then
            local b = pickButton(list, i, built.header)
            local id = i == 1 and 0 or spells[i - 1]
            b.spellID = id
            b:SetAttribute("spell", id)
            paintSpell(b)
            b:ClearAllPoints()
            b:SetPoint("BOTTOM", list, "BOTTOM", 0, (i - 1) * step)
            b:Show()
            ns.Skin.UpdateEmpty(b, true)
        else
            list.buttons[i]:Hide()
        end
    end
    list:SetScale(s)
    list:SetSize(base, n * base + (n - 1) * pad / s)
end

-- Makes every frame once: the secure header holding the rows, each row's call
-- button and four totems, the recall button and the four lists. Out of combat.
-- Returns false while there's nothing to make it on.
function Sets.Build(holder)
    if built then return true end
    if InCombatLockdown() or not Sets.On() then return false end
    local page = Sets.Page()
    if not page then return false end
    local any = false
    for _, id in ipairs(summons()) do any = any or Sets.Known(id) end
    if not any then return false end
    local header = CreateFrame("Frame", "DaylightUITotemSets", holder, "SecureHandlerBaseTemplate")
    header:SetAllPoints(holder)
    built = { header = header, page = page }
    -- Twelve of Daylight UI's action buttons, numbered as the game's totem buttons
    -- are (set by set, columns in the game's element order); each then gets the
    -- slot of its own element.
    local def = { key = "totem", num = "Totem", page = page, command = "MULTICASTACTIONBUTTON", label = "Totem Bar" }
    local made = ns.Buttons.Make(def, header)
    local ord = order()
    for set = 1, #summons() do
        local f = CreateFrame("Frame", "DaylightUITotemSet" .. set, header)
        f:SetAllPoints(header)
        f:Hide()
        local row = { frame = f, totems = {} }
        row.call = spellButton("DaylightUITotemSetCall" .. set, f, "spell", summons()[set])
        spellButtons[#spellButtons + 1] = row.call
        for col = 1, Sets.PER do
            local b = made[(set - 1) * Sets.PER + col]
            local slot = ord[col]
            local action = ns.Buttons.Slot(page, (set - 1) * Sets.PER + slot)
            b:SetParent(f)
            b:SetAttribute("action", action)
            -- A right-click opens the list, never casts.
            b:SetAttribute("type2", "")
            b:SetAttribute("dui-element", slot)
            b:SetAttribute("dui-action", action)
            b:RegisterForClicks("AnyUp")
            SecureHandlerWrapScript(b, "OnClick", header, Sets.ON_OPEN)
            addHint(b)
            row.totems[col] = b
        end
        rows[set] = row
    end
    ns.Buttons.SlotsChanged()
    built.recall = spellButton("DaylightUITotemSetRecall", rows[1].frame, "spell", recall())
    spellButtons[#spellButtons + 1] = built.recall
    for _, slot in ipairs(ord) do makeList(slot, header) end
    for _, b in ipairs(spellButtons) do paintSpell(b) end
    -- The calls' cooldowns, and the totems' pictures when the game changes a slot.
    local events = CreateFrame("Frame")
    for _, e in ipairs({ "SPELL_UPDATE_COOLDOWN", "ACTIONBAR_UPDATE_COOLDOWN" }) do events:RegisterEvent(e) end
    events:RegisterEvent("UPDATE_MULTI_CAST_ACTIONBAR")
    events:SetScript("OnEvent", function(_, event)
        if event == "UPDATE_MULTI_CAST_ACTIONBAR" then
            for _, row in pairs(rows) do
                for _, b in ipairs(row.totems) do ns.Buttons.Queue(b) end
            end
        else
            Sets.PaintSpells()
        end
    end)
    Sets.Skin()
    return true
end

-- Every frame of it wears the totem bar's look (Totems.Apply, after a look change).
function Sets.Skin()
    if not built then return end
    local Skin = ns.Skin
    for _, row in pairs(rows) do
        for _, b in ipairs(row.totems) do
            Skin.SetOwn(b)
            Skin.SetBar(b, "totem")
            Skin.Apply(b)
        end
    end
    for _, b in ipairs(spellButtons) do
        Skin.SetBar(b, "totem")
        Skin.Apply(b)
    end
    for _, list in pairs(lists) do
        for _, b in ipairs(list.buttons) do Skin.Apply(b); Skin.UpdateEmpty(b, true) end
    end
end

local function closeLists()
    for _, list in pairs(lists) do list:Hide() end
end

-- Everything put away (the switch off). Out of combat.
function Sets.HideAll()
    shownRows, shownCols = 0, 0
    if not built then return end
    closeLists()
    built.header:Hide()
end

-- Lays the rows out in the holder: a row for each Call known, a column for each
-- element with a totem known (the game hides the others on every set), the bar's
-- size, spacing and direction. Out of combat. Returns the holder's width, height.
function Sets.Layout(holder, cfg)
    if not Sets.Build(holder) then
        Sets.HideAll()
        return nil
    end
    local s = cfg.size / 100
    local base = ns.Shape.SMALL_BUTTON
    local step = base + (cfg.pad or 2) / s
    local ord = order()
    local cols = {}
    for col, slot in ipairs(ord) do
        if #Sets.Spells(slot) > 0 then cols[#cols + 1] = col end
    end
    local function put(b, x, y)
        if cfg.vertical then x, y = y, x end
        b:SetScale(s)
        b:SetSize(base, base)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", holder, "TOPLEFT", x * step, -y * step)
        b:Show()
    end
    closeLists()
    built.header:Show()
    local y = 0
    local hasRecall = Sets.Known(recall())
    local first = true
    for set, row in ipairs(rows) do
        local on = #cols > 0 and Sets.Known(summons()[set])
        if on then
            local was = row.frame:IsShown()
            row.frame:Show()
            -- A row that comes in later (a Call just learned) fades in.
            if not was and Sets.laidOut then
                row.frame:SetAlpha(0)
                DUI.Motion.AlphaTo(row.frame, 1, DUI.Motion.NORMAL)
            end
            put(row.call, 0, y)
            local shown = {}
            for x, col in ipairs(cols) do
                put(row.totems[col], x, y)
                shown[col] = true
            end
            for col, b in ipairs(row.totems) do
                if not shown[col] then b:Hide() end
            end
            if first then
                first = false
                if hasRecall then
                    built.recall:SetParent(row.frame)
                    put(built.recall, #cols + 1, y)
                else
                    built.recall:Hide()
                end
            end
            y = y + 1
        else
            row.frame:Hide()
        end
    end
    if first then built.recall:Hide() end
    for _, slot in ipairs(ord) do fillList(slot, s, cfg.pad or 2) end
    for _, b in ipairs(spellButtons) do paintSpell(b) end
    Sets.PaintSpells()
    Sets.laidOut = true
    shownRows = y
    shownCols = #cols > 0 and (#cols + 1 + (hasRecall and 1 or 0)) or 0
    if shownRows == 0 then return nil end
    local across, down = shownCols, shownRows
    if cfg.vertical then across, down = down, across end
    local w = (across * base + (across - 1) * (cfg.pad or 2) / s) * s
    local h = (down * base + (down - 1) * (cfg.pad or 2) / s) * s
    return w, h
end

-- Whether the rows stand in for the game's bar now: switched on, made, and a row
-- to show. Otherwise the game's bar is there as before.
function Sets.Holding() return built ~= nil and Sets.On() and shownRows > 0 and shownCols > 0 end

-- The totem bar laid out again, after a fight when one is on (a Call learned, a
-- totem learned, the game's slots filled).
local function totemDef()
    for _, def in ipairs(ns.Bars.DEFS) do
        if def.key == "totem" then return def end
    end
end
function Sets.Relayout()
    local def = totemDef()
    if not def then return end
    ns.Bars.LayoutBar(def)
    DUI.Movers.Recheck(ns.Bars.MoverKey(def))
    ns.Bars.PaintBacksSoon()
    Sets.Skin()
end
local again = DUI.Soon(function()
    if Sets.On() then DUI.AfterCombat(Sets.Relayout, "totemsets:layout") end
end)

-- From the totem bar's Setup, for a shaman: the events a new Call or totem comes
-- with, and the frames now when the switch is already on (so a reload in a fight
-- has them).
function Sets.Setup(holder)
    for _, event in ipairs({ "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "UPDATE_MULTI_CAST_ACTIONBAR" }) do
        DUI.RegisterEvent(event, again)
    end
    if Sets.On() then DUI.SafeCall(Sets.Build, holder) end
end
