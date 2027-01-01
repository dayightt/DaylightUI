-- Social window, Friends page: a search box, then Battle.net friends under Favorites,
-- Online and Offline (collapsed), and ignored players (collapsed). Each row has a
-- status dot, the friend's name in white and their character in class color, with
-- level and zone, another game, or last-online time underneath. Hover shows a card
-- tooltip, click picks a friend and opens the detail card beside the list (who, where,
-- Invite and Whisper), right-click opens a menu (same as the group finder). A friend
-- coming online gets a shine. A square button beside the search adds a friend.

local _, DUI = ...
DUI.Social = DUI.Social or {}
local ns = DUI.Social
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Friends = {}
ns.Friends = Friends

Friends.EDGE = 16
Friends.CHIPS_Y = 44
Friends.TOP = 76
-- The chips over the list: everyone, friends in this game, everyone online.
Friends.FILTERS = { "all", "game", "online" }
DUI.WithLanguage(function()
    Friends.FILTER_WORD = { all = ALL or L["All"], game = L["Same game"], online = L["Online"] }
end)
Friends.filter = "all"
-- A friend's faction as the game's own banner icon, cropped like our other icons.
Friends.FACTION_ICON = { Alliance = "Interface\\Icons\\INV_BannerPVP_02", Horde = "Interface\\Icons\\INV_BannerPVP_01" }
Friends.FACTION_SIZE = 14
Friends.ROW = 42
Friends.IGNORED = 28
Friends.folds = { offline = true, ignored = true }   -- collapsed sections (this session)

local WHITE = "Interface\\Buttons\\WHITE8X8"
local function W() return DUI.Widgets end
local function Rows() return DUI.Lfg.Rows end
local function Data() return ns.Data end

-- Collapsible section header with its count (same as the profession window: Stack:Section
-- look, click to collapse, "+" while collapsed)

local function makeHead(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    b.text = Style.Text(b, Win.Parts.HEAD, "LEFT")
    b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 4)
    b.count = Style.Text(b, Win.Parts.HEAD, "LEFT")
    b.count:SetPoint("LEFT", b.text, "RIGHT", 8, 0)
    Style.InkText(b.count, "LABEL")
    b.state = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.state:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 3)
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetTexture(WHITE)
    b.line:SetVertexColor(1, 1, 1, 0.06)
    b.line:SetHeight(1)
    b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    b.isSection = true
    local function lit(on)
        Style.InkText(b.text, "pop", on and 1 or 0.85)
        Style.InkText(b.state, "pop", on and 1 or 0.85)
    end
    b.Lit = lit
    b:SetScript("OnEnter", function() lit(true) end)
    b:SetScript("OnLeave", function() lit(false) end)
    b:SetScript("OnClick", function(self) if self.onFold then self.onFold() end end)
    return b
end

