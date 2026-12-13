-- List pieces shared by the group finder's three pages: a row (group, person or
-- activity, with text and a sub line on the left and role badges or a value on the
-- right; hover lights it, selection gets an accent wash like Parts.PickLine), the party
-- tooltip (DUI.Tips) and the right-click menu (W.OpenMenu at the cursor).

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Rows = {}
ns.Rows = Rows

Rows.GROUP = 46       -- group row
Rows.GROUP_NOTE = 62  -- group row with a note under the sub line
Rows.PERSON = 46      -- who list row, as tall as a group row so the lists line up
Rows.ACTIVITY = 34    -- activity row
Rows.SEP = { 1, 1, 1, 0.07 }   -- the thin line under a row that asks for one (spec.sep)
Rows.SEP_INSET = 8
Rows.BADGES = 5       -- max role badges per row (a dungeon's five)
Rows.MEMBERS = 10     -- members listed by name, as the game's own tooltip; bigger groups get counts
Rows.ACTION_W = 24                          -- a row's quick-action button (Invite on a friend), at its right end
Rows.ACTION_INSET = 8                   -- from the row's right edge
Rows.ACTION_ICON = "ui-data-social.png"
Rows.ACTION_GAP = 4                     -- between a row's buttons when it has several
Rows.AGE_GAP = 8                        -- from the age to the buttons after it
Rows.WHERE_ICON = 12                    -- the location icon before a row's "where"
Rows.WHERE_ICON_GAP = 3
Rows.WHERE_FILE = "ui-data-location.png"
Rows.BREATHE_LOW = 0.45                 -- a waiting word breathes between this and full
Rows.LINE_GAP = 3     -- space between a row's lines
Rows.DOT = 7          -- status dot
Rows.ICON = 28        -- a class icon at a row's left (spec.icon)

-- A listing's row leads with the person: the leader's name, their level and the
-- newcomer icon on the first line, "dungeon · zone · playstyle" under it, the note
-- under that behind its icon. The role badges keep one column at the same spot on
-- every row, whether or not the row has an action button after them.
Rows.LEFT = 8         -- from the row's left edge to the text
Rows.MARK = 14        -- a friend's or guild member's icon before the name
Rows.MARK_GAP = 4
Rows.LEVEL_GAP = 6    -- from the name to its level
Rows.NEWCOMER = 14    -- the game's newcomer icon after the level
Rows.NEWCOMER_GAP = 4
Rows.NEWCOMER_ATLAS = "newplayerchat-chaticon-newcomer"   -- the game's own (its browse list's NewPlayerFriendlyIcon)
Rows.NOTE_ICON = 12
Rows.NOTE_GAP = 4
Rows.BADGE_GAP = 2
Rows.BADGE_COL = 88   -- five badges of W.ROLE 16, 2 apart
Rows.COL_GAP = 8      -- from the badge column to the action button
Rows.TEXT_GAP = 8     -- from the text to the badge column

local WHITE = "Interface\\Buttons\\WHITE8X8"
local function W() return DUI.Widgets end
local function sound(name) if DUI.Sound then DUI.Sound.Play(name) end end

