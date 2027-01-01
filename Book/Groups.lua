-- Spell groups: retail's (Hero's Path, portals, Call Pet, Skyriding) and Classic's
-- book flyouts (a paladin's Blessings and Auras, a warrior's stances). The game
-- keeps each as one entry that pops its spells out. Here a click on the group's
-- row (A with the controller) opens a tray of icons beside it.
--
-- The icons are ordinary spell cells without their text, so hovering, casting,
-- dragging, linking and click-casting work as they do in the list. The game's own
-- tray isn't used: opened from an addon's code it would refuse to cast.
--
-- In a fight Fight.lua opens a secure tray over the group's row, which places
-- itself by the same numbers as Groups.Spot and tells this one to follow.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book
local Style = DUI.Style
local Motion = DUI.Motion

local Groups = {}
ns.Groups = Groups

Groups.TILE = 38    -- one icon with its hover edge
Groups.GAP = 1
Groups.PAD = 3
Groups.FOOT = 4     -- kept free above the page's bottom edge
Groups.ARROW = 12

local tiles = {}

-- Where the tray goes, from the top left of the list's visible part. It takes the
-- column beside the row: the next one, or the one before when the row is in the
-- last. `row` is x, y (scroll taken off), cw, k (its column) and n (columns);
-- `limit` is how far down the tray may reach.
function Groups.Spot(row, count, limit)
    local step = Groups.TILE + Groups.GAP
    local fits = math.max(1, math.floor((row.cw - 2 * Groups.PAD + Groups.GAP) / step))
    local across = math.max(1, math.min(count, fits))
    local down = math.ceil(count / across)
    local w = across * step - Groups.GAP + 2 * Groups.PAD
    local h = down * step - Groups.GAP + 2 * Groups.PAD
    local gap = ns.Spells.COL_GAP
    local x = row.k < row.n and row.x + row.cw + gap or row.x - gap - w
    local top = row.y + (ns.Spells.ROW - Groups.TILE) / 2 - Groups.PAD
    return x, math.min(top, limit - h), w, h, across
end

-- Icon i's corner inside the tray.
function Groups.TileAt(i, across)
    local step = Groups.TILE + Groups.GAP
    return Groups.PAD + ((i - 1) % across) * step, Groups.PAD + math.floor((i - 1) / across) * step
end

-- How far down a tray may reach when `view` of the list shows: over the footer,
-- never past the page.
function Groups.Limit(view) return view + ns.Spells.FOOT - Groups.FOOT end

-- The icons showing now.
function Groups.Tiles()
    local out = {}
    if Groups.cell then
        for i = 1, #Groups.cell.members do out[i] = tiles[i] end
    end
    return out
end

function Groups.IsOpen(cell)
    local g = Groups.cell
    return g ~= nil and cell ~= nil and g.flyout == cell.flyout and g.slot == cell.slot
end

-- ---------------------------------------------------------------------
-- The arrow on a group's row
-- ---------------------------------------------------------------------

-- Points at where the tray opens, and back while it is open.
local function turn(b, v)
    b.arrowTurn = v
    b.arrow:SetRotation((b.arrowLeft and -math.pi / 2 or math.pi / 2) + math.pi * v)
end

function Groups.PaintArrow(b, ease)
    local group = b.cell ~= nil and b.cell.flyout ~= nil
    if not group and not b.arrow then return end
    if not b.arrow then
        b.arrow = DUI.Widgets.Icon(b, "ui-chevron.png", Groups.ARROW)
        b.arrow:SetPoint("RIGHT", b, "RIGHT", -8, 0)
        b.arrowKey = {}
    end
    b.arrow:SetShown(group)
    b.name:SetPoint("RIGHT", b, "RIGHT", group and -(Groups.ARROW + 14) or -4, 0)
    if not group then return end
    b.arrow:SetVertexColor(Style.Accent())
    b.arrowLeft = b.lastColumn
    local to = Groups.IsOpen(b.cell) and 1 or 0
    Motion.Tween(b.arrowKey, ease and b.arrowTurn or to, to, Motion.FAST, function(v) turn(b, v) end)
end

-- ---------------------------------------------------------------------
-- The tray
-- ---------------------------------------------------------------------

