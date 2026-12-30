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
Roster.FACTION = 14
Roster.TOP = 12     -- the search box's top
Roster.TOOL_GAP = 8
Roster.SINCE_GAP = 10
Roster.SINCE_PAD = 8
Roster.MAKEUP_GAP = 8
Roster.HEAD_GAP = 8
Roster.TAG_GAP = 5
Roster.QUICK = 22   -- a row's Whisper and Invite buttons
Roster.NEAR = 5     -- "Near my level": this many levels either side
Roster.GONE = 720   -- "Away 30 days+": hours offline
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

Roster.state = { fold = {}, filter = "all" }

-- The chips: All, Online, My zone, Near my level, and for officers Away 30 days+.
Roster.FILTERS = { "all", "online", "zone", "level", "gone" }
Roster.FILTER_WORD = {
    all = ALL or L["All"], online = L["Online"], zone = L["My zone"], level = L["Near my level"], gone = L["Away 30 days+"],
}

-- Sort, filter and folds are kept in the module's settings, so they're the same
-- after a reload. Offline's fold is the game's CVar, kept by the game.
local function db() return ns.module and ns.module.db end
function Roster.Load()
    local d, st = db(), Roster.state
    if not d then return end
    st.sort, st.desc = d.sort, d.sortRev == true
    st.filter = d.filter or "all"
    st.fold = {}
    if type(d.fold) == "table" then for k, v in pairs(d.fold) do st.fold[k] = v end end
end
function Roster.Save()
    local d, st = db(), Roster.state
    if not d then return end
    d.sort, d.sortRev = st.sort, st.desc or nil
    d.filter = st.filter ~= "all" and st.filter or nil
    local fold
    for k, v in pairs(st.fold) do if v then fold = fold or {}; fold[k] = true end end
    d.fold = fold
end

-- Away 30 days+ is for those who look after the roster: officers and the leader.
function Roster.Officer()
    local rights = ns.Data.Rights()
    return rights.officer or rights.leader
end

function Roster.Filter()
    local f = Roster.state.filter or "all"
    if f == "gone" and not Roster.Officer() then return "all" end
    return f
end

-- The search, lower case, or nil. Off under chat lockdown.
function Roster.Query()
    local box = Roster.page and Roster.page.search
    if not box or ns.Data.Locked() then return nil end
    local q = strtrim and strtrim(box:GetText() or "") or (box:GetText() or "")
    if q == "" then return nil end
    return string.lower(q)
end

local function has(v, q) return type(v) == "string" and string.find(string.lower(v), q, 1, true) ~= nil end

-- Search reads the name, rank, zone, class and note.
function Roster.Matches(r, q)
    return has(r.name, q) or has(r.rank, q) or has(r.zone, q) or has(r.className, q) or has(r.note, q)
end

function Roster.Me()
    for _, r in ipairs(ns.Data.Members()) do if r.isSelf then return r end end
end

function Roster.Keep(r, filter, me)
    if filter == "online" then return r.online end
    if filter == "zone" then return r.online and me ~= nil and r.zone ~= nil and r.zone == me.zone end
    if filter == "level" then
        return me ~= nil and type(r.level) == "number" and type(me.level) == "number" and math.abs(r.level - me.level) <= Roster.NEAR
    end
    if filter == "gone" then return not r.online and type(r.lastOnline) == "number" and r.lastOnline >= Roster.GONE end
    return true
