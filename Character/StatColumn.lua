-- Retail's Stats tab: your main stats beside the item level, a big number for each
-- of the four your gear raises (amber once a point of it is worth less), the small
-- ones in a line, what your gear still needs, and how far this week is.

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
Column.ROW, Column.ROW_MIN = 42, 30      -- they thin before the column scrolls
Column.ROW_GAP = 4
Column.WORDS = 14                    -- a row's words in from its ends
Column.NUMBER = 24                   -- a row's percent
Column.WORTH_GAP = 12                -- "worth 90%" to the percent
Column.SMALL_TOP, Column.SMALL_H, Column.SMALL_GAP = 14, 18, 6
Column.SMALL_EACH = 3                -- small stats to a line
Column.LEAN = 0.2493                 -- how far a slanted end runs per unit of height
Column.HEAD_TOP, Column.HEAD_H, Column.HEAD_BOTTOM = 16, 15, 9
Column.TILE_H, Column.TILE_GAP, Column.TILE_PAD = 53, 6, 10
Column.WEEK_ROW, Column.WEEK_GAP = 18, 7
Column.PIP, Column.PIP_GAP, Column.PIP_GROUP = 15, 4, 6
Column.TRACK = { 1, 1, 1, 0.04 }
Column.PIP_OFF = { 1, 1, 1, 0.08 }
Column.WASH = 0.22                   -- the amber's strength at a row's far end
Column.MAIN = { crit = true, haste = true, mastery = true, versatility = true }
-- Each stat's name in Style.STAT_COLORS: the color its tooltip lines have.
Column.STAT = {
    crit = "Critical Strike", haste = "Haste", mastery = "Mastery", versatility = "Versatility",
    leech = "Leech", avoidance = "Avoidance", speed = "Speed", dodge = "Dodge", parry = "Parry", block = "Block",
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

local function words(r, inset, size)
    r.value = Style.Text(r, size or Style.SIZE.head, "RIGHT")
    r.value:SetPoint("RIGHT", r, "RIGHT", -inset, 0)
    r.value:SetWordWrap(false)
    r.label = Style.Text(r, size and Style.SIZE.title or Style.SIZE.head, "LEFT")
    r.label:SetWordWrap(false)
end

-- A number a fight hides is only ever handed on to the text, never measured.
local function fill(r, row, plain)
    r.row = row
    r.label:SetText(row.label)
    ns.Stats.Paint(r.value, row)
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

-- Under the game's own hover: how much your gear gives, and every breakpoint as the
-- percent you'd have there. A fight hides the numbers, so then there's nothing to add.
local function pointsTip(r)
    local b = ns.Breakpoints.Read(r.row)
    if not b then return end
    local Tips, INK = DUI.Tips, Style.INK
    local function pct(v) return string.format("%.1f%%", v) end
    Tips.Clear()
    Tips.Gap()
    Tips.Line(L["From your gear"], pct(b.gear))
    Tips.Line(L["Each point is worth"], b.worth .. "%", b.worth < 100 and INK.WARN or INK.GOOD)
    if b.need then Tips.Line(L["Rating to the next breakpoint"], "+" .. ns.List.Number(b.need), { Style.Pop() }) end
    Tips.Gap()
    Tips.Sub(L["Breakpoints"])
    for _, p in ipairs(b.list) do
        Tips.Line(string.format(L["Past %s"], pct(p.total)), string.format(L["worth %d%%"], p.worth), p.past and INK.WARN or INK.LABEL)
    end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local function bigRow(pane, i)
    local r = pane.groups.enhancements.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, pane.content)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    DUI.Palette.Paint(r.bg, "SetColorTexture", Column.TRACK)
    r.wash = r:CreateTexture(nil, "BORDER")
    r.wash:SetTexture("Interface\\Buttons\\WHITE8X8")
    r.wash:SetAllPoints()
    r.wash:SetAlpha(0)
    words(r, Column.WORDS, Column.NUMBER)
    r.worth = Style.Text(r, Style.SIZE.body, "RIGHT")
    r.worth:SetWordWrap(false)
    r.worth:SetPoint("RIGHT", r.value, "LEFT", -Column.WORTH_GAP, 0)
    r.worth:SetAlpha(0)
    Style.InkText(r.worth, "WARN")
    Style.InkText(r.label, "TEXT")
    r.label:SetPoint("LEFT", r, "LEFT", Column.WORDS, 0)
    r.label:SetPoint("RIGHT", r.worth, "LEFT", -Column.HERO_GAP, 0)
    r.MoreTip = pointsTip
    hoverable(r, ns.CharacterPage.StatTip)
    pane.groups.enhancements.rows[i] = r
    return r
end

local function smallStat(pane, i)
    local r = pane.small[i]
    if r then return r end
    r = CreateFrame("Frame", nil, pane.content)
    r.label = Style.Text(r, Style.SIZE.head, "LEFT")
    r.label:SetWordWrap(false)
    Style.InkText(r.label, "LABEL")
    r.value = Style.Text(r, Style.SIZE.head, "LEFT")
    r.value:SetWordWrap(false)
    -- The last of a line ends at the column's right edge.
    if i % Column.SMALL_EACH == 0 then
        r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.label:SetPoint("RIGHT", r.value, "LEFT", -Column.HERO_GAP, 0)
    else
        r.label:SetPoint("LEFT", r, "LEFT", 0, 0)
        r.value:SetPoint("LEFT", r.label, "RIGHT", Column.HERO_GAP, 0)
    end
    r.MoreTip = pointsTip
    hoverable(r, ns.CharacterPage.StatTip)
    pane.small[i] = r
    return r
