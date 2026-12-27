-- The Find a group pages of retail's group finder: one per category the server offers.
-- The search box and the filters on top, the groups found under them, and at the right
-- either the filters (Filter.lua) or the card of the group picked (Apply.lua).

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Win = DUI.Win
local Parts = Win.Parts
local Retail = ns.Retail
local Data, Queue, Groups, Filter, Search, Apply, Post = Retail.Data, Retail.Queue, Retail.Groups, Retail.Filter, Retail.Search, Retail.SignUp, Retail.Post
local ask, plain = ns.Data.Ask, ns.Data.Plain

-- view: the search each category was left on · picked: the group in the card
local Find = { views = {}, rows = {} }
Retail.Find = Find

local TOP, LINE, HEAD, HINT = 12, 30, 26, 38
local ROW, ART, PLACES, ACTION, RATING = 53, 38, 137, 92, 52

local function hex(r, g, b) return string.format("|cff%02x%02x%02x", r * 255, g * 255, b * 255) end
Find.Hex = hex

-- Pictures --------------------------------------------------------------------------

-- A dungeon's or raid's picture by its map: a key's own icon, else the adventure
-- guide's. The guide's buttons only fill part of their file, twice as wide as high.
local keys, guide = nil, {}
local function keyOf(map)
    if not keys then
        local C = C_ChallengeMode
        local list = C and C.GetMapTable and C.GetMapTable() or {}
        if #list == 0 then return nil end
        keys = {}
        for _, id in ipairs(list) do
            local _, _, _, icon, _, m = C.GetMapUIInfo(id)
            if m then keys[m] = { id = id, icon = icon } end
        end
    end
    return keys[map]
end
local function keyIcon(map) local k = keyOf(map); return k and k.icon end
local function guideArt(map)
    if guide[map] == nil then
        local E = C_EncounterJournal
        local id = E and E.GetInstanceForGameMap and E.GetInstanceForGameMap(map)
        local art = id and type(EJ_GetInstanceInfo) == "function" and select(4, EJ_GetInstanceInfo(id))
        guide[map] = art and { art = art, id = id } or false
    end
    return guide[map] or nil
end

local function crop(tex, file, l, r, t, b)
    tex:SetTexture(file)
    tex:SetTexCoord(l, r, t, b)
end
function Find.Square(tex, info, category)
    local map = info and info.mapID or 0
    local icon = map > 0 and keyIcon(map)
    if icon then return crop(tex, icon, 0.08, 0.92, 0.08, 0.92) end
    local art = map > 0 and guideArt(map)
    if art then return crop(tex, art.art, 0.155, 0.528, 0, 0.742) end
    crop(tex, Data.FindIcon(category or info and info.categoryID), 0.08, 0.92, 0.08, 0.92)
end

-- The picture of a group of activities (a dungeon in the filters).
function Retail.Picture(tex, group)
    local id = (ask("GetAvailableActivities", Data.DUNGEONS, group) or {})[1]
    Find.Square(tex, Groups.Activity(id), Data.DUNGEONS)
end

-- The level of your best key there this season, or nil.
function Find.BestKey(group)
    local info = Groups.Activity((ask("GetAvailableActivities", Data.DUNGEONS, group) or {})[1])
    local key = info and keyOf(info.mapID or 0)
    local best = key and Retail.Keys.Best(key.id)
    return best and best.level or nil
end

-- For the card: the wide picture and its part, or nil.
function Find.Cover(info)
    local art = info and (info.mapID or 0) > 0 and guideArt(info.mapID)
    if art then return art.art, { 0, 0.684, 0.14, 0.6 } end
end

-- How many bosses a raid has, or nil.
function Find.Bosses(info)
    local art = info and (info.mapID or 0) > 0 and guideArt(info.mapID)
    if not art or type(EJ_GetEncounterInfoByIndex) ~= "function" then return nil end
    if not art.bosses then
        local n = 0
        while n < 30 and EJ_GetEncounterInfoByIndex(n + 1, art.id) do n = n + 1 end
        art.bosses = n
    end
    return art.bosses > 0 and art.bosses or nil
end

-- A row -------------------------------------------------------------------------------