-- folds: table of collapsed keys (nil: header doesn't collapse); render: the page's
-- paint, run after a toggle.
function Friends.Head(stack, key, label, count, folds, render)
    local b = stack:Piece("head", makeHead, 22, 12, "head:" .. tostring(key))
    stack.heads = stack.heads or {}
    stack.heads[key] = b
    b.text:SetText(DUI.Style.Upper(label or ""))
    Win.Parts.Count(b.count, count, key)
    local folded = folds and folds[key] == true
    b.state:SetText(folded and "+" or "")
    b.onFold = folds and function()
        folds[key] = not folds[key] or nil
        render(true)
    end or nil
    b:EnableMouse(folds ~= nil)
    b.Lit(b:IsMouseOver() == true)
    return folded
end

-- Card and menu

function Friends.Sub(f)
    if f.status == "off" then
        return f.lastOnline and string.format(L["Last online %s"], Data().Ago(f.lastOnline)) or L["Offline"]
    end
    if f.char then
        local bits = {}
        if f.level then bits[#bits + 1] = string.format(L["Level %s"], f.level) end
        if f.zone then bits[#bits + 1] = f.zone end
        if f.ruleset then bits[#bits + 1] = f.ruleset end
        return table.concat(bits, " · ")
    end
    return f.game and string.format(L["Playing %s"], f.game) or ""
end

-- What the button says: the game asks to be invited into a group a friend is already in
-- ("request"), suggests when you're in a group you don't lead, and invites anyone else.
function Friends.InviteWord(f)
    -- The kind is the game's for the character the invite goes to.
    local _, first = Data().Invitable(f)
    local kind = Data().InviteKind(first or f)
    if kind == "REQUEST_INVITE" then return REQUEST_INVITE or L["Request invite"] end
    if kind == "SUGGEST_INVITE" then return SUGGEST_INVITE or L["Suggest invite"] end
    return INVITE or L["Invite"]
end

-- Someone of theirs can be invited now.
function Friends.CanInvite(f) return f ~= nil and (Data().Invitable(f)) > 0 end

-- Invite a friend. On two or more characters you could invite, the game asks which
-- (its party button's account menu): the shared menu at the button, each character in
-- its class color with level and zone, one you can't invite off with why.
Friends.PICK_W = 250
function Friends.Invite(owner, f)
    local n, first = Data().Invitable(f)
    if n == 0 then return end
    if n == 1 then return Data().InviteFriend(first) end
    local keys, values, hints, titles = { "head" }, { head = L["Invite which character?"] }, {}, { head = true }
    local label = Win.Parts.Hex(Style.INK.LABEL)
    local off, bad = Win.Parts.Hex(Style.INK.OFF), Win.Parts.Hex(Style.INK.BAD)
    for i, t in ipairs(Data().InviteTargets(f)) do
        local a = t.acc
        local name = a.char or a.game or "?"
        if t.ok then
            local k = "acc:" .. tostring(a.gameAccountID)
            keys[#keys + 1] = k
            local where = {}
            if a.level then where[#where + 1] = string.format(L["Level %s"], a.level) end
            if a.zone then where[#where + 1] = a.zone end
            values[k] = Rows().Named(name, a.class) .. (#where > 0 and ("  " .. label .. table.concat(where, " · ") .. "|r") or "")
        else
            local k = "why:" .. i
            keys[#keys + 1] = k
            hints[k] = true
            values[k] = off .. name .. "|r" .. (t.why and ("  " .. bad .. t.why .. "|r") or "")
        end
    end
    W().OpenMenu(owner, keys, values, nil, function(k)
        local id = tonumber((k:match("^acc:(%d+)$")))
        if not id then return end
        for _, t in ipairs(Data().InviteTargets(f)) do
            if t.ok and t.acc.gameAccountID == id then return Data().InviteFriend(t.acc) end
        end
    end, Friends.PICK_W, { titles = titles, hints = hints })
end

-- "Level 46 Tauren Hunter" for one character.
function Friends.Who(c)
    return ((c.level and string.format(L["Level %s"], c.level) .. " ") or "") .. (c.race and (c.race .. " ") or "") .. Rows().ClassWord(c.class)
end

-- A faction as the game words it ("Horde", "Alliance"), or nil.
function Friends.FactionWord(faction)
    if faction == "Horde" then return FACTION_HORDE or L["Horde"] end
    if faction == "Alliance" then return FACTION_ALLIANCE or L["Alliance"] end
end

-- A character's tooltip lines under its name: "Level 46 Hunter" with only the number in the
-- class color (r, g, b), and "Tauren (Horde)" with the faction in parentheses. Either is nil
-- when it has nothing to say. The Friends and recent allies tooltips both use it.
function Friends.Identity(c, r, g, b)
    local who = Rows().ClassWord(c.class)
    if c.level then who = string.format(L["Level %s"], Win.Parts.Hex({ r, g, b }) .. c.level .. "|r") .. " " .. who end
    local faction = Friends.FactionWord(c.faction)
    local race
    if c.race or faction then
        race = (c.race or "") .. ((c.race and faction) and " " or "") .. (faction and ("(" .. faction .. ")") or "")
    end
    return who, race
end

-- The card's lines for a friend's other game accounts: each character in its class
-- color with what it is, and where, or the other game they're in.
function Friends.Others(f)
    local lines = {}
    for _, o in ipairs(f.others or {}) do
        if o.char then
            lines[#lines + 1] = Rows().Named(o.char, o.class) .. "  " .. Friends.Who(o)
            if o.zone then lines[#lines + 1] = Win.Parts.Hex(Style.INK.LABEL) .. o.zone .. "|r" end
        elseif o.game then
            lines[#lines + 1] = string.format(L["Playing %s"], o.game)
        end
    end
    if #lines == 0 then return nil, 0 end
    return table.concat(lines, "\n"), #lines
end

function Friends.Tip(owner, f)
    if not (GameTooltip and f) then return end
    local T = DUI.Tips
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    T.Clear()
    T.Title(f.account)
    T.Sub(f.status == "off" and Friends.Sub(f) or ns.Window.STATUS_WORD[f.status])
    local function show(c)
        if c.char then
            local r, g, b = Style.ClassTextColor(c.class)
            -- The zone on its own line, so a long name or zone has the whole width.
            T.Person(c.char, nil, { r, g, b })
            -- Level (its number in the class color) and class, then the race with its faction, then where.
            local who, race = Friends.Identity(c, r, g, b)
            T.Sub(who)
            if race then T.Sub(race) end
            if c.zone then T.Text(c.zone) end
        elseif c.game and f.status ~= "off" then
            T.Text(string.format(L["Playing %s"], c.game))
        end
    end
    show(f)
    -- Their other game accounts online, under the one in focus, as the game's card has them.
    for _, o in ipairs(f.others or {}) do
        T.Gap()
        show(o)
    end
    if f.ruleset then T.Line(L["Server"], f.ruleset) end
    if f.note then T.Line(L["Note"], f.note) end
    local tags = Data().TagWords(f)
    if tags then T.Line(SOCIAL_UI_BATTLE_NET_FRIEND_TAGS_LABEL or L["Tags"], tags) end
    if f.broadcast then T.Text("\"" .. f.broadcast .. "\"") end
    if f.broadcastAgo then T.Text(Data().Ago(f.broadcastAgo), Style.INK.LABEL) end
    local group = Data().QueueGroup(f)
    if group then ns.QuickJoin.AddTo(T, group, f.guid) end
    -- Online but can't be invited: why, in the game's words, as its invite button says.
    local block = Data().InviteBlock(f)
    if block then T.Text(block, Style.INK.BAD) end
    T.Gap()
    T.Hint(L["Click: pick to whisper or invite"])
    T.Hint(L["Right-click: more"])
    T.Flush(GameTooltip)
    GameTooltip:Show()
end

function Friends.Menu(owner, f)
    local keys, values = {}, {}
    local function add(k, v) keys[#keys + 1] = k; values[k] = v end
    -- A Battle.net whisper reaches an offline friend too: the game's offline menu has it.
    add("whisper", WHISPER or L["Whisper"])
    if Friends.CanInvite(f) then add("invite", Friends.InviteWord(f)) end
    if Data().CanSummon(f) then add("summon", Data().SummonWord()) end
    -- Their friends, on the card's back (the game's View friends).
    if Data().CanViewFriends(f) then add("view", VIEW_FRIENDS_OF_FRIENDS or L["View friends"]) end
    if Data().CanViewHouses(f) then add("houses", UNIT_VIEW_HOUSES or L["View houses"]) end
    add("note", L["Set note..."])
    if Data().CanNameFriend(f) then add("name", SOCIAL_UI_BATTLE_NET_TITLE_FRIEND_EDIT_NAME_BUTTON_LABEL or L["Set name..."]) end
    if Data().TagsOn() then add("tags", SOCIAL_UI_BATTLE_NET_FRIEND_TAGS_LABEL or L["Tags"]) end
    if Data().IsTitleFriend(f) then add("upgrade", L["Ask to be BattleTag friends"]) end
    add("favorite", f.favorite and L["Remove from favorites"] or L["Add to favorites"])
    add("remove", L["Remove friend..."])
    -- Report needs their character (the game's report reads a player location).
    if Data().CanReport(f.guid) then add("report", REPORT_IN_WORLD_PLAYER or REPORT_PLAYER or L["Report player"]) end
    W().OpenMenu(owner, keys, values, nil, function(k)
        if k == "whisper" then Data().WhisperFriend(f)
        elseif k == "invite" then Friends.Invite(owner, f)
        elseif k == "summon" then Data().Summon(f)
        elseif k == "houses" then Friends.Houses(owner, f)
        elseif k == "name" then
            W().Prompt(string.format(L["Your name for %s:"], f.account), Data().FriendName(f), function(text) Data().NameFriend(f, text) end, { empty = true })
        elseif k == "tags" then Friends.TagMenu(owner, f)
        elseif k == "upgrade" then
            W().Ask({ key = "upgradeFriend", text = string.format(L["Ask %s to be your BattleTag friend? They will see your BattleTag."], f.account),
                yes = ACCEPT or L["Accept"], no = CANCEL or L["Cancel"], onYes = function() Data().RequestFriend(f.id) end })
        elseif k == "view" then Friends.ShowFriendsOf(f)
        elseif k == "note" then
            W().Prompt(string.format(L["A note for %s:"], f.account), f.note or "", function(text) Data().SetNote(f, text) end)
        elseif k == "favorite" then Data().SetFavorite(f, not f.favorite)
        elseif k == "report" then Data().Report("Friend", f.char or f.account, f.guid, true)
        elseif k == "remove" and type(BNRemoveFriend) == "function" then
            -- The game's own question and call (CONFIRM_REMOVE_BN_FRIEND).
            local text = BATTLETAG_REMOVE_FRIEND_CONFIRMATION or L["Remove %s from your friends?"]
            W().Ask({ key = "removeFriend", text = string.format(text, f.account), yes = ACCEPT or L["Accept"],
                no = CANCEL or L["Cancel"], onYes = function() BNRemoveFriend(f.id) end })
        end
    end, nil, { atCursor = true, whisper = { whisper = Data().FriendWho(f) } })
end

-- A friend's tags as switches. They're sent together a moment after the last click.
Friends.TAG_WAIT = 0.6
function Friends.TagMenu(owner, f)
    local on, keys, values, titles, of = {}, {}, {}, {}, {}
    for _, t in ipairs(f.tags or {}) do on[t] = true end
    local interests, roles = Data().TagLists()
    local function list(id, title, tags)
        if #tags == 0 then return end
        keys[#keys + 1] = id
        values[id], titles[id] = title, true
        for _, t in ipairs(tags) do
            local k = "tag" .. t
            keys[#keys + 1] = k
            values[k], of[k] = Data().TagWord(t), t
        end
    end
    list("interests", SOCIAL_UI_BATTLE_NET_FRIEND_TAG_LABEL_INTERESTS or L["Interests"], interests)
    list("roles", SOCIAL_UI_BATTLE_NET_FRIEND_TAG_ROLES_LABEL or L["Roles"], roles)
    local serial = 0
    W().OpenMenu(owner, keys, values, nil, function(k)
        local t = of[k]
        if not t then return end
        on[t] = not on[t] or nil
        serial = serial + 1
        local mine = serial
        C_Timer.After(Friends.TAG_WAIT, function()
            if mine ~= serial then return end
            local tags = {}
            for x in pairs(on) do tags[#tags + 1] = x end
            table.sort(tags)
            Data().SetTags(f, tags)
        end)
    end, 180, { atCursor = true, titles = titles, keepOpen = true, rows = 16, checked = function(k) return of[k] ~= nil and on[of[k]] == true end })
end

-- A friend's houses, as a menu once the game has sent them. A click visits.
function Friends.Houses(owner, f)
    Friends.houseOf = { owner = owner, name = f.account }
    Data().AskHouses(f)
end

local function showHouses(houses)
    local ask = Friends.houseOf
    Friends.houseOf = nil
    if not (ask and ask.owner:IsVisible() and type(houses) == "table") then return end
    local keys, values, hints = { "head" }, { head = string.format(VIEW_HOUSES_TITLE or L["%s's houses"], ask.name) }, {}
    for i, h in ipairs(houses) do
        keys[#keys + 1] = i
        values[i] = h.houseName .. "  " .. Win.Parts.Hex(Style.INK.LABEL) .. h.neighborhoodName .. " · "
            .. string.format(HOUSING_PLOT_NUMBER or L["Plot %d"], h.plotID) .. "|r"
    end
    if #houses == 0 then
        keys[2], values.none, hints.none = "none", L["No houses yet."], true
    end
    W().OpenMenu(ask.owner, keys, values, nil, function(i) if houses[i] then Data().Visit(houses[i]) end end, 220,
        { atCursor = true, titles = { head = true }, hints = hints })
end

-- Ignore someone: your target when it's a player on your side, else asks who.
function Friends.Block()
    if UnitCanCooperate("player", "target") == true and UnitIsHumanPlayer("target") == true then
        return Data().Ignore(NameUtil.GetUnmodifiedUnitFullName("target"))
    end
    W().Prompt(L["Ignore which player?"], "", function(text) Data().Ignore(text) end, { now = true })
end

-- The filter's groups: status, queue, and the tags when friends have them.
local function filterGroups()
    local out = { ns.Filter.Status(), { id = "queue", title = L["Queue"],
        { value = "in", text = SOCIAL_UI_FRIENDS_LIST_IN_QUEUE_FILTER_LABEL or L["In queue"] },
        { value = "free", text = SOCIAL_UI_FRIENDS_LIST_AVAILABLE_FOR_QUEUE_FILTER_LABEL or L["Free to queue"] },
        test = function(f, v)
            local queued = Data().QueueGroup(f) ~= nil
            if v == "in" then return queued end
            return not queued and f.inGame == true and f.status == "on"
        end } }
    local interests, roles = Data().TagLists()
    if #interests + #roles > 0 then
        local g = { id = "tags", title = SOCIAL_FILTER_DROPDOWN_TAGS or L["Tags"], test = Data().HasTag }
        for _, list in ipairs({ interests, roles }) do
            for _, t in ipairs(list) do g[#g + 1] = { value = t, text = Data().TagWord(t) } end
        end
        out[#out + 1] = g
    end
    return out
end

-- Add friend's box, on this page and Requests. Retail completes names while typing.
function Friends.AskAdd()
    W().Prompt(L["Add a friend: a BattleTag (Name#1234) or a character's name."], "", function(text) Data().AddFriend(text) end,
        { now = true, complete = DUI.IS_RETAIL and Data().CompleteName or nil })
end

-- The page

local function pick(id)
    Friends.picked = id
    for _, b in ipairs(Friends.rows or {}) do Rows().Pick(b, b.spec.friend.id == id) end
    Friends.PaintDetail()
    -- Their friends showing: the card stays turned over for the newly picked friend, as the
    -- game's window follows the selection; one whose friends can't be viewed turns it back.
    local d = Friends.page and Friends.page.detail
    if not id and Friends.fof then Friends.fof.friend = nil end
    if id and d and d:IsFlipped() then
        local f
        for _, x in ipairs(Friends.list or {}) do if x.id == id then f = x end end
        if f and Data().CanViewFriends(f) then Friends.ShowFriendsOf(f) else Friends.HideFriendsOf() end
    end
end

local function picked()
    for _, f in ipairs(Friends.list or {}) do if f.id == Friends.picked then return f end end
end

-- A friend's line: the account, then their character (with the faction's banner when
-- that's on). dim: gone or elsewhere, so the name goes quiet.
function Friends.Title(f)
    local dim = f.status == "off" or (ns.Setting("friendDim") == true and Friends.Away(f))
    local text = f.account
    if f.char then text = text .. "  " .. Friends.FactionIcon(f.faction) .. (dim and f.char or Rows().Named(f.char, f.class)) end
    return text, dim
end

-- What the card beside the list shows for the picked friend: who, what they play and
-- where, what they said, and only the buttons that apply (Invite when the game would let
-- it, else why not; Whisper, which reaches an offline friend too). A friend is already a friend, so no Add friend here:
-- that one is the button beside the search box.
function Friends.Spec(f)
    local _, dim = Friends.Title(f)
    local ink = Style.INK
    local buttons = {}
    if Friends.CanInvite(f) then
        -- On two or more characters you could invite, it opens the menu of them (more).
        buttons[#buttons + 1] = { text = Friends.InviteWord(f), primary = true, more = (Data().Invitable(f)) > 1,
            onClick = function(b) Friends.Invite(b, picked() or f) end }
    end
    if Data().CanSummon(f) then
        buttons[#buttons + 1] = { text = Data().SummonWord(), off = not Data().SummonReady(f), onClick = function() Data().Summon(f) end }
    end
    buttons[#buttons + 1] = { text = WHISPER or L["Whisper"], whisper = Data().FriendWho(f), onClick = function() Data().WhisperFriend(picked()) end }
    local rows = {}
    local function add(label, value, color)
        if value and value ~= "" then rows[#rows + 1] = { label = label, value = value, color = color } end
    end
    add(nil, ns.Window.STATUS_WORD[f.status], ns.Window.StatusColor(f.status))
    if f.status == "off" then add(nil, f.lastOnline and string.format(L["Last online %s"], Data().Ago(f.lastOnline)) or nil, ink.LABEL) end
    -- What the game gives for a friend with no character (Battle.net, another game,
    -- offline): the game they're in, and their BattleTag under the name.
    if not f.char and f.game and f.status ~= "off" then add(nil, string.format(L["Playing %s"], f.game), ink.LABEL) end
    if f.char then
        add(LEVEL or L["Level"], f.level and tostring(f.level))
        add(L["Race"], f.race)
        add(L["Zone"], f.zone)
        local word = Friends.FactionWord(f.faction)
        add(L["Faction"], word)
        add(L["Server"], f.ruleset)
    end
    local others, n = Friends.Others(f)
    if others then rows[#rows + 1] = { label = L["Also playing"], value = others, lines = n } end
    add(L["Note"], f.note)
    add(SOCIAL_UI_BATTLE_NET_FRIEND_TAGS_LABEL or L["Tags"], Data().TagWords(f))
    if f.broadcast then
        add(nil, "\"" .. f.broadcast .. "\"" .. (f.broadcastAgo and (" · " .. Data().Ago(f.broadcastAgo)) or ""), ink.LABEL)
    end
    add(nil, Data().InviteBlock(f), ink.BAD)
    local icon
    if f.class and DUI.ClassIcon then icon = { DUI.ClassIcon(f.class, f.guid) } end
    local r, g, b = 1, 1, 1
    if f.char and not dim and f.class then r, g, b = Style.ClassTextColor(f.class) end
    -- A Battle.net name can be a protected string, so the badge's letter comes from the
    -- BattleTag before the #, which is plain.
    local initial = f.char or (f.tag and f.tag:match("^[^#]+"))
    return { icon = icon, initial = initial, title = f.char or f.account, color = f.char and not dim and { r, g, b } or (dim and ink.OFF or ink.VALUE),
        sub = f.char and f.account or f.tag, rows = rows, buttons = buttons }
end

function Friends.PaintDetail()
    local page = Friends.page
    if not (page and page.detail) then return end
    local f = picked()
    return page.detail:Set(f and Friends.Spec(f) or nil)
end

-- The card open or closed: the search box and its Add friend button keep to the list's
-- side, and the list's right edge moves off the card.
function Friends.Fit(page, p)
    local room = ns.Detail.SPAN * p
    local right = Friends.EDGE + room
    page.add:ClearAllPoints()
    page.add:SetPoint("TOPRIGHT", page, "TOPRIGHT", -right, -10)
    page.stack.scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -page.stack.side - room, ns.Detail.REST)
end

-- Someone you can't play with right now: in another game, or on another ruleset.
function Friends.Away(f)
    return f.status ~= "off" and (not f.inGame or not Data().SameRuleset(f.realm))
end

function Friends.FactionIcon(faction)
    local file = faction and ns.Setting("friendFactions") == true and Friends.FACTION_ICON[faction]
    if not file then return "" end
    local n = Friends.FACTION_SIZE
    return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t ", file, n, n)
end

function Friends.Filter(id)
    Friends.filter = id
    for k, b in pairs(Friends.page.chips) do b.SetOn(k == id) end
    Friends.Render(nil, true)
end

local function matches(f, q)
    if Friends.filter == "online" and f.status == "off" then return false end
    if Friends.more and not Friends.more.Keep(f) then return false end
    if Friends.filter == "game" and not (f.inGame and Data().SameRuleset(f.realm)) then return false end
    if q == "" then return true end
    local hay = string.lower(table.concat({ f.account or "", f.tag or "", f.char or "", f.zone or "", f.ruleset or "", f.note or "" }, " "))
    return hay:find(q, 1, true) ~= nil
end

local function friendRow(s, f)
    local off = f.status == "off"
    local text, dim = Friends.Title(f)
    local b = Rows().Row(s, { kind = "friend", height = Friends.ROW, friend = f, text = text, id = "friend:" .. tostring(f.id),
        color = dim and Style.INK.OFF or Style.INK.VALUE, sub = Friends.Sub(f), subColor = dim and Style.INK.OFF or Style.INK.LABEL,
        dot = ns.Window.StatusColor(f.status), picked = f.id == Friends.picked,
        -- A quick Invite at the row's right end, when that friend can be invited now
        -- (the panel's Invite does the same for the picked row).
        action = Friends.CanInvite(f) and { tip = Friends.InviteWord(f), onClick = function(row) Friends.Invite(row.action or row, f) end } or nil,
        onClick = function() pick(Friends.picked ~= f.id and f.id or nil) end,
        onMenu = function(row) Friends.Menu(row, f) end,
        onEnter = function(row) Friends.Tip(row, f) end })
    Friends.rows[#Friends.rows + 1] = b
    -- Came online since the last paint: run a soft light across.
    local was = Friends.seen[f.id]
    if was == "off" and not off then Win.Parts.Shine(b) end
    return b
end

-- An ignored character, or a Battle.net account blocked (blockedID): the game's Ignore
-- list holds both, each with its own way back.
local function ignoredRow(s, name, blockedID)
    return Rows().Row(s, { kind = "ignored", height = Friends.IGNORED, text = name, color = Style.INK.OFF,
        id = (blockedID and "blocked:" or "ignored:") .. name,
        onMenu = function(row)
            local word = blockedID and L["Stop blocking"] or L["Stop ignoring"]
            W().OpenMenu(row, { "unignore" }, { unignore = word }, nil, function()
                if blockedID then Data().Unblock(blockedID) else Data().Unignore(name) end
            end, nil, { atCursor = true })
        end,
        onEnter = function(row)
            if not GameTooltip then return end
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            DUI.Tips.Clear()
            DUI.Tips.Title(name)
            DUI.Tips.Sub(blockedID and L["Blocked on Battle.net"] or L["Ignored"])
            DUI.Tips.Hint(blockedID and L["Right-click: stop blocking"] or L["Right-click: stop ignoring"])
            DUI.Tips.Flush(GameTooltip)
            GameTooltip:Show()
        end })
end

-- keep: a refill (a toggle, a friend's change) keeps the scroll position.
-- keep: refresh of the open list (events, a toggle); ease: the search changed.
-- Either way friends that stay glide to their new spot (one coming online moves up to
-- Online) and new ones fade in.
-- The chips show only when switched on; the list moves up into their room when not.
local function layChips(page)
    local on = ns.Setting("friendChips") == true
    if not on then Friends.filter = "all" end
    for id, b in pairs(page.chips) do
        b:SetShown(on)
        b.SetOn(Friends.filter == id)
    end
    page.stack.scroll:SetPoint("TOPLEFT", page, "TOPLEFT", page.stack.side, -(on and Friends.TOP or Friends.CHIPS_Y))
end

function Friends.Render(keep, ease)
    local page = Friends.page
    if not (page and page:IsShown()) then return end
    layChips(page)
    local s = page.stack
    local at = keep and s:Scrolled()
    local spots = (keep or ease) and s:Spots() or nil
    local q = string.lower(page.search:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local all = Data().Friends()
    Friends.list = all
    local fav, on, off = {}, {}, {}
    for _, f in ipairs(all) do
        if matches(f, q) then
            if f.favorite then fav[#fav + 1] = f elseif f.status ~= "off" then on[#on + 1] = f else off[#off + 1] = f end
        end
    end
    s:Begin()
    Friends.rows = {}
    local function count(list)
        local n = 0
        for _, f in ipairs(list) do if f.status ~= "off" then n = n + 1 end end
        return n
    end
    local render = Friends.Render
    if #fav > 0 then
        if not Friends.Head(s, "favorites", L["Favorites@@friends"], string.format(L["%d / %d"], count(fav), #fav), Friends.folds, render) then
            for _, f in ipairs(fav) do friendRow(s, f) end
        end
    end
    if #on > 0 or q == "" then
        if not Friends.Head(s, "online", L["Online"], tostring(#on), Friends.folds, render) then
            for _, f in ipairs(on) do friendRow(s, f) end
        end
    end
    if #off > 0 then
        if not Friends.Head(s, "offline", L["Offline"], tostring(#off), Friends.folds, render) then
            for _, f in ipairs(off) do friendRow(s, f) end
        end
    end
    local everyone = q == "" and not (Friends.more and Friends.more.Any())
    local ignored = everyone and Data().Ignores() or {}
    local blocked = everyone and Data().Blocked() or {}
    -- Retail's section is always there: it's where you ignore someone from.
    if #ignored + #blocked > 0 or (everyone and DUI.IS_RETAIL) then
        if not Friends.Head(s, "ignored", L["Ignored"], tostring(#ignored + #blocked), Friends.folds, render) then
            if DUI.IS_RETAIL then
                Rows().Row(s, { kind = "ignored", height = Friends.IGNORED, id = "ignore:add", text = BLOCK_PLAYER or L["Ignore a player..."],
                    color = Style.INK.LABEL, onClick = function() Friends.Block() end })
            end
            for _, name in ipairs(ignored) do ignoredRow(s, name) end
            for _, b in ipairs(blocked) do ignoredRow(s, b.name, b.id) end
        end
    end
    page.pieces = s:End()
    if at then s:ScrollTo(at) end
    s:Ease(spots)
    Friends.seen = {}
    for _, f in ipairs(all) do Friends.seen[f.id or 0] = f.status end
    local still = picked()
    if not still then Friends.picked = nil end
    local none = #fav + #on + #off == 0
    -- Friends turned off for this account, or no Battle.net: say so, as the game's list does.
    local off = Data().FriendsOff()
    local gone = not off and not Data().Connected()
    page.note:SetShown(none or off or gone)
    page.note:SetText(off and string.format(SOCIAL_TAB_UNAVAILABLE or L["%s is unavailable."], FRIENDS or L["Friends"])
        or gone and (BATTLENET_UNAVAILABLE or L["Battle.net is unavailable."])
        or (q ~= "" or (Friends.more and Friends.more.Any())) and L["No friends match."] or L["No friends yet."])
    page.add.SetOff(off)
    Friends.PaintDetail()
end

function Friends.Build(page)
    Friends.page = page
    Friends.seen = {}
    page.search = W().Input(page, { search = true, hint = L["Search friends..."], maxLetters = 64,
        onChange = function() Friends.Render(nil, true) end })
    -- Add friend: a square button beside the search (it adds someone new, so it isn't
    -- about the picked row).
    -- Off while the game turns friends off for this account, its hover saying so.
    page.add = W().IconButton(page, "ui-plus.png", function()
        return L["Add friend"], Data().FriendsOff() and (ADDING_FRIENDS_DISABLED or L["Adding friends is turned off."]) or nil
    end, function()
        Friends.AskAdd()
    end, W().INPUT_H)
    page.add:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Friends.EDGE, -10)
    page.search:SetPoint("TOPLEFT", page, "TOPLEFT", Friends.EDGE, -10)
    local last = page.add
    if DUI.IS_RETAIL then
        Friends.more = ns.Filter.New(page, filterGroups, function() Friends.Render(nil, true) end)
        page.filter = Friends.more.button
        page.filter:SetPoint("TOPRIGHT", page.add, "TOPLEFT", -6, 0)
        last = page.filter
        DUI.RegisterEvent("VIEW_HOUSES_LIST_RECIEVED", function(_, houses) showHouses(houses) end)
        for _, e in ipairs({ "SOCIAL_QUEUE_UPDATE", "BATTLE_NET_FRIEND_TAG_ENABLED_STATUS_UPDATED" }) do
            DUI.RegisterEvent(e, function() ns.Window.Refresh("friends") end)
        end
    end
    page.search:SetPoint("TOPRIGHT", last, "TOPLEFT", -6, 0)
    page.chips = {}
    local x = Friends.EDGE
    for _, id in ipairs(Friends.FILTERS) do
        local b = W().Chip(page, Friends.FILTER_WORD[id])
        b.FitWidth()
        b:SetPoint("TOPLEFT", page, "TOPLEFT", x, -Friends.CHIPS_Y)
        b:SetScript("OnClick", function() Friends.Filter(id) end)
        b.SetOn(Friends.filter == id)
        page.chips[id] = b
        x = x + b:GetWidth() + W().CHIP_GAP
    end
    page.stack = Win.Parts.Stack(page, { top = Friends.TOP, bottom = ns.Detail.REST })
    page.note = Style.Text(page, Style.SIZE.body, "CENTER")
    page.note:SetPoint("CENTER", page, "CENTER", 0, 0)
    Style.InkText(page.note, "LABEL")
    page.note:Hide()
    page.detail = ns.Detail.New(page, { refill = function() Friends.Render(true) end,
        side = function(open) ns.Window.SetSide("friends", open) end, fit = function(p) Friends.Fit(page, p) end })
    DUI.RegisterEvent("BN_REQUEST_FOF_SUCCEEDED", function()
        local fof = Friends.fof
        if not (fof and fof.friend) then return end
        fof.waiting = nil
        Friends.RenderFriendsOf(true)
    end)
    -- Off Battle.net their friends can't be shown: back to the card, as the game closes its window.
    DUI.RegisterEvent("BN_DISCONNECTED", function() if Friends.fof and Friends.fof.friend then Friends.HideFriendsOf() end end)
    -- GROUP_ROSTER_UPDATE: a friend who joins the group has no Invite any more.
    for _, e in ipairs({ "BN_FRIEND_LIST_SIZE_CHANGED", "BN_FRIEND_INFO_CHANGED", "BN_CONNECTED", "BN_DISCONNECTED",
        "IGNORELIST_UPDATE", "BN_BLOCK_LIST_UPDATED", "BN_CUSTOM_MESSAGE_CHANGED", "FRIENDLIST_UPDATE", "GROUP_ROSTER_UPDATE" }) do
        DUI.RegisterEvent(e, function() ns.Window.Refresh("friends") end)
    end
end

-- A friend's friends, on the card's back (the game's FriendsFriendsFrame): "‹ Name" back
-- to the card, the friend's name, chips for its three views, and the list. Someone you
-- can ask has the row's "+" (one click sends the request, as the game's Send request
-- after picking); a mutual friend or one already asked is dimmed and says so.
Friends.FOF_VIEWS = { "all", "potential", "mutual" }
DUI.WithLanguage(function()
    Friends.FOF_WORD = { all = FRIENDS_FRIENDS_CHOICE_EVERYONE or L["Everyone"],
        potential = FRIENDS_FRIENDS_CHOICE_POTENTIAL or L["Potential"], mutual = FRIENDS_FRIENDS_CHOICE_MUTUAL or L["Mutual"] }
end)
Friends.FOF_ROW = 28
Friends.FOF_PAD = 12
Friends.FOF_TOP = 92   -- the list starts under the back link, the name and the chips

local function buildFriendsOf(page)
    local d = page.detail
    local back = d.back
    local fof = { view = "all", requested = {} }
    Friends.fof = fof
    local P = Friends.FOF_PAD
    -- Back: the shared down chevron turned to point left, then the friend's name.
    fof.arrow = W().Icon(back, "ui-chevron.png", 10, Style.INK.LABEL)
    fof.arrow:SetRotation(-math.pi / 2)
    fof.arrow:SetPoint("TOPLEFT", back, "TOPLEFT", P, -(P + 5))
    fof.back = W().Link(back, Style.SIZE.small)
    fof.back:SetPoint("TOPLEFT", back, "TOPLEFT", P + 14, -P)
    fof.back:SetScript("OnClick", function() Friends.HideFriendsOf() end)
    fof.title = Style.Text(back, Style.SIZE.body, "LEFT")
    fof.title:SetPoint("TOPLEFT", back, "TOPLEFT", P, -(P + 26))
    fof.title:SetPoint("RIGHT", back, "RIGHT", -P, 0)
    fof.title:SetWordWrap(false)
    Style.InkText(fof.title, "VALUE")
    fof.chips = {}
    local x = P
    for _, id in ipairs(Friends.FOF_VIEWS) do
        local b = W().Chip(back, Friends.FOF_WORD[id])
        b.FitWidth()
        b:SetPoint("TOPLEFT", back, "TOPLEFT", x, -(P + 50))
        b:SetScript("OnClick", function()
            fof.view = id
            Friends.RenderFriendsOf(true)
        end)
        fof.chips[id] = b
        x = x + b:GetWidth() + W().CHIP_GAP
    end
    fof.stack = Win.Parts.Stack(back, { top = Friends.FOF_TOP, bottom = P, side = 4 })
    -- The card's width is known: a turned-over back measured before it shows would read none.
    fof.stack.wide = ns.Detail.W - 8
    fof.note = Style.Text(back, Style.SIZE.body, "CENTER")
    fof.note:SetPoint("TOP", back, "TOP", 0, -(Friends.FOF_TOP + 24))
    fof.note:SetWidth(ns.Detail.W - 2 * P)
    Style.InkText(fof.note, "LABEL")
    return fof
end

function Friends.RenderFriendsOf(ease)
    local fof = Friends.fof
    if not (fof and fof.friend) then return end
    for id, b in pairs(fof.chips) do b.SetOn(fof.view == id) end
    local s = fof.stack
    local spots = ease and s:Spots() or nil
    local list = fof.waiting and {} or Data().FriendsOf(fof.friend, fof.view)
    s:Begin()
    for _, p in ipairs(list) do
        local asked = fof.requested[p.id] == true
        local dim = p.mutual or asked
        -- Mutual says so outside the Mutual view, where it would say nothing.
        local word = (p.mutual and fof.view ~= "mutual") and (FRIENDS_FRIENDS_MUTUAL_TEXT or L["mutual"])
            or (asked and (FRIENDS_FRIENDS_REQUESTED_TEXT or L["requested"])) or nil
        local b = Rows().Row(s, { kind = "fof", height = Friends.FOF_ROW, text = p.name, id = "fof:" .. p.id,
            color = dim and Style.INK.OFF or Style.INK.VALUE, value = word, valueColor = Style.INK.OFF,
            action = (not dim) and { icon = "ui-plus.png", tip = L["Send friend request"], onClick = function(row)
                fof.requested[p.id] = true
                Data().RequestFriend(p.id)
                Friends.RenderFriendsOf(true)
            end } or nil })
        if fof.shine == p.id then Win.Parts.Shine(b) end
    end
    fof.shine = nil
    s:End()
    s:Ease(spots)
    fof.note:SetShown(#list == 0)
    fof.note:SetText(fof.waiting and L["Asking Battle.net..."] or L["No friends match."])
end

-- Turn the card over to this friend's friends (asked from Battle.net each time, as the
-- game's window does when it opens).
function Friends.ShowFriendsOf(f)
    local page = Friends.page
    if not (page and Data().CanViewFriends(f)) then return end
    if Friends.picked ~= f.id then
        Friends.picked = f.id
        for _, b in ipairs(Friends.rows or {}) do Rows().Pick(b, b.spec.friend.id == f.id) end
        Friends.PaintDetail()
    end
    local fof = Friends.fof or buildFriendsOf(page)
    local same = fof.friend and fof.friend.id == f.id
    fof.friend = f
    if not same then fof.view, fof.requested = "all", {} end
    fof.waiting = true
    fof.back.SetLabel(f.char or f.account)
    fof.title:SetText(string.format(FRIENDS_FRIENDS_HEADER or L["%s's friends"], f.account))
    Friends.RenderFriendsOf()
    page.detail:Flip(true)
    Data().AskFriendsOf(f)
end

function Friends.HideFriendsOf()
    local page = Friends.page
    if page and page.detail then page.detail:Flip(false) end
    if Friends.fof then Friends.fof.friend = nil end
end

-- The game's Ignore list key (ToggleIgnorePanel): the ignored players unfolded and in view.
function Friends.ShowIgnored()
    local page = Friends.page
    if not (page and page:IsShown()) then return end
    Friends.folds.ignored = nil
    Friends.Render(true)
    local head = page.stack.heads and page.stack.heads.ignored
    if head and head:IsShown() and type(head.stackY) == "number" then page.stack:ScrollTo(head.stackY) end
end

function Friends.Fill(page)
    Friends.Render()
end

function Friends.Pieces(page)
    local out = { page.search, page.add }
    if ns.Setting("friendChips") == true then
        for _, id in ipairs(Friends.FILTERS) do out[#out + 1] = page.chips[id] end
    end
    for i, p in ipairs(page.pieces or {}) do
        if i > 12 then break end
        out[#out + 1] = p
    end
    return out
end
