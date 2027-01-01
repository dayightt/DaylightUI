-- Social window, Recent allies page: people the player grouped, traded or talked with,
-- from the client's own list (pinned first, then online, then most recent; old character
-- friends show up there as "legacy friends"). A search box and chips (All, Grouped,
-- Traded, Whispered), then Pinned and Recent. Each row has a status dot, the name in
-- class color, level and the shared activity below, and how long ago on the right.
-- Click picks one and opens the detail card beside the list (who, where, and the buttons
-- that apply: Invite, Whisper, Pin, Add friend); right-click opens a menu.

local _, DUI = ...
DUI.Social = DUI.Social or {}
local ns = DUI.Social
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Allies = {}
ns.Allies = Allies

Allies.EDGE = 16
Allies.CHIPS_Y = 44
Allies.TOP = 76
Allies.ROW = 42
Allies.FILTERS = { "all", "party", "trade", "whisper" }
DUI.WithLanguage(function()
    Allies.FILTER_WORD = { all = ALL or L["All"], party = L["Grouped"], trade = L["Traded"], whisper = L["Whispered"] }
end)
Allies.filter = "all"
Allies.folds = {}
Allies.PIN_WARN = 5 * 86400   -- the game warns this close to a pin's end (PIN_EXPIRATION_WARNING_DAYS)

-- The pin's line: kept on the list, or how long it has left once it nears its end.
function Allies.PinWords(a)
    if not a.pinned then return nil end
    if a.pinLeft and a.pinLeft <= Allies.PIN_WARN then
        return string.format(L["Pin ends in %s"], ns.Data.Span(a.pinLeft)), Style.INK.WARN
    end
    return L["Pinned: kept on your list"], Style.INK.LABEL
end

local function W() return DUI.Widgets end
local function Rows() return DUI.Lfg.Rows end
local function Data() return ns.Data end

function Allies.Tip(owner, a)
    if not (GameTooltip and a) then return end
    local T = DUI.Tips
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    T.Clear()
    local r, g, b = Style.ClassTextColor(a.class)
    T.Title(a.name, r, g, b)
    -- Level (its number in the class color) and class, as the Friends tooltip has them.
    local who, race = ns.Friends.Identity(a, r, g, b)
    T.Sub(who)
    if race then T.Sub(race) end
    -- What it was and when, on two lines, so each has the whole width.
    T.Text(a.what)
    if a.when then T.Text(Data().Ago(a.when), Style.INK.LABEL) end
    -- The zone on its own line, not beside a label, so a long one has the whole width.
    if a.location and a.online then T.Text(a.location) end
    if a.note then T.Line(L["Note"], a.note) end
    local pin, pinInk = Allies.PinWords(a)
    if pin then T.Text(pin, pinInk) end
    if a.requested then T.Text(L["Friend request sent"], Style.INK.LABEL) end
    T.Gap()
    T.Hint(L["Click: pick to whisper or invite"])
    T.Hint(L["Right-click: more"])
    T.Flush(GameTooltip)
    GameTooltip:Show()
end