-- Who is in a group and which places are open, for a row or a card.
function Find.MakePlaces(b)
    local p = CreateFrame("Frame", nil, b)
    p:SetSize(PLACES, 28)
    p.spots, p.counts = {}, {}
    for i = 1, 5 do
        local s = CreateFrame("Frame", nil, p)
        s:SetSize(25, 25)
        s:SetPoint("LEFT", p, "LEFT", (i - 1) * 28, 0)
        s.class = s:CreateTexture(nil, "ARTWORK")
        s.class:SetAllPoints(s)
        s.open = W.Role(s, 18)
        s.open:SetPoint("CENTER", s, "CENTER", 0, 0)
        s.any = W.Icon(s, "ui-ring.png", 16, Style.INK.OFF)
        s.any:SetPoint("CENTER", s, "CENTER", 0, 0)
        s.role = W.Role(s, 14)
        s.role:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", 3, -3)
        s.role:SetFrameLevel(s:GetFrameLevel() + 2)
        s.left = W.Icon(s, "ui-leave.png", 11, Style.INK.BAD, "OVERLAY")
        s.left:SetPoint("TOPRIGHT", s, "TOPRIGHT", 3, 3)
        p.spots[i] = s
    end
    for i, role in ipairs(Queue.ROLES) do
        local c = CreateFrame("Frame", nil, p)
        c:SetSize(40, 18)
        c:SetPoint("LEFT", p, "LEFT", (i - 1) * 46, 0)
        c.icon = W.Role(c, 18)
        c.icon:SetPoint("LEFT", c, "LEFT", 0, 0)
        c.icon.Set(role)
        c.n = Style.Text(c, Style.SIZE.body, "LEFT")
        c.n:SetPoint("LEFT", c.icon, "RIGHT", 5, 0)
        Style.InkText(c.n, "VALUE")
        p.counts[role] = c
    end
    p.people = W.Icon(p, "ui-friend.png", 14, Style.INK.LABEL)
    p.people:SetPoint("LEFT", p, "LEFT", 0, 0)
    p.n = Style.Text(p, Style.SIZE.body, "LEFT")
    p.n:SetPoint("LEFT", p.people, "RIGHT", 6, 0)
    Style.InkText(p.n, "VALUE")
    return p
end