local function build(page)
    local t = CreateFrame("Frame", nil, page)
    t:SetFrameLevel(page:GetFrameLevel() + 60)   -- over every row and heading
    t:EnableMouse(true)   -- a click between two icons never reaches the row below
    Style.Shell(t, { borderPx = 1, noBevel = true, bgAlpha = 1 })
    t:Hide()
    DUI.Win.Keys(t, function(key)
        if key ~= "ESCAPE" then return false end
        Groups.Close()
        return true
    end)
    page:HookScript("OnHide", function() Groups.Close(true) end)
    Groups.tray = t
    return t
end

local function tile(i)
    local b = tiles[i]
    if b then return b end
    b = ns.Spells.MakeCell(Groups.tray)
    b:SetSize(Groups.TILE, Groups.TILE)
    b.well:ClearAllPoints()
    b.well:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.name:Hide()
    b.rank:Hide()
    b.inTray = true
    tiles[i] = b
    return b
end

-- Fills the tray for the group on `row` and puts it beside it.
local function lay(row, box)
    local t, S = Groups.tray, ns.Spells
    local scroll = S.page.stack.scroll
    local members = row.cell.members
    local x, y, w, h, across = Groups.Spot(box, #members, Groups.Limit(S.View()))
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", scroll, "TOPLEFT", x, -y)
    t:SetSize(w, h)
    Style.SetShellColors(Style.GetShell(t), { Style.Accent() })
    for i, cell in ipairs(members) do
        local b = tile(i)
        local tx, ty = Groups.TileAt(i, across)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", t, "TOPLEFT", tx, -ty)
        S.PaintCell(b, cell)
        b:EnableMouse(true)
        b:Show()
    end
    for i = #members + 1, #tiles do tiles[i].cell = nil; tiles[i]:Hide() end
end

function Groups.Open(row)
    local S = ns.Spells
    local cell = row.cell
    local box = cell and cell.members and #cell.members > 0 and S.BoxOf(row)
    if not box then return end
    Groups.Close(true)
    local t = Groups.tray or build(S.page)
    Groups.cell, Groups.row = cell, row
    lay(row, box)
    t:EnableMouse(true)
    Motion.AlphaTo(t, 0, 0)
    t:Show()
    Motion.AlphaTo(t, 1, Motion.FAST)
    DUI.Win.KeysOn(t, true)
    Groups.PaintArrow(row, true)
    if DUI.Sound then DUI.Sound.Play("toggle") end
    -- With the controller the D-pad goes into the tray, on its first icon (A on
    -- the row opened it: the game's A clicks the row).
    local Pad = DUI.Pad
    if Pad and Pad.On and Pad.On() and Pad.Settle and not InCombatLockdown() then Pad.Settle(tiles[1]) end
end

-- Whether the D-pad is on one of the tray's icons now.
local function padInTray()
    local nav = _G.SmartNavigation
    local b = type(nav) == "table" and nav.GetCurrentButton and nav:GetCurrentButton()
    return type(b) == "table" and b.inTray == true
end

function Groups.Close(now)
    local row = Groups.row
    if not Groups.cell then return end
    -- The cast button lying over an icon goes with it.
    local over = ns.Spells.hovered
    if over and over.inTray and ns.Cast then ns.Cast.Hide() end
    if over and over.inTray and ns.Spells.hovered == over then ns.Spells.Leave(over) end
    local back = padInTray()
    Groups.cell, Groups.row = nil, nil
    for _, b in ipairs(tiles) do b:EnableMouse(false) end
    local t = Groups.tray
    t:EnableMouse(false)
    DUI.Win.KeysOn(t, false)
    if now then
        Motion.AlphaTo(t, 0, 0)
        t:Hide()
    else
        Motion.AlphaTo(t, 0, Motion.FAST, true)
    end
    if row and row.cell and row.cell.flyout then Groups.PaintArrow(row, true) end
    -- The D-pad was in the tray: back on the group's row.
    if back and row and DUI.Pad and DUI.Pad.Settle and not InCombatLockdown() then DUI.Pad.Settle(row) end
end

function Groups.Toggle(row)
    if Groups.IsOpen(row.cell) then Groups.Close() else Groups.Open(row) end
end

-- The rows moved from under it.
function Groups.Scrolled() Groups.Close() end

-- The list was filled again, so the group has a new table and maybe another row:
-- the tray follows it, or shuts when it is no longer listed.
function Groups.Refresh()
    if not Groups.cell then return end
    local S = ns.Spells
    for _, b in ipairs(S.Cells()) do
        if Groups.IsOpen(b.cell) and #b.cell.members > 0 then
            Groups.cell, Groups.row = b.cell, b
            lay(b, S.BoxOf(b))
            return
        end
    end
    Groups.Close()
end
