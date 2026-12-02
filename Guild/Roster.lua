-- The guild window's Roster page: a sortable table of the guild, as the game's
-- roster has it (CommunitiesMemberList): class, name, level, zone (or when last
-- online, or "Mobile"), rank and note, a header click sorting each, Online and
-- Offline under folding heads (Offline's fold is the game's show-offline CVar),
-- a hover card, a click for the member card and a right-click for the game's
-- member menu. The footer has Invite to guild and Guild Control for those who may.
--
-- Rows come from Data.Members(): plain values read outside chat lockdown. During
-- one the last read stays, and nothing here sorts or compares what the client
-- hands back.

local _, DUI = ...
local ns = DUI.Guild
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win
local Parts = Win.Parts

local Roster = {}
ns.Roster = Roster

Roster.ROW = 26
Roster.SEC = 22
Roster.CLASS = 18
Roster.DOT = 7
Roster.CROWN = 12
Roster.TOP = 8
Roster.SIDE = 8
Roster.FOOT = 52   -- room for the footer under the list

local function W() return DUI.Widgets end
local function call(t, name, ...)
    local fn = type(t) == "table" and t[name]
    if type(fn) == "function" then return fn(...) end
end

-- The game's columns (GUILD_COLUMN_INFO): sorted by the same attributes.
Roster.COLS = {
    { id = "classID", text = "", width = Roster.CLASS + 2, sort = true },
    { id = "name", text = NAME or L["Name"], fill = 1.5, sort = true },
    { id = "level", text = LEVEL_ABBR or L["Lv"], width = 30, justify = "RIGHT", sort = true, highFirst = true },
    { id = "zone", text = ZONE or L["Zone"], fill = 1.25, sort = true },
    { id = "rankOrder", text = RANK or L["Rank"], width = 86, sort = true },
    { id = "note", text = LABEL_NOTE or L["Note"], fill = 1.2, sort = true },
}

Roster.state = { fold = {} }

-- Offline's fold is the game's own "Show offline" (CVar communitiesShowOffline).
local function showOffline()
    return call(C_CVar, "GetCVarBool", "communitiesShowOffline") == true
end
function Roster.Folded(id)
    if id == "off" then return not showOffline() end
    return Roster.state.fold[id] == true
end
function Roster.Fold(id)
    if id == "off" then
        DUI.SafeCall(C_CVar.SetCVar, "communitiesShowOffline", showOffline() and "0" or "1")
    else
        Roster.state.fold[id] = not Roster.state.fold[id] or nil
    end
    Roster.Render(true)
end

-- How long since a member was online, in the game's words (TimeUtil.GetRecentTimeDate).
function Roster.Ago(r)
    local s = r.since
    if not s then return COMMUNITIES_PRESENCE_OFFLINE or L["Offline"] end
    if type(TimeUtil) == "table" and type(TimeUtil.GetRecentTimeDate) == "function" then
        local text = TimeUtil.GetRecentTimeDate(s[1], s[2], s[3], s[4])
        if type(text) == "string" then return text end
    end
    if s[1] > 0 then return string.format(L["%d |4year:years;"], s[1]) end
    if s[2] > 0 then return string.format(L["%d |4month:months;"], s[2]) end
    if s[3] > 0 then return string.format(L["%d |4day:days;"], s[3]) end
    if s[4] > 0 then return string.format(L["%d |4hour:hours;"], s[4]) end
    return L["< an hour"]
end

-- The zone column: last online for those offline, "Mobile" for the phone app.
function Roster.Where(r)
    if r.presence == "mobile" then return COMMUNITIES_PRESENCE_MOBILE_CHAT or L["Mobile"] end
    if not r.online then return Roster.Ago(r) end
    return r.zone or ""
end

-- The status dot's color.
function Roster.DotColor(r)
    local ink = Style.INK
    if r.presence == "away" then return ink.WARN end
    if r.presence == "busy" then return ink.BAD end
    if r.presence == "mobile" then return { Style.Accent() } end
    if not r.online then return ink.OFF end
    return ink.GOOD
end