local function sorted(t)
    local out = {}
    for k in pairs(t) do out[#out + 1] = k end
    table.sort(out)
    return out
end

-- Who is in and which places are open, five at most: { class, role, left, open }.
local crowd = setmetatable({}, { __index = function(t, n)
    local list = {}
    for i = 1, n do list[i] = true end
    t[n] = list
    return list
end })
function Find.Places(g)
    local out, c = {}, g.counts
    local size = g.info and g.info.maxNumPlayers or 0
    local _, open, free = ns.Data.Places({ counts = c, size = size, members = crowd[g.numMembers or 0] })
    local by, gone = c.classesByRole or {}, {}
    for class, n in pairs(c.leaversByClass or {}) do gone[class] = n end
    -- Your own group: the client only says how many of each role left a key early.
    local byRole = {}
    for role, n in pairs(c.leaversByRole or {}) do byRole[role] = n end
    for _, role in ipairs({ "TANK", "HEALER", "DAMAGER", "NOROLE" }) do
        for _, class in ipairs(sorted(by[role] or {})) do
            for _ = 1, by[role][class] or 0 do
                local left = (gone[class] or 0) > 0
                if left then gone[class] = gone[class] - 1
                elseif (byRole[role] or 0) > 0 then left, byRole[role] = true, byRole[role] - 1 end
                out[#out + 1] = { class = class, role = role ~= "NOROLE" and role or nil, left = left }
            end
        end
        for _ = 1, open[role] or 0 do out[#out + 1] = { open = role } end
    end
    for _ = 1, free do out[#out + 1] = { open = "any" } end
    return out
end

function Find.FillPlaces(p, g)
    local T = Enum.LFGListDisplayType
    local kind = g.info and g.info.displayType
    local each = kind == T.RoleEnumerate or kind == T.ClassEnumerate
    local places = each and Find.Places(g) or {}
    if #places > 5 then each, places, kind = false, {}, T.RoleCount end
    for i, s in ipairs(p.spots) do
        local d = places[i]
        s:SetShown(d ~= nil)
        if d then
            s.class:SetShown(d.class ~= nil)
            if d.class then
                local file, l, r, t, b = Style.ClassIcon(d.class)
                s.class:SetTexture(file)
                s.class:SetTexCoord(l or 0, r or 1, t or 0, b or 1)
            end
            s.role.Set(kind == T.RoleEnumerate and d.role or nil)
            s.open.Set(d.open ~= "any" and d.open or nil, true)
            s.any:SetShown(d.open == "any")
            s.left:SetShown(d.left == true)
        end
    end
    for role, c in pairs(p.counts) do
        c:SetShown(kind == T.RoleCount)
        c.n:SetText(tostring(g.counts[role] or 0))
    end
    local count = kind == T.PlayerCount
    p.people:SetShown(count)
    p.n:SetShown(count)
    local size = g.info and g.info.maxNumPlayers or 0
    p.n:SetText(size > 0 and (g.numMembers or 0) .. " / " .. size or tostring(g.numMembers or 0))
end

local function make(b)
    b.wash = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.wash:SetTexture(Parts.WHITE)
    b.wash:SetAllPoints(b)
    b.wash:Hide()
    b.pickEdge = b:CreateTexture(nil, "BORDER", nil, 1)
    b.pickEdge:SetTexture(Parts.WHITE)
    b.pickEdge:SetWidth(3)
    b.pickEdge:SetPoint("TOPLEFT", b.pick, "TOPLEFT", 0, 0)
    b.pickEdge:SetPoint("BOTTOMLEFT", b.pick, "BOTTOMLEFT", 0, 0)
    b.pickEdge:Hide()
    Parts.ItemIcon(b, ART)
    b.edge:SetPoint("LEFT", b, "LEFT", 9, 0)
    Parts.FitItemIcon(b)

    b.go = W.Button(b, SIGN_UP or L["Sign up"], 24)
    b.go.FitWidth(56)
    b.go:SetPoint("CENTER", b, "RIGHT", -8 - ACTION / 2, 0)
    b.go:SetScript("OnClick", function() if b.data then Find.Quick(b.data) end end)
    b.stop = W.Close(b, function() if b.data then Groups.Cancel(b.data.g) end end, 18, 9)
    b.stop:SetMotionScriptsWhileDisabled(true)
    b.stop:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.stop:HookScript("OnEnter", function(self) if self.why then W.Tooltip(self, L["Cancel your sign-up"], self.why) end end)
    b.stop:HookScript("OnLeave", function() W.HideTooltip() end)
    b.state = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.state:SetWordWrap(false)
    b.state:SetWidth(ACTION)

    b.places = Find.MakePlaces(b)
    b.places:SetPoint("RIGHT", b, "RIGHT", -8 - ACTION - 12, 0)
    b.rating = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.rating:SetPoint("RIGHT", b.places, "LEFT", -11, 0)
    b.rating:SetWidth(RATING)

    b.name = Style.Text(b, Style.SIZE.head, "LEFT")
    b.name:SetWordWrap(false)
    b.note = Style.Text(b, Style.SIZE.body, "LEFT")
    b.note:SetWordWrap(false)
    Style.InkText(b.note, "LABEL")
    b.show = W.Link(b)
    b.show.SetLabel(CENSORED_LFG_GROUP_SHOW or L["Show"])
    b.show:SetScript("OnClick", function() if b.data then Find.Reveal(b.data.g) end end)
    b.sub = Style.Text(b, Style.SIZE.small, "LEFT")
    b.sub:SetWordWrap(false)
    Style.InkText(b.sub, "LABEL")
    local rule = Parts.Rule(b)
    rule:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
end

local function ink(role, text) return Parts.Hex(Style.INK[role]) .. text .. "|r" end

-- The second line: what, who leads, how, and what you would want to know first.
local function subLine(g, fits)
    -- A key group's difficulty is in its title and rating: the dungeon's name is enough.
    local key = g.info and g.info.isMythicPlusActivity == true and C_LFGList.GetActivityGroupInfo(g.info.groupFinderActivityGroupID)
    local out = { ink("VALUE", key or Groups.Place(g)) }
    local function add(text) out[#out + 1] = text end
    if g.leaderName then
        -- In a dungeon list the region says enough of the realm; hovering names it.
        local region = g.info and g.info.categoryID == Data.DUNGEONS and Filter.Region(g)
        local name = region and type(Ambiguate) == "function" and Ambiguate(g.leaderName, "short") or g.leaderName
        add(hex(Style.ClassTextColor(g.leaderClass)) .. name .. "|r" .. (region and " " .. ink("LABEL", region) or ""))
    end
    if g.isDelisted then add(ink("BAD", L["No longer listed"])) return table.concat(out, "  ·  ") end
    if not fits then add(ink("DAMAGE", L["No longer fits your filters"])) return table.concat(out, "  ·  ") end
    local style = ns.Data.PlaystyleWord(g.generalPlaystyle)
    if style then
        local c = ns.Data.PlaystyleInk(g.generalPlaystyle)
        add(c and Parts.Hex(c) .. style .. "|r" or style)
    end
    local friends, guild = Groups.Friends(g)
    if friends > 0 then add((FRIENDS_BNET_NAME_COLOR_CODE or Parts.Hex(Style.INK.VALUE)) .. L["Friend in group"] .. "|r")
    end
    if guild > 0 then add(ink("GOOD", L["Guild member in group"])) end
    if g.newPlayerFriendly then add(ink("GOOD", L["New player friendly"])) end
    local voice = Apply.Voice(g)
    if voice then add(voice) end
    if g.age then add(ns.Rows.Age(g.age + GetTime() - g.read)) end
    return table.concat(out, "  ·  ")
end

-- The state's words with its clock.
function Find.StateText(s)
    if s.ends then return s.text .. "  " .. ink("VALUE", DUI.FormatClock(math.max(0, s.ends - GetTime()))) end
    return s.text
end

local function fillAction(b, g, s)
    s = s or Groups.State(g)
    local mine = g.hasSelf == true
    local text = mine and L["Your group"] or (s.on or s.declined) and Find.StateText(s) or nil
    b.go:SetShown(text == nil and not g.isDelisted)
    -- Dimmed when it can't be, but it still takes the click: the card says why.
    b.go:SetAlpha(b.data.page.blocked and 0.5 or 1)
    b.stop:SetShown(s.cancel == true and not mine)
    b.stop.why = not Groups.Leads() and LFG_LIST_APP_UNEMPOWERED or nil
    b.stop:SetAlpha(b.stop.why and 0.4 or 1)
    b.stop:SetEnabled(b.stop.why == nil)
    b.state:SetText(text or "")
    Style.InkText(b.state, mine and "LABEL" or s.ink or "LABEL")
    b.state:ClearAllPoints()
    b.state:SetPoint("RIGHT", b, "RIGHT", s.cancel and not mine and -28 or -8, 0)
end

-- The title keeps its own width so the note can follow it, unless it would run over.
local function layName(b, g, rated)
    -- Both ends hang from the row's middle line: hung from the rating, a text would get
    -- two different heights at once and leave its column.
    local right = -(8 + ACTION + 12 + PLACES + (rated and 11 + RATING or 0) + 8)
    b.name:ClearAllPoints()
    b.name:SetPoint("BOTTOMLEFT", b.edge, "RIGHT", 10, 1)
    b.name:SetWidth(0)
    local w = b.name:GetStringWidth()
    local room = b:GetWidth() - 57 + right
    local fits = not DUI.IsSecret(w) and type(w) == "number" and w < room - 40
    if not fits then b.name:SetPoint("BOTTOMRIGHT", b, "RIGHT", right, 1) end
    b.note:SetShown(fits and not g.censored and ns.Setting("showNotes") ~= false)
    b.note:ClearAllPoints()
    b.note:SetPoint("BOTTOMLEFT", b.name, "BOTTOMRIGHT", 8, 1)
    b.note:SetPoint("BOTTOMRIGHT", b, "RIGHT", right, 2)
    b.show:SetShown(g.censored == true)
    b.show:ClearAllPoints()
    b.show:SetPoint("LEFT", b.name, "RIGHT", 8, 0)
    b.sub:ClearAllPoints()
    b.sub:SetPoint("TOPLEFT", b.edge, "RIGHT", 10, -3)
    b.sub:SetPoint("TOPRIGHT", b, "RIGHT", right, -3)
end

local function fill(b, d)
    local g, page = d.g, d.page
    local s = Groups.State(g)
    local fits = page.filter == nil or Filter.Fits(page.filter, g)
    Find.Square(b.icon, g.info, page.at and page.at.category)
    local gone = g.isDelisted or s.over
    b.icon:SetDesaturated(gone == true)
    DUI.Palette.Paint(b.edge, "SetVertexColor", Style.BAND, 1)
    Groups.Say(b.name, g.censored and (CENSORED_LFG_GROUP_NAME or L["Group name hidden"]) or g.title)
    local friends, guild = Groups.Friends(g)
    local friend = friends + guild > 0 and BATTLENET_FONT_COLOR
    if g.censored or s.declined then Style.InkText(b.name, "BAD")
    elseif gone then Style.InkText(b.name, "OFF")
    elseif friend then b.name:SetTextColor(friend.r, friend.g, friend.b)
    else Style.InkText(b.name, "VALUE") end
    Groups.Say(b.note, g.note)
    b.name:SetWordWrap(false)
    b.note:SetWordWrap(false)
    Style.InkText(b.note, "LABEL")
    local info = g.info
    local rated = info ~= nil and info.isMythicPlusActivity == true and (g.leaderOverallDungeonScore or 0) > 0
    b.rating:SetShown(rated)
    if rated then
        local c = C_ChallengeMode.GetDungeonScoreRarityColor(g.leaderOverallDungeonScore)
        b.rating:SetText(tostring(g.leaderOverallDungeonScore))
        if c then b.rating:SetTextColor(c.r, c.g, c.b) else Style.InkText(b.rating, "VALUE") end
    end
    layName(b, g, rated)
    b.sub:SetText(subLine(g, fits))
    Find.FillPlaces(b.places, g)
    b.places:SetAlpha(gone and 0.5 or 1)
    fillAction(b, g, s)
    b.wash:SetShown(not fits)
    if not fits then DUI.Palette.Paint(b.wash, "SetVertexColor", Style.INK.DAMAGE, 0.08) end
end

-- What a click does ---------------------------------------------------------------------

function Find.Reveal(g)
    ask("RevealCensoredSearchResult", g.id)
    Find.Touch(g.id)
end

function Find.Pick(page, d)
    page.side = "card"
    page.card.Pick(d and d.g or nil)
    Find.Fill(page)
end

-- Sign up right from the row with the roles you have ticked. When something is in the
-- way, the card opens and says what.
function Find.Quick(d)
    if Groups.Why(d.g) == nil and Groups.CanPick(d.g) then
        Apply.About(d.g)
        Groups.SignUp(d.g)
    else Find.Pick(d.page, d) end
end

local function menu(b, d)
    local g = d.g
    local keysOf = { "title", "whisper", "report", "ad" }
    local values = { title = plain(g.title) and not g.censored and g.title or L["Group"], whisper = WHISPER_LEADER or L["Whisper the leader"],
        report = LFG_LIST_REPORT_GROUP_FOR or L["Report group"], ad = REPORT_GROUP_FINDER_ADVERTISEMENT or L["Report advertisement"] }
    if g.leaderName and not Data.Listed() then
        table.insert(keysOf, 3, "ask")
        values.ask = L["Whisper your Ask to Join message"]
    elseif not g.leaderName then
        table.insert(keysOf, 3, "why")
        values.why = Apply.NoWhisper(g)
    end
    W.OpenMenu(b, keysOf, values, nil, function(key)
        if key == "whisper" and g.leaderName then ns.Data.Whisper(g.leaderName)
        elseif key == "ask" then ns.Say.Ask({ id = g.id, leader = { name = g.leaderName }, acts = { g.act } })
        elseif key == "report" and LFGList_ReportListing then DUI.SafeCall(LFGList_ReportListing, g.id, g.leaderName)
        elseif key == "ad" and LFGList_ReportAdvertisement then DUI.SafeCall(LFGList_ReportAdvertisement, g.id) end
    end, 220, { atCursor = true, titles = { title = true }, hints = { why = true, whisper = g.leaderName == nil or nil } })
end

local function rowClick(b, d, _, button)
    if button == "RightButton" then return menu(b, d) end
    Find.Pick(d.page, d)
end

-- The game says once that groups of both factions can be joined.
local CROSS = LE_FRAME_TUTORIAL_CROSS_FACTION_GROUP_FINDER
local function rowTip(b, d)
    if not GameTooltip then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    Tips.Clear()
    Apply.Tip(d.g)
    if d.g.crossFactionListing and CROSS and CROSS_FACTION_GROUP_FINDER_HELPTIP and GetCVarBitfield and GetCVarBitfield("closedInfoFrames", CROSS) == false then
        Tips.Text((string.gsub(CROSS_FACTION_GROUP_FINDER_HELPTIP, "|n", " ")), { Style.Pop() })
        b.crossed = true
    end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

-- Searching ---------------------------------------------------------------------------------

local function shown()
    local f = Retail.frame
    local page = f and f.pages.find
    return page and page:IsVisible() and page or nil
end

-- From a click or a key only.
function Find.Search()
    local page = shown()
    if not page or Groups.WhyFind() then return end
    if Post.auto and Post.auto.text ~= Search.Text() then Post.auto = nil end
    page.card.Pick(nil)
    page.fresh = true
    Groups.Search(page.at)
    Find.Fill(page)
    if page.at.category == Data.DUNGEONS then Filter.held = nil end
end

-- The game searches by itself for a quest or a scenario.
function Find.Asked(category, filters)
    local views = Groups.Views(category)
    local pick = views[1]
    for _, v in ipairs(views) do if v.filters == filters then pick = v end end
    if not pick then return end
    Find.views[category] = pick.key
    Find.key = pick.key
    -- The page may show this category's other half: it opens again.
    local page = shown()
    if page then page.category = nil end
    Groups.rows, Groups.total = {}, 0
    Groups.Sent()
end

-- A group met outside the finder: its page opens with that group picked.
function Find.Guest(g)
    local view = Post.ViewOf(g.info)
    if not view then return false end
    local category = view.side == "PvP" and "pvp" or view.category
    Find.views[category] = view.key
    Groups.guest, Find.guest = g.id, g.id
    Retail.OpenAt("find:" .. category)
    local page = shown()
    if page and Find.guest then Find.Fill(page) end
    return true
end

function Find.Filtered()
    local page = shown()
    if page then page.keep = {}; Find.Fill(page) end
end

-- The page ------------------------------------------------------------------------------------

local function layout(page)
    local wide = page.side == "filter" and Filter.W or Apply.W
    local right = wide + Win.RAIL_INSET
    local two = #page.views > 1
    local y = TOP + (two and LINE + 9 or 0)
    page.refresh:ClearAllPoints()
    page.refresh:SetPoint("TOPRIGHT", page, "TOPRIGHT", -right - Parts.EDGE, -y)
    page.filters:ClearAllPoints()
    page.filters:SetPoint("RIGHT", page.refresh, "LEFT", -8, 0)
    page.box:ClearAllPoints()
    page.box:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -y)
    page.box:SetPoint("RIGHT", page.filters:IsShown() and page.filters or page.refresh, "LEFT", -8, 0)
    page.head:ClearAllPoints()
    page.head:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -y - LINE - 12)
    page.order:ClearAllPoints()
    page.order:SetPoint("TOPRIGHT", page, "TOPRIGHT", -right - Parts.EDGE, -y - LINE - 12)
    page.rule:ClearAllPoints()
    page.rule:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -y - LINE - HEAD - 4)
    page.rule:SetPoint("TOPRIGHT", page, "TOPRIGHT", -right - Parts.EDGE, -y - LINE - HEAD - 4)
    local top = y + LINE + HEAD + 4 - W.COLUMN_H
    local t = page.table
    if t.right ~= right or t.opts.top ~= top then
        t.opts.top = top
        t:Place(right, HINT)
        t:Layout()
    end
end

local function viewButton(page, i)
    local b = page.viewButtons[i]
    if b then return b end
    b = W.Button(page, "", LINE)
    b:SetScript("OnClick", function()
        if b.view.key == page.at.key then return end
        Find.views[page.category] = b.view.key
        page.at = b.view
        Find.Enter(page, true)
    end)
    page.viewButtons[i] = b
    return b
end

local function build(page)
    page.viewButtons, page.views = {}, {}
    page.refresh = W.Button(page, "", LINE)
    W.ButtonIcon(page.refresh, "ui-reset.png", { size = 12 })
    page.refresh.SetWords(REFRESH or L["Refresh"])
    page.refresh:SetWidth(88)
    page.refresh:SetScript("OnClick", Find.Search)
    page.refresh:SetMotionScriptsWhileDisabled(true)
    page.filters = W.Button(page, "", LINE)
    W.ButtonIcon(page.filters, "ui-filter.png", { size = 12 })
    page.filters:SetWidth(92)
    page.filters:SetScript("OnClick", function()
        page.side = page.side == "filter" and "card" or "filter"
        Find.Fill(page)
    end)
    page.box = Search.New(page, { view = function() return page.at end, go = function() Find.Search() end })
    page.head = Style.Text(page, Parts.HEAD, "LEFT")
    page.order = Style.Text(page, Style.SIZE.small, "RIGHT")
    page.order:SetText(L["Best fit for you first"])
    Style.InkText(page.order, "LABEL")
    page.rule = Parts.Rule(page)
    page.table = Parts.Table(page, { head = {}, top = TOP + LINE + HEAD + 4 - W.COLUMN_H, right = Filter.W + Win.RAIL_INSET, bottom = HINT,
        rowHeight = { group = ROW }, make = { group = make }, fill = { group = fill }, onClick = rowClick, onEnter = rowTip,
        onLeave = function(b)
            if b.crossed and SetCVarBitfield then b.crossed = nil; SetCVarBitfield("closedInfoFrames", CROSS, true) end
            if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end
        end })
    page.table.head:Hide()

    -- Nothing to list: why, and what to do about it.
    page.note = CreateFrame("Frame", nil, page)
    page.note:SetAllPoints(page.table.view)
    page.note.title = Style.Text(page.note, Style.SIZE.title, "CENTER")
    page.note.title:SetPoint("BOTTOM", page.note, "CENTER", 0, 8)
    Style.InkText(page.note.title, "VALUE")
    page.note.text = Style.Text(page.note, Style.SIZE.body, "CENTER")
    page.note.text:SetPoint("TOP", page.note.title, "BOTTOM", 0, -8)
    page.note.text:SetWidth(380)
    Style.InkText(page.note.text, "TEXT")
    page.note.go = W.Button(page.note, "", LINE)
    Parts.Tone(page.note.go, "main")
    page.note.go:SetPoint("TOP", page.note.text, "BOTTOM", 0, -14)
    page.note.go:SetScript("OnClick", function() page.note.act() end)

    page.foot = Style.Text(page, Style.SIZE.small, "LEFT")
    page.foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", Parts.EDGE, 14)
    page.foot:SetWordWrap(false)
    Style.InkText(page.foot, "LABEL")
    page.start = W.Link(page)
    page.start:SetPoint("LEFT", page.foot, "RIGHT", 8, 0)
    page.start:SetScript("OnClick", function() Retail.Form.Start(page.at) end)

    page.panel = Filter.New(page)
    page.card = Apply.New(page)
    page:HookScript("OnHide", function()
        page.box.Back()
        page.card.Leave()
        page.category = nil
    end)
end

-- What sends a search waits while one is out, and for a moment after the server refused one.
local function fillWait(page)
    local wait, again = Groups.Hold(), page.note.again
    page.refresh.SetOff(Groups.WhyFind() ~= nil or Groups.searching or wait > 0)
    page.note.go.SetOff(again and wait > 0)
    if again then page.note.go.text:SetText(L["Try again"] .. (wait > 0 and " (" .. wait .. ")" or "")) end
end

local function fillNoteOver(page)
    local n, rows = page.note, #Groups.rows
    local quiet = Groups.WhyFind()
    local title, text, go
    n.act = Find.Search
    local left = Groups.asked and not Groups.searching and rows > 0 and (Groups.failed or Groups.total == 0)
    local none = rows > 0 and #page.table.rows == 0
    if quiet then title, text = L["You can't look for groups"], quiet
    elseif not (page.at and page.at.category ~= 0) then title, text = L["No groups to look for"], Groups.Nothing()
    elseif none and not left and not Groups.searching then
        title, text, go = L["No groups match"], string.format(L["Your filters hide all %d groups."], rows), RESET or L["Reset"]
        n.act = Filter.Reset
    elseif rows > 0 and not left and not none then title = nil
    elseif Groups.searching then title, text = L["Looking for groups"], SEARCHING or L["Searching..."]
    elseif Groups.failed then title, text, go = L["The search didn't work"], LFG_LIST_SEARCH_FAILED or L["Try again in a moment."], L["Try again"]
    elseif not Groups.asked then title, text, go = page.at and page.at.name or "", L["See who is looking for players right now."], L["Find groups"]
    elseif Groups.total == 0 then
        title, text = L["No groups yet"], LFG_LIST_NO_RESULTS_FOUND or L["Nobody is listed. Start one yourself."]
        if Groups.WhyStart() == nil then go = START_A_GROUP or L["Start a group"] end
        n.act = function() Retail.Form.Start(page.at) end
    end
    n.again = title ~= nil and go ~= nil and Groups.failed and n.act == Find.Search
    n:SetShown(title ~= nil)
    if not title then return end
    -- Only your sign-ups are left: the words go under them.
    n.title:ClearAllPoints()
    if left and not none then n.title:SetPoint("TOP", n, "TOP", 0, -rows * ROW - 36) else n.title:SetPoint("BOTTOM", n, "CENTER", 0, 8) end
    n.title:SetText(title)
    n.text:SetText(text)
    n.go:SetShown(go ~= nil)
    if go then n.go.text:SetText(go); n.go.FitWidth(120) end
end

local function fillFoot(page)
    local listed = Data.Listed()
    local why = not listed and Groups.WhyStart()
    page.foot:SetText(listed and L["You are listed yourself."] or why and string.format(L["You can't start a group: %s"], why) or L["Nothing that fits?"])
    page.start:SetShown(not why)
    if not why then page.start.SetLabel(listed and L["Back to your group"] or L["Start your own group"]) end
end

-- Whether a group is on the list is settled by an answer or a change of filter
-- (page.keep), not in between: one that fills up turns red where it stands instead of
-- pulling the rows away under the mouse. Your sign-ups are always on it.
local function rowsOf(page)
    local out, rows = {}, {}
    for _, g in ipairs(Groups.rows) do
        local keep = page.keep[g.id]
        if keep == nil then keep = page.filter == nil or g.id == Groups.guest or Filter.Fits(page.filter, g) end
        if not keep then
            local s = Groups.State(g)
            keep = s.on and not s.over
        end
        page.keep[g.id] = keep
        if keep then
            local d = Find.rows[g.id] or { kind = "group", id = g.id }
            d.g, d.page = g, page
            out[#out + 1], rows[g.id] = d, d
        end
    end
    Find.rows = rows
    return out
end

-- A category opened: an empty page, and the first search when a click brought you.
function Find.Enter(page, clicked)
    Post.auto = nil
    page.card.Pick(nil)
    page.fresh, page.keep = true, {}
    if Find.key ~= page.at.key or not Groups.searching then
        -- The one you came for from Quick Join must not go with the old groups.
        if Find.guest then Groups.rows, Groups.asked, Groups.gotAt = {}, false, nil else Groups.Clear() end
        Find.key = page.at.key
        if page.box.lent.On() or page.box.lent.Give() then page.box.lent.Box():ClearFocus() end
        if not Groups.WhyFind() and clicked then Groups.Search(page.at) end
    end
    Find.Fill(page)
end

function Find.Fill(page)
    local view = page.at
    if Find.guest then
        local g = Groups.Read(Find.guest)
        Find.guest = nil
        page.side = "card"
        page.card.Pick(g)
    end
    if Groups.resort then page.keep = {} end
    Groups.Refresh()
    page.filter = Filter.HasMenu(view) and Filter.Get() or nil
    page.blocked = Groups.Blocked() ~= nil

    for i, v in ipairs(page.views) do
        local b = viewButton(page, i)
        b.view = v
        b.text:SetText(v.name)
        b.FitWidth(68)
        b:ClearAllPoints()
        if i == 1 then b:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -TOP) else b:SetPoint("LEFT", page.viewButtons[i - 1], "RIGHT", 8, 0) end
        b.SetActive(v.key == view.key)
        b:SetShown(#page.views > 1)
    end
    for i = #page.views + 1, #page.viewButtons do page.viewButtons[i]:Hide() end

    local any = Filter.Any(view)
    page.filters:SetShown(any)
    if not any then page.side = "card" elseif not page.side then page.side = page.filter and "filter" or "card" end
    local n = page.filter and Filter.Count(page.filter) or 0
    page.filters.SetWords((FILTERS or L["Filters"]) .. (n > 0 and "  " .. hex(Style.Pop()) .. n .. "|r" or ""))
    page.filters.SetActive(page.side == "filter")
    layout(page)
    page.box.Fill()

    local rows = rowsOf(page)
    local hidden = #Groups.rows - #rows
    page.head:SetText(Style.Upper(GROUPS or L["Groups"]) .. (#Groups.rows > 0 and "  " .. ink("LABEL", Groups.searching and (SEARCHING or L["Searching..."]) or #rows .. (hidden > 0 and "  ·  " .. string.format(L["%d hidden by your filters"], hidden) or "")) or ""))
    Style.InkText(page.head, "pop")
    page.table:SetRows(rows, not page.fresh)
    page.fresh = nil
    page.table.view:SetAlpha(Groups.searching and 0.4 or 1)
    fillNoteOver(page)
    fillWait(page)
    fillFoot(page)

    page.panel:SetShown(page.side == "filter")
    page.card:SetShown(page.side ~= "filter")
    if page.side == "filter" then page.panel.Fill(view) end
    Find.Card(page)
    if Groups.Out() > 0 then Retail.Badge(Retail.page) end
    Queue.Watch()
end

-- The card, and its row lit.
function Find.Card(page)
    local g, at = page.card.g, nil
    for i, d in ipairs(page.table.rows) do if g and d.id == g.id then at = i; page.card.g = d.g end end
    page.table:Pick(at)
    if page.side ~= "filter" then page.card.Fill() else page.card.Leave() end
end

-- One group changed. Its row is drawn again where it stands: the list doesn't jump
-- under the mouse.
local touched = {}
local repaint = Win.Soon(shown, function(page)
    -- An answer can free a sign-up: then every row and the card open up again.
    if page.blocked ~= (Groups.Blocked() ~= nil) then
        touched = {}
        return Find.Fill(page)
    end
    for id in pairs(touched) do
        touched[id] = nil
        local d = Find.rows[id]
        local g = d and Groups.Read(id)
        if g then
            d.g = g
            for i, b in pairs(page.table.shown) do
                if page.table.rows[i] == d then
                    fill(b, d)
                    if GameTooltip and GameTooltip:IsOwned(b) then rowTip(b, d) end
                end
            end
            for i, old in ipairs(Groups.rows) do if old.id == id then Groups.rows[i] = g end end
            if page.card.g and page.card.g.id == id then
                page.card.g = g
                if page.side ~= "filter" then page.card.Fill() end
            end
        end
    end
end)
function Find.Touch(id)
    if type(id) ~= "number" or not Find.rows[id] then return end
    touched[id] = true
    repaint()
end

local function open(page, category)
    if page.category ~= category then
        page.category = category
        page.views = Groups.Views(category)
        if #page.views == 0 then page.views[1] = { key = "none:" .. tostring(category), category = 0, filters = 0, side = "PvE", name = "" } end
        page.at = page.views[1]
        for _, v in ipairs(page.views) do if v.key == Find.views[category] then page.at = v end end
        page.side = nil
        -- Opened by a key, or left a moment ago, the same category still has its groups.
        if Find.key ~= page.at.key or Retail.clicked and not Groups.searching and not Groups.Fresh() then return Find.Enter(page, Retail.clicked) end
        page.card.Pick(nil)
        page.fresh = true
    end
    Find.Fill(page)
end

-- Once a second: the clocks of your sign-ups, the wait for a search and its answer.
local function tick(page)
    if not page.at then return end
    if Groups.Late() then
        Groups.Fail()
        Find.Fill(page)
    elseif Groups.refusedAt then
        fillWait(page)
        if Groups.Hold() == 0 then Groups.refusedAt = nil end
    end
    for i, b in pairs(page.table.shown) do
        local d = page.table.rows[i]
        if d and Groups.State(d.g).ends then fillAction(b, d.g) end
    end
    if page.side ~= "filter" then page.card.Tick() end
end

Queue.Waits[#Queue.Waits + 1] = function() return shown() ~= nil and (Groups.searching or Groups.refusedAt ~= nil) end

Retail.Pages.find = {
    build = build, fill = open, tick = tick,
    badge = function(id)
        local n = Groups.OutIn(select(2, Data.Kind(id)))
        return n > 0 and { text = tostring(n), ink = "pop" } or nil
    end,
    pieces = function(page) return { page.box, page.table.view, page.side == "filter" and page.panel or page.card } end,
}
Retail.Status[#Retail.Status + 1] = function()
    local n = Groups.Out()
    return n > 0 and string.format(L["%d of %d sign-ups out"], n, Groups.MAX_OUT) or nil
end

-- What the game says --------------------------------------------------------------------------

local again = Win.Soon(shown, Find.Fill)
local function resort() Groups.resort = true; again() end
-- The server's list of what there is came or changed: a page without its groups opens anew.
local listed = Win.Soon(shown, function(page)
    local now = Groups.Views(page.category)
    local same = #now == #page.views
    for i, v in ipairs(now) do same = same and page.views[i].key == v.key end
    if same then return Find.Fill(page) end
    local category = page.category
    page.category = nil
    open(page, category)
end)
local badges = Win.Soon(function() return Retail.frame end, function()
    Retail.Rail.Refresh()
    Retail.Header()
end)

DUI.RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED", function()
    Groups.Got()
    resort()
end)
DUI.RegisterEvent("LFG_LIST_SEARCH_FAILED", function()
    Groups.Fail(true)
    resort()
end)
DUI.RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED", function(_, id) Find.Touch(id) end)
DUI.RegisterEvent("LFG_LIST_APPLICATION_STATUS_UPDATED", function(_, id, new)
    if Groups.Answered(id, new) then Find.Touch(id) else resort() end
    badges()
end)
DUI.RegisterEvent("LFG_LIST_AVAILABILITY_UPDATE", function() Groups.Forget(); listed() end)
for _, event in ipairs({ "LFG_LIST_UPDATE_SEARCH_RESULTS", "LFG_ROLE_CHECK_UPDATE" }) do DUI.RegisterEvent(event, resort) end
for _, event in ipairs({ "LFG_ROLE_UPDATE", "PARTY_LEADER_CHANGED", "GROUP_ROSTER_UPDATE",
    "PLAYER_SPECIALIZATION_CHANGED", "UNIT_CONNECTION", "LFG_LIST_ACTIVE_ENTRY_UPDATE", "UPDATE_BATTLEFIELD_STATUS", "LFG_UPDATE", "LFG_PROPOSAL_UPDATE",
    "LFG_PROPOSAL_FAILED", "LFG_PROPOSAL_SUCCEEDED", "LFG_PROPOSAL_SHOW", "LFG_QUEUE_STATUS_UPDATE", "PLAYER_REGEN_ENABLED" }) do
    DUI.RegisterEvent(event, again)
end
