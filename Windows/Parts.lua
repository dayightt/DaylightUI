-- Window content: a scrolling column of blocks (text, section headers,
-- clickable rows, item tiles, a money line) and a footer of buttons. Blocks
-- are pooled and reused across refreshes. Each has a single anchor so Feel
-- can lift them in one after another (stack.pieces, in reading order).
--
--   local s = Parts.Stack(page, { bottom = 52 })
--   s:Begin(); s:Text(...); s:Section(...); s:Row({...}); s:Items({...}); s:Money(c, xp); s:End()
--   local foot = Parts.Footer(page); foot:Set({ { text, primary, tone, onClick, off } ... })

local _, DUI = ...
local L = DUI.L
local Style = DUI.Style

local Win = DUI.Win
local Parts = {}
Win.Parts = Parts

Parts.EDGE = 16
Parts.TEXT, Parts.SMALL, Parts.HEAD = Style.SIZE.body, Style.SIZE.small, Style.SIZE.small
Parts.ROW = 28
Parts.ICON = 18
Parts.ITEM = 44             -- item tile height
Parts.ITEM_ICON = 34
Parts.ITEM_MARK = 16        -- small mark at a tile's right end (the NPC window's coin)
Parts.QUEST_BANG = "Interface\\ContainerFrame\\UI-Icon-QuestBang"   -- the game's TEXTURE_ITEM_QUEST_BANG
Parts.GAP = 6
Parts.WHEEL = 40            -- px per wheel notch
Parts.SAY = Style.INK.TEXT       -- NPC speech
Parts.DIM = Style.INK.LABEL       -- labels and sub lines
Parts.FAINT = Style.INK.OFF       -- unavailable
-- Accent-colored texts (section heads, row keys), repainted when the accent
-- changes.
local popped = setmetatable({}, { __mode = "k" })
local whys = setmetatable({}, { __mode = "k" })   -- why cards, for their accent edge
local function paintWhyEdge(c)
    if c.warn then
        local w = Style.INK.WARN
        DUI.Palette.Paint(c.edge, "SetVertexColor", w, 1)
    else
        Style.PaintAccent(c.edge, 1)
    end
end
local function repaintPops()
    for c in pairs(whys) do paintWhyEdge(c) end
    for b in pairs(popped) do
        if b.isSection then Style.InkText(b.text, "pop") elseif b.Lit then b.Lit(b:IsMouseOver() == true) end
    end
end
if DUI.On then DUI.On("StyleChanged", repaintPops) end
Parts.HI = { 1, 1, 1, 0.06 }       -- hovered row
DUI.Palette.Role("window.rowHover", Parts.HI)   -- a theme can replace it (Palette.lua)
Parts.PICKED = { 1, 1, 1, 0.08 }

-- Shift-click links the item, Ctrl-click previews it, via the game's
-- HandleModifiedItemClick. Returns true if the game handled the click.
-- link may be the item link or a function returning it; location, for an item
-- the player owns, its ItemLocation (or a function returning it), so Ctrl tries
-- on its own look as the game's bag and gear buttons do.
function Parts.DressingRoomOpen()
    for _, name in ipairs({ "DressUpFrame", "SideDressUpFrame" }) do
        local f = _G[name]
        if type(f) == "table" and f.IsShown and f:IsShown() then return true end
    end
    return false
end

function Parts.ItemClick(link, location)
    if type(HandleModifiedItemClick) ~= "function" then return false end
    if type(link) == "function" then link = link() end
    if type(location) == "function" then location = location() end
    if link == nil then return false end
    -- The game's own link step, through DUI.InsertLink: the game's insert would
    -- hand a chat box the keyboard from inside this click (Pad.lua says why).
    if type(IsModifiedClick) == "function" and IsModifiedClick("CHATLINK") and DUI.InsertLink(link) then return true end
    -- The game opens the dressing room through its window manager, which turns
    -- every addon away in a fight. A closed one opens with the item once the
    -- fight ends; an open one takes the item at once.
    if InCombatLockdown() and type(IsModifiedClick) == "function" and IsModifiedClick("DRESSUP") and not Parts.DressingRoomOpen() then
        local dressable = C_Item and C_Item.IsDressableItemByID
        if type(dressable) == "function" and type(link) == "string" and not dressable(link) then return false end
        DUI.AfterCombat(function()
            if type(DressUpLink) ~= "function" then return end
            DUI.SafeCall(function()
                if not (location and type(DressUpItemLocation) == "function" and DressUpItemLocation(location)) then DressUpLink(link) end
            end)
        end, "dressUp")
        return true
    end
    return HandleModifiedItemClick(link, location) == true
end

-- Holding the dressing-room key (Ctrl) over an item shows the try-on cursor,
-- as the game's item lists do, and letting go puts the normal one back. The
-- game re-checks every frame while hovered; the key's own event does the same
-- without a per-frame script.
local tryOnRow
function Parts.TryOnCursor(b)
    tryOnRow = b
    if type(IsModifiedClick) == "function" and IsModifiedClick("DRESSUP") and type(ShowInspectCursor) == "function" then
        ShowInspectCursor()
    end
end
function Parts.TryOnLeave(b)
    if tryOnRow ~= b then return end
    tryOnRow = nil
    if type(ResetCursor) == "function" then ResetCursor() end
end
DUI.RegisterEvent("MODIFIER_STATE_CHANGED", function()
    local b = tryOnRow
    if not b then return end
    if not (b:IsShown() and b:IsMouseOver() == true) then return Parts.TryOnLeave(b) end
    if type(IsModifiedClick) == "function" and IsModifiedClick("DRESSUP") then
        if type(ShowInspectCursor) == "function" then ShowInspectCursor() end
    elseif type(ResetCursor) == "function" then
        ResetCursor()
    end
end)

-- The item compare, the game's way: on with Shift (the COMPAREITEMS modifier)
-- or the "always compare items" setting, off again once neither holds. link is
-- the item to compare when the tooltip shows something that isn't the item's
-- own tooltip (a recipe's result): the game only compares an item tooltip.
-- always compares with no Shift, as the game's vendor does for what it sells.
local function wantsCompare(tip, always)
    if always then return true end
    if type(TooltipUtil) == "table" and type(TooltipUtil.ShouldDoItemComparison) == "function" then
        return TooltipUtil.ShouldDoItemComparison(tip) == true
    end
    return type(IsModifiedClick) == "function" and IsModifiedClick("COMPAREITEMS") == true
end

function Parts.Compare(tip, link, always)
    tip = tip or GameTooltip
    if type(tip) ~= "table" then return end
    if wantsCompare(tip, always) then
        if link and type(C_TooltipComparison) == "table" and type(C_TooltipComparison.CompareItem) == "function" then
            C_TooltipComparison.CompareItem({ hyperlink = link }, tip)
        elseif type(GameTooltip_ShowCompareItem) == "function" then
            GameTooltip_ShowCompareItem(tip)
        end
    elseif type(tip.shoppingTooltips) == "table" then
        for _, shop in ipairs(tip.shoppingTooltips) do
            if type(shop) == "table" and shop:IsShown() then shop:Hide() end
        end
    end
end

-- Item data the game finished loading. GameTooltip refreshes itself on this
-- event only when its owner has no UpdateTooltip, so an ItemTip owner redraws
-- for it instead. Each event bumps the count; an owner redraws when it moved.
local dataSeen = 0
DUI.RegisterEvent("TOOLTIP_DATA_UPDATE", function(_, id)
    local tip = GameTooltip
    if id ~= nil and type(tip) == "table" and type(tip.HasDataInstanceID) == "function"
        and not tip:HasDataInstanceID(id) then return end
    dataSeen = dataSeen + 1
end)

-- Wraps a hover's tooltip so it behaves like the game's own item buttons:
-- pressing or letting go of Shift mid-hover shows or hides the compare, and a
-- tooltip shown before its item loaded fills in once it does. The game's
-- tooltip calls its owner's UpdateTooltip every 0.2 s; drawing the whole
-- tooltip again each time made hovering a long list stutter (an item tooltip
-- with its compare and price lines can take tens of milliseconds), so a
-- redraw happens only when one of those changed. draw(b) fills GameTooltip
-- for b; it may return an item link to compare with (see Parts.Compare).
-- always: compare without Shift too. live: what the tooltip shows changes on
-- its own (a cooldown counting down), so it is drawn on every tick.
function Parts.ItemTip(draw, always, live)
    local show
    local function update(b)
        local tip = GameTooltip
        if not (type(tip) == "table" and tip:IsOwned(b)) then return end
        if live or b.tipCompare ~= wantsCompare(tip, always) or b.tipData ~= dataSeen then
            return show(b)
        end
    end
    show = function(b)
        local link = draw(b)
        local tip = GameTooltip
        if type(tip) == "table" and tip:IsOwned(b) then
            Parts.Compare(tip, type(link) == "string" and link ~= "" and link or nil, always)
            b.tipCompare, b.tipData = wantsCompare(tip, always), dataSeen
            b.UpdateTooltip = update
        end
    end
    return show
end

-- Row hover highlight, eased in and out at FAST. instant skips the ease
-- (used on refill). SetAlpha on a texture replaces its vertex alpha, so ease
-- up to the original 0.06, not 1, or the row lights up solid white.
function Parts.Light(t, on, instant)
    local M = DUI.Motion
    on = on == true
    if not t.lightTop then t.lightTop = select(4, t:GetVertexColor()) or 1 end
    local top = t.lightTop
    if instant or not (M and M.On()) then
        if M then M.Tween(t, 0, 0, 0) end   -- cancel a running tween
        t:SetAlpha(top)
        t:SetShown(on)
        return
    end
    local from = t:IsShown() and t:GetAlpha() or 0
    t:Show()
    M.Tween(t, from, on and top or 0, M.FAST, function(a) t:SetAlpha(a) end,
        function() if not on then t:Hide(); t:SetAlpha(top) end end)
end
Parts.WHITE = "Interface\\Buttons\\WHITE8X8"

local function tex(parent, layer, color)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(Parts.WHITE)
    if color then DUI.Palette.Paint(t, "SetVertexColor", color, color[4] or 1) end
    return t
end

-- A faint 1 px divider line. The caller anchors it.
Parts.RULE = { 1, 1, 1, 0.06 }
function Parts.Rule(parent, vertical)
    local t = tex(parent, "ARTWORK", Parts.RULE)
    if vertical then t:SetWidth(1) else t:SetHeight(1) end
    return t
end

-- Color table to a "|cffrrggbb" escape.
local function hexByte(v) return math.max(0, math.min(255, math.floor((v or 1) * 255 + 0.5))) end
function Parts.Hex(c)
    return string.format("|cff%02x%02x%02x", hexByte(c[1]), hexByte(c[2]), hexByte(c[3]))
end

-- kit: the game's own sound kit for this click when the player picks the game's
-- sounds (Sound.Play's gameKit; false = the game's button makes none).
local function sound(name, kit) if DUI.Sound then DUI.Sound.Play(name, kit) end end

-- ---------------------------------------------------------------------
-- Stack
-- ---------------------------------------------------------------------

local Stack = {}
Stack.__index = Stack

-- inset: top, bottom, side (side margin defaults to Parts.EDGE).
function Parts.Stack(page, inset)
    inset = inset or {}
    local s = setmetatable({ pools = {}, used = {}, pieces = {}, page = page }, Stack)
    local sf = CreateFrame("ScrollFrame", nil, page)
    local side = inset.side or Parts.EDGE
    s.side = side
    sf:SetPoint("TOPLEFT", page, "TOPLEFT", side, -(inset.top or 12))
    sf:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -side, inset.bottom or 12)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(1, 1)
    sf:SetScrollChild(child)
    -- Scrolling moves rows out from under their cast buttons, so hide them.
    -- s.at is the last position, so a wheel at the end does nothing.
    s.at = 0
    s.bar = DUI.Widgets.Scroll(sf, { step = Parts.WHEEL, onScroll = function(v)
        if v ~= s.at then s.at = v; Win.CastersOff(sf) end
    end })
    s.scroll, s.child = sf, child
    return s
end

