-- Retail's Stats tab: your main stats beside the item level, a colored bar for each
-- of the others as long as it is against your highest, what your gear still needs,
-- and how far this week is.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
if not DUI.IS_RETAIL then ns.StatColumn = false; return end   -- false, not missing: Module.lua lists it
local L = DUI.L
local Style, Motion = DUI.Style, DUI.Motion

local Column = {}
ns.StatColumn = Column

Column.PAD, Column.TOP = 16, 4
Column.HERO_W, Column.HERO_ROW, Column.HERO_ROW_TIGHT = 190, 24, 22
Column.HERO_GAP = 6                  -- a main stat's name to its number
Column.BAR, Column.BAR_MIN = 33, 21      -- a tank has ten of them: they thin before the column scrolls
Column.BAR_GAP, Column.BAR_GAP_MIN = 5, 3
Column.LEAN = 0.2493                 -- how far a slanted end runs per unit of height
Column.WORDS = 14                    -- a bar's words in from its ends
Column.HEAD_TOP, Column.HEAD_H, Column.HEAD_BOTTOM = 16, 15, 9
Column.TILE_H, Column.TILE_GAP, Column.TILE_PAD = 53, 6, 10
Column.WEEK_ROW, Column.WEEK_GAP = 18, 7
Column.PIP, Column.PIP_GAP, Column.PIP_GROUP = 15, 4, 6
Column.TRACK = { 1, 1, 1, 0.04 }
Column.PIP_OFF = { 1, 1, 1, 0.08 }
Column.FILL_FROM, Column.FILL_TO = 0.25, 0.8   -- a fill's strength at its two ends
Column.TOP_GUESS = 50                -- the longest bar's percent until a stat could be read

local function rgb(r, g, b) return { r / 255, g / 255, b / 255 } end
Column.COLOR = {
    crit = rgb(199, 90, 120), haste = rgb(208, 162, 76), mastery = rgb(143, 107, 216), versatility = rgb(79, 174, 156),
    leech = rgb(111, 154, 90), avoidance = rgb(95, 134, 184), speed = rgb(184, 160, 92), dodge = rgb(95, 163, 184),
    parry = rgb(184, 122, 92), block = rgb(138, 147, 166),
}

local function hideTip() if type(GameTooltip) == "table" then GameTooltip:Hide() end end

local function hoverable(r, enter)
    r:EnableMouse(true)
    r:SetScript("OnEnter", enter)
    r:SetScript("OnLeave", hideTip)
    r.OnSmartNavSelect, r.OnSmartNavDeselect = enter, hideTip
    DUI.Pad.MakeStop(r)
end

-- The words of a stat ---------------------------------------------------------------

local function words(r, inset)
    r.value = Style.Text(r, Style.SIZE.head, "RIGHT")
    r.value:SetPoint("RIGHT", r, "RIGHT", -inset, 0)
    r.value:SetWordWrap(false)
    r.rating = Style.Text(r, Style.SIZE.tiny, "RIGHT")
    r.rating:SetWordWrap(false)
    Style.InkText(r.rating, "LABEL")
    r.rating:SetPoint("RIGHT", r.value, "LEFT", -ns.CharacterPage.RATING_GAP, 0)
    r.rating:Hide()
    r.label = Style.Text(r, Style.SIZE.head, "LEFT")
    r.label:SetWordWrap(false)
end

-- A number a fight hides is only ever handed on to the text, never measured.
local function fill(r, row, plain)
    r.row = row
    r.label:SetText(row.label)
    ns.Stats.Paint(r.value, row)
    r.rating:SetShown(row.rating ~= nil)
    if row.rating then r.rating:SetText(ns.List.Number(row.rating)) end
    local P = ns.CharacterPage
    local c = row.stale and P.STALE or row.buff == "up" and P.UP or row.buff == "down" and P.DOWN or plain
    DUI.Palette.Paint(r.value, "SetTextColor", c or { Style.Pop() }, 1)
end

