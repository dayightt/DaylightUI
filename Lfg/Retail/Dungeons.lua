-- The Dungeons page of retail's group finder: the random dungeons, the ones to pick
-- yourself and the follower ones, each a list at the left with the card (Card.lua)
-- beside it. What is true about them comes from Queue.lua. The Scenarios page, there only
-- while the game has them, is the same page on the scenarios' queue.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Win = DUI.Win
local Parts = Win.Parts
local Retail = DUI.Lfg.Retail
local Data, Queue, Card, Moment = Retail.Data, Retail.Queue, Retail.Card, Retail.Moment

local Page = { made = {} }
Retail.Dungeons = Page

local TOP, BUTTON, HINT = 12, 30, 34
local ROWS = { head = 30, random = 53, group = 34, dungeon = 38, note = 38 }
local LOCK = "|T" .. DUI.MEDIA .. "ui-lock.png:12:12|t "

-- The two pages: their queue and their words.
local KINDS = {
    dungeons = { category = Queue.Category, roles = true, best = "GetRandomDungeonBestChoice", offers = {},
        head = L["Random dungeons"], pick = L["Pick dungeons"], empty = L["No dungeons yet."],
        noRandom = L["No random dungeon is open"], title = L["Pick your dungeons"], many = L["%d dungeons picked"],
        none = L["Tick at least one dungeon."], inside = L["Dungeons in it"],
        refused = function() return YOU_MAY_NOT_QUEUE_FOR_DUNGEON end, join = function() return JOIN_AS_PARTY or L["Join as party"] end,
        held = function(timewalk) return INCLUDED_DUNGEONS_SUBTEXT, timewalk and INCLUDED_DUNGEONS_TIMEWALKER_EMPTY or INCLUDED_DUNGEONS_EMPTY end,
        explain = function() return LFD_RANDOM_EXPLANATION end },
    scenarios = { category = Queue.Scenario, best = "GetRandomScenarioBestChoice", offers = {},
        head = L["Random scenarios"], pick = SPECIFIC_SCENARIOS or L["Pick scenarios"], empty = L["No scenarios yet."],
        noRandom = L["No random scenario is open"], title = L["Pick your scenarios"], many = L["%d scenarios picked"],
        none = L["Tick at least one scenario."], inside = L["Scenarios in it"],
        refused = function() return YOU_MAY_NOT_QUEUE_FOR_SCENARIO end, join = function() return JOIN_AS_GROUP or L["Join as group"] end,
        held = function() return INCLUDED_SCENARIOS_SUBTEXT, INCLUDED_SCENARIOS_EMPTY end,
        explain = function(d)
            if select(3, GetDifficultyInfo(d.difficulty)) then return SCENARIO_RANDOM_HEROIC_EXPLANATION end
            return SCENARIO_RANDOM_EXPLANATION
        end,
        level = Queue.ScenarioLevel,
        noLevel = function(nearest)
            if nearest then return string.format(NO_SCENARIO_AVAILABLE_WITH_NEXT_LEVEL or L["The next scenario opens at level %d."], nearest) end
            return NO_SCENARIO_AVAILABLE or L["No scenario for your level."]
        end },
}
KINDS.dungeons.offers[LFG_SUBTYPEID_DUNGEON or 1] = true
KINDS.dungeons.offers[LFG_SUBTYPEID_HEROIC or 2] = true
KINDS.scenarios.offers[LFG_SUBTYPEID_SCENARIO or 4] = true

-- What is picked ---------------------------------------------------------------

