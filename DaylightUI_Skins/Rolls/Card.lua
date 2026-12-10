-- One loot roll, drawn: the item, the time left, your roll buttons (gone once
-- you've picked), the group sorted by what they picked (a line each for Need,
-- Greed and Pass: the pick's icon, then the names, each with its roll), and a
-- line saying where the roll stands. While the group still picks, a pip per
-- player stands in for the lines, so the card never grows under a click; the
-- lines open once everyone's in, or early on a click on the item's name. Built once per card and filled again on
-- every change: only what changed moves.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L
local Style, Motion, Pixel = DUI.Style, DUI.Motion, DUI.Pixel

local RollCard = {
    PAD = 8,
    ICON = 24,
    HEAD = 36,     -- item, name and sub line
    BUTTON_PAD = 6, -- inside a roll button, each side of its icon and word
    WORD_MIN = 0.75, -- the words in the buttons shrink this far before they leave the icons alone
    NAME_PAD = 6,   -- above and below the name and sub line when the name takes two rows
    NAME_MIN = 0.8, -- a long item name shrinks this far before it wraps onto a second row
    SUM_MIN = 0.85, -- the least the summary line shrinks to before it takes a second row
    TIMER = 8,     -- the time bar
    SUM = 18,      -- the line saying where the roll stands
    FOOT = 6,
    GAP = 5,       -- between the roll buttons
    PICK = 14,     -- a pick line's icon
    LINE = 16,     -- one row of names on a pick line
    LINE_GAP = 3,  -- between pick lines
    LINES_TOP = 10, -- above the first line, clear of the timer
    TICK_W = 4,    -- a pip: one per player at the end of the summary line
    TICK_GAP = 3,
    TICKS_GAP = 8, -- between the summary line and the pips
    GRID_COLS = 10, -- past this many players the pips sit in rows of ten
    CELL = 3,      -- a pip in the grid: a square
    CELL_GAP = 1,
    SUM_LINES = 3, -- rows the summary line takes at most
    MAX_LINES = 2, -- rows of names a pick line takes at most; the rest are "+N"
    SEP = "   ",   -- between two names on a line
    DIM = 0.6,     -- the Pass line
    -- The roll buttons' icon colors.
    COLORS = {
        need = Style.INK.TEXT,
        greed = Style.INK.MONEY,
        transmog = { 0.75, 0.55, 1 },
        disenchant = { 0.5, 0.77, 1 },
    },
    KINDS = { "need", "greed", "transmog", "disenchant", "pass" },
    TEXT = {
        choose = L["Pick Need, Greed or Pass"],
        count = L["%d of %d picked"],
        countSome = L["%d picked"],
        mine = L["You picked %s"],
        mineCount = L["You picked %s · %d of %d picked"],
        rolling = L["Rolling"],
        won = L["%s won with %s %d."],
        wonNoRoll = L["%s won."],
        youWon = L["You won with %s %d!"],
        youWonNoRoll = L["You won!"],
        youRolled = L[" You rolled %d."],
        youPassed = L[" You passed."],
        timedOut = L[" Time ran out, so you passed."],
        allPassed = L["Everyone passed."],
        tied = L["Tied: the game rolls again."],
        noResult = L["No result seen."],
        leftGroup = L["You left the group."],
        you = L["You"],
        more = L["+%d"],
        hasOne = L["has one"],
        twin = L["%d of %d"],
    },
}
ns.RollCard = RollCard

-- RollOnLoot, kept as a field so tests can watch it.
RollCard.roll = function(rollID, id) RollOnLoot(rollID, id) end

-- A piece of the card another addon paints itself (DaylightUI.API, Paint kind
-- "rollcard"): Daylight UI leaves its color alone.
local function owned(part)
    local R = DUI.APIReport
    return R ~= nil and R.Owned ~= nil and R.Owned("rollcard", part)
end

-- The game's own word for each pick.
local function word(kind)
    if kind == "need" then return _G.NEED or L["Need"] end
    if kind == "greed" then return _G.GREED or L["Greed"] end
    if kind == "pass" then return _G.PASS or L["Pass"] end
    if kind == "disenchant" then return _G.ROLL_DISENCHANT or L["Disenchant"] end
    if kind == "transmog" then return _G.TRANSMOGRIFICATION or L["Transmog"] end
    return kind
end
RollCard.Word = word

local function hex(c) return DUI.Win.Parts.Hex(c) end

-- Your pick: the game's word on it, or the button you pressed once the game
-- took it without its "this item will bind" box. While that box asks, nothing
-- is picked yet: say no and the buttons are still there.
local function yourPick(drop)
    return drop.mine or (not drop.asking and drop.pending) or nil
end
RollCard.Picked = yourPick

-- In the roll list's name style (first names by default), but in full when
-- two on the roll share a first name, so they tell apart.
local function shownName(p, drop)
    local full = p.name or p.first
    if p.key ~= p.first then return full end
    for key, q in pairs(drop and drop.players or {}) do
        if q ~= p and q.first == p.first and key ~= p.first then return full end
    end
    local last
    if type(full) == "string" and type(p.first) == "string" and full:sub(1, #p.first + 1) == p.first .. " " then
        last = full:sub(#p.first + 2)
    end
    return DUI.StyleName(p.first, last, DUI.NameStyle("rolls"))
end

-- Everyone has picked: the whole group known and in, or a roll already
-- thrown (the game rolls only once every pick is in). The lines open then.
local function everyoneIn(drop)
    if drop.done then return true end
    local pick = yourPick(drop)
    local picked, total = 0, 0
    for _, p in pairs(drop.players) do
        total = total + 1
        if p.roll then return true end
        if p.pick or (p.self and pick) then picked = picked + 1 end
    end
    return drop.lootListKey ~= nil and total > 0 and picked >= total
end

-- A pick's icon: Daylight UI's art, or the game's when picked in the options
-- (it has none for Disenchant).
local function setPickIcon(tex, kind, settings)
    if settings.icons == "game" and kind ~= "disenchant" then
        tex:SetAtlas("lootroll-toast-icon-" .. kind .. "-up")
    else
        tex:SetTexture(DUI.Art(DUI.MEDIA .. "roll-" .. kind .. ".png"))
    end
end

-- The smallest a folded part gets. The game reads a size of 0 as no size at
-- all: what hangs below it loses its place and its clipping stops.
RollCard.FOLDED = 0.001

-- Eases a box of the card to a height, the card growing or shrinking with it.
-- Folded all the way, the box hides, so nothing in it can show.
local function easeBox(card, box, to, dur)
    local from = box:GetHeight() or 0
    if box.goal == to then return end
    box.goal = to
    if to > 0 then box:Show() end
    Motion.Tween(box, from, to, dur, function(h)
        box:SetHeight(math.max(RollCard.FOLDED, h))
        card:SetHeight(RollCard.LiveHeight(card))
        if card.onHeight then card.onHeight(card) end
    end, function()
        if to <= 0 then box:Hide() end
    end)
end

function RollCard.LiveHeight(card)
    local h = (card.headH or RollCard.HEAD) + (card.nameExtra or 0) + RollCard.FOOT
    for _, box in ipairs(card.boxes) do h = h + (box:GetHeight() or 0) end
    return h
end

local function box(card, after)
    local f = CreateFrame("Frame", nil, card)
    f:SetPoint("TOPLEFT", after, "BOTTOMLEFT", 0, 0)
    f:SetPoint("RIGHT", card, "RIGHT", 0, 0)
    f:SetHeight(RollCard.FOLDED)
    f:SetClipsChildren(true)
    f:Hide()
    card.boxes[#card.boxes + 1] = f
    return f
end

-- A button that already says its word needs no tooltip repeating it: it shows
-- only for a button with the icon alone, or one that has a reason to give.
local function tooltip(b)
    if not GameTooltip then return end
    if (b.text:GetText() or "") ~= "" and not b.reason then return end
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    DUI.Tips.Clear()
    DUI.Tips.Title(word(b.kind))
    if b.reason then DUI.Tips.Text(b.reason, Style.INK.WARN) end
    DUI.Tips.Flush()
    GameTooltip:Show()
end

local function press(card, kind)
    local drop = card.drop
    if not drop or drop.done or drop.mine or drop.sample or drop.watch then return end
    -- Noted as pressed first: the game takes the pick inside RollOnLoot, or
    -- only after its own "this item will bind" box. Said no to that, the
    -- buttons stay and another can be pressed.
    ns.RollData.Press(drop.rollID, kind)
    RollCard.roll(drop.rollID, ns.RollData.ID[kind])
    RollCard.Fill(card, drop, card.look)
end

-- The mouse leaving one of the card's own pieces may be leaving the card too:
-- the card heard its own leave when the mouse went onto the piece, while it
-- was still over the card, so the stack asks again now.
function RollCard.PieceLeft(card)
    if card.onPieceLeave then card.onPieceLeave(card) end
end

local topEdge

function RollCard.New(parent)
    local W, Kit = DUI.Widgets, ns.Kit
    local P = RollCard.PAD
    local card = CreateFrame("Frame", nil, parent)
    card:SetSize(260, RollCard.HEAD)
    -- Every paint of the shell puts the corners back to the border's: the
    -- quality line's ends go back on them straight after.
    Style.Shell(card, { window = true, onPaint = function()
        if card.drop and card.line then topEdge(card, card.drop, true) end
    end })
    card.boxes = {}

    -- The quality pair along the top, in place of the top border (topEdge):
    -- on the border's own spot and as thick as it, so it follows every layout
    -- of the shell and meets the top corners it rounds into.
    local shell = Style.GetShell(card)
    local top = shell and shell.border and shell.border.TOP
    card.line = card:CreateTexture(nil, "OVERLAY", nil, 6)
    card.line:SetTexture("Interface\\Buttons\\WHITE8X8")
    if top then
        card.line:SetPoint("TOPLEFT", top, "TOPLEFT")
        card.line:SetPoint("BOTTOMRIGHT", top, "BOTTOMRIGHT")
    else
        card.line:SetPoint("TOPLEFT", card, "TOPLEFT")
        card.line:SetPoint("TOPRIGHT", card, "TOPRIGHT")
        card.line:SetHeight(Pixel.Px(card, ns.LootRoll.LINE))
    end

    -- The light that crosses a won roll.
    card.sweep = card:CreateTexture(nil, "OVERLAY", nil, 7)
    card.sweep:SetTexture(DUI.Art(DUI.MEDIA .. "glow.png"))
    card.sweep:SetBlendMode("ADD")
    card.sweep:SetHeight(RollCard.HEAD * 1.6)
    card.sweep:Hide()

    local head = CreateFrame("Frame", nil, card)
    head:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 0)
    head:SetHeight(RollCard.HEAD)
    card.head = head

    -- The item: its tooltip on hover, Shift and Ctrl clicks like any item.
    local icon = CreateFrame("Button", nil, head)
    icon:SetSize(RollCard.ICON, RollCard.ICON)
    icon:SetPoint("LEFT", head, "LEFT", P, -1)
    icon.icon = icon:CreateTexture(nil, "ARTWORK")
    icon.icon:SetAllPoints(icon)
    Kit.Item(icon)
    local itemTip = DUI.Win.Parts.ItemTip(function(self)
        local drop = card.drop
        if not (drop and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        -- The game's own rolls have positive ids; samples and rolls rebuilt from the
        -- Loot History don't, so those show the item from its link.
        if type(GameTooltip.SetLootRollItem) == "function" and not drop.done and drop.rollID > 0 then
            GameTooltip:SetLootRollItem(drop.rollID)
        elseif drop.link then
            GameTooltip:SetHyperlink(drop.link)
        end
        GameTooltip:Show()
    end)
    icon:SetScript("OnEnter", function(self)
        itemTip(self)
        DUI.Win.Parts.TryOnCursor(self)
    end)
    icon:SetScript("OnLeave", function(self)
        self.UpdateTooltip = nil
        DUI.Win.Parts.TryOnLeave(self)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        RollCard.PieceLeft(card)
    end)
    -- Asked of the game at the click, as its own popup does: the link taken
    -- when the roll started can be missing while the client hadn't the item yet.
    icon:SetScript("OnClick", function()
        local drop = card.drop
        if not drop then return end
        local link = not drop.done and drop.rollID > 0 and type(GetLootRollItemLink) == "function" and GetLootRollItemLink(drop.rollID)
        if type(link) ~= "string" then link = drop.link end
        DUI.Win.Parts.ItemClick(link)
    end)
    card.icon = icon

    card.dup = Style.Text(head, Style.SIZE.tiny, "RIGHT")
    card.dup:SetPoint("TOPRIGHT", head, "TOPRIGHT", -P, -P)
    Style.InkText(card.dup, "LABEL")
    card.name = Style.Text(head, Style.SIZE.body, "LEFT")
    card.name:SetPoint("TOPLEFT", icon, "TOPRIGHT", P, 0)
    card.name:SetPoint("RIGHT", card.dup, "LEFT", -6, 0)
    card.name:SetWordWrap(false)
    card.sub = Style.Text(head, Style.SIZE.small, "LEFT")
    card.sub:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3)
    card.sub:SetPoint("RIGHT", head, "RIGHT", -P, 0)
    card.sub:SetWordWrap(false)
    Style.InkText(card.sub, "LABEL")
    -- A left-click on the item's name opens the lines before everyone's in,
    -- and shuts them again; a right-click is the card's own. Hovering does
    -- nothing.
    local hit = CreateFrame("Frame", nil, head)
    hit:SetPoint("TOPLEFT", card.name, "TOPLEFT", 0, 0)
    hit:SetPoint("BOTTOMRIGHT", card.sub, "BOTTOMRIGHT", 0, 0)
    hit:EnableMouse(true)
    hit:SetScript("OnMouseUp", function(_, button)
        if button ~= "LeftButton" then
            local up = card:GetScript("OnMouseUp")
            if up then up(card, button) end
            return
        end
        local drop = card.drop
        if not drop or everyoneIn(drop) then return end
        card.opened = not card.opened
        DUI.Sound.Play("toggle")
        RollCard.Fill(card, drop, card.look)
    end)
    hit:SetScript("OnLeave", function() RollCard.PieceLeft(card) end)
    card.nameHit = hit

    -- Time left: a thin bar and the seconds.
    card.timerBox = box(card, head)
    card.time = Style.Text(card.timerBox, Style.SIZE.tiny, "RIGHT")
    card.time:SetPoint("RIGHT", card.timerBox, "RIGHT", -P, 0)
    card.bar = W.Bar(card.timerBox, W.BAR_H)
    card.bar:SetPoint("LEFT", card.timerBox, "LEFT", P, 0)
    card.bar:SetPoint("RIGHT", card.timerBox, "RIGHT", -(P + 28), 0)
    card.timer = { bar = card.bar }

    -- Your roll buttons, gone once you've picked.
    card.buttonBox = box(card, card.timerBox)
    card.buttons = {}
    for _, kind in ipairs(RollCard.KINDS) do
        local b = W.Button(card.buttonBox, word(kind), 30)
        b.kind = kind
        -- A button that's off still hovers, so its tooltip can say why (Need on
        -- an item for another class), as the game's own roll buttons do. The
        -- client runs no OnEnter on a disabled button without this.
        b:SetMotionScriptsWhileDisabled(true)
        W.ButtonIcon(b, "roll-" .. kind .. ".png")
        b:SetScript("OnClick", function() press(card, kind) end)
        b:HookScript("OnEnter", tooltip)
        b:HookScript("OnLeave", function(self)
            if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            RollCard.PieceLeft(card)
        end)
        b:Hide()
        card.buttons[kind] = b
    end

    -- Who picked what: a line for each pick anyone made.
    card.groupBox = box(card, card.buttonBox)
    card.groups = {}
    card.shownGroups = {}
    -- Measures a name's width before it's laid on a line.
    card.measure = Style.Text(card.groupBox, Style.SIZE.small, "LEFT")
    card.measure:Hide()

    card.sumBox = box(card, card.groupBox)
    card.sum = Style.Text(card.sumBox, Style.SIZE.small, "LEFT")
    card.sum:SetPoint("LEFT", card.sumBox, "LEFT", P, 0)
    -- The pips sit at the right end of the summary line.
    card.ticks = CreateFrame("Frame", nil, card.sumBox)
    card.ticks:SetPoint("TOPRIGHT", card.sumBox, "TOPRIGHT", -P, 0)
    card.ticks:SetPoint("BOTTOMRIGHT", card.sumBox, "BOTTOMRIGHT", -P, 0)
    card.ticks:SetWidth(1)
    card.tickBars = {}
    card.sum:SetPoint("RIGHT", card.ticks, "LEFT", -RollCard.TICKS_GAP, 0)
    card.sum:SetWordWrap(false)
    Style.InkText(card.sum, "LABEL")
    return card
end

-- The line for one pick: its icon, then the names.
local function groupFor(card, kind)
    local g = card.groups[kind]
    if g then return g end
    local P = RollCard.PAD
    local f = CreateFrame("Frame", nil, card.groupBox)
    f:SetPoint("LEFT", card.groupBox, "LEFT", 0, 0)
    f:SetPoint("RIGHT", card.groupBox, "RIGHT", 0, 0)
    f:Hide()
    g = { frame = f, kind = kind }
    g.icon = f:CreateTexture(nil, "ARTWORK")
    g.icon:SetSize(RollCard.PICK, RollCard.PICK)
    g.icon:SetPoint("TOPLEFT", f, "TOPLEFT", P, -(RollCard.LINE - RollCard.PICK) / 2)
    g.text = Style.Text(f, Style.SIZE.small, "LEFT")
    g.text:SetPoint("TOPLEFT", g.icon, "TOPRIGHT", 6, (RollCard.LINE - RollCard.PICK) / 2)
    g.text:SetPoint("RIGHT", f, "RIGHT", -P, 0)
    g.text:SetJustifyV("TOP")
    g.text:SetWordWrap(true)
    g.text:SetSpacing(RollCard.LINE - Style.SIZE.small)
    card.groups[kind] = g
    return g
end

-- One player on a pick line, as text: the name in its class color, then the
-- roll, the winner's in the accent. The name stays in its class color even for
-- the winner, since the accent can be your own class's colors. Plain is the
-- same without colors, to measure.
local function entry(p, drop)
    local T, INK = RollCard.TEXT, Style.INK
    local name = p.self and T.you or shownName(p, drop)
    local won = drop.winner == p.key
    local pop = { Style.Pop() }
    local text = hex({ Style.ClassTextColor(p.class) }) .. name .. "|r"
    local plain = name
    if p.roll then
        text = text .. " " .. hex(won and pop or INK.VALUE) .. p.roll .. "|r"
        plain = plain .. " " .. p.roll
    end
    if p.hasOne and not won then
        text = text .. " " .. hex(INK.LABEL) .. T.hasOne .. "|r"
        plain = plain .. " " .. T.hasOne
    end
    return text, plain
end

local function widthOf(card, plain)
    local m = card.measure
    m:SetText(plain)
    local w = m:GetUnboundedStringWidth()
    if type(w) ~= "number" or DUI.IsSecret(w) or w <= 0 then w = 7 * #plain end
    return w
end

-- Lays one pick's players onto at most MAX_LINES rows, best roll first, the
-- rest counted as "+N". Returns the text and how many rows it took.
local function layLine(card, players, drop, room)
    local sepW = widthOf(card, RollCard.SEP)
    local lines, widths = { {} }, { 0 }
    local function fits(w)
        local i = #lines
        return widths[i] == 0 or widths[i] + sepW + w <= room
    end
    local function add(text, w)
        local i = #lines
        if not fits(w) then
            if i == RollCard.MAX_LINES then return false end
            lines[i + 1], widths[i + 1] = {}, 0
            i = i + 1
        end
        local l = lines[i]
        widths[i] = widths[i] + (#l > 0 and sepW or 0) + w
        l[#l + 1] = text
        return true
    end
    local shown = 0
    for i, p in ipairs(players) do
        local text, plain = entry(p, drop)
        if not add(text, widthOf(card, plain)) then break end
        shown = i
    end
    local left = #players - shown
    if left > 0 then
        -- Room for the count on the last row, giving up names until it fits.
        local more = RollCard.TEXT.more:format(left)
        local w = widthOf(card, more)
        local last = lines[#lines]
        while #last > 0 and not fits(w) do
            table.remove(last)
            left = left + 1
            more = RollCard.TEXT.more:format(left)
            w = widthOf(card, more)
            local width = 0
            for k, t in ipairs(last) do
                local plain = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
                width = width + (k > 1 and sepW or 0) + widthOf(card, plain)
            end
            widths[#lines] = width
        end
        last[#last + 1] = hex(Style.INK.LABEL) .. more .. "|r"
    end
    local out = {}
    for i, l in ipairs(lines) do out[i] = table.concat(l, RollCard.SEP) end
    return table.concat(out, "\n"), #lines
end

-- A line for each pick anyone made, in the game's order: Need, Transmog, Greed,
-- Disenchant, Pass. Returns the height they take.
local ORDER = { "need", "transmog", "greed", "disenchant", "pass" }
local function layGroups(card, drop, settings, first)
    local by = {}
    for _, p in ipairs(ns.RollData.Sorted(drop, "best")) do
        local pick = p.pick or (p.self and yourPick(drop)) or nil
        if pick and (settings.showPass ~= false or pick ~= "pass") then
            by[pick] = by[pick] or {}
            table.insert(by[pick], p)
        end
    end
    local room = (card:GetWidth() or 260) - 2 * RollCard.PAD - RollCard.PICK - 6
    local y = RollCard.LINES_TOP
    wipe(card.shownGroups)
    for _, kind in ipairs(ORDER) do
        local g = groupFor(card, kind)
        local players = by[kind]
        if players then
            local text, rows = layLine(card, players, drop, room)
            setPickIcon(g.icon, kind, settings)
            g.text:SetText(text)
            g.frame:SetHeight(rows * RollCard.LINE)
            g.frame:SetAlpha(kind == "pass" and RollCard.DIM or 1)
            local top = -y
            g.frame:ClearAllPoints()
            g.frame:SetPoint("TOPLEFT", card.groupBox, "TOPLEFT", 0, top)
            g.frame:SetPoint("TOPRIGHT", card.groupBox, "TOPRIGHT", 0, top)
            if not g.frame:IsShown() then
                -- A pick nobody had made yet: its line fades in.
                g.frame:Show()
                if first then g.frame:SetAlpha(kind == "pass" and RollCard.DIM or 1)
                else g.frame:SetAlpha(0); Motion.AlphaTo(g.frame, kind == "pass" and RollCard.DIM or 1, Motion.FAST) end
            elseif not first and g.y and g.y ~= top then
                Motion.Glide(g.frame, 0, g.y - top, Motion.NORMAL)
            end
            g.y = top
            card.shownGroups[#card.shownGroups + 1] = g
            y = y + rows * RollCard.LINE + RollCard.LINE_GAP
        elseif g.frame:IsShown() then
            g.frame:Hide()
            g.y = nil
        end
    end
    -- The gap above the first line, a small one below the last.
    if #card.shownGroups == 0 then return 0 end
    return y - RollCard.LINE_GAP + RollCard.GAP
end

-- A pip per player: dim while choosing, then in its pick's color (faint for
-- Greed, flat for Pass). A raid's pips sit in rows of ten small squares, so
-- forty of them stay readable and the summary keeps its room. Every size and
-- spot is a whole pixel, or thin pips draw unevenly.
local function layTicks(card, drop)
    local players = ns.RollData.Sorted(drop, "best")
    local pick = yourPick(drop)
    local f = card.ticks
    local snap = function(v) return Pixel.Snap(f, v) end
    local cols = RollCard.GRID_COLS
    local grid = #players > cols
    local cell, step, rowStep, top
    if grid then
        cell = math.max(Pixel.Px(f, 1), snap(RollCard.CELL))
        step = cell + math.max(Pixel.Px(f, 1), snap(RollCard.CELL_GAP))
        rowStep = step
        local rows = math.ceil(#players / cols)
        top = snap((rows * rowStep - (rowStep - cell)) / 2)
    else
        cell = snap(RollCard.TICK_W)
        step = cell + snap(RollCard.TICK_GAP)
    end
    local flat, tall, low = Pixel.Px(f, 2), snap(8), snap(3)
    for i, p in ipairs(players) do
        local t = card.tickBars[i]
        if not t then
            t = f:CreateTexture(nil, "ARTWORK")
            t:SetTexture("Interface\\Buttons\\WHITE8X8")
            card.tickBars[i] = t
        end
        local kind = p.pick or (p.self and pick) or nil
        t:ClearAllPoints()
        if grid then
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            local h = kind == "pass" and Pixel.Px(f, 1) or cell
            t:SetSize(cell, h)
            t:SetPoint("BOTTOMLEFT", f, "LEFT", col * step, top - row * rowStep - cell)
        else
            t:SetSize(cell, kind == "pass" and flat or (kind and tall or low))
            t:SetPoint("BOTTOMLEFT", f, "LEFT", (i - 1) * step, -snap(4))
        end
        local c = RollCard.COLORS[kind] or Style.INK.LABEL
        t:SetVertexColor(c[1], c[2], c[3], (kind == "greed" and 0.7) or (kind and 1) or 0.4)
        t:Show()
    end
    for i = #players + 1, #card.tickBars do card.tickBars[i]:Hide() end
    local n = grid and cols or #players
    f:SetWidth(math.max(1, n * step - (step - cell)))
end

-- Where the roll stands, in one calm line: a name or a number in color, the
-- rest a label.
local function summary(drop)
    local T = RollCard.TEXT
    local pop = hex({ Style.Pop() })
    if drop.done then
        if drop.winner then
            local p = drop.players[drop.winner]
            local kind = p.pick and word(p.pick)
            if p.self then
                if p.roll and kind then return T.youWon:format(kind, p.roll) end
                return T.youWonNoRoll
            end
            local name = hex({ Style.ClassTextColor(p.class) }) .. shownName(p, drop) .. "|r"
            local text = (p.roll and kind) and T.won:format(name, kind, p.roll) or T.wonNoRoll:format(name)
            local me = drop.me and drop.players[drop.me]
            if drop.timedOut then text = text .. T.timedOut
            elseif me and me.pick == "pass" then text = text .. T.youPassed
            elseif me and me.roll then text = text .. T.youRolled:format(me.roll) end
            return text
        end
        if drop.allPassed then return T.allPassed end
        if drop.leftGroup then return T.leftGroup end
        if drop.expired then return T.noResult end
        return T.noResult
    end
    if drop.tied then return T.tied end
    local pick = yourPick(drop)
    local picked, total, rolled = 0, 0, false
    for _, p in pairs(drop.players) do
        total = total + 1
        -- Yours counts once pressed, before the game's own word on it.
        if p.pick or (p.self and pick) then picked = picked + 1 end
        if p.roll and not p.self then rolled = true end
    end
    -- Without the Loot History only players who spoke are known: no total.
    local known = drop.lootListKey ~= nil
    if pick then
        if rolled then return T.rolling end
        local mine = pop .. word(pick) .. "|r"
        if known and total > picked then return T.mineCount:format(mine, picked, total) end
        return T.mine:format(mine)
    end
    if picked == 0 then return T.choose end
    if known then return T.count:format(picked, total) end
    return T.countSome:format(picked)
end

-- The roll buttons: Need, Greed (Transmog in its place when the game offers
-- it), Disenchant when it can be, Pass. One the game won't let you press is
-- dimmed and says why.
-- The words in each button fit the button, the same on every button: icon and word
-- when they fit, else the word alone (a long "Desencantar" or "Bedarf" loses the icon
-- before it loses letters), else both or the word alone shrunk (to WORD_MIN), and the
-- icon alone (the tooltip says what each is) rather than run past the edge.
local function fitWords(shown, each, iconPx, wordsOn)
    local gap = DUI.Widgets and DUI.Widgets.BUTTON_ICON_GAP or 6
    local roomAll = each - 2 * RollCard.BUTTON_PAD   -- the button's inside
    local widest = 0
    for _, b in ipairs(shown) do
        b.baseWord = b.baseWord or b.text.size or Style.SIZE.body
        Style.SetTextSize(b.text, b.baseWord)
        if wordsOn then
            b.SetWords(word(b.kind))
            local w = b.text:GetUnboundedStringWidth()
            if type(w) == "number" and not DUI.IsSecret(w) then widest = math.max(widest, w) end
        end
    end
    -- The same for every button, in this order: icon and word at full size, the
    -- word alone at full size, then icon and word, or the word alone, shrunk
    -- (to WORD_MIN), and the icon alone when no word fits.
    local mode, scale = "icon", 1
    if wordsOn and widest > 0 then
        local withIcon = math.max(0, roomAll - iconPx - gap) / widest
        local alone = math.max(0, roomAll) / widest
        if withIcon >= 1 then mode = "both"
        elseif alone >= 1 then mode = "word"
        elseif withIcon >= RollCard.WORD_MIN then mode, scale = "both", withIcon
        elseif alone >= RollCard.WORD_MIN then mode, scale = "word", alone end
    end
    for _, b in ipairs(shown) do
        if mode == "icon" then b.SetWords("") else Style.SetTextSize(b.text, b.baseWord * scale) end
        b.LayIcon(iconPx)
        b.icon:SetShown(mode ~= "word")
        if mode == "word" then
            b.text:ClearAllPoints()
            b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
        end
    end
end

local function buttonsGone(drop)
    return yourPick(drop) ~= nil or drop.done == true
end

-- The button row folds once they're gone, unless the look says to keep its
-- room for now (the stack does while the mouse is on a card above this one,
-- so nothing slides under the mouse).
local function buttonsFold(card, drop, look)
    if not buttonsGone(drop) then return false end
    return not (look and look.keepRoom and look.keepRoom(card))
end

local function layButtons(card, drop, settings, first)
    local size = settings.buttonSize or 24
    local shown = {}
    for _, kind in ipairs(RollCard.KINDS) do
        local b = card.buttons[kind]
        local on
        if kind == "need" or kind == "pass" then on = true
        elseif kind == "greed" then on = not drop.can.transmog
        elseif kind == "transmog" then on = drop.can.transmog
        elseif kind == "disenchant" then on = drop.can.disenchant end
        b:SetShown(on and true or false)
        if on then
            shown[#shown + 1] = b
            local can = kind == "pass" or drop.can[kind == "transmog" and "transmog" or kind]
            local reasonID = drop.reasons[kind]
            b.reason = (not can and type(reasonID) == "number" and reasonID > 0) and _G["LOOT_ROLL_INELIGIBLE_REASON" .. reasonID] or nil
            if (not can) ~= (b.off == true) then b.SetOff(not can) end
            b:SetHeight(size)
            if settings.icons == "game" and kind ~= "disenchant" then
                b.SetIcon("lootroll-toast-icon-" .. kind .. "-up", true)
            else
                b.SetIcon("roll-" .. kind .. ".png")
            end
            -- Pressed shows at once, the bind box asking too.
            b.SetActive(drop.mine == kind or drop.pending == kind)
            -- Once you've picked (or the roll is over) the buttons fade out and
            -- take no clicks, and their row folds. Set on every fill, so a card
            -- reused for a new roll always starts with every button whole.
            local gone = yourPick(drop) ~= nil or drop.done == true
            if gone and b.gone ~= gone and GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end
            b.gone = gone
            b:EnableMouse(not gone)
            Motion.AlphaTo(b, gone and 0 or 1, first and 0 or Motion.FAST)
        end
    end
    local P, G = RollCard.PAD, RollCard.GAP
    local width = (card:GetWidth() or 260) - 2 * P
    local each = (width - G * (#shown - 1)) / math.max(1, #shown)
    for i, b in ipairs(shown) do
        b:ClearAllPoints()
        b:SetWidth(each)
        b:SetPoint("TOPLEFT", card.buttonBox, "TOPLEFT", P + (i - 1) * (each + G), -4)
    end
    fitWords(shown, each, size - 8, settings.buttonWords ~= false)
end

-- The line saying where the roll stands, whole: a long one ("Naharian ganó con Codicia 85.
-- Sacaste 40.") shrinks (to SUM_MIN of its size), and one still too long takes more
-- rows, its box growing by what they need (card.sumExtra).
local function fitSum(card)
    local fs = card.sum
    local text = fs:GetText()
    if type(text) ~= "string" or DUI.IsSecret(text) then return end
    local P = RollCard.PAD
    local pips = card.ticks:IsShown()
    -- Hidden pips keep their width, so once they're gone the line runs to the
    -- card's edge instead of stopping where they were.
    if card.sumPips ~= pips then
        card.sumPips = pips
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", card.sumBox, "LEFT", P, 0)
        if pips then fs:SetPoint("RIGHT", card.ticks, "LEFT", -RollCard.TICKS_GAP, 0)
        else fs:SetPoint("RIGHT", card.sumBox, "RIGHT", -P, 0) end
    end
    local ticks = pips and (card.ticks:GetWidth() + RollCard.TICKS_GAP) or 0
    local room = (card:GetWidth() or 0) - 2 * P - ticks
    if room <= 0 then return end
    local key = table.concat({ text, math.floor(room + 0.5) }, "|")
    if card.sumKey == key then return end
    card.sumKey = key
    local size = Style.SIZE.small
    fs:SetWordWrap(false)
    fs:SetMaxLines(0)
    Style.SetTextSize(fs, size)
    local wide = fs:GetUnboundedStringWidth()
    local extra = 0
    if type(wide) == "number" and not DUI.IsSecret(wide) and wide > room then
        size = size * math.max(RollCard.SUM_MIN, room / wide)
        Style.SetTextSize(fs, size)
        wide = fs:GetUnboundedStringWidth()
        if type(wide) == "number" and wide > room then
            fs:SetWordWrap(true)
            fs:SetMaxLines(RollCard.SUM_LINES)
            local h = fs:GetStringHeight()
            if type(h) ~= "number" or h <= 0 then h = 2 * (size + 3) end
            extra = math.max(0, math.ceil(h + 8 - RollCard.SUM))
        end
    end
    card.sumExtra = extra
    easeBox(card, card.sumBox, RollCard.SUM + extra, 0)
end

-- What a card would measure, settled.
function RollCard.Height(card, look)
    local drop, s = card.drop, look.settings
    local h = RollCard.HEAD + RollCard.TIMER + RollCard.SUM + RollCard.FOOT
    if not drop then return h + (s.buttonSize or 24) + 8 end
    return h + (card.buttonRoom or 0) + (card.nameExtra or 0) + (card.sumExtra or 0) + (card.groupH or 0)
end

local function qualityColor(drop)
    return ns.LootRoll.QualityColor(drop.quality) or { Style.INK.VALUE[1], Style.INK.VALUE[2], Style.INK.VALUE[3] }
end

-- A top corner fades from the line's color at its top to its side's color at
-- its bottom, so the line runs down into the side with no hard edge. The side
-- has just been painted with the shell's own colors.
local function fadeCorner(corner, side, c)
    local r, g, b, a = side:GetVertexColor()
    if type(r) ~= "number" then r, g, b, a = c[1], c[2], c[3], 1 end
    corner:SetVertexColor(1, 1, 1, 1)
    Style.Gradient(corner, "VERTICAL", r, g, b, a or 1, c[1], c[2], c[3], 1)
end

-- The quality line is the card's top edge: no border line runs above it, and
-- the top corners take its two ends so it rounds into the sides. Painting the
-- shell puts the corners back to the border's, so this runs on every fill and
-- after every paint of the shell (painting: the shell has just been painted).
function topEdge(card, drop, painting)
    local s = Style.GetShell(card)
    local b = s and s.border
    if not (b and b.TOP) then return end
    local on = card.line:IsShown()
    b.TOP:SetAlpha(on and 0 or 1)
    local tint = on and not owned("line")
    local was = card.cornersTinted
    card.cornersTinted = tint
    if tint then
        local lo, hi = DUI.Gradients.PairFrom(qualityColor(drop))
        local a, z = DUI.Gradients.PaintRGBOf(lo, hi)
        fadeCorner(b.TOPLEFT, b.LEFT, a)
        fadeCorner(b.TOPRIGHT, b.RIGHT, z)
    elseif was and not painting then
        Style.PaintShellColors(s)
    end
end

-- The item's quality on the icon's edge, the name and the top line.
local function paintHead(card, drop)
    local color = qualityColor(drop)
    ns.Kit.Paint(ns.Kit.ShellOf(card.icon), color)
    if not owned("name") then DUI.Palette.Paint(card.name, "SetTextColor", color, 1) end
    if not owned("line") then
        local lo, hi = DUI.Gradients.PairFrom(color)
        DUI.Gradients.PaintPair(card.line, lo, hi)
    end
end

-- The item's name in the room beside the icon, whole: a long one shrinks (to NAME_MIN of its
-- size), and one still too long takes a second row. The head grows by what the second row
-- needs (card.nameExtra) and the name and sub line sit centered in it together.
local function fitName(card)
    local fs, name = card.name, card.drop and card.drop.name
    if type(name) ~= "string" or DUI.IsSecret(name) then return end
    local icon = RollCard.ICON
    local P = RollCard.PAD
    local dupW = card.dup:GetText() ~= "" and (card.dup:GetStringWidth() or 0) or 0
    local room = (card:GetWidth() or 0) - 3 * P - icon - 6 - dupW
    local base = RollCard.HEAD
    local key = table.concat({ name, math.floor(room + 0.5), math.floor(dupW + 0.5) }, "|")
    if card.nameKey == key or room <= 0 then return end
    card.nameKey = key
    local size = Style.SIZE.body
    fs:SetWordWrap(false)
    fs:SetMaxLines(0)
    Style.SetTextSize(fs, size)
    local wide = fs:GetUnboundedStringWidth()
    local wrapped = false
    if type(wide) == "number" and not DUI.IsSecret(wide) and wide > room then
        size = size * math.max(RollCard.NAME_MIN, room / wide)
        Style.SetTextSize(fs, size)
        wide = fs:GetUnboundedStringWidth()
        wrapped = type(wide) == "number" and wide > room
    end
    fs:ClearAllPoints()
    local extra = 0
    if wrapped then
        fs:SetWordWrap(true)
        fs:SetMaxLines(2)
        fs:SetWidth(room)
        local nameH, subH = fs:GetStringHeight(), card.sub:GetStringHeight()
        if type(nameH) ~= "number" or nameH <= 0 then nameH = 2 * (size + 3) end
        if type(subH) ~= "number" or subH <= 0 then subH = Style.SIZE.small + 3 end
        local block = nameH + 3 + subH
        extra = math.max(0, math.ceil(block + 2 * RollCard.NAME_PAD - base))
        local top = (base + extra - block) / 2
        fs:SetPoint("TOPLEFT", card.head, "TOPLEFT", 2 * P + icon, -top)
    else
        fs:SetWidth(0)
        fs:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", P, 0)
        fs:SetPoint("RIGHT", card.dup, "LEFT", -6, 0)
    end
    card.head:SetHeight(base + extra)
    if (card.nameExtra or 0) ~= extra then
        card.nameExtra = extra
        card:SetHeight(RollCard.LiveHeight(card))
        if card.onHeight then card.onHeight(card) end
    end
end

function RollCard.Fill(card, drop, look)
    local s = look.settings
    local first = card.drop ~= drop
    card.drop, card.look = drop, look
    if s.width then card:SetWidth(s.width) end

    -- Item, quality and sub line.
    local color = qualityColor(drop)
    if first then
        card.icon.icon:SetTexture(DUI.Art(drop.icon))
        card.name:SetText(drop.name)
        card.nameKey = nil
        card.sub:SetText(ns.LootRoll.Sub(ns.LootRoll.Words(drop.link), drop.bop))
        paintHead(card, drop)
        -- A new roll on this card: no lines from the last one.
        for _, g in pairs(card.groups) do g.frame:Hide(); g.y = nil end
        card.shone = nil
        card.opened = nil
    end
    card.line:SetShown(s.qualityLine ~= false)
    topEdge(card, drop)
    local i, n
    if drop.twin then i, n = drop.twin[1], drop.twin[2] else i, n = ns.RollData.TwinIndex(drop) end
    card.dup:SetText((s.twins ~= false and n > 1) and RollCard.TEXT.twin:format(i, n) or "")

    -- Timer, buttons, who picked what, summary.
    local dur = first and 0 or nil
    easeBox(card, card.timerBox, RollCard.TIMER, 0)
    card.bar:SetShown(not drop.done)
    card.time:SetShown(s.timerText ~= false and not drop.done)
    RollCard.Tick(card, GetTime())
    if drop.done and card.timer.low then
        -- Over while time was low: the pulse stops with it.
        card.timer.low, card.timer.painted = nil, nil
        Motion.Tween(card.timer, 0, 0, 0)
        card.bar.fill:SetAlpha(1)
    end
    layButtons(card, drop, s, first)
    local open = card.opened or everyoneIn(drop)
    card.ticks:SetShown(not open)
    if open then
        card.groupH = layGroups(card, drop, s, first)
    else
        layTicks(card, drop)
        card.groupH = 0
        for _, g in pairs(card.groups) do g.frame:Hide(); g.y = nil end
        wipe(card.shownGroups)
    end
    local row = (s.buttonSize or 24) + 8
    if not buttonsGone(drop) then
        card.buttonRoom, card.openGroupH = row, card.groupH
    elseif buttonsFold(card, drop, look) then
        card.buttonRoom = 0
    else
        -- Kept: the lines below take the buttons' room as they grow, so the
        -- card's size holds.
        card.buttonRoom = math.max(0, row - (card.groupH - (card.openGroupH or card.groupH)))
    end
    easeBox(card, card.buttonBox, card.buttonRoom, dur or Motion.NORMAL)
    easeBox(card, card.groupBox, card.groupH, dur or Motion.NORMAL)
    card.sum:SetText(summary(drop))
    if card.headH ~= RollCard.HEAD then
        card.headH = RollCard.HEAD
        card.head:SetHeight(RollCard.HEAD)
        card.icon:SetSize(RollCard.ICON, RollCard.ICON)
    end
    fitName(card)
    fitSum(card)
    easeBox(card, card.sumBox, RollCard.SUM + (card.sumExtra or 0), 0)

    -- A light crosses the card once it's won, twice when it's yours.
    if drop.winner and not card.shone and s.winShine ~= false then
        card.shone = true
        local me = drop.players[drop.winner]
        local function shine(times)
            Motion.Sweep(card.sweep, card, { width = 110, dur = 0.7, alpha = 0.45, color = color,
                done = times > 1 and function() shine(times - 1) end or nil })
        end
        shine(me and me.self and 2 or 1)
    end
    card:SetHeight(RollCard.LiveHeight(card))
    RollCard.Told(card, drop)
end

-- ---------------------------------------------------------------------
-- Other addons (DaylightUI.API kind "rollcard", unit = the roll's id)
-- ---------------------------------------------------------------------

-- The card's pieces by name, for a plugin's Paint. rows are the pick lines
-- shown, in order.
function RollCard.Parts(card)
    local parts = card.parts or { buttons = {}, rows = {} }
    card.parts = parts
    parts.card, parts.line, parts.icon, parts.name, parts.sub = card, card.line, card.icon.icon, card.name, card.sub
    parts.summary, parts.bar, parts.time = card.sum, card.bar, card.time
    for kind, b in pairs(card.buttons) do parts.buttons[kind] = b end
    local rows = parts.rows
    for i, g in ipairs(card.shownGroups) do
        local r = rows[i] or {}
        rows[i] = r
        r.frame, r.name, r.pick, r.kind = g.frame, g.text, g.icon, g.kind
    end
    for i = #card.shownGroups + 1, #rows do rows[i] = nil end
    return parts
end

-- What the card shows, as plain copies: a plugin can keep or change them
-- without touching the roll itself.
function RollCard.Info(card)
    local d = card.drop
    if not d then return nil end
    local info = card.paintInfo or {}
    card.paintInfo = info
    wipe(info)
    info.rollID, info.link, info.itemID, info.quality = d.rollID, d.link, d.itemID, d.quality
    info.done, info.mine, info.sample = d.done == true, d.mine, d.sample == true
    info.timeLow = (not d.done and card.timer.low) and true or false
    local w = d.winner and d.players[d.winner]
    info.winner = w and (w.name or w.first) or nil
    info.players = {}
    for _, p in ipairs(ns.RollData.Sorted(d, "best")) do
        info.players[#info.players + 1] = { name = p.name or p.first, class = p.class, pick = p.pick,
            roll = p.roll, self = p.self == true, winner = d.winner == p.key }
    end
    return info
end

-- Tells the API the card was filled: made the first time, a new roll after,
-- then each plugin painting cards paints it.
function RollCard.Told(card, drop)
    local R = DUI.APIReport
    if not R then return end
    local painting = R.Painting("rollcard")
    local info = painting and RollCard.Info(card) or nil
    R.SetInfo(card, info)
    local preview = (card.sample or drop.sample) and true or false
    if not card.told then
        card.told = true
        R.Made("rollcard", card, drop.rollID, preview)
    else
        R.Unit("rollcard", card, drop.rollID, preview)
        if painting then R.Painted("rollcard", card, info) end
    end
    if R.Wants("FrameStyled") then R.Styled("rollcard", card, preview) end
end

-- A plugin's claim began or ended: Daylight UI's colors go back on.
function RollCard.Repaint(card)
    if not card.drop then return end
    paintHead(card, card.drop)
    topEdge(card, card.drop)
    card.timer.painted = nil
    RollCard.Tick(card, GetTime())
end

if DUI.APIReport and DUI.APIReport.Parts then
    DUI.APIReport.Parts("rollcard", RollCard.Parts)
    DUI.APIReport.Info("rollcard", RollCard.Info)
    DUI.APIReport.Repainter("rollcard", RollCard.Repaint)
end

-- The time bar and seconds, run by the stack's one driver while picking.
function RollCard.Tick(card, now)
    local drop = card.drop
    if not drop or drop.done then return end
    local left = math.max(0, drop.start + drop.duration - now)
    card.bar:SetMinMaxValues(0, drop.duration)
    card.bar:SetValue(left)
    local secs = math.ceil(left)
    if secs ~= card.secs then
        card.secs = secs
        card.time:SetText(secs .. "s")
    end
    local r = card.timer
    local low = drop.duration > 0 and left / drop.duration <= ns.LootRoll.WARN_AT
    -- Every tick, so a new accent or theme reaches a roll already up (only while rolls show).
    Style.InkText(card.time, low and "WARN" or "pop")
    if low ~= r.low or r.painted == nil then
        local was = r.painted
        r.low, r.painted = low, true
        if not owned("bar") then ns.LootRoll.PaintTimer(r) end
        ns.LootRoll.Breathe(r, true)
        -- Time running low is news to a plugin painting the timer itself.
        local R = DUI.APIReport
        if was and card.told and R and R.Painting("rollcard") then R.Painted("rollcard", card, RollCard.Info(card)) end
    end
end
