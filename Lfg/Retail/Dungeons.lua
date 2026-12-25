-- The Dungeons page of retail's group finder: the random dungeons, the ones to pick
-- yourself and the follower ones, each a list at the left with the card (Card.lua)
-- beside it. What is true about them comes from Queue.lua.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Win = DUI.Win
local Parts = Win.Parts
local Retail = DUI.Lfg.Retail
local Data, Queue, Card = Retail.Data, Retail.Queue, Retail.Card

local Page = {}
Retail.Dungeons = Page

local TOP, BUTTON, HINT = 12, 30, 34
local ROWS = { head = 30, random = 53, group = 34, dungeon = 38, note = 38 }
local LOCK = "|T" .. DUI.MEDIA .. "ui-lock.png:12:12|t "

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
    if page.mine and open[page.mine] then return page.mine end
    page.mine = nil
    local best = type(GetRandomDungeonBestChoice) == "function" and GetRandomDungeonBestChoice() or nil
    if not best then return nil end
    return open[best] and best or first
end

-- An NPC (gossip) or the adventure guide asked for a dungeon.
local function asked(page)
    local want = Page.want
    if not want then return end
    Page.want = nil
    if DungeonAppearsInRandomLFD(want.id) then
        page.view, page.mine = "random", want.id
    else
        page.view = Queue.Follower(want.id) and "follower" or "specific"
        if want.guide then
            for id in pairs(GetLFDChoiceEnabledState({}) or {}) do SetLFGDungeonEnabled(id, false) end
            SetLFGDungeonEnabled(want.id, true)
        end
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
    b.text:SetText(Style.Upper(d.text))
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
    b.state = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.state:SetPoint("RIGHT", b, "RIGHT", -8, 0)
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
end

local function makeGroup(b)
    b.text = Style.Text(b, Parts.HEAD, "LEFT")
    b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 7)
    b.chevron = W.Icon(b, "ui-chevron.png", 9, Style.INK.LABEL)
    b.chevron:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 9)
    b.all = W.Link(b)
    b.all:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -28, 3)
    b.all:SetScript("OnClick", function() if b.data then Page.TickGroup(b.data.group) end end)
    b.lock = W.Icon(b, "ui-lock.png", 11, Style.INK.OFF)
    b.lock:SetPoint("RIGHT", b.chevron, "LEFT", -10, 0)
    line(b)
end
local function fillGroup(b, d)
    local g = d.group
    b.text:SetText(Style.Upper(g.name) .. "  " .. Parts.Hex(Style.INK.LABEL) .. d.count .. "|r")
    Style.InkText(b.text, "pop")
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

