-- Reads retail's spellbook for the spells page (SpellData.lua reads WoW:
-- Forever's) and holds what only retail's book has. The same plain tables come
-- out as on Forever, with more on a spell:
--   baseID    the spell the bars and casting know; spellID is what it is now
--   offSpec   belongs to a spec you aren't in
--   flyout    the id of a group that pops out (Hero's Path); one row
--   members   the group's spells, for its tray (Groups.lua)
--   inFlyout  the id of the group this spell is in, groupName its name
--   assist    the one-button assistant
--
-- Retail has no spell ranks, but two spells of one section can share a name, so
-- nothing is folded by name here.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local SD = ns.SpellData

local RS = {}
ns.RetailSpells = RS

RS.FIRST_SPEC = 3   -- lines 1 and 2 are General and the class (Enum.SpellBookSkillLineIndex)
RS.HIGHLIGHT_CVAR = "assistedCombatHighlight"

local function call(fn, ...)
    if type(fn) == "function" then return fn(...) end
end
local function api(space, name) local t = _G[space]; return type(t) == "table" and t[name] or nil end

-- ---------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------

-- Spells whose text the client hasn't loaded yet; SPELL_TEXT_UPDATE brings it.
RS.waiting = {}
local function wantText(id)
    if type(id) ~= "number" or RS.waiting[id] or call(C_Spell.IsSpellDataCached, id) ~= false then return end
    RS.waiting[id] = true
    call(C_Spell.RequestLoadSpellData, id)
end

function RS.TextLoaded(id)
    if type(id) ~= "number" or not RS.waiting[id] then return false end
    RS.waiting[id] = nil
    return true
end

-- The spells in a group: yours, or a spec's own for a group of another spec
-- (SpellFlyoutMixin:Toggle).
local function readGroup(group, specID)
    local spells = {}
    local _, _, count = call(GetFlyoutInfo, group.flyout)
    for i = 1, type(count) == "number" and count or 0 do
        local base, now, known, name, slotSpec = call(GetFlyoutSlotInfo, group.flyout, i)
        local show
        if group.offSpec then show = slotSpec == specID else show = known end
        if show and type(base) == "number" then
            now = type(now) == "number" and now or base
            local sub = call(C_Spell.GetSpellSubtext, now)
            if type(sub) ~= "string" or sub == "" then sub = nil; wantText(now) end
            spells[#spells + 1] = { bank = group.bank, spellID = now, baseID = base,
                name = call(C_Spell.GetSpellName, now) or name or "", rank = sub, icon = call(C_Spell.GetSpellTexture, now),
                passive = false, future = false, pet = false, lows = {}, offSpec = group.offSpec,
                inFlyout = group.flyout, groupName = group.name }
        end
    end
    return spells
end

local function readLine(section, bank, first, count, line, data)
    local B = C_SpellBook
    for slot = first, first + count - 1 do
        local info = B.GetSpellBookItemInfo(slot, bank)
        -- A group's spells can be listed on their own too; they come with the group.
        if type(info) == "table" and not call(B.IsSpellBookItemLooseFlyoutMember, slot, bank)
            and not call(B.IsSpellBookItemLowRank, slot, bank) then
            local e = SD.Entry(slot, bank, info)
            e.offSpec = info.isOffSpec == true or nil
            if info.itemType == SD.Type("Flyout", 4) then e.flyout = info.actionID
            elseif not e.pet then
                e.baseID = info.actionID
                if not e.rank then wantText(e.spellID) end
            end
            if e.passive then data.anyPassive = true end
            section.spells[#section.spells + 1] = e
            if e.flyout then e.members = readGroup(e, line and line.specID) end
        end
    end
end

-- The assistant's spell for this spec: the game's book keeps it above the list,
-- to be dragged to a bar.
local function assistant()
    local id = call(api("C_AssistedCombat", "GetActionSpell"))
    local info = type(id) == "number" and call(C_Spell.GetSpellInfo, id)
    if type(info) ~= "table" then return nil end
    return { bank = SD.PLAYER(), spellID = id, baseID = id, name = ASSISTED_COMBAT_ROTATION or info.name or "",
        icon = info.iconID, passive = false, future = false, pet = false, lows = {}, assist = true }
end

-- The color a section's name has: its spec's, or yours for the class one.
function RS.Ink(section)
    if not section.class then return DUI.Style.SpecColor(section.specID) end
    local _, token = UnitClass("player")
    return { DUI.Style.ClassTextColor(token) }
end

function RS.Read()
    local data = { sections = {}, anyLow = false, anyPassive = false }
    local B = C_SpellBook
    if type(B) ~= "table" or type(B.GetNumSpellBookSkillLines) ~= "function" then return data end
    local bank = SD.PLAYER()
    local last = RS.FIRST_SPEC + (call(GetNumSpecializations, false, false) or 4)
    local spec
    for i = 1, math.min(B.GetNumSpellBookSkillLines() or 0, last) do
        local line = B.GetSpellBookSkillLineInfo(i)
        if type(line) == "table" and not line.shouldHide then
            local section = { name = line.name or "", icon = line.iconID, specID = line.specID, spells = {} }
            if i == 1 then section.spells[1] = assistant() end
            section.class = i == RS.FIRST_SPEC - 1 or nil
            if line.specID and not line.offSpecID then spec = line.specID end
            readLine(section, bank, (line.itemIndexOffset or 0) + 1, line.numSpellBookItems or 0, line, data)
            if #section.spells > 0 then data.sections[#data.sections + 1] = section end
        end
    end
    local pets = call(B.HasPetSpells)
    if type(pets) == "number" and pets > 0 and call(PetHasSpellbook) then
        local section = { name = PET or DUI.L["Pet"], pet = true, spells = {} }
        readLine(section, SD.PET(), 1, pets, nil, data)
        if #section.spells > 0 then data.sections[#data.sections + 1] = section end
    end
    RS.Seed(data, spec)
    RS.ReadAssist()
    return data
end

-- A spec used for the first time hands over a whole line of spells at once.
-- None of them were learned just now, so none glow.
function RS.Seed(data, spec)
    local char = DUI.DB and DUI.DB.Character and DUI.DB.Character()
    if not char or not spec then return end
    if type(char.spellSpecsSeen) ~= "table" then char.spellSpecsSeen = {} end
    if char.spellSpecsSeen[spec] then return end
    char.spellSpecsSeen[spec] = true
    for _, section in ipairs(data.sections) do
        for _, cell in ipairs(section.spells) do
            if not cell.offSpec then
                ns.Spells.MarkSeen(cell)
                for _, inside in ipairs(cell.members or {}) do ns.Spells.MarkSeen(inside) end
            end
        end
    end
end

-- ---------------------------------------------------------------------
-- Bars
-- ---------------------------------------------------------------------

-- A group counts as one button, so only its own row can be missing from the bars.
function RS.OffBars(cell)
    if cell.assist then return call(api("C_ActionBar", "HasAssistedCombatActionButtons")) == false end
    if cell.inFlyout then return false end
    if cell.flyout then
        local sets = Enum and Enum.ActionBarSet
        local set = sets and ((DUI.Pad and DUI.Pad.On() and sets.Gamepad) or sets.Mkb) or nil
        local slots = call(api("C_ActionBar", "FindFlyoutActionButtons"), cell.flyout, set)
        return not (type(slots) == "table" and #slots > 0)
    end
    return ns.Spells.OffBars(cell.baseID or cell.spellID)
end

-- ---------------------------------------------------------------------
-- The one-button assistant: which spells it uses
-- ---------------------------------------------------------------------

RS.rotation = {}
function RS.ReadAssist()
    local list = call(api("C_AssistedCombat", "GetRotationSpells"))
    RS.rotation = {}
    RS.names = {}
    local had = {}
    for _, id in ipairs(type(list) == "table" and list or {}) do
        RS.rotation[id] = true
        local now = call(C_Spell.GetOverrideSpell, id) or id
        local name = call(C_SpellBook.IsSpellInSpellBook, now, SD.PLAYER(), true) and call(C_Spell.GetSpellName, now)
        if name and not had[name] then
            had[name] = true
            RS.names[#RS.names + 1] = name
        end
    end
    table.sort(RS.names)
end

local function highlightOn() return GetCVarBool ~= nil and GetCVarBool(RS.HIGHLIGHT_CVAR) == true end
local function buttonOn() return call(api("C_ActionBar", "HasAssistedCombatActionButtons")) == true end

function RS.InRotation(cell)
    return not cell.offSpec and not cell.assist
        and (RS.rotation[cell.spellID or 0] or RS.rotation[cell.baseID or 0]) == true
end

-- Marked while the game's assisted highlight is on, or while the assistant is on
-- a bar and hovered here (AssistedCombatManager:ShouldHighlightSpellbookSpell).
local function marked(cell)
    if not RS.InRotation(cell) then return false end
    return highlightOn() or (RS.hovered == true and buttonOn())
end

function RS.PaintAssist(b)
    local on = b.cell ~= nil and marked(b.cell)
    if b.assisted == (on or nil) and not on then return end
    b.assisted = on or nil
    DUI.Style.SetShellColors(b.shell, on and { DUI.Style.Accent() } or nil)
end

function RS.PaintAllAssist()
    local page = ns.Spells.page
    for _, row in ipairs(page and page.stack.used or {}) do
        for _, c in ipairs(row.cells or {}) do if c:IsShown() and c.cell then RS.PaintAssist(c) end end
    end
    for _, c in ipairs(ns.Groups.Tiles()) do RS.PaintAssist(c) end
end

function RS.Hover(cell)
    local on = cell ~= nil and cell.assist == true
    if RS.hovered == on then return end
    RS.hovered = on
    RS.PaintAllAssist()
end

-- The line under a spell the assistant uses, by which of the two is on.
function RS.AssistLine(cell)
    if not RS.InRotation(cell) then return nil end
    local button, glow = buttonOn(), highlightOn()
    if button and glow then return ASSISTED_COMBAT_SPELL_INCLUDED end
    if button then return ASSISTED_COMBAT_ROTATION_SPELL_INCLUDED end
    if glow then return ASSISTED_COMBAT_HIGHLIGHT_SPELL_INCLUDED end
    return nil
end

-- The assistant's own tooltip: what it does, then the spells it casts.
function RS.AssistTip(Tips, cell)
    Tips.Title(cell.name)
    local desc = call(C_Spell.GetSpellDescription, cell.spellID)
    if type(desc) == "string" and not DUI.IsSecret(desc) and desc ~= "" then Tips.Text(desc) end
    if #(RS.names or {}) > 0 then
        Tips.Gap()
        for _, name in ipairs(RS.names) do Tips.Sub(name) end
    end
end

-- ---------------------------------------------------------------------
-- Marks on the icon: a glyph on the spell, a spell party sync took away
-- ---------------------------------------------------------------------

local function mark(b, key, atlas, point, x, y)
    if not b[key] then
        local t = b.well:CreateTexture(nil, "OVERLAY", nil, 6)
        t:SetAtlas(atlas, true)
        t:SetPoint(point, b.well, point, x, y)
        b[key] = t
    end
    b[key]:Show()
end

function RS.Locked(cell)
    return type(cell.spellID) == "number" and call(api("C_LevelLink", "IsSpellLocked"), cell.spellID) == true
end

local function glyphed(cell)
    return cell.slot and cell.baseID and not cell.offSpec and not cell.future and call(HasAttachedGlyph, cell.baseID) and true or false
end

-- Whether the glyph or the lock a row shows is no longer what the game says.
function RS.MarksMoved(b)
    local glyph = b.glyph ~= nil and b.glyph:IsShown()
    local lock = b.lock ~= nil and b.lock:IsShown()
    return glyph ~= glyphed(b.cell) or lock ~= RS.Locked(b.cell)
end

function RS.Paint(b)
    local cell = b.cell
    if b.glyph then b.glyph:Hide() end
    if b.lock then b.lock:Hide() end
    if glyphed(cell) then mark(b, "glyph", "GlyphIcon-Spellbook", "TOPRIGHT", 5, 4) end
    if RS.Locked(cell) then mark(b, "lock", "QuestSharing-Padlock", "CENTER", 0, 0) end
    RS.PaintAssist(b)
    ns.Groups.PaintArrow(b)
end

-- A glyph goes on a spell, and the game's click casting window takes one, only
-- through a click in the game's own book.
function RS.NeedsGame()
    return call(HasPendingGlyphCast) == true or call(InClickBindingMode) == true
end

if DUI.IS_RETAIL then
    -- The highlight setting changes which spells are marked.
    DUI.RegisterEvent("CVAR_UPDATE", function(_, name)
        if name == RS.HIGHLIGHT_CVAR then RS.PaintAllAssist() end
    end)
    DUI.RegisterEvent("SPELL_TEXT_UPDATE", function(_, id)
        if RS.TextLoaded(id) then ns.Spells.Soon() end
    end)
end
