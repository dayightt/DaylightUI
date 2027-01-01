-- Quest journal in the world map's quest log slot. The game's panel
-- (QuestMapFrame) keeps running underneath. The journal lies over it, one level
-- up, but lives in a holder of its own outside the map: the game shows the map
-- and lays out its panel inside one call, then refreshes its pins, and any script
-- of Daylight UI's on a piece inside the map ran in the middle of that, so in a
-- fight the game blocked the pins' refresh. The holder follows the panel from
-- hooks on the map itself (they run after the game's code) and, while shown, its
-- strata, scale and fade. The game's own pieces in the panel only go to alpha 0
-- (never Hide, a hook on its methods, or a field written on it) and come back
-- when the journal is switched off.
--
-- Layout: quests by zone, then a single quest opening as its own page, with Show
-- on map, Track, Share and Abandon along the bottom. It only acts through the
-- game's plain quest functions and the same map ping the tracker uses. A hovered
-- or opened quest's area lights up on the map through a separate blob frame
-- (Journal.Light), never through the map's code. The reverse works too: hovering a
-- quest on the map (the game's icon or Questie's) lights its row (Journal.MapHover).

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L
local Style = DUI.Style

local Journal = {}
ns.Journal = Journal

Journal.LEVEL = 500        -- above the panel's own pieces (frameLevel 100 in its XML)
Journal.ZONE = 24
Journal.ROW_ROOM = 6       -- px padding around a row's text, regardless of `journalRowHeight`
Journal.ZONE_ROOM = 11     -- same for a zone line, whose text is 2 larger
Journal.LEVEL_W = 1.55     -- level column width in text sizes, fits two digits
Journal.OBJ = 22
Journal.OBJ_ROOM = 9       -- px an objective's line keeps around its words, the bar's included
Journal.TOP = 40           -- room for the search line on the list page
Journal.COUNT_Y = -21      -- the middle of the search line, where the quest count sits
Journal.FOOT = 52          -- room for the footer on a quest page
Journal.WARN_Y = 16        -- px the item warning sits above the footer, clear of its rule
Journal.TIP_GAP = 8        -- px between the panel's edge and a row's tooltip beside it
Journal.PARTY_GAP = 6      -- px between a row's party mark and its progress
Journal.SPOT_DIM = 0.2     -- alpha of other quests' map icons while a quest name is hovered
Journal.SPOT_GROW = 1.35   -- scale of the hovered quest's map icons
Journal.WATCH_MAX = 25     -- fallback for the game's MAX_QUEST_WATCHES
Journal.WANT_WAIT = 2      -- seconds a tracker click waits for the log to show (the first map open is slow)
Journal.WHITE = "Interface\\Buttons\\WHITE8X8"
-- Readable at a glance on the dark panel (45% gray levels and zone names were too
-- faint).
Journal.DIM = Style.INK.LABEL     -- level and zone line, "nothing here", the search hint
Journal.FAINT = Style.INK.OFF     -- search box icon
Journal.VALUE = Style.INK.VALUE   -- counts and progress
Journal.LEVEL_TEXT = Style.INK.LABEL    -- level in front of each quest
Journal.ZONE_TEXT = Style.INK.TEXT     -- zone headers
Journal.TEXT = Style.INK.TEXT

local db, f, blob, ring
local data = { groups = {}, count = 0, max = 0 }
local S = { page = "list", quest = nil, query = "" }
Journal.S = S
local want, wantUntil      -- the quest a tracker click is opening the log to, and until when
local veiled = {}          -- game pieces set to alpha 0 -> their previous alpha
local mapHover = {}        -- questID -> true while hovered on the map

local function pick(ok, ...) if ok then return ... end end
local function call(fn, ...)
    if type(fn) == "function" then return pick(pcall(fn, ...)) end
end
local function api(t, name) return type(t) == "table" and t[name] or nil end
local function plain(v) return type(v) == "string" and not (issecretvalue and issecretvalue(v)) and v ~= "" end
local function sound(name) if DUI.Sound then DUI.Sound.Play(name) end end

local function tex(parent, layer, c)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(Journal.WHITE)
    if c then DUI.Palette.Paint(t, "SetVertexColor", c, c[4] or 1) end
    return t
end

local function refuse(text)
    DUI.ShowError(text)
end

local function look() return ns.Look.Get(db) end
local function Win() return DUI.Win end

-- The game's panel, if this client has it.
function Journal.Panel()
    local qm = _G.QuestMapFrame
    return type(qm) == "table" and type(qm.GetChildren) == "function" and qm or nil
end

-- Reading the log

local function watchedSet()
    local out = {}
    local n = call(api(C_QuestLog, "GetNumQuestWatches"))
    for i = 1, (type(n) == "number" and n or 0) do
        local id = call(api(C_QuestLog, "GetQuestIDForQuestWatchIndex"), i)
        if type(id) == "number" then out[id] = true end
    end
    return out, type(n) == "number" and n or 0
end

-- Every quest the game's log lists (no headers, tasks or hidden quests; bounties
-- only when done), by zone, current zone first.
function Journal.Read()
    local QL = C_QuestLog
    local watched, nWatched = watchedSet()
    local focus = call(api(C_SuperTrack, "GetSuperTrackedQuestID"))
    local out = { groups = {}, watched = nWatched }
    local byZone, zone, logRank = {}, nil, {}
    local n = call(api(QL, "GetNumQuestLogEntries"))
    for i = 1, (type(n) == "number" and n or 0) do
        local info = call(api(QL, "GetInfo"), i)
        if type(info) == "table" then
            if info.isHeader then
                zone = type(info.title) == "string" and info.title or nil
                if zone and not logRank[zone] then logRank[zone] = i end
            elseif type(info.questID) == "number" and not info.isTask and not info.isHidden then
                local name = zone or ns.Data.OTHER
                local q = ns.Data.Quest(info.questID, nil, name, i, info, focus)
                if q and not (info.isBounty and q.state ~= "ready") then
                    q.watched = watched[q.id] == true
                    local g = byZone[name]
                    if not g then
                        g = { name = name, quests = {} }
                        byZone[name] = g
                        out.groups[#out.groups + 1] = g
                    end
                    g.quests[#g.quests + 1] = q
                end
            end
        end
    end
    -- Zones keep their places while the map refilters the log under them.
    local seats = ns.Data.Seats(logRank)
    table.sort(out.groups, function(a, b) return (seats[a.name] or math.huge) < (seats[b.name] or math.huge) end)
    if db.journalHereFirst ~= false then
        local main = ns.Data.Here(function(name) return byZone[name] ~= nil end)
        local here = ns.Data.HereSet(out.groups, main)
        -- The zone itself first, then its parts (Northshire Valley in Elwynn
        -- Forest), each keeping the log's order.
        local function rank(g) return g.name == main and 1 or here[g.name] and 2 or 3 end
        local sorted = {}
        for r = 1, 3 do
            for _, g in ipairs(out.groups) do if rank(g) == r then sorted[#sorted + 1] = g end end
        end
        out.groups = sorted
    end
    for _, g in ipairs(out.groups) do ns.Layout.Sort(g.quests, { sort = db.journalSort }) end
    local _, numQuests = call(api(QL, "GetNumQuestLogEntries"))
    out.count = type(numQuests) == "number" and numQuests or 0
    local most = call(api(QL, "GetMaxNumQuestsCanAccept"))
    out.max = type(most) == "number" and most or ns.Data.LOG_MAX
    return out
end

local function find(id)
    for _, g in ipairs(data.groups) do
        for _, q in ipairs(g.quests) do if q.id == id then return q end end
    end
end

-- A quest's progress in a few characters: Ready, Failed, 5/8, 40%.
function Journal.Progress(q)
    if q.state == "ready" then return L["Ready"] end
    if q.state == "failed" then return FAILED or L["Failed"] end
    local have, need, pct = 0, 0, nil
    for _, o in ipairs(q.objs or {}) do
        if o.kind == "count" then have, need = have + (o.have or 0), need + (o.need or 0)
        elseif o.kind == "bar" then pct = o.pct end
    end
    if need > 0 then return have .. "/" .. need end
    if pct then return pct .. "%" end
    return ""
end

-- Folds (per character, like the tracker's)

local function folds()
    local c = DUI.DB and DUI.DB.Character and DUI.DB.Character()
    if type(c) ~= "table" then return {} end
    if type(c.journalFolds) ~= "table" then c.journalFolds = {} end
    return c.journalFolds
end

function Journal.ToggleFold(name)
    local t = folds()
    t[name] = not t[name] or nil
    sound("toggle")
    -- The zone's quests lift in (or go) and the zones below glide to their new spot.
    local s = f and f.list and f.list.stack
    local spots = s and s:Spots()
    Journal.FillList(false)
    if s then s:Ease(spots) end
end

-- List page pieces

local function makeZone(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.chevron = b:CreateTexture(nil, "ARTWORK")
    b.chevron:SetTexture(ns.Look.CHEVRON)
    b.chevron:SetSize(10, 10)
    b.chevron:SetPoint("LEFT", b, "LEFT", 2, -2)
    b.text = Style.Text(b, Style.SIZE.head, "LEFT")
    b.text:SetPoint("LEFT", b.chevron, "RIGHT", 6, 0)
    b.count = Style.Text(b, Style.SIZE.tiny, "RIGHT")
    b.count:SetPoint("RIGHT", b, "RIGHT", -4, -2)
    b.line = tex(b, "ARTWORK", { 1, 1, 1, 0.06 })
    b.line:SetHeight(1)
    b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    local function paint(over)
        local c = over and Style.INK.VALUE or Journal.ZONE_TEXT
        DUI.Palette.Paint(b.text, "SetTextColor", c, 1)
        DUI.Palette.Paint(b.chevron, "SetVertexColor", c, 1)
    end
    b.Paint = paint
    b:SetScript("OnEnter", function() paint(true) end)
    b:SetScript("OnLeave", function() paint(false) end)
    b:SetScript("OnClick", function(self, button)
        if not self.zone then return end
        if button == "RightButton" then return Journal.ZoneMenu(self.zone, self) end
        Journal.ToggleFold(self.zone)
    end)
    return b
end

-- A hovered quest name grows its map icons a little and fades the other quests'
-- (`journalHoverIcons`); nil restores them. The icons are Questie's, so without it
-- the map has nothing to change.
function Journal.Spot(id)
    Journal.spot = id and db and db.journalHoverIcons ~= false and id or nil
    ns.Bridge.FocusIcons(Journal.spot, Journal.SPOT_DIM, Journal.SPOT_GROW)
end

-- One of Questie's icons hovered on the world map or minimap: its quest gets the
-- same highlight, and its row lights up if the log is open.
function Journal.IconHover(id)
    Journal.MapHover(id and { id } or nil)
    Journal.Spot(id)
end

-- A quest row's tooltip: the tracker's (objectives, rewards) with the journal's
-- clicks. With `journalTipBeside` on it's placed like the game's log does
-- (QuestMapLogTitleButton_OnEnter): right of the panel level with the row, or left
-- of it over the map when there's no room on the right (at the mouse it covered
-- the list). Off: at the mouse.
function Journal.Tip(b)
    if not (GameTooltip and ns.Clicks) then return end
    local GT = GameTooltip
    local beside = f and db and db.journalTipBeside ~= false
    GT:SetOwner(b, beside and "ANCHOR_NONE" or "ANCHOR_CURSOR")
    ns.Clicks.QuestTip(b.quest, ns.Clicks.JOURNAL_HINTS)
    GT:Show()
    if not beside then return end
    GT:ClearAllPoints()
    -- Measured in screen space: the log rides on the map (its own scale, MapMove),
    -- the tooltip has another (the Tooltip module's size), and its offsets are in
    -- its own scale.
    local fs, ts = f:GetEffectiveScale() or 1, GT:GetEffectiveScale() or 1
    local room = (UIParent:GetRight() or 0) * (UIParent:GetEffectiveScale() or 1) - (f:GetRight() or 0) * fs
    if ((GT:GetWidth() or 0) + Journal.TIP_GAP) * ts <= room then
        GT:SetPoint("TOPLEFT", b, "TOPRIGHT", ((f:GetRight() or 0) - (b:GetRight() or 0)) * fs / ts + Journal.TIP_GAP, 0)
    else
        GT:SetPoint("TOPRIGHT", b, "TOPLEFT", ((f:GetLeft() or 0) - (b:GetLeft() or 0)) * fs / ts - Journal.TIP_GAP, 0)
    end
end

-- Left end of the title: after the level, or where the level would start with
-- levels off. `y` = the row's pressed offset.
local function placeTitle(b, y)
    if b.leveled then b.title:SetPoint("LEFT", b.level, "RIGHT", 8, y)
    else b.title:SetPoint("LEFT", b, "LEFT", b.textX, y) end
end

-- A row's text size and contents, from the Map page's settings.
local function fitQuest(b)
    local size = db.journalTextSize
    if b.fitted ~= size then
        b.fitted = size
        Style.SetTextSize(b.title, size)
        Style.SetTextSize(b.level, size - 1)
        Style.SetTextSize(b.prog, size - 1)
        b.level:SetWidth(math.ceil(size * Journal.LEVEL_W))
    end
    local dots = db.journalDots ~= false
    b.leveled = db.journalLevels ~= false
    b.textX = dots and 14 or 6
    b.level:SetPoint("LEFT", b, "LEFT", dots and 10 or 0, 0)
    b.level:SetShown(b.leveled)
    placeTitle(b, 0)
end

local function makeQuest(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.hi = tex(b, "BACKGROUND", DUI.Win.Parts.HI)   -- the shared list row hover
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.dot = tex(b, "ARTWORK")
    b.dot:SetSize(5, 5)
    b.dot:SetPoint("LEFT", b, "LEFT", 4, 0)
    b.level = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.level:SetWidth(20)
    b.level:SetPoint("LEFT", b, "LEFT", 10, 0)
    DUI.Palette.Paint(b.level, "SetTextColor", Journal.LEVEL_TEXT, 1)
    b.prog = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.prog:SetPoint("RIGHT", b, "RIGHT", -6, 0)
    b.title = Style.Text(b, Style.SIZE.body, "LEFT")
    b.title:SetPoint("RIGHT", b.prog, "LEFT", -8, 0)
    b.title:SetWordWrap(false)
    b.tag = ns.Look.NewTag(b)
    b.party = ns.Look.NewParty(b)
    b.party:SetPoint("RIGHT", b.prog, "LEFT", -Journal.PARTY_GAP, 0)
    b:SetScript("OnEnter", function(self)
        Win().Parts.Light(self.hi, true)
        if self.quest then
            Journal.Spot(self.quest.id)
            Journal.Light(self.quest.id)
            Journal.Tip(self)
        end
    end)
    b:SetScript("OnLeave", function(self)
        Win().Parts.Light(self.hi, self.quest ~= nil and mapHover[self.quest.id] == true)
        Journal.Spot(nil)
        Journal.Light(S.page == "quest" and S.quest or nil)
        if GameTooltip then GameTooltip:Hide() end
    end)
    b:SetScript("OnMouseDown", function(self) placeTitle(self, -1) end)
    b:SetScript("OnMouseUp", function(self) placeTitle(self, 0) end)
    b:SetScript("OnClick", function(self, button)
        if not self.quest then return end
        if button == "RightButton" then return Journal.Menu(self.quest, self) end
        -- Shift-click links it into an open chat box, like the game's log.
        if IsModifiedClick and IsModifiedClick("CHATLINK") and ns.Clicks.LinkQuest(self.quest.id) then return end
        sound("click")
        -- No chat box open: Shift-click tracks or untracks it, like the game's log.
        if IsShiftKeyDown and IsShiftKeyDown() then return Journal.Track(self.quest) end
        Journal.ShowQuest(self.quest.id)
    end)
    return b
end

local function paintQuest(b, q)
    local lk = look()
    local sameQuest = b.quest ~= nil and b.quest.id == q.id   -- the party mark only eases on its own row
    b.quest = q
    fitQuest(b)
    b.title:SetText(q.title)
    -- A ready quest keeps its level color while "Ready" at the end says so. With
    -- progress hidden, the title color has to say it.
    if q.state == "ready" and db.journalProgress == false then b.title:SetTextColor(ns.Look.Color(lk, "ready"))
    else b.title:SetTextColor(ns.Look.TitleColor(lk, q)) end
    -- the quest's tag right after its title, which makes room for it
    local tagged = ns.Look.PaintTag(b.tag, lk, db.questTags and q.tag or nil, true)
    local room = tagged and (b.tag:GetWidth() + ns.Look.TAG_GAP) or 0
    if ns.Look.PaintParty(b.party, db.questParty and q.party or nil, sameQuest) then
        room = room + ns.Layout.PARTY_W + Journal.PARTY_GAP
    end
    b.title:SetPoint("RIGHT", b.prog, "LEFT", -8 - room, 0)
    if tagged then
        local sw = ns.Look.Number(b.title:GetStringWidth()) or 0
        local w = ns.Look.Number(b.title:GetWidth())
        if w and w > 0 then sw = math.min(sw, w) end
        b.tag:ClearAllPoints()
        b.tag:SetPoint("LEFT", b.title, "LEFT", sw + ns.Look.TAG_GAP, 0)
    end
    b.level:SetText(type(q.level) == "number" and q.level > 0 and tostring(q.level) or "")
    b.prog:SetText(db.journalProgress ~= false and Journal.Progress(q) or "")
    if q.state == "ready" then b.prog:SetTextColor(ns.Look.Color(lk, "ready"))
    elseif q.state == "failed" then b.prog:SetTextColor(ns.Look.TitleColor(lk, q))
    else Style.InkText(b.prog, "pop") end   -- progress uses the accent
    local dot = q.watched == true and db.journalDots ~= false
    b.dot:SetShown(dot)
    if dot then Style.PaintAccent(b.dot, 1) end
    Win().Parts.Light(b.hi, b:IsMouseOver() == true or mapHover[q.id] == true, true)
end

-- A quest hovered on the map (the game's quest icon; a list of ids, nil = none):
-- its row lights as if hovered, scrolling into view if it's off the edge. List
-- page only.
function Journal.MapHover(ids)
    local was = mapHover
    mapHover = {}
    for _, id in ipairs(ids or {}) do if type(id) == "number" then mapHover[id] = true end end
    if not (f and f:IsVisible() and S.page == "list") then return end
    local first
    for _, b in ipairs(f.list.stack.pieces) do
        local id = b.quest and b.quest.id
        if id and b.hi and (mapHover[id] or was[id]) then
            Win().Parts.Light(b.hi, mapHover[id] == true or b:IsMouseOver() == true)
            if mapHover[id] and not first then first = b end
        end
    end
    if first then f.list.stack:Reveal(first) end
end

local function matches(q)
    if S.query == "" then return true end
    return string.find(string.lower(q.title or ""), string.lower(S.query), 1, true) ~= nil
end

function Journal.FillList(lift)
    if not f then return end
    local s = f.list.stack
    local keep = s:Scrolled()
    local t = folds()
    s:Begin()
    local shown = 0
    local size = db.journalTextSize
    local rowH = math.max(db.journalRowHeight, size + Journal.ROW_ROOM)
    local zoneH = math.max(Journal.ZONE, size + Journal.ZONE_ROOM)
    for _, g in ipairs(data.groups) do
        local list = {}
        for _, q in ipairs(g.quests) do if matches(q) then list[#list + 1] = q end end
        if #list > 0 then
            -- A search shows every match, including in folded zones.
            local folded = S.query == "" and t[g.name] == true
            local z = s:Piece("zone", makeZone, zoneH, 8, "zone:" .. tostring(g.name))
            local sameZone = z.zone == g.name
            z.zone = g.name
            if z.fitted ~= size then
                z.fitted = size
                Style.SetTextSize(z.text, size + 2)
            end
            z.text:SetText(db.journalZoneCaps ~= false and DUI.Style.Upper(g.name) or g.name)
            z.count:SetText(folded and tostring(#list) or "")
            DUI.Palette.Paint(z.count, "SetTextColor", Journal.VALUE, 1)
            -- The chevron turns (FAST) when its own zone folds or opens; a reused one snaps.
            local turn = folded and math.pi / 2 or 0
            z.chevKey = z.chevKey or {}
            if sameZone and z.chevAt and z.chevAt ~= turn and z:IsVisible() then
                DUI.Motion.Tween(z.chevKey, z.chevAt, turn, DUI.Motion.FAST, function(a) z.chevron:SetRotation(a) end)
            else
                DUI.Motion.Tween(z.chevKey, turn, turn, 0)
                z.chevron:SetRotation(turn)
            end
            z.chevAt = turn
            z.Paint(z:IsMouseOver() == true)
            if not folded then
                for _, q in ipairs(list) do
                    paintQuest(s:Piece("quest", makeQuest, rowH, 0, "quest:" .. tostring(q.id)), q)
                    shown = shown + 1
                end
            end
        end
    end
    if #s.pieces == 0 then
        s:Text(S.query ~= "" and L["No quests match."] or L["No quests yet."], { size = Style.SIZE.body, color = Journal.DIM })
    end
    s:End()
    s:ScrollTo(keep)
    if Journal.spot then Journal.Spot(Journal.spot) end   -- Questie may have drawn new icons
    local over = data.count > data.max
    DUI.Win.Parts.Count(f.list.count, data.count .. "/" .. data.max)
    local c = over and Style.INK.BAD or Journal.VALUE
    DUI.Palette.Paint(f.list.count, "SetTextColor", c, 1)
    if lift then Win().Feel.Stagger(s.pieces, 0) end
end

-- Quest page

local function makeBack(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    b.text = Style.Text(b, Style.SIZE.small, "LEFT")
    b.text:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.text:SetText("\226\128\185  " .. L["All quests"])
    local function paint(over)
        Style.InkText(b.text, over and "VALUE" or "pop")   -- the accent, read at paint time
    end
    b.Paint = paint
    b:SetScript("OnEnter", function() paint(true) end)
    b:SetScript("OnLeave", function() paint(false) end)
    b:SetScript("OnClick", function() sound("click"); Journal.ShowList() end)
    return b
end

local function makeObj(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.count = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.count:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    b.text = Style.Text(b, Style.SIZE.body, "LEFT")
    b.text:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.text:SetPoint("RIGHT", b.count, "LEFT", -8, 0)
    b.text:SetWordWrap(false)
    b.bar = DUI.Widgets.Bar(b)
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 1)
    b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 1)
    return b
end

local function paintObj(b, o, lk, z)
    Style.SetTextSize(b.text, z.body)
    Style.SetTextSize(b.count, z.small)
    b.text:SetText(o.text or "")
    local done = o.done == true
    local c = done and Style.INK.GOOD or Journal.TEXT
    DUI.Palette.Paint(b.text, "SetTextColor", c, 1)
    local frac
    if o.kind == "count" and (o.need or 0) > 0 then
        DUI.Win.Parts.Count(b.count, o.have .. "/" .. o.need, o.text)
        frac = math.min(1, (o.have or 0) / o.need)
    elseif o.kind == "bar" then
        b.count:SetText(o.pct .. "%")
        frac = math.min(1, (o.pct or 0) / 100)
    else
        b.count:SetText("")
    end
    local cc = done and Style.INK.GOOD or { Style.Pop() }   -- a count in progress uses the accent
    DUI.Palette.Paint(b.count, "SetTextColor", cc, 1)
    local bar = frac ~= nil
    b.bar:SetShown(bar)
    if bar then
        b.bar:SetValue(frac)
        if done or frac >= 1 then DUI.Widgets.BarFrom(b.bar, ns.Look.Color(lk, "ready")) else DUI.Widgets.BarAccent(b.bar, 0.9) end
    end
end

-- A reward's item link for modified clicks (Shift links, Ctrl tries on). The
-- game's own call (QuestInfoRewardItemMixin:OnClick) only takes type and index and
-- answers for the log's selected quest, which the journal never sets (that would
-- write the map's state tainted). So it's only correct for that quest; otherwise
-- the link is built from the item.
local function rewardLink(q, kind, i, itemID)
    if call(api(C_QuestLog, "GetSelectedQuest")) == q.id then
        local link = call(GetQuestLogItemLink, kind, i)
        if plain(link) then return link end
    end
    if type(itemID) ~= "number" then return nil end
    local _, link = call(api(C_Item, "GetItemInfo"), itemID)
    return plain(link) and link or nil
end

-- Rewards as tiles: what it gives, then what you choose from.
local function rewardTiles(q, kind)
    local count = kind == "choice" and call(GetNumQuestLogChoices, q.id) or call(GetNumQuestLogRewards, q.id)
    local read = kind == "choice" and GetQuestLogChoiceInfo or GetQuestLogRewardInfo
    local tiles = {}
    for i = 1, (type(count) == "number" and count or 0) do
        local name, texture, qty, quality, _, itemID = call(read, i, q.id)
        -- An item not in the client's cache yet has no name; the page fills it in
        -- when GET_ITEM_INFO_RECEIVED brings it.
        if not plain(name) and type(itemID) == "number" then Journal.waitItems[itemID] = true end
        if plain(name) then
            tiles[#tiles + 1] = {
                name = name, texture = texture, count = qty, quality = quality,
                questID = q.id, kind = kind, index = i, itemID = itemID,
                link = function() return rewardLink(q, kind, i, itemID) end,
                tooltip = function(b)
                    if not (GameTooltip and GameTooltip.SetQuestLogItem) then return end
                    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
                    pcall(GameTooltip.SetQuestLogItem, GameTooltip, kind, i, q.id)
                    GameTooltip:Show()
                end,
            }
        end
    end
    return tiles
end

-- A quest page's tag (Look.NewTag), under its title.
local function makeTag(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.tag = ns.Look.NewTag(b)
    b.tag:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    return b
end

-- A timed quest's time left, counting down while its page shows.
local function makeTime(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.label = Style.Text(b, Style.SIZE.body, "LEFT")
    b.label:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    return b
end

function Journal.TickTime()
    local b = Journal.time
    if b and b:IsVisible() then
        return ns.Rows.PaintTimer(b, math.max(0, b.ends - GetTime()), look())
    end
    if Journal.timeTicker then Journal.timeTicker:Cancel() end
    Journal.timeTicker = nil
end

-- The page's text sizes around `journalPageSize`, as far apart as Style.SIZE has them.
-- obj: an objective's height, with its bar under the words.
local function pageSizes()
    local SIZE = Style.SIZE
    local by = (db.journalPageSize or SIZE.body) - SIZE.body
    return { body = SIZE.body + by, small = SIZE.small + by, head = SIZE.head + by,
             obj = math.max(Journal.OBJ, SIZE.body + by + Journal.OBJ_ROOM) }
end

local function paintTime(s, q, lk, z)
    local left = ns.Data.TimeLeft(q.id, ns.Data.Timers())
    Journal.time = nil
    if not left or q.state == "failed" then return end
    local b = s:Piece("time", makeTime, z.obj, 4)
    Style.SetTextSize(b.label, z.body)
    b.ends = GetTime() + left
    ns.Rows.PaintTimer(b, left, lk)
    Journal.time = b
    if not Journal.timeTicker then
        Journal.timeTicker = C_Timer.NewTicker(1, function() DUI.SafeCall(Journal.TickTime) end)
    end
end

function Journal.FillQuest(lift)
    local q = S.quest and find(S.quest)
    if not (f and q) then return Journal.ShowList() end
    local page = f.quest
    local s = page.stack
    local lk = look()
    local keep = lift and 0 or s:Scrolled()
    s:Begin()
    local z = pageSizes()
    local back = s:Piece("back", makeBack, math.max(20, z.small + 8), 0)
    Style.SetTextSize(back.text, z.small)
    back.Paint(false)
    s:Text(q.title, { size = z.head, color = { ns.Look.TitleColor(lk, q) }, gap = 6 })
    local tagged = db.questTags and q.tag
    if tagged then ns.Look.PaintTag(s:Piece("tag", makeTag, ns.Look.TAG_H, 4).tag, lk, q.tag, true) end
    s:Text(ns.Look.LevelLine(q), { size = z.small, color = Journal.DIM, gap = tagged and 5 or 2 })
    local story, steps = call(GetQuestLogQuestText, q.logIndex)
    if plain(story) then s:Text(story, { size = z.body, gap = 10 }) end
    if q.state == "ready" then
        s:Section(ns.Data.READY, { size = z.small })
        if plain(q.turnIn) then s:Text(q.turnIn, { size = z.body }) end
    elseif #q.objs > 0 then
        s:Section(L["Objectives"], { size = z.small })
        for _, o in ipairs(q.objs) do
            paintObj(s:Piece("obj", makeObj, z.obj, 4), o, lk, z)
        end
    elseif plain(steps) then
        s:Section(L["Objectives"], { size = z.small })
        s:Text(steps, { size = z.body })
    end
    paintTime(s, q, lk, z)
    -- A quest picked up far away (a dungeon's) may not be loaded in the client:
    -- its rewards and experience read empty until the server sends them, and
    -- QUEST_DATA_LOAD_RESULT fills the page again.
    DUI.Npc.Data.LoadQuest(q.id)
    Journal.waitItems = {}
    local money = call(GetQuestLogRewardMoney, q.id)
    local xp = call(GetQuestLogRewardXP, q.id)
    local given, choices = rewardTiles(q, "reward"), rewardTiles(q, "choice")
    if (type(money) == "number" and money > 0) or (type(xp) == "number" and xp > 0) or #given > 0 or #choices > 0 then
        s:Section(L["Rewards"], { size = z.small })
        s:Money(money, xp, { size = z.body })
        if #given > 0 then s:Items(given, { size = z.body }) end
        if #choices > 0 then
            s:Text(L["You choose one of these:"], { size = z.small, color = Journal.DIM, gap = 10 })
            s:Items(choices, { size = z.body })
        end
    end
    s:End()
    s:ScrollTo(keep)
    Journal.PaintFooter(q)
    if lift then Win().Feel.Stagger(s.pieces, 0) end
end

-- Footer actions

-- Never in combat: the game blocks QuestLogPushQuest from addons there ("the game
-- blocked QuestLogPushQuest()").
function Journal.CanShare(q)
    return not InCombatLockdown() and IsInGroup and IsInGroup()
        and call(api(C_QuestLog, "IsPushableQuest"), q.id) == true
end

function Journal.CanAbandon(q)
    local fn = api(C_QuestLog, "CanAbandonQuest")
    if type(fn) ~= "function" then return true end
    return call(fn, q.id) == true
end

-- Out of combat the map turns to the quest's zone (same as the tracker). In combat
-- addon code can't change the map, and pinging the quest's pin from here would
-- leave the game's ping pin tainted, so the click says so instead.
function Journal.Map(q)
    if InCombatLockdown() then
        ns.Clicks.OpenMap(q.id)
        return
    end
    ns.Clicks.OpenMap(q.id)
    Journal.LightAgain(q.id)
end

-- The map may be on another zone now, so redraw the area there.
function Journal.LightAgain(id)
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function() if S.page == "quest" and S.quest == id then Journal.Light(id) end end)
    end
end

-- The quest's area on the map. The game's own log highlights it by calling the
-- map's code (WorldMapFrame:SetHighlightedQuestID), which from addon code would
-- leave the map's state tainted. So it's drawn here instead: a separate blob frame
-- (the client's QuestPOIFrame, the same kind as the game's quest blob pin) laid
-- over the map's canvas at the game's blob level. The map's canvas, level table
-- and map id are only read.

Journal.BLOB_FILL = "Interface\\WorldMap\\UI-QuestBlob-Inside"
Journal.BLOB_BORDER = "Interface\\WorldMap\\UI-QuestBlob-Outside"
Journal.BLOB_LEVEL = 2007   -- the game's PIN_FRAME_LEVEL_QUEST_BLOB, if its table can't be read

local function canvas()
    local map = _G.WorldMapFrame
    local sc = type(map) == "table" and map.ScrollContainer
    local child = type(sc) == "table" and sc.Child
    if type(child) ~= "table" then return nil end
    return child, map
end

local function blobLevel(map)
    local m = map.pinFrameLevelsManager
    local d = type(m) == "table" and type(m.definitions) == "table" and m.definitions.PIN_FRAME_LEVEL_QUEST_BLOB
    -- (On OpenMap's stitched map, above its art.)
    return DUI.OpenMap.Level(type(d) == "table" and type(d.startLevel) == "number" and d.startLevel or Journal.BLOB_LEVEL, 2)
end

-- The game's rule (MapUtil.ShouldMapTypeShowQuests): no blobs on the world,
-- continent or cosmic map.
function Journal.MapShowsQuests(mapID)
    local info = call(api(C_Map, "GetMapInfo"), mapID)
    local kind = type(info) == "table" and info.mapType
    local kinds = type(Enum) == "table" and Enum.UIMapType
    if type(kind) ~= "number" or type(kinds) ~= "table" then return false end
    return kind ~= kinds.World and kind ~= kinds.Continent and kind ~= kinds.Cosmic
end

Journal.BLOB_FILL_ALPHA, Journal.BLOB_BORDER_ALPHA = 128, 192

-- The client draws a blob at its own fill and border alpha, whatever the map's
-- alpha is (like the minimap's dots), so it stayed on screen while the map faded
-- out as you moved. It follows the map's alpha here, only while it's shown.
function Journal.BlobFollow(b, map)
    local a = map and map:GetEffectiveAlpha()
    if DUI.IsSecret(a) or type(a) ~= "number" then a = 1 end
    a = math.floor(a * 100 + 0.5) / 100
    if b.dluiAlpha == a then return end
    b.dluiAlpha = a
    DUI.SafeCall(b.SetFillAlpha, b, math.floor(Journal.BLOB_FILL_ALPHA * a + 0.5))
    DUI.SafeCall(b.SetBorderAlpha, b, math.floor(Journal.BLOB_BORDER_ALPHA * a + 0.5))
end

-- The ring and the area are made with no parent and then moved onto the map's
-- canvas. The game's controller code rescans a window it manages when a frame is
-- created under it, and that rescan is refused in combat; moving a frame in
-- (SetParent) doesn't rescan, so this works in a fight too.
local function makeBlob(child, map)
    local ok, b = DUI.SafeReturn(CreateFrame, "QuestPOIFrame")
    if not ok or type(b) ~= "table" then return nil end
    b:SetParent(child)
    b:SetAllPoints(child)
    b:EnableMouse(false)
    DUI.SafeCall(b.SetFillTexture, b, Journal.BLOB_FILL)
    DUI.SafeCall(b.SetBorderTexture, b, Journal.BLOB_BORDER)
    Journal.BlobFollow(b, map)
    DUI.SafeCall(b.SetBorderScalar, b, 1)
    b:SetScript("OnUpdate", function(self) Journal.BlobFollow(self, map) end)
    return b
end

-- Ring on the quest's own map icon. The game's quest log shows the pin's inner
-- glow and outer "link" glow (QuestDataProvider OnHighlightedQuestPOIChange,
-- through POIButtonHighlightManager, a game table never written here). This draws
-- the same two textures on a separate frame over the pin, at its scale.
Journal.RING_OUTER = "ui-questpoi-outerglow"     -- the pin's LinkGlow (QuestDataProvider.xml), 75 px
Journal.RING_INNER = "UI-QuestPoi-InnerGlow"     -- its HighlightTexture (POIButton.lua), 32 px
Journal.RING_OUTER_SIZE, Journal.RING_INNER_SIZE = 75, 32
Journal.RING_ALPHA = 0.45                        -- softer than the game's full-strength glow
Journal.PIN_TEMPLATE = "QuestPinTemplate"        -- QuestDataProviderMixin:GetPinTemplate()

-- The map's pin for a quest, read from its pin pool (nothing written).
function Journal.PinFor(map, questID)
    local pools = map.pinPools
    local pool = type(pools) == "table" and pools[Journal.PIN_TEMPLATE]
    if type(pool) ~= "table" or type(pool.EnumerateActive) ~= "function" then return nil end
    local ok, iter, state, start = pcall(pool.EnumerateActive, pool)
    if not ok or type(iter) ~= "function" then return nil end
    for a, b in iter, state, start do
        -- pairs over activeObjects: the pin is either the key (a plain pool) or the value.
        for _, pin in ipairs({ a, b }) do
            if type(pin) == "table" and rawget(pin, "questID") == questID and pin.IsShown and pin:IsShown() then return pin end
        end
    end
    return nil
end

local function makeRing(child)
    local r = CreateFrame("Frame")   -- no parent, then onto the canvas (see makeBlob)
    r:SetParent(child)
    r:SetSize(Journal.RING_OUTER_SIZE, Journal.RING_OUTER_SIZE)
    r:EnableMouse(false)
    r.outer = r:CreateTexture(nil, "OVERLAY")
    r.outer:SetSize(Journal.RING_OUTER_SIZE, Journal.RING_OUTER_SIZE)
    r.outer:SetPoint("CENTER", r, "CENTER", 0, 0)
    r.outer:SetBlendMode("ADD")
    r.inner = r:CreateTexture(nil, "OVERLAY", nil, 1)
    r.inner:SetSize(Journal.RING_INNER_SIZE, Journal.RING_INNER_SIZE)
    r.inner:SetPoint("CENTER", r, "CENTER", 0, 0)
    r.inner:SetBlendMode("ADD")
    if r.outer.SetAtlas then DUI.SafeCall(r.outer.SetAtlas, r.outer, Journal.RING_OUTER) end
    if r.inner.SetAtlas then DUI.SafeCall(r.inner.SetAtlas, r.inner, Journal.RING_INNER) end
    r.outer:SetAlpha(Journal.RING_ALPHA)
    r.inner:SetAlpha(Journal.RING_ALPHA)
    r:Hide()
    return r
end

local function ringOn(child, map, questID)
    local pin = Journal.PinFor(map, questID)
    if not pin then return end
    if not ring then ring = makeRing(child); Journal.ring = ring end
    ring:ClearAllPoints()
    ring:SetPoint("CENTER", pin, "CENTER", 0, 0)
    -- The pin keeps its size as the map zooms (its own scale); match it.
    local ps, cs = pin:GetEffectiveScale(), child:GetEffectiveScale()
    if type(ps) == "number" and type(cs) == "number" and cs > 0 then ring:SetScale(ps / cs) end
    ring:SetFrameLevel((pin:GetFrameLevel() or 0) + 1)
    ring:Show()
end

-- Lights questID's area and icon on the map (nil = none). Only on a map that shows
-- quests, and with the game's "Quest objectives on the map" (questPOI) on.
function Journal.Light(questID)
    if blob then DUI.SafeCall(blob.DrawNone, blob) end
    if ring then ring:Hide() end
    if type(questID) ~= "number" then return end
    if type(GetCVarBool) == "function" and GetCVarBool("questPOI") == false then return end
    local child, map = canvas()
    if not child then return end
    local mapID = map.mapID
    if type(mapID) ~= "number" or not Journal.MapShowsQuests(mapID) then return end
    ringOn(child, map, questID)
    if Journal.noBlob then return end
    if not blob then
        blob = makeBlob(child, map)
        if not blob then Journal.noBlob = true; return end   -- this client can't create one; the ring and ping still work
        Journal.blob = blob
    end
    blob:SetFrameLevel(blobLevel(map))
    DUI.SafeCall(blob.SetMapID, blob, mapID)
    DUI.SafeCall(blob.DrawBlob, blob, questID, true)
end

function Journal.Track(q)
    local QL = C_QuestLog
    if q.watched then
        if QL then ns.Clicks.Watch(QL.RemoveQuestWatch, q.id) end
        q.watched = false
        data.watched = math.max(0, (data.watched or 1) - 1)
    else
        local most = type(MAX_QUEST_WATCHES) == "number" and MAX_QUEST_WATCHES or Journal.WATCH_MAX
        if (data.watched or 0) >= most then
            refuse(type(QUEST_WATCH_TOO_MANY) == "string" and QUEST_WATCH_TOO_MANY:format(most)
                or L["You can track up to %d quests."]:format(most))
            return
        end
        if QL then ns.Clicks.Watch(QL.AddQuestWatch, q.id) end
        q.watched = true
        data.watched = (data.watched or 0) + 1
    end
    if S.page == "list" then Journal.FillList(false) else Journal.PaintFooter(q) end
end

function Journal.Share(q)
    -- A menu left open as combat started still ends up here.
    if InCombatLockdown() then
        refuse(ERR_NOT_IN_COMBAT or L["Not in combat."])
        return
    end
    if type(QuestLogPushQuest) == "function" and q.logIndex then
        QuestLogPushQuest(q.logIndex)
        if DUI.Sound then DUI.Sound.Kit("IG_QUEST_LOG_OPEN") end   -- the game's log plays it on a share
    end
end

-- The footer's Abandon asks first (W.Confirm: "Abandon?", 3 s). Its second click
-- lands here, as does the tracker popup's yes. Runs the game's own steps (like its
-- quest log: select, mark, abandon) and restores the old selection. The quest's
-- page goes back to the list if open; any other page stays.
function Journal.Abandon(q)
    local QL = C_QuestLog
    if not (QL and QL.SetSelectedQuest and QL.SetAbandonQuest and QL.AbandonQuest) then return end
    local before = call(QL.GetSelectedQuest)
    QL.SetSelectedQuest(q.id)
    QL.SetAbandonQuest()
    QL.AbandonQuest()
    if type(PlaySound) == "function" and SOUNDKIT then PlaySound(SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST) end
    if type(before) == "number" and before ~= q.id then QL.SetSelectedQuest(before) end
    if S.page == "quest" and S.quest == q.id then Journal.ShowList() end
end

-- What abandoning removes, the game's way (QuestMapQuestOptions_AbandonQuest: the
-- same steps, then the names of the items it can name). nil = nothing.
function Journal.AbandonItems(q)
    local QL = C_QuestLog
    if not (QL and QL.GetAbandonQuestItems and QL.SetSelectedQuest and QL.SetAbandonQuest) then return nil end
    local before = call(QL.GetSelectedQuest)
    QL.SetSelectedQuest(q.id)
    QL.SetAbandonQuest()
    local items = call(QL.GetAbandonQuestItems)
    if type(before) == "number" and before ~= q.id then QL.SetSelectedQuest(before) end
    if type(items) ~= "table" then return nil end
    local names = {}
    for _, id in ipairs(items) do
        local name = call(api(C_Item, "GetItemNameByID"), id)
        if type(name) == "string" then names[#names + 1] = name end
    end
    return #names > 0 and table.concat(names, ", ") or nil
end

local function alsoDestroys(items)
    return L["Also destroys %s."]:format(Win().Parts.Hex(Style.INK.WARN) .. items .. "|r")
end

-- The warning card over the page while Abandon is asking about q; nil removes it.
function Journal.Warn(q)
    local c = Journal.warn
    if not c then return end
    local items = q and Journal.AbandonItems(q)
    if items then
        c:Set(alsoDestroys(items))
        if not c.up then
            c.up = true
            DUI.Motion.Fade(c, 0, 1, DUI.Motion.FAST)
        end
    elseif c.up then
        c.up = false
        DUI.Motion.Fade(c, 1, 0, DUI.Motion.FAST)
    end
end

-- The tracker's Abandon: a yes/no box right there naming the quest and what it
-- removes, no map or log needed (the journal may be off or folded). Checked again
-- on yes, since the quest may be gone by then.
function Journal.AbandonPopup(q)
    local text = L["Abandon \"%s\"?"]:format(q.title or "")
    local items = Journal.AbandonItems(q)
    if items then text = text .. "\n" .. alsoDestroys(items) end
    local d = { id = q.id }
    DUI.Widgets.Ask({ key = "abandonQuest", text = text, onYes = function()
        if Journal.CanAbandon(d) then Journal.Abandon(d) end
    end })
end

-- Right-click menus. The game's quest log has them (QuestMapFrame.lua
-- QuestMapLogTitleButton_CreateContextMenu, QuestMapLogHeaderButton_...); these
-- offer the same through W.OpenMenu and the journal's own actions. Abandon opens
-- the quest with the footer's Abandon already asking, so one stray click never
-- drops a quest.

function Journal.MenuKeys(q)
    local keys, text = {}, {}
    local function add(k, t) keys[#keys + 1] = k; text[k] = t end
    if ns.Clicks.CanTurnMap() then add("map", L["Show on map"]) end
    add("track", q.watched and (UNTRACK_QUEST or L["Untrack"]) or (TRACK_QUEST or L["Track"]))
    local focused = call(api(C_SuperTrack, "GetSuperTrackedQuestID")) == q.id
    add("focus", focused and (STOP_SUPER_TRACK_QUEST or L["Stop focusing"]) or (SUPER_TRACK_QUEST or L["Focus@@quest"]))
    if Journal.CanShare(q) then add("share", SHARE_QUEST or L["Share@@quest"]) end
    if Journal.CanAbandon(q) then add("abandon", ABANDON_QUEST or L["Abandon"]) end
    return keys, text
end

function Journal.Do(k, q)
    if k == "map" then Journal.Map(q)
    elseif k == "track" then Journal.Track(q)
    elseif k == "focus" then
        local ST = C_SuperTrack
        if ST and ST.SetSuperTrackedQuestID then
            local on = call(ST.GetSuperTrackedQuestID) == q.id
            if on and ns.Route then ns.Route.LetGo(q.id) end
            DUI.SafeCall(ST.SetSuperTrackedQuestID, on and 0 or q.id)
        end
    elseif k == "share" then Journal.Share(q)
    elseif k == "abandon" then
        Journal.ShowQuest(q.id)
        Journal.AskAbandon()
    end
end

-- The footer's Abandon (button 4) with W.Confirm, set up once on the footer's own
-- button. Switching between rest and asking lays out the footer again, so the row
-- shares its space by the label shown. The right-click menu arrives here already
-- asking, so the label names what happens; a longer "Click again to abandon"
-- doesn't fit in this row.
Journal.ASKING = L["Abandon?"]

local function abandonButton()
    local b = f and f.quest.footer.buttons[4]
    if not b then return nil end
    if not b.confirm then
        b.confirm = true
        DUI.Widgets.Confirm(b, function() return ABANDON_QUEST_ABBREV or L["Abandon"] end, function()
            local now = S.page == "quest" and S.quest and find(S.quest)
            if now then
                Journal.Abandon(now)
                return true   -- the game's abandon sound, not W.Confirm's
            end
        end, Journal.ASKING)
        local paint = b.Paint
        function b.Paint()
            paint()
            if b.armed ~= b.wasArmed then
                b.wasArmed = b.armed
                local now = S.page == "quest" and S.quest and find(S.quest)
                if now then Journal.PaintFooter(now) end
                Journal.Warn(b.armed and now or nil)
            end
        end
    end
    return b
end

-- The open quest's Abandon starts asking (from the journal's right-click menu).
function Journal.AskAbandon()
    local b = abandonButton()
    if b and not b.armed and not b.off and b:IsVisible() then b:GetScript("OnClick")(b) end
end

-- Back to rest (another page, or the journal closed).
local function calm()
    local b = f and f.quest.footer.buttons[4]
    if b and b.armed then b.armed = false; b.Paint() end
end

-- Close the menu when the journal goes (map closed, log folded), but only if it's
-- a journal row or zone menu.
function Journal.CloseMenu()
    local W = DUI.Widgets
    local owner = W and W.menuOwner
    while type(owner) == "table" and owner.GetParent do
        if owner == f then return W.CloseMenu() end
        owner = owner:GetParent()
    end
end

function Journal.Menu(q, owner)
    local W = DUI.Widgets
    if not (W and W.OpenMenu) then return end
    local keys, text = Journal.MenuKeys(q)
    ns.Clicks.PluginRows(q, keys, text)
    W.OpenMenu(owner, keys, text, nil, function(k)
        if k:sub(1, 7) == "plugin:" then DUI.SafeCall(ns.Clicks.Do, k, q)
        else DUI.SafeCall(Journal.Do, k, q) end
    end)
end

-- Zone menu: track or untrack every quest in it (like the game's header menu).
function Journal.TrackZone(name, on)
    local QL = C_QuestLog
    if not QL then return end
    local most = type(MAX_QUEST_WATCHES) == "number" and MAX_QUEST_WATCHES or Journal.WATCH_MAX
    local count = data.watched or 0
    for _, g in ipairs(data.groups) do
        if g.name == name then
            for _, q in ipairs(g.quests) do
                if on and not q.watched and count < most and QL.AddQuestWatch then
                    ns.Clicks.Watch(QL.AddQuestWatch, q.id); q.watched = true; count = count + 1
                elseif not on and q.watched and QL.RemoveQuestWatch then
                    ns.Clicks.Watch(QL.RemoveQuestWatch, q.id); q.watched = false; count = count - 1
                end
            end
        end
    end
    data.watched = count
    Journal.FillList(false)
end

function Journal.ZoneMenu(name, owner)
    local W = DUI.Widgets
    if not (W and W.OpenMenu) then return end
    local keys = { "all", "none" }
    local text = { all = QUEST_LOG_TRACK_ALL or L["Track all"], none = QUEST_LOG_UNTRACK_ALL or L["Untrack all"] }
    W.OpenMenu(owner, keys, text, nil, function(k) DUI.SafeCall(Journal.TrackZone, name, k == "all") end)
end

function Journal.PaintFooter(q)
    if not f then return end
    local ab = f.quest.footer.buttons[4]
    local asking = ab and ab.armed
    -- A controller can't turn the map from here, so the quest arrow takes that spot.
    local first = { text = L["Show on map@@short"], primary = true, onClick = function() Journal.Map(q) end }
    if not ns.Clicks.CanTurnMap() then
        local focused = call(api(C_SuperTrack, "GetSuperTrackedQuestID")) == q.id
        first = { text = focused and (STOP_SUPER_TRACK_QUEST or L["Stop focusing"]) or (SUPER_TRACK_QUEST or L["Focus@@quest"]),
                  primary = true, onClick = function() Journal.Do("focus", q); Journal.PaintFooter(q) end }
    end
    f.quest.footer:Set({
        first,
        { text = q.watched and (UNTRACK_QUEST_ABBREV or L["Untrack"]) or (TRACK_QUEST_ABBREV or L["Track"]),
          onClick = function() Journal.Track(q) end },
        { text = SHARE_QUEST_ABBREV or L["Share@@quest"], off = not Journal.CanShare(q), onClick = function() Journal.Share(q) end },
        { text = asking and Journal.ASKING or (ABANDON_QUEST_ABBREV or L["Abandon"]),
          off = not Journal.CanAbandon(q) },
    })
    abandonButton()
end

-- Pages

-- The map a quest's page turned away from (the game's returnMapID): going back to
-- the list turns it back. Kept only out of combat, when the map may be turned.
local returnMap = nil
local function mapNow()
    local map = _G.WorldMapFrame
    local id = type(map) == "table" and type(map.GetMapID) == "function" and map:GetMapID() or nil
    return type(id) == "number" and id or nil
end

function Journal.ShowList(lift)
    if not f then return end
    if S.page == "quest" and returnMap and not InCombatLockdown() and ns.Clicks.CanTurnMap() and C_Map and C_Map.OpenWorldMap then
        DUI.SafeCall(C_Map.OpenWorldMap, returnMap)
    end
    returnMap = nil
    S.page, S.quest = "list", nil
    calm()
    Journal.Light(nil)
    f.quest:Hide()
    f.list:Show()
    Journal.FillList(lift ~= false)
    -- The page's own pieces lift in with its rows (the window kit's page swap).
    if lift ~= false then Win().Feel.Stagger({ f.list.search }, 0) end
end

-- Opening a quest turns the map to it and pings it, as the game's log does
-- (QuestMapFrame_ShowQuestDetails). there: the map is already on it (a tracker
-- click opened it there, a pin on it was clicked).
function Journal.ShowQuest(id, there)
    local q = f and find(id)
    if not q then return end
    if not there and ns.Clicks.CanTurnMap() then
        if S.page ~= "quest" and not InCombatLockdown() then returnMap = mapNow() end
        Journal.Map(q)
    end
    S.page, S.quest = "quest", id
    calm()
    Journal.Spot(nil)
    f.list:Hide()
    f.quest:Show()
    Journal.FillQuest(true)
    Win().Feel.Stagger({ f.quest.footer.frame }, 0)
    Journal.Light(id)
end

-- A controller: the game gives the D-pad to its world map, not to the journal
-- over it. The journal never sits inside the map: its scripts would run in the
-- middle of the game opening or closing it, and the game then refuses its own
-- buttons until a reload. So while the map's D-pad is on its quest log, Daylight
-- UI puts it on the journal's rows (f.padHost, Pad.lua), and the journal takes
-- its own buttons while it shows (Pad.Take), as
-- the game's quest log does: X tracks or untracks the quest on the row or page
-- (no walk down to the footer), Y its menu, the left menu button the search,
-- and B on a quest's page goes back to the list.
local function padQuest(stop)
    if type(stop) == "table" and type(stop.quest) == "table" and stop.quest.id then return stop.quest, stop end
    if S.page == "quest" and S.quest then return find(S.quest), nil end
end

-- A zone's heading on the list: its zone's name.
local function padZone(stop)
    if S.page ~= "list" or type(stop) ~= "table" or type(stop.quest) == "table" then return nil end
    return type(stop.zone) == "string" and stop.zone or nil
end

-- The map keeps its own controller footer under its bottom right corner (it
-- says Back), so the journal's bar sits to its left instead of on top of it.
Journal.PAD_FOOTERS = { "questLogFooter", "questDetailsFooter", "worldMapFooter" }
function Journal.PadPlace(bar)
    local map = _G.WorldMapFrame
    if type(map) == "table" then
        for _, name in ipairs(Journal.PAD_FOOTERS) do
            local footer = map[name]
            local legend = type(footer) == "table" and footer.inputLegend
            if type(legend) == "table" and legend.IsVisible and legend:IsVisible() then
                bar:SetPoint("TOPRIGHT", legend, "TOPLEFT", -DUI.Pad.HINT_GAP, 0)
                return
            end
        end
    end
    bar:SetPoint("TOP", f, "BOTTOM", 0, -DUI.Pad.HINT_GAP)
end

function Journal.PadSetup()
    f.padNoDefaults = true
    f.padGameBack = true
    f.padHintsPlace = Journal.PadPlace
    f.padHost = function()
        local map = _G.WorldMapFrame
        if type(map) ~= "table" or not map:IsVisible() then return nil end
        if type(map.IsMapFocused) == "function" and map:IsMapFocused() then return nil end
        return map
    end
    f.padReveal = function(stop)
        local page = S.page == "quest" and f.quest or f.list
        page.stack:Reveal(stop)
    end
    f.padSelect = function(stop) if type(stop) == "table" and stop.quest then return L["Open"] end end
    f.padKeys = {
        { key = "X", follow = true, when = function(at) return padQuest(at) ~= nil end,
          label = function(at)
              local q = padQuest(at)
              return q and q.watched and (UNTRACK_QUEST or L["Untrack"]) or (TRACK_QUEST or L["Track"])
          end,
          run = function(at) local q = padQuest(at); if q then Journal.Track(q) end end },
        -- On a zone's heading too: left to the game's own Y, the map opened its
        -- header menu on Daylight UI's heading, which it can't read a zone from,
        -- so Track all and Untrack all did nothing.
        -- Not the game's CONTEXT_ACTION_LABEL_MORE_ACTIONS: in Russian it says "Of details".
        { key = "Y", follow = true, label = L["More"],
          when = function(at) return padQuest(at) ~= nil or padZone(at) ~= nil end,
          run = function(at)
              local q, row = padQuest(at)
              if q then return Journal.Menu(q, row or f.quest.footer.frame) end
              local zone = padZone(at)
              if zone then Journal.ZoneMenu(zone, at) end
          end },
        { key = "MENU_LEFT", follow = true, label = SEARCH or L["Search"],
          when = function() return S.page == "list" and f.list.search:IsVisible() end,
          run = function() f.list.search:SetFocus() end },
        { key = "B", follow = true, label = BACK or L["Back"],
          when = function() return S.page == "quest" end,
          run = function() Journal.ShowList() end },
        -- The map's own footer turns D-pad left into "World Map" anywhere in its
        -- quest log, so on the footer row Daylight UI steps left itself until
        -- the left end (Show on map), where left is the map's again.
        { key = "LEFT", follow = true,
          when = function(at) return Journal.PadLeftOf(at) ~= nil end,
          run = function(at) DUI.Pad.Aim(Journal.PadLeftOf(at)) end },
    }
end

-- The footer button left of the stop, if the stop is one of the footer's.
function Journal.PadLeftOf(at)
    if not (f and S.page == "quest" and type(at) == "table") then return nil end
    return f.quest.footer:Beside(at, -1)
end

-- The tracker's click: open the map with the log on this quest's page. The map's
-- own opening calls can't do it (QuestMapFrame_OpenToQuestDetails taints the map),
-- so the request waits here for OnShow, during or after the call. A folded log
-- doesn't take it, so it expires and a later open shows the list.
function Journal.OpenTo(id, mapID)
    if InCombatLockdown() then return ns.Clicks.OpenMap(id, mapID) end
    want, wantUntil = id, GetTime() + Journal.WANT_WAIT
    ns.Clicks.OpenMap(id, mapID)
    if not (f and f:IsVisible()) then return end
    if want then    -- already open
        if S.page == "quest" and S.quest == id then
            want, wantUntil = nil, nil
        else
            data = Journal.Read()
            Journal.Arrive()
        end
    end
    Journal.LightAgain(id)
end

-- The quest's page if a tracker click asked for it, otherwise the list.
function Journal.Arrive()
    local id = want
    local late = id and GetTime() > wantUntil
    want, wantUntil = nil, nil
    returnMap = nil
    if id and not late and find(id) then Journal.ShowQuest(id, true) else Journal.ShowList(true) end
end

-- Whether two reads of the log hold the same values. A value the client keeps
-- secret can't be compared, so it counts as a change.
local function sameRead(a, b, depth)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" or depth > 6 then return false end
    for k, v in pairs(a) do
        local w = b[k]
        if DUI.IsSecret(v) or DUI.IsSecret(w) then return false end
        if type(v) == "table" then
            if not sameRead(v, w, depth + 1) then return false end
        elseif type(v) ~= "function" and v ~= w then
            return false
        end
    end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
Journal.SameRead = function(a, b) return sameRead(a, b, 0) end

-- Re-read the log and fill the visible page (no lift, it's an update).
-- onlyIfChanged: a quest log event. In a dungeon the party's quest updates
-- fire many times a second, and every refill rebuilt the rows under the mouse,
-- so a click on a quest, Track or Back never landed. Those refill only when
-- something the page shows is different.
function Journal.Refresh(lift, onlyIfChanged)
    if not (f and f:IsVisible()) then return end
    local fresh = Journal.Read()
    if onlyIfChanged and sameRead(data, fresh, 0) then return end
    data = fresh
    if S.page == "quest" and S.quest and find(S.quest) then Journal.FillQuest(lift) else Journal.ShowList(lift) end
end

-- The log events that fire often and need a refill only when the read changes.
Journal.QUIET = { QUEST_LOG_UPDATE = true, UNIT_QUEST_LOG_CHANGED = true }
local pending, onlyQuiet = false, true
function Journal.Soon(quiet)
    if not quiet then onlyQuiet = false end
    if pending then return end
    pending = true
    local function run()
        local check = onlyQuiet
        pending, onlyQuiet = false, true
        DUI.SafeCall(Journal.Refresh, false, check)
    end
    if C_Timer and C_Timer.After then C_Timer.After(0, run) else run() end
end

-- Item and quest data arrive for anything any addon asked about, often many
-- in a row, so only the ones the open page waits for refill it.
Journal.waitItems = {}
function Journal.OnEvent(event, id)
    if event == "GET_ITEM_INFO_RECEIVED" then
        if not (S.page == "quest" and Journal.waitItems[id]) then return end
    elseif event == "QUEST_DATA_LOAD_RESULT" then
        if not (S.page == "quest" and S.quest == id) then return end
    elseif event == "SUPER_TRACKING_CHANGED" and S.page == "quest" then
        -- Another quest picked as the focus (its map pin, the tracker's icon) while a
        -- page is open: the game's log leaves the page; this one turns to that quest's.
        local now = call(api(C_SuperTrack, "GetSuperTrackedQuestID"))
        if type(now) == "number" and now ~= 0 and now ~= S.quest and find(now) then Journal.ShowQuest(now, true) end
    end
    Journal.Soon(Journal.QUIET[event] == true)
end

Journal.EVENTS = { "QUEST_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED", "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_ACCEPTED", "QUEST_REMOVED",
                   "QUEST_TURNED_IN", "GROUP_ROSTER_UPDATE", "UNIT_QUEST_LOG_CHANGED", "ZONE_CHANGED_NEW_AREA", "SUPER_TRACKING_CHANGED",
                   "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }

-- Covering the game's panel

-- Sets the game's pieces in the panel to alpha 0 under the journal (on), or back (off).
-- The game's pieces under the journal, see-through but still there, would be
-- stops for the controller's D-pad, which then got stuck on things nobody can
-- see. The game's own mark keeps them out (out of combat only).
local skipped = setmetatable({}, { __mode = "k" })   -- marked by the journal, so only those are cleared
local function skipOnPad(frames, on)
    if type(SmartNavigation_MarkFrameIgnored) ~= "function" then return end
    DUI.AfterCombat(function()
        for _, o in ipairs(frames) do
            if on and not skipped[o] then
                skipped[o] = true
                SmartNavigation_MarkFrameIgnored(o)
            elseif not on and skipped[o] then
                skipped[o] = nil
                if type(SmartNavigation_ClearIgnoreStatus) == "function" then SmartNavigation_ClearIgnoreStatus(o) end
            end
        end
    end, "journal:padskip")
end

-- Only the game's own pieces go see-through: the ones its layout names on the
-- panel (the list, the tabs, the legend). Another addon's panel or tab docked in
-- the log is left alone, or it stayed invisible when the player picked it.
function Journal.GamePieces(qm)
    local own = {}
    for _, v in pairs(qm) do
        if type(v) == "table" then own[v] = true end
    end
    return own
end

function Journal.Veil(on)
    local qm = Journal.Panel()
    if not qm then return end
    local frames = {}
    local own = Journal.GamePieces(qm)
    local function each(o)
        if o == f or type(o) ~= "table" or type(o.SetAlpha) ~= "function" then return end
        if not own[o] and veiled[o] == nil then return end
        if on then
            if veiled[o] == nil then veiled[o] = o:GetAlpha() or 1 end
            o:SetAlpha(0)
        elseif veiled[o] ~= nil then
            o:SetAlpha(veiled[o])
            veiled[o] = nil
        end
    end
    for _, c in ipairs({ qm:GetChildren() }) do
        each(c)
        if c ~= f and own[c] then frames[#frames + 1] = c end
    end
    for _, r in ipairs({ qm:GetRegions() }) do each(r) end
    skipOnPad(frames, on)
end

-- The game's quest list under the journal rebuilds itself whenever a quest pin
-- on the map is entered or left (QuestLogScrollFrameMixin:OnMapCanvasPinEnter
-- and Leave). With a controller the map "leaves" every pin it takes off
-- (MapCanvasMixin:UnregisterPin), so each open and close rebuilt the hidden list
-- once per quest pin: half a second with 19 pins. Nobody sees that list while
-- the journal covers it, so it stops listening. Taking a callback out of the
-- registry is plain addon use (the journal adds its own the same way). Putting
-- the game's back from here would run it tainted, so switching the journal off
-- leaves it out until the next reload: only the game's list's row light on a
-- hovered pin waits for that.
Journal.LIST_PIN_EVENTS = { "MapCanvas.QuestPin.OnEnter", "MapCanvas.QuestPin.OnLeave" }
local listQuiet = false
function Journal.QuietList()
    if listQuiet then return end
    local qs, reg = _G.QuestScrollFrame, _G.EventRegistry
    if type(qs) ~= "table" or type(reg) ~= "table" or type(reg.UnregisterCallback) ~= "function" then return end
    listQuiet = true
    for _, e in ipairs(Journal.LIST_PIN_EVENTS) do pcall(reg.UnregisterCallback, reg, e, qs) end
end

-- The search box runs up to the quest count beside it. Its right side hangs off
-- the count's left, so a wider font or count pushes the box shorter instead of
-- running under it. Both sides are placed by their middles, on the count's line.
Journal.COUNT_GAP = 8
local function searchBox(page, count)
    local E = DUI.Win.EDGE
    local e = DUI.Widgets.Input(page, { search = true, maxLetters = 60, hint = SEARCH or L["Search"],
        onChange = function(text)
            if text ~= S.query then
                S.query = text
                Journal.FillList(false)
            end
        end })
    e:SetPoint("LEFT", page, "TOPLEFT", E, Journal.COUNT_Y)
    e:SetPoint("RIGHT", count, "LEFT", -Journal.COUNT_GAP, 0)
    return e
end

-- The panel's background at `journalOpacity`.
function Journal.PaintBack()
    local bg = Style.BACKGROUND
    DUI.Palette.Paint(f.bg, "SetVertexColor", bg, db.journalOpacity)
end

-- The holder shows while the journal is on and the game's panel is on screen,
-- with the panel's strata, scale and fade. Its OnUpdate (only while shown) keeps
-- up with the map fading as you move, a scale change, and the panel going away.
local holder
local function plainNumber(v) return type(v) == "number" and not (issecretvalue and issecretvalue(v)) end
-- Another addon's panel docked in the game's quest log (OpenMap's dungeon panel:
-- Bosses, Quests, Loot) covers it from far above the log's own pieces. When the
-- journal was the log's child it lay under such a panel; from its holder it steps
-- aside instead. A small button another addon puts in the log doesn't count.
Journal.COVER_EVERY = 0.2
function Journal.Covered(qm)
    local w, h = qm:GetWidth(), qm:GetHeight()
    if not (plainNumber(w) and plainNumber(h)) or w <= 0 or h <= 0 then return false end
    local mine = f:GetFrameLevel()
    for _, c in ipairs({ qm:GetChildren() }) do
        if c ~= f and not (c.IsForbidden and c:IsForbidden()) and c:IsShown() then
            local level, cw, ch = c:GetFrameLevel(), c:GetWidth(), c:GetHeight()
            if plainNumber(level) and level > mine and plainNumber(cw) and plainNumber(ch)
                and cw >= w * 0.8 and ch >= h * 0.5 then
                return true
            end
        end
    end
    return false
end

-- Another addon's tab picked in the log (ForeverCore's shared quest log tabs,
-- Shortest Path's Nearby services) hides every one of the log's own content
-- frames and shows its panel in their place, the log itself staying open.
function Journal.OtherTab(qm)
    local frames = qm.ContentFrames
    if type(frames) ~= "table" or frames[1] == nil then return false end
    for _, c in ipairs(frames) do
        if type(c) == "table" and type(c.IsShown) == "function" and c:IsShown() then return false end
    end
    return true
end

-- Looked at every COVER_EVERY on the holder's tick (it walks the log's children),
-- at once from the map's hooks. While stepped aside the holder is hidden, so a
-- slow ticker looks for the panel going away, and stops with it or the map.
local ticking, coverAt, covered, aside = false, 0, false, nil
local function stepAside(on)
    if on and not aside then
        aside = C_Timer.NewTicker(Journal.COVER_EVERY, function() Journal.Follow() end)
    elseif not on and aside then
        aside:Cancel()
        aside = nil
    end
end

-- The map's X and its maximize button sit on the map's border, and some map
-- addons move the quest log up under them. The journal lies above the border,
-- so it starts below those buttons whenever they overlap its top. Returns how
-- far down, in the log's own units.
local function plainEdges(r)
    if not (r and r.IsVisible and r:IsVisible()) then return end
    local l, rt, t, b, s = r:GetLeft(), r:GetRight(), r:GetTop(), r:GetBottom(), r:GetEffectiveScale()
    if plainNumber(l) and plainNumber(rt) and plainNumber(t) and plainNumber(b) and plainNumber(s) then
        return l * s, rt * s, t * s, b * s
    end
end
function Journal.ClearOfClose(qm)
    local border = type(_G.WorldMapFrame) == "table" and _G.WorldMapFrame.BorderFrame
    if type(border) ~= "table" then return 0 end
    local ql, qr, qt = plainEdges(qm)
    if not ql then return 0 end
    local low
    for _, key in ipairs({ "CloseButton", "MaximizeMinimizeFrame" }) do
        local l, r, t, b = plainEdges(type(border[key]) == "table" and border[key] or nil)
        if l and r > ql and l < qr and t > b and b < qt then low = math.min(low or b, b) end
    end
    if not low then return 0 end
    local s = qm:GetEffectiveScale()
    return (plainNumber(s) and s > 0) and (qt - low) / s or 0
end

-- The map's corner grip (Skins) sits in the holder while it covers that corner,
-- so it hears of every change.
local function showHolder(on)
    if holder:IsShown() == on then return end
    holder:SetShown(on)
    DUI.Fire("QuestJournalCovers", on)
end

-- The skinned map's own background lies behind the whole quest log, so the log
-- never got clearer than it. While the journal covers the log, that background
-- leaves the log's area free (Style.BackHole) and `journalOpacity` alone counts.
local function clearBehind(qm, on)
    local map = _G.WorldMapFrame
    local s = Style.GetShell(map)
    if not (s and s.bg) then return end
    local drop = on and (f.dropTop or 0) or nil
    if drop == (s.hole and s.hole.top) then return end
    local hole
    if on then
        -- What's left of the window past the log, in its own units.
        local r, b, mr, mb = qm:GetRight(), qm:GetBottom(), map:GetRight(), map:GetBottom()
        local known = plainNumber(r) and plainNumber(b) and plainNumber(mr) and plainNumber(mb)
        hole = { region = qm, top = drop, right = known and mr - r or 0, bottom = known and b - mb or 0 }
    end
    Style.BackHole(s, hole)
end

function Journal.Follow()
    local qm = Journal.Panel()
    if not (holder and qm and f) then return end
    if not (f:IsShown() and qm:IsVisible()) then
        -- A closed map keeps it as it was, ready for the next open.
        if not f:IsShown() or _G.WorldMapFrame:IsVisible() then clearBehind(qm, f:IsShown() and qm:IsVisible()) end
        stepAside(false)
        showHolder(false)
        return
    end
    local now = GetTime()
    if not ticking or now >= coverAt then
        coverAt = now + Journal.COVER_EVERY
        covered = Journal.Covered(qm)
        local drop = Journal.ClearOfClose(qm)
        if math.abs(drop - (f.dropTop or 0)) > 0.5 then
            f.dropTop = drop
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", qm, "TOPLEFT", 0, -drop)
            f:SetPoint("BOTTOMRIGHT", qm, "BOTTOMRIGHT")
        end
    end
    -- Read every time: picking a tab should swap the panels at once.
    local away = covered or Journal.OtherTab(qm)
    stepAside(away)
    clearBehind(qm, not away)
    if away then
        showHolder(false)
        return
    end
    local strata = qm:GetFrameStrata()
    if holder:GetFrameStrata() ~= strata then holder:SetFrameStrata(strata) end
    local ui = UIParent:GetEffectiveScale()
    local scale = ui > 0 and qm:GetEffectiveScale() / ui or 1
    if math.abs(holder:GetScale() - scale) > 0.0001 then holder:SetScale(scale) end
    -- Unreadable (a secret alpha somewhere up the map's chain): left as it is.
    local uiAlpha, mapAlpha = UIParent:GetEffectiveAlpha(), qm:GetEffectiveAlpha()
    if plainNumber(uiAlpha) and plainNumber(mapAlpha) then
        local alpha = uiAlpha > 0 and math.min(1, mapAlpha / uiAlpha) or 0
        if math.abs(holder:GetAlpha() - alpha) > 0.001 then holder:SetAlpha(alpha) end
    end
    showHolder(true)
end

function Journal.Build()
    local qm = Journal.Panel()
    if f or not qm then return f end
    holder = CreateFrame("Frame", "DaylightUIQuestJournalHolder", UIParent)
    holder:SetAllPoints(UIParent)
    holder:Hide()
    holder:SetScript("OnUpdate", function()
        ticking = true
        Journal.Follow()
        ticking = false
    end)
    Journal.holder = holder
    -- Shown with the map (the game's OnShow has laid the panel out by then; once
    -- more a frame later in case it lays it out after), and after the map's side
    -- panel opens or closes (SetQuestLogPanelShown ends in UpdateUIPanelPositions).
    local map = _G.WorldMapFrame
    if type(map) == "table" and map.HookScript then
        map:HookScript("OnShow", function()
            Journal.Follow()
            C_Timer.After(0, Journal.Follow)
        end)
        map:HookScript("OnHide", Journal.Follow)
    end
    if type(_G.UpdateUIPanelPositions) == "function" then
        hooksecurefunc("UpdateUIPanelPositions", Journal.Follow)
    end
    DUI.On("PadChanged", function() DUI.AfterCombat(Journal.Follow, "journal:follow") end)
    f = CreateFrame("Frame", "DaylightUIQuestJournal", holder)
    f:SetAllPoints(qm)
    f:SetFrameLevel(Journal.LEVEL)
    f:EnableMouse(true)
    f.bg = tex(f, "BACKGROUND")
    Journal.PaintBack()
    f.bg:SetAllPoints(f)
    f.edge = tex(f, "BORDER", { 1, 1, 1, 0.06 })
    f.edge:SetWidth(1)
    f.edge:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.edge:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)

    local Parts = DUI.Win.Parts
    f.list = CreateFrame("Frame", nil, f)
    f.list:SetAllPoints(f)
    f.list.count = Style.Text(f.list, Style.SIZE.small, "RIGHT")
    f.list.count:SetPoint("RIGHT", f.list, "TOPRIGHT", -DUI.Win.EDGE, Journal.COUNT_Y)
    f.list.search = searchBox(f.list, f.list.count)
    f.list.stack = Parts.Stack(f.list, { top = Journal.TOP, bottom = 8 })

    f.quest = CreateFrame("Frame", nil, f)
    f.quest:SetAllPoints(f)
    f.quest:Hide()
    f.quest.stack = Parts.Stack(f.quest, { bottom = Journal.FOOT })
    -- Plugins (DaylightUI.API): the picked quest's reward items, as the NPC window's.
    Parts.ForPlugins(f.quest.stack, "questitem", function(d)
        if not d.questID then return nil end
        return d.questID .. ":" .. d.kind .. ":" .. d.index,
            { questID = d.questID, type = d.kind, index = d.index, id = d.itemID, link = d.link() }
    end, function() Journal.FillQuest(false) end)
    f.quest.footer = Parts.Footer(f.quest, { equal = true, live = true })
    local warn = Parts.Why(f.quest, { warn = true })
    warn:SetPoint("BOTTOMLEFT", f.quest.footer.frame, "TOPLEFT", 0, Journal.WARN_Y)
    warn:SetPoint("BOTTOMRIGHT", f.quest.footer.frame, "TOPRIGHT", 0, Journal.WARN_Y)
    warn:SetFrameLevel(f.quest.footer.frame:GetFrameLevel() + 30)
    warn:SetAlpha(0)
    warn.seen = true   -- Journal.Warn fades it both ways
    warn:SetScript("OnHide", nil)
    Journal.warn = warn

    f.events = CreateFrame("Frame")
    f.events:SetScript("OnEvent", function(_, event, id) Journal.OnEvent(event, id) end)
    f:SetScript("OnShow", function()
        -- The game sets the panel's strata when the map takes it (HIGH).
        if qm.GetFrameStrata then f:SetFrameStrata(qm:GetFrameStrata()) end
        -- Over the panel's own pieces: no longer its child, so never under its level.
        local base = type(qm.GetFrameLevel) == "function" and qm:GetFrameLevel() or 0
        f:SetFrameLevel(math.max(Journal.LEVEL, base + 100))
        for _, e in ipairs(Journal.EVENTS) do pcall(f.events.RegisterEvent, f.events, e) end
        Journal.Veil(true)   -- a piece the game created since
        S.query = f.list.search:GetText() or ""
        data = Journal.Read()
        Journal.Arrive()
        if DUI.Pad.On() then DUI.Pad.Take(f) end
    end)
    f:SetScript("OnHide", function()
        f.events:UnregisterAllEvents()
        f.list.search:ClearFocus()
        calm()
        Journal.Light(nil)
        Journal.Spot(nil)
        mapHover = {}
        Journal.CloseMenu()
        DUI.Pad.Release(f)
    end)
    -- The game's quest icon on the map reports its hover (QuestPinMixin:OnMouseEnter/
    -- Leave). Only listened to, nothing of the map's is touched.
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("MapCanvas.QuestPin.OnEnter", function(_, _, questID) Journal.MapHover({ questID }) end, Journal)
        EventRegistry:RegisterCallback("MapCanvas.QuestPin.OnLeave", function() Journal.MapHover(nil) end, Journal)
    end
    Journal.PadSetup()
    Journal.frame = f
    return f
end

-- On (the setting): the journal covers the game's panel. Off: the game's own again.
function Journal.Apply()
    local on = db and db.journal ~= false
    -- Questie's map icons hover a quest the same way the game's own do.
    local spot = db and db.journalHoverIcons ~= false
    ns.Bridge.WatchHover((on or spot) and Journal.IconHover or nil)
    if on then
        if not Journal.Build() then return end
        Journal.QuietList()
        Journal.Veil(true)
        f:Show()
        Journal.Follow()
        if f:IsVisible() then Journal.Refresh(true) end
    elseif f then
        f:Hide()
        Journal.Follow()
        Journal.Veil(false)
    end
end

function Journal.Enable(mod)
    db = mod.db
    Journal.Apply()
end

function Journal.OnStyleChanged()
    if f then
        Journal.PaintBack()
        Journal.Refresh(false)
    end
end