end

-- Amber once a point is worth less than a full one. In a fight the last answer stays.
local function mark(pane, r, row)
    local worth = ns.Breakpoints.Worth(row)
    local past = worth ~= nil and worth < 100
    if past then
        r.worth:SetText(string.format(L["worth %d%%"], worth))
        local c = Style.INK.WARN
        Style.Gradient(r.wash, "HORIZONTAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], Column.WASH)
    end
    -- A row that now stands for another stat, or a closed window, takes it at once.
    local dur = (r.marked ~= row.id or not pane:IsVisible()) and 0 or Motion.NORMAL
    r.marked = row.id
    Motion.AlphaTo(r.wash, past and 1 or 0, dur)
    Motion.AlphaTo(r.worth, past and 1 or 0, dur)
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
    pane.small = {}
    pane.gearHead, pane.weekHead = heading(pane, L["Your gear"]), heading(pane, L["This week"])
    pane.tiles = { enchant = tile(pane, L["No enchant"]), socket = tile(pane, L["Empty socket"]), durability = tile(pane, L["Durability"]) }
    pane.week = {
        vault = weekRow(pane, GREAT_VAULT_REWARDS or L["Great Vault"], vaultTip),
        rating = weekRow(pane, DUNGEON_SCORE or L["Mythic+ rating"], ratingTip),
        crest = weekRow(pane, nil, crestTip),
        tier = weekRow(pane, L["Tier set"], tierTip),
    }
    buildPips(pane.week.vault)
    return pane
end

local function place(pane, f, y, h)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", pane.content, "TOPLEFT", 0, -y)
    f:SetSize(pane.width, h)
    return y + h
end

-- Everything down the column, for this many big rows and small stats. Returns nothing when it stands already.
local function layout(pane, bigs, smalls)
    local room = pane:GetHeight() - 2 * Column.TOP
    local crest = pane.week.crest.data ~= nil
    if pane.laidBigs == bigs and pane.laidSmalls == smalls and pane.laidRoom == room and pane.laidWeek == pane.capped and pane.laidCrest == crest then return end
    pane.laidBigs, pane.laidSmalls, pane.laidRoom, pane.laidWeek, pane.laidCrest = bigs, smalls, room, pane.capped, crest
    local head = Column.HEAD_TOP + Column.HEAD_H + Column.HEAD_BOTTOM
    local week = { pane.week.vault, pane.week.rating }
    if crest then week[#week + 1] = pane.week.crest end
    week[#week + 1] = pane.week.tier
    local below = head + Column.TILE_H
    if pane.capped then below = below + head + #week * Column.WEEK_ROW + (#week - 1) * Column.WEEK_GAP end
    local lines = math.ceil(smalls / Column.SMALL_EACH)
    if lines > 0 then below = below + Column.SMALL_TOP + lines * Column.SMALL_H + (lines - 1) * Column.SMALL_GAP end
    local h, gaps = Column.ROW, math.max(bigs - 1, 0) * Column.ROW_GAP
    if bigs > 0 and bigs * h + gaps > room - below then
        h = math.max(Column.ROW_MIN, math.floor((room - below - gaps) / bigs))
    end
    local y = 0
    for i = 1, bigs do y = place(pane, pane.groups.enhancements.rows[i], y + (i > 1 and Column.ROW_GAP or 0), h) end
    if lines > 0 then y = y + Column.SMALL_TOP end
    for i = 1, smalls do
        local r, at = pane.small[i], (i - 1) % Column.SMALL_EACH
        local cell = pane.width / Column.SMALL_EACH
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", pane.content, "TOPLEFT", at * cell, -y)
        r:SetSize(cell, Column.SMALL_H)
        if i == smalls or at == Column.SMALL_EACH - 1 then y = y + Column.SMALL_H + (i < smalls and Column.SMALL_GAP or 0) end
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

function Column.RefreshStats(page)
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

    local bigs, smalls = 0, 0
    for _, row in ipairs(rows) do
        local worth, r = ns.Breakpoints.Worth(row), nil
        if Column.MAIN[row.id] then
            bigs = bigs + 1
            r, row.fmt = bigRow(pane, bigs), "%.1f%%"
            mark(pane, r, row)
        else
            smalls = smalls + 1
            r, row.fmt = smallStat(pane, smalls), "%.0f%%"
        end
        fill(r, row, worth and worth < 100 and Style.INK.WARN or Style.STAT_COLORS[Column.STAT[row.id]] or Style.INK.TEXT)
        r:Show()
    end
    for i = bigs + 1, #pane.groups.enhancements.rows do pane.groups.enhancements.rows[i]:Hide() end
    for i = smalls + 1, #pane.small do pane.small[i]:Hide() end
    layout(pane, bigs, smalls)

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
    Column.RefreshStats(page)
end
