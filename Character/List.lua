-- Shared layout for the pages after Character: a list on the left with
-- foldable headers and pickable rows, and a detail pane on the right where
-- useful. Rows are pooled, and the list scrolls by whole rows.
-- Bars use a gradient pair when "Gradient bars" is on, else a plain fill.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
local Style = DUI.Style

local List = {}
ns.List = List

List.EDGE = 16
List.TOP = 12
-- A row has the same room (List.PAD) on all four sides, and is as tall as its text and that
-- room: from the text's own height, so a larger text scale keeps it.
List.PAD = 7
List.ROW = math.ceil(Style.SIZE.body * 1.3) + 2 * List.PAD
List.BAR_H = 8
List.PANE_BAR = 12                  -- the detail pane's bar
List.HEAD_SIZE = Style.SIZE.head
List.LINE_ALPHA = 0.6               -- line under a header
List.PANE_W = 300
List.PANE_PAD = 14
List.INDENT = 12
List.ICON = 16
List.WHEEL = 3                      -- rows per wheel notch
-- When a group folds, rows glide to their new places. Newly opened rows drop
-- in from FOLD_DROP px above, one after another.
List.FOLD_DROP = 6
List.FOLD_STAGGER, List.FOLD_STAGGER_MAX = 0.02, 0.1
List.FOLD_WAIT = 1                  -- seconds to wait for the game's updated list
List.TEXT, List.SMALL, List.TITLE = Style.SIZE.body, Style.SIZE.small, Style.SIZE.head
-- A row with a bar under its name: the same room all round and a gap between the two.
List.BAR_GAP = 5
List.BAR_ROW = math.ceil(Style.SIZE.body * 1.3) + List.BAR_GAP + List.BAR_H + 2 * List.PAD
List.DIM = Style.INK.VALUE         -- text on bars
List.HI = DUI.Win.Parts.HI         -- hovered row, same as other lists
List.PICK_ALPHA = 0.2               -- the picked row's wash, in the accent (a stripe is dark, a hover is white)
List.MARK_W = 3                     -- and the bar down its left edge
List.INSET = { 0, 0, 0, 0.22 }
DUI.Palette.Role("character.inset", List.INSET)   -- a theme can replace it (Palette.lua)
List.WHITE = "Interface\\Buttons\\WHITE8X8"

-- Vertical space for a list or detail pane.
function List.Room()
    return ns.Window.H - ns.Window.HEADER - List.TOP - List.EDGE
end

function List.Visible(row)
    return math.floor(List.Room() / (row or List.ROW))
end

-- 17400 -> "17,400".
function List.Number(n)
    return DUI.Thousands(math.floor((n or 0) + 0.5))
end

-- The lighter end of a gradient pair, for text drawn in it.
function List.Light(key)
    local G = DUI.Gradients
    if not (G and key and G.Has(key)) then return nil end
    local a, b = G.PaintRGB(key)
    local function lum(c) return c[1] * 0.299 + c[2] * 0.587 + c[3] * 0.114 end
    return lum(a) >= lum(b) and a or b
end

