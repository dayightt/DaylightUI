-- The card of the group picked on retail's Find a group pages: everything the game's own
-- tooltip says about it, then your roles, a note to the leader and the button. The note
-- is the game's own box on loan, as only that one goes to the leader.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Parts = DUI.Win.Parts
local Retail = ns.Retail
local Queue, Groups, Card = Retail.Queue, Retail.Groups, Retail.Card
local ask, plain = ns.Data.Ask, ns.Data.Plain

local Apply = { W = Card.W, NOTE = 30, SIDE = 70 }
Retail.SignUp = Apply

local function hex(r, g, b) return Retail.Find.Hex(r, g, b) end
local function inClass(token, text) return hex(Style.ClassTextColor(token)) .. text .. "|r" end
local function colored(c, text) return type(c) == "table" and c.r and hex(c.r, c.g, c.b) .. text .. "|r" or text end
-- The client counts the Horde as 0 and the Alliance as 1.
local function faction(id)
    if id == 0 then return FACTION_HORDE or L["Horde"] end
    if id == 1 then return FACTION_ALLIANCE or L["Alliance"] end
end
Apply.Faction = faction

-- What the group says about itself ------------------------------------------------------

-- Discord, the game's own voice, or what the leader typed. nil without any.
function Apply.Voice(g)
    local mode = g.voiceMode
    if not mode or mode == 0 then return nil end
    local label = type(LFGVoiceChatUtil) == "table" and LFGVoiceChatUtil.GetVoiceModeLabel(mode)
    return label or L["Voice chat"]
end

function Apply.NoWhisper(g)
    local app = Groups.State(g).app
    if app == "applied" or app == "invited" then return L["The leader's name isn't known yet."] end
    return LFG_LIST_MUST_SIGN_UP_TO_WHISPER or L["Sign up first to whisper the leader."]
end

-- "++12": a plus for each level the key went up, none for a run out of time.
function Apply.Level(info) return string.rep(GROUPFINDER_PLUS or "+", plain(info.bestLevelIncrement) or 0) .. (plain(info.bestRunLevel) or 0) end

-- "++12 Altar of Fangs", the name in the color of that run. score: what the game takes the
-- color from, the run's level for a leader and its score for someone who signed up.
local function run(info, score)
    if type(info) ~= "table" or not plain(info.mapName) then return nil end
    return Apply.Level(info) .. " " .. colored(C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor(score or plain(info.bestRunLevel) or 0), info.mapName)
end
Apply.Run = run

-- Everyone in it, or nil when the client only gives numbers.
function Apply.Members(g)
    local T = Enum.LFGListDisplayType
    local kind = g.info and g.info.displayType
    if kind ~= T.ClassEnumerate and kind ~= T.RoleEnumerate then return nil end
    local out, leaver = {}, false
    for i = 1, g.numMembers or 0 do
        local m = ask("GetSearchResultPlayerInfo", g.id, i)
        if type(m) ~= "table" or DUI.IsSecret(m) then return nil end
        leaver = leaver or plain(m.isLeaver) == true
        local role = plain(m.assignedRole)
        if role then
            out[#out + 1] = { role = role, class = plain(m.classFilename), name = plain(m.className) or "", spec = plain(m.specName),
                leader = plain(m.isLeader) == true, leaver = plain(m.isLeaver) == true }
        end
    end
    return #out > 0 and #out == g.numMembers and out or nil, leaver
end

