-- The Whispers page of retail's group finder: everyone you whispered with this session,
-- the newest first, and the talk with the one picked, answered right there. The words come
-- from the log Whispers.lua keeps, in memory only.
--
-- In a key, a boss fight or a battleground a whisper's name and words are hidden from
-- addons. It is shown as it came, on a row of its own, and can't be answered from here.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Style, W = DUI.Style, DUI.Widgets
local Win = DUI.Win
local Parts = Win.Parts
local Retail = ns.Retail
local Groups, Card, Page = Retail.Groups, Retail.Card, Retail.Dungeons
local Log, plain = ns.Whispers, ns.Data.Plain

local Talks = {}
Retail.Talks = Talks

local HEAD, ROW, ICON, ENTRY = 30, 52, 34, 26

local function shown()
    local page = Talks.page
    return page and page:IsVisible() and page or nil
end

-- The people --------------------------------------------------------------------------------

-- The game leaves the realm off someone on yours in some places and not in others.
local function nameKey(name)
    name = name:lower()
    if name:find("-", 1, true) then return name end
    local realm = type(GetNormalizedRealmName) == "function" and plain((GetNormalizedRealmName()))
    return type(realm) == "string" and name .. "-" .. realm:lower() or name
end

-- { key, name (nil while hidden), last (the newest entry), lines (newest first), guid,
-- class, level, new (how many unread) }, newest first.
function Talks.People()
    local out, by = {}, {}
    for _, e in ipairs(Log.Log()) do
        local name = plain(e.name)
        name = type(name) == "string" and name ~= "" and name or nil
        local key = name and nameKey(name) or e
        local p = by[key]
        if not p then
            p = { key = key, name = name, last = e, lines = {}, new = 0 }
            by[key], out[#out + 1] = p, p
        end
        p.lines[#p.lines + 1] = e
        p.guid = p.guid or plain(e.guid)
        p.class, p.level = p.class or e.class, p.level or e.level
        if not e.me and not e.read then p.new = p.new + 1 end
    end
    return out
end

function Talks.Unread()
    local n = 0
    for _, e in ipairs(Log.Log()) do if not e.me and not e.read then n = n + 1 end end
    return n
end

local function find(key)
    for i, p in ipairs(Talks.list or {}) do if p.key == key then return p, i end end
end

local function short(name) return type(Ambiguate) == "function" and Ambiguate(name, "short") or name end

-- The group they lead that you know of, by its own title.
local function groupOf(p)
    if not p.name then return nil end
    local key = nameKey(p.name)
    for _, g in pairs(Groups.known) do
        if type(g.leaderName) == "string" and nameKey(g.leaderName) == key and not g.censored then return g.title end
    end
end

local function who(p)
    local class = ns.Rows.ClassWord(p.class)
    if p.level then return string.format(L["Level %s"], p.level) .. " " .. class end
    return class
end

-- What you can do with someone ----------------------------------------------------------

function Talks.Remove(p)
    for i = #p.lines, 1, -1 do Log.Remove(p.lines[i]) end
end

local function menu(owner, p)
    if not p.name then
        return W.OpenMenu(owner, { "remove" }, { remove = REMOVE or L["Remove"] }, nil, function() Talks.Remove(p) end, nil, { atCursor = true })
    end
    local more = {}
    if not ns.Lookup.Off() and not ns.Lookup.Busy() then
        more[1] = { "where", L["Look up where they are"], function() ns.Lookup.Ask(p.name) end }
    end
    more[#more + 1] = { "remove", REMOVE or L["Remove"], function() Talks.Remove(p) end }
    -- The report goes by the last thing they said themselves.
    local said = p.last
    for _, e in ipairs(p.lines) do if not e.me then said = e break end end
    Log.Menu(owner, said, p.name, more)
end

-- Sent, the words come back as the game's own line and join the talk then.
function Talks.Send()
    local page = Talks.page
    local p, text = find(Talks.pick), strtrim(page.entry:GetText() or "")
    if not (p and p.name) or text == "" or DUI.Pad.ChatLocked() then return end
    -- Letters outside English take more than one byte, so a full box can be two messages.
    for _, part in ipairs(ns.Say.Split(text)) do
        if not ns.Say.CanSend(p.name, part) or not ns.Say.Send(p.name, part) then return end
    end
    page.entry:SetText("")
end

-- The list ---------------------------------------------------------------------------------------

local function make(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ICON, ICON)
    b.icon:SetPoint("LEFT", b, "LEFT", 9, 0)
    b.age = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.new = Style.Text(b, Style.SIZE.small, "RIGHT")
    Style.InkText(b.age, "LABEL")
    b.name = Style.Text(b, Style.SIZE.head, "LEFT")
    b.name:SetWordWrap(false)
    b.mark = W.Icon(b, "ui-friend.png", 14, Style.INK.LABEL)
    b.mark:SetPoint("LEFT", b.name, "RIGHT", 6, 0)
    b.sub = Style.Text(b, Style.SIZE.small, "LEFT")
    b.sub:SetWordWrap(false)
    b.line = Parts.Rule(b)
    b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
end

-- A row's texts may have held hidden words: placed again each time.
local function place(b, new)
    b.age:ClearAllPoints()
    b.age:SetPoint(new and "BOTTOMRIGHT" or "RIGHT", b, "RIGHT", -8, new and 2 or 0)
    b.new:ClearAllPoints()
    b.new:SetPoint("TOPRIGHT", b, "RIGHT", -8, -3)
    b.name:ClearAllPoints()
    b.name:SetPoint("BOTTOMLEFT", b.icon, "RIGHT", 10, 1)
    b.sub:ClearAllPoints()
    b.sub:SetPoint("TOPLEFT", b.icon, "RIGHT", 10, -3)
    b.sub:SetPoint("RIGHT", b, "RIGHT", -96, 0)
end

local function age(b, p) b.age:SetText(ns.Rows.Age(GetTime() - p.last.at)) end

local function fill(b, p)
    Card.ClassArt(b.icon, p.class)
    local e = p.last
    local open = not DUI.IsSecret(e.text)
    Groups.Say(b.name, p.name and short(p.name) or e.name or "")
    b.name:SetTextColor(Style.ClassTextColor(p.class))
    Groups.Say(b.sub, open and string.format(e.me and L['You: "%s"'] or '"%s"', e.text or "") or e.text)
    Style.InkText(b.sub, p.new > 0 and "VALUE" or "LABEL")
    local kind = p.name and ns.Order.KindOfGuid(p.guid)
    b.mark:SetShown(kind ~= nil)
    if kind then b.mark:SetTexture(DUI.MEDIA .. Log.MARK_ICON[kind]) end
    age(b, p)
    b.new:SetText(p.new > 0 and string.format(L["%d new"], p.new) or "")
    Style.InkText(b.new, "pop")
    place(b, p.new > 0)
end

local function rowTip(b, p)
    if not GameTooltip then return end
    local e, T = p.last, DUI.Tips
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    T.Clear()
    if p.name then T.Title(p.name) end   -- with the realm
    if DUI.IsSecret(e.text) then
        local c = Style.INK.TEXT
        GameTooltip:SetText(e.text, c[1], c[2], c[3], 1, true)
    else T.Text(Log.Cut(e.text)) end
    T.Gap()
    T.Hint(L["Right-click: more"])
    T.Flush(GameTooltip)
    GameTooltip:Show()
end

-- The card ---------------------------------------------------------------------------------------

local function makeSaid(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.text = Style.Text(b, Style.SIZE.body, "LEFT")
    b:SetHyperlinksEnabled(true)
    b:SetScript("OnHyperlinkClick", DUI.Guild.Chat.OnLink)
    b:SetScript("OnHyperlinkEnter", DUI.Guild.Chat.LinkEnter)
    b:SetScript("OnHyperlinkLeave", DUI.Guild.Chat.LinkLeave)
    return b
end

local function chatInk(key, fallback)
    local c = type(ChatTypeInfo) == "table" and ChatTypeInfo[key]
    return type(c) == "table" and c.r and Parts.Hex({ c.r, c.g, c.b }) or Parts.Hex(fallback)
end

local function say(body, p, e)
    local known = not DUI.IsSecret(e.text)
    local b = body:Piece("said", makeSaid, 18, 5, e)
    local from = e.me and L["You"] or p.name and short(p.name)
    local ink = e.me and chatInk("WHISPER_INFORM", Style.INK.LABEL) or chatInk("WHISPER", Style.INK.VALUE)
    Groups.Say(b.text, known and from and ink .. from .. ":|r " .. (e.text or "") or e.text)
    b.text:ClearAllPoints()
    b.text:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.text:SetWidth(Card.W - 2 * Card.SIDE)
    b.text:SetSpacing(3)
    Style.InkText(b.text, "VALUE")
    -- Hidden words have no height that can be read: room for two lines.
    local h = known and b.text:GetStringHeight() or 32
    body:Grow(b, type(h) == "number" and h > 0 and math.ceil(h) or 16)
end

-- Where they were when you asked, or that you are asking now.
local function whereabouts(card, p)
    local state, zone = ns.Lookup.State(p.name)
    if state == "searching" then card.Line(L["Place"], SEARCHING or L["Searching..."], "LABEL")
    elseif state == "found" then card.Line(L["Place"], zone, "VALUE")
    elseif state == "notfound" then card.Line(L["Place"], L["Not found"], "OFF") end
end

local function fillCard(page, p)
    local card, body = page.card, page.card.body
    local same = card.key == (p and p.key)
    local at, atEnd = body:Scrolled(), body:Scrolled() >= (card.most or 0) - 2
    local before = card.count or 0
    card.key, card.count = p and p.key, p and #p.lines or 0
    body:Begin()
    if p then
        Card.ClassArt(card.icon, p.class)
        Groups.Say(card.title, p.name and short(p.name) or p.last.name or "")
        card.title:SetTextColor(Style.ClassTextColor(p.class))
        Groups.Say(card.sub, groupOf(p) or who(p))
        card.Place()
        if p.name then whereabouts(card, p) end
        for i = #p.lines, 1, -1 do say(body, p, p.lines[i]) end
    elseif #Talks.list > 0 then
        body:Text(L["Click someone to read and answer."])
    end
    body:End()
    card.most = math.max(0, (body.height or 0) - (body.scroll:GetHeight() or 0))
    -- The newest words are at the foot: there on opening and with each new one, unless you
    -- scrolled up to read.
    if not same or atEnd or (card.count > before and p and p.last.me) then body:ScrollTo(card.most) else body:ScrollTo(at) end
    for _, r in ipairs({ card.icon, card.title, card.sub }) do r:SetShown(p ~= nil) end

    local can = p ~= nil and p.name ~= nil
    page.entry.hint:SetText(can and string.format(L["Answer %s..."], short(p.name)) or "")
    card.go:SetShown(can)
    card.Slot(can, can)
    card.side.SetOff(not (can and ns.Data.CanInviteName(p.name)) or ns.Say.Rest() > 0)
    card.Foot(nil, nil, L["Send"], can and strtrim(page.entry:GetText() or "") == "" and "" or nil,
        p and not p.name and L["Their name is hidden until the fight is over."] or nil)
end

-- The page ---------------------------------------------------------------------------------------

function Talks.Pick(key)
    Talks.pick = key
    Talks.Fill()
end

-- Read: the talk is open in front of you.
local function read(p)
    local any = false
    for _, e in ipairs(p.lines) do if not e.read then e.read, any = true, any or not e.me end end
    p.new = 0
    return any
end

function Talks.Fill(page)
    page = page or shown()
    if not page then return end
    Talks.list = Talks.People()
    local p = find(Talks.pick)
    -- The newest one is open when you come here, and when the open one is removed.
    if not p then
        p = Talks.list[1]
        Talks.pick = p and p.key
    end
    if p and read(p) then Retail.Badge("whispers") end
    local rows, at = {}, nil
    if #Talks.list > 0 then rows[1] = { kind = "head", text = L["People"], count = #Talks.list } end
    for i, one in ipairs(Talks.list) do
        one.kind = "person"
        rows[#rows + 1] = one
        if one == p then at = i + 1 end
    end
    page.table:SetRows(rows, true)
    page.table:Pick(at)
    page.clear:SetShown(#Talks.list > 0)
    page.note:SetShown(#Talks.list == 0)
    fillCard(page, p)
end

-- How long ago, kept true while you look: one timer a minute.
local function ages(page)
    if page.aging then return end
    page.aging = true
    C_Timer.After(60, function()
        page.aging = nil
        if not page:IsVisible() then return end
        for i, b in pairs(page.table.shown) do
            local p = page.table.rows[i]
            if p and p.last then age(b, p) end
        end
        ages(page)
    end)
end

local function build(page)
    Talks.page = page
    page.table = Parts.Table(page, { head = {}, top = 8 - W.COLUMN_H, right = Card.W + Win.RAIL_INSET, bottom = 12,
        rowHeight = { head = HEAD, person = ROW }, make = { head = Page.MAKE.head, person = make }, fill = { head = Page.FILL.head, person = fill },
        onClick = function(b, p, _, button)
            if not p.last then return end
            if button == "RightButton" then return menu(b, p) end
            Talks.Pick(p.key)
        end,
        onEnter = function(b, p) if p.last then rowTip(b, p) end end,
        onLeave = function(b) if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end })
    page.table.head:Hide()
    page.clear = W.Link(page)
    page.clear.SetLabel(L["Clear"])
    page.clear:SetPoint("TOPRIGHT", page.table.view, "TOPRIGHT", 0, -5)
    page.clear:SetFrameLevel(page.table.view:GetFrameLevel() + 5)
    page.clear:SetScript("OnClick", function() Log.Clear() end)
    page.note = Style.Text(page, Style.SIZE.body, "CENTER")
    page.note:SetPoint("CENTER", page.table.view, "CENTER", 0, 20)
    page.note:SetWidth(380)
    Style.InkText(page.note, "LABEL")
    page.note:SetText(L["No whispers yet."])

    local card
    card = Card.New(page, { plain = true, slot = ENTRY, onGo = Talks.Send,
        side = { text = INVITE or L["Invite"], width = 70, onClick = function()
            local p = find(Talks.pick)
            if p and p.name then Log.Invite(p.name) end
        end } })
    Card.Person(card)
    page.card = card
    page.entry = W.Input(card.slot, { height = ENTRY, hint = "", maxLetters = ns.Say.MAX, onChange = function()
        card.go.SetOff(strtrim(page.entry:GetText() or "") == "")
    end })
    page.entry:SetAllPoints(card.slot)
    page.entry:SetScript("OnEnterPressed", Talks.Send)
    DUI.LinkBox(page.entry)
end

Retail.Pages.whispers = {
    build = build,
    fill = function(page) Talks.Fill(page); ages(page) end,
    pieces = function(page) return { page.table.view, page.card } end,
    badge = function()
        local n = Talks.Unread()
        return n > 0 and { text = tostring(n), ink = "pop" } or nil
    end,
}

-- What changes it ---------------------------------------------------------------------------

local again = Win.Soon(function() return shown() end, function() Talks.Fill() end)
DUI.On("LfgWhisper", function() Retail.Badge("whispers"); again() end)
for _, name in ipairs({ "LfgLookup", "LfgRest" }) do DUI.On(name, again) end
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "FRIENDLIST_UPDATE", "GUILD_ROSTER_UPDATE" }) do DUI.RegisterEvent(event, again) end