local function tex(parent, layer, c, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(WHITE)
    if c then DUI.Palette.Paint(t, "SetVertexColor", c, c[4] or 1) end
    return t
end

-- "Gorrak Stonefist" in their class color, as an escape string.
function Rows.Named(name, class)
    if type(name) ~= "string" then return "" end
    local r, g, b = Style.ClassTextColor(class)
    return Win.Parts.Hex({ r, g, b }) .. name .. "|r"
end

-- Localized class name ("Warrior") from its token.
function Rows.ClassWord(token)
    if type(token) ~= "string" then return "" end
    local names = LOCALIZED_CLASS_NAMES_MALE
    return (type(names) == "table" and names[token]) or (token:sub(1, 1) .. token:sub(2):lower())
end

-- A group too big to name everyone: listed by name while it has at most Rows.MEMBERS,
-- with its open spots only when the whole group fits that list.
function Rows.ByName(r) return #r.members <= Rows.MEMBERS end
function Rows.Spots(r) return r.size <= Rows.MEMBERS end

-- How many of each class are in, in the game's class order: "3 Warrior  2 Mage", each
-- word in its class color, the number in the accent. "" when no class is known.
function Rows.Classes(r)
    local n, order = {}, {}
    for _, m in ipairs(r.members) do
        if type(m.class) == "string" then
            if not n[m.class] then order[#order + 1] = m.class end
            n[m.class] = (n[m.class] or 0) + 1
        end
    end
    local rank = {}
    if type(CLASS_SORT_ORDER) == "table" then for i, c in ipairs(CLASS_SORT_ORDER) do rank[c] = i end end
    table.sort(order, function(a, b)
        local ra, rb = rank[a] or 99, rank[b] or 99
        if ra ~= rb then return ra < rb end
        return a < b
    end)
    local pop, bits = Win.Parts.Hex({ Style.Pop() }), {}
    for _, c in ipairs(order) do bits[#bits + 1] = pop .. n[c] .. "|r " .. Rows.Named(Rows.ClassWord(c), c) end
    return table.concat(bits, "   ")
end

-- How long ago it was listed: "just now", "20 min", "2 h".
function Rows.Age(seconds)
    if type(seconds) ~= "number" then return "" end
    if seconds < 60 then return L["just now"] end
    if seconds < 3600 then return string.format(L["%d min"], math.floor(seconds / 60)) end
    return string.format(L["%d h"], math.floor(seconds / 3600))
end

-- Row

-- The action table drawn by a row's i-th button: spec.actions[i], or spec.action for
-- the first when the row has only one.
local function actionOf(b, i)
    local spec = b.spec
    if not spec then return nil end
    if spec.actions then return spec.actions[i] end
    return i == 1 and spec.action or nil
end

-- A quick action at the row's right end (Invite on a friend), shown only when the
-- row's spec has one: W.IconButton (tan, accent on hover, its name after a short
-- rest). The row's own light follows the mouse onto it, so the row doesn't go dark
-- under its own button. A row with several (spec.actions) makes the others the first
-- time it needs them.
function Rows.MakeAction(b, i)
    local act = W().IconButton(b, Rows.ACTION_ICON,
        function()
            local a = actionOf(b, i)
            if not a then return nil end
            -- A button that can't be used right now and has nothing to say about why.
            if a.off and a.silentOff then return nil end
            local words, more = a.tip, a.desc
            if type(words) == "function" then words, more = words() end
            if type(more) == "function" then more = more() end
            return words, more
        end,
        function()
            local a = actionOf(b, i)
            if a and a.onClick then a.onClick(b) end
        end, Rows.ACTION_W)
    act:SetPoint("RIGHT", b, "RIGHT", -Rows.ACTION_INSET, 0)
    act:HookScript("OnEnter", function() Win.Parts.Light(b.hi, true) end)
    act:HookScript("OnLeave", function() Win.Parts.Light(b.hi, b:IsMouseOver() == true) end)
    act:Hide()
    return act
end

local function makeRow(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.hi = tex(b, "BACKGROUND", Win.Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.pick = tex(b, "BORDER", Win.Parts.PICKED)
    b.pick:SetAllPoints(b)
    b.pick:Hide()
    -- The picked row's accent edge, on the wash so it travels with it.
    b.pickEdge = tex(b, "BORDER")
    b.pickEdge:SetDrawLayer("BORDER", 1)
    b.pickEdge:SetWidth(Win.Parts.PICK_EDGE)
    b.pickEdge:SetPoint("TOPLEFT", b.pick, "TOPLEFT", 0, 0)
    b.pickEdge:SetPoint("BOTTOMLEFT", b.pick, "BOTTOMLEFT", 0, 0)
    b.pickEdge:Hide()
    b.sep = tex(b, "BORDER", Rows.SEP)
    b.sep:SetHeight(1)
    b.sep:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", Rows.SEP_INSET, 0)
    b.sep:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -Rows.SEP_INSET, 0)
    b.sep:Hide()
    b.value = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.value:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.age = Style.Text(b, Style.SIZE.tiny, "RIGHT")
    b.age:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 4)
    Style.InkText(b.age, "LABEL")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(Rows.ICON, Rows.ICON)
    b.icon:SetPoint("LEFT", b, "LEFT", 8, 0)
    b.icon:Hide()
    b.badges = {}
    for i = 1, Rows.BADGES do
        local r = W().Role(b)
        r:Hide()
        b.badges[i] = r
    end
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetWordWrap(false)
    -- Status dot left of the name (online, away, busy, as in the social window).
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetTexture(DUI.MEDIA .. "shape-circle.png")
    b.dot:SetSize(Rows.DOT, Rows.DOT)
    b.dot:SetPoint("RIGHT", b.name, "LEFT", -7, 0)
    b.dot:Hide()
    -- A soft light sweeps across once (Parts.Shine, as for a friend logging in).
    b.shine = b:CreateTexture(nil, "OVERLAY", nil, 7)
    b.shine:SetTexture(Win.Parts.WHITE)
    b.shine:SetBlendMode("ADD")
    b.shine:Hide()
    b.sub = Style.Text(b, Style.SIZE.small, "LEFT")
    b.sub:SetWordWrap(false)
    b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
    b.note = Style.Text(b, Style.SIZE.small, "LEFT")
    b.note:SetWordWrap(false)
    b.note:SetPoint("TOPLEFT", b.sub, "BOTTOMLEFT", 0, -3)
    Style.InkText(b.note, "TEXT")
    local act = Rows.MakeAction(b, 1)
    -- Done (a group already asked): a check in the good color over the icon, the two
    -- cross-fading.
    act.check = act:CreateTexture(nil, "OVERLAY")
    act.check:SetTexture(DUI.MEDIA .. "ui-check.png")
    act.check:SetSize(W().ICON_BUTTON_ICON, W().ICON_BUTTON_ICON)
    act.check:SetPoint("CENTER", act, "CENTER", 0, 0)
    act.check:SetAlpha(0)
    act.check:Hide()
    b.action = act
    b.actions = { act }
    -- The grip stretches the list: a listing's name is cut again for the new width.
    function b.Stretch(w) if b.spec and type(b.spec.lead) ~= "nil" then Rows.FitName(b, w) end end
    b:SetScript("OnEnter", function(self)
        Win.Parts.Light(self.hi, true)
        if self.spec and self.spec.onEnter then self.spec.onEnter(self) end
    end)
    b:SetScript("OnLeave", function(self)
        Win.Parts.Light(self.hi, false)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function(self, button)
        local spec = self.spec
        if not spec then return end
        if button == "RightButton" then
            if spec.onMenu then spec.onMenu(self) end
            return
        end
        if spec.onClick then
            sound("click")
            spec.onClick(self)
        end
    end)
    return b
end

-- Badges laid out right to left from the row's right edge (or left of the age).
local function badges(b, list, top)
    local right, n = -8, 0
    for i = Rows.BADGES, 1, -1 do
        local item = list and list[i]
        local badge = b.badges[i]
        if item then
            n = n + 1
            badge.Set(item.role, item.open)
            badge:ClearAllPoints()
            badge:SetPoint(top and "TOPRIGHT" or "RIGHT", b, top and "TOPRIGHT" or "RIGHT", right, top and -6 or 0)
            right = right - W().ROLE - 3
        else
            badge:Hide()
        end
    end
    return n
end

-- The settings panel the pages share: a faint fill and a bar of the accent down its
-- left edge. The caller sizes it. fill and edge are kept on it.
Rows.PANEL = { 1, 1, 1, 0.035 }
Rows.PANEL_IN = 12      -- room inside, from the panel's edges
Rows.EDGE_W = 2         -- the side bar
function Rows.Panel(page, panel)
    panel = panel or CreateFrame("Frame", nil, page)
    panel.fill = panel:CreateTexture(nil, "BACKGROUND")
    panel.fill:SetTexture(Win.Parts.WHITE)
    panel.fill:SetVertexColor(Rows.PANEL[1], Rows.PANEL[2], Rows.PANEL[3], Rows.PANEL[4])
    panel.fill:SetAllPoints(panel)
    panel.edge = panel:CreateTexture(nil, "BORDER")
    panel.edge:SetTexture(Win.Parts.WHITE)
    panel.edge:SetWidth(Rows.EDGE_W)
    panel.edge:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    panel.edge:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
    Rows.PaintPanel(panel)
    return panel
end

-- The side bar in the accent as it is now (a page paints it again each time it draws).
function Rows.PaintPanel(panel)
    Style.PaintAccent(panel.edge, 0.9)
end

-- A class's icon for a row's left end: { file, l, r, t, b } as the unit frames' Class icons
-- setting picks it, or nil without one.
function Rows.ClassIcon(token)
    if type(token) ~= "string" or type(DUI.ClassIcon) ~= "function" then return nil end
    local icon = { DUI.ClassIcon(token) }
    return icon[1] and icon or nil
end

-- spec: { kind (pool), icon ({ file, l, r, t, b }, Rows.ClassIcon), height, text, color, sub, subColor, note (third line), value,
-- valueColor, age, roles = { { role, open } }, dot (status dot color), picked, dim, sep (a line
-- under the row),
-- id (identity across refills, for Stack:Ease), onClick(b), onMenu(b), onEnter(b),
-- action = { tip, desc (a line under it, or a function giving one), onClick(b), icon (a
-- Media file, default Rows.ACTION_ICON), off (shown but can't be used), done (a check
-- in the good color instead of the icon) } }
-- A listing's row, person first, takes lead (the leader's name, colored) instead of
-- text, plus level, newcomers (the game's newcomer icon), mark (a Media icon before
-- the name) with markTip (its word on hover); sub is its one tan line and note sits
-- behind the note icon.
-- actions = { action, ... }: several buttons in place of one, drawn right to left
-- (actions[1] at the right end), Rows.ACTION_GAP apart, each action also taking id,
-- silentOff (no tooltip while off) and tip as a function giving tip and desc. A lead
-- row with actions has no badge column; its age sits left of the buttons.
-- where = { text, color, icon (the location icon before it), breathe }: a word after
-- the level on a lead row (where the player is).
-- secret = true: the row holds a secret (a hidden name or message), so it is never
-- compared with what was drawn and is always painted again.
-- Bumped when the look is repainted (fonts and their heights), so every row is
-- painted again then.
local rowGen = 0
DUI.On("RepaintCore", function() rowGen = rowGen + 1 end)

local SAME = { "kind", "height", "text", "color", "sub", "subColor", "note", "value", "valueColor", "age", "dot", "dim", "sep",
    "lead", "level", "newcomers", "mark", "markTip" }

-- Whether two specs draw the same row (colors are compared as tables: a fresh
-- table only costs a repaint).
local function sameAction(x, y)
    if (x ~= nil) ~= (y ~= nil) then return false end
    return x == nil or (x.icon == y.icon and x.off == y.off and x.done == y.done and x.id == y.id)
end

local function sameRow(a, b)
    -- A secret is never compared: the row is simply painted again.
    if a.secret or b.secret then return false end
    for _, k in ipairs(SAME) do if a[k] ~= b[k] then return false end end
    if not sameAction(a.action, b.action) then return false end
    if (a.actions ~= nil) ~= (b.actions ~= nil) then return false end
    if a.actions then
        if #a.actions ~= #b.actions then return false end
        for i, x in ipairs(a.actions) do if not sameAction(x, b.actions[i]) then return false end end
    end
    local wa, wb = a.where, b.where
    if (wa ~= nil) ~= (wb ~= nil) then return false end
    if wa and (wa.text ~= wb.text or wa.color ~= wb.color or wa.icon ~= wb.icon or wa.breathe ~= wb.breathe) then return false end
    local ra, rb = a.roles, b.roles
    if (ra ~= nil) ~= (rb ~= nil) then return false end
    if ra then
        if #ra ~= #rb then return false end
        for i, r in ipairs(ra) do
            if r.role ~= rb[i].role or r.open ~= rb[i].open then return false end
        end
    end
    return true
end

-- A size read back from a text: nil when it isn't a plain number (a text showing a
-- secret measures secret too).
local function plainNumber(v)
    if type(v) ~= "number" or DUI.IsSecret(v) then return nil end
    return v