local function heroRow(pane, i)
    local r = pane.groups.attributes.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, pane.hero)
    words(r, 0)
    Style.InkText(r.label, "LABEL")
    r.label:SetJustifyH("RIGHT")
    r.label:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.label:SetPoint("RIGHT", r.value, "LEFT", -Column.HERO_GAP, 0)
    hoverable(r, ns.CharacterPage.StatTip)
    pane.groups.attributes.rows[i] = r
    return r
end

local function barRow(pane, i)
    local r = pane.groups.enhancements.rows[i]
    if r then return r end
    r = Style.Bar(pane.content)
    words(r, Column.WORDS)
    Style.InkText(r.label, "TEXT")
    r.label:SetPoint("LEFT", r, "LEFT", Column.WORDS, 0)
    r.label:SetPoint("RIGHT", r.rating, "LEFT", -ns.CharacterPage.RATING_GAP, 0)
    Style.Clip(r, r:GetStatusBarTexture(), "outer", nil, "left")
    Style.Clip(r, Style.BarBack(r), "outer")
    hoverable(r, ns.CharacterPage.StatTip)
    pane.groups.enhancements.rows[i] = r
    return r
end

local function colorBar(r)
    local c = Column.COLOR[r.row.id] or Style.NEUTRAL
    r.painted = r.row.id
    Style.SetBarColor(r, c[1], c[2], c[3])
    local tex = r:GetStatusBarTexture()
    if tex.SetGradient and CreateColor then
        tex:SetVertexColor(1, 1, 1, 1)
        Style.Gradient(tex, "HORIZONTAL", c[1], c[2], c[3], Column.FILL_FROM, c[1], c[2], c[3], Column.FILL_TO)
    end
    local t = Column.TRACK
    Style.BarBack(r):SetVertexColor(t[1], t[2], t[3], t[4])
end

-- Headings, tiles and the week ---------------------------------------------------------

local function heading(pane, text)
    local h = CreateFrame("Frame", nil, pane.content)
    h:SetHeight(Column.HEAD_H)
    h.words = text
    h.text = Style.Text(h, Style.SIZE.body, "LEFT")
    h.text:SetPoint("LEFT", h, "LEFT", 0, 0)
    h.line = h:CreateTexture(nil, "ARTWORK")
    h.line:SetTexture("Interface\\Buttons\\WHITE8X8")
    h.line:SetHeight(1)
    h.line:SetPoint("LEFT", h.text, "RIGHT", 10, 0)
    h.line:SetPoint("RIGHT", h, "RIGHT", 0, 0)
    return h
end

local function paintHeading(h, key)
    ns.Colors.HeadText(h.text, key, Style.Upper(h.words))
    ns.Colors.FadeLine(h.line, ns.CharacterPage.LINE_ALPHA)
end

local function tile(pane, text)
    local t = CreateFrame("Frame", nil, pane.content)
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetAllPoints()
    DUI.Palette.Paint(t.bg, "SetColorTexture", Column.TRACK)
    t.num = Style.Text(t, Style.SIZE.title, "LEFT")
    t.num:SetPoint("TOPLEFT", t, "TOPLEFT", Column.TILE_PAD, -8)
    t.text = Style.Text(t, Style.SIZE.small, "LEFT")
    t.text:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", Column.TILE_PAD, 8)
    t.text:SetPoint("RIGHT", t, "RIGHT", -2, 0)
    t.text:SetWordWrap(false)
    Style.InkText(t.text, "LABEL")
    t.text:SetText(text)
    return t
end