-- The rows in sections: Online, then Offline, each sorted by the picked column
-- (or the game's default order).
function Roster.List()
    local rows = ns.Data.Members()
    local st = Roster.state
    if st.sort then rows = ns.Data.Sort(rows, st.sort, st.desc == true) end
    local on, off = {}, {}
    for _, r in ipairs(rows) do
        if r.online then on[#on + 1] = r else off[#off + 1] = r end
    end
    local out = {}
    local function section(id, label, list)
        if #list == 0 then return end
        out[#out + 1] = { kind = "sec", id = id, text = label, n = #list }
        if Roster.Folded(id) then return end
        for _, r in ipairs(list) do out[#out + 1] = { kind = "member", r = r, dim = false } end
    end
    section("on", L["Online"], on)
    section("off", L["Offline"], off)
    return out
end

-- Header click: the game's SortByColumnIndex. A new column starts in the game's
-- direction (Level: highest first), the same one flips.
function Roster.Sort(id, desc)
    Roster.state.sort, Roster.state.desc = id, desc == true
    Roster.Render(true)
end

-- ---------------------------------------------------------------------
-- Hover and clicks
-- ---------------------------------------------------------------------

-- The game's hover card (CommunitiesMemberList OnEnter) in Daylight UI's tooltip,
-- always rather than only when a text is cut, with last online and the officer
-- note for those who may see it.
function Roster.Tip(owner, r)
    if not (GameTooltip and r) then return end
    local T = DUI.Tips
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    T.Clear()
    local cr, cg, cb = Style.ClassTextColor(r.class)
    T.Title(r.name or "", cr, cg, cb)
    if r.rank then T.Sub(r.rank) end
    local who = COMMUNITY_MEMBER_CHARACTER_INFO_FORMAT and r.level and r.race and r.className
        and string.format(COMMUNITY_MEMBER_CHARACTER_INFO_FORMAT, r.level, r.race, r.className)
    if not who then who = string.format(L["Level %s %s %s"], r.level or "?", r.race or "", r.className or "") end
    T.Sub(who)
    if r.presence == "mobile" then T.Text(COMMUNITIES_PRESENCE_MOBILE_CHAT or L["Mobile"])
    elseif r.online and r.zone then T.Text(r.zone)
    elseif not r.online then T.Line(L["Last online"], Roster.Ago(r)) end
    if r.note then T.Line(L["Note"], r.note) end
    if r.officerNote and ns.Data.Rights().viewOfficer then T.Line(L["Officer note"], r.officerNote) end
    T.Gap()
    T.Hint(L["Click: details"])
    T.Hint(L["Right-click: more"])
    T.Flush(GameTooltip)
    GameTooltip:Show()
end

-- The picked member (their card shows beside the list). The same row again
-- closes it.
function Roster.Pick(r)
    local id = r and r.id
    if id ~= nil and Roster.state.picked == id then id = nil end
    Roster.state.picked = id
    ns.Window.SetSide("roster", id ~= nil)
    if ns.Card and ns.Card.Show then ns.Card.Show(id and r or nil) end
    Roster.Render(true)
end

-- The card closed without a glide: another tab, or the window opening again.
function Roster.Clear()
    if Roster.state.picked == nil then return end
    Roster.state.picked = nil
    ns.Window.SetSide("roster", false)
    if ns.Card and ns.Card.Show then ns.Card.Show(nil) end
    Roster.Footer()   -- the list takes back the card's room
end

function Roster.Picked()
    local id = Roster.state.picked
    if id == nil then return nil end
    for _, r in ipairs(ns.Data.Members()) do if r.id == id then return r end end
end

-- ---------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------

local function classIcon(tex, token)
    tex:SetDesaturated(false)
    tex:SetVertexColor(1, 1, 1, 1)
    local atlas = token and ("classicon-" .. string.lower(token))
    if atlas and type(C_Texture) == "table" and type(C_Texture.GetAtlasInfo) == "function" and C_Texture.GetAtlasInfo(atlas) then
        tex:SetAtlas(atlas)
        return
    end
    -- No class art: a square in the class color.
    tex:SetTexture(Parts.WHITE)
    tex:SetVertexColor(Style.ClassTextColor(token))
end

local function makeMember(b)
    b.class = b:CreateTexture(nil, "ARTWORK")
    b.class:SetSize(Roster.CLASS, Roster.CLASS)
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetTexture(DUI.MEDIA .. "shape-circle.png")
    b.dot:SetSize(Roster.DOT, Roster.DOT)
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetWordWrap(false)
    b.crown = b:CreateTexture(nil, "ARTWORK")
    b.crown:SetSize(Roster.CROWN, Roster.CROWN)
    b.level = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.zone = Style.Text(b, Style.SIZE.body, "LEFT")
    b.zone:SetWordWrap(false)
    b.rank = Style.Text(b, Style.SIZE.small, "LEFT")
    b.rank:SetWordWrap(false)
    b.note = Style.Text(b, Style.SIZE.small, "LEFT")
    b.note:SetWordWrap(false)
end

local function place(fs, b, col, h)
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", b, "LEFT", col.x + Roster.SIDE / 2, 0)
    fs:SetWidth(math.max(1, col.w))
    if h then fs:SetHeight(h) end
end

local function paint(fs, c) DUI.Palette.Paint(fs, "SetTextColor", c, 1) end

local function fillMember(b, d, cols)
    local r = d.r
    local ink = Style.INK
    local off = not r.online
    classIcon(b.class, r.class)
    b.class:SetDesaturated(off)
    b.class:ClearAllPoints()
    b.class:SetPoint("LEFT", b, "LEFT", cols.classID.x + Roster.SIDE / 2, 0)
    -- Name: the status dot, the name in its class color (dim when offline), the
    -- crown after the guild's leaders (the club role, as the game shows it).
    b.dot:ClearAllPoints()
    b.dot:SetPoint("LEFT", b, "LEFT", cols.name.x + Roster.SIDE / 2, 0)
    DUI.Palette.Paint(b.dot, "SetVertexColor", Roster.DotColor(r), 1)
    b.name:ClearAllPoints()
    b.name:SetPoint("LEFT", b.dot, "RIGHT", 6, 0)
    b.name:SetText(r.name or "")
    if off then paint(b.name, ink.OFF) else b.name:SetTextColor(Style.ClassTextColor(r.class)) end
    local crown = r.role == 1 or r.role == 2
    local room = cols.name.w - Roster.DOT - 6 - (crown and Roster.CROWN + 4 or 0)
    b.name:SetWidth(math.max(1, math.min(room, (b.name:GetUnboundedStringWidth() or room) + 1)))
    b.crown:SetShown(crown)
    if crown then
        b.crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
        b.crown:ClearAllPoints()
        b.crown:SetPoint("LEFT", b.name, "RIGHT", 4, 0)
    end
    place(b.level, b, cols.level)
    b.level:SetText(r.level and tostring(r.level) or "")
    if off then paint(b.level, ink.OFF) else Style.InkText(b.level, "pop") end
    place(b.zone, b, cols.zone)
    b.zone:SetText(Roster.Where(r))
    paint(b.zone, off and ink.OFF or ink.TEXT)
    place(b.rank, b, cols.rankOrder)
    b.rank:SetText(r.rank or "")
    paint(b.rank, ink.LABEL)
    place(b.note, b, cols.note)
    b.note:SetText(r.note or "")
    paint(b.note, ink.LABEL)
end

local function makeSec(b)
    b.label = Style.Text(b, Style.SIZE.small, "LEFT")
    b.label:SetPoint("LEFT", b, "LEFT", Roster.SIDE / 2, 0)
    b.count = Style.Text(b, Style.SIZE.small, "LEFT")
    b.count:SetPoint("LEFT", b.label, "RIGHT", 6, 0)
    b.fold = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.fold:SetPoint("RIGHT", b, "RIGHT", -Roster.SIDE / 2, 0)
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetTexture(Parts.WHITE)
    b.line:SetVertexColor(1, 1, 1, 0.06)
    b.line:SetHeight(1)
    b.line:SetPoint("LEFT", b.count, "RIGHT", 10, 0)
    b.line:SetPoint("RIGHT", b.fold, "LEFT", -10, 0)
end

local function fillSec(b, d)
    b.label:SetText(Style.Upper and Style.Upper(d.text) or string.upper(d.text))
    Style.InkText(b.label, "pop")
    b.count:SetText(tostring(d.n))
    paint(b.count, Style.INK.VALUE)
    b.fold:SetText(Roster.Folded(d.id) and "+" or "-")
    paint(b.fold, Style.INK.LABEL)
end

-- ---------------------------------------------------------------------
-- Footer: Invite to guild, Guild Control
-- ---------------------------------------------------------------------

-- Invite to guild: off with the game's reason when the guild is full or you may
-- not invite (CommunitiesFrame UpdateCommunitiesButtons).
function Roster.InviteOff()
    if not ns.Data.Rights().invite then
        return ERR_CLUB_FINDER_ERROR_TYPE_NO_INVITE_PERMISSIONS or L["You can't invite to the guild."]
    end
    local club = ns.Data.Club()
    local info = club and club.id and call(C_Club, "GetClubInfo", club.id)
    local count = type(info) == "table" and type(info.memberCount) == "number" and not DUI.IsSecret(info.memberCount) and info.memberCount
    local cap = call(C_Club, "GetClubCapacity")
    if count and type(cap) == "number" and not DUI.IsSecret(cap) and count >= cap then
        return CLUB_INVITER_FAIL_GUILD_CAPACITY or L["The guild is full."]
    end
end

function Roster.Footer()
    local page = Roster.page
    if not page then return end
    local rights = ns.Data.Rights()
    local list = {}
    local why = Roster.InviteOff()
    if rights.invite or rights.officer or rights.leader then
        list[#list + 1] = { text = L["Invite to guild"], tone = "main", off = why ~= nil, onClick = ns.Menus.Invite,
            tip = function() if why then DUI.Tips.Text(why, Style.INK.BAD) end end }
    end
    local control
    if rights.leader or rights.officer then
        list[#list + 1] = { text = GUILD_CONTROL_BUTTON_TEXT or L["Guild Control"],
            tip = function()
                DUI.Tips.Text(L["Opens the game's own guild window, where Guild Control is."])
                if InCombatLockdown() then DUI.Tips.Text(L["Not in a fight."], Style.INK.BAD) end
            end }
        control = #list
    end
    page.footer:Set(list)
    page.footer.frame:SetShown(#list > 0)
    for i, b in ipairs(page.footer.buttons) do
        if i == control then
            ns.Window.Handing(b, ns.Clubs.LendOn(ns.Data.ClubId()))
        else
            ns.Window.Handing(b, nil)
        end
    end
    Roster.hasFooter = #list > 0
    -- Without a footer the list runs to the bottom; with a member's card open, the
    -- list and the footer end where the card starts.
    local side = ns.Window.side.roster and ns.Window.SIDE or 0
    page.table:Place(side, #list > 0 and Roster.FOOT or 12)
    local foot = page.footer.frame
    foot:ClearAllPoints()
    foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", Parts.EDGE, 12)
    foot:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -Parts.EDGE - side, 12)
end

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

function Roster.Render(keep)
    local page = Roster.page
    if not page then return end
    Roster.Footer()
    local rows = Roster.List()
    for _, d in ipairs(rows) do
        if d.kind == "member" then d.picked = d.r.id == Roster.state.picked end
    end
    page.table:SetRows(rows, keep)
    for i, d in ipairs(rows) do if d.picked then page.table:Pick(i) end end
    if ns.Card and ns.Card.Refresh then ns.Card.Refresh() end
    page.empty:SetShown(#rows == 0)
    if #rows == 0 then
        page.empty:SetText(ns.Data.Locked() and L["The roster updates again once chat is no longer locked down."] or L["No members yet."])
    end
end

function Roster.Fill() Roster.Render(false) end

function Roster.Build(page)
    Roster.page = page
    page.footer = Parts.Footer(page)
    page.table = Parts.Table(page, {
        head = Roster.COLS, top = Roster.TOP, bottom = Roster.FOOT,
        rowHeight = { member = Roster.ROW, sec = Roster.SEC },
        make = { member = makeMember, sec = makeSec },
        fill = { member = fillMember, sec = fillSec },
        onSort = function(id, desc) Roster.Sort(id, desc) end,
        onClick = function(b, d, _, button)
            if d.kind == "sec" then return Roster.Fold(d.id) end
            if button == "RightButton" then return ns.Menus.Member(d.r, b) end
            -- Shift-click puts the name in the chat box, as a chat name does.
            if IsModifiedClick and IsModifiedClick("CHATLINK") and d.r.name then
                if ChatFrameUtil and ChatFrameUtil.InsertLink then ChatFrameUtil.InsertLink(d.r.name) end
                return
            end
            Roster.Pick(d.r)
        end,
        onEnter = function(b, d) if d.kind == "member" then Roster.Tip(b, d.r) end end,
        onLeave = function(b) if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end,
    })
    page.empty = Style.Text(page, Style.SIZE.body, "CENTER")
    Style.InkText(page.empty, "LABEL")
    page.empty:SetPoint("CENTER", page.table.view, "CENTER", 0, 0)
    page.empty:Hide()
    if ns.Card and ns.Card.Build then ns.Card.Build(page) end
    return page
end

-- Win.AddPage's pieces: the controller's spots on this page.
function Roster.Pieces(page) return { page.table and page.table.head, page.table and page.table.view } end
