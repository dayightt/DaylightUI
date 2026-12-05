-- One loot roll, drawn: the item, the time left, your roll buttons, a line
-- saying where the roll stands, and the group under it (each player's pick and
-- roll, best first, the winner lit). Compact, the list folds into a row of
-- ticks. Built once per card and filled again on every change: only what
-- changed moves.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L
local Style, Motion, Pixel = DUI.Style, DUI.Motion, DUI.Pixel

local RollCard = {
    PAD = 8,
    ICON = 30,
    HEAD = 44,     -- item, name and sub line
    BUTTON_PAD = 6, -- inside a roll button, each side of its icon and word
    WORD_MIN = 0.75, -- the words in the buttons shrink this far before they leave the icons alone
    NAME_PAD = 6,   -- above and below the name and sub line when the name takes two rows
    NAME_MIN = 0.8, -- a long item name shrinks this far before it wraps onto a second row
    SUM_MIN = 0.85, -- the least the summary line shrinks to before it takes a second row
    NUM_W = 36,    -- the room for a roll's number on a list row
    TIMER = 8,     -- the time bar, while picking
    SUM = 18,      -- the line saying where the roll stands
    HEAD_SMALL = 36, -- a compact card's head
    ICON_SMALL = 24,
    ROW = 20,      -- one player in the list
    FOOT = 6,
    PICK = 14,     -- a row's pick icon
    GAP = 5,       -- between the roll buttons
    TICK_W = 4,
    TICK_GAP = 3,
    DIM = 0.6,     -- a player who passed
    ROLL_BAR = 48, -- a row's roll bar at 100
    WASH = 0.14,   -- the winner row's accent wash
    -- Bar colors by pick, the roll buttons' icon colors.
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
        waiting = L["Waiting on %d"],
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
        choosing = L["choosing"],
        you = L["you"],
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

-- A pick's icon: Daylight UI's art, or the game's when picked in the options
-- (it has none for Disenchant).
local function setPickIcon(tex, kind, settings)
    if settings.icons == "game" and kind ~= "disenchant" then
        tex:SetAtlas("lootroll-toast-icon-" .. kind .. "-up")
    else
        tex:SetTexture(DUI.MEDIA .. "roll-" .. kind .. ".png")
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
    card.clicked = true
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

function RollCard.New(parent)
    local W, Kit = DUI.Widgets, ns.Kit
    local P = RollCard.PAD
    local card = CreateFrame("Frame", nil, parent)
    card:SetSize(260, RollCard.HEAD)
    Style.Shell(card, { window = true })
    card.boxes = {}

    -- The quality pair along the top, inside the border.
    local edge = Pixel.Px(card, 1)
    card.line = card:CreateTexture(nil, "OVERLAY", nil, 6)
    card.line:SetTexture("Interface\\Buttons\\WHITE8X8")
    card.line:SetPoint("TOPLEFT", card, "TOPLEFT", edge, -edge)
    card.line:SetPoint("TOPRIGHT", card, "TOPRIGHT", -edge, -edge)
    card.line:SetHeight(Pixel.Px(card, ns.LootRoll.LINE))

    -- The light that crosses a won roll.
    card.sweep = card:CreateTexture(nil, "OVERLAY", nil, 7)
    card.sweep:SetTexture(DUI.MEDIA .. "glow.png")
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
    icon:SetScript("OnEnter", itemTip)
    icon:SetScript("OnLeave", function(self)
        self.UpdateTooltip = nil
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        RollCard.PieceLeft(card)
    end)
    icon:SetScript("OnClick", function() if card.drop then DUI.Win.Parts.ItemClick(card.drop.link) end end)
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

    -- Time left: a thin bar and the seconds.
    card.timerBox = box(card, head)
    card.time = Style.Text(card.timerBox, Style.SIZE.tiny, "RIGHT")
    card.time:SetPoint("RIGHT", card.timerBox, "RIGHT", -P, 0)
    card.bar = W.Bar(card.timerBox, W.BAR_H)
    card.bar:SetPoint("LEFT", card.timerBox, "LEFT", P, 0)
    card.bar:SetPoint("RIGHT", card.timerBox, "RIGHT", -(P + 28), 0)
    card.timer = { bar = card.bar }

    -- Your roll buttons, folding away once you've picked.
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

    card.sumBox = box(card, card.buttonBox)
    -- The ticks of a compact card sit at the right end of the summary line.
    card.ticks = CreateFrame("Frame", nil, card.sumBox)
    card.ticks:SetPoint("TOPRIGHT", card.sumBox, "TOPRIGHT", -P, 0)
    card.ticks:SetPoint("BOTTOMRIGHT", card.sumBox, "BOTTOMRIGHT", -P, 0)
    card.ticks:SetWidth(1)
    card.tickBars = {}
    card.sum = Style.Text(card.sumBox, Style.SIZE.small, "LEFT")
    card.sum:SetPoint("LEFT", card.sumBox, "LEFT", P, 0)
    card.sum:SetPoint("RIGHT", card.ticks, "LEFT", -8, 0)
    card.sum:SetWordWrap(false)
    Style.InkText(card.sum, "LABEL")

    card.list = box(card, card.sumBox)
    card.rows = {}
    card.rowOf = {}
    card.freeRows = {}
    return card
end

-- A row for one player, kept for them so a new order glides each row to its
-- new place.
local function rowFor(card, key)
    local row = card.rowOf[key]
    if row then return row end
    row = table.remove(card.freeRows)
    if row then
        card.rowOf[key] = row
        row.key = key
        return row
    end
    local W, P = DUI.Widgets, RollCard.PAD
    local f = CreateFrame("Frame", nil, card.list)
    f:SetHeight(RollCard.ROW)
    f:SetPoint("LEFT", card.list, "LEFT", 0, 0)
    f:SetPoint("RIGHT", card.list, "RIGHT", 0, 0)
    row = { frame = f }
    row.wash = f:CreateTexture(nil, "BACKGROUND")
    row.wash:SetTexture("Interface\\Buttons\\WHITE8X8")
    row.wash:SetAllPoints(f)
    row.wash:Hide()
    row.sweep = f:CreateTexture(nil, "OVERLAY")
    row.sweep:SetTexture(DUI.MEDIA .. "glow.png")
    row.sweep:SetBlendMode("ADD")
    row.sweep:SetHeight(RollCard.ROW * 1.6)
    row.sweep:Hide()
    row.pick = f:CreateTexture(nil, "ARTWORK")
    row.pick:SetSize(RollCard.PICK, RollCard.PICK)
    row.pick:SetPoint("LEFT", f, "LEFT", P, 0)
    row.num = Style.Text(f, Style.SIZE.small, "RIGHT")
    row.num:SetPoint("RIGHT", f, "RIGHT", -P, 0)
    row.num:SetWidth(RollCard.NUM_W)
    row.bar = W.Bar(f, W.BAR_H)
    row.bar:SetWidth(RollCard.ROLL_BAR)
    row.bar:SetPoint("RIGHT", row.num, "LEFT", -6, 0)
    row.name = Style.Text(f, Style.SIZE.small, "LEFT")
    row.name:SetPoint("LEFT", row.pick, "RIGHT", 6, 0)
    row.name:SetWordWrap(false)
    row.tag = Style.Text(f, Style.SIZE.tiny, "LEFT")
    row.tag:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
    row.tag:SetPoint("RIGHT", row.bar, "LEFT", -6, 0)
    Style.InkText(row.tag, "LABEL")
    card.rowOf[key] = row
    row.key = key
    return row
end

local function paintRow(card, row, p, drop, settings, first)
    local won = drop.winner == p.key
    row.name:SetText(shownName(p, drop))
    row.name:SetTextColor(Style.ClassTextColor(p.class))
    local tag = (p.self and RollCard.TEXT.you) or (p.hasOne and not won and RollCard.TEXT.hasOne) or ""
    row.tag:SetText(tag)
    Style.InkText(row.tag, p.hasOne and not p.self and "VALUE" or "LABEL")

    -- A new pick pops in.
    local pick = p.pick
    if pick ~= row.shownPick then
        row.shownPick = pick
        if pick then
            setPickIcon(row.pick, pick, settings)
            row.pick:Show()
            if not first then Motion.Pop(row.pick, 0.6, Motion.FAST) end
        else
            row.pick:Hide()
        end
    end

    if p.roll then
        Motion.CountTo(row.num, p.roll, tostring, first and 0 or Motion.SLOW)
        Style.InkText(row.num, won and "pop" or "VALUE")
    else
        row.num.__duiCountKey = nil
        row.num:SetText(pick and "" or RollCard.TEXT.choosing)
        Style.InkText(row.num, "LABEL")
    end
    -- The number's room is a roll's (up to 100); "choosing" in a longer language
    -- ("eligiendo") takes what it needs rather than ending in "...".
    local numW = RollCard.NUM_W
    if not p.roll and not pick then
        local w = row.num:GetUnboundedStringWidth()
        if type(w) == "number" and not DUI.IsSecret(w) then numW = math.max(numW, math.ceil(w) + 2) end
    end
    row.num:SetWidth(numW)

    local showBar = settings.rollBars ~= false and p.roll ~= nil
    row.bar:SetShown(showBar)
    if showBar then
        row.bar:SetMinMaxValues(0, 100)
        Style.SetBarValue(row.bar, p.roll, first)
        if won then DUI.Widgets.BarAccent(row.bar)
        else
            local c = RollCard.COLORS[pick] or Style.INK.LABEL
            DUI.Widgets.BarFrom(row.bar, c[1], c[2], c[3])
        end
    end

    row.frame:SetAlpha(pick == "pass" and RollCard.DIM or 1)
    row.lit = won or nil
    row.wash:SetShown(won)
    if won then Style.PaintAccent(row.wash, RollCard.WASH) end
    if won and not row.shone and settings.winShine ~= false then
        row.shone = true
        local times = p.self and 2 or 1
        local function shine(n)
            Motion.Sweep(row.sweep, row.frame, { width = 90, dur = 0.7, alpha = 0.5,
                done = n > 1 and function() shine(n - 1) end or nil })
        end
        shine(times)
    end
end

-- The players shown, in order: the best few, and always you. A raid or
-- battleground roll listing all forty filled the screen; the summary line
-- above already counts the rest.
RollCard.MAX_ROWS = 8
local function listed(drop, settings)
    local out, me = {}, nil
    for _, p in ipairs(ns.RollData.Sorted(drop, settings.sort)) do
        if settings.showPass ~= false or p.pick ~= "pass" then
            if #out < RollCard.MAX_ROWS then out[#out + 1] = p
            elseif p.self then me = p end
        end
    end
    if me then out[#out] = me end
    return out
end

local function layRows(card, drop, settings, first)
    local players = listed(drop, settings)
    local keep = {}
    wipe(card.rows)
    for i, p in ipairs(players) do
        local row = rowFor(card, p.key)
        keep[p.key] = true
        card.rows[i] = row
        local y = -(i - 1) * RollCard.ROW
        if row.y and row.y ~= y and not first then Motion.Glide(row.frame, 0, row.y - y, Motion.SLOW) end
        row.y = y
        row.frame:ClearAllPoints()
        row.frame:SetPoint("TOPLEFT", card.list, "TOPLEFT", 0, y)
        row.frame:SetPoint("TOPRIGHT", card.list, "TOPRIGHT", 0, y)
        row.frame:Show()
        paintRow(card, row, p, drop, settings, first)
    end
    for key, row in pairs(card.rowOf) do
        if not keep[key] then row.frame:Hide(); row.y = nil end
    end
    return #players
end

-- A row of ticks, one per player: tall for a high roll, faint for Greed,
-- flat for Pass, a dot while choosing.
local function layTicks(card, drop)
    local players = ns.RollData.Sorted(drop, "best")
    local x = 0
    for i, p in ipairs(players) do
        local t = card.tickBars[i]
        if not t then
            t = card.ticks:CreateTexture(nil, "ARTWORK")
            t:SetTexture("Interface\\Buttons\\WHITE8X8")
            card.tickBars[i] = t
        end
        local h = 3
        if p.roll then h = 4 + 8 * math.min(100, p.roll) / 100
        elseif p.pick and p.pick ~= "pass" then h = 6 end
        if p.pick == "pass" then h = 2 end
        t:SetSize(RollCard.TICK_W, h)
        t:ClearAllPoints()
        t:SetPoint("BOTTOMLEFT", card.ticks, "LEFT", x, -5)
        local c = RollCard.COLORS[p.pick] or Style.INK.LABEL
        if drop.winner == p.key then
            local r, g, b = Style.Accent()
            t:SetVertexColor(r, g, b, 1)
        else
            t:SetVertexColor(c[1], c[2], c[3], (p.pick == "greed" and 0.55) or (p.pick and 1) or 0.4)
        end
        t:Show()
        x = x + RollCard.TICK_W + RollCard.TICK_GAP
    end
    for i = #players + 1, #card.tickBars do card.tickBars[i]:Hide() end
    card.ticks:SetWidth(math.max(1, x - RollCard.TICK_GAP))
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

local function layButtons(card, drop, settings)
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
            b.SetActive(drop.mine == kind or drop.pending == kind)
            -- Once you've picked, every button fades out at once and takes no
            -- clicks (the line above says what you picked); the row itself
            -- folds when the card may change size.
            -- Asked every time, not only when the pick changes: a button left
            -- faded from an earlier roll stayed invisible on a new one.
            local gone = yourPick(drop) ~= nil
            if gone and b.gone ~= gone and GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end
            b.gone = gone
            b:EnableMouse(not gone)
            Motion.AlphaTo(b, gone and 0 or 1, Motion.FAST)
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
-- Sacaste 40.") shrinks (to SUM_MIN of its size), and one still too long takes a second
-- row, its box growing by what that needs (card.sumExtra).
local function fitSum(card, ticks)
    local fs = card.sum
    local text = fs:GetText()
    if type(text) ~= "string" or DUI.IsSecret(text) then return end
    local P = RollCard.PAD
    local room = (card:GetWidth() or 0) - P - 8 - (ticks and (card.ticks:GetWidth() + P) or P)
    if room <= 0 then return end
    local key = table.concat({ text, tostring(ticks), math.floor(room + 0.5) }, "|")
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
            fs:SetMaxLines(2)
            local h = fs:GetStringHeight()
            if type(h) ~= "number" or h <= 0 then h = 2 * (size + 3) end
            extra = math.max(0, math.ceil(h + 8 - RollCard.SUM))
        end
    end
    card.sumExtra = extra
    easeBox(card, card.sumBox, RollCard.SUM + extra, 0)
end

-- Still waiting on your pick: the card stays small, its list only a row of
-- ticks, so your buttons are what you see.
local function yourTurn(drop)
    return drop ~= nil and not (yourPick(drop) or drop.done or drop.watch)
end

-- Whether the group list shows: the stack says so with look.open (a click
-- opens it before your pick too); on its own, a full card shows it once
-- you've picked.
function RollCard.ListOpen(look, drop)
    if look.settings.list == "off" then return false end
    if look.open ~= nil then return look.open == true end
    return look.mode == "full" and not yourTurn(drop)
end

-- What a card would measure, settled.
function RollCard.Height(card, look)
    local drop, s = card.drop, look.settings
    local open = RollCard.ListOpen(look, drop)
    local small = (look.mode == "compact" or yourTurn(drop)) and not open
    local h = (small and RollCard.HEAD_SMALL or RollCard.HEAD) + RollCard.SUM + RollCard.FOOT
    if not drop then return h end
    h = h + (card.nameExtra or 0) + (card.sumExtra or 0)
    if not drop.done then h = h + RollCard.TIMER end
    if not drop.done and not yourPick(drop) then h = h + (s.buttonSize or 24) + 8 end
    if open then h = h + #listed(drop, s) * RollCard.ROW end
    return h
end

local function qualityColor(drop)
    return ns.LootRoll.QualityColor(drop.quality) or { Style.INK.VALUE[1], Style.INK.VALUE[2], Style.INK.VALUE[3] }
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
local function fitName(card, small)
    local fs, name = card.name, card.drop and card.drop.name
    if type(name) ~= "string" or DUI.IsSecret(name) then return end
    local icon = small and RollCard.ICON_SMALL or RollCard.ICON
    local P = RollCard.PAD
    local dupW = card.dup:GetText() ~= "" and (card.dup:GetStringWidth() or 0) or 0
    local room = (card:GetWidth() or 0) - 3 * P - icon - 6 - dupW
    local base = small and RollCard.HEAD_SMALL or RollCard.HEAD
    local key = table.concat({ name, tostring(small), math.floor(room + 0.5), math.floor(dupW + 0.5) }, "|")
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
        card.icon.icon:SetTexture(drop.icon)
        card.name:SetText(drop.name)
        card.nameKey = nil
        card.sub:SetText(ns.LootRoll.Sub(ns.LootRoll.Words(drop.link), drop.bop))
        paintHead(card, drop)
        -- A new roll on this card: its rows go back to be reused for the new players.
        for key, row in pairs(card.rowOf) do
            row.frame:Hide()
            row.y, row.shone, row.shownPick = nil, nil, nil
            row.num.__duiCountKey = nil
            card.rowOf[key] = nil
            card.freeRows[#card.freeRows + 1] = row
        end
        card.shone = nil
    end
    card.line:SetShown(s.qualityLine ~= false)
    local i, n
    if drop.twin then i, n = drop.twin[1], drop.twin[2] else i, n = ns.RollData.TwinIndex(drop) end
    card.dup:SetText((s.twins ~= false and n > 1) and RollCard.TEXT.twin:format(i, n) or "")

    -- Timer, buttons, summary. Held (the mouse on the rolls), the card keeps
    -- its size: the timer and your buttons stay until the mouse moves off.
    local dur = first and 0 or nil
    local hold = look.hold and not first
    local function size(box, to)
        if hold and box.goal ~= nil then return box.goal end
        return to
    end
    easeBox(card, card.timerBox, size(card.timerBox, drop.done and 0 or RollCard.TIMER), dur or Motion.NORMAL)
    card.time:SetShown(s.timerText ~= false)
    RollCard.Tick(card, GetTime())
    if drop.done and card.timer.low then
        -- Over while time was low: the pulse stops with it.
        card.timer.low, card.timer.painted = nil, nil
        Motion.Tween(card.timer, 0, 0, 0)
        card.bar.fill:SetAlpha(1)
    end
    layButtons(card, drop, s)
    easeBox(card, card.buttonBox, size(card.buttonBox, (drop.done or yourPick(drop)) and 0 or (s.buttonSize or 24) + 8), dur or Motion.NORMAL)
    easeBox(card, card.sumBox, RollCard.SUM + (card.sumExtra or 0), 0)
    card.sum:SetText(summary(drop))

    -- The list or the ticks.
    local open = RollCard.ListOpen(look, drop)
    -- Held, a pick just made doesn't grow a full card's head yet.
    local turn = yourTurn(drop)
    if hold and card.turn ~= nil then turn = card.turn else card.turn = turn end
    local small = (look.mode == "compact" or turn) and not open
    -- With the list shut, the ticks say how the group stands.
    local ticks = not open and s.ticks ~= false
    card.ticks:SetShown(ticks)
    if ticks then layTicks(card, drop) else card.ticks:SetWidth(1) end
    -- Compact, the head is smaller too.
    local headH = small and RollCard.HEAD_SMALL or RollCard.HEAD
    if card.headH ~= headH then
        card.headH = headH
        card.head:SetHeight(headH)
        local size = small and RollCard.ICON_SMALL or RollCard.ICON
        card.icon:SetSize(size, size)
    end
    fitName(card, small)
    fitSum(card, ticks)
    local count = 0
    if open then count = layRows(card, drop, s, first)
    else
        for _, row in pairs(card.rowOf) do row.frame:Hide() end
        wipe(card.rows)
    end
    easeBox(card, card.list, count * RollCard.ROW, dur or Motion.SLOW)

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

-- The card's pieces by name, for a plugin's Paint. rows are the players shown
-- in the open list, best first.
function RollCard.Parts(card)
    local parts = card.parts or { buttons = {}, rows = {} }
    card.parts = parts
    parts.card, parts.line, parts.icon, parts.name, parts.sub = card, card.line, card.icon.icon, card.name, card.sub
    parts.summary, parts.bar, parts.time = card.sum, card.bar, card.time
    for kind, b in pairs(card.buttons) do parts.buttons[kind] = b end
    local rows = parts.rows
    for i, row in ipairs(card.rows) do
        local r = rows[i] or {}
        rows[i] = r
        r.frame, r.name, r.roll, r.bar, r.pick, r.tag = row.frame, row.name, row.num, row.bar, row.pick, row.tag
        local p = card.drop and card.drop.players[row.key]
        r.player = p and (p.name or p.first) or nil
    end
    for i = #card.rows + 1, #rows do rows[i] = nil end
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
