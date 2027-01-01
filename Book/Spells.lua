-- Spellbook page: all spells in one scrolling list, two per line, one
-- section per skill line (SpellData). Chips jump to sections, and search
-- matches name and rank. Cooldown sweeps come from the game's duration objects.
--
-- With hideLowRanks off, lower ranks are listed after their spell. The switch
-- only appears when the character has lower ranks at all (the game hides its
-- own for warriors and rogues).
--
-- Out of combat, clicks cast through the single secure button from Cast.lua.
-- In combat, Fight.lua lays a cast button over every row; the chips still jump
-- through it, while search and folds are frozen (Spells.Freeze). Dragging
-- picks the spell up, which the game blocks for addon code in combat.
-- Shift-click links the spell, or inserts its name into the macro being edited.
-- Spells learned since the book was last opened glow until hovered
-- (DB.Character().spellsSeen).

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Spells = {}
ns.Spells = Spells

Spells.EDGE = 12
Spells.TOP = 44       -- chips and search row
Spells.CHIP_Y = 11    -- the chips, down from the page's top
Spells.FOOT = 40      -- lower ranks switch row
Spells.ROW = 40       -- one line of spells
Spells.COL_GAP = 10
Spells.CELL_MIN = 270 -- minimum cell width; resizing wider adds columns
Spells.ICON = 34
Spells.BORDER = 2     -- icon border, in screen pixels
Spells.RUN_SIZE = 18  -- the autocast light
Spells.CORNER_ARM, Spells.CORNER_PX = 7, 2   -- autocast-off corners: arm length, thickness
Spells.SWITCH_W, Spells.SWITCH_GAP = 160, 12   -- the footer switches
Spells.SHEEN_W = 12   -- the band crossing a spell that's on no bar
Spells.SHEEN_ALPHA = 0.5
Spells.SHEEN_EVERY = DUI.Motion.SLOW * 3.5   -- rest between sweeps (a sweep is SLOW * 2)
-- UPDATE_SHAPESHIFT_FORM: some icons follow the form (a druid's Attack), as the game's book redraws them.
Spells.EVENTS = { "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "UNIT_PET", "PET_BAR_UPDATE", "UPDATE_SHAPESHIFT_FORM" }
if DUI.IS_RETAIL then Spells.EVENTS[#Spells.EVENTS + 1] = "PLAYER_SPECIALIZATION_CHANGED" end

-- Warm text tones for name, rank and unavailable spells.
Spells.NAME = { 0.93, 0.89, 0.82 }
DUI.Palette.Role("book.spell.name", Spells.NAME)   -- a theme can replace it (Palette.lua)
Spells.SOFT = { 0.74, 0.70, 0.63 }
DUI.Palette.Role("book.spell.soft", Spells.SOFT)   -- a theme can replace it (Palette.lua)
Spells.QUIET = { 0.55, 0.51, 0.45 }
DUI.Palette.Role("book.spell.quiet", Spells.QUIET)   -- a theme can replace it (Palette.lua)

local WHITE = "Interface\\Buttons\\WHITE8X8"
local function color(fs, c, a) DUI.Palette.Paint(fs, "SetTextColor", c, a or 1) end

-- ---------------------------------------------------------------------
-- New spell glow
-- ---------------------------------------------------------------------

local function seenKey(cell) return cell.baseID or cell.spellID or cell.name end

-- Rows that aren't a spell of yours to cast: another spec's spell, a group
-- that pops out (retail's, and Classic's book flyouts where the game's book
-- shows them as one entry), the one-button assistant.
local function apart(cell) return cell.offSpec or cell.flyout or cell.assist end

-- The very first read only records what's there, so nothing glows.
function Spells.Seen()
    local char = DUI.DB and DUI.DB.Character and DUI.DB.Character()
    if not char then return nil end
    if not char.spellsSeen then
        char.spellsSeen = {}
        Spells.seeding = true
    end
    return char.spellsSeen
end

function Spells.IsNew(cell)
    local seen = Spells.Seen()
    -- A group glows as long as a spell inside it does.
    if cell.members and not cell.offSpec then
        local new = false
        for _, inside in ipairs(cell.members) do new = Spells.IsNew(inside) or new end
        return new
    end
    -- Lower ranks are never new, even if they only now appear in the list.
    if not seen or cell.passive or cell.future or cell.low or apart(cell) then return false end
    local key = seenKey(cell)
    if key == nil then return false end
    if Spells.seeding then seen[key] = true; return false end
    return not seen[key]
end

function Spells.MarkSeen(cell)
    local seen = Spells.Seen()
    local key = cell and seenKey(cell)
    if seen and key ~= nil then seen[key] = true end
end

-- ---------------------------------------------------------------------
-- Spell cells
-- ---------------------------------------------------------------------

local function makeCell(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("AnyUp")   -- click-cast mode can bind any mouse button
    b:RegisterForDrag("LeftButton")
    b.hover = b:CreateTexture(nil, "BACKGROUND")
    b.hover:SetTexture(WHITE)
    b.hover:SetAllPoints(b)
    b.hover:Hide()
    b.glow = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.glow:SetTexture(WHITE)
    b.glow:SetAllPoints(b)
    b.glow:SetBlendMode("ADD")
    b.glow:Hide()
    -- Icon framed like the action bar buttons.
    b.well = CreateFrame("Frame", nil, b)
    b.well:SetSize(Spells.ICON, Spells.ICON)
    b.well:SetPoint("LEFT", b, "LEFT", 4, 0)
    b.shell = Style.Shell(b.well, { borderPx = Spells.BORDER, noBevel = true })
    b.icon = b.well:CreateTexture(nil, "ARTWORK")
    Style.CropIcon(b.icon)
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints(b.icon)
    if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(true) end
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("TOPLEFT", b.well, "TOPRIGHT", 8, -2)
    b.name:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.name:SetWordWrap(false)
    b.rank = Style.Text(b, Style.SIZE.small, "LEFT")
    b.rank:SetPoint("BOTTOMLEFT", b.well, "BOTTOMRIGHT", 8, 2)
    b.rank:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.rank:SetWordWrap(false)
    b.shine = b:CreateTexture(nil, "OVERLAY")
    b.shine:SetTexture(WHITE)
    b.shine:SetBlendMode("ADD")
    b.shine:Hide()
    -- A pet spell's autocast: a light round the icon while it's on, dim corners
    -- while it could be (SpellBookItemMixin:UpdateAutoCast).
    b.run = DUI.Motion.EdgeRun(b.well, { size = Spells.RUN_SIZE })
    b.corners = {}
    local arm, t = Spells.CORNER_ARM, Spells.CORNER_PX
    for i, at in ipairs({ { "TOPLEFT", -t, t, arm, t }, { "TOPLEFT", -t, t, t, arm },
                          { "BOTTOMRIGHT", t, -t, arm, t }, { "BOTTOMRIGHT", t, -t, t, arm } }) do
        local c = b.well:CreateTexture(nil, "OVERLAY", nil, 5)
        c:SetTexture(WHITE)
        c:SetSize(at[4], at[5])
        c:SetPoint(at[1], b.well, at[1], at[2], at[3])
        c:Hide()
        b.corners[i] = c
    end
    -- A spell on no bar shimmers now and then (the game's ActionBarHighlight).
    b.sheen = b.well:CreateTexture(nil, "OVERLAY", nil, 4)
    b.sheen:SetTexture(DUI.MEDIA .. "glow.png")
    b.sheen:SetBlendMode("ADD")
    b.sheen:SetHeight(Spells.ICON)
    b.sheen:Hide()
    b:SetScript("OnEnter", function(self)
        Spells.Enter(self)
        if ns.Cast and not Spells.binding then ns.Cast.Over(self) end
    end)
    b:SetScript("OnLeave", function(self) Spells.Leave(self) end)
    b:SetScript("OnDragStart", function(self) if not Spells.binding then Spells.Drag(self) end end)
    b:SetScript("OnClick", function(self, button)
        local cell = self.cell
        if cell and cell.flyout and button == "LeftButton" and not Spells.frozen
            and not IsModifiedClick("CHATLINK") and not IsModifiedClick("PICKUPACTION") then
            ns.Groups.Toggle(self)
        elseif Spells.binding then Spells.BindClick(self, button)
        else Spells.Modified(self, button) end
    end)
    return b
end
Spells.MakeCell = makeCell   -- a group's tray holds the same cells (Groups.lua)

-- Every spell cell showing in the list.
function Spells.Cells()
    local out = {}
    for _, p in ipairs(Spells.page and Spells.page.stack.used or {}) do
        for _, b in ipairs(p.cells or {}) do if b:IsShown() and b.cell then out[#out + 1] = b end end
    end
    return out
end

-- Where a cell sits: x and y from the top left of what the list shows, its width,
-- its column k and how many columns n there are.
function Spells.BoxOf(cell)
    local stack = Spells.page.stack
    for _, p in ipairs(stack.used) do
        for k, b in ipairs(p.cells or {}) do
            if b == cell and p.cw and type(p.stackY) == "number" then
                return { x = (k - 1) * (p.cw + Spells.COL_GAP), y = p.stackY - stack:Scrolled(), cw = p.cw, k = k, n = p.n or 2 }
            end
        end
    end
end

-- How much of the list shows, top to bottom: the page's made or saved size while
-- the client hasn't laid the list out yet.
function Spells.View()
    local h = Spells.page.stack.scroll:GetHeight()
    if type(h) == "number" and h > 0 then return h end
    local _, ht = ns.Window.PageSize("spells")
    return ht - (Win.HEADER + 1) - Spells.TOP - Spells.FOOT
end

-- How many columns fit in width w.
function Spells.Cols(w)
    return math.max(2, math.floor((w + Spells.COL_GAP) / (Spells.CELL_MIN + Spells.COL_GAP)))
end

local function layPair(pair, w)
    local n = pair.n or 2
    local cw = math.floor((w - (n - 1) * Spells.COL_GAP) / n)
    pair.cw = cw   -- read by Spells.Rows for the combat cast buttons
    for k = 1, n do
        local b = pair.cells[k]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", pair, "TOPLEFT", (k - 1) * (cw + Spells.COL_GAP), 0)
        b:SetSize(cw, Spells.ROW)
        b.lastColumn = k == n   -- a group's tray opens to the left there
    end
end

local function makePair(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.cells = { makeCell(f), makeCell(f) }
    f.Stretch = function(w) layPair(f, w) end
    return f
end

function Spells.PaintCooldown(b)
    local c = b.cell
    local d
    if c and c.slot and type(C_SpellBook.GetSpellBookItemCooldownDuration) == "function" then
        d = C_SpellBook.GetSpellBookItemCooldownDuration(c.slot, c.bank)
    elseif c and c.spellID and C_Spell and type(C_Spell.GetSpellCooldownDuration) == "function" then
        d = C_Spell.GetSpellCooldownDuration(c.spellID)
    end
    if type(d) == "nil" or c.passive then
        if b.cd.Clear then b.cd:Clear() end
        return
    end
    if type(b.cd.SetCooldownFromDurationObject) == "function" then DUI.SafeCall(b.cd.SetCooldownFromDurationObject, b.cd, d, true) end
end

function Spells.PaintCell(b, cell)
    b.cell = cell
    b.icon:SetTexture(cell.icon)
    -- Inset by the border on every fill, since the UI scale may have changed.
    local t = DUI.Pixel.Px(b.well, Spells.BORDER)
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOPLEFT", b.well, "TOPLEFT", t, -t)
    b.icon:SetPoint("BOTTOMRIGHT", b.well, "BOTTOMRIGHT", -t, t)
    local off = cell.future or cell.offSpec or DUI.IS_RETAIL and ns.RetailSpells.Locked(cell)
    b.icon:SetDesaturated(off and true or false)
    b.icon:SetAlpha(1)
    b.name:SetText(cell.name)
    color(b.name, off and Spells.QUIET or Spells.NAME)
    b.said = Spells.SubLine(cell)
    b.rank:SetText(b.said)
    color(b.rank, off and Spells.QUIET or Spells.SOFT)
    -- In click-cast mode the rank line shows the bound clicks instead, and
    -- spells that can't be bound are dimmed.
    if Spells.binding then
        local entry = DUI.ClickBind.Entry(cell)
        local clicks = entry and DUI.ClickBind.Clicks(entry.spell) or {}
        if #clicks > 0 then
            b.rank:SetText(table.concat(clicks, ", "))
            b.rank:SetTextColor(Style.Accent())
        end
        if not entry then color(b.name, Spells.QUIET) end
    end
    b.hover:SetVertexColor(unpack(DUI.Win.Parts.HI))   -- shared list row hover color
    Spells.PaintNew(b)
    Spells.PaintCooldown(b)
    Spells.PaintAutocast(b)
    Spells.PaintBars(b)
    if DUI.IS_RETAIL then ns.RetailSpells.Paint(b) end
end

-- A spell not yet hovered glows in the accent.
function Spells.PaintNew(b)
    b.new = b.cell ~= nil and Spells.IsNew(b.cell) or nil
    if b.new then
        local r, g, bl = Style.Accent()
        b.glow:SetVertexColor(r, g, bl, 0.14)
    end
    b.glow:SetShown(b.new and true or false)
end

-- On: the light runs round the icon in the accent. Could be on: dim corners.
function Spells.PaintAutocast(b)
    local cell = b.cell
    local on = cell ~= nil and cell.pet and cell.autoOn == true
    local can = cell ~= nil and cell.pet and cell.autocast and not on
    b.run.Set(on, on and { Style.Accent() } or nil)
    local c = Style.INK.OFF
    for _, t in ipairs(b.corners) do
        DUI.Palette.Paint(t, "SetVertexColor", c, 0.9)
        t:SetShown(can and true or false)
    end
end

-- Whether a row's spell is one that belongs on a bar and is on none.
function Spells.Missing(cell)
    if cell.pet or cell.future or cell.passive or cell.offSpec then return false end
    if DUI.IS_RETAIL then return ns.RetailSpells.OffBars(cell) end
    if cell.flyout then return false end   -- the book's flyouts: their spells live on the flyout
    return Spells.OffBars(cell.spellID)
end

-- Whether this row's spell is on no bar, for the sheen (Spells.Sheen).
function Spells.PaintBars(b)
    local cell = b.cell
    b.offBars = cell ~= nil and Spells.Missing(cell) or nil
    if not b.offBars then b.sheen:Hide() end
end

-- One sweep across every shown spell that's on no bar, all together, then a
-- rest, then again: only while the page can be seen, never with motion off.
function Spells.Sheen()
    local page = Spells.page
    if Spells.sheening or not (page and page:IsVisible()) or not DUI.Motion.On() then return end
    local any = false
    local w = Style.INK.VALUE   -- a white sheen, as the picked mock-up
    for _, row in ipairs(page.stack.used) do
        for _, c in ipairs(row.cells or {}) do
            if c:IsShown() and c.offBars then
                any = true
                DUI.Motion.Sweep(c.sheen, c.well, { width = Spells.SHEEN_W, dur = DUI.Motion.SLOW * 2,
                    alpha = Spells.SHEEN_ALPHA, inset = Spells.SHEEN_W / 2, color = w })
            end
        end
    end
    if not any then return end
    Spells.sheening = true
    C_Timer.After(DUI.Motion.SLOW * 2 + Spells.SHEEN_EVERY, function()
        Spells.sheening = nil
        Spells.Sheen()
    end)
end

-- A slot changed: which spells are on no bar may have too. Read once the next
-- frame (paging changes many slots at once); only marks change, no row moves.
function Spells.BarsSoon()
    local page = Spells.page
    if Spells.barsPending or not (page and page:IsVisible()) then return end
    Spells.barsPending = true
    C_Timer.After(0, function()
        Spells.barsPending = nil
        for _, row in ipairs(page.stack.used) do
            for _, c in ipairs(row.cells or {}) do if c:IsShown() and c.cell then Spells.PaintBars(c) end end
        end
        if DUI.IS_RETAIL then ns.RetailSpells.PaintAllAssist() end
        Spells.Sheen()
    end)
end

-- The line under a spell's name, as the game's book writes it: the rank, or
-- "Passive" for a passive with none; an unlearned spell says when it comes
-- (SpellBookItemMixin:UpdateVisuals).
function Spells.SubLine(cell)
    if cell.future or cell.offSpec then
        local level = cell.slot and type(C_SpellBook.GetSpellBookItemLevelLearned) == "function"
            and C_SpellBook.GetSpellBookItemLevelLearned(cell.slot, cell.bank)
        local mine = UnitLevel("player")
        local when
        if type(level) == "number" and type(mine) == "number" and level > mine then
            when = string.format(SPELLBOOK_AVAILABLE_AT or L["Available at level %d"], level)
        elseif cell.offSpec then
            return cell.rank or cell.groupName or cell.passive and (SPELL_PASSIVE or L["Passive"]) or ""
        elseif DUI.IS_RETAIL and type(IsCharacterNewlyBoosted) == "function" and IsCharacterNewlyBoosted() then
            when = BOOSTED_CHAR_SPELL_TEMPLOCK or ""
        else
            when = SPELLBOOK_TRAINABLE or L["Trainable"]
        end
        return cell.rank and (cell.rank .. "  " .. when) or when
    end
    if cell.rank then return cell.rank end
    if cell.passive then return SPELL_PASSIVE or L["Passive"] end
    return cell.groupName or ""
end

-- True when the spell sits on no action bar, so the tooltip can say so as the
-- game's book and talents do. The game's own check walks its own bar buttons,
-- which Daylight UI's bars stand in for, so this reads the action slots (the
-- controller's own with its UI on) and the stance bar, which holds no slots.
function Spells.OffBars(spellID)
    if type(spellID) ~= "number" or DUI.IsSecret(spellID) or type(C_ActionBar) ~= "table"
        or type(C_ActionBar.FindSpellActionButtons) ~= "function" then return false end
    if C_Spell.IsSpellPassive and C_Spell.IsSpellPassive(spellID) then return false end
    if C_Spell.IsAutoAttackSpell and C_Spell.IsAutoAttackSpell(spellID) then return false end
    if C_Spell.IsRangedAutoAttackSpell and C_Spell.IsRangedAutoAttackSpell(spellID) then return false end
    local sets = Enum and Enum.ActionBarSet
    local set = sets and ((DUI.Pad and DUI.Pad.On() and sets.Gamepad) or sets.Mkb) or nil
    local slots = C_ActionBar.FindSpellActionButtons(spellID, set)
    if type(slots) == "table" and #slots > 0 then return false end
    if type(GetNumShapeshiftForms) == "function" and type(GetShapeshiftFormInfo) == "function" then
        for i = 1, GetNumShapeshiftForms() or 0 do
            if select(4, GetShapeshiftFormInfo(i)) == spellID then return false end
        end
    end
    return true
end

-- The tooltip line for a spell that's on no bar, in the accent like any hint.
function Spells.BarLine(Tips, spellID)
    if not Spells.OffBars(spellID) then return false end
    return Spells.OffLine(Tips)
end

function Spells.OffLine(Tips)
    Tips.Text(TALENT_BUTTON_TOOLTIP_NOT_ON_ACTION_BAR or L["This ability is not on your action bars."], { Style.Accent() })
    return true
end

-- ---------------------------------------------------------------------
-- Hover, drag, clicks
-- ---------------------------------------------------------------------

function Spells.Enter(b)
    local cell = b.cell
    if not cell then return end
    DUI.Win.Parts.Light(b.hover, true)
    if b.new and not cell.members then
        b.new = nil
        b.glow:Hide()
        Spells.MarkSeen(cell)
        local group = b.inTray and ns.Groups.row
        if group then Spells.PaintNew(group) end
    end
    Spells.hovered = b
    Spells.Tip(b)
    local lit = not (cell.pet or cell.future or cell.passive or cell.offSpec or cell.assist)
    Spells.Mark(lit and (cell.baseID or cell.spellID) or nil, lit and (cell.flyout or cell.inFlyout) or nil)
    if DUI.IS_RETAIL then ns.RetailSpells.Hover(cell) end
end

-- Tells the action bars which spell to light on them while it's hovered here
-- (the game's book marks its own bars: UpdateOnBarHighlightMarksBySpell); nil
-- takes the light off. Only colors change on the bars. Sent a frame later:
-- the cast button laid over a row makes the row leave and enter again at once.
-- `group` is a retail group that pops out: its button lights too.
function Spells.Mark(spellID, group)
    Spells.wantMark, Spells.wantGroup = spellID, group
    if Spells.markPending then return end
    Spells.markPending = true
    C_Timer.After(0, function()
        Spells.markPending = nil
        local want, inside = Spells.wantMark, Spells.wantGroup
        if Spells.marked == want and Spells.markedGroup == inside then return end
        Spells.marked, Spells.markedGroup = want, inside
        DUI.Fire("BookSpellHover", want, inside)
    end)
end

-- The hovered spell's tooltip: the game's own lines, then whether it's on a bar
-- and what a fight allows. Drawn again when cooldowns change (Spells.Cooldowns).
function Spells.Tip(b)
    local cell = b.cell
    local tip = GameTooltip
    if not (cell and tip) then return end
    if Spells.binding then return Spells.BindTip(b) end
    tip:SetOwner(b, "ANCHOR_RIGHT")
    if cell.assist then
        -- Its own text goes in below: the game has no spell tooltip for it.
    elseif cell.slot and type(tip.SetSpellBookItem) == "function" then
        tip:SetSpellBookItem(cell.slot, cell.bank)
    elseif cell.spellID and type(tip.SetSpellByID) == "function" then
        tip:SetSpellByID(cell.spellID)
    end
    local Tips = DUI.Tips   -- appended under the spell's own lines
    Tips.Clear()
    if cell.assist then ns.RetailSpells.AssistTip(Tips, cell) end
    local any = Spells.Missing(cell) and Spells.OffLine(Tips) or cell.assist
    local uses = DUI.IS_RETAIL and ns.RetailSpells.AssistLine(cell)
    if uses then Tips.Text(uses, { Style.Accent() }); any = true end
    if cell.flyout and not DUI.IS_RETAIL then
        -- The spells it pops out, all alike under the flyout's name: plain white,
        -- as the game lists them (a tinted first line reads as a heading on the
        -- rich tooltip, Rich/Foreign.lua's Foreign.Heading). Should the game
        -- write nothing for the book slot, the flyout's name is the title.
        local blank = (tonumber(tip:NumLines()) or 0) == 0
        if blank then Tips.Title(cell.name) end
        for _, inside in ipairs(cell.members or {}) do
            Tips.Text(inside.name, Style.INK.VALUE)
            any = true
        end
        any = any or blank
    end
    if InCombatLockdown() and not cell.passive then
        -- When frozen, Fight.lua's buttons still cast; only dragging is blocked.
        Tips.Text((Spells.frozen or apart(cell)) and L["Dragging spells to your bars works out of combat."]
            or L["Clicking and dragging work out of combat."], Tips.WARN)
        any = true
    end
    if any then Tips.Flush(tip) end
    tip:Show()
end

function Spells.Leave(b)
    if Spells.hovered == b then Spells.hovered = nil end
    Spells.Mark(nil)
    if DUI.IS_RETAIL then ns.RetailSpells.Hover(nil) end
    DUI.Win.Parts.Light(b.hover, false)
    if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end
end

-- The game blocks addon code from picking up spells in combat.
function Spells.Pickup(cell)
    if not cell or InCombatLockdown() or cell.future then return end
    if cell.slot then
        C_SpellBook.PickupSpellBookItem(cell.slot, cell.bank)
    elseif cell.spellID and C_Spell and type(C_Spell.PickupSpell) == "function" then
        C_Spell.PickupSpell(cell.spellID)
    end
end

function Spells.Drag(b) Spells.Pickup(b.cell) end

-- Shift-click links the spell in chat, or inserts its name into the macro
-- being edited, like SpellBookItemMixin:OnModifiedIconClick; the pick-up click
-- (PICKUPACTION, when the player gave it keys of its own) picks it up.
function Spells.Modified(b, button)
    local cell = b.cell
    if not cell or button ~= "LeftButton" or type(IsModifiedClick) ~= "function" then return end
    if not IsModifiedClick("CHATLINK") then
        if IsModifiedClick("PICKUPACTION") then Spells.Pickup(cell)
        elseif b.inTray and not cell.offSpec and not Spells.frozen then ns.Groups.Close() end   -- it was cast
        return
    end
    local insert = DUI.InsertLink
    local macro = _G.MacroFrameText
    if type(macro) == "table" and macro.HasFocus and macro:HasFocus() then
        if cell.passive then return end
        insert(cell.rank and (cell.name .. "(" .. cell.rank .. ")") or cell.name)
        return
    end
    local link
    if cell.slot then
        link = C_SpellBook.GetSpellBookItemTradeSkillLink and C_SpellBook.GetSpellBookItemTradeSkillLink(cell.slot, cell.bank)
        link = link or (C_SpellBook.GetSpellBookItemLink and C_SpellBook.GetSpellBookItemLink(cell.slot, cell.bank))
    elseif cell.spellID and C_Spell and C_Spell.GetSpellLink then
        link = C_Spell.GetSpellLink(cell.spellID)
    end
    if link then insert(link) end
end

-- ---------------------------------------------------------------------
-- Click-cast mode, using the unit frames' binder (DUI.ClickBind). While on,
-- clicking a spell binds that click and modifiers on unit frames, and the
-- same click again removes it. Spells don't cast or drag in this mode.
-- ---------------------------------------------------------------------

local function bindUsable() return DUI.ClickBind ~= nil and DUI.ClickBind.Usable() end

-- Called on ClickCastChanged with the binder's current state.
function Spells.BindMode(on)
    on = on and bindUsable() or false
    Spells.binding = on or nil
    local page = Spells.page
    if not page then return end
    if page.bind then page.bind.SetActive(on) end
    if on and ns.Cast then ns.Cast.Hide() end
    if page:IsVisible() and Spells.data then Spells.Render(page) end
end

function Spells.BindTip(b)
    local entry = b.cell and DUI.ClickBind.Entry(b.cell)
    local Tips = DUI.Tips
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    Tips.Clear()
    Tips.Title(b.cell.rank and (b.cell.name .. " (" .. b.cell.rank .. ")") or b.cell.name)
    if not entry then
        Tips.Text(L["Only spells you cast can be bound."], Tips.WARN)
    else
        Tips.Text(L["Click with the mouse button you want, holding Shift, Ctrl or Alt if you like: "
            .. "that click on a unit frame then casts it on that unit."])
        local clicks = DUI.ClickBind.Clicks(entry.spell)
        if #clicks > 0 then
            Tips.Gap()
            for _, text in ipairs(clicks) do Tips.Sub(text) end
            Tips.Hint(L["The same click again removes it."])
        end
        if InCombatLockdown() then Tips.Text(L["Takes effect once this fight is over."], Tips.WARN) end
    end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

function Spells.BindClick(b, button)
    local entry = b.cell and DUI.ClickBind.Entry(b.cell)
    if not entry then
        if DUI.Sound then DUI.Sound.Play("nope") end
        return
    end
    DUI.ClickBind.Click(entry, button)
    if DUI.Motion and DUI.Motion.Bump then DUI.Motion.Bump(b.icon) end
    Spells.PaintCell(b, b.cell)
    if b:IsMouseOver() then Spells.BindTip(b) end
end

local function makeBind(page)
    local W = DUI.Widgets
    local t = W.Button(page, L["Click-cast"], 22)
    t.FitWidth(84)
    t:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -Spells.EDGE - 4, 10)
    t:SetScript("OnClick", function() DUI.ClickBind.Set(not DUI.ClickBind.On()) end)
    t:HookScript("OnEnter", function(self)
        W.Tooltip(self, L["Click-cast"], L["Switch on, then click a spell with the mouse button you want "
            .. "(hold Shift, Ctrl or Alt for more): that click on a unit frame casts it. "
            .. "/dui › Unit frames › Click-casting lists them."])
    end)
    t:HookScript("OnLeave", W.HideTooltip)
    return t
end

-- Clique puts its own tab on the game's spellbook, which this window covers,
-- so the page carries a link to Clique's bindings window instead. Both the
-- original addon and its Forever port name their addon table after the folder.
Spells.CLIQUE = { "Clique", "CliqueForever" }

function Spells.Clique()
    local A = C_AddOns
    if not (A and type(A.IsAddOnLoaded) == "function") then return nil end
    for _, name in ipairs(Spells.CLIQUE) do
        local addon = _G[name]
        if A.IsAddOnLoaded(name) == true and type(addon) == "table"
            and type(addon.ShowBindingConfig) == "function" then
            return addon
        end
    end
    return nil
end

-- Clique's window takes the book's place, as its own spellbook tab does.
-- In a fight Clique refuses with a message of its own, and the book stays.
function Spells.OpenClique()
    local addon = Spells.Clique()
    if not addon then return end
    local ok = pcall(addon.ShowBindingConfig, addon)
    if ok and not InCombatLockdown() and ns.Window then ns.Window.Close() end
end

local function makeClique(page)
    local link = DUI.Widgets.Link(page)
    link.SetLabel(L["Open Clique"])
    link:SetScript("OnClick", function() Spells.OpenClique() end)
    link:Hide()
    return link
end

-- Where the Click-cast button would be, or just left of it when both show.
local function placeClique(page)
    local link = page.clique
    link:ClearAllPoints()
    if page.bind:IsShown() then
        link:SetPoint("RIGHT", page.bind, "LEFT", -12, 0)
    else
        link:SetPoint("RIGHT", page, "BOTTOMRIGHT", -Spells.EDGE - 4, 21)
    end
end

-- ---------------------------------------------------------------------
-- Page
-- ---------------------------------------------------------------------

-- Retail's class and spec sections have a color of their own.
local function sectionInk(section) return DUI.IS_RETAIL and ns.RetailSpells.Ink(section) or nil end

-- Section chip; clicking jumps to that section.
local function makeChip(parent)
    local b = DUI.Widgets.Chip(parent)
    b:SetScript("OnClick", function(self)
        -- In a fight the secure button over the chip has already scrolled the list.
        if Spells.frozen then Spells.jumped = self.section; return end
        Spells.Jump(self.section)
    end)
    return b
end

-- "Hide lower ranks" switch. Clicking the label toggles it too.
-- The game's book menu has both: Show all spell ranks and Hide passives.
-- `key` is the setting; hideLowRanks is on unless set false, hidePassives off unless true.
local function isOn(key)
    if key == "hideLowRanks" then return ns.Setting(key) ~= false end
    return ns.Setting(key) == true
end

local function makeSwitch(page, key, label)
    local b = CreateFrame("Button", nil, page)
    b:SetSize(Spells.SWITCH_W, 22)
    b.key = key
    b.sw = DUI.Widgets.Switch(b)
    b.sw:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.text = Style.Text(b, Style.SIZE.small, "LEFT")
    b.text:SetPoint("LEFT", b.sw, "RIGHT", 8, 0)
    b.text:SetText(label)
    color(b.text, Spells.SOFT)
    b.sw:SetScript("OnClick", function()
        DUI:Set("Book", key, not isOn(key))
        Spells.Fill(Spells.page, true, true)
    end)
    b:SetScript("OnClick", function() b.sw:Click() end)
    return b
end

local function paintSwitch(b)
    b.sw.SetOn(isOn(b.key))
end

-- Bottom left: the ranks switch, then the passives one beside it (or in its
-- place when there are no lower ranks).
local function placeSwitches(page)
    page.switch:ClearAllPoints()
    page.switch:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", Spells.EDGE + 4, 10)
    page.passives:ClearAllPoints()
    if page.switch:IsShown() then
        page.passives:SetPoint("LEFT", page.switch, "LEFT", Spells.SWITCH_W + Spells.SWITCH_GAP, 0)
    else
        page.passives:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", Spells.EDGE + 4, 10)
    end
end

local layoutChips

function Spells.Build(page)
    Spells.page = page
    if ns.Cast then ns.Cast.Init() end
    local box = DUI.Widgets.Input(page, { height = 24, search = true, hint = SEARCH or L["Search"],
        onChange = function(t) Spells.Search(t) end })
    box:SetWidth(150)
    box:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Spells.EDGE, -10)
    page.search = box
    page.chips = {}
    page.stack = Win.Parts.Stack(page, { top = Spells.TOP, bottom = Spells.FOOT })
    page.stack.scroll:HookScript("OnVerticalScroll", function()
        if not Spells.filling then ns.Groups.Scrolled() end
    end)
    page.switch = makeSwitch(page, "hideLowRanks", L["Hide lower ranks"])
    page.passives = makeSwitch(page, "hidePassives", L["Hide passives"])
    page.bind = makeBind(page)
    page.clique = makeClique(page)
    DUI.On("ClickCastChanged", function() Spells.BindMode(DUI.ClickBind and DUI.ClickBind.On()) end)
    page.note = Style.Text(page, Style.SIZE.body, "CENTER")
    page.note:SetPoint("CENTER", page, "CENTER", 0, 0)
    color(page.note, Style.INK.LABEL)   -- empty-list text
    page.note:Hide()
    page:HookScript("OnHide", function()
        if ns.Cast then ns.Cast.Hide() end
        Spells.Mark(nil)
        -- Closing the window ends click-cast mode; switching tabs doesn't.
        local f = ns.Window and ns.Window.frame
        if Spells.binding and not (f and Win.IsOpen(f)) then DUI.ClickBind.Set(false) end
    end)
    for _, e in ipairs(Spells.EVENTS) do
        -- UNIT_PET fires for every group member's pet, a spec change for every member; only the player's changes the book.
        DUI.RegisterEvent(e, function(_, unit)
            if (e == "UNIT_PET" or e == "PLAYER_SPECIALIZATION_CHANGED") and unit ~= "player" then return end
            Spells.Soon()
        end)
    end
    DUI.RegisterEvent("SPELL_UPDATE_COOLDOWN", function() Spells.CooldownsSoon() end)
    DUI.RegisterEvent("ACTIONBAR_SLOT_CHANGED", function() Spells.BarsSoon() end)
    -- The search box follows the page's edge while the window is resized, so
    -- the chips are fitted again then, not only once the drag ends.
    page:HookScript("OnSizeChanged", function() if Spells.data then layoutChips(page) end end)
end

-- Spell events arrive in bursts, so refill once on the next frame, and only
-- while visible.
function Spells.Soon()
    local page = Spells.page
    if not page then return end
    -- Hidden or frozen for combat: refill when next needed. Shut out of a
    -- fight, the combat cast buttons are laid out again shortly.
    if Spells.frozen or not page:IsVisible() then
        Spells.dirty = Spells.dirty or "news"   -- maybe nothing changed (Spells.Prepare)
        if not Spells.frozen and ns.Fight then ns.Fight.PrelaySoon() end
        return
    end
    if Spells.pending then return end
    Spells.pending = true
    C_Timer.After(0, function()
        Spells.pending = nil
        if page:IsVisible() then Spells.Fill(page, true) end
    end)
end

-- One cast fires several cooldown events in a frame: the first paints at once,
-- the rest together on the next frame.
function Spells.CooldownsSoon()
    local page = Spells.page
    if not (page and page:IsVisible()) then return end
    if Spells.cooling then Spells.coolAgain = true; return end
    Spells.cooling = true
    C_Timer.After(0, function()
        Spells.cooling = nil
        if Spells.coolAgain then
            Spells.coolAgain = nil
            Spells.CooldownsSoon()
        end
    end)
    Spells.Cooldowns()
end

function Spells.Cooldowns()
    local page = Spells.page
    if not (page and page:IsVisible()) then return end
    for _, b in ipairs(page.stack.used) do
        if b.cells then for _, c in ipairs(b.cells) do if c:IsShown() and c.cell then Spells.PaintCooldown(c) end end end
    end
    for _, c in ipairs(ns.Groups.Tiles()) do Spells.PaintCooldown(c) end
    -- The hovered spell's tooltip shows its cooldown: draw it again, as the game's book does.
    local over = Spells.hovered
    if over and over.cell and GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(over) then Spells.Tip(over) end
end

-- ---------------------------------------------------------------------
-- Section folds, saved per character by skill line name (those don't change)
-- ---------------------------------------------------------------------

function Spells.Folds()
    local char = DUI.DB and DUI.DB.Character and DUI.DB.Character()
    if not char then return {} end
    if type(char.spellFolds) ~= "table" then char.spellFolds = {} end
    return char.spellFolds
end

function Spells.IsFolded(section) return Spells.Folds()[section.name] == true end

function Spells.Fold(section, folded)
    if Spells.frozen then return end
    Spells.Folds()[section.name] = folded or nil
    if DUI.Sound then DUI.Sound.Play("toggle") end
    if Spells.page then Spells.Fill(Spells.page, true, true) end
end

-- Section header styled like the window kit's. Click to fold; shows "+"
-- while folded, like the character window's stat groups.
local function makeHead(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    b.text = Style.Text(b, Win.Parts.HEAD, "LEFT")
    b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 4)
    b.state = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.state:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 3)
    b.line = Win.Parts.Rule(b)
    b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    b.isSection = true
    DUI.Widgets.PadSpot(b)
    b:SetScript("OnEnter", function(self) color(self.text, self.ink or Spells.SOFT); color(self.state, Spells.SOFT) end)
    b:SetScript("OnLeave", function(self) color(self.text, self.ink or Spells.QUIET); color(self.state, Spells.QUIET) end)
    b:SetScript("OnClick", function(self)
        if self.section and not Spells.filter then Spells.Fold(self.section, not Spells.IsFolded(self.section)) end
    end)
    return b
end

local function head(s, section, folded)
    local b = s:Piece("head", makeHead, 22, 12, "head:" .. tostring(section.name))
    b.section = section
    b.text:SetText(DUI.Style.Upper(section.name or ""))
    b.state:SetText(folded and "+" or "")
    b.ink = sectionInk(section)
    color(b.text, b.ink or Spells.QUIET)
    color(b.state, Spells.QUIET)
    return b
end

-- A spell's description, lowered for search and kept per spell (the game's book
-- searches descriptions too). Emptied when the book refills.
Spells.descs = {}
local function description(cell)
    local id = cell.spellID
    if type(id) ~= "number" or type(C_Spell.GetSpellDescription) ~= "function" then return nil end
    local d = Spells.descs[id]
    if d == nil then
        d = C_Spell.GetSpellDescription(id)
        d = (type(d) == "string" and not DUI.IsSecret(d)) and string.lower(d) or false
        Spells.descs[id] = d
    end
    return d or nil
end

local function matches(cell, want)
    if not want then return true end
    if string.find(string.lower(cell.name), want, 1, true) then return true end
    if cell.rank ~= nil and string.find(string.lower(cell.rank), want, 1, true) then return true end
    local d = description(cell)
    return d ~= nil and string.find(d, want, 1, true) ~= nil
end

-- A spell's key across refills: its book slot (the cell tables are new each read).
local function spellKey(cell)
    return tostring(cell.bank) .. ":" .. tostring(cell.slot or cell.spellID or cell.name)
end

-- Where every shown spell sits now (mid-glide too), x from the left and y from
-- the list's top, so Spells.Glide can ease each from there after a refill.
function Spells.Spots(page)
    local out = {}
    for _, p in ipairs(page.stack.used) do
        if p.cells and type(p.stackY) == "number" then
            for k = 1, p.n or 2 do
                local b = p.cells[k]
                if b and b:IsShown() and b.cell then
                    out[spellKey(b.cell)] = { x = b.spotX or (k - 1) * (p.cw + Spells.COL_GAP), y = b.spotY or p.stackY }
                end
            end
        end
    end
    return out
end

-- After a refill the shown spells glide from their old spots to the new ones and
-- spells coming back fade in, so a switch or a fold never jumps the list.
-- Without `before` every spell goes straight to its spot (a search, an event refill).
function Spells.Glide(page, before)
    local M = DUI.Motion
    local on = before ~= nil and M.On()
    for _, p in ipairs(page.stack.used) do
        if p.cells and type(p.stackY) == "number" then
            for k = 1, p.n or 2 do
                local b = p.cells[k]
                if b and b:IsShown() and b.cell then
                    local x, y = (k - 1) * (p.cw + Spells.COL_GAP), p.stackY
                    local was = on and before[spellKey(b.cell)]
                    local fx, fy = x, y
                    if was then fx, fy = was.x, was.y end
                    -- v runs from 1 (the old spot) to 0 (the new one).
                    local function at(v)
                        local cx, cy = x + (fx - x) * v, y + (fy - y) * v
                        b.spotX, b.spotY = cx, cy
                        b:ClearAllPoints()
                        b:SetPoint("TOPLEFT", p, "TOPLEFT", cx, y - cy)
                    end
                    b.glideKey = b.glideKey or {}
                    if on and not was then
                        M.Tween(b.glideKey, 0, 0, 0, at)
                        M.Fade(b, 0, 1, M.NORMAL)
                    elseif on and (fx ~= x or fy ~= y) then
                        -- The cast button was laid where the row started: lay it again where it stops.
                        M.Tween(b.glideKey, 1, 0, M.NORMAL, at, function()
                            if b:IsMouseOver() and ns.Cast and not Spells.binding then ns.Cast.Over(b) end
                        end)
                    else
                        M.Tween(b.glideKey, 0, 0, 0, at)
                    end
                end
            end
        end
    end
end

-- Build the list from Spells.data and the current search. `ease` glides the
-- spells and headings from where they were (Spells.Glide).
function Spells.Render(page, ease)
    local before = ease and Spells.Spots(page) or nil
    local heads = ease and page.stack:Spots() or nil
    local data = Spells.data
    Spells.renders = (Spells.renders or 0) + 1   -- lets Fight.lua tell a list it already laid out
    local s = page.stack
    local want = Spells.filter
    s:Begin()
    Spells.sectionAt = {}
    local any = false
    -- Hide passives, as the game's book: never while searching (IsHidingPassives).
    local noPassives = not want and ns.Setting("hidePassives") == true
    for _, section in ipairs(data.sections) do
        local cells = {}
        for _, cell in ipairs(section.spells) do
            if not (noPassives and cell.passive) then
                local lows = {}
                for _, low in ipairs(cell.lows) do if matches(low, want) then lows[#lows + 1] = low end end
                if matches(cell, want) or #lows > 0 then cells[#cells + 1] = cell end
                for _, low in ipairs(lows) do cells[#cells + 1] = low end
                -- A search reaches into a group and lists what it finds there.
                for _, inside in ipairs(want and cell.members or {}) do
                    if matches(inside, want) then cells[#cells + 1] = inside end
                end
            end
        end
        if #cells > 0 then
            any = true
            Spells.sectionAt[section] = s.y
            -- Searching shows matches even in folded sections.
            local folded = not want and Spells.IsFolded(section)
            head(s, section, folded)
            if folded then cells = {} end
            local width = s:Width()
            Spells.renderW = width   -- lets Spells.Prepare skip a refill at the same width
            local n = Spells.Cols(width)
            for i = 1, #cells, n do
                local pair = s:Piece("pair", makePair, Spells.ROW, i == 1 and 8 or 2)
                for k = #pair.cells + 1, n do pair.cells[k] = makeCell(pair) end
                pair.n = n
                layPair(pair, width)
                for k = 1, #pair.cells do
                    local b, cell = pair.cells[k], k <= n and cells[i + k - 1] or nil
                    if cell then Spells.PaintCell(b, cell); b:Show() else b.cell = nil; b:Hide() end
                end
            end
        end
    end
    page.pieces = s:End()
    s:Ease(heads)
    Spells.Glide(page, before)
    page.note:SetShown(not any)
    page.note:SetText(want and L["No spells match."] or L["No spells yet."])
    Spells.seeding = nil
    -- A frame later: the page fills before the window opening it shows.
    C_Timer.After(0, Spells.Sheen)
end

function Spells.Jump(section)
    if Spells.frozen then return end
    if Spells.IsFolded(section) then
        Spells.Fold(section, false)
        -- Unfolding reads the book again into new tables: go on with this section's new one.
        for _, s in ipairs(Spells.data.sections) do
            if s.name == section.name then section = s; break end
        end
    end
    Spells.jumped = section
    local y = Spells.sectionAt and Spells.sectionAt[section]
    if y and Spells.page then Spells.page.stack:ScrollTo(y) end
end

-- Jump to the pet spells (the game's pet book key, Book.FollowCategory): now if
-- they're listed, else once the page next fills.
function Spells.JumpPet()
    Spells.wantPet = true
    Spells.TryJumpPet()
end

function Spells.TryJumpPet()
    local page = Spells.page
    -- IsShown, not IsVisible: the page fills before the window opening it shows.
    if not (Spells.wantPet and page and page:IsShown()) or Spells.frozen then return end
    for _, section in ipairs(Spells.data and Spells.data.sections or {}) do
        if section.pet and Spells.sectionAt and Spells.sectionAt[section] then
            Spells.wantPet = nil
            return Spells.Jump(section)
        end
    end
end

-- Sections whose chips didn't fit go into the More menu, so a long language or a
-- narrow window never leaves a section out of reach.
function Spells.MoreMenu(owner)
    local keys, values, inks = {}, {}, {}
    for i, section in ipairs(Spells.folded or {}) do
        keys[i] = i
        values[i] = section.name
        inks[i] = sectionInk(section)
    end
    local current
    for i, section in ipairs(Spells.folded or {}) do if section == Spells.jumped then current = i end end
    DUI.Widgets.OpenMenu(owner, keys, values, current, function(i)
        local section = Spells.folded and Spells.folded[i]
        if section then Spells.Jump(section) end
    end, nil, { inks = inks })
end

local function makeMore(page)
    local b = DUI.Widgets.MenuButton(page, L["More"], DUI.Widgets.CHIP_HEIGHT)
    b:SetScript("OnClick", function(self) Spells.MoreMenu(self) end)
    b:Hide()
    return b
end

-- `w` is the page's width, for laying out ahead of a resize; its own by default.
function layoutChips(page, w)
    w = w or page:GetWidth()
    if type(w) ~= "number" or w <= 0 then w = ns.Window.SIZE.spells[1] end
    local room = w - 2 * Spells.EDGE - 160
    local gap = DUI.Widgets.CHIP_GAP
    local sections = Spells.data.sections
    for i, section in ipairs(sections) do
        local c = page.chips[i]
        if not c then c = makeChip(page); page.chips[i] = c end
        c.section = section
        c.text:SetText(section.name)
        c.ink = sectionInk(section)
        c.Paint()
        c.FitWidth()
    end
    for i = #sections + 1, #page.chips do page.chips[i]:Hide() end
    -- Do they all fit? Otherwise keep room at the end for More.
    local total = 0
    for i = 1, #sections do total = total + page.chips[i]:GetWidth() + (i > 1 and gap or 0) end
    page.more = page.more or makeMore(page)
    local more = page.more
    local spare = room
    if total > room then
        more.SetLabel(L["More"], 0)
        spare = room - more:GetWidth() - gap
    end
    local M = DUI.Motion
    local lit = Spells.frozen and Spells.REST or 1   -- a fight keeps More dimmed
    local x, folded = Spells.EDGE, {}
    for i, section in ipairs(sections) do
        local c = page.chips[i]
        local cw = c:GetWidth()
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", page, "TOPLEFT", x, -Spells.CHIP_Y)
        c.spotX = x   -- for the secure button over it (Fight.lua)
        local fits = #folded == 0 and x + cw - Spells.EDGE <= spare
        -- A chip coming back out of More eases in.
        if fits and not c:IsShown() then c:Show(); M.Fade(c, 0, 1, M.FAST) end
        if not fits then c:Hide() end
        if fits then x = x + cw + gap else folded[#folded + 1] = section end
    end
    Spells.folded = folded
    -- More glides from where it is now to its new spot, or eases in there.
    local function place(v)
        more:ClearAllPoints()
        more:SetPoint("TOPLEFT", page, "TOPLEFT", v, -Spells.CHIP_Y)
    end
    more.glide = more.glide or {}   -- its own tween key; the button's hover uses the button
    if #folded == 0 then
        M.Tween(more.glide, x, x, 0, place)   -- stops a glide still running
        more:Hide()
    elseif not more:IsShown() then
        M.Tween(more.glide, x, x, 0, place)
        more:Show()
        M.Fade(more, 0, lit, M.FAST)
    else
        M.Tween(more.glide, select(4, more:GetPoint(1)) or x, x, M.NORMAL, place)
    end
end
Spells.FitChips = layoutChips

local function readBook() return ns.SpellData.Read(ns.Setting("hideLowRanks") == false, { flyouts = true }) end

-- keep preserves the scroll position (spell events, the ranks switch).
-- `keep` holds the scroll spot; `ease` glides the list into its new shape;
-- `data` is the book when it was only just read.
function Spells.Fill(page, keep, ease, data)
    page = page or Spells.page
    if not page then return end
    if Spells.frozen then Spells.dirty = true; return end   -- combat cast buttons sit on these rows
    Spells.dirty = nil
    local at = keep and page.stack:Scrolled() or 0
    Spells.descs = {}
    Spells.data = data or readBook()
    layoutChips(page)
    page.switch:SetShown(Spells.data.anyLow)
    paintSwitch(page.switch)
    page.passives:SetShown(Spells.data.anyPassive)
    paintSwitch(page.passives)
    placeSwitches(page)
    page.bind:SetShown(bindUsable())
    Spells.binding = (bindUsable() and DUI.ClickBind.On()) or nil
    page.bind.SetActive(Spells.binding and true or false)
    page.clique:SetShown(Spells.Clique() ~= nil)
    placeClique(page)
    Spells.filter = nil
    local t = page.search:GetText() or ""
    if t ~= "" then Spells.filter = string.lower(t) end
    -- The list goes to its top and back here: that isn't the player scrolling.
    Spells.filling = true
    Spells.Render(page, ease)
    Spells.renderUnit = DUI.Pixel.Px(page, 1)
    page.stack:ScrollTo(at)
    Spells.filling = nil
    ns.Groups.Refresh()
    Spells.TryJumpPet()
end

-- Opening the page. Reading the whole book and laying out every row took
-- 7 to 11 ms with a full book, so when nothing changed while it was shut (a
-- spell, a setting, the look, the width, the search, click-cast mode) only
-- what moves by itself is painted again: cooldowns, the new-spell glow and
-- which spells sit on no bar. It starts back at the top, as a full fill does.
-- In a fight the list itself holds still, so those are all that can be painted.
function Spells.Show(page)
    page = page or Spells.page
    if not page then return end
    local t = page.search:GetText() or ""
    local filter = t ~= "" and string.lower(t) or nil
    local same = Spells.data and not Spells.dirty and not Spells.frozen
        and Spells.renderW == page.stack:Width() and Spells.renderUnit == DUI.Pixel.Px(page, 1)
        and Spells.filter == filter
        and Spells.binding == ((bindUsable() and DUI.ClickBind.On()) or nil)
        and page.bind:IsShown() == bindUsable()
        and page.clique:IsShown() == (Spells.Clique() ~= nil)
    if not same then
        Spells.Fill(page)
        if not Spells.frozen then return end
    end
    for _, row in ipairs(page.stack.used) do
        for _, c in ipairs(row.cells or {}) do
            if c:IsShown() and c.cell then
                Spells.PaintNew(c)
                Spells.PaintCooldown(c)
                Spells.PaintBars(c)
            end
        end
    end
    if Spells.frozen then return end
    page.stack:ScrollTo(0)
    Spells.TryJumpPet()
    C_Timer.After(0, Spells.Sheen)
end

function Spells.Search(text)
    local page = Spells.page
    if not (page and Spells.data) then return end
    if Spells.frozen then Spells.dirty = true; return end
    ns.Groups.Close()
    Spells.filter = (type(text) == "string" and text ~= "") and string.lower(text) or nil
    Spells.Render(page)
end

-- ---------------------------------------------------------------------
-- Combat support for Fight.lua
-- ---------------------------------------------------------------------

local function alike(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not alike(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- Whether the rows laid out still show the book as `data` has it, down to when
-- an unlearned spell comes and a glyph or a lock on an icon.
local function stands(page, data)
    if Spells.binding or Spells.renderUnit ~= DUI.Pixel.Px(page, 1) or not alike(Spells.data, data) then return false end
    for _, row in ipairs(page.stack.used) do
        for _, b in ipairs(row.cells or {}) do
            if b:IsShown() and b.cell and (b.said ~= Spells.SubLine(b.cell)
                or DUI.IS_RETAIL and ns.RetailSpells.MarksMoved(b)) then return false end
        end
    end
    return true
end

-- Lay out the list at the spells page's size before combat. The window may
-- be closed or on another page, so f.goalW tells Stack:Width the target width.
function Spells.Prepare(f)
    local page = Spells.page
    if not page then return end
    local w = ns.Window.PageSize("spells")
    local onIt = Win.IsOpen(f) and f.current == "spells"
    -- Usually already laid out at the right width.
    local want = w - 2 * (page.stack.side or Win.Parts.EDGE)
    -- A form, a stance or the pet's bar says the spells changed while most often the
    -- book is the same: then the rows stay as they are. Never compared while the
    -- client may be hiding values.
    local data
    if Spells.dirty == "news" and Spells.data and not DUI.Restricted() then
        data = readBook()
        if stands(page, data) then
            data, Spells.dirty, Spells.descs = nil, nil, {}
            if DUI.IS_RETAIL then ns.RetailSpells.PaintAllAssist() end   -- which spells it uses was read again too
        end
    end
    if Spells.data and not Spells.dirty and (onIt or Spells.renderW == want) then return end
    local keep = f.goalW
    if not onIt then f.goalW = w end
    Spells.Fill(page, true, nil, data)
    f.goalW = keep
end

-- Every castable row with its box in list coordinates (x, y from the top, w, h)
-- and what it casts (attrs). A group casts nothing: it carries its cell (group) and
-- what its tray is placed by, and Fight.lua gives it a button that opens the tray.
-- `me` is the self-cast prefix as Cast.Attributes takes it.
function Spells.Rows(page, me)
    local out = {}
    local cast = ns.Cast
    if me == nil then me = cast and cast.SelfPrefix() or false end
    for _, p in ipairs(page.stack.used) do
        if p.cells and p.cw and type(p.stackY) == "number" then
            for k = 1, p.n or 2 do
                local b = p.cells[k]
                local attrs = b and b:IsShown() and b.cell and cast and cast.Attributes(b.cell, me)
                local group = b and b:IsShown() and b.cell and b.cell.members and #b.cell.members > 0 and b.cell or nil
                if attrs or group then
                    out[#out + 1] = { row = b, x = (k - 1) * (p.cw + Spells.COL_GAP), y = p.stackY, w = p.cw, h = Spells.ROW,
                        attrs = attrs or {}, group = group, cw = p.cw, k = k, n = p.n or 2 }
                end
            end
        end
    end
    return out
end

-- Dim and disable controls that would change the list while combat cast
-- buttons sit on it. Scrolling then only happens through the secure wheel and
-- the secure buttons over the chips, so the chips stay lit.
Spells.REST = 0.4
function Spells.Freeze(on)
    on = on and true or nil
    if Spells.frozen == on then return end
    Spells.frozen = on
    local page = Spells.page
    if not page then return end
    local M = DUI.Motion
    local parts = { page.search, page.switch, page.passives, page.bind, page.clique }
    if page.more then parts[#parts + 1] = page.more end
    for _, c in ipairs(parts) do
        local from, to = on and 1 or Spells.REST, on and Spells.REST or 1
        if M then M.Fade(c, from, to, M.FAST) else c:SetAlpha(to) end
        c:EnableMouse(not on)
    end
    ns.Groups.Close()   -- a tray belongs to the fight or to the time out of it
    if on and page.search.ClearFocus then page.search:ClearFocus() end
    page.stack.bar.Lock(on)
    if not on and Spells.dirty and page:IsVisible() then Spells.Fill(page, true) end
end

-- Follow the secure layer instantly so rows stay under their cast buttons.
function Spells.ScrollTo(at)
    local page = Spells.page
    if not page then return end
    local s = page.stack
    s.bar.Stop()
    s.scroll:SetVerticalScroll(at)
    s.at = at
    s.bar.Wake()
end

-- Pieces in the order they animate in when the page opens. While frozen the
-- dimmed controls are left out so they keep their dim.
function Spells.Pieces(page)
    local out = {}
    local rest = Spells.frozen
    for _, c in ipairs(page.chips) do if c:IsShown() then out[#out + 1] = c end end
    if not rest then
        if page.more and page.more:IsShown() then out[#out + 1] = page.more end
        out[#out + 1] = page.search
    end
    for i, p in ipairs(page.pieces or {}) do
        if i > 14 then break end
        out[#out + 1] = p
    end
    if not rest and page.switch:IsShown() then out[#out + 1] = page.switch end
    if not rest and page.passives:IsShown() then out[#out + 1] = page.passives end
    if not rest and page.bind:IsShown() then out[#out + 1] = page.bind end
    if not rest and page.clique:IsShown() then out[#out + 1] = page.clique end
    return out
end

-- ---------------------------------------------------------------------
-- A controller: the game's spellbook buttons (SetUpSpellBookGamepad in
-- Blizzard_PlayerSpellsFrame.lua). A casts, X puts the spell on a
-- controller bar, the right menu button flips the ranks switch, LB and RB
-- step through the schools (the left menu button searches, as on every window).
-- ---------------------------------------------------------------------

local function padCell(b)
    return type(b) == "table" and type(b.cell) == "table" and b.cell or nil
end

-- What A casts on this row, through the controller's secure key.
function Spells.PadCast(b)
    local cell = padCell(b)
    if not cell or Spells.binding or Spells.frozen or not ns.Cast then return nil end
    return ns.Cast.Attributes(cell)
end

function Spells.CanBind(b)
    local cell = padCell(b)
    return cell ~= nil and not Spells.binding and not cell.future and not cell.passive
end

function Spells.Bind(b)
    local cell = padCell(b)
    if not cell then return end
    DUI.Pad.BindAction({ icon = cell.icon, name = cell.rank and (cell.name .. " (" .. cell.rank .. ")") or cell.name,
        pickup = function() Spells.Pickup(cell) end })
end

-- The school chips LB and RB step through, and the one last jumped to.
function Spells.PadTabs()
    local out, at = {}, nil
    local page = Spells.page
    if not page then return out end
    for _, c in ipairs(page.chips) do
        if c:IsShown() and c.section then
            out[#out + 1] = c
            if c.section == Spells.jumped then at = #out end
        end
    end
    return out, at
end

function Spells.PadKeys(on)
    local page = function() return Spells.page end
    return {
        { key = "A", label = CONTEXT_ACTION_LABEL_CAST or L["Cast"], when = on, secure = Spells.PadCast },
        { key = "X", label = CONTEXT_ACTION_LABEL_BIND_TO_GAMEPAD_ACTION_BAR or L["Bind"],
          when = function(b) return on() and Spells.CanBind(b) end, run = Spells.Bind },
        -- In a group's tray B shuts the tray, back on its row, not the book.
        { key = "B", follow = true, label = CLOSE or L["Close"],
          when = function(b) return on() and type(b) == "table" and b.inTray == true and ns.Groups.cell ~= nil end,
          run = function() ns.Groups.Close() end },
        { key = "MENU_RIGHT", label = L["Hide lower ranks"],
          when = function() return on() and page().switch:IsShown() and not Spells.frozen end,
          run = function() page().switch.sw:Click() end },
    }
end