local function weekRow(pane, text, tip)
    local r = CreateFrame("Frame", nil, pane.content)
    r:SetHeight(Column.WEEK_ROW)
    r.value = Style.Text(r, Style.SIZE.head, "RIGHT")
    r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r.value:SetWordWrap(false)
    r.label = Style.Text(r, Style.SIZE.head, "LEFT")
    r.label:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.label:SetPoint("RIGHT", r.value, "LEFT", -Column.HERO_GAP, 0)
    r.label:SetWordWrap(false)
    Style.InkText(r.label, "LABEL")
    r.label:SetText(text or "")
    hoverable(r, function(self)
        if type(GameTooltip) ~= "table" or not self.data then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        DUI.Tips.Clear()
        tip(self.data)
        DUI.Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    return r
end

local KIND = { raid = RAID or L["Raid"], dungeons = DUNGEONS or L["Dungeons"], world = WORLD or L["World"], pvp = PVP or "PvP" }

local function vaultTip(v)
    GameTooltip:SetText(GREAT_VAULT_REWARDS or L["Great Vault"], 1, 1, 1)
    if v.waiting then DUI.Tips.Text(GREAT_VAULT_REWARDS_WAITING or L["Rewards are waiting for you."], Style.INK.GOOD) return end
    for _, r in ipairs(v.rows) do
        if r.need then DUI.Tips.Line(KIND[r.kind], string.format(L["%d of %d"], r.have, r.need)) end
    end
    DUI.Tips.Sub(L["What counts toward your next choice in each row."])
end

local function ratingTip()
    GameTooltip:SetText(DUNGEON_SCORE or L["Mythic+ rating"], 1, 1, 1)
    if type(DUNGEON_SCORE_DESC) == "string" then DUI.Tips.Text(DUNGEON_SCORE_DESC) end
end

local function crestTip(c)
    if type(GameTooltip.SetCurrencyByID) == "function" then GameTooltip:SetCurrencyByID(c.id)
    else GameTooltip:SetText(c.name, 1, 1, 1) end
end

local function tierTip(t)
    GameTooltip:SetText(t.name or L["Tier set"], 1, 1, 1)
    DUI.Tips.Line(L["Pieces worn"], string.format(L["%d of %d"], t.n, t.all), "pop")
end

local function buildPips(row)
    row.pips = {}
    local cut = Column.PIP * Column.LEAN
    local last
    for i = 9, 1, -1 do
        local p = CreateFrame("Frame", nil, row)
        p:SetSize(Column.PIP + cut, Column.PIP)
        p.tex = p:CreateTexture(nil, "ARTWORK")
        p.tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        p.tex:SetAllPoints()
        Style.Clip(p, p.tex, "outer")
        Style.Slant(p, "both", cut, nil, "left")
        -- The slanted ends reach into each other's boxes, so the gap is between the slants.
        local gap = Column.PIP_GAP + (i % 3 == 0 and i < 9 and Column.PIP_GROUP or 0) - cut
        if last then p:SetPoint("RIGHT", last, "LEFT", -gap, 0) else p:SetPoint("RIGHT", row, "RIGHT", 0, 0) end
        row.pips[i], last = p, p
    end
end

-- The pane -------------------------------------------------------------------------------

function Column.Build(page, hero)
    local P = Column.PAD
    local pane = CreateFrame("Frame", nil, page)
    pane.column, pane.hero = true, hero
    pane.bg = pane:CreateTexture(nil, "BACKGROUND")
    pane.bg:SetAllPoints()
    DUI.Palette.Paint(pane.bg, "SetColorTexture", ns.CharacterPage.INSET)
    pane.scroll = CreateFrame("ScrollFrame", nil, pane)
    pane.scroll:SetPoint("TOPLEFT", pane, "TOPLEFT", P, -Column.TOP)
    pane.scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -P, Column.TOP)
    pane.content = CreateFrame("Frame", nil, pane.scroll)
    pane.width = ns.CharacterPage.STATS_W - 2 * P
    pane.content:SetSize(pane.width, 1)
    pane.scroll:SetScrollChild(pane.content)
    pane.bar = DUI.Widgets.Scroll(pane.scroll, { x = (P - DUI.Widgets.SCROLL.width) / 2, step = ns.CharacterPage.WHEEL, whole = true })
    pane.groups = { attributes = { rows = {} }, enhancements = { rows = {} } }
    pane.gearHead, pane.weekHead = heading(pane, L["Your gear"]), heading(pane, L["This week"])
    pane.tiles = { enchant = tile(pane, L["No enchant"]), socket = tile(pane, L["Empty socket"]), durability = tile(pane, L["Durability"]) }
    pane.week = {
        vault = weekRow(pane, GREAT_VAULT_REWARDS or L["Great Vault"], vaultTip),
        rating = weekRow(pane, DUNGEON_SCORE or L["Mythic+ rating"], ratingTip),
        crest = weekRow(pane, nil, crestTip),
        tier = weekRow(pane, L["Tier set"], tierTip),
    }
    buildPips(pane.week.vault)
    -- The bars grow in each time the stats come up.
    pane:SetScript("OnShow", function() pane.grow = true end)
    pane.grow = true
    return pane