-- The dungeons the button would queue for.
function Page.Picked(page)
    local ids = {}
    if page.view == "random" then
        ids[1] = page.pick
        return ids
    end
    for _, g in ipairs(page.groups or {}) do
        for _, e in ipairs(g) do if e.on then ids[#ids + 1] = e.id end end
    end
    return ids
end

-- The random dungeon to start on: the one picked by hand while it can be entered, else
-- the client's best choice, else the first open one.
local function choose(page)
    local open, first = {}, nil
    for _, r in ipairs(page.randoms) do
        if not r.locked then open[r.id] = true; first = first or r.id end
    end
    -- One you were sent to stays picked though it is locked, so you can read why.
    for _, r in ipairs(page.randoms) do if r.id == page.sent then return r.id end end
    if page.mine and open[page.mine] then return page.mine end
    page.mine = nil
    local get = _G[page.kind.best]
    local best = type(get) == "function" and get() or nil
    if not best then return nil end
    return open[best] and best or first
end

-- An NPC (gossip) or the adventure guide asked for a dungeon.
local function asked(page)
    local want = Page.want
    if not want or page.kind ~= KINDS.dungeons then return end
    Page.want = nil
    local queue = DungeonAppearsInRandomLFD(want.id)
    page.sent = nil
    if queue then page.view, page.mine, page.sent = "random", want.id, want.id
    else page.view = Queue.Follower(want.id) and "follower" or "specific" end
    if want.guide and queue ~= Queue.Category() then
        for id in pairs(GetLFDChoiceEnabledState({}) or {}) do SetLFGDungeonEnabled(id, false) end
        SetLFGDungeonEnabled(want.id, true)
    end
end

-- Rows ----------------------------------------------------------------------------

local function art(b, size, x)
    Parts.ItemIcon(b, size)
    b.edge:SetPoint("LEFT", b, "LEFT", x, 0)
    Parts.FitItemIcon(b)
end
local function line(b)
    local t = Parts.Rule(b)
    t:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    t:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
end
-- The game's dungeon pictures are twice as wide as high: the middle of one.
local function picture(b, id, dim)
    b.icon:SetTexture(Queue.Picture(id) or 7467179)
    b.icon:SetTexCoord(0.25, 0.75, 0, 1)
    b.icon:SetDesaturated(dim == true)
    b.icon:SetAlpha(dim and 0.5 or 1)
    DUI.Palette.Paint(b.edge, "SetVertexColor", Style.BAND, 1)
end

local function makeHead(b)
    b.text = Style.Text(b, Parts.HEAD, "LEFT")
    b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 6)
    line(b)
end
local function fillHead(b, d)
    b.text:SetText(Style.Upper(d.count and d.text .. "  " .. d.count or d.text))
    Style.InkText(b.text, "pop")
end

local function makeRandom(b)
    b.pickEdge = b:CreateTexture(nil, "BORDER", nil, 1)
    b.pickEdge:SetTexture(Parts.WHITE)
    b.pickEdge:SetWidth(3)
    b.pickEdge:SetPoint("TOPLEFT", b.pick, "TOPLEFT", 0, 0)
    b.pickEdge:SetPoint("BOTTOMLEFT", b.pick, "BOTTOMLEFT", 0, 0)
    b.pickEdge:Hide()
    art(b, 38, 9)
    b.affix = b:CreateTexture(nil, "ARTWORK")
    b.affix:SetSize(16, 16)
    b.affix:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.affix:Hide()
    b.state = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.name = Style.Text(b, Style.SIZE.head, "LEFT")
    b.name:SetPoint("BOTTOMLEFT", b.edge, "RIGHT", 10, 1)
    b.name:SetPoint("RIGHT", b.state, "LEFT", -10, 0)
    b.name:SetWordWrap(false)
    b.sub = Style.Text(b, Style.SIZE.small, "LEFT")
    b.sub:SetPoint("TOPLEFT", b.edge, "RIGHT", 10, -3)
    b.sub:SetPoint("RIGHT", b.state, "LEFT", -10, 0)
    b.sub:SetWordWrap(false)
    line(b)
end
local function fillRandom(b, d)
    picture(b, d.id, d.dim)
    b.name:SetText(d.text)
    Style.InkText(b.name, d.dim and "OFF" or "VALUE")
    b.sub:SetText(d.sub)
    Style.InkText(b.sub, d.dim and "OFF" or "LABEL")
    b.state:SetText(d.state)
    Style.InkText(b.state, d.ink, d.dim and 0.7 or 1)
    b.affix:SetShown(d.affix ~= nil)
    if d.affix then
        if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(d.affix) then b.affix:SetAtlas(d.affix)
        else b.affix:SetTexture(d.affix) end
    end
    b.state:ClearAllPoints()
    b.state:SetPoint("RIGHT", b, "RIGHT", d.affix and -32 or -8, 0)
end

-- The Raid Finder page's rows are these too.
Page.ROWS = { head = ROWS.head, random = ROWS.random, note = ROWS.note }
Page.MAKE = { head = makeHead, random = makeRandom }
Page.FILL = { head = fillHead, random = fillRandom }

