-- The Who page of retail's group finder: look people up by name, class, guild, place or
-- level, then whisper or invite them. The question and its answer are Who.lua's, the
-- same as on Forever; this file draws them.
--
-- The game's Friends window opens on its own Who tab at every answer. While this page
-- waits for answers of its own, Lookup.lua keeps that window from hearing them.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Style, W = DUI.Style, DUI.Widgets
local Win = DUI.Win
local Parts = Win.Parts
local Retail = ns.Retail
local Card, Page = Retail.Card, Retail.Dungeons
local Who, Lookup = ns.Who, ns.Lookup

local Seek = {}
Retail.Seek = Seek

local TOP, HEAD, ROW, ICON, FIELD = 12, 30, 52, 30, 28
local PLACE, LEVEL = 150, 28

local function shown()
    local page = Seek.page
    return page and page:IsVisible() and page or nil
end

local function short(name) return type(Ambiguate) == "function" and Ambiguate(name, "short") or name end
local function classLine(p) return string.format(L["Level %s"], p.level or "?") .. " " .. (p.class or "") end

local function toUi(on)
    if type(C_FriendList) == "table" and C_FriendList.SetWhoToUi then DUI.SafeCall(C_FriendList.SetWhoToUi, on) end
end

-- Asking ------------------------------------------------------------------------------------------

local LATE = 30   -- s the last answer may still come after the page was left

-- Left with a question out: its answer would open the game's window, so that one stays
-- deaf until it came.
local function letGo()
    if shown() then return end
    if Who.searching and Seek.askedAt and GetTime() - Seek.askedAt < LATE then
        return C_Timer.After(math.max(1, LATE - (GetTime() - Seek.askedAt)), letGo)
    end
    Who.searching = false
    Lookup.Hold(false)
    if not Lookup.Busy() then toUi(false) end
end

-- The server answers a hurried second question with nothing: say so after a while.
local function listen(at)
    C_Timer.After(math.max(0, Lookup.WAIT - (GetTime() - at)), function()
        if not Who.searching or Seek.askedAt ~= at then return end
        if GetTime() - at < Lookup.WAIT then return listen(at) end
        Seek.quiet = true
        Seek.Fill()
    end)
end

function Seek.Ask(text)
    local page = Seek.page
    if Lookup.Off() then return end
    Seek.askedAt = GetTime()
    Who.Send(text or page.box:GetText())
    page.box:SetText(Who.asked or "")
    page.box:ClearFocus()
    Seek.quiet = nil
    listen(Seek.askedAt)
end

local function menu(owner, p)
    ns.Whispers.Menu(owner, {}, p.name)
end

-- The list ---------------------------------------------------------------------------------------

local function make(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ICON, ICON)
    b.icon:SetPoint("LEFT", b, "LEFT", 9, 0)
    b.go = W.Button(b, WHISPER or L["Whisper"], 24)
    b.go.FitWidth(66)
    b.go:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.go:SetScript("OnClick", function() ns.Data.Whisper(b.data.name) end)
    b.level = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.level:SetWidth(LEVEL)
    b.level:SetPoint("RIGHT", b.go, "LEFT", -11, 0)
    Style.InkText(b.level, "VALUE")
    b.place = Style.Text(b, Style.SIZE.body, "LEFT")
    b.place:SetWidth(PLACE)
    b.place:SetWordWrap(false)
    b.place:SetPoint("RIGHT", b.level, "LEFT", -11, 0)
    Style.InkText(b.place, "LABEL")
    b.name = Style.Text(b, Style.SIZE.head, "LEFT")
    b.name:SetWordWrap(false)
    b.name:SetPoint("BOTTOMLEFT", b.icon, "RIGHT", 10, 1)
    b.name:SetPoint("BOTTOMRIGHT", b.place, "LEFT", -10, 1)
    b.sub = Style.Text(b, Style.SIZE.small, "LEFT")
    b.sub:SetWordWrap(false)
    b.sub:SetPoint("TOPLEFT", b.icon, "RIGHT", 10, -3)
    b.sub:SetPoint("TOPRIGHT", b.place, "LEFT", -10, -3)
    b.line = Parts.Rule(b)
    b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
end

local function guildOf(p) return p.guild and p.guild ~= "" and p.guild or nil end

local function fill(b, p)
    Card.ClassArt(b.icon, p.token)
    b.name:SetText(short(p.name or ""))
    b.name:SetTextColor(Style.ClassTextColor(p.token))
    b.sub:SetText(guildOf(p) or L["No guild"])
    Style.InkText(b.sub, guildOf(p) and "LABEL" or "OFF")
    b.place:SetText(p.zone or "")
    b.level:SetText(p.level or "")
    DUI.Pad.WhisperOver(b.go, { name = p.name })
end

-- The card ---------------------------------------------------------------------------------------

local function picked()
    for i, p in ipairs(Seek.list or {}) do if p.name == Who.picked then return p, i end end
end

local function fillCard(page, p)
    local card, body = page.card, page.card.body
    body:Begin()
    if p then
        Card.ClassArt(card.icon, p.token)
        card.title:SetText(short(p.name))
        card.title:SetTextColor(Style.ClassTextColor(p.token))
        card.sub:SetText(classLine(p))
        body:Section(L["About"])
        card.Line(GUILD or L["Guild"], guildOf(p) or L["No guild"], guildOf(p) and "VALUE" or "OFF")
        card.Line(L["Place"], p.zone)
        card.Line(L["Race"], p.race)
        local realm = p.name:match("%-(.+)$")
        if realm then card.Line(L["Realm"], realm) end
    elseif #(Seek.list or {}) > 0 then
        body:Text(L["Click someone to see more about them."])
    end
    body:End()
    for _, r in ipairs({ card.icon, card.title, card.sub, card.go }) do r:SetShown(p ~= nil) end
    card.Slot(false, p ~= nil)
    local can = p and ns.Data.CanInviteName(p.name)
    card.Foot(nil, nil, INVITE or L["Invite"], p and not can and "" or nil)
    DUI.Pad.WhisperOver(card.side, p and { name = p.name } or nil)