-- Your own progress (skills, PvP, a currency's weekly cap) uses the accent.
function List.OwnBar()
    return "accent", { Style.Accent() }
end

function List.PaintBar(bar, key, rgb)
    local G, W = DUI.Gradients, DUI.Widgets
    if ns.Setting("gradient") == false then
        W.BarColor(bar, rgb[1], rgb[2], rgb[3])
    elseif key == "accent" then
        W.BarAccent(bar)
    elseif key and G.Has(key) then
        local lo, hi = G.Colors(key)
        W.BarPair(bar, lo, hi, G.Orientation())
    else
        W.BarFrom(bar, rgb[1], rgb[2], rgb[3])
    end
end

-- A W.Bar sized for list rows.
local function newBar(parent, h)
    return DUI.Widgets.Bar(parent, h or List.BAR_H)
end

local function rowFrame(L, i)
    if L.rows[i] then return L.rows[i] end
    local r = CreateFrame("Button", nil, L.frame)
    r:SetHeight(L.row)
    r.stripe = r:CreateTexture(nil, "BACKGROUND", nil, -1)
    r.stripe:SetAllPoints()
    r.stripe:Hide()
    r.hi = r:CreateTexture(nil, "BACKGROUND")
    r.hi:SetAllPoints()
    DUI.Palette.Paint(r.hi, "SetColorTexture", List.HI)
    r.hi:Hide()
    r.pick = r:CreateTexture(nil, "BACKGROUND")   -- the picked row: the accent's wash, as in the other windows' lists
    r.pick:SetTexture(List.WHITE)   -- a texture to tint: without one the wash would not show
    r.pick:SetAllPoints()
    r.pick:Hide()
    r.mark = r:CreateTexture(nil, "ARTWORK")      -- and a bar down its left edge, so it is plain which one is open
    r.mark:SetTexture(List.WHITE)
    r.mark:SetWidth(List.MARK_W)
    -- On the wash, not the row, so it travels with the wash to a newly picked row.
    r.mark:SetPoint("TOPLEFT", r.pick, "TOPLEFT", 0, 0)
    r.mark:SetPoint("BOTTOMLEFT", r.pick, "BOTTOMLEFT", 0, 0)
    r.mark:Hide()
    r.line = r:CreateTexture(nil, "ARTWORK")   -- under a header; white so ns.Colors.Line can tint it
    r.line:SetTexture(List.WHITE)
    r.line:SetHeight(1)
    r.line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 1)
    r.line:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -2, 1)
    r.line:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(List.ICON, List.ICON)
    r.text = Style.Text(r, List.TEXT, "LEFT")
    r.text:SetWordWrap(false)
    r.head = Style.Text(r, List.HEAD_SIZE, "LEFT")   -- header text
    r.head:SetWordWrap(false)
    r.right = Style.Text(r, List.SMALL, "RIGHT")
    r.right:SetPoint("TOPRIGHT", r, "TOPRIGHT", -2, -5)   -- Draw places these again for a row with a bar
    r.bar = newBar(r)
    r.bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 3)
    r.bar:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -2, 3)

    -- item.barText: shown on the bar while the row is hovered.
    r.barText = Style.Text(r.bar, List.SMALL, "CENTER")
    r.barText:SetPoint("CENTER", r.bar, "CENTER", 0, 0)
    DUI.Palette.Paint(r.barText, "SetTextColor", List.DIM, 1)
    r.barText:Hide()
    r:SetScript("OnClick", function(self) List.Click(L, self.item) end)
    -- Only visible rows exist, so the D-pad reaching the last one scrolls the
    -- list (List.PadEdge).
    r.OnSmartNavSelect = function() List.PadEdge(L, i) end
    local Light = DUI.Win.Parts.Light   -- shared row hover
    -- A list with nothing to open (opts.static: the skills, a statistics category's numbers) lights no row:
    -- a hover or a pick would promise a click that does nothing. Headers still fold.
    r:SetScript("OnEnter", function(self)
        self.hovered = true
        List.ShowBarText(self)
        if self.item and self.item.kind ~= "head" and not L.opts.static then Light(self.hi, true) end
        List.FullName(self)
        if L.opts.onEnter then L.opts.onEnter(self) end
    end)
    r:SetScript("OnLeave", function(self)
        self.hovered = false
        List.ShowBarText(self)
        Light(self.hi, false)
        if self.namedTip and GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        self.namedTip = nil
        if L.opts.onLeave then L.opts.onLeave(self) end
    end)
    L.rows[i] = r
    if L.opts.onRow then L.opts.onRow(r) end   -- a list's own piece on its rows
    return r
end

-- A name cut short by its row shows in full on hover, as the game's lists do.
function List.FullName(r)
    local item = r.item
    if not (item and item.kind ~= "head" and item.text and item.text ~= "" and GameTooltip) then return end
    if not (r.text:IsShown() and r.text:IsTruncated() == true) then return end
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    GameTooltip:SetText(item.text)
    GameTooltip:Show()
    r.namedTip = true
end

-- A hovered row with a bar and item.barText shows that text on its bar. It fades
-- with the row's hover light, and keeps its words while fading out.
function List.ShowBarText(r)
    local item = r.item
    local text = r.hovered and item and item.kind ~= "head" and item.bar and item.barText
    local fs, M = r.barText, DUI.Motion
    local on = text ~= nil and text ~= false
    if on then fs:SetText(text) end
    if not (M and M.On()) then
        if M then M.Tween(fs, 0, 0, 0) end   -- cancel a running fade
        fs:SetAlpha(1)
        fs:SetShown(on)
        return
    end
    if not on and not fs:IsShown() then return end
    local from = fs:IsShown() and fs:GetAlpha() or 0
    fs:Show()
    M.Tween(fs, from, on and 1 or 0, M.FAST, function(a) fs:SetAlpha(a) end,
        function() if not on then fs:Hide(); fs:SetAlpha(1) end end)
end

-- opts: onPick(item) for rows, onFold(item) for headers, row = row height
-- (List.BAR_ROW for lists with bars), onModified(item) for a click with a
-- modifier held (true when it handled the click).
function List.Make(page, opts)
    opts = opts or {}
    local row = opts.row or List.ROW
    local L = { page = page, opts = opts, rows = {}, items = {}, offset = 0, row = row, visible = List.Visible(row),
                marks = {} }
    L.frame = CreateFrame("Frame", nil, page)
    L.frame:SetClipsChildren(true)   -- clip rows gliding in past the edges
    L.frame:EnableMouseWheel(true)
    L.frame:SetScript("OnMouseWheel", function(_, delta)
        List.Scroll(L, -delta * List.WHEEL)
        L.bar.Wake()
    end)
    -- Scroll bar in whole rows.
    L.bar = DUI.Widgets.Scroll(L.frame, {
        wheel = false,
        read = function() return L.offset, math.max(0, #L.items - L.visible), L.visible end,
        write = function(v)
            local n = math.floor(v + 0.5)
            if n ~= L.offset then List.Scroll(L, n - L.offset) end
        end,
    })
    return L
end

-- down: how much lower it starts, for a control above it.
function List.Place(L, x, w, down)
    down = down or 0
    L.visible = math.floor((List.Room() - down) / L.row)
    L.frame:ClearAllPoints()
    L.frame:SetPoint("TOPLEFT", L.page, "TOPLEFT", x, -List.TOP - down)
    L.frame:SetSize(w, L.visible * L.row)
end

-- Numbers each header (for its color) and each row under its header (for stripes).
function List.Marks(items)
    local marks, heads, n = {}, 0, 0
    for i, item in ipairs(items) do
        if item.kind == "head" then
            heads, n = heads + 1, 0
            marks[i] = heads
        else
            n = n + 1
            marks[i] = n
        end
    end
    return marks
end

function List.Set(L, items)
    local fold = List.TakeFold(L, items)
    L.items = items
    L.marks = List.Marks(items)
    local max = math.max(0, #items - L.visible)
    if L.offset > max then L.offset = max end
    List.Draw(L)
    if fold then List.Animate(L, fold, #items - fold.count) end
end

-- The D-pad landed on visible row i. On the last row with more below, scroll
-- one and step the D-pad back a row, so it stays on the same item and the next
-- press reaches the next one. Same going up from the first row.
function List.PadEdge(L, i)
    local dir
    if i >= L.visible and L.offset + L.visible < #L.items then dir = 1
    elseif i <= 1 and L.offset > 0 then dir = -1 end
    if not dir then return end
    List.Scroll(L, dir)
    if L.bar then L.bar.Wake() end
    DUI.Pad.Settle(L.rows[i - dir])
end

-- A slanted tag and a small mark left of a row's number, on retail's reputation
-- and currency pages. AddTag makes them once, LayTag places them on each draw.
function List.AddTag(r, file, ink)
    r.tag = DUI.Widgets.Tag(r)
    r.bonus = DUI.Widgets.Icon(r, file, 12, ink)
    r.tag:Hide()
    r.bonus:Hide()
end

function List.LayTag(r, words, marked)
    local at = r.right
    r.bonus:SetShown(marked == true)
    if marked then
        r.bonus:ClearAllPoints()
        r.bonus:SetPoint("RIGHT", at, "LEFT", -8, 0)
        at = r.bonus
    end
    r.tag:SetShown(words ~= nil)
    if words then
        r.tag.Set(words)
        r.tag:ClearAllPoints()
        r.tag:SetPoint("RIGHT", at, "LEFT", -8, 0)
        at = r.tag
    end
    r.text:SetPoint("RIGHT", at, "LEFT", -8, 0)
end

function List.Scroll(L, n)
    for _, r in ipairs(L.rows) do DUI.Motion.Settle(r) end
    L.offset = math.min(math.max(0, #L.items - L.visible), math.max(0, L.offset + n))
    List.Draw(L)
end

-- The pending fold from a header click, once the game's list has changed.
-- Nil until then, or if that header is gone.
function List.TakeFold(L, items)
    local fold = L.fold
    if not fold then return nil end
    if GetTime() - fold.time > List.FOLD_WAIT then L.fold = nil; return nil end
    if #items == fold.count then return nil end
    L.fold = nil
    local h = items[fold.at]
    if not (h and h.kind == "head" and h.text == fold.text) then return nil end
    return fold
end

-- delta rows were added (or removed, if negative) under the header at fold.at.
-- Each row glides from its old place to its new one, and new rows drop in top first.
function List.Animate(L, fold, delta)
    local Motion = DUI.Motion
    local n = 0
    for i = 1, L.visible do
        local r = L.rows[i]
        if r and r:IsShown() then
            Motion.Settle(r)
            local at = L.offset + i
            if at > fold.at and at <= fold.at + delta then
                Motion.SlideIn(r, 0, List.FOLD_DROP, nil, math.min(List.FOLD_STAGGER_MAX, n * List.FOLD_STAGGER))
                n = n + 1
            else
                local was = (at > fold.at and at - delta or at) - fold.offset
                if was ~= i then Motion.Glide(r, 0, -(was - i) * L.row) end
            end
        end
    end
end

function List.Click(L, item)
    if not item then return end
    if item.kind == "head" then
        if not L.opts.onFold then return end
        for i, it in ipairs(L.items) do
            if it == item then
                L.fold = { at = i, text = item.text, count = #L.items, offset = L.offset, time = GetTime() }
            end
        end
        L.opts.onFold(item)
        return
    end
    if L.opts.onModified and type(IsModifiedClick) == "function" and IsModifiedClick()
        and L.opts.onModified(item) == true then return end
    if L.opts.static then return end
    L.selectedKey = item.key
    if L.opts.onPick then L.opts.onPick(item) end
    List.Draw(L)
end

function List.Draw(L)
    for i = 1, L.visible do
        local item = L.items[L.offset + i]
        local r = rowFrame(L, i)
        r.item = item
        if not item then
            r:Hide()
        else
            r:Show()
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", L.frame, "TOPLEFT", 0, -(i - 1) * L.row)
            r:SetPoint("TOPRIGHT", L.frame, "TOPRIGHT", 0, -(i - 1) * L.row)
            local head = item.kind == "head"
            local mark = L.marks[L.offset + i]
            -- A row has the same room (List.PAD) on all four sides, in from the wash's edges.
            local pad = not head and List.PAD or nil
            local x = (item.indent or 0) * List.INDENT + (pad or 0)
            r.right:ClearAllPoints()
            r.right:SetPoint("TOPRIGHT", r, "TOPRIGHT", -(pad or 2), -(pad or 5))
            r.bar:ClearAllPoints()
            r.bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", pad or 0, pad or 3)
            r.bar:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -(pad or 2), pad or 3)
            r.icon:SetShown(item.icon ~= nil)
            if item.icon then
                r.icon:ClearAllPoints()
                r.icon:SetPoint("TOPLEFT", r, "TOPLEFT", x, -(pad or 4))
                r.icon:SetTexture(item.icon)
                x = x + List.ICON + 6
            end
            r.text:SetShown(not head)
            r.head:SetShown(head)
            r.line:SetShown(head)
            if head then
                -- Header: bigger text in its palette color, with a line under it.
                r.head:ClearAllPoints()
                r.head:SetPoint("LEFT", r, "LEFT", x, 0)
                r.head:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
                ns.Colors.HeadText(r.head, mark, (item.folded and "+  " or "-  ") .. DUI.Style.Upper(item.text or ""))
                ns.Colors.Line(r.line, List.LINE_ALPHA)
                r.stripe:Hide()
            else
                r.text:ClearAllPoints()
                r.text:SetPoint("TOPLEFT", r, "TOPLEFT", x, -(pad or 5))
                r.text:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
                r.text:SetText(item.text or "")
                local c = item.color
                if c then DUI.Palette.Paint(r.text, "SetTextColor", c, 1) else Style.InkText(r.text, "TEXT") end
                ns.Colors.Stripe(r.stripe, mark)
            end
            DUI.Win.Parts.Count(r.right, item.right, item.key)   -- a rank or amount of the same row rolls
            local c = item.rightColor or { Style.Pop() }   -- right-hand numbers use the accent
            DUI.Palette.Paint(r.right, "SetTextColor", c, 1)
            local b = item.bar
            r.bar:SetShown(b ~= nil)
            if b then
                r.bar:SetMinMaxValues(0, (b.max or 0) > 0 and b.max or 1)
                -- Glide when it's the same item moving, snap when the row is reused for another.
                Style.SetBarValue(r.bar, (b.max or 0) > 0 and (b.value or 0) or 1, r.barKey ~= item.key)
                r.barKey = item.key
                List.PaintBar(r.bar, b.key, b.rgb)
            end
            List.ShowBarText(r)
            if L.opts.onDraw then L.opts.onDraw(r, item) end
            local sel = not head and item.key == L.selectedKey
            DUI.Win.Parts.PickWash(r, r.pick, sel, item.key)
            r.mark:SetShown(sel)
            if sel then
                local t = item.tint   -- a row may have a color of its own (a statistics category), else the accent
                if t then
                    DUI.Palette.Paint(r.pick, "SetVertexColor", t, List.PICK_ALPHA)
                    DUI.Palette.Paint(r.mark, "SetVertexColor", t, 1)
                else
                    Style.PaintAccent(r.pick, List.PICK_ALPHA)
                    local ar, ag, ab = Style.Accent()
                    r.mark:SetVertexColor(ar, ag, ab, 1)
                end
            end
            if not (r.IsMouseOver and r:IsMouseOver()) then DUI.Win.Parts.Light(r.hi, false, true) end
        end
    end
    if L.bar then L.bar.Update() end
end

-- Detail pane

-- A row with a W.Switch on the right. Clicking anywhere on the row flips it
-- right away. The game's answer may need a server round trip, so for
-- TOGGLE_HOLD seconds a refresh that still reads the old state keeps the click's.
-- tip: what the switch does, said on hover. onClick may return false to refuse
-- the change (the switch stays as it was).
List.TOGGLE_HOLD = 2
function List.Toggle(parent, label, onClick, tip)
    local t = CreateFrame("Button", nil, parent)
    t:SetSize(List.PANE_W - 2 * List.PANE_PAD, 20)
    t.switch = DUI.Widgets.Switch(t)
    t.switch:SetPoint("RIGHT", t, "RIGHT", 0, 0)
    t.switch:EnableMouse(false)   -- the row handles the click
    t.text = Style.Text(t, List.TEXT, "LEFT")
    t.text:SetPoint("LEFT", t, "LEFT", 0, 0)
    t.text:SetPoint("RIGHT", t.switch, "LEFT", -8, 0)
    t.text:SetText(label)
    Style.InkText(t.text, "TEXT")
    t:SetScript("OnClick", function(self)
        if self.enabled == false then return end
        if onClick(self) == false then return end   -- self.on is still the old state here
        if DUI.Sound then DUI.Sound.Play("toggle") end
        self.want = { on = not self.on, at = GetTime(), who = self.who }
        self.on = not self.on
        self.switch.SetOn(self.on)
    end)
    if tip then
        t:SetScript("OnEnter", function(self)
            local text = type(tip) == "function" and tip() or tip
            if not (GameTooltip and type(text) == "string") then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            DUI.Tips.Clear()
            DUI.Tips.Text(text)
            DUI.Tips.Flush(GameTooltip)
            GameTooltip:Show()
        end)
        t:SetScript("OnLeave", function(self)
            if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
    end
    return t
end

-- who is what the switch controls (a faction, a currency), so the hold ends
-- when the pane switches to something else.
function List.SetToggle(t, on, enabled, who)
    on = on == true
    local w = t.want
    if w and on ~= w.on and w.who == who and GetTime() - w.at < List.TOGGLE_HOLD then
        on = w.on
    else
        t.want = nil
    end
    t.on, t.enabled, t.who = on, enabled ~= false, who
    t.switch.SetOn(t.on)
    t:SetAlpha(t.enabled and 1 or 0.45)
end

function List.Pane(page)
    local P = CreateFrame("Frame", nil, page)
    P.bg = P:CreateTexture(nil, "BACKGROUND")
    P.bg:SetAllPoints()
    DUI.Palette.Paint(P.bg, "SetColorTexture", List.INSET)
    local pad = List.PANE_PAD
    P.title = Style.Text(P, List.TITLE, "LEFT")
    P.title:SetPoint("TOPLEFT", P, "TOPLEFT", pad, -pad)
    Style.InkText(P.title, "VALUE")
    P.sub = Style.Text(P, List.TEXT, "LEFT")
    P.sub:SetPoint("TOPLEFT", P.title, "BOTTOMLEFT", 0, -6)
    P.bar = newBar(P, List.PANE_BAR)
    P.bar:SetPoint("TOPLEFT", P.sub, "BOTTOMLEFT", 0, -10)
    P.bar:SetPoint("RIGHT", P, "RIGHT", -pad, 0)
    P.barText = Style.Text(P, List.SMALL, "LEFT")
    P.barText:SetPoint("TOPLEFT", P.bar, "BOTTOMLEFT", 0, -6)
    DUI.Palette.Paint(P.barText, "SetTextColor", List.DIM, 1)
    P.body = Style.Text(P, List.TEXT, "LEFT")
    P.body:SetPoint("TOPLEFT", P.barText, "BOTTOMLEFT", 0, -14)
    P.body:SetPoint("RIGHT", P, "RIGHT", -pad, 0)
    Style.InkText(P.body, "TEXT")
    P.toggles = {}
    P.button = DUI.Widgets.Button(P, "", 24)
    P.button:SetWidth(List.PANE_W - 2 * pad)
    P.button:SetPoint("BOTTOMLEFT", P, "BOTTOMLEFT", pad, pad)
    P.button:Hide()
    return P
end

-- Switches stacked from the bottom of the pane (above its button).
function List.AddToggle(P, label, onClick, tip)
    local t = List.Toggle(P, label, onClick, tip)
    local n = #P.toggles
    t:SetPoint("BOTTOMLEFT", P, "BOTTOMLEFT", List.PANE_PAD, List.PANE_PAD + 34 + n * 24)
    P.toggles[n + 1] = t
    return t
end

function List.PlacePane(P, x, w)
    P:ClearAllPoints()
    P:SetPoint("TOPLEFT", P:GetParent(), "TOPLEFT", x, -List.TOP)
    P:SetSize(w, List.Room())
end