end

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
        Roster.Save()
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
    -- Under chat lockdown the search and chips wait: the list is the whole roster.
    local locked = ns.Data.Locked()
    local q = Roster.Query()
    local filter = locked and "all" or Roster.Filter()
    local me = Roster.Me()
    local on, off = {}, {}
    for _, r in ipairs(rows) do
        if Roster.Keep(r, filter, me) and (not q or Roster.Matches(r, q)) then
            if r.online then on[#on + 1] = r else off[#off + 1] = r end
        end
    end
    local out = {}
    local function section(id, label, list)
        if #list == 0 then return end
        out[#out + 1] = { kind = "sec", id = id, text = label, n = #list }
        -- A search shows what it found, folded or not.
        if Roster.Folded(id) and not q then return end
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
    Roster.Save()
    Roster.Render(true)
end

-- ---------------------------------------------------------------------
-- Hover and clicks
-- ---------------------------------------------------------------------

-- The game's hover card (CommunitiesMemberList OnEnter) in Daylight UI's tooltip,
-- always rather than only when a text is cut, with last online and the officer
-- note for those who may see it.
-- The member's faction when it isn't yours, as the game marks them (its member
-- list's faction button); nil for your own.
function Roster.OtherFaction(r)
    local group = r and r.faction and PLAYER_FACTION_GROUP and PLAYER_FACTION_GROUP[r.faction]
    if not group or group == UnitFactionGroup("player") then return nil end
    return group
end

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
    if Roster.OtherFaction(r) then
        local label = FACTION_LABELS and FACTION_LABELS[r.faction] or ""
        T.Gap()
        T.Text(string.format(COMMUNITIES_CROSS_FACTION_BUTTON_TOOLTIP_TITLE or L["%s Player"], label))
        T.Text(string.format(CROSS_FACTION_INVITE_TOOLTIP or L["This player is %s."], label))
    end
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

local function classIcon(tex, token, guid)
    tex:SetDesaturated(false)
    tex:SetVertexColor(1, 1, 1, 1)
    local file, l, r, t, b = Style.ClassIcon(token, guid)
    if file then
        tex:SetTexture(file)
        tex:SetTexCoord(l, r, t, b)
        return
    end
    -- No class art: a square in the class color.
    tex:SetTexture(Parts.WHITE)
    tex:SetTexCoord(0, 1, 0, 1)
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
    b.faction = b:CreateTexture(nil, "ARTWORK")
    b.faction:SetSize(Roster.FACTION, Roster.FACTION)
    b.level = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.zone = Style.Text(b, Style.SIZE.body, "LEFT")
    b.zone:SetWordWrap(false)
    b.rank = Style.Text(b, Style.SIZE.small, "LEFT")
    b.rank:SetWordWrap(false)
    b.note = Style.Text(b, Style.SIZE.small, "LEFT")
    b.note:SetWordWrap(false)
    -- After the name: "YOU" on your own row, "+N levels" since you last looked.
    b.you = Style.Text(b, Style.SIZE.tiny, "LEFT")
    b.you:SetText(Style.Upper and Style.Upper(L["You"]) or string.upper(L["You"]))
    b.up = Style.Text(b, Style.SIZE.tiny, "LEFT")
    Roster.MakeQuick(b)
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
    classIcon(b.class, r.class, r.guid)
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
    local other = Roster.OtherFaction(r)
    local up = Roster.LevelsUp(r)
    b.you:SetShown(r.isSelf == true)
    Style.InkText(b.you, "pop")
    b.up:SetShown(up ~= nil)
    if up then
        b.up:SetText(up == 1 and L["+1 level"] or string.format(L["+%d levels"], up))
        paint(b.up, ink.GOOD)
    end
    local function wide(fs) return fs:IsShown() and ((fs:GetStringWidth() or 0) + Roster.TAG_GAP) or 0 end
    local room = cols.name.w - Roster.DOT - 6 - (crown and Roster.CROWN + 4 or 0) - (other and Roster.FACTION + 4 or 0)
        - wide(b.you) - wide(b.up)
    b.name:SetWidth(math.max(1, math.min(room, (b.name:GetUnboundedStringWidth() or room) + 1)))
    b.crown:SetShown(crown)
    local last = b.name
    if crown then
        b.crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
        b.crown:ClearAllPoints()
        b.crown:SetPoint("LEFT", b.name, "RIGHT", 4, 0)
        last = b.crown
    end
    b.faction:SetShown(other ~= nil)
    if other then
        b.faction:SetAtlas(other == "Horde" and "communities-icon-faction-horde" or "communities-icon-faction-alliance")
        b.faction:ClearAllPoints()
        b.faction:SetPoint("LEFT", last, "RIGHT", 4, 0)
        last = b.faction
    end
    for _, tag in ipairs({ b.you, b.up }) do
        if tag:IsShown() then
            tag:ClearAllPoints()
            tag:SetPoint("LEFT", last, "RIGHT", Roster.TAG_GAP, 0)
            last = tag
        end
    end
    -- Rows are reused: the quick buttons go when the row now shows someone else.
    if b.quick:IsShown() and not Roster.Reachable(r) then Roster.Quick(b, false, true) end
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

-- Whisper and Invite at the hovered row's right end, for someone in the game
-- itself: not you, not offline, not on the phone app or chatting from outside.
function Roster.Reachable(r) return ns.Menus.Reachable(r) and not r.remote end

local function social() return DUI.Social and DUI.Social.Data end

function Roster.MakeQuick(b)
    local q = CreateFrame("Frame", nil, b)
    q:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    q:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    q:SetWidth(2 * Roster.QUICK + 2 + 26)
    q:SetFrameLevel(b:GetFrameLevel() + 2)
    -- A fade from the row into the window's color, so the note under the buttons
    -- doesn't show through them.
    q.back = q:CreateTexture(nil, "BACKGROUND")
    q.back:SetAllPoints(q)
    q.back:SetTexture(Parts.WHITE)
    local c = Style.BACKGROUND
    Style.Gradient(q.back, "HORIZONTAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], 1)
    local function leave()
        if not b:IsMouseOver() then Roster.Quick(b, false) end
    end
    b.inviteBtn = W().IconButton(q, "ui-plus.png", function() return L["Invite to group"] end, function()
        local d = b.data
        if d and d.r then ns.Menus.InviteMember(d.r) end
    end, Roster.QUICK)
    b.inviteBtn:SetPoint("RIGHT", q, "RIGHT", -4, 0)
    b.whisperBtn = W().IconButton(q, "ui-chat.png", function() return WHISPER or L["Whisper"] end, function()
        local d, S = b.data, social()
        if S and d and d.r and d.r.name then S.Whisper(d.r.name) end
    end, Roster.QUICK)
    b.whisperBtn:SetPoint("RIGHT", b.inviteBtn, "LEFT", -2, 0)
    for _, btn in ipairs({ b.inviteBtn, b.whisperBtn }) do btn:HookScript("OnLeave", leave) end
    q:Hide()
    b.quick = q
    b:HookScript("OnEnter", function(self)
        local d = self.data
        if d and d.kind == "member" and Roster.Reachable(d.r) then Roster.Quick(self, true) end
    end)
    b:HookScript("OnLeave", leave)
end

-- Shown or hidden, easing FAST.
function Roster.Quick(b, on, now)
    local q = b.quick
    if not q or (q:IsShown() and q.goal == on) or (not q:IsShown() and not on) then return end
    q.goal = on
    local M = DUI.Motion
    if on then q:SetAlpha(0); q:Show() end
    if now or not M then
        q:SetAlpha(1)
        q:SetShown(on)
        return
    end
    M.Tween(q, on and 0 or 1, on and 1 or 0, M.FAST, function(a) q:SetAlpha(a) end,
        function() if not q.goal then q:Hide() end end)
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
-- Since you last looked
-- ---------------------------------------------------------------------

-- The roster as it was when the window last closed, per character:
-- { guild = name, at = time, m = { [name] = { rank order, level } } }. Written only
-- outside chat lockdown, from plain names.
local function seenTable()
    local C = DUI.DB.Character and DUI.DB.Character()
    return C
end

function Roster.Seen()
    local C, club = seenTable(), ns.Data.Club()
    local s = C and C.guildSeen
    if type(s) ~= "table" or type(s.m) ~= "table" or not club or s.guild ~= club.name then return nil end
    return s
end

function Roster.Remember()
    local C, club = seenTable(), ns.Data.Club()
    if not (C and club and ns.Data.Ready()) or ns.Data.Locked() then return end
    local list = ns.Data.Members()
    if #list == 0 then return end
    local m = {}
    for _, r in ipairs(list) do
        if type(r.name) == "string" then m[r.name] = { r.rankOrder, r.level } end
    end
    C.guildSeen = { guild = club.name, at = time and time() or 0, m = m }
end

-- How many levels a member gained since then, or nil.
function Roster.LevelsUp(r)
    local s = Roster.Seen()
    local was = s and r.name and s.m[r.name]
    if not (was and type(was[2]) == "number" and type(r.level) == "number") then return nil end
    local n = r.level - was[2]
    return n > 0 and n or nil
end

-- Who joined, left, was promoted (a lower rank order) or leveled up.
function Roster.Changes()
    local s = Roster.Seen()
    if not s or ns.Data.Locked() then return nil end
    local out = { joined = {}, left = {}, promoted = {}, up = {} }
    local now = {}
    for _, r in ipairs(ns.Data.Members()) do
        if type(r.name) == "string" then
            now[r.name] = true
            local was = s.m[r.name]
            if not was then out.joined[#out.joined + 1] = r.name
            else
                if type(was[1]) == "number" and type(r.rankOrder) == "number" and r.rankOrder < was[1] then
                    out.promoted[#out.promoted + 1] = r.name
                end
                if Roster.LevelsUp(r) then out.up[#out.up + 1] = r.name end
            end
        end
    end
    for name in pairs(s.m) do if not now[name] then out.left[#out.left + 1] = name end end
    table.sort(out.left)
    if #out.joined + #out.left + #out.promoted + #out.up == 0 then return nil end
    return out
end

Roster.SINCE = {
    { "joined", "%s joined", "GOOD" }, { "up", "%s leveled up" }, { "promoted", "%s promoted" }, { "left", "%s left@@guild", "BAD" },
}

local function makeSince(page)
    local f = CreateFrame("Frame", nil, page)
    f.back = f:CreateTexture(nil, "BACKGROUND")
    f.back:SetAllPoints(f)
    f.back:SetTexture(Parts.WHITE)
    f.text = Style.Text(f, Style.SIZE.small, "LEFT")
    f.text:SetPoint("LEFT", f, "LEFT", 10, 0)
    f.text:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        local c = self.changes
        if not (c and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        local T = DUI.Tips
        T.Clear()
        T.Title(L["Since you last looked"])
        for _, kind in ipairs(Roster.SINCE) do
            local names = c[kind[1]]
            if #names > 0 then T.Line(string.format(L[kind[2]], #names), table.concat(names, ", ")) end
        end
        T.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function(self) if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    f:Hide()
    return f
end

function Roster.PaintSince()
    local f = Roster.page and Roster.page.since
    if not f then return end
    local c = Roster.Changes()
    f.changes = c
    f:SetShown(c ~= nil)
    if not c then return end
    -- The accent as a soft wash, stronger at the left.
    local lo, hi = Style.AccentPair()
    if not lo then local r, g, b = Style.Accent(); lo, hi = { r, g, b }, { r, g, b } end
    Style.Gradient(f.back, "HORIZONTAL", lo[1], lo[2], lo[3], 0.14, hi[1], hi[2], hi[3], 0.05)
    local parts = { L["Since you last looked"] }
    for _, kind in ipairs(Roster.SINCE) do
        local n = #c[kind[1]]
        if n > 0 then
            local color = kind[3] and Style.INK[kind[3]] or { Style.Pop() }
            parts[#parts + 1] = string.format(L[kind[2]], Parts.Hex(color) .. n .. "|r")
        end
    end
    f.text:SetText(table.concat(parts, "   "))
    Style.InkText(f.text, "LABEL")
    f:SetHeight(math.floor((f.text:GetStringHeight() or 12) + 2 * Roster.SINCE_PAD + 0.5))
end

-- ---------------------------------------------------------------------
-- The class makeup of who's online
-- ---------------------------------------------------------------------

-- One part per class online (the phone app doesn't count, as the header's count),
-- most first, then in the game's class order. Off under chat lockdown.
function Roster.Makeup()
    if ns.Data.Locked() then return {} end
    local counts, names = {}, {}
    for _, r in ipairs(ns.Data.Members()) do
        if r.online and r.presence ~= "mobile" and type(r.class) == "string" then
            counts[r.class] = (counts[r.class] or 0) + 1
            names[r.class] = r.className or r.class
        end
    end
    local order = {}
    for i, token in ipairs(CLASS_SORT_ORDER or {}) do order[token] = i end
    local list = {}
    for token, n in pairs(counts) do
        local lo, hi = DUI.Gradients.RGB(token)
        list[#list + 1] = { key = token, n = n, lo = lo, hi = hi, label = names[token] }
    end
    table.sort(list, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        local x, y = order[a.key] or 99, order[b.key] or 99
        if x ~= y then return x < y end
        return a.key < b.key
    end)
    return list
end

function Roster.MakeupTip(owner, part)
    local T = DUI.Tips
    T.Clear()
    T.Title(L["Online by class"])
    local bar = Roster.page and Roster.page.makeup
    for _, d in ipairs(bar and bar.Parts() or {}) do
        local cr, cg, cb = Style.ClassTextColor(d.key)
        local lit = d == part
        T.Line(Parts.Hex({ cr, cg, cb }) .. (d.label or d.key) .. "|r", tostring(d.n), lit and { Style.Pop() } or Style.INK.LABEL)
    end
    T.Flush(GameTooltip)
    GameTooltip:Show()
end

-- ---------------------------------------------------------------------
-- The tools over the list: search, invite, chips, since, makeup
-- ---------------------------------------------------------------------

local function makeTools(page)
    page.search = W().Input(page, { search = true, hint = L["Search the guild..."], maxLetters = 64,
        onChange = function() Roster.Render(false) end })
    page.add = W().IconButton(page, "ui-plus.png", function()
        return L["Invite to guild"], Roster.InviteOff()
    end, nil, W().INPUT_H)
    page.chips = { list = {}, byId = {} }
    for _, id in ipairs(Roster.FILTERS) do
        local b = W().Chip(page, Roster.FILTER_WORD[id])
        b.id = id
        b.FitWidth()
        b:SetScript("OnClick", function(self)
            if ns.Data.Locked() then return end
            Roster.state.filter = self.id
            Roster.Save()
            Roster.Render(false)
        end)
        page.chips.list[#page.chips.list + 1] = b
        page.chips.byId[id] = b
    end
    page.since = makeSince(page)
    page.makeup = W().SegmentBar(page, W().BAR_H, { tip = Roster.MakeupTip })
end

-- Lays the tools out and returns where the column head starts.
function Roster.Tools(side)
    local page = Roster.page
    local E, right = Parts.EDGE, -Parts.EDGE - (side or 0)
    local locked = ns.Data.Locked()
    local rights = ns.Data.Rights()
    local inviter = rights.invite or rights.officer or rights.leader
    page.add:SetShown(inviter and true or false)
    page.add.SetOff(Roster.InviteOff() ~= nil)
    -- Invite opens the game's own name box (Menus.InviteHand).
    if Roster.InviteOff() == nil then ns.Menus.InviteHand(page.add) else ns.Window.Handing(page.add, nil) end
    page.add:ClearAllPoints()
    page.add:SetPoint("TOPRIGHT", page, "TOPRIGHT", right, -Roster.TOP)
    page.search:ClearAllPoints()
    page.search:SetPoint("TOPLEFT", page, "TOPLEFT", E, -Roster.TOP)
    page.search:SetPoint("TOPRIGHT", inviter and page.add or page, inviter and "TOPLEFT" or "TOPRIGHT", inviter and -6 or right, inviter and 0 or -Roster.TOP)
    if page.search.off ~= (locked or nil) then page.search.SetOff(locked) end
    local y = Roster.TOP + W().INPUT_H + Roster.TOOL_GAP
    local x = E
    local filter = Roster.Filter()
    for _, b in ipairs(page.chips.list) do
        local shown = b.id ~= "gone" or Roster.Officer()
        b:SetShown(shown and true or false)
        if shown then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", page, "TOPLEFT", x, -y)
            x = x + b:GetWidth() + W().CHIP_GAP
            if (b.on == true) ~= (b.id == filter) then b.SetOn(b.id == filter) end
            b:SetAlpha(locked and 0.5 or 1)
        end
    end
    y = y + W().CHIP_HEIGHT + 4
    Roster.PaintSince()
    local since = page.since
    if since:IsShown() then
        y = y + Roster.SINCE_GAP
        since:ClearAllPoints()
        since:SetPoint("TOPLEFT", page, "TOPLEFT", E, -y)
        since:SetPoint("TOPRIGHT", page, "TOPRIGHT", right, -y)
        y = y + since:GetHeight()
    end
    local parts = Roster.Makeup()
    page.makeup:SetShown(#parts > 0)
    if #parts > 0 then
        y = y + Roster.MAKEUP_GAP
        page.makeup:ClearAllPoints()
        page.makeup:SetPoint("TOPLEFT", page, "TOPLEFT", E, -y)
        page.makeup:SetPoint("TOPRIGHT", page, "TOPRIGHT", right, -y)
        local sig = {}
        for _, d in ipairs(parts) do sig[#sig + 1] = d.key .. d.n end
        sig = table.concat(sig, ",")
        if page.makeup.sig ~= sig then
            page.makeup.sig = sig
            page.makeup.Set(parts)
        end
        y = y + W().BAR_H
    end
    return y + Roster.HEAD_GAP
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
    local invite
    local why = Roster.InviteOff()
    if rights.invite or rights.officer or rights.leader then
        -- Off in a fight: the game's window, whose box invites, can't be shown then.
        list[#list + 1] = { text = L["Invite to guild"], tone = "main", off = why ~= nil or InCombatLockdown(),
            tip = function()
                if why then DUI.Tips.Text(why, Style.INK.BAD)
                elseif InCombatLockdown() then DUI.Tips.Text(L["Not in a fight."], Style.INK.BAD) end
            end }
        invite = #list
    end
    local control
    if rights.leader or rights.officer then
        -- Off in a fight: the game's window can't be shown then.
        list[#list + 1] = { text = GUILD_CONTROL_BUTTON_TEXT or L["Guild Control"], off = InCombatLockdown(),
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
        elseif i == invite and not why then
            ns.Menus.InviteHand(b)
        else
            ns.Window.Handing(b, nil)
        end
    end
    Roster.hasFooter = #list > 0
    -- Without a footer the list runs to the bottom; with a member's card open, the
    -- list and the footer end where the card starts.
    local side = ns.Window.side.roster and ns.Window.SIDE or 0
    page.table.opts.top = Roster.Tools(side)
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
        local filtered = Roster.Query() or Roster.Filter() ~= "all"
        page.empty:SetText(ns.Data.Locked() and L["The roster updates again once chat is no longer locked down."]
            or filtered and L["No members match."]
            or not ns.Data.MembersReady() and L["Loading members..."] or L["No members yet."])
    end
end

function Roster.Fill() Roster.Render(false) end

function Roster.Build(page)
    Roster.page = page
    Roster.Load()
    makeTools(page)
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
            -- Shift-click puts the name in the chat box, as a chat name does
            -- (Daylight UI's chat box when its Chat module is on).
            if IsModifiedClick and IsModifiedClick("CHATLINK") and d.r.name then
                DUI.InsertLink(d.r.name)
                return
            end
            Roster.Pick(d.r)
        end,
        padMore = function(d)
            if d.kind == "member" then return function(b) ns.Menus.Member(d.r, b) end end
        end,
        onEnter = function(b, d) if d.kind == "member" then Roster.Tip(b, d.r) end end,
        onLeave = function(b) if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end,
    })
    page.empty = Style.Text(page, Style.SIZE.body, "CENTER")
    Style.InkText(page.empty, "LABEL")
    page.empty:SetPoint("CENTER", page.table.view, "CENTER", 0, 0)
    page.empty:Hide()
    if ns.Card and ns.Card.Build then ns.Card.Build(page) end
    -- Guild Control goes off and on with the fight.
    local foot = function() if page:IsVisible() then Roster.Footer() end end
    DUI.RegisterEvent("PLAYER_REGEN_DISABLED", foot)
    DUI.RegisterEvent("PLAYER_REGEN_ENABLED", foot)
    -- The roster as it is now becomes "last looked" when the window closes.
    DUI.On("GuildClosed", Roster.Remember)
    return page
end

-- Win.AddPage's pieces: the controller's spots on this page.
function Roster.Pieces(page) return { page.table and page.table.head, page.table and page.table.view } end