end

-- The page ---------------------------------------------------------------------------------------

function Seek.Pick(name)
    Who.picked = name
    Seek.Fill()
end

function Seek.Fill(page)
    page = page or shown()
    if not page then return end
    local all, total = Who.Results()
    local list = all
    for _, one in ipairs(all) do
        if not one.name then   -- hidden from addons: no one to whisper or invite
            list = {}
            for _, two in ipairs(all) do if two.name then list[#list + 1] = two end end
            break
        end
    end
    Seek.list = list
    local p, at = picked()
    if not p then p, at = list[1], list[1] and 1 or nil end
    Who.picked = p and p.name
    local count = #list
    local rows = {}
    if count > 0 then
        rows[1] = { kind = "head", text = L["Found"], count = count }
        for _, one in ipairs(list) do one.kind = "person"; rows[#rows + 1] = one end
    end
    page.table:SetRows(rows, Seek.kept == list)
    Seek.kept = list
    page.table:Pick(at and at + 1)
    page.sort:SetShown(count > 1)
    page.sort.SetLabel(Who.sort and string.format(L["Sort: %s"], Who.SortWord()) or L["Sort"])
    -- The server names 50 people at most.
    page.more:SetShown(total > count)
    page.more:SetText(total > count and string.format(L["%s found, showing %d: narrow the search"], total, count) or "")
    local off, asking = Lookup.Off(), Who.searching and not Seek.quiet
    page.go.SetOff(off)
    page.note:SetShown(count == 0)
    page.note:SetText(off and L["The game has switched its Who list off here."] or asking and L["Asking who's about..."]
        or Seek.quiet and L["No answer. Wait a moment and search again."]
        or Who.asked and L["No one matches."] or L["Search for a name, zone, class, guild or level."])
    fillCard(page, p)
end

local function build(page)
    Seek.page, Who.seek = page, page
    local right = Card.W + Win.RAIL_INSET
    page.go = W.Button(page, SEARCH or L["Search"], FIELD)
    page.go.FitWidth(62)
    page.go:SetPoint("TOPRIGHT", page, "TOPRIGHT", -right - Parts.EDGE, -TOP)
    page.go:SetScript("OnClick", function() Seek.Ask() end)
    page.box = W.Input(page, { search = true, height = FIELD, hint = L["Name, zone, class, guild or level"], maxLetters = 64 })
    page.box:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -TOP)
    page.box:SetPoint("TOPRIGHT", page.go, "TOPLEFT", -10, 0)
    page.box:SetScript("OnEnterPressed", function() Seek.Ask() end)

    page.table = Parts.Table(page, { head = {}, top = TOP + FIELD + 6 - W.COLUMN_H, right = right, bottom = 12,
        rowHeight = { head = HEAD, person = ROW }, make = { head = Page.MAKE.head, person = make }, fill = { head = Page.FILL.head, person = fill },
        onClick = function(b, p, _, button)
            if p.kind ~= "person" then return end
            if button == "RightButton" then return menu(b, p) end
            Seek.Pick(p.name)
        end })
    page.table.head:Hide()
    local over = page.table.view:GetFrameLevel() + 5
    page.sort = W.Link(page)
    page.sort:SetPoint("TOPRIGHT", page.table.view, "TOPRIGHT", 0, -5)
    page.sort:SetFrameLevel(over)
    page.sort:SetScript("OnClick", function(b) Who.SortMenu(b) end)
    page.more = Style.Text(page, Style.SIZE.small, "RIGHT")
    page.more:SetPoint("RIGHT", page.sort, "LEFT", -14, 0)
    Style.InkText(page.more, "LABEL")
    page.note = Style.Text(page, Style.SIZE.body, "CENTER")
    page.note:SetPoint("CENTER", page.table.view, "CENTER", 0, 20)
    page.note:SetWidth(380)
    Style.InkText(page.note, "LABEL")

    page.card = Card.New(page, { plain = true, onGo = function() ns.Data.Invite(Who.picked) end,
        side = { text = WHISPER or L["Whisper"], width = 70, onClick = function() ns.Data.Whisper(Who.picked) end } })
    Card.Person(page.card)
    page:HookScript("OnShow", function() Lookup.Hold(true); toUi(true) end)
    page:HookScript("OnHide", letGo)
end

-- Opened from the rail with nothing asked yet, it asks who is around you, as the game's
-- list does. Only from that click: the game refuses the question anywhere else.
local function open(page)
    Lookup.Hold(true)
    toUi(true)
    if Retail.clicked and not Who.asked and not Lookup.Off() then Seek.Ask("") end
    Seek.Fill(page)
end

Retail.Pages.who = { build = build, fill = open,
    pieces = function(page) return { page.box, page.go, page.table.view, page.card } end }

-- A /who typed in chat whose answer the game's own list couldn't hear.
function Retail.ShowWho() Retail.OpenAt("who") end

-- What changes it ---------------------------------------------------------------------------

Who.draw = function() Seek.Fill() end
DUI.RegisterEvent("WHO_LIST_UPDATE", function()
    if Lookup.Mine() then return end
    Who.searching, Seek.quiet = false, nil
    if shown() then return Seek.Fill() end
    C_Timer.After(0, letGo)
end)
local again = Win.Soon(function() return shown() end, function() Seek.Fill() end)
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED" }) do DUI.RegisterEvent(event, again) end