local function friends(g)
    local a, b, c = ask("GetSearchResultFriends", g.id)
    local out = {}
    local function add(list, code)
        for _, name in ipairs(type(list) == "table" and list or {}) do
            if plain(name) then out[#out + 1] = (code or "") .. name .. (code and "|r" or "") end
        end
    end
    local guild = type(ChatTypeInfo) == "table" and ChatTypeInfo.GUILD
    add(a, FRIENDS_BNET_NAME_COLOR_CODE)
    add(b, FRIENDS_WOW_NAME_COLOR_CODE)
    add(c, guild and hex(guild.r, guild.g, guild.b))
    return out
end

local function memberName(m)
    local name = m.spec and m.spec ~= "" and string.format(LFG_LIST_TOOLTIP_CLASS_ROLE or "%s %s", m.name, m.spec) or m.name
    return W.RoleText(m.role, 14) .. " " .. inClass(m.class, name)
end

-- Says it all through `to`: Line(label, value, ink), Text(text, ink), Head(text, value), Rio(what Raider.IO knows).
-- The card and the tooltip both draw from here, so neither can miss a line.
function Apply.Describe(g, to)
    local info = g.info or {}
    if g.isDelisted then to.Text(LFG_LIST_ENTRY_DELISTED or L["This group is no longer listed."], "BAD") end
    if (g.requiredDungeonScore or 0) > 0 then to.Line(L["Rating needed"], g.requiredDungeonScore .. "+") end
    if (g.requiredPvpRating or 0) > 0 then to.Line(L["PvP rating needed"], g.requiredPvpRating .. "+") end
    if (g.requiredItemLevel or 0) > 0 then to.Line(info.isPvpActivity and L["PvP item level"] or L["Item level"], g.requiredItemLevel .. "+") end
    if info.useHonorLevel and (g.requiredHonorLevel or 0) > 0 then to.Line(L["Honor level"], g.requiredHonorLevel .. "+") end

    local other = g.leaderFactionGroup and faction(g.leaderFactionGroup)
    if g.leaderName then
        local name = inClass(g.leaderClass, g.leaderName)
        local mine = type(PLAYER_FACTION_GROUP) == "table" and PLAYER_FACTION_GROUP[g.leaderFactionGroup] == UnitFactionGroup("player")
        to.Line(LEADER or L["Leader"], other and not mine and name .. " (" .. other .. ")" or name)
    end
    if info.isMythicPlusActivity and g.leaderOverallDungeonScore then
        local score = g.leaderOverallDungeonScore
        to.Line(L["Leader's rating"], colored(C_ChallengeMode.GetDungeonScoreRarityColor(score), tostring(score)))
        local here = type(g.leaderDungeonScoreInfo) == "table" and run(g.leaderDungeonScoreInfo[1])
        if here then to.Line(L["Best here"], here) end
        local best = run(g.leaderBestDungeonScoreInfo)
        if best then to.Line(L["Best run"], best) end
    end
    local pvp = info.isRatedPvpActivity and type(g.leaderPvpRatingInfo) == "table" and g.leaderPvpRatingInfo[1]
    if type(pvp) == "table" and plain(pvp.rating) then
        local tier = type(PVPUtil) == "table" and PVPUtil.GetTierName(pvp.tier)
        to.Line(plain(pvp.activityName) or L["Leader's rating@@PvP"], tier and pvp.rating .. "  " .. tier or tostring(pvp.rating))
    end

    local voice = Apply.Voice(g)
    if voice then to.Line(VOICE_CHAT or L["Voice"], voice) end
    local style = ns.Data.PlaystyleWord(g.generalPlaystyle)
    if style then
        local c = ns.Data.PlaystyleInk(g.generalPlaystyle)
        to.Line(GROUP_FINDER_FILTER_PLAYSTYLE or L["Playstyle"], c and Parts.Hex(c) .. style .. "|r" or style)
    end
    if g.newPlayerFriendly then to.Text(L["New player friendly"], "GOOD") end
    local category = info.categoryID and ask("GetLfgCategoryInfo", info.categoryID)
    if other and g.crossFactionListing == false and info.allowCrossFaction and type(category) == "table" and category.allowCrossFaction then
        to.Line(L["Only for"], other)
    end
    if g.age then to.Line(L["Open for"], ns.Rows.Age(g.age + GetTime() - g.read)) end
    if g.autoAccept then to.Text(LFG_LIST_TOOLTIP_AUTO_ACCEPT or L["You join right away."], "GOOD") end

    local list = friends(g)
    if #list > 0 then to.Line(#list > 1 and L["Friends inside"] or L["Friend inside"], table.concat(list, ", ")) end

    -- A category outside dungeons and raids asks for nothing.
    local here = type(g.leaderDungeonScoreInfo) == "table" and g.leaderDungeonScoreInfo[1]
    local known = Retail.RaiderIO.Read(g.leaderName, g.act, g.info, g.leaderOverallDungeonScore, { here or false, g.leaderBestDungeonScoreInfo })
    if known then to.Rio(known) end

    local members, leaver = Apply.Members(g)
    to.Head(MEMBERS or L["Members"], tostring(g.numMembers or 0))
    if members then
        for _, m in ipairs(members) do
            local tag = {}
            if m.leader then tag[1] = LEADER or L["Leader"] end
            if m.leaver then tag[#tag + 1] = Parts.Hex(Style.INK.BAD) .. L["Left a key"] .. "|r" end
            to.Line(memberName(m), table.concat(tag, ", "), "LABEL")
        end
        for _, p in ipairs(Retail.Find.Places(g)) do
            if p.open and p.open ~= "any" then to.Line(W.RoleText(p.open, 14) .. " " .. string.format(L["%s wanted"], Retail.RoleName(p.open)), nil, nil, true) end
        end
    else to.Counts(g.counts) end
    if leaver then to.Text(MYTHIC_PLUS_DESERTER_GROUP_WARNING or L["Someone in this group left a key early."], "BAD") end

    local bosses = ask("GetSearchResultEncounterInfo", g.id)
    if type(bosses) == "table" and #bosses > 0 then
        local all = Retail.Find.Bosses(g.info)
        to.Head(L["Bosses down"], all and all >= #bosses and #bosses .. " / " .. all or tostring(#bosses))
        for _, name in ipairs(bosses) do if plain(name) then to.Text(name, "OFF", true) end end
    end
end

-- The words of the group: its note, else what the quest it is for says.
local function noteOf(g)
    if g.censored then return CENSORED_LFG_COMMENT or L["The note is hidden."], true end
    local note = g.note
    if DUI.IsSecret(note) then return note, false end
    if note == "" and g.questID and type(LFGListUtil_GetQuestDescription) == "function" then
        local ok, text = DUI.SafeReturn(LFGListUtil_GetQuestDescription, g.questID)
        note = ok and plain(text) or ""
    end
    return note ~= nil and note ~= "" and note or nil, true
end

local function counts(c)
    local out = {}
    for i, role in ipairs(Queue.ROLES) do out[i] = W.RoleText(role, 16) .. " " .. (c[role] or 0) end
    return table.concat(out, "    ")
end

-- The row's tooltip, into DUI.Tips.
function Apply.Tip(g)
    if g.censored then Tips.Title(CENSORED_LFG_GROUP_NAME or L["Group name hidden"], unpack(Style.INK.BAD))
    elseif not DUI.IsSecret(g.title) then Tips.Title(g.title) end
    Tips.Sub(Groups.Place(g))
    local note, known = noteOf(g)
    if note and known then Tips.Text('"' .. note .. '"') end
    Apply.Describe(g, {
        Line = function(label, value, role) Tips.Line(label, value, Style.INK[role or "VALUE"]) end,
        Text = function(text, role) Tips.Text(text, Style.INK[role or "TEXT"]) end,
        Head = function(text, value) Tips.Gap(); Tips.Line(text, value) end,
        Counts = function(c) Tips.Text(counts(c), Style.INK.VALUE) end,
        Rio = Retail.RaiderIO.Tip,
    })
end

-- The note box --------------------------------------------------------------------------------

local function dialog()
    local d = _G.LFGListApplicationDialog
    return type(d) == "table" and d or nil
end

-- What is typed for one dungeon isn't sent to the group of another.
function Apply.About(g)
    local id = g.act
    if id == Apply.act then return end
    Apply.act = id
    ask("ClearApplicationTextFields")
end

local function noteBox(card)
    local lent
    local box = Retail.Holder(card, Apply.NOTE, function() return lent end)
    box:SetWidth(Card.W - 2 * Card.SIDE)
    box.hint:SetPoint("LEFT", box, "LEFT", 10, 0)
    box.hint:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.hint:SetText(LFG_LIST_NOTE_TO_LEADER or L["Note to the leader"])
    local function empty(e)
        local text = plain(e:GetText())
        box.hint:SetShown(text == nil or text == "")
    end
    lent = Retail.Lend(box, { insets = { 9, 7, 9, 5 }, get = function() local d = dialog(); return d and d.Description or nil end,
        edit = function(f) return f.EditBox end,
        given = function(e, home)
            home.width, home.bar = e:GetWidth(), home.frame.ScrollBar and home.frame.ScrollBar:GetAlpha()
            e:SetWidth(Card.W - 2 * Card.SIDE - 18)
            if home.bar then home.frame.ScrollBar:SetAlpha(0) end
            Style.DressText(e, Style.SIZE.body)
            empty(e)
        end,
        taken = function(e, home)
            e:SetWidth(home.width)
            if home.bar then home.frame.ScrollBar:SetAlpha(home.bar) end
        end,
        scripts = { OnEnterPressed = function(e) e:ClearFocus() end },
        after = { OnTextChanged = empty, OnEditFocusGained = function() box.Ease() end, OnEditFocusLost = function() box.Ease() end } })
    box.lent = lent
    return box
end

-- The card ------------------------------------------------------------------------------------------

local function makeNote(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.text = Style.Text(b, Style.SIZE.body, "LEFT")
    return b
end

-- Someone's words on a card, in quotes. A secret note is shown as it is.
function Apply.Quote(body, note, dim)
    local known = not DUI.IsSecret(note)
    if known and (note == nil or note == "") then return end
    local b = body:Piece("quote", makeNote, 18, 2, "quote")
    Groups.Say(b.text, known and '"' .. note .. '"' or note)
    b.text:ClearAllPoints()
    b.text:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.text:SetWidth(Card.W - 2 * Card.SIDE)
    b.text:SetMaxLines(5)
    Style.InkText(b.text, dim and "OFF" or "VALUE")
    -- A note hidden in a fight has no height that could be read: room for two lines.
    local h = known and b.text:GetStringHeight() or 32
    body:Grow(b, (type(h) == "number" and h > 0 and math.ceil(h) or 16) + 4)
end

local function rolesNow()
    local can = { ask("GetAvailableRoles") }
    local saved = type(GetLFGRoles) == "function" and { GetLFGRoles() } or {}
    local out = { frozen = false }
    for i, role in ipairs(Queue.ROLES) do
        out[role] = { role = role, can = can[i] == true, class = true, on = can[i] == true and saved[i + 1] == true, works = 1, of = 1, why = {} }
    end
    return out
end

function Apply.New(page)
    local card
    local function go()
        local g = card.g
        if not g then return end
        local s = Groups.State(g)
        if s.cancel then
            if Groups.Leads() then Groups.Cancel(g) end
        elseif not s.on and not s.declined and Groups.Why(g) == nil then
            Apply.About(g)
            Groups.SignUp(g)
        end
    end
    card = Card.New(page, { roles = { only = true }, plain = true, slot = Apply.NOTE, onGo = go,
        side = { text = WHISPER or L["Whisper"], width = Apply.SIDE, onClick = function()
            if not (card.g and card.g.leaderName) then return end
            ns.Data.Whisper(card.g.leaderName)
        end } })
    card.warn:EnableMouse(true)
    card.warn:HookScript("OnEnter", function(b)
        W.Tooltip(b, MYTHIC_PLUS_DESERTER_FLAGGED or L["You left a key early."], MYTHIC_PLUS_DESERTER_GROUPS_AFFECTED or L["Other groups can see it for a while."])
    end)
    card.warn:HookScript("OnLeave", function() W.HideTooltip() end)
    card.note = noteBox(card)
    card.note:SetPoint("TOPLEFT", card.slot, "TOPLEFT", 0, 0)
    card.side:HookScript("OnEnter", function(b) if card.g and not card.g.leaderName then W.Tooltip(b, WHISPER or L["Whisper"], Apply.NoWhisper(card.g)) end end)
    card.side:HookScript("OnLeave", function() W.HideTooltip() end)
    card.show = W.Link(card)
    card.show.SetLabel(CENSORED_LFG_GROUP_SHOW or L["Show"])
    card.show:SetPoint("BOTTOMRIGHT", card.art, "BOTTOMRIGHT", -Card.SIDE, 24)
    card.show:SetScript("OnClick", function() if card.g then Retail.Find.Reveal(card.g) end end)

    local to = {
        Line = function(label, value, role)
            local b = card.Line(label, value, role)
            Style.InkText(b.label, "TEXT")
        end,
        Text = function(text, role, small)
            card.body:Text(text, { size = small and Style.SIZE.small or Style.SIZE.body, color = Style.INK[role or "TEXT"], gap = 4 })
        end,
        Head = function(text, value) card.body:Section(text .. "  " .. value) end,
        Counts = function(c) card.body:Text(counts(c), { color = Style.INK.VALUE, gap = 7 }) end,
        Rio = function(d) Retail.RaiderIO.Card(card, d, true) end,
    }

    local function button(g)
        local s = g and Groups.State(g)
        if not g then return SIGN_UP or L["Sign up"], Groups.Why(nil) end
        if g.hasSelf then return SIGN_UP or L["Sign up"], L["This is your own group."] end
        if s.cancel then
            local text = L["Cancel sign-up"]
            if s.ends then text = text .. "  ·  " .. DUI.FormatClock(math.max(0, s.ends - GetTime())) end
            return text, not Groups.Leads() and (LFG_LIST_APP_UNEMPOWERED or L["Only the leader can do that."]) or nil
        end
        if s.on or s.declined then return SIGN_UP or L["Sign up"], s.text end
        return SIGN_UP or L["Sign up"], Groups.Why(g)
    end

    function card.Pick(g) card.g = g end
    function card.Fill()
        local g, body = card.g, card.body
        local key = g and g.id or 0
        local at = card.key == key and body:Scrolled() or 0
        card.key = key
        body:Begin()
        card.show:SetShown(g ~= nil and g.censored == true)
        card.box:SetShown(g ~= nil)
        card.side:SetShown(g ~= nil)
        if g then
            local art, part = Retail.Find.Cover(g.info)
            card.Cover(art, g.censored and (CENSORED_LFG_GROUP_NAME or L["Group name hidden"]) or g.title, Groups.Place(g), part)
            Apply.Quote(body, (noteOf(g)), g.censored)
            Apply.Describe(g, to)
        else
            card.Cover(nil, L["Pick a group"], page.at and page.at.name or "")
            body:Text(L["Click a group to see who is in it, what it needs and to sign up."])
        end
        body:End()
        card.side.SetOff(g == nil or g.leaderName == nil)
        local s = g and Groups.State(g)
        local open = s ~= nil and not s.on and not s.declined and not g.isDelisted and not g.hasSelf
        -- Whatever you typed stays in sight, also when the group goes while you type.
        local typing = card.note.lent.On() and card.note.HasFocus()
        if open then Apply.About(g) end
        local show = (open or typing) and card.note.lent.Give()
        if not show then card.note.lent.Back() end
        local text, why = button(g)
        card.note:SetShown(show == true)
        card.Slot(show == true, g ~= nil)
        card.Foot(rolesNow(), open and Groups.Flagged(g) and (MYTHIC_PLUS_DESERTER_FLAGGED_SHORT or L["Groups see that you left a key early."]) or nil, text, why)
        if at > 0 then body:ScrollTo(at) end
    end
    function card.Tick()
        local g = card.g
        if g and Groups.State(g).ends then card.go.text:SetText((button(g))) end
    end
    function card.Leave() card.note.lent.Back() end
    return card
end
