-- The Raid Finder page of retail's group finder: every wing under its raid with its bosses
-- and what you killed this week, and the picked wing's card beside it. Each wing is a queue
-- of its own, so several can run at once and each is left by itself.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Win = DUI.Win
local Parts = Win.Parts
local Retail = DUI.Lfg.Retail
local Data, Queue, Card, Moment, Page = Retail.Data, Retail.Queue, Retail.Card, Retail.Moment, Retail.Dungeons

local TOP, HINT = 4, 34
local OFFERS = { [LFG_SUBTYPEID_RAID or 3] = true }

-- The wing the adventure guide asked for, until the page shows.
local want

-- The one picked by hand while it can be entered or is queued, else the client's best
-- choice, else the first open one.
local function choose(page)
    local open, first = {}, nil
    for _, w in ipairs(page.wings) do
        if not w.locked or w.mode then open[w.id] = true; first = first or w.id end
    end
    -- The one you were sent to stays picked though it is locked, so you can read why.
    for _, w in ipairs(page.wings) do if w.id == page.sent then return w.id end end
    if page.mine and open[page.mine] then return page.mine end
    page.mine = nil
    local best = type(GetBestRFChoice) == "function" and GetBestRFChoice() or nil
    return best and open[best] and best or first
end

local function row(page, w)
    local bosses = Queue.Bosses(w.id)
    local names = {}
    for _, e in ipairs(bosses) do names[#names + 1] = e.name end
    local d = { kind = "random", id = w.id, text = w.info.name, sub = table.concat(names, ", "), page = page, bosses = bosses,
        dim = w.locked and not w.mode, locked = w.locked }
    d.affix, d.season = Queue.Affix(w.info.map)
    if Queue.PHASE[w.mode] then d.state, d.ink = Queue.PHASE[w.mode](), "WARN"
    elseif w.mode == "queued" then
        d.queued = true
        d.state, d.ink = Page.QueuedText(Queue.Raid(), w.id), "GOOD"
    elseif w.locked then
        local _, short, gear = Queue.Why(w.id)
        d.state, d.ink = gear and string.format(L["Item level %d needed"], gear) or short, "DAMAGE"
    else d.state, d.ink = #bosses > 0 and string.format(L["%d / %d killed"], bosses.dead, #bosses) or "", "LABEL" end
    return d
end

-- A raid of one wing needs no heading of its own: those go together at the end.
local function rows(page)
    local out, wings, raids = {}, {}, {}
    for _, w in ipairs(page.wings) do
        if not wings[w.raid] then wings[w.raid] = {}; raids[#raids + 1] = w.raid end
        table.insert(wings[w.raid], w)
    end
    local function section(text, list)
        local head = { kind = "head", text = text }
        out[#out + 1] = head
        local queued = 0
        for _, w in ipairs(list) do
            out[#out + 1] = row(page, w)
            if w.mode == "queued" then queued = queued + 1 end
        end
        if queued > 0 then head.count = string.format(L["%d queued"], queued) end
    end
    local single = {}
    for _, raid in ipairs(raids) do
        if #wings[raid] > 1 then section(raid, wings[raid]) else single[#single + 1] = wings[raid][1] end
    end
    if #single > 0 then section(#out > 0 and L["Other raids"] or RAIDS or L["Raids"], single) end
    if #out == 0 then out[1] = { kind = "note", text = L["No raids yet."] } end
    return out
end

local function rowTip(b, d)
    if not (d.id and GameTooltip) or not (d.locked or #d.bosses > 0 or d.season) then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    Tips.Clear()
    if d.locked then
        Tips.Title(YOU_MAY_NOT_QUEUE_FOR_THIS or d.text)
        for _, why in ipairs((Queue.Why(d.id))) do Tips.Text(why, Style.INK.BAD) end
    else
        Tips.Title(#d.bosses > 0 and RAID_BOSSES or d.text)
        for _, e in ipairs(d.bosses) do Tips.Line(e.name, Card.BossState(e)) end
    end
    if d.season then Tips.Text(d.season) end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local function rowClick(_, d)
    if not d.id or d.dim then return end
    d.page.mine, d.page.sent = d.id, nil
    d.page.Refill()
end

local function go(page)
    local id = page.pick
    if not id then return end
    if Queue.Leaving(Queue.Raid(), id) then Queue.LeaveWing(id) else Queue.JoinWing(id) end
end

local function goText(page)
    if page.pick and Queue.Leaving(Queue.Raid(), page.pick) then
        local clock = Queue.Clock(Queue.Raid(), page.pick)
        local text = page.busy > 1 and L["Leave this queue"] or LEAVE_QUEUE or L["Leave queue"]
        return clock and text .. "  ·  " .. clock or text
    end
    return Data.Grouped() and (JOIN_AS_PARTY or L["Join as party"]) or FIND_A_GROUP or L["Find group"]
end

local function fillCard(page, roles)
    local card, body, id = page.card, page.card.body, page.pick
    local d = id and Queue.Info(id)
    card.Cover(id and Queue.Picture(id), d and d.name or L["No raid is open to you"], d and d.raid ~= d.name and d.raid or nil)
    if not d then return end
    local bosses = Queue.Bosses(id)
    if #bosses > 0 then
        body:Section(L["Bosses"] .. "  " .. bosses.dead .. " / " .. #bosses)
        for _, e in ipairs(bosses) do
            local text, ink = Card.BossState(e)
            local b = card.Line(e.name, text, e.dead and "OFF" or "GOOD")
            b.value:SetTextColor(ink[1], ink[2], ink[3])
            if e.dead then Style.InkText(b.label, "OFF") end
        end
    end
    local r = Queue.Rewards(id)
    local pays
    if r.done then pays = RF_REWARD_EXPLANATION2 else pays = RF_REWARD_EXPLANATION1 end
    card.Pay(r, pays)
    card.Bonus(id, roles)
    local _, season = Queue.Affix(d.map)
    local small = { size = Style.SIZE.small, color = Style.INK.LABEL, gap = 8 }
    for _, text in ipairs({ d.text or "", season or "" }) do if text ~= "" then body:Text(text, small) end end
end

local fill
local function build(page)
    page.queue = true
    function page.Refill() if page:IsVisible() then fill(page) end end
    page.card = Card.New(page, { roles = { leader = true }, onGo = function() go(page) end })
    page.table = Parts.Table(page, {
        head = {}, top = TOP - W.COLUMN_H, right = Card.W + Win.RAIL_INSET, bottom = HINT, rowHeight = Page.ROWS,
        make = Page.MAKE, fill = Page.FILL, onClick = rowClick, onEnter = rowTip,
        onLeave = function(b) if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end,
    })
    page.table.head:Hide()
    page.hint = Style.Text(page, Style.SIZE.small, "LEFT")
    page.hint:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", Parts.EDGE, 12)
    page.hint:SetText(L["You can queue for several wings at once."])
    Style.InkText(page.hint, "LABEL")
    Moment.New(page, page.Refill)
    page.fresh = true
    page:HookScript("OnShow", Page.Ask)
    page:HookScript("OnHide", function() page.fresh, page.sent = true, nil end)
end

local function held(page)
    local fits, nearest = Queue.RaidLevel()
    if not fits then
        local text = NO_RF_AVAILABLE or L["No raid for your level."]
        if nearest then text = string.format(NO_RF_AVAILABLE_WITH_NEXT_LEVEL or L["The next raid opens at level %d."], nearest) end
        return { title = text, cover = true, bare = true }
    end
    local h = Moment.Held({ raid = true })
    -- A queued wing has to stay in reach: it can still be left.
    if h and page.busy > 0 then h.cover = false end
    return h
end

function fill(page)
    Queue.Forget()
    if want then page.mine, page.sent, want = want, want, nil end
    if page.fresh then
        page.fresh = nil
        Moment.Offer(page, Queue.Raid(), OFFERS)
    end
    Moment.Check(page, OFFERS)
    page.wings = Queue.Wings()
    page.busy = 0
    for _, w in ipairs(page.wings) do if w.mode then page.busy = page.busy + 1 end end
    page.pick = choose(page)

    local list, at = rows(page), nil
    page.table:SetRows(list, true)
    for i, d in ipairs(list) do if d.id and d.id == page.pick then at = i end end
    page.table:Pick(at)

    local ids = { page.pick }
    local roles = Queue.Roles(ids, false, page.pick, Queue.Raid(), page.pick)
    local h = held(page)
    page.hint:SetShown(not Moment.Fill(page, h, Queue.Raid()) and #page.wings > 1)
    local shut
    for _, w in ipairs(page.wings) do if w.id == page.pick and w.locked and not w.mode then shut = select(2, Queue.Why(w.id)) end end
    local card = page.card
    local scroll = card.key == page.pick and card.body:Scrolled() or 0
    card.key = page.pick
    card.body:Begin()
    fillCard(page, roles)
    card.body:End()
    card:SetShown(not (h and h.bare))
    card.Foot(roles, nil, goText(page), Moment.Says(page, h, Queue.Off(ids, { category = Queue.Raid(), wing = page.pick, none = L["No raid is open to you"],
        held = page.offer and L["Answer the question first."] or shut or Moment.Words(h) })))
    if scroll > 0 then card.body:ScrollTo(scroll) end
    Queue.Watch()
end

-- Once a second: the clocks alone.
local function tick(page)
    if not page.queue then return end
    page.card.go.text:SetText(goText(page))
    Moment.Tick(page)
    for i, b in pairs(page.table.shown) do
        local d = page.table.rows[i]
        if d and d.queued then
            d.state = Page.QueuedText(Queue.Raid(), d.id)
            b.state:SetText(d.state)
        end
    end
end

-- The longest wait, or the wing that asks something.
local function badge()
    local wings, longest = Queue.Raids()
    for _, w in ipairs(wings) do
        if Queue.PHASE[w.mode] then return { text = Queue.PHASE[w.mode](), ink = "WARN" } end
    end
    return longest and { text = DUI.FormatClock(longest), ink = "GOOD" } or nil
end

Retail.Pages.raidfinder = { build = build, fill = fill, tick = tick, badge = badge, queue = true,
    pieces = function(page) return { page.table.view, page.card } end }

DUI.RegisterEvent("AJ_RAID_ACTION", function(_, id)
    if type(id) ~= "number" or not Retail.Ours() then return end
    want = id
    Page.Changed()
end)