local function bossText(id)
    local bosses = Queue.Bosses(id)
    if bosses.dead == 0 then return nil end
    return string.format(ERR_LOOT_GONE or L["%d of %d bosses looted"], bosses.dead, #bosses)
end

local function randomRows(page)
    local queued = Queue.Mode() and GetLFGQueuedList(Queue.Category(), {}) or {}
    local rows = { { kind = "head", text = L["Random dungeons"] } }
    for _, r in ipairs(page.randoms) do
        local d = r.info
        local row = { kind = "random", id = r.id, text = d.name, dim = r.locked, frozen = Queue.Mode() ~= nil }
        if r.locked then
            row.sub, row.state, row.ink = select(2, Queue.Why(r.id)), L["Locked"], "DAMAGE"
        else
            local bosses = bossText(r.id)
            row.sub = Queue.Kind(d) .. (bosses and "  ·  " .. bosses or "")
            if queued[r.id] then
                row.queued = true
                row.state, row.ink = Page.QueuedText(), "GOOD"
            elseif GetLFGDungeonRewards(r.id) then row.state, row.ink = L["Done today"], "LABEL"
            else row.state, row.ink = L["Reward waiting"], "GOOD" end
        end
        rows[#rows + 1] = row
    end
    return rows
end

function Page.QueuedText()
    local clock = Queue.Clock()
    return clock and L["Queued"] .. "  ·  " .. clock or L["Queued"]
end

local function pickRows(page)
    local rows = {}
    local frozen = Queue.Mode() ~= nil or LFD_IsEmpowered() == false
    for _, g in ipairs(page.groups) do
        rows[#rows + 1] = { kind = "group", id = g.id, group = g, frozen = frozen, count = g.on .. " / " .. g.open }
        if not g.closed then
            for _, e in ipairs(g) do
                rows[#rows + 1] = { kind = "dungeon", id = e.id, text = e.info.name, on = e.on, lock = e.locked, dim = e.locked, frozen = frozen,
                    state = e.locked and select(2, Queue.Why(e.id)) or Queue.Level(e.info), ink = e.locked and "DAMAGE" or "LABEL" }
            end
        end
    end
    if #rows == 0 then rows[1] = { kind = "note", text = L["No dungeons yet."], dim = true } end
    return rows
end

local function rowTip(b, d)
    if not (d.dim and d.id and GameTooltip) then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    Tips.Clear()
    Tips.Title(d.kind == "random" and (YOU_MAY_NOT_QUEUE_FOR_THIS or d.text) or YOU_MAY_NOT_QUEUE_FOR_DUNGEON or d.text)
    for _, why in ipairs((Queue.Why(d.id))) do Tips.Text(why, Style.INK.BAD) end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

-- Clicks ----------------------------------------------------------------------------

function Page.TickGroup(group)
    local on = group.on < group.open
    for _, e in ipairs(group) do if not e.locked then SetLFGDungeonEnabled(e.id, on) end end
    Page.Refill()
end

-- A group folds away or out. Its ticks stay what they were.
local function fold(page, d, index)
    local t, g = page.table, d.group
    SetLFGHeaderCollapsed(g.id, not g.closed)
    if not g.closed then
        t:Close(index, #g, Page.Refill)
    else
        Page.Refill()
        t:Open(index, #g)
    end
end

local function rowClick(b, d, index)
    local page = Page.page
    if d.kind == "random" then
        if d.frozen then return end
        page.mine = d.id
        Page.Refill()
    elseif d.kind == "group" then fold(page, d, index)
    elseif d.kind == "dungeon" and not d.frozen then
        SetLFGDungeonEnabled(d.id, not d.on)
        Page.Refill()
    end
end

local function go()
    if Queue.Leaving() then return Queue.Leave() end
    local page = Page.page
    local ids = Page.Picked(page)
    if #ids > 0 then Queue.Join(ids) end
end

-- What covers the list -------------------------------------------------------------

local function buildMoment(page)
    local m = CreateFrame("Frame", nil, page)
    m:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -TOP - BUTTON - 8)
    m:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -Card.W - Parts.EDGE, 12)
    m.title = Style.Text(m, Style.SIZE.title, "CENTER")
    m.title:SetPoint("BOTTOM", m, "CENTER", 0, 40)
    m.title:SetWidth(460)
    Style.InkText(m.title, "VALUE")
    m.sub = Style.Text(m, Style.SIZE.body, "CENTER")
    m.sub:SetPoint("TOP", m.title, "BOTTOM", 0, -10)
    m.sub:SetText(L["You can queue again in"])
    Style.InkText(m.sub, "LABEL")
    m.time = Style.Text(m, 28, "CENTER")
    m.time:SetPoint("TOP", m.sub, "BOTTOM", 0, -8)
    m.who = Style.Text(m, Style.SIZE.body, "CENTER")
    m.who:SetSpacing(5)
    m.yes = W.Button(m, YES or L["Yes"], 30)
    m.yes:SetSize(130, 30)
    m.yes:SetPoint("TOPRIGHT", m.title, "BOTTOM", -4, -16)
    Parts.Tone(m.yes, "main")
    m.yes:SetScript("OnClick", function()
        page.offer = nil
        PartyLFGStartBackfill()
        Page.Refill()
    end)
    m.no = W.Button(m, L["Not now"], 30)
    m.no:SetSize(130, 30)
    m.no:SetPoint("TOPLEFT", m.title, "BOTTOM", 4, -16)
    m.no:SetScript("OnClick", function() page.offer = nil; Page.Refill() end)
    m:Hide()
    return m
end

-- The cooldown after leaving or joining a random dungeon. It holds the random ones back
-- except a holiday's; a deserter can queue for nothing.
local function free(d) return d ~= nil and d.holiday and not d.timewalk end

local function party()
    local out = { deserter = false, wait = false }
    local prefix = IsInRaid() and "raid" or "party"
    for i = 1, IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers() do
        local unit = prefix .. i
        local p = { unit = unit, deserter = UnitHasLFGDeserter(unit), wait = UnitHasLFGRandomCooldown(unit) }
        out.deserter = out.deserter or p.deserter
        out.wait = out.wait or p.wait
        out[#out + 1] = p
    end
    return out
end

local function state(p, random)
    if p.deserter then return GetText("DESERTER", UnitSex(p.unit)) or L["Deserter"], Style.INK.BAD end
    if p.wait and random then return GetText("ON_COOLDOWN", UnitSex(p.unit)) or L["On cooldown"], Style.INK.BAD end
    return GetText("READY", UnitSex(p.unit)) or READY or L["Ready"], Style.INK.GOOD
end

-- { title, at, who, cover } or nil. cover: the whole list, not only the pick.
local function held(page)
    if Queue.Leaving() then return nil end
    local group, random = party(), page.view == "random"
    local mine, wait = Queue.Expires("GetLFGDeserterExpiration"), random and Queue.Expires("GetLFGRandomCooldownExpiration") or nil
    local h
    if mine then h = { title = LFG_DESERTER_YOU, at = mine, cover = true }
    elseif group.deserter then h = { title = LFG_DESERTER_OTHER, cover = true }
    elseif random and (wait or group.wait) then
        if free(Queue.Info(page.pick)) then return nil end
        local other = false
        for _, r in ipairs(page.randoms) do other = other or (not r.locked and free(r.info)) end
        h = { title = wait and LFG_RANDOM_COOLDOWN_YOU or LFG_RANDOM_COOLDOWN_OTHER, at = wait, cover = not other }
    end
    if not h then return nil end
    h.title = h.title or L["You can't queue yet."]
    if group.deserter or random and group.wait then
        local lines = {}
        for _, p in ipairs(group) do
            local text, ink = state(p, random)
            local r, g, b = Style.ClassTextColor(select(2, UnitClass(p.unit)))
            lines[#lines + 1] = Parts.Hex({ r, g, b }) .. (DUI.UnitName(p.unit) or "") .. "|r   " .. Parts.Hex(ink) .. text .. "|r"
        end
        h.who = table.concat(lines, "\n")
    end
    return h
end

local function timeLeft(at) return SecondsToTime(math.ceil(at - GetTime())) end

local function fillMoment(page, h)
    local m = page.moment
    local offer = page.offer
    local on = offer ~= nil or (h ~= nil and h.cover)
    page.at = not offer and h and h.at or nil
    if on then
        m.title:SetText(offer and string.format(LFG_OFFER_CONTINUE or L["Find more people for %s?"], offer) or h.title)
        m.yes:SetShown(offer ~= nil)
        m.no:SetShown(offer ~= nil)
        if offer then m.yes.SetOff(LFD_IsEmpowered() == false or Queue.Mode() ~= nil) end
        local at = not offer and h.at or nil
        m.sub:SetShown(at ~= nil)
        m.time:SetShown(at ~= nil)
        if at then m.time:SetText(timeLeft(at)); Style.InkText(m.time, "pop") end
        m.who:SetShown(not offer and h.who ~= nil)
        m.who:SetText(not offer and h.who or "")
        m.who:ClearAllPoints()
        m.who:SetPoint("TOP", at and m.time or m.title, "BOTTOM", 0, -16)
    end
    W.EaseShown(m, on)
    page.table.view:SetShown(not on)
    page.hint:SetShown(not on and page.locks)
end

-- Your group lost someone: asked once when the page opens, never over a list in use.
local function offer(page)
    page.offer = nil
    if CanPartyLFGBackfill() ~= true then return end
    local mode = Queue.Mode()
    if mode == "queued" or mode == "suspended" then return end
    local d = Queue.Info(GetPartyLFGID())
    if d and (d.sub == LFG_SUBTYPEID_DUNGEON or d.sub == LFG_SUBTYPEID_HEROIC) then page.offer = (GetPartyLFGBackfillInfo()) end
end

-- The card -----------------------------------------------------------------------------

local function insideTip(id)
    local d = Queue.Info(id)
    Tips.Title(d.name)
    local list = Queue.Inside(id)
    if #list == 0 then
        Tips.Text(d.timewalk and INCLUDED_DUNGEONS_TIMEWALKER_EMPTY or INCLUDED_DUNGEONS_EMPTY)
        return
    end
    Tips.Text(INCLUDED_DUNGEONS_SUBTEXT or "")
    local locks = Queue.Locks()
    for _, held in ipairs(list) do
        local h = Queue.Info(held)
        if h then Tips.Line((locks[held] and LOCK or "") .. h.name, Queue.Level(h), locks[held] and Style.INK.OFF or nil) end
    end
end

local function bossTip(bosses)
    Tips.Title(L["Bosses looted"])
    for _, e in ipairs(bosses) do
        Tips.Line(e.name, e.dead and (BOSS_DEAD or L["Looted"]) or (BOSS_ALIVE or L["Alive"]), e.dead and Style.INK.OFF or Style.INK.GOOD)
    end
end

local function money(card, r)
    if r.money > 0 then card.Line(L["Gold"], DUI.MoneyString(r.money), "MONEY") end
    if r.xp > 0 then card.Line(L["Experience"], DUI.Thousands(r.xp)) end
end

local function explain(d, done)
    if d.timewalk then return LFD_TIMEWALKER_RANDOM_EXPLANATION end
    if d.holiday then
        local more = done and LFD_HOLIDAY_REWARD_EXPLANATION2 or LFD_HOLIDAY_REWARD_EXPLANATION1
        return d.text and more and d.text .. "\n\n" .. more or d.text or more
    end
    return LFD_RANDOM_EXPLANATION
end

local function randomCard(page, roles)
    local card, body, id = page.card, page.card.body, page.pick
    local d = id and Queue.Info(id)
    card.Cover(id and Queue.Picture(id), d and d.name or L["No random dungeon is open"])
    if not d then return end
    local r = Queue.Rewards(id)
    if #r > 0 or r.money > 0 or r.xp > 0 then
        body:Section(REWARDS or L["Rewards"])
        for _, e in ipairs(r) do card.Reward(e) end
        money(card, r)
    end
    if r.again then
        local text = r.weekly and L["%d more this week"] or L["%d more today"]
        card.Line(L["Pays again"], string.format(text, r.again), r.again > 0 and "pop" or "OFF")
    end
    for _, s in ipairs(Queue.Short(id)) do
        local names = {}
        for _, role in ipairs(Queue.ROLES) do if s[role] and roles[role].on then names[#names + 1] = Retail.RoleName(role) end end
        if #names > 0 then
            body:Section(string.format(L["%s bonus"], table.concat(names, ", ")))
            for _, e in ipairs(s) do card.Reward(e) end
            money(card, s)
        end
    end
    local inside, bosses = Queue.Inside(id), Queue.Bosses(id)
    if d.random or #bosses > 0 then body:Section(L["About"]) end
    if d.random then card.Line(L["Dungeons in it"], tostring(#inside), "pop", function() insideTip(id) end) end
    if #bosses > 0 then card.Line(L["Bosses looted"], bosses.dead .. " / " .. #bosses, "pop", function() bossTip(bosses) end) end
    local text = explain(d, r.done)
    if text then body:Text(text, { size = Style.SIZE.small, color = Style.INK.LABEL, gap = 8 }) end
end

local function pickCard(page, ids)
    local card, body = page.card, page.card.body
    local follower = page.view == "follower"
    local first = ids[1] and Queue.Info(ids[1])
    local title = #ids > 1 and string.format(L["%d dungeons picked"], #ids) or first and first.name or L["Pick your dungeons"]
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

local function goText()
    if Queue.Leaving() then
        local clock = Queue.Clock()
        local text = LEAVE_QUEUE or L["Leave queue"]
        return clock and text .. "  ·  " .. clock or text
    end
    return Data.Grouped() and (JOIN_AS_PARTY or L["Join as party"]) or FIND_A_GROUP or L["Find group"]
end

-- The page -------------------------------------------------------------------------------

local VIEWS = { "random", "specific", "follower" }

local function build(page)
    Page.page = page
    page.view, page.fresh = "random", true
    page.card = Card.New(page, { roles = { leader = true }, onGo = go })
    page.views = {}
    local names = { random = L["Random"], specific = L["Pick dungeons"], follower = LFG_TYPE_FOLLOWER_DUNGEON or L["Follower Dungeons"] }
    local left
    for _, view in ipairs(VIEWS) do
        local b = W.Button(page, names[view], BUTTON)
        b:SetMotionScriptsWhileDisabled(true)
        b.FitWidth(68)
        if left then b:SetPoint("LEFT", left, "RIGHT", 8, 0) else b:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -TOP) end
        b:SetScript("OnClick", function()
            page.view, page.touched = view, true
            Page.Refill()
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
    page.moment = buildMoment(page)
    page:HookScript("OnShow", Page.Ask)
    page:HookScript("OnHide", function() page.fresh = true end)
end

-- The locks change with gear, level and group; the game's own page asks for them, and it
-- never shows while this one stands in for it.
function Page.Ask()
    if type(RequestLFDPlayerLockInfo) == "function" then RequestLFDPlayerLockInfo() end
    if type(RequestLFDPartyLockInfo) == "function" then RequestLFDPartyLockInfo() end
end

local function fill(page)
    Queue.Forget()
    asked(page)
    if page.fresh then
        page.fresh = nil
        offer(page)
    end
    page.randoms = Queue.Randoms()
    page.pick = choose(page)
    local queued = Queue.Mode() and next(GetLFGQueuedList(Queue.Category(), {}) or {}) or nil
    if queued then for _, r in ipairs(page.randoms) do if r.id == queued then page.pick = queued end end end
    if page.view == "random" and not page.pick and not page.touched then page.view = "specific" end
    local followers = Queue.HasFollowers()
    if page.view == "follower" and not followers then page.view = "specific" end
    if #page.randoms == 0 and page.view == "random" then page.view = "specific" end
    page.groups = page.view ~= "random" and Queue.Groups(page.view == "follower") or {}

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
    for _, d in ipairs(rows) do page.locks = page.locks or (d.dim == true and d.id ~= nil) end
    local same = page.drawn == page.view
    page.drawn = page.view
    page.table:SetRows(rows, same)
    local at
    for i, d in ipairs(rows) do if d.kind == "random" and d.id == page.pick then at = i end end
    page.table:Pick(at)

    local ids = Page.Picked(page)
    local noLocks = page.view == "follower"
    local roles = Queue.Roles(ids, noLocks, page.view == "random" and page.pick or nil)
    local h = held(page)
    fillMoment(page, h)
    local card = page.card
    local key = page.view .. ":" .. table.concat(ids, ",")
    local scroll = card.key == key and card.body:Scrolled() or 0
    card.key = key
    card.body:Begin()
    if page.view == "random" then randomCard(page, roles) else pickCard(page, ids) end
    card.body:End()
    card.Foot(roles, warning(roles), goText(), Queue.Off(ids, noLocks, page.offer and L["Answer the question first."] or h and h.title))
    if scroll > 0 then card.body:ScrollTo(scroll) end
    Queue.Watch()
end

-- Only this page, and only while it shows: a hidden one is filled when it opens.
function Page.Refill()
    local page = Page.page
    if page and page:IsVisible() then fill(page) end
end

-- Once a second: the clocks alone.
local function tick(page)
    if page ~= Page.page then return end
    page.card.go.text:SetText(goText())
    if page.at then page.moment.time:SetText(timeLeft(page.at)) end
    for i, b in pairs(page.table.shown) do
        local d = page.table.rows[i]
        if d and d.queued then
            d.state = Page.QueuedText()
            b.state:SetText(d.state)
        end
    end
end

Retail.Pages.dungeons = {
    build = build, fill = fill, tick = tick,
    badge = function()
        local mode = Queue.Mode()
        if Queue.PHASE[mode] then return { text = Queue.PHASE[mode](), ink = "WARN" } end
        local clock = Queue.Clock()
        return clock and { text = clock, ink = "GOOD" } or nil
    end,
    pieces = function(page) return { page.views.random, page.views.specific, page.views.follower, page.table.view, page.card } end,
}

-- What the game says ---------------------------------------------------------------------

local refill = Win.Soon(function() return Retail.frame end, function()
    Page.Refill()
    Retail.Header()
    Retail.Badge("dungeons")
end)
for _, event in ipairs({ "LFG_UPDATE", "LFG_LOCK_INFO_RECEIVED", "LFG_UPDATE_RANDOM_INFO", "LFG_ROLE_UPDATE", "LFG_ROLE_CHECK_SHOW", "LFG_ROLE_CHECK_HIDE",
    "LFG_PROPOSAL_UPDATE", "LFG_PROPOSAL_SHOW", "LFG_PROPOSAL_FAILED", "LFG_PROPOSAL_SUCCEEDED", "LFG_COOLDOWNS_UPDATED", "LFG_QUEUE_STATUS_UPDATE",
    "LFG_LIST_ACTIVE_ENTRY_UPDATE", "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ENTERING_WORLD", "UPDATE_EXPANSION_LEVEL",
    "PLAYER_SPECIALIZATION_CHANGED", "GET_ITEM_INFO_RECEIVED" }) do
    DUI.RegisterEvent(event, refill)
end
if type(EventRegistry) == "table" and type(EventRegistry.RegisterCallback) == "function" then
    EventRegistry:RegisterCallback("LobbyMatchmaker.UpdateQueueState", refill, Page)
end
local function askAgain() if Page.page and Page.page:IsVisible() then Page.Ask() end end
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