local function makeGroup(b)
    b.text = Style.Text(b, Parts.HEAD, "LEFT")
    -- The game's skull for a group of heroic ones.
    b.skull = b:CreateTexture(nil, "ARTWORK")
    b.skull:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-HEROIC")
    b.skull:SetTexCoord(0, 0.5, 0, 0.625)
    b.skull:SetSize(13, 16)
    b.skull:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 5)
    b.chevron = W.Icon(b, "ui-chevron.png", 9, Style.INK.LABEL)
    b.chevron:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 9)
    b.all = W.Link(b)
    b.all:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -28, 3)
    b.all:SetScript("OnClick", function() if b.data then Page.TickGroup(b.data.page, b.data.group) end end)
    b.lock = W.Icon(b, "ui-lock.png", 11, Style.INK.OFF)
    b.lock:SetPoint("RIGHT", b.chevron, "LEFT", -10, 0)
    line(b)
end
local function fillGroup(b, d)
    local g = d.group
    b.text:SetText(Style.Upper(g.name) .. "  " .. Parts.Hex(Style.INK.LABEL) .. d.count .. "|r")
    Style.InkText(b.text, "pop")
    b.skull:SetShown(g.heroic == true)
    b.text:ClearAllPoints()
    b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", g.heroic and 18 or 0, 7)
    b.chevron:SetRotation(g.closed and math.pi / 2 or 0)
    b.lock:SetShown(g.open == 0)
    b.all:SetShown(g.open > 0 and not d.frozen)
    b.all.SetLabel(g.on == g.open and L["Untick all"] or L["Tick all"])
end

local function makeDungeon(b)
    b.tick = W.Tick(b)
    b.tick:SetPoint("LEFT", b, "LEFT", 8, 0)
    b.lock = W.Icon(b, "ui-lock.png", 12, Style.INK.OFF)
    b.lock:SetPoint("CENTER", b.tick, "CENTER", 0, 0)
    art(b, 28, 32)
    b.state = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.state:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("LEFT", b.edge, "RIGHT", 10, 0)
    b.name:SetPoint("RIGHT", b.state, "LEFT", -10, 0)
    b.name:SetWordWrap(false)
    line(b)
end
local function fillDungeon(b, d)
    -- The same dungeon again: its tick eases. A frame given to another shows at once.
    b.tick.SetOn(d.on, b.tickOf ~= d.id)
    b.tickOf = d.id
    b.tick:SetShown(not d.lock)
    b.tick:SetAlpha(d.frozen and 0.5 or 1)
    b.lock:SetShown(d.lock)
    picture(b, d.id, d.dim)
    b.name:SetText(d.text)
    Style.InkText(b.name, d.dim and "OFF" or "VALUE")
    b.state:SetText(d.state)
    Style.InkText(b.state, d.ink, d.dim and 0.7 or 1)
end

local function makeNote(b)
    b.text = Style.Text(b, Style.SIZE.body, "LEFT")
    b.text:SetPoint("LEFT", b, "LEFT", 0, 0)
    Style.InkText(b.text, "LABEL")
end
local function fillNote(b, d) b.text:SetText(d.text) end
Page.MAKE.note, Page.FILL.note = makeNote, fillNote