function Allies.Menu(owner, a)
    local keys, values = {}, {}
    local function add(k, v) keys[#keys + 1] = k; values[k] = v end
    if a.online then add("whisper", WHISPER or L["Whisper"]) end
    if Data().CanInviteAlly(a) then add("invite", INVITE or L["Invite"]) end
    add("pin", a.pinned and L["Unpin"] or L["Pin"])
    add("note", L["Set note..."])
    if Data().CanFriendAlly(a) then add("friend", L["Add friend"]) end
    add("ignore", IGNORE or L["Ignore"])
    if Data().CanReport(a.guid) then add("report", REPORT_PLAYER or L["Report player"]) end
    add("copy", COPY_CHARACTER_NAME or L["Copy character name"])
    W().OpenMenu(owner, keys, values, nil, function(k)
        if k == "whisper" then Data().Whisper(a.name)
        elseif k == "invite" then Data().Invite(a.name)
        elseif k == "pin" then Data().Pin(a, not a.pinned)
        elseif k == "note" then W().Prompt(string.format(L["A note for %s:"], a.short or a.name), a.note or "", function(text) Data().AllyNote(a, text) end)
        elseif k == "friend" then Data().AddFriend(a.name)
        elseif k == "ignore" then Data().Ignore(a.name)
        elseif k == "report" then Data().Report("RecentAlly", a.name, a.guid)
        elseif k == "copy" then Data().CopyName(a.name) end
    end, nil, { atCursor = true, whisper = { whisper = { name = a.name } } })
end

local function picked()
    for _, a in ipairs(Allies.list or {}) do if a.guid == Allies.picked then return a end end
end

local function pick(guid)
    Allies.picked = guid
    for _, b in ipairs(Allies.rows or {}) do Rows().Pick(b, b.spec.ally.guid == guid) end
    Allies.PaintDetail()
end

-- What the card beside the list shows for the picked ally. Only the buttons that apply:
-- Invite while they're online and not in the group, Whisper while they're online, Pin
-- or Unpin, and Add friend unless they already are one.
function Allies.Spec(a)
    local ink = Style.INK
    local buttons = {}
    if Data().CanInviteAlly(a) then
        buttons[#buttons + 1] = { text = INVITE or L["Invite"], primary = true, onClick = function() local x = picked(); if x then Data().Invite(x.name) end end }
    end
    if a.online then
        buttons[#buttons + 1] = { text = WHISPER or L["Whisper"], whisper = { name = a.name }, onClick = function() local x = picked(); if x then Data().Whisper(x.name) end end }
    end
    buttons[#buttons + 1] = { text = a.pinned and L["Unpin"] or L["Pin"], onClick = function() local x = picked(); if x then Data().Pin(x, not x.pinned) end end }
    if Data().CanFriendAlly(a) and not a.requested then
        buttons[#buttons + 1] = { text = L["Add friend"], onClick = function() local x = picked(); if x then Data().AddFriend(x.name) end end }
    end
    local rows = {}
    local function add(label, value, color)
        if value and value ~= "" then rows[#rows + 1] = { label = label, value = value, color = color } end
    end
    add(nil, ns.Window.STATUS_WORD[a.status], ns.Window.StatusColor(a.status))
    add(LEVEL or L["Level"], a.level and tostring(a.level))
    add(L["Race"], a.race)
    if a.online then add(L["Zone"], a.location) end
    local word = ns.Friends.FactionWord(a.faction)
    add(L["Faction"], word)
    -- How you met, whole (it can be long): its own titled block, under the faction.
    add(L["History"], a.what .. (a.when and (" · " .. Data().Ago(a.when)) or ""))
    add(L["Note"], a.note)
    local pin, pinInk = Allies.PinWords(a)
    add(nil, pin, pinInk)
    if a.requested then add(nil, L["Friend request sent"], ink.LABEL) end
    local icon
    if a.class and DUI.ClassIcon then icon = { DUI.ClassIcon(a.class, a.guid) } end
    local color = ink.OFF
    if a.online then color = { Style.ClassTextColor(a.class) } end
    return { icon = icon, title = a.short or a.name, color = color, sub = a.class and Rows().ClassWord(a.class) or nil,
        rows = rows, buttons = buttons }
end

function Allies.PaintDetail()
    local page = Allies.page
    if not (page and page.detail) then return end
    local a = picked()
    return page.detail:Set(a and Allies.Spec(a) or nil)
end

-- The card open or closed: the list's right edge moves off it.
function Allies.Fit(page, p)
    local room = ns.Detail.SPAN * p
    page.stack.scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -page.stack.side - room, ns.Detail.REST)
    local right = Allies.EDGE + room
    if page.filter then page.filter:SetPoint("TOPRIGHT", page, "TOPRIGHT", -right, -10)
    else page.search:SetPoint("TOPRIGHT", page, "TOPRIGHT", -right, -10) end
end

function Allies.Filter(id)
    Allies.filter = id
    for k, b in pairs(Allies.page.chips) do b.SetOn(k == id) end
    Allies.Render()
end

local function keep(a, q)
    if Allies.filter ~= "all" and a.kind ~= Allies.filter then return false end
    if Allies.more and not Allies.more.Keep(a) then return false end
    if q == "" then return true end
    return string.lower(table.concat({ a.name, a.what or "", a.location or "", a.note or "" }, " ")):find(q, 1, true) ~= nil
end

local function row(s, a)
    local sub = ((a.level and string.format(L["Level %s"], a.level) .. " · ") or "") .. a.what
    local b = Rows().Row(s, { kind = "ally", height = Allies.ROW, ally = a,
        text = a.online and Rows().Named(a.name, a.class) or a.name, color = a.online and Style.INK.VALUE or Style.INK.OFF,
        sub = sub, subColor = a.online and Style.INK.LABEL or Style.INK.OFF, dot = ns.Window.StatusColor(a.status),
        value = Data().Short(a.when), valueColor = Style.INK.LABEL, picked = a.guid == Allies.picked,
        onClick = function() pick(Allies.picked ~= a.guid and a.guid or nil) end,
        onMenu = function(r) Allies.Menu(r, a) end,
        onEnter = function(r) Allies.Tip(r, a) end })
    Allies.rows[#Allies.rows + 1] = b
    if Allies.shine == a.guid then
        Win.Parts.Shine(b)
        Allies.shine = nil
    end
end

-- Retail's filter: status, and the game's own categories (its "Dungeons", "Raiding").
local function filterGroups()
    local out = { ns.Filter.Status() }
    local U = _G.RecentAlliesUtil
    if type(U) ~= "table" then return out end
    local g = { id = "category", title = RECENT_ALLIES_CATEGORIES_FILTER_LABEL or L["Activity@@filter"],
        test = function(a, v)
            Allies.inCategory[v] = Allies.inCategory[v] or Data().AlliesIn(v)
            return Allies.inCategory[v][a.guid] == true
        end }
    for _, c in ipairs(U.GetSupportedInteractionCategoryFiltersForCurrentGameType() or {}) do
        g[#g + 1] = { value = c, text = U.GetLabelForInteractionCategoryFilter(c) }
    end
    if #g > 0 then out[2] = g end
    return out
end

function Allies.Render(keepScroll)
    local page = Allies.page
    if not (page and page:IsShown()) then return end
    local s = page.stack
    local at = keepScroll and s:Scrolled()
    local q = string.lower(page.search:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local all = Data().Allies()
    Allies.list = all
    Allies.inCategory = {}   -- asked again each paint, once a category
    local pinned, recent = {}, {}
    for _, a in ipairs(all) do
        if keep(a, q) then
            if a.pinned or a.legacy then pinned[#pinned + 1] = a else recent[#recent + 1] = a end
        end
    end
    s:Begin()
    Allies.rows = {}
    local function count(list)
        local n = 0
        for _, a in ipairs(list) do if a.online then n = n + 1 end end
        return string.format(L["%d / %d"], n, #list)
    end
    if #pinned > 0 and not ns.Friends.Head(s, "pinned", L["Pinned"], count(pinned), Allies.folds, Allies.Render) then
        for _, a in ipairs(pinned) do row(s, a) end
    end
    if #recent > 0 and not ns.Friends.Head(s, "recent", L["Recent"], count(recent), Allies.folds, Allies.Render) then
        for _, a in ipairs(recent) do row(s, a) end
    end
    page.pieces = s:End()
    if at then s:ScrollTo(at) end
    if not picked() then Allies.picked = nil end
    local none = #pinned + #recent == 0
    page.note:SetShown(none)
    if not Data().AlliesReady() and #all == 0 then page.note:SetText(L["Asking who you played with..."])
    elseif #all == 0 then page.note:SetText(L["No allies yet. People you group, trade or talk with show here."])
    else page.note:SetText(L["No allies match."]) end
    Allies.PaintDetail()
end

-- Don't request data: C_RecentAllies.TryRequestRecentAlliesData is refused to addon
-- code even from a click. The list fills from RECENT_ALLIES_DATA_READY / _CACHE_UPDATE
-- when the client has it.

function Allies.Build(page)
    Allies.page = page
    page.search = W().Input(page, { search = true, hint = L["Search allies..."], maxLetters = 64,
        onChange = function() Allies.Render() end })
    page.search:SetPoint("TOPLEFT", page, "TOPLEFT", Allies.EDGE, -10)
    if DUI.IS_RETAIL then
        Allies.more = ns.Filter.New(page, filterGroups, function() Allies.Render() end)
        page.filter = Allies.more.button
        page.filter:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Allies.EDGE, -10)
        page.search:SetPoint("TOPRIGHT", page.filter, "TOPLEFT", -6, 0)
    else
        page.search:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Allies.EDGE, -10)
    end
    page.chips = {}
    local x = Allies.EDGE
    for _, id in ipairs(Allies.FILTERS) do
        local b = W().Chip(page, Allies.FILTER_WORD[id])
        b.FitWidth()
        b:SetPoint("TOPLEFT", page, "TOPLEFT", x, -Allies.CHIPS_Y)
        b:SetScript("OnClick", function() Allies.Filter(id) end)
        b.SetOn(Allies.filter == id)
        page.chips[id] = b
        x = x + b:GetWidth() + W().CHIP_GAP
    end
    page.stack = Win.Parts.Stack(page, { top = Allies.TOP, bottom = ns.Detail.REST })
    page.note = Style.Text(page, Style.SIZE.body, "CENTER")
    page.note:SetPoint("CENTER", page, "CENTER", 0, 0)
    page.note:SetWidth(320)
    Style.InkText(page.note, "LABEL")
    page.note:Hide()
    page.detail = ns.Detail.New(page, { refill = function() Allies.Render(true) end,
        side = function(open) ns.Window.SetSide("allies", open) end, fit = function(p) Allies.Fit(page, p) end })
    -- A new friend or a new group member changes which buttons apply.
    for _, e in ipairs({ "BN_FRIEND_LIST_SIZE_CHANGED", "FRIENDLIST_UPDATE", "GROUP_ROSTER_UPDATE" }) do
        DUI.RegisterEvent(e, function() ns.Window.Refresh("allies") end)
    end
end

-- From the window's build, before this page exists: an ally changed while it was never
-- shown still shines when it first is.
function Allies.Listen()
    DUI.RegisterEvent("RECENT_ALLIES_CACHE_UPDATE", function() ns.Window.Refresh("allies") end)
    DUI.RegisterEvent("RECENT_ALLIES_DATA_READY", function() ns.Window.Refresh("allies") end)
    DUI.RegisterEvent("RECENT_ALLY_DATA_UPDATED", function(_, guid)
        if type(guid) == "string" and not DUI.IsSecret(guid) then Allies.shine = guid end
        ns.Window.Refresh("allies")
    end)
end

function Allies.Fill() Allies.Render() end

function Allies.Pieces(page)
    local out = { page.search }
    for _, id in ipairs(Allies.FILTERS) do out[#out + 1] = page.chips[id] end
    for i, p in ipairs(page.pieces or {}) do
        if i > 12 then break end
        out[#out + 1] = p
    end
    return out
end