-- The width the window is resizing toward. Fills run before the resize
-- finishes, and using the current width laid pages out too narrow.
function Stack:Width()
    -- A page that watches its own size (OnSizeChanged) says the width it was given, which
    -- is truer than a scroll frame the client has not laid out yet.
    if self.wide and self.wide > 0 then return self.wide end
    local w = self.scroll:GetWidth()
    if type(w) ~= "number" or w <= 0 then
        local pw = self.page:GetWidth()
        if (type(pw) ~= "number" or pw <= 0) and self.page.win then pw = self.page.win:GetWidth() end
        w = (pw or 0) - 2 * (self.side or Parts.EDGE)
    end
    w = w + Win.GoalGrowth(self.page)
    if w <= 0 then w = 368 end
    return w
end

local function take(s, kind, make)
    local pool = s.pools[kind]
    if not pool then pool = { n = 0 }; s.pools[kind] = pool end
    pool.n = pool.n + 1
    local b = pool[pool.n]
    if not b then
        b = make(s.child)
        pool[pool.n] = b
    end
    b:Show()
    s.used[#s.used + 1] = b
    return b
end

function Stack:Begin()
    -- A why card that stays across the refill shouldn't fade in again
    -- (Stack:Why reads c.keep).
    local whyPool = self.pools.why
    if whyPool then for i = 1, #whyPool do whyPool[i].keep = whyPool[i].seen end end
    for _, pool in pairs(self.pools) do
        for i = 1, #pool do pool[i]:Hide() end
        pool.n = 0
    end
    self.used, self.pieces = {}, {}
    self.y = 0
    self.cols, self.colAt = nil, nil
    self.bar.Stop()
    self.scroll:SetVerticalScroll(0)
    self.at = 0
    Win.CastersOff(self.scroll)   -- rows get new contents on refill
end

-- Place a block under the previous one, `gap` px apart (in the picked column when
-- the list is split, Stack:Column).
local function put(s, b, h, gap)
    local c = s.colAt
    local first = #s.pieces == 0
    if c then first = s.cols.n[c] == 0 and not s.cols.gap; s.cols.n[c] = s.cols.n[c] + 1 end
    s.y = s.y + (first and 0 or (gap or Parts.GAP))
    b:ClearAllPoints()
    if c then
        local half = math.floor((s:Width() - Parts.GAP) / 2)
        b:SetPoint("TOPLEFT", s.child, "TOPLEFT", (c - 1) * (half + Parts.GAP), -s.y)
        b:SetSize(half, h)
        b.col, b.colY = c, s.y
    else
        b:SetPoint("TOPLEFT", s.child, "TOPLEFT", 0, -s.y)
        b:SetSize(s:Width(), h)
        b.col = nil   -- full width, for Stack:Stretch
    end
    b.stackY = s.y   -- top offset in the list, for Stack:Reveal
    s.y = s.y + h
    s.pieces[#s.pieces + 1] = b
    return b
end

-- The piece just placed turned out taller once it had its words (a wrapped name).
function Stack:Grow(b, h)
    if b ~= self.pieces[#self.pieces] then return end
    self.y = b.stackY + h
    b:SetHeight(h)
end

function Stack:Gap(px) self.y = self.y + (px or 8) end

-- Two lists side by side on a wide window: Stack:Column(1) or (2) picks where the next
-- pieces go, each column growing on its own; Stack:Column() goes back to one column
-- under the taller of the two.
function Stack:Column(i)
    local cols = self.cols
    if not i then
        if cols then
            cols[self.colAt] = self.y
            self.y = math.max(cols[1], cols[2])
            self.cols, self.colAt = nil, nil
        end
        return
    end
    if not cols then
        cols = { self.y, self.y, n = { 0, 0 }, gap = #self.pieces > 0 }
        self.cols = cols
    else
        cols[self.colAt] = self.y
    end
    self.colAt = i
    self.y = cols[i]
end

-- A custom block, built by make(parent) and pooled by kind. key identifies
-- it across refills for Stack:Ease.
function Stack:Piece(kind, make, h, gap, key)
    local b = take(self, kind, make)
    b.stackKey = key
    return put(self, b, h, gap)
end

-- Save and restore the scroll position around a refill (Begin resets to the top).
function Stack:Scrolled() return self.scroll:GetVerticalScroll() or 0 end
function Stack:ScrollTo(v)
    local max = math.max(0, (self.height or 0) - (self.scroll:GetHeight() or 0))
    self.bar.Stop()
    local to = math.max(0, math.min(max, v or 0))
    if to ~= self:Scrolled() then Win.CastersOff(self.scroll) end
    self.scroll:SetVerticalScroll(to)
    self.at = to
    self.bar.Update()
end

-- Scroll just enough to bring b into view. No-op if it's already visible.
function Stack:Reveal(b)
    local top = b and b.stackY
    if type(top) ~= "number" then return end
    local at, view = self:Scrolled(), self.scroll:GetHeight() or 0
    local bottom = top + (b:GetHeight() or 0)
    local to
    if top < at then to = top
    elseif bottom > at + view then to = bottom - view end
    if to then self.bar.To(to, true) end
end

-- Resize every piece to the current width without refilling. Win.Grip calls
-- this every frame of a resize drag; the refill at the end rewraps text.
-- Pieces with their own Stretch(w) re-lay their contents too.
function Stack:Stretch()
    local w = self:Width()
    local half = math.floor((w - Parts.GAP) / 2)
    for _, b in ipairs(self.pieces) do
        if b.col then
            b:SetWidth(half)
            if b.col == 2 then
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", self.child, "TOPLEFT", half + Parts.GAP, -b.colY)
            end
            if b.Stretch then b.Stretch(half) end
        else
            b:SetWidth(w)
            if b.Stretch then b.Stretch(w) end
        end
    end
    self.child:SetWidth(w)
end

function Stack:End()
    self:Column()
    self.height = self.y
    self.child:SetSize(self:Width(), math.max(1, self.y))
    self.bar.Update()
    DUI.Pad.Settle()
    if self.shelf then self.shelf.Tell() end
    return self.pieces
end

-- Animated refill, e.g. opening a tree node: call Spots() before Begin and
-- Ease(spots) after End. Pieces with a known key glide from their old spot,
-- new ones fade in. `from` limits easing to pieces from that index on, for
-- lists filled a slice per frame.
function Stack:Spots()
    local out = {}
    for _, b in ipairs(self.pieces) do
        if b.stackKey and b.stackY then out[b.stackKey] = b.stackY end
    end
    return out
end

function Stack:Ease(before, from)
    local M = DUI.Motion
    local on = before ~= nil and M ~= nil and M.On()
    local child = self.child
    local pieces = self.pieces
    local Feel = Win.Feel
    local new = 0
    for i = from or 1, #pieces do
        local b = pieces[i]
        local to = b.stackY
        -- Two-column item tiles have no stackY and don't move.
        if not b.col and type(to) == "number" then
            b.glideKey = b.glideKey or {}
            local was = on and b.stackKey and before[b.stackKey]
            -- Made once per piece (a refill eases every row), placing it in the
            -- list it was last eased in.
            b.glideIn = child
            local at = b.glideAt
            if not at then
                at = function(y)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", b.glideIn, "TOPLEFT", 0, -y)
                end
                b.glideAt = at
            end
            if on and b.stackKey and was == nil then
                -- New pieces (a tree node's children) lift in one after another.
                M.Tween(b.glideKey, to, to, 0, at)
                new = new + 1
                -- To the alpha its fill gave it (a dimmed row stays dimmed).
                local keep, a = b.restAlpha, b:GetAlpha()
                if type(a) == "number" and not DUI.IsSecret(a) and a > 0 then b.restAlpha = a end
                Feel.Piece(b, Feel.HEAD + math.min(new - 1, Feel.STEPS - 1) * Feel.STEP)
                b.restAlpha = keep
            elseif on and was and was ~= to then
                M.Tween(b.glideKey, was, to, M.NORMAL, at)
            elseif M then
                M.Tween(b.glideKey, to, to, 0, at)   -- cancel any earlier glide
            end
        end
    end
end

-- Wrapped text. opts: size, color, gap, spacing (line spacing, default 3).
-- opts.onLink(link, text, button): the text holds |H links and a click on one
--   calls this; opts.linkTip(link) -> title, sentence for its hover tooltip.
local function makeText(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.text = Style.Text(b, Parts.TEXT, "LEFT")
    b.text:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.text:SetWordWrap(true)
    b.text:SetSpacing(3)
    b:SetScript("OnHyperlinkClick", function(self, link, text, button)
        local fn = self.opts and self.opts.onLink
        if not fn then return end
        sound("click")
        DUI.SafeCall(fn, link, text, button)
    end)
    b:SetScript("OnHyperlinkEnter", function(self, link)
        local tip = self.opts and self.opts.linkTip
        if tip then DUI.Widgets.Tooltip(self, tip(link)) end
    end)
    b:SetScript("OnHyperlinkLeave", function() DUI.Widgets.HideTooltip() end)
    return b
end

function Stack:Text(text, opts)
    opts = opts or {}
    local b = take(self, "text", makeText)
    -- The piece is reused for other texts, so links are switched each time.
    b.opts = opts
    b:SetHyperlinksEnabled(opts.onLink ~= nil)
    Style.SetTextSize(b.text, opts.size or Parts.TEXT)
    b.text:SetSpacing(opts.spacing or 3)
    local c = opts.color or Parts.SAY
    DUI.Palette.Paint(b.text, "SetTextColor", c, 1)
    b.text:SetWidth(self:Width())
    b.text:SetText(text or "")
    local h = b.text:GetStringHeight()
    if type(h) ~= "number" or h <= 0 then h = (opts.size or Parts.TEXT) + 4 end
    b.stackKey = "text:" .. (text or "")
    return put(self, b, math.ceil(h), opts.gap)
end

-- A slanted tag on its own line (a dungeon quest's, under its title).
local function makeTag(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.tag = DUI.Widgets.Tag(b)
    b.tag:SetPoint("LEFT", b, "LEFT", 0, 0)
    return b
end

function Stack:Tag(text, color, gap)
    local b = take(self, "tag", makeTag)
    b.tag.Set(text, color)
    b.stackKey = "tag:" .. (text or "")
    return put(self, b, DUI.Widgets.TAG_H, gap)
end

-- A small spaced header with a faint line under it.
local function makeSection(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.text = Style.Text(b, Parts.HEAD, "LEFT")
    b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 4)
    b.text:SetWordWrap(false)
    b.line = tex(b, "ARTWORK", { 1, 1, 1, 0.06 })
    b.line:SetHeight(1)
    b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    b.value = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.value:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 4)
    b.value:SetWordWrap(false)
    b.action = DUI.Widgets.Link(b, Style.SIZE.small)
    b.action:SetPoint("BOTTOMRIGHT", b.value, "BOTTOMLEFT", -10, -4)
    b.action:SetScript("OnClick", function(self)
        local fn = b.opts and b.opts.action and b.opts.action.onClick
        if fn then fn(self) end
    end)
    b.isSection = true
    popped[b] = true
    return b
end

-- opts.value: right-aligned text such as a total (INK.LABEL unless it has
--   its own color codes).
-- opts.action: { text, onClick } shown as a link left of the value.
-- opts.lit: draw the label in INK.VALUE instead of the accent.
-- opts.size: the label's text size (Parts.HEAD).
function Stack:Section(label, opts)
    opts = opts or {}
    local b = take(self, "section", makeSection)
    b.opts = opts
    local size = opts.size or Parts.HEAD
    Style.SetTextSize(b.text, size)
    b.text:SetText(DUI.Style.Upper(label or ""))
    if opts.lit then Style.InkText(b.text, "VALUE") else Style.InkText(b.text, "pop") end
    b.value:SetText(opts.value or "")
    Style.InkText(b.value, "LABEL")
    b.value:SetShown(opts.value ~= nil)
    if opts.action then
        b.action.SetLabel(opts.action.text)
        b.action:ClearAllPoints()
        if opts.value then b.action:SetPoint("BOTTOMRIGHT", b.value, "BOTTOMLEFT", -10, -4)
        else b.action:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0) end
    end
    b.action:SetShown(opts.action ~= nil)
    -- A long label stops short of the link and the value instead of running under them.
    b.text:ClearAllPoints()
    b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 4)
    if opts.action then b.text:SetPoint("BOTTOMRIGHT", b.action, "BOTTOMLEFT", -8, 4)
    elseif opts.value then b.text:SetPoint("BOTTOMRIGHT", b.value, "BOTTOMLEFT", -8, 0)
    else b.text:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 4) end
    b.stackKey = "section:" .. (label or "")
    return put(self, b, math.max(22, size + 10), 12)
end

-- ---------------------------------------------------------------------
-- Rows: icon, one line of text and an optional key hint
-- ---------------------------------------------------------------------

local function makeRow(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.hi = tex(b, "BACKGROUND", Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(Parts.ICON, Parts.ICON)
    -- Tree node open/closed marker (spec.chevron).
    b.chevron = b:CreateTexture(nil, "ARTWORK")
    b.chevron:SetTexture(DUI.MEDIA .. "ui-chevron.png")
    b.chevron:SetSize(Parts.CHEVRON, Parts.CHEVRON)
    b.chevron:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.chevron:Hide()
    b.text = Style.Text(b, Parts.TEXT, "LEFT")
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 10, 0)
    b.text:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.text:SetWordWrap(false)
    b.key = Style.Text(b, Style.SIZE.tiny, "CENTER")
    b.key:SetPoint("CENTER", b, "LEFT", 6 + Parts.KEY / 2, 0)
    b.keyBox = tex(b, "BORDER", { 1, 1, 1, 0.08 })
    b.keyBox:SetPoint("TOPLEFT", b.key, "TOPLEFT", -4, 3)
    b.keyBox:SetPoint("BOTTOMRIGHT", b.key, "BOTTOMRIGHT", 4, -3)
    local function lit(on)
        Parts.Light(b.hi, on or b.picked == true)
        Style.InkText(b.key, "pop", on and 1 or 0.75)
    end
    b.Lit = lit
    popped[b] = true
    b:SetScript("OnEnter", function(self)
        lit(true)
        if self.spec and self.spec.onEnter then self.spec.onEnter(self) end
    end)
    b:SetScript("OnLeave", function(self)
        lit(false)
        if self.spec and self.spec.onLeave then self.spec.onLeave(self) end
    end)
    b:SetScript("OnMouseDown", function(self) self.text:SetPoint("LEFT", self.icon, "RIGHT", 10, -1) end)
    b:SetScript("OnMouseUp", function(self) self.text:SetPoint("LEFT", self.icon, "RIGHT", 10, 0) end)
    -- Right-click only calls spec.onRightClick, never onClick.
    b:SetScript("OnClick", function(self, button)
        local spec = self.spec
        if not spec then return end
        local fn = button == "RightButton" and spec.onRightClick or (button ~= "RightButton" and spec.onClick)
        if fn then
            sound("click", spec.sound)
            fn(self)
        end
    end)
    return b
end

-- The key hint comes before the icon. key = "" reserves the space without
-- a box, so rows past 9 line up with the numbered ones.
Parts.KEY = 16
Parts.INDENT = 12     -- px per tree level (spec.depth)
Parts.CHEVRON = 10

-- The chevron art points down (open); rotate it to point right when closed.
-- A row already showing animates the turn, a fresh one snaps.
local function paintChevron(b, state)
    local c = b.chevron
    if state ~= "open" and state ~= "closed" then
        c:Hide()
        b.chevronAt = nil
        return
    end
    local to = state == "open" and 0 or (math.pi / 2)
    local L = Style.INK.LABEL
    DUI.Palette.Paint(c, "SetVertexColor", L, 1)
    local M = DUI.Motion
    local from = c:IsShown() and b.chevronAt or nil
    c:Show()
    b.chevronKey = b.chevronKey or {}
    b.chevronAt = to
    if M and from and from ~= to then
        M.Tween(b.chevronKey, from, to, M.FAST, function(a) c:SetRotation(a) end)
    else
        if M then M.Tween(b.chevronKey, to, to, 0) end
        c:SetRotation(to)
    end
end

-- spec: text, color, icon (file or id), atlas, iconColor (tint for white art),
-- key ("1"), dim, onClick, onRightClick, onEnter, onLeave, depth (tree level),
-- chevron ("open" or "closed" for tree nodes), id (stable key for Stack:Ease),
-- sound (the game's kit for the click under the game's sounds; false = none).
function Stack:Row(spec)
    local b = take(self, "row", makeRow)
    b.spec = spec
    b.text:SetText(spec.text or "")
    local c = spec.color or Style.INK.TEXT
    DUI.Palette.Paint(b.text, "SetTextColor", c, 1)
    if spec.atlas and b.icon.SetAtlas then b.icon:SetAtlas(spec.atlas)
    else b.icon:SetTexture(spec.icon or nil) end
    local ic = spec.iconColor or { 1, 1, 1 }
    DUI.Palette.Paint(b.icon, "SetVertexColor", ic, 1)
    b.icon:SetShown(spec.icon ~= nil or spec.atlas ~= nil)
    local shown = spec.key ~= nil and spec.key ~= ""
    b.key:SetText(spec.key or "")
    b.key:SetShown(shown)
    b.keyBox:SetShown(shown)
    b.icon:ClearAllPoints()
    b.icon:SetPoint("LEFT", b, "LEFT", (spec.key ~= nil and 6 + Parts.KEY + 8 or 6) + (spec.depth or 0) * Parts.INDENT, 0)
    paintChevron(b, spec.chevron)
    local right = b.chevron:IsShown() and -(Parts.CHEVRON + 14) or -8
    -- spec.tag = { text, color }: a slanted tag at the row's end (a dungeon quest).
    if spec.tag then
        if not b.tag then b.tag = DUI.Widgets.Tag(b) end
        b.tag.Set(spec.tag.text, spec.tag.color)
        b.tag:ClearAllPoints()
        b.tag:SetPoint("RIGHT", b, "RIGHT", right, 0)
        b.tag:Show()
        right = right - b.tag:GetWidth() - 8
    elseif b.tag then
        b.tag:Hide()
    end
    b.text:SetPoint("RIGHT", b, "RIGHT", right, 0)
    b:SetAlpha(1)
    b.dim = spec.dim
    b.Lit(false)
    b.stackKey = spec.id
    return put(self, b, Parts.ROW, 2)
end

-- ---------------------------------------------------------------------
-- Lines: full-width row with icon, name, sub line and a value on the right
-- (a cost, a count). A dim line is not available yet: dimmed text, icon in
-- full color, not clickable.
-- ---------------------------------------------------------------------

Parts.LINE = 36
Parts.LINE_ICON = 28
-- Space between a line's name and its sub. The pair is this tall, centered
-- on the row, so the selection wash has the same padding above and below.
Parts.LINE_GAP = 3
Parts.LINE_SUB = Parts.SMALL
Parts.LATER = Style.INK.OFF   -- name color of a dim line
Parts.PICK_EDGE = 2           -- the picked line's accent edge

-- Who a pooled line is, for Parts.PickWash: its id, else its words; a table row its data.
local function lineKey(b)
    local spec = b.lineSpec
    if spec then
        if spec.id ~= nil then return spec.id end
        return spec.text
    end
    return b.data or b
end

local function makeLine(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.hi = tex(b, "BACKGROUND", Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.pick = tex(b, "BORDER", Parts.PICKED)
    b.pick:SetAllPoints(b)
    b.pick:Hide()
    -- The picked line's accent edge rides the wash, so it travels with it.
    b.pickEdge = tex(b, "BORDER")
    b.pickEdge:SetDrawLayer("BORDER", 1)
    b.pickEdge:SetWidth(Parts.PICK_EDGE)
    b.pickEdge:SetPoint("TOPLEFT", b.pick, "TOPLEFT", 0, 0)
    b.pickEdge:SetPoint("BOTTOMLEFT", b.pick, "BOTTOMLEFT", 0, 0)
    b.pickEdge:Hide()
    b.edge = tex(b, "ARTWORK", { Style.Warm(0.23, 0.23, 0.26, 1) })
    b.edge:SetSize(Parts.LINE_ICON + 2, Parts.LINE_ICON + 2)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetPoint("TOPLEFT", b.edge, "TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", b.edge, "BOTTOMRIGHT", -1, 1)
    Style.CropIcon(b.icon)
    b.value = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.value:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    -- Name and sub as one block, centered on the icon. Pinning the name to
    -- the icon's top left the sub sitting on the bottom edge of the wash.
    b.block = CreateFrame("Frame", nil, b)
    b.block:SetHeight(Parts.TEXT + Parts.LINE_GAP + Parts.LINE_SUB)
    b.name = Style.Text(b.block, Style.SIZE.body, "LEFT")
    b.name:SetPoint("TOPLEFT", b.block, "TOPLEFT", 0, 0)
    b.name:SetPoint("TOPRIGHT", b.block, "TOPRIGHT", 0, 0)
    b.name:SetWordWrap(false)
    b.sub = Style.Text(b.block, Parts.LINE_SUB, "LEFT")
    b.sub:SetPoint("BOTTOMLEFT", b.block, "BOTTOMLEFT", 0, 0)
    b.sub:SetPoint("BOTTOMRIGHT", b.block, "BOTTOMRIGHT", 0, 0)
    b.sub:SetWordWrap(false)
    -- A second value, on the sub's row (spec.subValue).
    b.subValue = Style.Text(b.block, Parts.LINE_SUB, "RIGHT")
    b.subValue:SetPoint("BOTTOMRIGHT", b.block, "BOTTOMRIGHT", 0, 0)
    -- Key hint, same as a Row's.
    b.key = Style.Text(b, Style.SIZE.tiny, "CENTER")
    b.key:SetPoint("CENTER", b, "LEFT", 6 + Parts.KEY / 2, 0)
    b.keyBox = tex(b, "BORDER", { 1, 1, 1, 0.08 })
    b.keyBox:SetPoint("TOPLEFT", b.key, "TOPLEFT", -4, 3)
    b.keyBox:SetPoint("BOTTOMRIGHT", b.key, "BOTTOMRIGHT", 4, -3)
    b.Lit = function(on) Style.InkText(b.key, "pop", on and 1 or 0.75) end
    popped[b] = true
    -- For Parts.Shine.
    b.shine = b:CreateTexture(nil, "OVERLAY", nil, 7)
    b.shine:SetTexture(Parts.WHITE)
    b.shine:SetBlendMode("ADD")
    b.shine:SetHeight(Parts.LINE)
    b.shine:Hide()
    b:SetScript("OnEnter", function(self)
        if not (self.lineSpec and self.lineSpec.dim) then
            Parts.Light(self.hi, true)
            self.Lit(true)
        end
        if self.lineSpec and self.lineSpec.tooltip then Parts.ItemTip(self.lineSpec.tooltip)(self) end
    end)
    b:SetScript("OnLeave", function(self)
        Parts.Light(self.hi, false)
        self.Lit(false)
        self.UpdateTooltip = nil
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        if self.lineSpec and self.lineSpec.leave then self.lineSpec.leave(self) end
    end)
    -- Right-click only calls spec.onRightClick, like a Row.
    b:SetScript("OnClick", function(self, button)
        local spec = self.lineSpec
        if not spec then return end
        if spec.link and button ~= "RightButton" and Parts.ItemClick(spec.link, spec.location) then return end
        if spec.dim then return end
        local fn = button == "RightButton" and spec.onRightClick or (button ~= "RightButton" and spec.onClick)
        if fn then
            sound("click")
            fn(self)
        end
    end)
    return b
end

-- A round icon (a club's avatar, a person): masked to a circle with a thin dark
-- ring, uncropped, in place of the square frame.
Parts.DOT = 8   -- an unread mark on a round icon
local function roundIcon(b, on)
    if (b.isRound == true) == on then return end
    b.isRound = on
    if on and not b.roundMask then
        b.roundMask = b:CreateMaskTexture()
        b.roundMask:SetTexture(Win.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        b.roundMask:SetAllPoints(b.icon)
        b.ring = b:CreateTexture(nil, "OVERLAY", nil, 1)
        b.ring:SetTexture(DUI.MEDIA .. "portrait-rim.png")
        b.ring:SetPoint("TOPLEFT", b.icon, "TOPLEFT", -1, 1)
        b.ring:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 1, -1)
        b.ring:SetVertexColor(0, 0, 0, 0.6)
    end
    if on then
        b.icon:AddMaskTexture(b.roundMask)
        b.icon:SetTexCoord(0, 1, 0, 1)
    elseif b.roundMask then
        b.icon:RemoveMaskTexture(b.roundMask)
        Style.CropIcon(b.icon)
    end
    if b.ring then b.ring:SetShown(on) end
    b.edge:SetAlpha(on and 0 or 1)
end

-- The unread mark: an accent dot at the round icon's top right, ringed in the
-- list's own dark so it reads apart from the icon.
local function dotOf(b)
    if b.dot then return b.dot end
    local back = b:CreateTexture(nil, "OVERLAY", nil, 2)
    back:SetTexture(DUI.MEDIA .. "shape-circle.png")
    back:SetSize(Parts.DOT + 4, Parts.DOT + 4)
    back:SetVertexColor(Style.Warm(0.106, 0.106, 0.122, 1))
    local d = b:CreateTexture(nil, "OVERLAY", nil, 3)
    d:SetTexture(DUI.MEDIA .. "shape-circle.png")
    d:SetSize(Parts.DOT, Parts.DOT)
    d:SetPoint("TOPRIGHT", b.icon, "TOPRIGHT", 0, 1)
    back:SetPoint("CENTER", d, "CENTER", 0, 0)
    d.back = back
    b.dot = d
    return d
end

-- spec: icon (file or id), text, color, sub, subColor, value, valueColor, subValue
-- and subValueColor (right of the sub, with the value moved up to the name), dim,
-- picked, key (as for a Row), onClick(b), onRightClick(b), tooltip(b), leave(b),
-- link() for item modifier clicks (Parts.ItemClick), location() for an item the
-- player owns (its ItemLocation: Ctrl then tries on its own look), id.
-- A card of a side column: h (height, default Parts.LINE), gap (px above, default
-- 2), small (name small, sub tiny), round (a round icon), dot (true or false: the
-- unread mark), paint(icon, b) (draws the icon itself, in place of spec.icon).
function Stack:Line(spec)
    local b = take(self, "line", makeLine)
    b.lineSpec = spec
    b.stackKey = spec.id   -- stable key for Stack:Ease
    roundIcon(b, spec.round == true)
    if spec.paint then spec.paint(b.icon, b) else b.icon:SetTexture(spec.icon or nil) end
    if spec.dot ~= nil or b.dot then
        local d = dotOf(b)
        d:SetShown(spec.dot == true)
        d.back:SetShown(spec.dot == true)
        if spec.dot then Style.PaintAccent(d, 1) end
    end
    Style.SetTextSize(b.name, spec.small and Style.SIZE.small or Style.SIZE.body)
    Style.SetTextSize(b.sub, spec.small and Style.SIZE.tiny or Parts.LINE_SUB)
    local dim = spec.dim == true
    local keyed = spec.key ~= nil and spec.key ~= ""
    b.key:SetText(spec.key or "")
    b.key:SetShown(keyed)
    b.keyBox:SetShown(keyed)
    b.Lit(b:IsMouseOver() == true)
    b.edge:ClearAllPoints()
    b.edge:SetPoint("LEFT", b, "LEFT", spec.key ~= nil and 6 + Parts.KEY + 8 or 4, 0)
    local pair = spec.sub ~= nil and spec.sub ~= ""
    -- With a sub value the value moves up to the name's row and each text ends at the
    -- value on its own row, so the name doesn't give up the sub value's width too.
    local stacked = pair and spec.subValue ~= nil and spec.subValue ~= ""
    b.block:ClearAllPoints()
    b.block:SetPoint("LEFT", b.edge, "RIGHT", 10, 0)
    b.value:ClearAllPoints()
    if stacked then
        b.block:SetPoint("RIGHT", b, "RIGHT", -8, 0)
        b.value:SetPoint("TOPRIGHT", b.block, "TOPRIGHT", 0, 0)
    else
        b.value:SetPoint("RIGHT", b, "RIGHT", -8, 0)
        b.block:SetPoint("RIGHT", b.value, "LEFT", -10, 0)
    end
    local nameH = spec.small and Style.SIZE.small or Parts.TEXT
    b.block:SetHeight(pair and (nameH + Parts.LINE_GAP + (spec.small and Style.SIZE.tiny or Parts.LINE_SUB)) or nameH)
    b.name:ClearAllPoints()
    b.name:SetPoint("TOPLEFT", b.block, "TOPLEFT", 0, 0)
    if stacked then b.name:SetPoint("TOPRIGHT", b.value, "TOPLEFT", -10, 0)
    else b.name:SetPoint("TOPRIGHT", b.block, "TOPRIGHT", 0, 0) end
    local who = lineKey(b)
    Parts.Count(b.subValue, stacked and spec.subValue or "", who)
    b.subValue:SetShown(stacked)
    local svc = spec.subValueColor or Style.INK.LABEL
    DUI.Palette.Paint(b.subValue, "SetTextColor", svc, 1)
    -- A list can narrow the sub (Craft's skill-up chance); a reused frame starts
    -- from the block's full width again.
    b.sub:ClearAllPoints()
    b.sub:SetPoint("BOTTOMLEFT", b.block, "BOTTOMLEFT", 0, 0)
    if stacked then b.sub:SetPoint("BOTTOMRIGHT", b.subValue, "BOTTOMLEFT", -10, 0)
    else b.sub:SetPoint("BOTTOMRIGHT", b.block, "BOTTOMRIGHT", 0, 0) end
    local c = spec.color or (dim and Parts.LATER) or Style.INK.VALUE
    b.name:SetText(spec.text or "")
    DUI.Palette.Paint(b.name, "SetTextColor", c, 1)
    Parts.Count(b.sub, spec.sub, who)   -- a reagent's "2 / 5" rolls, words are written
    local sc = spec.subColor or Style.INK.LABEL
    DUI.Palette.Paint(b.sub, "SetTextColor", sc, 1)
    Parts.Count(b.value, spec.value, who)   -- a count of the same line rolls (recipes you can make, unread)
    local vc = spec.valueColor or (dim and Parts.FAINT) or Style.INK.VALUE
    DUI.Palette.Paint(b.value, "SetTextColor", vc, 1)
    Parts.Light(b.hi, not dim and b:IsMouseOver() == true, true)
    b.shine:Hide()
    b:SetAlpha(1)
    put(self, b, spec.h or Parts.LINE, spec.gap or 2)
    -- After it is placed: a pick that moved here travels from where the old one was.
    Parts.PickLine(b, spec.picked == true)
    return b
end

-- Where a frame sits inside its parent, in the parent's units (top, bottom, left,
-- right off the parent's top left), or nil when the client hasn't laid it out.
local function rectIn(b, parent)
    if type(b.GetTop) ~= "function" or type(parent.GetTop) ~= "function" then return end
    local t, bo, l, r = b:GetTop(), b:GetBottom(), b:GetLeft(), b:GetRight()
    local pt, pl = parent:GetTop(), parent:GetLeft()
    for _, v in ipairs({ t or false, bo or false, l or false, r or false, pt or false, pl or false }) do
        if type(v) ~= "number" or DUI.IsSecret(v) then return end
    end
    return t - pt, bo - pt, l - pl, r - pl
end

-- How soon after the old pick went a new one still travels from its spot:
-- callers unpick the old row and pick the new one in the same moment, in either order.
Parts.PICK_CARRY = 0.12

-- The last pick under each parent, kept here rather than on the parent: tabs
-- restyled on the game's own windows share this, and nothing is written on a
-- game frame.
local pickMem = setmetatable({}, { __mode = "k" })
function Parts.PickMemory(parent) return pickMem[parent] end

-- The one place a picked wash shows or hides. b is the row (or tile), tex its
-- wash, key who the row is (the same thing picked again after a refill rides its
-- row instead of traveling). The parent remembers the last pick and where it
-- was, so a pick of another row stretches the wash there from the old spot
-- (Motion.Stretch). A hidden list, a first pick or a pick long after the last
-- one went shows at once. still: shown or hidden in place and not remembered (a
-- list where several rows are picked at once). home: where tex rests when it
-- isn't the whole row (a tab's underline), b's parent still says which picks
-- belong together.
function Parts.PickWash(b, tex, on, key, still, home)
    local M = DUI.Motion
    if still and on then
        -- Already shown (maybe still traveling here as the list's own pick): leave it be.
        if not tex:IsShown() then M.StretchLand(tex); tex:Show() end
        return
    end
    local parent = b:GetParent()
    local mem = parent and pickMem[parent]
    local now = type(GetTime) == "function" and GetTime() or 0
    home = home or b
    if not on then
        if mem and mem.tex == tex then
            -- Keep where it is drawn now, so a pick in the same moment carries on from there.
            local dt, db, dl, dr = M.Stretching(tex)
            if dt and mem.rect then
                local r = mem.rect
                mem.rect = { r[1] + dt, r[2] + db, r[3] + dl, r[4] + dr }
            end
            mem.tex, mem.offAt = nil, now
        end
        M.StretchLand(tex)
        tex:Hide()
        return
    end
    if not parent then tex:Show(); return end
    if not mem then mem = {}; pickMem[parent] = mem end
    local t, bo, l, r = rectIn(home, parent)
    local from
    if t and mem.rect and mem.key ~= nil and mem.key ~= key and parent:IsVisible() then
        local old = mem.tex
        if old and old:IsShown() then
            local dt, db, dl, dr = M.Stretching(old)
            local o = mem.rect
            from = dt and { o[1] + dt, o[2] + db, o[3] + dl, o[4] + dr } or o
        elseif mem.offAt and now - mem.offAt <= Parts.PICK_CARRY then
            from = mem.rect
        end
    elseif mem.key == key and mem.tex == tex and tex:IsShown() then
        -- Already picked here: keep any stretch going, only note where the row is now.
        if t then mem.rect = { t, bo, l, r } end
        return
    end
    mem.key, mem.tex, mem.offAt = key, tex, nil
    mem.rect = t and { t, bo, l, r } or nil
    tex:Show()
    if from then
        M.Stretch(tex, home, from[1] - t, from[2] - bo, from[3] - l, from[4] - r)
    else
        M.StretchLand(tex)
    end
end

-- Looks like a count: digits with their separators ("4/10", "12 / 28", "45%",
-- "1,204"), color codes allowed, no words.
local function countLike(s)
    if type(s) ~= "string" or DUI.IsSecret(s) then return false end
    local plain = string.gsub(string.gsub(s, "|c%x%x%x%x%x%x%x%x", ""), "|r", "")
    return string.find(plain, "%d") ~= nil and string.find(plain, "^[%d%s/%%%.,:%+%-%(%)]+$") ~= nil
end

-- A count in a list: it rolls to its new number when it was a count of the same
-- thing before (who), else it is written at once. Words are always written at once.
function Parts.Count(fs, text, who)
    local M = DUI.Motion
    if type(text) == "nil" then text = "" end
    local old = fs:GetText()
    if countLike(text) and countLike(old) then return M.Roll(fs, text, nil, who) end
    M.RollLand(fs)
    fs.__duiRollWho = who
    fs:SetText(text)
    return false
end

-- Selected line, with the same accent wash as a selected tile and a 2 px accent
-- edge down its left side. still: one of several picked at once, never traveling.
function Parts.PickLine(b, on, still)
    if b.lineSpec then b.lineSpec.picked = on end
    if on then Style.PaintAccent(b.pick, 0.16) end
    if b.pickEdge then
        if on then Style.PaintAccent(b.pickEdge, 1, "VERTICAL") end
        b.pickEdge:SetShown(on)
    end
    Parts.PickWash(b, b.pick, on, lineKey(b), still)
end

-- A warm light sweeps across the line once, e.g. after learning or buying.
Parts.SHINE = { 1, 0.9, 0.7 }
function Parts.Shine(b)
    if not (b and b.shine and DUI.Motion) then return end
    DUI.Motion.Sweep(b.shine, b, { width = 90, dur = 0.42, alpha = 0.32, color = Parts.SHINE, key = b.shine })
end

-- ---------------------------------------------------------------------
-- Item tiles: two per line, outlined in the item's quality color
-- ---------------------------------------------------------------------

-- Builds an item icon with a quality outline on b (b.edge, b.well, b.icon).
-- The caller anchors b.edge. size is the icon size; the outline adds 2 px.
function Parts.ItemIcon(b, size)
    b.iconSize = size
    b.edge = tex(b, "ARTWORK")
    b.edge:SetSize(size + 2, size + 2)
    -- Dark fill inside the outline. Makes it read as a 1 px ring, and an
    -- icon that hasn't loaded yet shows dark instead of a solid quality color.
    b.well = tex(b, "ARTWORK", { 0, 0, 0, 1 })
    b.well:SetDrawLayer("ARTWORK", 1)
    b.well:SetPoint("TOPLEFT", b.edge, "TOPLEFT", 1, -1)
    b.well:SetPoint("BOTTOMRIGHT", b.edge, "BOTTOMRIGHT", -1, 1)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetAllPoints(b.well)
    Style.CropIcon(b.icon)
    -- The game snaps each texture to the pixel grid on its own. On a tile that
    -- sits on a half pixel, the outline, the fill and the icon could each round
    -- their own way, and the icon, drawn on top, covered one side of the ring.
    -- All three unsnapped, the icon lands exactly on the fill and the one pixel
    -- between fill and outline always shows.
    for _, t in ipairs({ b.edge, b.well, b.icon }) do
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    end
    return b
end

-- Makes the ring one real screen pixel, not one UI unit: below a UI scale of 1
-- a unit is less than a pixel, and a side of the ring would round away.
-- Item tiles call it on each fill, as the window's scale can change.
function Parts.FitItemIcon(b)
    local Pixel = DUI.Pixel
    local px = Pixel and Pixel.Px(b, 1) or 1
    local side = (Pixel and Pixel.Snap(b, b.iconSize) or b.iconSize) + 2 * px
    b.edge:SetSize(side, side)
    b.well:ClearAllPoints()
    b.well:SetPoint("TOPLEFT", b.edge, "TOPLEFT", px, -px)
    b.well:SetPoint("BOTTOMRIGHT", b.edge, "BOTTOMRIGHT", -px, px)
end

-- Sets the icon and its quality outline. If the quality isn't known yet
-- (item not cached), uses a faint outline rather than guessing white.
-- Returns the quality color.
function Parts.SetItemIcon(b, texture, quality)
    b.icon:SetTexture(texture)
    local r, g, bl = Parts.QualityColor(quality)
    if type(quality) == "number" then b.edge:SetVertexColor(r, g, bl, 1)
    else DUI.Palette.Paint(b.edge, "SetVertexColor", Parts.FAINT, 1) end
    return r, g, bl
end

function Parts.QualityColor(q)
    if type(q) ~= "number" then return 1, 1, 1 end
    if C_Item and type(C_Item.GetItemQualityColor) == "function" then
        local ok, r, g, b = pcall(C_Item.GetItemQualityColor, q)
        if ok and type(r) == "number" then return r, g, b end
    end
    local c = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function makeTile(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.bg = tex(b, "BACKGROUND", { 1, 1, 1, 0.03 })
    b.bg:SetAllPoints(b)
    b.pick = tex(b, "BORDER", Parts.PICKED)
    b.pick:SetAllPoints(b)
    b.pick:Hide()
    Parts.ItemIcon(b, Parts.ITEM_ICON)
    b.edge:SetPoint("LEFT", b, "LEFT", 4, 0)
    b.count = Style.Text(b, Style.SIZE.tiny, "RIGHT")
    b.count:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", -1, 2)
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("TOPLEFT", b.edge, "TOPRIGHT", 8, -3)
    b.name:SetPoint("RIGHT", b, "RIGHT", -6, 0)
    b.name:SetWordWrap(false)
    b.sub = Style.Text(b, Parts.SMALL, "LEFT")
    b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
    b.sub:SetPoint("RIGHT", b, "RIGHT", -6, 0)
    b.sub:SetWordWrap(false)
    DUI.Palette.Paint(b.sub, "SetTextColor", Parts.DIM, 1)
    b.mark = b:CreateTexture(nil, "OVERLAY")
    b.mark:SetSize(Parts.ITEM_MARK, Parts.ITEM_MARK)
    b.mark:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.mark:Hide()
    -- The game's "starts a quest" mark over the icon (ItemButton's IconQuestTexture).
    b.quest = b:CreateTexture(nil, "OVERLAY", nil, 2)
    b.quest:SetAllPoints(b.well)
    b.quest:SetTexture(TEXTURE_ITEM_QUEST_BANG or Parts.QUEST_BANG)
    b.quest:Hide()
    b:SetScript("OnEnter", function(self)
        self.bg:SetVertexColor(1, 1, 1, 0.07)
        if self.spec and self.spec.tooltip then Parts.ItemTip(self.spec.tooltip, self.spec.compare == "always")(self) end
    end)
    b:SetScript("OnLeave", function(self)
        self.bg:SetVertexColor(1, 1, 1, 0.03)
        self.UpdateTooltip = nil
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        if self.spec and self.spec.leave then self.spec.leave(self) end
    end)
    b:SetScript("OnClick", function(self, button)
        local spec = self.spec
        if not spec then return end
        -- Modifier clicks (link, dressing room) take priority.
        if spec.link and Parts.ItemClick(spec.link) then return end
        if spec.onClick then sound("click"); spec.onClick(self, button) end
    end)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self) if self.spec and self.spec.onDrag then self.spec.onDrag(self) end end)
    -- A fast second click arrives here instead of OnClick. Without an
    -- onDouble handler, treat it as a normal click (fast buying at a vendor).
    b:SetScript("OnDoubleClick", function(self, button)
        local spec = self.spec
        if spec and spec.onDouble then return spec.onDouble(self) end
        local click = self:GetScript("OnClick")
        if click then click(self, button) end
    end)
    -- Drop target, e.g. the mailbox's empty attachment slot.
    b:SetScript("OnReceiveDrag", function(self) if self.spec and self.spec.onReceive then self.spec.onReceive(self) end end)
    return b
end

-- A soft light behind a tile's icon in the accent, for an item worth a second look
-- (a vendor's limited stock). Made the first time a tile needs it.
Parts.ITEM_GLOW = DUI.MEDIA .. "glow.png"
Parts.ITEM_GLOW_REACH = 0.75   -- how far it spreads past the icon, as a share of its size
Parts.ITEM_GLOW_ALPHA = 1
function Parts.PaintItemGlow(b, on)
    if not (on or b.glow) then return end
    local g = b.glow
    if not g then
        g = b:CreateTexture(nil, "BORDER", nil, 1)
        g:SetTexture(Parts.ITEM_GLOW)
        g:SetBlendMode("ADD")
        g:Hide()
        b.glow = g
    end
    if on then
        local d = (b.iconSize or Parts.ITEM_ICON) * Parts.ITEM_GLOW_REACH
        g:ClearAllPoints()
        g:SetPoint("TOPLEFT", b.edge, "TOPLEFT", -d, d)
        g:SetPoint("BOTTOMRIGHT", b.edge, "BOTTOMRIGHT", d, -d)
        Style.PaintAccent(g, Parts.ITEM_GLOW_ALPHA)
    end
    -- Fades in; gone at once when the tile is reused for an item without one.
    DUI.Widgets.EaseShown(g, on, not on)
end

-- A picked tile. still: shown in place, never traveling (the vendor's buy glow).
function Parts.PaintPick(b, on, pop, still)
    b.picked = on
    if on then Style.PaintAccent(b.pick, 0.16) end
    Parts.PickWash(b, b.pick, on, b.spec or b, still)
    if on and pop and DUI.Motion then DUI.Motion.Pop(b.edge, 0.9); DUI.Motion.Pop(b.well, 0.9) end
end

-- Each item: name, texture, count, quality, sub, subColor, nameColor, tint,
-- mark (small texture at the right end), quest (the game's "starts a quest" mark),
-- glow (a soft accent light behind the icon),
-- picked, tooltip(b), compare ("always": no Shift needed), leave(b), link(),
-- onClick(b, button), onDouble, onDrag, onReceive.
-- opts.size: the names' text size. Larger than usual, each tile takes a whole
-- line, since two beside each other would cut most names.
function Stack:Items(items, opts)
    local w = self:Width()
    local size = opts and opts.size or Style.SIZE.body
    local cols = size > Style.SIZE.body and 1 or 2
    local half = cols == 1 and w or math.floor((w - Parts.GAP) / 2)
    local tiles = {}
    for i, it in ipairs(items) do
        local b = take(self, "tile", makeTile)
        b.spec = it
        Parts.FitItemIcon(b)
        local r, g, bl = Parts.SetItemIcon(b, it.texture, it.quality)
        Style.SetTextSize(b.name, size)
        b.name:SetText(it.name or "")
        local nc = it.nameColor   -- defaults to the quality color
        if nc then DUI.Palette.Paint(b.name, "SetTextColor", nc, 1) else b.name:SetTextColor(r, g, bl) end
        b.sub:SetText(it.sub or "")
        local sc = it.subColor or Parts.DIM
        DUI.Palette.Paint(b.sub, "SetTextColor", sc, 1)
        local t = it.tint
        if t then DUI.Palette.Paint(b.icon, "SetVertexColor", t, 1) else b.icon:SetVertexColor(1, 1, 1) end
        b.count:SetText((it.count or 0) > 1 and tostring(it.count) or "")
        b.quest:SetShown(it.quest == true)
        Parts.PaintItemGlow(b, it.glow == true)
        Parts.PaintPick(b, it.picked == true)
        -- Text stops short of the mark. The mark fades in, but hides instantly
        -- when the tile is reused for an item without one.
        if it.mark then b.mark:SetTexture(it.mark) end
        local room = it.mark and -(Parts.ITEM_MARK + 14) or -6
        b.name:SetPoint("RIGHT", b, "RIGHT", room, 0)
        b.sub:SetPoint("RIGHT", b, "RIGHT", room, 0)
        DUI.Widgets.EaseShown(b.mark, it.mark ~= nil, not it.mark)
        if cols == 1 or i % 2 == 1 then
            self.y = self.y + (#self.pieces > 0 and Parts.GAP or 0)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self.child, "TOPLEFT", 0, -self.y)
            b.col, b.colY = 1, self.y
            self.y = self.y + Parts.ITEM
            self.pieces[#self.pieces + 1] = b
        else
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self.child, "TOPLEFT", half + Parts.GAP, -(self.y - Parts.ITEM))
            b.col, b.colY = 2, self.y - Parts.ITEM
            self.pieces[#self.pieces + 1] = b
        end
        b:SetSize(half, Parts.ITEM)
        tiles[i] = b
    end
    return tiles
end

-- A "why" card: a short explanation on a faint fill with a 2 px accent edge,
-- shown under the selected row. card:Set(text) wraps and sizes it, and it
-- fades in the first time it shows. opts.warn makes a solid warning card with
-- a WARN-colored edge, for laying over a page.
Parts.WHY_X, Parts.WHY_Y, Parts.WHY_EDGE = 10, 8, 2
function Parts.Why(parent, opts)
    local c = CreateFrame("Frame", nil, parent)
    c.warn = opts and opts.warn
    c.fill = tex(c, "BACKGROUND", c.warn and Style.BACKGROUND or { 1, 1, 1, 0.03 })
    c.fill:SetAllPoints(c)
    c.edge = tex(c, "ARTWORK")
    c.edge:SetWidth(Parts.WHY_EDGE)
    c.edge:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    c.edge:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0)
    paintWhyEdge(c)
    c.text = Style.Text(c, Style.SIZE.small, "LEFT")
    c.text:SetWordWrap(true)
    c.text:SetSpacing(2)
    c.text:SetPoint("TOPLEFT", c, "TOPLEFT", Parts.WHY_X, -Parts.WHY_Y)
    Style.InkText(c.text, "TEXT")
    whys[c] = true
    c:SetScript("OnHide", function(self) self.seen = nil end)
    function c:Set(text)
        local w = self:GetWidth()
        if type(w) ~= "number" or w <= 0 then w = 300 end
        self.text:SetWidth(math.max(1, w - 2 * Parts.WHY_X))
        self.text:SetText(text or "")
        local h = self.text:GetStringHeight()
        if type(h) ~= "number" or h <= 0 then h = Style.SIZE.small + 4 end
        self:SetHeight(math.ceil(h) + 2 * Parts.WHY_Y)
        paintWhyEdge(self)
        if not self.seen then
            self.seen = true
            DUI.Motion.Fade(self, 0, 1, DUI.Motion.NORMAL)
        end
        return self
    end
    return c
end

function Stack:Why(text)
    local c = take(self, "why", Parts.Why)
    if c.keep then c.seen = true end
    c.keep = nil
    c:SetWidth(self:Width())
    c:Set(text)
    return put(self, c, c:GetHeight(), 4)
end

-- Money and experience rewards on one line. opts.short: money you don't have
-- enough of, in red (a quest's required gold). opts.size: its text size.
function Stack:Money(copper, xp, opts)
    local bits = {}
    if type(copper) == "number" and copper > 0 and DUI.MoneyString then
        local ink = opts and opts.short and Style.INK.BAD or Style.INK.MONEY
        bits[#bits + 1] = Parts.Hex(ink) .. DUI.MoneyString(copper) .. "|r"
    end
    if type(xp) == "number" and xp > 0 then
        bits[#bits + 1] = Parts.Hex(Style.INK.VALUE) .. string.format(L["%d experience"], xp) .. "|r"
    end
    if #bits == 0 then return nil end
    return self:Text(table.concat(bits, "     "), { size = opts and opts.size or Style.SIZE.body, color = Style.INK.VALUE })
end

-- ---------------------------------------------------------------------
-- Table: a virtualized list with sortable columns (W.ColumnHead). Only the
-- visible rows have frames, pooled per kind, so thousands of rows scroll
-- as cheaply as ten.
--
--   local t = Parts.Table(page, { head = cols, onSort, rowHeight = { line = Parts.LINE, step = 26 },
--       make = { line = fn(row) }, fill = { line = fn(row, data, cols) }, onClick(row, data, i),
--       onEnter(row, data), onLeave(row, data), top, bottom })
--   t:SetRows(list, keep)   -- each { kind, ... }; keep preserves the scroll position
--
-- Row frames are Buttons with the same hover and selection look as
-- Stack:Line. make builds a frame's contents once; fill paints them for each
-- row shown (cols = the head's { [id] = { x, w } }). Kind "why" is a
-- Parts.Why card sized to data.text.
-- t:Open(i, n) grows the n rows after i in from zero height while the rows
-- below slide down; t:Close(i, n, done) reverses it. Also t:Pick(i),
-- t:Scroll(px), t.bar, t.head, and t.shown[i] (the frame showing row i).
-- ---------------------------------------------------------------------

local Table = {}
Table.__index = Table
Parts.TableClass = Table

local function makeTableRow(t, kind)
    if kind == "why" then
        local c = Parts.Why(t.view)
        c:SetClipsChildren(true)
        return c
    end
    local b = CreateFrame("Button", nil, t.view)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetClipsChildren(true)
    b.hi = tex(b, "BACKGROUND", Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.pick = tex(b, "BORDER", Parts.PICKED)
    b.pick:SetAllPoints(b)
    b.pick:Hide()
    b.shine = b:CreateTexture(nil, "OVERLAY", nil, 7)   -- Parts.Shine
    b.shine:SetTexture(Parts.WHITE)
    b.shine:SetBlendMode("ADD")
    b.shine:SetHeight(Parts.LINE)
    b.shine:Hide()
    b:SetScript("OnEnter", function(self)
        local d = self.data
        if not (d and d.dim) then Parts.Light(self.hi, true) end
        if d and t.opts.onEnter then t.tip(self) end
        if d and t.opts.link then Parts.TryOnCursor(self) end
    end)
    b:SetScript("OnLeave", function(self)
        Parts.Light(self.hi, false)
        Parts.TryOnLeave(self)
        self.UpdateTooltip = nil
        if self.data and t.opts.onLeave then t.opts.onLeave(self, self.data) end
    end)
    b:SetScript("OnClick", function(self, button)
        local d = self.data
        if d and t.opts.link and button ~= "RightButton" and Parts.ItemClick(t.opts.link(d)) then return end
        if d and not d.dim and t.opts.onClick then
            sound("click")
            t.opts.onClick(self, d, self.index, button)
        end
    end)
    -- Only rows in view have a frame, so the D-pad reaching the edge scrolls.
    b.OnSmartNavSelect = function(self) if self.index then t:PadEdge(self.index) end end
    -- The controller's Y does what a right-click would (opts.padMore(data) returns it).
    b.padMore = function(self)
        local d = self.data
        if d and not d.dim and t.opts.padMore then return t.opts.padMore(d) end
    end
    local make = t.opts.make and t.opts.make[kind]
    if make then make(b) end
    return b
end

function Parts.Table(page, opts)
    opts = opts or {}
    local t = setmetatable({ page = page, opts = opts, rows = {}, base = {}, tops = {}, grow = {},
                             pools = {}, shown = {}, at = 0, total = 0, growKey = {} }, Table)
    t.head = DUI.Widgets.ColumnHead(page, opts.head, function(id, desc)
        if opts.onSort then opts.onSort(id, desc) end
    end)
    local view = CreateFrame("Frame", nil, page)
    view:SetClipsChildren(true)
    t.view = view
    t:Place(opts.right, opts.bottom)
    t.tip = Parts.ItemTip(function(b)
        if b.data and opts.onEnter then opts.onEnter(b, b.data) end
    end)
    -- Hidden card used only to measure why-card heights at the row width.
    t.ruler = Parts.Why(view)
    t.ruler:Hide()
    t.ruler.seen = true
    t.bar = DUI.Widgets.Scroll(view, { step = Parts.WHEEL,
        read = function() return t:Range() end,
        write = function(v) t.at = v; t:Draw() end })
    view:SetScript("OnSizeChanged", function() t:Layout() end)
    return t
end

-- right: room kept free on the page's right (a card beside the list); bottom: room
-- under the list (a footer). Either can change later.
function Table:Place(right, bottom)
    self.right, self.bottom = right or 0, bottom or 12
    local page, top = self.page, -(self.opts.top or 12)
    self.head:ClearAllPoints()
    self.head:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, top)
    self.head:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Parts.EDGE - self.right, top)
    self.view:ClearAllPoints()
    self.view:SetPoint("TOPLEFT", self.head, "BOTTOMLEFT", 0, -2)
    self.view:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -Parts.EDGE - self.right, self.bottom)
end

function Table:Width()
    local w = self.view:GetWidth()
    if type(w) ~= "number" or w <= 0 then
        local pw = self.page:GetWidth()
        w = (type(pw) == "number" and pw or 0) - 2 * Parts.EDGE - (self.right or 0)
    end
    w = w + Win.GoalGrowth(self.page)
    if w <= 0 then w = 368 end
    return w
end

function Table:ViewHeight()
    local h = self.view:GetHeight()
    if type(h) ~= "number" or h <= 0 then
        local ph = self.page:GetHeight()
        -- A page not laid out yet: its window's height under the header, as
        -- Stack:Width does for the width.
        if (type(ph) ~= "number" or ph <= 0) and self.page.win then
            local wh = self.page.win:GetHeight()
            ph = type(wh) == "number" and wh > 0 and (wh - (Win.HEADER or 0)) or 0
        end
        h = (type(ph) == "number" and ph or 0) - (self.opts.top or 12) - (self.opts.bottom or 12) - DUI.Widgets.COLUMN_H - 2
    end
    return math.max(0, h)
end

-- Returns at, max, view for W.Scroll.
function Table:Range()
    local view = self:ViewHeight()
    return self.at, math.max(0, self.total - view), view
end

function Table:RowHeight(i)
    local b = self.base[i]
    if not b then return 0 end
    return b * (self.grow[i] or 1)
end

local function measure(t, i)
    local d = t.rows[i]
    local kind = d.kind or "line"
    if kind == "why" then
        t.ruler:SetWidth(t:Width())
        t.ruler:Set(d.text)
        return t.ruler:GetHeight()
    end
    local rh = t.opts.rowHeight
    return (rh and rh[kind]) or Parts.LINE
end

-- Recompute row tops from row `from` down.
local function relayout(t, from)
    from = math.max(1, from or 1)
    local y = from > 1 and (t.tops[from - 1] + t:RowHeight(from - 1)) or 0
    for i = from, #t.rows do
        t.tops[i] = y
        y = y + t:RowHeight(i)
    end
    for i = #t.rows + 1, #t.tops do t.tops[i] = nil end
    t.total = y
end

-- list: { { kind, ... } }. With keep, the scroll position and selection are
-- kept (the selection is found again by its data, since a re-sort moves it).
-- A running Open/Close is stopped and its done callback is NOT called.
function Table:SetRows(list, keep)
    local pickedData = keep and self.picked and self.rows[self.picked] or nil
    self.rows = list or {}
    self.picked = nil
    if pickedData then
        for i = 1, #self.rows do if self.rows[i] == pickedData then self.picked = i; break end end
    end
    if self.growing then self.growing = nil; DUI.Motion.Tween(self.growKey, 0, 0, 0) end
    self.base, self.grow = {}, {}
    self.gen = (self.gen or 0) + 1
    for i = 1, #self.rows do self.base[i] = measure(self, i) end
    relayout(self, 1)
    if not keep then self.bar.Stop(); self.at = 0 end
    self.cols = self.head:Layout(self:Width())
    self:Draw()
    self.bar.Update()
end

-- Called when the width changes. Re-measures columns and why cards.
function Table:Layout()
    if #self.rows == 0 then self.cols = self.head:Layout(self:Width()); return end
    for i = 1, #self.rows do
        if (self.rows[i].kind or "line") == "why" then self.base[i] = measure(self, i) end
    end
    relayout(self, 1)
    self.cols = self.head:Layout(self:Width())
    self.gen = (self.gen or 0) + 1
    self:Draw()
    self.bar.Update()
end

local function take(t, kind)
    local pool = t.pools[kind]
    if not pool then pool = { free = {}, n = 0 }; t.pools[kind] = pool end
    local b = table.remove(pool.free)
    if not b then
        b = makeTableRow(t, kind)
        b.kind = kind
        pool.n = pool.n + 1
    end
    return b
end

local function give(t, b)
    b:Hide()
    b.index, b.gen = nil, nil   -- keep b.data, Draw compares it for hover changes
    local pool = t.pools[b.kind]
    pool.free[#pool.free + 1] = b
end

-- Number of frames created for a kind. Used by tests.
function Table:Made(kind)
    local pool = self.pools[kind]
    return pool and pool.n or 0
end

-- First row whose bottom is below y. Binary search on the tops.
local function firstAt(t, y)
    local lo, hi = 1, #t.rows
    while lo < hi do
        local mid = math.floor((lo + hi + 1) / 2)
        if t.tops[mid] <= y then lo = mid else hi = mid - 1 end
    end
    -- skip rows ending above y, but keep a zero-height row at y that is growing in
    while lo <= #t.rows do
        local h = t:RowHeight(lo)
        local bottom = t.tops[lo] + h
        if bottom < y or (bottom == y and h > 0) then lo = lo + 1 else break end
    end
    return lo
end

-- Assign and place frames for visible rows and release the rest.
function Table:Draw()
    local view, n = self:ViewHeight(), #self.rows
    local max = math.max(0, self.total - view)
    if self.at > max then self.at = max end
    if self.at < 0 then self.at = 0 end
    local at = self.at
    local want = self.want or {}   -- reused so scrolling makes no garbage
    self.want = want
    for i in pairs(want) do want[i] = nil end
    if n > 0 then
        local i = firstAt(self, at)
        while i <= n and self.tops[i] < at + view do
            want[i] = true
            i = i + 1
        end
    end
    -- The rows filled this time, for plugins: only while one listens.
    local fresh = self.shelf and self.shelf.On() and {} or nil
    local moved = false
    for i, b in pairs(self.shown) do
        if not want[i] then give(self, b); self.shown[i] = nil; moved = true end
    end
    local w = self:Width()
    for i in pairs(want) do
        local d = self.rows[i]
        local b = self.shown[i]
        if b and b.kind ~= (d.kind or "line") then give(self, b); self.shown[i] = nil; b = nil; moved = true end
        if not b then
            b = take(self, d.kind or "line")
            self.shown[i] = b
        end
        local h = self:RowHeight(i)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", self.view, "TOPLEFT", 0, -(self.tops[i] - at))
        b:SetWidth(w)
        b:SetHeight(math.max(0.01, h))   -- before the pick below reads where the row is
        if b.gen ~= self.gen or b.index ~= i or b.data ~= d then
            -- The frame under a still mouse now shows a different row. The
            -- client fires no OnLeave/OnEnter for that, so fire them here to
            -- keep the tooltip in sync.
            local old = b.data
            local over = old ~= nil and old ~= d and b.kind ~= "why" and b:IsShown() and b:IsMouseOver() == true
            if over and self.opts.onLeave then self.opts.onLeave(b, old) end
            b.index, b.data, b.gen = i, d, self.gen
            if b.kind == "why" then
                b.seen = true   -- grows in via t:Open, so no fade on scroll
                b:Set(d.text)
            else
                Parts.Light(b.hi, not d.dim and b:IsMouseOver() == true, true)
                b.shine:Hide()
                Parts.PickLine(b, self.picked == i)
            end
            local fill = self.opts.fill and self.opts.fill[b.kind]
            if fill then fill(b, d, self.cols) end
            if fresh then fresh[b], moved = true, true end
            if over and self.opts.onEnter then self.tip(b) end
        end
        b:SetHeight(math.max(0.01, h))   -- again: a why card sizes itself to its words
        b:SetAlpha(self.grow[i] or 1)
        b:Show()
    end
    -- The picked row scrolled out of view: its frame went to another row, so note
    -- where the row is now for the next pick to travel from.
    local mem, p = pickMem[self.view], self.picked
    if mem and p and self.rows[p] and mem.key == self.rows[p] and not self.shown[p] then
        local top = -(self.tops[p] - at)
        mem.rect = { top, top - self:RowHeight(p), 0, w }
        mem.tex = nil
    end
    if fresh and moved then self.shelf.Tell(fresh) end
end

-- Jump to px from the top, no glide.
function Table:Scroll(px)
    self.bar.Stop()
    self.at = math.max(0, px or 0)
    self:Draw()
    self.bar.Update()
end

-- The D-pad landed on row i. Scroll so it and the rows on either side are in view,
-- then aim the D-pad at the frame now showing row i: frames are handed out by
-- position, so after a scroll another frame holds it.
function Table:PadEdge(i)
    local view = self:ViewHeight()
    local at = self.at
    local below, above = i + 1, i - 1
    if below <= #self.rows and self.tops[below] + self:RowHeight(below) > at + view then
        at = self.tops[below] + self:RowHeight(below) - view
    end
    local top = self.tops[math.max(1, above)]
    if top < at then at = top end
    if at == self.at then return end
    self:Scroll(at)
    self.bar.Wake()
    local b = self.shown[i]
    if b then DUI.Pad.Settle(b) end
end

-- The frame showing row i, or nil if it's out of view.
function Table:Row(i) return self.shown[i] end

function Table:Pick(i)
    self.picked = i
    for j, b in pairs(self.shown) do
        if b.pick then Parts.PickLine(b, j == i) end
    end
end

-- Animate rows index+1 .. index+n from `from` to `to` height (0 closed,
-- 1 full), re-laying the rows below each step. A grow already running snaps
-- to its end first. Its done runs once the new grow has started, so if that
-- done calls SetRows, the new grow ends too.
local function growRows(t, index, n, from, to, done)
    local M = DUI.Motion
    local old = t.growing
    local first, last = index + 1, math.min(#t.rows, index + n)
    local from1 = first
    if old then
        t.growing = nil
        M.Tween(t.growKey, 0, 0, 0)
        for i = old.first, old.last do t.grow[i] = old.to < 1 and old.to or nil end
        from1 = math.min(first, old.first)
    end
    local g
    if last >= first then
        g = { first = first, last = last, to = to, done = done }
        t.growing = g
        for i = first, last do t.grow[i] = from end
    end
    relayout(t, from1)
    t:Draw()
    t.bar.Update()
    if old and old.done then old.done() end
    if not g then if done then done() end; return end
    if t.growing ~= g then return end   -- old done refilled the list
    M.Tween(t.growKey, from, to, M.NORMAL, function(p)
        if t.growing ~= g then return end
        for i = first, last do t.grow[i] = p end
        relayout(t, first)
        t:Draw()
        t.bar.Update()
    end, function()
        if t.growing ~= g then return end
        t.growing = nil
        if to >= 1 then for i = first, last do t.grow[i] = nil end end
        relayout(t, first)
        t:Draw()
        if done then done() end
    end)
end

function Table:Open(index, n) growRows(self, index or 0, n or 1, 0, 1) end
function Table:Close(index, n, done) growRows(self, index or 0, n or 1, 1, 0, done) end

-- True while rows are gliding open or shut. A caller about to refill the list
-- can wait for it: SetRows during a glide snaps the rows to their end.
function Table:Growing() return self.growing ~= nil end

-- Plugins (DaylightUI.API): the item rows and tiles of a Stack or a Table, as
-- one kind of frame. of(d) says what one holds from its spec (a Table's row
-- data): unit, info, isPreview, or nil when it holds no item. refill() fills
-- the list again. From here on every fill tells by itself.
function Parts.ForPlugins(list, kind, of, refill)
    local R = DUI.APIReport
    if not R then return end
    list.shelf = R.Shelf({ kind = kind, host = list.view or list.scroll, refill = refill,
        parts = function(b) return { icon = b.icon, name = b.name } end,
        frames = function(put)
            for _, b in pairs(list.view and list.shown or list.pieces) do
                local d = b.data or b.spec or b.lineSpec
                if type(d) == "table" then
                    local unit, info, isPreview = of(d)
                    if unit ~= nil then put(b, unit, info, isPreview) end
                end
            end
        end })
end

-- ---------------------------------------------------------------------
-- Footer: buttons along the bottom, main action on the left like the game's
-- ---------------------------------------------------------------------

local Footer = {}
Footer.__index = Footer

-- opts.edge: side inset in px. opts.equal: buttons share the width evenly,
-- for narrow pages.
function Parts.Footer(page, opts)
    opts = opts or {}
    local foot = setmetatable({ buttons = {}, equal = opts.equal, live = opts.live }, Footer)
    local edge = opts.edge or Parts.EDGE
    local f = CreateFrame("Frame", nil, page)
    f:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", edge, 12)
    f:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -edge, 12)
    f:SetHeight(28)
    f.line = tex(f, "ARTWORK", { 1, 1, 1, 0.06 })
    f.line:SetHeight(1)
    f.line:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 10)
    f.line:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 10)
    foot.frame = f
    f.padFooter = foot   -- the controller's X finds the main button through it (Pad.FindParts)
    -- Sized to the room the row has, so a row that changes width (a panel
    -- beside a resized map) lays its buttons out again, or their text stays cut.
    local lastW
    f:SetScript("OnSizeChanged", function(self, w)
        if type(w) ~= "number" or w == lastW then return end
        lastW = w
        if foot.last then foot:Set(foot.last) end
    end)
    return foot
end

-- Footer buttons are plain W.Buttons, not accent colored (class colors would
-- look gaudy). The main action gets a lifted band, green text and the
-- circling glow (W.Glow), a refusal (tone = "no") red text.
Parts.YES = Style.INK.GOOD
Parts.NO = Style.INK.BAD

-- Apply a footer tone to any W.Button: "main", "no" or nil for plain. The
-- band picks up the change on the button's next repaint (SetOff, hover).
function Parts.Tone(b, tone)
    b.main = tone == "main"
    if b.SetGlow then b.SetGlow(b.main) end
    local c = (tone == "main" and Parts.YES) or (tone == "no" and Parts.NO) or DUI.Widgets.BUTTON.text
    b.toneInk = tone and c or nil   -- W.Confirm paints its words back in it
    DUI.Widgets.ButtonInk(b, c)
end

-- spec.tip() adds DUI.Tips rows for a hover (what it does, a second action on
-- right-click, why it's off), drawn again on each hover so a cost stays current.
local function showTip(b)
    local spec = b.spec
    if not (spec and spec.tip and GameTooltip) then return end
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    DUI.Tips.Clear()
    spec.tip()
    DUI.Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local function button(foot, i)
    local b = foot.buttons[i]
    if b then return b end
    b = DUI.Widgets.Button(foot.frame, "", 28)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.staysLive = foot.live
    -- An off button still hovers, so its tip can say why it's off (the game's
    -- Create button does).
    b:SetMotionScriptsWhileDisabled(true)
    b:HookScript("OnEnter", showTip)
    b:HookScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function(self, mouse)
        local spec = self.spec
        if not spec or spec.off then return end
        if mouse == "RightButton" then
            if spec.onRightClick then spec.onRightClick(self) end
            return
        end
        if spec.onClick then spec.onClick(self) end
    end)
    foot.buttons[i] = b
    return b
end

-- list: { { text, primary, tone, off, onClick, onRightClick, tip, key, beside, sound } }, left to right,
-- following the game's layout: the primary action in the left corner, the rest
-- packed to the right with the last (Goodbye, Decline) in the right corner.
-- beside places a button right after the previous one instead.
Footer.GAP = 8
Footer.EQUAL_GAP = 6
Footer.PAD = 20      -- text padding in a shared row
Footer.FIT = 110     -- minimum button width when sizing to text

-- Size each button to its text and split the leftover space evenly, so a long
-- label isn't cut while a short one has room to spare. When space is short,
-- every button gives up padding equally, then the room is split evenly.
function Footer.Share(foot, list, room)
    local n, need, sizes = #list, 0, {}
    for i = 1, n do
        local w = foot.buttons[i].text:GetStringWidth()
        if type(w) ~= "number" then w = 40 end
        sizes[i] = math.ceil(w) + Footer.PAD
        need = need + sizes[i]
    end
    local spare = room - need
    if spare >= 0 then
        local each = math.floor(spare / n)
        for i = 1, n do sizes[i] = sizes[i] + each end
    elseif spare > -Footer.PAD * n then
        local cut = math.ceil(-spare / n)
        for i = 1, n do sizes[i] = sizes[i] - cut end
    else
        local each = math.floor(room / n)
        for i = 1, n do sizes[i] = each end
    end
    return sizes
end
function Footer:Set(list)
    self.last = list
    for i, b in ipairs(self.buttons) do if not list[i] then b:Hide() end end
    local right
    local gap = self.equal and Footer.EQUAL_GAP or Footer.GAP
    local width = self.frame:GetWidth()
    local fill = self.equal and type(width) == "number" and width > 0 and #list > 0
    for i = 1, #list do
        local spec = list[i]
        local b = button(self, i)
        b.gameSound = spec.sound
        local label = spec.text or ""
        if spec.key then label = label .. "  " .. Parts.Hex({ Style.Pop() }) .. spec.key .. "|r" end
        b.text:SetWidth(0)
        DUI.Motion.Swap(b.text, label)   -- a label that changed ("Click again to train") lifts through
    end
    -- Buttons fit their text (at least FIT). If that overflows the row, e.g.
    -- with a wide font, share the room instead of overlapping.
    if not fill and type(width) == "number" and width > 0 and #list > 0 then
        local need = gap * (#list - 1)
        for i = 1, #list do
            local w = self.buttons[i].text:GetStringWidth()
            need = need + math.max(Footer.FIT, (type(w) == "number" and w or 60) + 32)
        end
        fill = need > width
    end
    local sizes = fill and Footer.Share(self, list, width - gap * (#list - 1)) or nil
    for i = #list, 1, -1 do
        local spec = list[i]
        local b = button(self, i)
        b.spec = spec
        if sizes then
            b:SetWidth(sizes[i])
            -- In a squeezed row the words may use the button's own padding, or
            -- they'd be cut in a button that has room for them.
            local need = b.text:GetStringWidth()
            need = type(need) == "number" and math.ceil(need) + 1 or 0
            b.text:SetWidth(math.max(sizes[i] - 8, math.min(sizes[i] - 2, need)))
            b.text:SetWordWrap(false)
        else
            b.FitWidth(Footer.FIT)
        end
        Parts.Tone(b, (spec.primary == true and "main") or (spec.tone == "no" and "no") or nil)
        b.SetOff(spec.off)
        b:ClearAllPoints()
        if b.main then b:SetPoint("LEFT", self.frame, "LEFT", 0, 0)
        elseif spec.beside and i > 1 then b:SetPoint("LEFT", self.buttons[i - 1], "RIGHT", gap, 0)
        elseif right then b:SetPoint("RIGHT", right, "LEFT", -gap, 0)
        else b:SetPoint("RIGHT", self.frame, "RIGHT", 0, 0) end
        b:Show()
        if not b.main and not spec.beside then right = b end
    end
end

-- The buttons on show, left to right: the main one sits in the left corner,
-- the rest keep their order (Footer:Set's layout).
function Footer:Order()
    local out = {}
    for _, b in ipairs(self.buttons) do if b:IsShown() and b.main then out[#out + 1] = b end end
    for _, b in ipairs(self.buttons) do if b:IsShown() and not b.main then out[#out + 1] = b end end
    return out
end

-- The button next to b on one side (-1 left, 1 right), or nil at the end of the
-- row or when b isn't one of this footer's.
function Footer:Beside(b, dir)
    local order = self:Order()
    for i, x in ipairs(order) do
        if x == b then return order[i + dir] end
    end
end

-- Draw the hover of button i again while the mouse is on it, after Set gave the
-- button a new tip or took it away (a modifier key changing what it does). The
-- old hover goes, and the new one shows if the button has a tip now.
function Footer:Hover(i)
    local b = self.buttons[i or 1]
    if not (b and b:IsShown() and b:IsMouseOver() and GameTooltip) then return end
    if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
    showTip(b)
end

-- Press a footer button from the keyboard (Enter or Space), with a bump.
function Footer:Press(i)
    local b = self.buttons[i or 1]
    if b and b:IsShown() and b.spec and not b.spec.off and b.spec.onClick then
        if DUI.Motion then DUI.Motion.Bump(b, 0.96) end
        sound("click")
        b.spec.onClick(b)
        return true
    end
    return false
end

-- ---------------------------------------------------------------------
-- A rail: a window's pages in a column down its left side, under headings,
-- for a window with more pages than header tabs have room for.
--   local rail = Win.Rail(f, { onPick = function(id) end })
--   rail.Set({ { head = "Queue up" }, { id = "dungeons", text = ..., icon = ... }, ... })
--   rail.Pick("dungeons")       -- onPick isn't called
-- The window's pages move over to make room. An entry:
--   id, text, icon (file or id), atlas, paint(tex) (draws the picture itself)
--   value { text, ink (an INK role or "pop") or color, icon, atlas }: its right end
--   dim: can't be opened, tip: the reason (or anything else) on hover
-- rail.rows[id] is an entry's row, rail.list what was set, rail.picked the id.
-- ---------------------------------------------------------------------

Win.RAIL_W, Win.RAIL_ROW, Win.RAIL_ICON = 206, 31, 22
Win.RAIL_INSET = 6          -- clear of the window's border, as its top line is
Win.RAIL_HEAD = 25          -- a heading's height, its gap above included
Win.RAIL_PAD = 14           -- before a row's picture and after its right end
Win.RAIL_SHADE = { 0, 0, 0, 0.25 }   -- a step darker than the window
Win.RAIL_MARK = 14          -- a small picture before the right end's words

local function paintRailRow(b)
    local e, on = b.spec, b.railPicked == true
    Style.InkText(b.name, e.dim and "OFF" or on and "VALUE" or "TEXT")
    b.icon:SetDesaturated(e.dim == true)
    b.icon:SetAlpha(e.dim and 0.5 or 1)
    local v = e.value
    if v and v.color then DUI.Palette.Paint(b.value, "SetTextColor", v.color, 1)
    else Style.InkText(b.value, v and v.ink or "LABEL") end
    if on then
        Style.PaintAccent(b.pick, 0.16)
        Style.PaintAccent(b.pickEdge, 1, "VERTICAL")
    end
end

local function fillRailRow(b, e)
    local same = b.spec ~= nil and b.spec.id == e.id
    b.spec = e
    b.name:SetText(e.text or "")
    b.icon:SetTexCoord(0, 1, 0, 1)
    if e.paint then e.paint(b.icon)
    elseif e.atlas then b.icon:SetAtlas(e.atlas)
    else b.icon:SetTexture(e.icon); Style.CropIcon(b.icon) end
    b.edge:SetShown(e.bare ~= true)
    local v = e.value
    local words, had = v and v.text or "", b.value:GetText() or ""
    Parts.Count(b.value, words, e.id)
    local marked = v ~= nil and (v.icon ~= nil or v.atlas ~= nil)
    if marked then
        if v.atlas then b.mark:SetAtlas(v.atlas) else b.mark:SetTexture(v.icon) end
    end
    DUI.Widgets.EaseShown(b.mark, marked, not same)
    -- A number that changed under the player's eyes pops once.
    if same and words ~= "" and words ~= had and not v.quiet and b:IsVisible() and DUI.Motion then
        DUI.Motion.Pop(b.value, 0.8)
    end
    paintRailRow(b)
end

local function makeRailRow(r)
    local b = CreateFrame("Button", nil, r.child)
    b:SetHeight(Win.RAIL_ROW)
    b.hi = tex(b, "BACKGROUND", Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.pick = tex(b, "BORDER", Parts.PICKED)
    b.pick:SetAllPoints(b)
    b.pick:Hide()
    b.pickEdge = tex(b, "BORDER")
    b.pickEdge:SetDrawLayer("BORDER", 1)
    b.pickEdge:SetWidth(Parts.PICK_EDGE)
    b.pickEdge:SetPoint("TOPLEFT", b.pick, "TOPLEFT", 0, 0)
    b.pickEdge:SetPoint("BOTTOMLEFT", b.pick, "BOTTOMLEFT", 0, 0)
    b.pickEdge:Hide()
    b.edge = tex(b, "ARTWORK", { Style.Warm(0.02, 0.02, 0.03, 1) })
    b.edge:SetSize(Win.RAIL_ICON, Win.RAIL_ICON)
    b.edge:SetPoint("LEFT", b, "LEFT", Win.RAIL_PAD, 0)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetPoint("TOPLEFT", b.edge, "TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", b.edge, "BOTTOMRIGHT", -1, 1)
    b.value = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.value:SetPoint("RIGHT", b, "RIGHT", -Win.RAIL_PAD, 0)
    b.value:SetWordWrap(false)
    b.mark = b:CreateTexture(nil, "OVERLAY")
    b.mark:SetSize(Win.RAIL_MARK, Win.RAIL_MARK)
    b.mark:SetPoint("RIGHT", b.value, "LEFT", -5, 0)
    b.mark:Hide()
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("LEFT", b.edge, "RIGHT", 9, 0)
    b.name:SetPoint("RIGHT", b.value, "LEFT", -6, 0)
    b.name:SetWordWrap(false)
    b:SetScript("OnEnter", function(self)
        if not self.spec.dim then Parts.Light(self.hi, true) end
        local tip = self.spec.tip
        if not tip or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        DUI.Tips.Clear()
        DUI.Tips.Title(self.spec.text)
        DUI.Tips.Text(tip)
        DUI.Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        Parts.Light(self.hi, false)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function(self)
        if self.spec.dim or r.picked == self.spec.id then return end
        sound("click", "IG_CHARACTER_INFO_TAB")
        r.spec.onPick(self.spec.id)
    end)
    return b
end

local function makeRailHead(r)
    local h = CreateFrame("Frame", nil, r.child)
    h:SetHeight(Win.RAIL_HEAD)
    h.text = Style.Text(h, Style.SIZE.small, "LEFT")
    h.text:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", Win.RAIL_PAD, 4)
    h.text:SetPoint("RIGHT", h, "RIGHT", -Win.RAIL_PAD, 0)
    h.text:SetWordWrap(false)
    return h
end

function Win.Rail(f, spec)
    local r = CreateFrame("Frame", nil, f)
    r.spec, r.rows, r.heads, r.list, r.spare = spec, {}, {}, {}, {}
    r:SetPoint("TOPLEFT", f, "TOPLEFT", Win.RAIL_INSET, -Win.HEADER - 1)
    r:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", Win.RAIL_INSET, Win.RAIL_INSET)
    r:SetWidth(Win.RAIL_W)
    f.host:SetPoint("TOPLEFT", f, "TOPLEFT", Win.RAIL_INSET + Win.RAIL_W, -Win.HEADER - 1)
    r.shade = tex(r, "BACKGROUND", Win.RAIL_SHADE)
    r.shade:SetAllPoints(r)
    r.rule = Parts.Rule(r, true)
    r.rule:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, 0)
    r.rule:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)
    r.scroll = CreateFrame("ScrollFrame", nil, r)
    r.scroll:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -4)
    r.scroll:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 8)
    r.child = CreateFrame("Frame", nil, r.scroll)
    r.child:SetSize(Win.RAIL_W, 1)
    r.scroll:SetScrollChild(r.child)
    r.bar = DUI.Widgets.Scroll(r.scroll, { x = -DUI.Widgets.SCROLL.width - 2, step = Win.RAIL_ROW })

    function r.Pick(id)
        r.picked = id
        -- The old one off first: the wash then glides from it to the new one.
        for on = 0, 1 do
            for key, b in pairs(r.rows) do
                local lit = key == id
                if lit == (on == 1) then
                    b.railPicked = lit
                    paintRailRow(b)
                    b.pickEdge:SetShown(lit)
                    Parts.PickWash(b, b.pick, lit, key)
                end
            end
        end
    end

    -- Rows keep their id, so a page that comes or goes doesn't redraw the others.
    function r.Set(entries)
        r.list = entries
        local want = {}
        for _, e in ipairs(entries) do if e.id then want[e.id] = true end end
        for id, b in pairs(r.rows) do
            if not want[id] then
                Parts.PickWash(b, b.pick, false, id)
                b.pickEdge:Hide()
                b:Hide()
                b.spec, r.rows[id] = nil, nil
                r.spare[#r.spare + 1] = b
            end
        end
        local y, heads = 0, 0
        for _, e in ipairs(entries) do
            local piece
            if e.head then
                heads = heads + 1
                piece = r.heads[heads] or makeRailHead(r)
                r.heads[heads] = piece
                piece.text:SetText(Style.Upper(e.head))
                Style.InkText(piece.text, "pop")
            else
                piece = r.rows[e.id] or table.remove(r.spare) or makeRailRow(r)
                r.rows[e.id] = piece
                fillRailRow(piece, e)
            end
            piece:ClearAllPoints()
            piece:SetPoint("TOPLEFT", r.child, "TOPLEFT", 0, -y)
            piece:SetPoint("RIGHT", r.child, "RIGHT", 0, 0)
            piece:Show()
            y = y + (e.head and Win.RAIL_HEAD or Win.RAIL_ROW)
        end
        for i = heads + 1, #r.heads do r.heads[i]:Hide() end
        r.child:SetHeight(math.max(1, y))
        r.bar.Update()
        r.Pick(r.picked)
    end

    -- One row's right end alone (a queue's clock, a new whisper).
    function r.Value(id, value)
        local b = r.rows[id]
        if not b then return end
        b.spec.value = value
        fillRailRow(b, b.spec)
    end

    function r.Paint()
        for _, b in pairs(r.rows) do paintRailRow(b) end
        for _, h in ipairs(r.heads) do Style.InkText(h.text, "pop") end
    end
    DUI.On("StyleChanged", r.Paint)
    return r
end