local function bossText(id)
    local bosses = Queue.Bosses(id)
    if bosses.dead == 0 then return nil end
    return string.format(ERR_LOOT_GONE or L["%d of %d bosses looted"], bosses.dead, #bosses)
end

local function randomRows(page)
    local queued = Queue.Ticks(page.cat) or {}
    local rows = { { kind = "head", text = page.kind.head } }
    for _, r in ipairs(page.randoms) do
        local d = r.info
        local row = { kind = "random", id = r.id, text = d.name, dim = r.locked, frozen = Queue.Mode(page.cat) ~= nil }
        if r.locked then
            row.sub, row.state, row.ink = select(2, Queue.Why(r.id)), L["Locked@@not available"], "DAMAGE"
        else
            local bosses = bossText(r.id)
            row.sub = Queue.Kind(d) .. (bosses and "  ·  " .. bosses or "")
            if queued[r.id] then
                row.queued = true
                row.state, row.ink = Page.QueuedText(page.cat), "GOOD"
            else
                local pay = Queue.Rewards(r.id)
                if pay.done or pay.again == 0 and not pay.weekly then row.state, row.ink = L["Done today"], "LABEL"
                elseif pay.again ~= 0 and (#pay > 0 or pay.money > 0 or pay.xp > 0) then row.state, row.ink = L["Reward waiting"], "GOOD"
                else row.state, row.ink = "", "LABEL" end
            end
        end
        rows[#rows + 1] = row
    end
    return rows
end

function Page.QueuedText(category, id)
    local clock = Queue.Clock(category, id)
    return clock and L["Queued"] .. "  ·  " .. clock or L["Queued"]
end

local function pickRows(page)
    local rows = {}
    local frozen = Queue.Mode(page.cat) ~= nil or LFD_IsEmpowered() == false
    for _, g in ipairs(page.groups) do
        rows[#rows + 1] = { kind = "group", id = g.id, group = g, frozen = frozen, count = g.on .. " / " .. g.open }
        if not g.closed then
            for _, e in ipairs(g) do
                rows[#rows + 1] = { kind = "dungeon", id = e.id, text = e.info.name, on = e.on, lock = e.locked, dim = e.locked, frozen = frozen,
                    state = e.locked and select(2, Queue.Why(e.id)) or Queue.Hard(e.info), ink = e.locked and "DAMAGE" or "LABEL" }
            end
        end
    end
    if #rows == 0 then rows[1] = { kind = "note", text = page.kind.empty, dim = true } end
    return rows
end

local function rowTip(b, d)
    if not (d.dim and d.id and GameTooltip) then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    Tips.Clear()
    Tips.Title(d.kind == "random" and (YOU_MAY_NOT_QUEUE_FOR_THIS or d.text) or d.page.kind.refused() or d.text)
    for _, why in ipairs((Queue.Why(d.id))) do Tips.Text(why, Style.INK.BAD) end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

-- Clicks ----------------------------------------------------------------------------

function Page.TickGroup(page, group)
    local on = group.on < group.open
    for _, e in ipairs(group) do if not e.locked then SetLFGDungeonEnabled(e.id, on) end end
    page.Refill()
end

-- A group folds away or out. Its ticks stay what they were.
local function fold(page, d, index)
    local t, g = page.table, d.group
    SetLFGHeaderCollapsed(g.id, not g.closed)
    if not g.closed then
        t:Close(index, #g, page.Refill)
    else
        page.Refill()
        t:Open(index, #g)
    end
end

local function rowClick(b, d, index)
    local page = d.page
    if d.kind == "random" then
        if d.frozen then return end
        if not d.dim then page.mine, page.sent = d.id, nil end
        page.Refill()
    elseif d.kind == "group" then fold(page, d, index)
    elseif d.kind == "dungeon" and not d.frozen then
        SetLFGDungeonEnabled(d.id, not d.on)
        page.Refill()
    end
end

local function go(page)
    if Queue.Leaving(page.cat) then return Queue.Leave(page.cat) end
    local ids = Page.Picked(page)
    if #ids > 0 then Queue.Join(ids, page.cat) end
end

-- What covers the list -------------------------------------------------------------

-- The cooldown after leaving or joining a random dungeon holds the random ones back,
-- except a holiday's; a deserter can queue for nothing.
local function free(d) return d ~= nil and d.holiday and not d.timewalk end

local function held(page)
    if page.kind.level then
        local fits, nearest = page.kind.level()
        if not fits then return { title = page.kind.noLevel(nearest), cover = true, bare = true } end
    end
    if Queue.Leaving(page.cat) then return nil end
    local other = false
    for _, r in ipairs(page.randoms) do other = other or (not r.locked and free(r.info)) end
    return Moment.Held({ random = page.view == "random", free = free(Queue.Info(page.pick)), other = other })
end

-- The card -----------------------------------------------------------------------------

local function insideTip(kind, id)
    local d = Queue.Info(id)
    Tips.Title(d.name)
    local list = Queue.Inside(id)
    if #list == 0 then
        Tips.Text(select(2, kind.held(d.timewalk)) or "", Style.INK.BAD)
        return
    end
    Tips.Text(kind.held() or "")
    local locks = Queue.Locks()
    for _, held in ipairs(list) do
        local h = Queue.Info(held)
        if h then Tips.Line((locks[held] and LOCK or "") .. h.name, Queue.Hard(h, true), locks[held] and Style.INK.OFF or nil) end
    end
end

local function bossTip(bosses)
    Tips.Title(L["Bosses looted"])
    for _, e in ipairs(bosses) do
        Tips.Line(e.name, Card.BossState(e))
    end
end

local function explain(kind, d)
    if d.timewalk then return LFD_TIMEWALKER_RANDOM_EXPLANATION end
    if d.holiday then return d.text end
    return kind.explain(d)
end
-- When it pays that. How many more runs do is a line of its own.
local function pays(d, r)
    if d.holiday and not d.timewalk then return r.done and LFD_HOLIDAY_REWARD_EXPLANATION2 or not r.done and LFD_HOLIDAY_REWARD_EXPLANATION1 or nil end
    if d.timewalk or (r.again or 0) == 0 then return LFD_RANDOM_REWARD_EXPLANATION2 end
end

local function randomCard(page, roles)
    local card, body, id = page.card, page.card.body, page.pick
    local d = id and Queue.Info(id)
    card.Cover(id and Queue.Picture(id), d and d.name or page.kind.noRandom)
    if not d then return end
    local r = Queue.Rewards(id)
    card.Pay(r, pays(d, r))
    if r.again then
        local text = r.weekly and L["%d more this week"] or L["%d more today"]
        card.Line(L["Pays again"], string.format(text, r.again), r.again > 0 and "pop" or "OFF")
    end
    card.Bonus(id, roles)
    local inside, bosses = Queue.Inside(id), Queue.Bosses(id)
    if d.random or #bosses > 0 then body:Section(L["About"]) end
    if d.random then card.Line(page.kind.inside, tostring(#inside), "pop", function() insideTip(page.kind, id) end) end
    if #bosses > 0 then card.Line(L["Bosses looted"], bosses.dead .. " / " .. #bosses, "pop", function() bossTip(bosses) end) end
    local text = explain(page.kind, d)
    if text then body:Text(text, { size = Style.SIZE.small, color = Style.INK.LABEL, gap = 8 }) end
end

local function pickCard(page, ids)
    local card, body = page.card, page.card.body
    local follower = page.view == "follower"
    local first = ids[1] and Queue.Info(ids[1])
    local title = #ids > 1 and string.format(page.kind.many, #ids) or first and first.name or page.kind.title
    card.Cover(first and Queue.Picture(ids[1]) or 7480225, title)
    if #ids == 1 then body:Text(Queue.Kind(first), { size = Style.SIZE.small, color = Style.INK.LABEL }) end
    if #ids == 0 then body:Text(L["Tick any number, or a whole group at once."])
    elseif #ids > 1 then body:Text(L["You get the first one that has a group."]) end
    if follower and LFD_FOLLOWER_EXPLANATION then body:Text(LFD_FOLLOWER_EXPLANATION, { gap = 10 }) end
end

local function warning(roles)
    local out = {}
    for _, role in ipairs(Queue.ROLES) do
        local r = roles[role]
        if r.on and r.can and r.works < r.of then
            out[#out + 1] = Parts.Hex(Style.INK.WARN) .. string.format(L["%s works for %d of the %d."], Retail.RoleName(role), r.works, r.of) .. "|r"
        end
    end
    if #out == 0 then return nil end
    return table.concat(out, "\n") .. " " .. L["The game only gives you a role where it works."]
end

local function goText(page)
    if Queue.Leaving(page.cat) then
        local clock = Queue.Clock(page.cat)
        local text = LEAVE_QUEUE or L["Leave queue"]
        return clock and text .. "  ·  " .. clock or text
    end
    return Data.Grouped() and page.kind.join() or FIND_A_GROUP or L["Find group"]
end

-- The page -------------------------------------------------------------------------------

local VIEWS = { "random", "specific", "follower" }

local fill
local function build(page, id)
    Page.made[id] = page
    page.kind = KINDS[id]
    page.cat = page.kind.category()
    -- Only while it shows: a hidden one is filled when it opens.
    function page.Refill() if page:IsVisible() then fill(page) end end
    page.view, page.fresh = "random", true
    page.card = Card.New(page, { roles = page.kind.roles and { leader = true } or nil, onGo = function() go(page) end })
    page.views = {}
    local names = { random = L["Random"], specific = page.kind.pick, follower = LFG_TYPE_FOLLOWER_DUNGEON or L["Follower Dungeons"] }
    local left
    for _, view in ipairs(VIEWS) do
        local b = W.Button(page, names[view], BUTTON)
        b:SetMotionScriptsWhileDisabled(true)
        b.FitWidth(68)
        if left then b:SetPoint("LEFT", left, "RIGHT", 8, 0) else b:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -TOP) end
        b:SetScript("OnClick", function()
            page.view, page.touched = view, true
            page.Refill()
        end)
        page.views[view], left = b, b
    end
    local f = page.views.follower
    f.new = Style.Text(f, Style.SIZE.tiny, "LEFT")
    f.new:SetPoint("LEFT", f, "RIGHT", 6, 0)
    f.new:SetText(NEW or L["New"])
    f:HookScript("OnEnter", function(self)
        Queue.FollowersSeen()
        W.EaseShown(self.new, false, true)
        if self.why and GameTooltip then W.Tooltip(self, LFG_TYPE_FOLLOWER_DUNGEON or L["Follower Dungeons"], self.why) end
    end)
    f:HookScript("OnLeave", function() W.HideTooltip() end)

    page.table = Parts.Table(page, {
        head = {}, top = TOP + BUTTON + 4 - W.COLUMN_H, right = Card.W + Win.RAIL_INSET, bottom = HINT, rowHeight = ROWS,
        make = { head = makeHead, random = makeRandom, group = makeGroup, dungeon = makeDungeon, note = makeNote },
        fill = { head = fillHead, random = fillRandom, group = fillGroup, dungeon = fillDungeon, note = fillNote },
        onClick = rowClick, onEnter = rowTip,
        onLeave = function(b) if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end,
    })
    page.table.head:Hide()
    page.hint = Style.Text(page, Style.SIZE.small, "LEFT")
    page.hint:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", Parts.EDGE, 12)
    page.hint:SetText(L["Hover a locked row for the full reason, yours and each party member's."])
    Style.InkText(page.hint, "LABEL")
    Moment.New(page, page.Refill)
    page:HookScript("OnShow", Page.Ask)
    page:HookScript("OnHide", function() page.fresh, page.sent = true, nil end)
end

-- The locks change with gear, level and group; the game's own page asks for them, and it
-- never shows while this one stands in for it.
function Page.Ask()
    if type(RequestLFDPlayerLockInfo) == "function" then RequestLFDPlayerLockInfo() end
    if type(RequestLFDPartyLockInfo) == "function" then RequestLFDPartyLockInfo() end
end

function fill(page)
    Queue.Forget()
    asked(page)
    if page.fresh then
        page.fresh = nil
        Moment.Offer(page, page.cat, page.kind.offers)
    end
    Moment.Check(page, page.kind.offers)
    page.randoms = Queue.Randoms(page.cat)
    page.pick = choose(page)
    local ticks = Queue.Ticks(page.cat)
    local queued = ticks and next(ticks)
    if queued then for _, r in ipairs(page.randoms) do if r.id == queued then page.pick = queued end end end
    if page.view == "random" and not page.pick and not page.touched then page.view = "specific" end
    local followers = page.kind == KINDS.dungeons and Queue.HasFollowers()
    if page.view == "follower" and not followers then page.view = "specific" end
    if #page.randoms == 0 and page.view == "random" then page.view = "specific" end
    page.groups = page.view ~= "random" and Queue.Groups(page.view == "follower", page.cat) or {}

    local f = page.views.follower
    f:SetShown(followers)
    f.why = followers and Queue.FollowersLocked() or nil
    f.SetOff(f.why ~= nil and page.view ~= "follower")
    f.new:SetShown(followers and Queue.FollowersNew())
    Style.InkText(f.new, "pop")
    page.views.random.SetOff(#page.randoms == 0)
    for view, b in pairs(page.views) do b.SetActive(view == page.view) end

    local rows = page.view == "random" and randomRows(page) or pickRows(page)
    page.locks = false
    for _, d in ipairs(rows) do d.page = page end
    for _, d in ipairs(rows) do page.locks = page.locks or (d.dim == true and d.id ~= nil) end
    local same = page.drawn == page.view
    page.drawn = page.view
    page.table:SetRows(rows, same)
    local at
    for i, d in ipairs(rows) do if d.kind == "random" and d.id == page.pick then at = i end end
    page.table:Pick(at)

    local ids = Page.Picked(page)
    local shut
    for _, r in ipairs(page.randoms) do if page.view == "random" and r.id == page.pick and r.locked then shut = select(2, Queue.Why(r.id)) end end
    local noLocks = page.view == "follower" or not page.kind.roles
    local roles = Queue.Roles(ids, noLocks, page.view == "random" and page.pick or nil, page.cat)
    local h = held(page)
    page.hint:SetShown(not Moment.Fill(page, h, page.cat) and page.locks)
    local card = page.card
    local key = page.view .. ":" .. table.concat(ids, ",")
    local scroll = card.key == key and card.body:Scrolled() or 0
    card.key = key
    card.body:Begin()
    if page.view == "random" then randomCard(page, roles) else pickCard(page, ids) end
    card.body:End()
    card:SetShown(not (h and h.bare))
    card.Foot(roles, page.kind.roles and warning(roles) or nil, goText(page), Moment.Says(page, h, Queue.Off(ids, { category = page.cat, noLocks = noLocks, noRoles = not page.kind.roles,
        none = page.kind.none, held = page.offer and L["Answer the question first."] or shut or Moment.Words(h) })))
    if scroll > 0 then card.body:ScrollTo(scroll) end
    Queue.Watch()
end

-- Once a second: the clocks alone.
local function tick(page)
    if not page.kind then return end
    page.card.go.text:SetText(goText(page))
    Moment.Tick(page)
    for i, b in pairs(page.table.shown) do
        local d = page.table.rows[i]
        if d and d.queued then
            d.state = Page.QueuedText(page.cat)
            b.state:SetText(d.state)
        end
    end
end

for id, kind in pairs(KINDS) do
    Retail.Pages[id] = {
        build = function(page) build(page, id) end, fill = fill, tick = tick, queue = true,
        badge = function() return Queue.Badge(kind.category()) end,
        pieces = function(page) return { page.views.random, page.views.specific, page.views.follower, page.table.view, page.card } end,
    }
end

-- What the game says ---------------------------------------------------------------------

-- Every queue page listens here: the one in view is drawn again, the header and the rail
-- with it.
local function shown() return Retail.Pages[Data.Kind(Retail.page or "")] end
local refill = Win.Soon(function() return Retail.frame end, function()
    local def = shown()
    if def and def.queue then Retail.Refill() else Retail.Header() end
    Queue.Badges()
end)
Page.Changed = refill
for _, event in ipairs({ "LFG_UPDATE", "LFG_LOCK_INFO_RECEIVED", "LFG_UPDATE_RANDOM_INFO", "LFG_ROLE_UPDATE", "LFG_ROLE_CHECK_SHOW", "LFG_ROLE_CHECK_HIDE",
    "LFG_PROPOSAL_UPDATE", "LFG_PROPOSAL_SHOW", "LFG_PROPOSAL_FAILED", "LFG_PROPOSAL_SUCCEEDED", "LFG_COOLDOWNS_UPDATED", "LFG_QUEUE_STATUS_UPDATE",
    "LFG_LIST_ACTIVE_ENTRY_UPDATE", "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ENTERING_WORLD", "UPDATE_EXPANSION_LEVEL",
    "PLAYER_SPECIALIZATION_CHANGED", "GET_ITEM_INFO_RECEIVED" }) do
    DUI.RegisterEvent(event, refill)
end
if type(EventRegistry) == "table" and type(EventRegistry.RegisterCallback) == "function" then
    EventRegistry:RegisterCallback("LobbyMatchmaker.UpdateQueueState", refill, Page)
end
local function askAgain()
    local def = shown()
    if Retail.frame and Retail.frame:IsVisible() and def and def.queue then Page.Ask() end
end
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_AVG_ITEM_LEVEL_UPDATE", "PLAYER_LEVEL_UP" }) do DUI.RegisterEvent(event, askAgain) end

local function want(guide)
    return function(_, id)
        if type(id) ~= "number" or not Retail.Ours() then return end
        Page.want = { id = id, guide = guide }
        refill()
    end
end
DUI.RegisterEvent("LFG_OPEN_FROM_GOSSIP", want(false))
DUI.RegisterEvent("AJ_DUNGEON_ACTION", want(true))