end

local function place(pane, f, y, h)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", pane.content, "TOPLEFT", 0, -y)
    f:SetSize(pane.width, h)
    return y + h
end

-- Everything down the column, for this many bars. Returns nothing when it stands already.
local function layout(pane, bars)
    local room = pane:GetHeight() - 2 * Column.TOP
    local crest = pane.week.crest.data ~= nil
    if pane.laidBars == bars and pane.laidRoom == room and pane.laidWeek == pane.capped and pane.laidCrest == crest then return end
    pane.laidBars, pane.laidRoom, pane.laidWeek, pane.laidCrest = bars, room, pane.capped, crest
    local head = Column.HEAD_TOP + Column.HEAD_H + Column.HEAD_BOTTOM
    local week = { pane.week.vault, pane.week.rating }
    if crest then week[#week + 1] = pane.week.crest end
    week[#week + 1] = pane.week.tier
    local below = head + Column.TILE_H
    if pane.capped then below = below + head + #week * Column.WEEK_ROW + (#week - 1) * Column.WEEK_GAP end
    local h, gap = Column.BAR, Column.BAR_GAP
    if bars > 0 and bars * h + (bars - 1) * gap > room - below then
        gap = Column.BAR_GAP_MIN
        h = math.max(Column.BAR_MIN, math.min(Column.BAR, math.floor((room - below - (bars - 1) * gap) / bars)))
    end
    local y = 0
    for i = 1, bars do
        local r = pane.groups.enhancements.rows[i]
        y = place(pane, r, y + (i > 1 and gap or 0), h)
        Style.Slant(r, "both", h * Column.LEAN, nil, "left")
        Style.AngleFill(r, "right", h * Column.LEAN)
    end
    y = place(pane, pane.gearHead, y + Column.HEAD_TOP, Column.HEAD_H) + Column.HEAD_BOTTOM
    local w = (pane.width - 2 * Column.TILE_GAP) / 3
    for i, key in ipairs({ "enchant", "socket", "durability" }) do
        local t = pane.tiles[key]
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", pane.content, "TOPLEFT", (i - 1) * (w + Column.TILE_GAP), -y)
        t:SetSize(w, Column.TILE_H)
    end
    y = y + Column.TILE_H
    -- Nothing of a week counts before the level cap.
    pane.weekHead:SetShown(pane.capped)
    for _, r in pairs(pane.week) do r:SetShown(pane.capped and (r ~= pane.week.crest or crest)) end
    if pane.capped then
        y = place(pane, pane.weekHead, y + Column.HEAD_TOP, Column.HEAD_H) + Column.HEAD_BOTTOM
        for i, r in ipairs(week) do y = place(pane, r, y + (i > 1 and Column.WEEK_GAP or 0), Column.WEEK_ROW) end
    end
    pane.content:SetHeight(math.max(y, 1))
end

-- The highest percent you have, which the longest bar stands for. A fight hides the
-- numbers, so the last one read stays until they come back.
local function highest(pane, rows)
    local top = 0
    for _, row in ipairs(rows) do
        local v = row.values and row.values[1]
        if row.secret or DUI.IsSecret(v) then return pane.top or Column.TOP_GUESS end
        if type(v) == "number" then top = math.max(top, v) end
    end
    pane.top = top > 0 and top or nil
    return pane.top or Column.TOP_GUESS
end

function Column.RefreshStats(page, repaint)
    local pane = page.stats
    local hero, rows = ns.Stats.Read("attributes"), ns.Stats.Read("enhancements")
    local rowH = #hero > 3 and Column.HERO_ROW_TIGHT or Column.HERO_ROW
    local top = (pane.hero:GetHeight() - #hero * rowH) / 2
    for i, row in ipairs(hero) do
        local r = heroRow(pane, i)
        r:ClearAllPoints()
        r:SetPoint("TOPRIGHT", pane.hero, "TOPRIGHT", -Column.PAD, -(top + (i - 1) * rowH))
        r:SetSize(Column.HERO_W, rowH)
        fill(r, row)
        r:Show()
    end
    for i = #hero + 1, #pane.groups.attributes.rows do pane.groups.attributes.rows[i]:Hide() end

    for i, row in ipairs(rows) do
        fill(barRow(pane, i), row, Style.INK.VALUE)
        pane.groups.enhancements.rows[i]:Show()
    end
    for i = #rows + 1, #pane.groups.enhancements.rows do pane.groups.enhancements.rows[i]:Hide() end
    layout(pane, #rows)

    local most, grow = highest(pane, rows), pane.grow and pane:IsVisible()
    for i, row in ipairs(rows) do
        local r = pane.groups.enhancements.rows[i]
        if repaint or r.painted ~= row.id then colorBar(r) end
        local v = row.values and row.values[1]
        if type(v) == "nil" then v = 0 end
        Style.SetBarRange(r, 0, most)
        if grow then
            r:SetValue(0)
            Style.GlideBar(r, v)
        else
            Style.SetBarValue(r, v, not pane:IsVisible())
        end
    end
    if grow then pane.grow = nil end
    for _, list in ipairs({ hero, rows }) do
        for _, row in ipairs(list) do
            -- A battleground's hidden stats come back when it ends, with no stat event to say so.
            if row.secret or row.stale then return DUI.AfterRestrictions(ns.CharacterPage.Unhidden, "charStats") end
        end
    end
end

local function count(t, n, some)
    Motion.Roll(t.num, tostring(n))
    Style.InkText(t.num, n > 0 and some or "GOOD")
end

-- all: Gear.All. infos: GearInfo.Read per slot. sum: Gear.Summary.
function Column.Refresh(page, all, infos, sum, repairAt)
    local pane = page.stats
    pane.capped = ns.GearInfo.Capped()
    paintHeading(pane.gearHead, "attributes")
    paintHeading(pane.weekHead, "attack")

    local bare, holes = 0, 0
    for _, info in pairs(infos) do
        if info.missing then bare = bare + 1 end
        if info.hole then
            for _, s in ipairs(info.sockets) do if s.empty then holes = holes + 1 end end
        end
    end
    count(pane.tiles.enchant, bare, "BAD")
    count(pane.tiles.socket, holes, "WARN")
    local dura = pane.tiles.durability
    Motion.Roll(dura.num, sum.durability and string.format("%d%%", math.floor(sum.durability * 100 + 0.5)) or "--")
    if sum.durability then dura.num:SetTextColor(ns.Colors.Durability(sum.durability, repairAt)) else Style.InkText(dura.num, "OFF") end

    if pane.capped then
        local Week, W = ns.Week, pane.week
        local v = Week.Vault()
        W.vault.data = v
        W.vault.value:SetText(v.waiting and L["Rewards waiting"] or "")
        Style.InkText(W.vault.value, "GOOD")
        for i, p in ipairs(W.vault.pips) do
            p:SetShown(not v.waiting)
            if (i - 1) % 3 < v.rows[math.ceil(i / 3)].done then Style.PaintAccent(p.tex, 1)
            else DUI.Palette.Paint(p.tex, "SetVertexColor", Column.PIP_OFF, Column.PIP_OFF[4]) end
        end
        local rating = Week.Rating()
        W.rating.data = rating
        Motion.Roll(W.rating.value, tostring(rating))
        Style.InkText(W.rating.value, rating > 0 and "pop" or "OFF")
        local c = Week.Crest(infos)
        W.crest.data = c
        if c then
            W.crest.label:SetText(c.name)
            local off = DUI.Win.Parts.Hex(Style.INK.OFF)
            -- "45 of 100", with the number that changes the brighter one.
            W.crest.value:SetText(c.cap and off .. string.format(L["%s of %d"], "|r" .. c.n .. off, c.cap) .. "|r" or tostring(c.n))
            Style.InkText(W.crest.value, "TEXT")
        end
        local t = Week.Tier(all)
        W.tier.data = t
        Motion.Roll(W.tier.value, string.format(L["%d of %d"], t.n, t.all))
        Style.InkText(W.tier.value, t.n > 0 and "pop" or "OFF")
    end
    Column.RefreshStats(page, true)
end