end

local function lineH(fs, size)
    local v = plainNumber(fs:GetStringHeight())
    return (v and v > 0) and v or size + 2
end

-- The quick action: its icon, off when it can't be used, and the check once done,
-- cross-fading when the same listing turns done.
local function paintAction(b, spec, prev)
    -- The buttons after the first (spec.actions): their icon and whether they can be used.
    local list = spec.actions
    local n = list and #list or 0
    for i = 2, math.max(n, #b.actions) do
        local x = list and list[i]
        local btn = b.actions[i]
        if x and not btn then
            btn = Rows.MakeAction(b, i)
            b.actions[i] = btn
        end
        if btn then
            btn:SetShown(x ~= nil)
            if x then
                btn.SetIcon(x.icon or Rows.ACTION_ICON)
                btn.SetOff(x.off == true)
            end
        end
    end
    local a = list and list[1] or (not list and spec.action) or nil
    local act = b.action
    act:SetShown(a ~= nil)
    if not a then return end
    -- spec.action.icon: another Media icon than Invite's (a friend's friend's "+" request).
    act.SetIcon(a.icon or Rows.ACTION_ICON)
    act.SetOff(a.off == true)
    local done = a.done == true
    DUI.Palette.Paint(act.check, "SetVertexColor", Style.INK.GOOD, 1)
    local same = prev and prev.id ~= nil and prev.id == spec.id
    if act.done == done and same then return end
    act.done = done
    local M = DUI.Motion
    if same and M and M.On() then
        M.AlphaTo(act.icon, done and 0 or 1, M.FAST)
        M.AlphaTo(act.check, done and 1 or 0, M.FAST, true)
    else
        act.icon:SetAlpha(done and 0 or 1)
        act.check:SetAlpha(done and 1 or 0)
        act.check:SetShown(done)
    end
end

-- The plain row (Who, activities, the Social window's lists): a title, a sub line and
-- a note on the left; badges or a value, an age and the action on the right.
local function paintPlain(b, spec, h)
    local c = spec.color or Style.INK.VALUE
    b.name:SetText(spec.text or "")
    DUI.Palette.Paint(b.name, "SetTextColor", c, 1)
    b.sub:SetText(spec.sub or "")
    local sc = spec.subColor or Style.INK.LABEL
    DUI.Palette.Paint(b.sub, "SetTextColor", sc, 1)
    b.sub:SetShown((spec.sub or "") ~= "")
    b.note:SetText(spec.note or "")
    b.note:SetShown(spec.note ~= nil)
    b.value:SetText(spec.value or "")
    local vc = spec.valueColor or Style.INK.VALUE
    DUI.Palette.Paint(b.value, "SetTextColor", vc, 1)
    b.age:SetText(spec.age or "")
    local hasAge = (spec.age or "") ~= ""
    -- A value over an age sits on the badges' line at the top, clear of the age.
    b.value:ClearAllPoints()
    if hasAge then b.value:SetPoint("TOPRIGHT", b, "TOPRIGHT", -8, -6)
    else b.value:SetPoint("RIGHT", b, "RIGHT", -8, 0) end
    local n = badges(b, spec.roles, hasAge)
    -- Text stops short of whatever is on the right.
    local room = 10
    if n > 0 then room = room + n * (W().ROLE + 3) end
    local action = spec.action ~= nil
    b.action:ClearAllPoints()
    b.action:SetPoint("RIGHT", b, "RIGHT", -Rows.ACTION_INSET, 0)
    if action then room = room + Rows.ACTION_W + Rows.ACTION_INSET - 4 end
    local vw = b.value:GetStringWidth()
    if (spec.value or "") ~= "" and type(vw) == "number" then room = math.max(room, vw + 18) end
    local left = 8
    if spec.dot then
        DUI.Palette.Paint(b.dot, "SetVertexColor", spec.dot, 1)
        left = 10 + Rows.DOT + 7
    end
    b.dot:SetShown(spec.dot ~= nil)
    local icon = spec.icon
    b.icon:SetShown(icon ~= nil and icon[1] ~= nil)
    if icon and icon[1] then
        b.icon:SetTexture(icon[1])
        b.icon:SetTexCoord(icon[2] or 0, icon[3] or 1, icon[4] or 0, icon[5] or 1)
        left = 8 + Rows.ICON + 10
    end
    b.name:ClearAllPoints()
    if b.sub:IsShown() then
        -- The lines as one block, centered on the row, so the wash has the same room
        -- above and below (the name was pinned for a block of fixed height, and a
        -- sub sat on the bottom edge).
        local block = lineH(b.name, Style.SIZE.body) + Rows.LINE_GAP + lineH(b.sub, Style.SIZE.small)
        if spec.note then block = block + Rows.LINE_GAP + lineH(b.note, Style.SIZE.small) end
        b.name:SetPoint("TOPLEFT", b, "TOPLEFT", left, -math.floor((h - block) / 2 + 0.5))
    else b.name:SetPoint("LEFT", b, "LEFT", left, 0) end
    b.name:SetPoint("RIGHT", b, "RIGHT", -room, 0)
    b.sub:SetPoint("RIGHT", b, "RIGHT", -room, 0)
    -- The note runs under the badges, up to the age.
    local aw = b.age:GetStringWidth()
    b.note:ClearAllPoints()
    b.note:SetPoint("TOPLEFT", b.sub, "BOTTOMLEFT", 0, -Rows.LINE_GAP)
    b.note:SetPoint("RIGHT", b, "RIGHT", -(hasAge and type(aw) == "number" and aw + 18 or 10), 0)
end

-- Where the badge column ends, from the row's right edge: the same on every row,
-- with or without an action button after it.
function Rows.ColumnRight() return Rows.ACTION_INSET + Rows.ACTION_W + Rows.COL_GAP end

-- The pieces only a listing's row has, made the first time one is painted.
local function leadPieces(b)
    if b.level then return end
    b.level = Style.Text(b, Style.SIZE.small, "LEFT")
    b.level:SetWordWrap(false)
    b.newcomer = b:CreateTexture(nil, "ARTWORK")
    b.newcomer:SetSize(Rows.NEWCOMER, Rows.NEWCOMER)
    b.newcomer:SetAtlas(Rows.NEWCOMER_ATLAS)
    b.newcomer:Hide()
    b.noteIcon = b:CreateTexture(nil, "ARTWORK")
    b.noteIcon:SetTexture(DUI.MEDIA .. "ui-note.png")
    b.noteIcon:SetSize(Rows.NOTE_ICON, Rows.NOTE_ICON)
    b.noteIcon:Hide()
    -- A friend's or guild member's icon; its own hover names which. The row stays lit
    -- under it, as under the action button.
    local mark = CreateFrame("Frame", nil, b)
    mark:SetSize(Rows.MARK, Rows.MARK)
    mark.icon = mark:CreateTexture(nil, "ARTWORK")
    mark.icon:SetAllPoints(mark)
    mark:EnableMouse(true)
    mark:SetScript("OnEnter", function(self)
        Win.Parts.Light(b.hi, true)
        local word = b.spec and b.spec.markTip
        if not (word and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        DUI.Tips.Clear()
        DUI.Tips.Title(word)
        DUI.Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    mark:SetScript("OnLeave", function(self)
        Win.Parts.Light(b.hi, b:IsMouseOver() == true)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    mark:Hide()
    b.mark = mark
end

-- A listing's name is as wide as it needs, cut with "..." where the level, the
-- newcomer icon and the "where" after it would run into the badge column. A name
-- showing a secret measures secret: it is left as wide as it is.
function Rows.FitName(b, w)
    w = w or b:GetWidth()
    b.name:SetWidth(0)
    if type(w) ~= "number" or w <= 0 or not b.nameX then return end
    local extra = 0
    if b.level:IsShown() then
        extra = extra + Rows.LEVEL_GAP + (plainNumber(b.level:GetStringWidth()) or 0)
    end
    if b.newcomer:IsShown() then extra = extra + Rows.NEWCOMER_GAP + Rows.NEWCOMER end
    if b.where and b.where:IsShown() then
        extra = extra + Rows.LEVEL_GAP + (plainNumber(b.where:GetStringWidth()) or 0)
        if b.whereIcon:IsShown() then extra = extra + Rows.WHERE_ICON + Rows.WHERE_ICON_GAP end
    end
    local room = w - b.nameX - b.textRight - extra
    local sw = plainNumber(b.name:GetStringWidth())
    if sw and sw > room then b.name:SetWidth(math.max(1, room)) end
end

-- A word that waits on an answer ("Searching...") breathes until the answer comes,
-- the row is painted without it, or the row is no longer seen.
local function breathe(b, on)
    local M = DUI.Motion
    local fs = b.where
    local function set(a) fs:SetAlpha(a) end
    if not (on and M and M.On()) then
        if b.breathing then
            b.breathing = nil
            if M then M.Tween(fs, 1, 1, 0, set) end
        end
        fs:SetAlpha(1)
        return
    end
    if b.breathing then return end
    b.breathing = true
    local function go(to)
        if not (b.breathing and M.On() and b:IsVisible()) then
            b.breathing = nil
            fs:SetAlpha(1)
            return
        end
        local from = to == 1 and Rows.BREATHE_LOW or 1
        M.Tween(fs, from, to, M.SLOW * 2, set, function() go(from) end)
    end
    go(Rows.BREATHE_LOW)
end

-- The pieces only a row with a "where" has, made the first time.
local function wherePieces(b)
    if b.where then return end
    b.where = Style.Text(b, Style.SIZE.small, "LEFT")
    b.where:SetWordWrap(false)
    b.whereIcon = b:CreateTexture(nil, "ARTWORK")
    b.whereIcon:SetTexture(DUI.MEDIA .. Rows.WHERE_FILE)
    b.whereIcon:SetSize(Rows.WHERE_ICON, Rows.WHERE_ICON)
    b.whereIcon:Hide()
end

-- Text for SetText: a secret is passed on as it is, never tested.
local function shown(v)
    if type(v) == "nil" then return "" end
    return v
end

local function paintLead(b, spec, h)
    leadPieces(b)
    b.dot:Hide()
    Style.SetTextSize(b.name, Style.SIZE.head)
    b.name:SetText(spec.lead)
    DUI.Palette.Paint(b.name, "SetTextColor", spec.color or Style.INK.VALUE, 1)
    local hasLevel = type(spec.level) ~= "nil"
    b.level:SetText(shown(spec.level))
    b.level:SetShown(hasLevel)
    Style.InkText(b.level, "LABEL")
    b.newcomer:SetShown(spec.newcomers == true)
    b.newcomer:SetDesaturated(spec.dim == true)   -- as the game's list does for a delisted group
    b.sub:SetText(shown(spec.sub))
    DUI.Palette.Paint(b.sub, "SetTextColor", spec.subColor or Style.INK.LABEL, 1)
    b.sub:Show()
    local note = spec.note ~= nil
    b.note:SetText(spec.note or "")
    b.note:SetShown(note)
    b.noteIcon:SetShown(note)
    DUI.Palette.Paint(b.noteIcon, "SetVertexColor", Style.INK.LABEL, 1)
    b.mark:SetShown(spec.mark ~= nil)
    if spec.mark then
        b.mark.icon:SetTexture(DUI.MEDIA .. spec.mark)
        DUI.Palette.Paint(b.mark.icon, "SetVertexColor", Style.INK.LABEL, 1)
    end
    -- The lines as one block centered on the row; the badges and the button centered
    -- on the first two lines.
    local hName, hSub = lineH(b.name, Style.SIZE.head), lineH(b.sub, Style.SIZE.small)
    local two = hName + Rows.LINE_GAP + hSub
    local block = two
    if note then block = block + Rows.LINE_GAP + math.max(lineH(b.note, Style.SIZE.small), Rows.NOTE_ICON) end
    local top = math.floor((h - block) / 2 + 0.5)
    local mid = -(top + two / 2)
    local left = Rows.LEFT
    b.mark:ClearAllPoints()
    b.mark:SetPoint("LEFT", b, "TOPLEFT", left, -(top + hName / 2))
    b.nameX = left + (spec.mark and (Rows.MARK + Rows.MARK_GAP) or 0)
    -- Right side: badges (or a big group's role counts) in their column, the button after.
    local colRight = Rows.ColumnRight()
    local n = 0
    local x = -colRight
    for i = Rows.BADGES, 1, -1 do
        local item = spec.roles and spec.roles[i]
        local badge = b.badges[i]
        if item then
            n = n + 1
            badge.Set(item.role, item.open)
            badge:ClearAllPoints()
            badge:SetPoint("RIGHT", b, "TOPRIGHT", x, mid)
            x = x - W().ROLE - Rows.BADGE_GAP
        else
            badge:Hide()
        end
    end
    b.value:SetText(spec.value or "")
    DUI.Palette.Paint(b.value, "SetTextColor", spec.valueColor or Style.INK.VALUE, 1)
    b.value:ClearAllPoints()
    b.value:SetPoint("RIGHT", b, "TOPRIGHT", -colRight, mid)
    local col = Rows.BADGE_COL
    local vw = plainNumber(b.value:GetStringWidth())
    if (spec.value or "") ~= "" and vw then col = math.max(col, vw) end
    b.textRight = colRight + col + Rows.TEXT_GAP
    b.action:ClearAllPoints()
    b.action:SetPoint("RIGHT", b, "TOPRIGHT", -Rows.ACTION_INSET, mid)
    b.age:ClearAllPoints()
    if spec.actions then
        -- Several buttons, right to left, and the age left of them; no badge column.
        local right = Rows.ACTION_INSET
        local last
        for i = 1, #spec.actions do
            local btn = b.actions[i]
            btn:ClearAllPoints()
            btn:SetPoint("RIGHT", b, "TOPRIGHT", -right, mid)
            right = right + Rows.ACTION_W + Rows.ACTION_GAP
            last = btn
        end
        if last then right = right - Rows.ACTION_GAP + Rows.AGE_GAP end
        b.age:SetText(spec.age or "")
        if last then b.age:SetPoint("RIGHT", last, "LEFT", -Rows.AGE_GAP, 0)
        else b.age:SetPoint("RIGHT", b, "TOPRIGHT", -Rows.ACTION_INSET, mid) end
        local aw = (spec.age or "") ~= "" and plainNumber(b.age:GetStringWidth()) or nil
        b.textRight = right + (aw and (aw + Rows.TEXT_GAP) or 0)
    else
        b.age:SetText("")
        b.age:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 4)
    end
    b.name:ClearAllPoints()
    b.name:SetPoint("TOPLEFT", b, "TOPLEFT", b.nameX, -top)
    b.level:ClearAllPoints()
    b.level:SetPoint("BOTTOMLEFT", b.name, "BOTTOMRIGHT", Rows.LEVEL_GAP, 1)
    b.newcomer:ClearAllPoints()
    b.newcomer:SetPoint("LEFT", hasLevel and b.level or b.name, "RIGHT", Rows.NEWCOMER_GAP, 0)
    -- Where the player is, after the level: an optional icon, then the word.
    local wh = spec.where
    if wh or b.where then
        wherePieces(b)
        b.where:SetShown(wh ~= nil)
        b.whereIcon:SetShown(wh ~= nil and wh.icon == true)
        if wh then
            b.where:SetText(wh.text or "")
            DUI.Palette.Paint(b.where, "SetTextColor", wh.color or Style.INK.TEXT, 1)
            DUI.Palette.Paint(b.whereIcon, "SetVertexColor", Style.INK.LABEL, 1)
            local after = hasLevel and b.level or b.name
            local gap = Rows.LEVEL_GAP + (wh.icon and (Rows.WHERE_ICON + Rows.WHERE_ICON_GAP) or 0)
            b.where:ClearAllPoints()
            b.where:SetPoint("BOTTOMLEFT", after, "BOTTOMRIGHT", gap, hasLevel and 0 or 1)
            b.whereIcon:ClearAllPoints()
            b.whereIcon:SetPoint("RIGHT", b.where, "LEFT", -Rows.WHERE_ICON_GAP, 0)
        end
        breathe(b, wh ~= nil and wh.breathe == true)
    end
    b.sub:ClearAllPoints()
    b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -Rows.LINE_GAP)
    b.sub:SetPoint("RIGHT", b, "RIGHT", -b.textRight, 0)
    -- The note runs on under the badges, which sit on the lines above it. Both its
    -- points are on its own line: a point on the row's middle would pull it up there.
    local noteH = math.max(lineH(b.note, Style.SIZE.small), Rows.NOTE_ICON)
    local noteY = -(top + two + Rows.LINE_GAP)
    b.noteIcon:ClearAllPoints()
    b.noteIcon:SetPoint("LEFT", b, "TOPLEFT", b.nameX, noteY - noteH / 2)
    b.note:ClearAllPoints()
    b.note:SetPoint("LEFT", b.noteIcon, "RIGHT", Rows.NOTE_GAP, 0)
    b.note:SetPoint("RIGHT", b, "TOPRIGHT", -Rows.ACTION_INSET, noteY - noteH / 2)
    Rows.FitName(b)
end

-- A listing's one tan line: "dungeon · zone · playstyle", your own starting with
-- "Your listing". Only the playstyle keeps its color.
function Rows.Line2(r)
    local bits = {}
    if r.mine then bits[#bits + 1] = L["Your listing"] end
    if type(r.text) == "string" and r.text ~= "" then bits[#bits + 1] = r.text end
    if r.leader and r.leader.zone then bits[#bits + 1] = r.leader.zone end
    if r.style then bits[#bits + 1] = Win.Parts.Hex(r.styleInk or Style.INK.LABEL) .. r.style .. "|r" end
    return table.concat(bits, " · ")
end

function Rows.Row(stack, spec)
    local h = spec.height or Rows.GROUP
    local b = stack:Piece(spec.kind or "row", makeRow, h, 2, spec.id)
    local prev = b.spec
    b.spec = spec
    -- Lists repaint on every event (a friend's zone, a new listing), so a row
    -- that shows the same thing keeps what it drew: painting every row's texts,
    -- colors and anchors again took up to 26 ms in a long list.
    if prev and b.rowGen == rowGen and sameRow(prev, spec) then
        if type(spec.lead) ~= "nil" then Rows.FitName(b) end   -- the list may be wider or narrower now
        b.restAlpha = spec.dim and 0.5 or 1
        b:SetAlpha(b.restAlpha)
        Win.Parts.Light(b.hi, b:IsMouseOver() == true, true)
        Rows.Pick(b, spec.picked == true)
        return b
    end
    b.rowGen = rowGen
    b.shine:SetHeight(h)
    b.sep:SetShown(spec.sep == true)
    paintAction(b, spec, prev)
    if type(spec.lead) ~= "nil" then paintLead(b, spec, h) else paintPlain(b, spec, h) end
    -- A list that lifts in (Win.Feel.Stagger) fades each row to its restAlpha.
    b.restAlpha = spec.dim and 0.5 or 1
    b:SetAlpha(b.restAlpha)
    Win.Parts.Light(b.hi, b:IsMouseOver() == true, true)
    Rows.Pick(b, spec.picked == true)
    return b
end

-- still: one of several picked at once (the listing's activities), never traveling.
function Rows.Pick(b, on, still)
    local spec = b.spec
    still = still or (spec and spec.multi)
    if spec then spec.picked = on end
    if on then
        Style.PaintAccent(b.pick, 0.16)
        Style.PaintAccent(b.pickEdge, 1, "VERTICAL")
    end
    b.pickEdge:SetShown(on)
    Win.Parts.PickWash(b, b.pick, on, spec and (spec.id or spec.text) or b, still)
end

-- Group members: who's in, which roles are still needed

-- Row badges: a solo player's roles; a group's places (filled when taken, rings when
-- open) whenever they fit in Rows.BADGES, whatever its activity's size (a small group
-- listed for a dungeon and a ten-player Spire still shows its five). A group with more
-- places than that gets Rows.RoleCounts instead.
function Rows.Badges(r)
    local out = {}
    if r.solo then
        local roles = r.roles or {}
        for _, role in ipairs(ns.Data.ROLES) do
            if roles[ns.Data.ROLE_KEY[role]] then out[#out + 1] = { role = role } end
        end
        return out
    end
    local have, open = ns.Data.Places(r)
    for _, role in ipairs(ns.Data.ROLES) do
        for _ = 1, have[role] do out[#out + 1] = { role = role } end
        for _ = 1, open[role] do out[#out + 1] = { role = role, open = true } end
    end
    if #out > Rows.BADGES then return {} end
    return out
end

-- A bigger group's roles on its row: each role's icon and how many it has, and out of
-- how many when it still wants more ("1/2"). nil when the badges show instead.
function Rows.RoleCounts(r)
    if r.solo or #Rows.Badges(r) > 0 then return nil end
    local have, open = ns.Data.Places(r)
    local pop, label = Win.Parts.Hex({ Style.Accent() }), Win.Parts.Hex(Style.INK.LABEL)
    local bits = {}
    for _, role in ipairs(ns.Data.ROLES) do
        local s = W().RoleText(role, 14) .. " " .. pop .. have[role] .. "|r"
        if open[role] > 0 then s = s .. label .. "/" .. (have[role] + open[role]) .. "|r" end
        bits[#bits + 1] = s
    end
    return table.concat(bits, "   ")
end

-- "3 / 40" plus role counts, for groups too big to list by name.
function Rows.Counts(r)
    local have = ns.Data.Places(r)
    local bits = {}
    for _, role in ipairs(ns.Data.ROLES) do bits[#bits + 1] = W().RoleText(role, 12) .. " " .. have[role] end
    return table.concat(bits, "   "), string.format(L["%d / %d"], #r.members, r.size)
end

-- Party tooltip on mouseover.
-- A row spans the whole window, so its tooltip opens on whichever side of the window
-- has more room: on the right half of the screen, right of the row would run off it.
function Rows.TipSide(owner)
    local l, r = owner:GetLeft(), owner:GetRight()
    local edge = UIParent and UIParent:GetRight()
    if type(l) ~= "number" or type(r) ~= "number" or type(edge) ~= "number" then return "ANCHOR_RIGHT" end
    local scale = owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return (edge - r * scale) < l * scale and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
end

function Rows.Tip(owner, r)
    if not (GameTooltip and r) then return end
    local T = DUI.Tips
    GameTooltip:SetOwner(owner, Rows.TipSide(owner))
    T.Clear()
    T.Title(r.mine and L["Your listing"] or r.text)
    local who = Rows.Named(r.leader.name, r.leader.class)
    local bits = {}
    if who ~= "" then bits[#bits + 1] = who end
    if type(r.leader.level) == "number" then bits[#bits + 1] = string.format(L["level %d"], r.leader.level) end
    T.Sub(table.concat(bits, " · "))
    if r.mine then T.Text(r.text) end
    -- How long it has been listed and how full it is: off the row, here at a glance.
    local age = Rows.Age(r.age)
    if age ~= "" then T.Line(L["Listed"], age) end
    if not r.solo and (r.size or 0) > 0 and Rows.ByName(r) then
        T.Line(L["Players"], string.format(L["%d / %d"], #r.members, r.size), { Style.Pop() })
    end
    if r.leader.zone then T.Line(L["Zone"], r.leader.zone, Style.INK.WARN) end
    if r.style then T.Line(GROUP_FINDER_FILTER_PLAYSTYLE or L["Playstyle"], r.style, r.styleInk) end
    if r.note then T.Text(r.note) end
    if r.newcomers then T.Text(L["New players welcome"], Style.INK.GOOD) end
    if r.delisted then T.Text(L["No longer listed"], Style.INK.WARN) end
    T.Gap()
    if not r.solo and not Rows.ByName(r) then
        local line, of = Rows.Counts(r)
        T.Line(line, of)
        local classes = Rows.Classes(r)
        if classes ~= "" then T.Text(classes) end
    else
        for _, m in ipairs(r.members) do
            -- Someone listed alone has no party role: the server says damage for everyone,
            -- so their listed roles go on the line below instead, as in the game's tooltip.
            local badge = r.solo and "" or (W().RoleText(m.role) .. " ")
            T.Line(badge .. Rows.Named(m.name, m.class),
                (type(m.level) == "number" and (m.level .. " ") or "") .. Rows.ClassWord(m.class))
        end
        if r.solo then
            local can = {}
            for _, item in ipairs(Rows.Badges(r)) do can[#can + 1] = W().RoleText(item.role) end
            if #can > 0 then T.Line(L["Can be"], table.concat(can, " ")) end
        elseif not Rows.Spots(r) then
            local line, of = Rows.Counts(r)
            T.Line(line, of)
        else
            local _, open, free = ns.Data.Places(r)
            local spot = Win.Parts.Hex(Style.INK.OFF) .. L["Open spot"] .. "|r"
            for _, role in ipairs(ns.Data.ROLES) do
                for _ = 1, open[role] do T.Line(spot .. " " .. W().RoleText(role), "") end
            end
            for _ = 1, free do T.Line(spot, "") end
        end
    end
    T.Gap()
    T.Hint(L["Click: see the group"])
    T.Hint(L["Right-click: whisper or invite"])
    T.Flush(GameTooltip)
    GameTooltip:Show()
end

-- Whisper / Invite at the cursor (W.OpenMenu; Invite only when the game would allow it).
function Rows.Menu(owner, name, canInvite)
    if type(name) ~= "string" or DUI.IsSecret(name) then return end
    local keys, values = { "whisper" }, { whisper = WHISPER or L["Whisper"] }
    if canInvite then
        keys[2] = "invite"
        values.invite = INVITE or L["Invite"]
    end
    W().OpenMenu(owner, keys, values, nil, function(k)
        if k == "whisper" then ns.Data.Whisper(name) elseif k == "invite" then ns.Data.Invite(name) end
    end, nil, { atCursor = true, whisper = { whisper = { name = name } } })
end
