-- The My group page of retail's group finder while your group is listed: the listing on
-- top, the people who signed up under it, and the card of the one picked. The rules are
-- the game's own (LFGList.lua, LFGListApplicationViewer_*).
--
-- In a boss fight sign-ups read secret, so one keeps what was last read about it.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Win = DUI.Win
local Parts = Win.Parts
local Retail = ns.Retail
local Data, Queue, Groups, Post, Card, Find, Apply = Retail.Data, Retail.Queue, Retail.Groups, Retail.Post, Retail.Card, Retail.Find, Retail.SignUp
local ask, plain = ns.Data.Ask, ns.Data.Plain

-- rows: the sign-ups in the game's order · seen: the ones no longer marked New · sent:
-- invited while the game hid what became of it
local Mine = { rows = {}, known = {}, seen = {}, sent = {} }
Retail.Applicants = Mine

local HOME = LE_PARTY_CATEGORY_HOME or 1
local STRIP, PIC, LINE, TOP = 66, 46, 30, 12
local ROW, ICON, ACTION = 52, 28, 180
-- The columns' widths, and the tighter ones for a small window.
local WIDE, TIGHT = { rating = 52, ilvl = 46, role = 28, gap = 11 }, { rating = 42, ilvl = 32, role = 24, gap = 5 }

local function global(name, ...)
    local fn = _G[name]
    if type(fn) == "function" then return fn(...) end
end
local function gameWords(key, fallback) return _G[key] or fallback end
local function ink(role, text) return Parts.Hex(Style.INK[role]) .. text .. "|r" end
local function colored(c, text) return type(c) == "table" and c.r and Find.Hex(c.r, c.g, c.b) .. text .. "|r" or text end

local function shown()
    local f = Retail.frame
    local page = f and f.pages.group
    return page and page:IsVisible() and page.mine:IsShown() and page.mine or nil
end

-- What the game knows --------------------------------------------------------------------

-- Leader or assistant: they see who signed up and answer.
function Mine.Answers()
    return global("UnitIsGroupLeader", "player", HOME) == true or global("UnitIsGroupAssistant", "player", HOME) == true or Groups.Leads()
end

local entry
local FIELDS = { "censored", "requiredItemLevel", "requiredDungeonScore", "requiredPvpRating", "voiceMode", "privateGroup", "questID", "autoAccept", "generalPlaystyle" }
-- Your listing as the page draws it, or nil. title can be secret: it only goes to SetText.
function Mine.Entry()
    local e = ask("GetActiveEntryInfo")
    if DUI.IsSecret(e) then return entry end
    if type(e) ~= "table" then entry = nil return nil end
    local was = entry or {}
    local out = { title = e.name, note = plain(e.comment) or was.note }
    for _, key in ipairs(FIELDS) do
        out[key] = plain(e[key])
        if out[key] == nil and DUI.IsSecret(e[key]) then out[key] = was[key] end
    end
    local ids = plain(e.activityIDs)
    out.act = ids and plain(ids[1]) or was.act
    out.info = Groups.Activity(out.act)
    entry = out
    return out
end

function Mine.Read(id)
    local was = Mine.known[id]
    local r = ask("GetApplicantInfo", id)
    if DUI.IsSecret(r) or type(r) ~= "table" then return was end
    local a = { id = id, note = r.comment, isNew = plain(r.isNew) == true, pending = plain(r.pendingApplicationStatus) }
    a.blind = DUI.IsSecret(r.applicationStatus)
    a.status = plain(r.applicationStatus) or was and was.status or "applied"
    a.n = plain(r.numMembers) or was and was.n or 1
    a.order = plain(r.displayOrderID) or was and was.order or math.huge
    a.was = was and was.members
    if not a.blind then Mine.sent[id] = nil end
    Mine.known[id] = a
    return a
end

-- One of them. The name can come later than the sign-up; until then it is nil.
function Mine.Member(a, i)
    a.members = a.members or {}
    if a.members[i] then return a.members[i] end
    local name, class, className, level, ilvl, honor, tank, healer, damage, role, relation, score, pvpIlvl, faction, _, spec, leaver = ask("GetApplicantMemberInfo", a.id, i)
    local m = { name = plain(name), class = plain(class), className = plain(className), level = plain(level), ilvl = plain(ilvl), honor = plain(honor),
        role = plain(role), relation = plain(relation), score = plain(score), pvpIlvl = plain(pvpIlvl), faction = plain(faction), leaver = plain(leaver) == true,
        offers = { TANK = plain(tank) == true, HEALER = plain(healer) == true, DAMAGER = plain(damage) == true } }
    local specName = plain(spec) and type(PlayerUtil) == "table" and PlayerUtil.GetSpecNameBySpecID and PlayerUtil.GetSpecNameBySpecID(spec)
    m.spec = plain(spec)
    m.specName = specName and specName ~= "" and specName or nil
    local was = a.was and a.was[i]
    if DUI.IsSecret(name) and was then m = was end
    a.members[i] = m
    return m
end

-- New ones last, then the order they came in.
local function sort(list)
    table.sort(list, function(a, b)
        if a.isNew ~= b.isNew then return b.isNew end
        if a.order ~= b.order then return a.order < b.order end
        return a.id < b.id
    end)
end

-- Reads the list again. keep: the order stays, so no row moves under the mouse.
function Mine.Refresh(keep)
    if not Data.Listed() then
        Mine.rows, Mine.known, Mine.seen, Mine.sent, entry = {}, {}, {}, {}, nil
        return
    end
    local ids = ask("GetApplicants")
    if DUI.IsSecret(ids) or type(ids) ~= "table" then return end
    local out, have = {}, {}
    for _, id in ipairs(ids) do
        local a = plain(id) and Mine.Read(id)
        if a then out[#out + 1] = a; have[id] = true end
    end
    sort(out)
    if keep then
        local at = {}
        for i, a in ipairs(Mine.rows) do at[a.id] = i end
        for i, a in ipairs(out) do at[a.id] = at[a.id] or #Mine.rows + i end
        table.sort(out, function(a, b) return at[a.id] < at[b.id] end)
    end
    for _, t in ipairs({ Mine.known, Mine.seen, Mine.sent }) do
        for id in pairs(t) do if not have[id] then t[id] = nil end end
    end
    Mine.rows = out
end

local WORDS = {
    invited = function() return gameWords("LFG_LIST_APP_INVITED", L["Invited"]), "GOOD" end,
    inviteaccepted = function() return gameWords("LFG_LIST_APP_INVITE_ACCEPTED", L["Invite accepted"]), "GOOD", true end,
    invitedeclined = function() return gameWords("LFG_LIST_APP_INVITE_DECLINED", L["Invite declined"]), "OFF", true end,
    declined = function() return gameWords("LFG_LIST_APP_DECLINED", L["Declined"]), "OFF", true end,
    timedout = function() return gameWords("LFG_LIST_APP_TIMED_OUT", L["Timed out"]), "OFF", true end,
    cancelled = function() return LFG_LIST_APP_CANCELLED or L["Canceled"], "OFF", true end,
}
WORDS.failed, WORDS.declined_full, WORDS.declined_delisted = WORDS.cancelled, WORDS.declined, WORDS.declined

-- { open: it waits for your answer · text, ink: what became of it · over: done for good }
function Mine.State(a)
    if a.status == "applied" and Mine.sent[a.id] then return { text = L["Invite sent"], ink = "GOOD" } end
    if a.status == "applied" and a.pending and a.pending ~= "applied" then return { text = L["Waiting..."], ink = "LABEL" } end
    local word = WORDS[a.status]
    if not word then return { open = true } end
    local text, role, over = word()
    return { text = text, ink = role, over = over }
end

local function size() return math.max(global("GetNumGroupMembers", HOME) or 0, 1) end
local function invited() return plain(ask("GetNumInvitedApplicantMembers")) or 0 end

-- Why they don't fit any more, or nil.
function Mine.Full(a)
    local info = entry and entry.info
    if not info then return nil end
    local most = info.maxNumPlayers or 0
    if most == 0 then most = MAX_RAID_MEMBERS or 40 end
    if size() + a.n > most then return gameWords("LFG_LIST_GROUP_TOO_FULL", L["Your group doesn't have room for them."]) end
    if size() + a.n + invited() > most then return gameWords("LFG_LIST_INVITED_APP_FILLS_GROUP", L["The people you already invited fill your group."]) end
end

-- What you do ------------------------------------------------------------------------------

local function call(name, ...) DUI.SafeCall(C_LFGList[name], ...) end

local function invite(id)
    call("InviteApplicant", id)
    local a = Mine.known[id]
    if a and a.blind then Mine.sent[id] = true end
end

function Mine.Invite(id)
    local a = Mine.known[id]
    if not (a and Mine.Answers() and Mine.State(a).open) or Mine.Full(a) then return end
    Mine.seen[id] = true
    if global("IsInRaid", HOME) ~= true and size() + a.n + invited() > (MAX_PARTY_MEMBERS or 4) + 1 then
        W.Ask({ key = "lfg:raid", text = LFG_LIST_CONVERT_TO_RAID_WARNING or L["That is more than a party holds. Make it a raid and invite?"],
            yes = INVITE or L["Invite"], no = CANCEL or L["Cancel"], onYes = function()
                local now = Mine.known[id]
                if not (now and Mine.State(now).open) then return end
                if global("IsInRaid", HOME) ~= true then DUI.SafeCall(C_PartyInfo.ConfirmConvertToRaid) end
                invite(id)
                Mine.Touch(id)
            end })
        Mine.asking = id
    else invite(id) end
    Mine.Touch(id)
end

-- Turned down, or a finished one taken off the list.
function Mine.Decline(id)
    local a = Mine.known[id]
    if not (a and Mine.Answers()) then return end
    Mine.seen[id] = true
    local s = Mine.State(a)
    if s.over then call("RemoveApplicant", id) elseif s.open then call("DeclineApplicant", id) end
end

function Mine.SetRole(id, i, role)
    local a = Mine.known[id]
    if a and Mine.Answers() and Mine.State(a).open then call("SetApplicantMemberRole", id, i, role) end
end

function Mine.Browse()
    local info = entry and entry.info
    local v = info and Post.ViewOf(info)
    if not v then return end
    local category = v.side == "PvP" and "pvp" or v.category
    Find.views[category] = v.key
    Retail.ShowPage("find:" .. category, true)
end

local function menu(owner, a, i)
    local m = Mine.Member(a, i)
    local off = m.name == nil or nil
    W.OpenMenu(owner, { "title", "whisper", "report", "ignore" }, { title = m.name or L["Loading the name"], whisper = WHISPER or L["Whisper"],
        report = LFG_LIST_REPORT_PLAYER or L["Report player"], ignore = IGNORE_PLAYER or L["Ignore"] }, nil, function(key)
        if key == "whisper" and m.name then ns.Data.Whisper(m.name)
        elseif key == "report" and LFGList_ReportApplicant then DUI.SafeCall(LFGList_ReportApplicant, a.id, m.name or "")
        elseif key == "ignore" and m.name then
            DUI.SafeCall(C_FriendList.AddIgnore, m.name)
            call("DeclineApplicant", a.id)
        end
    end, 200, { atCursor = true, titles = { title = true }, hints = { whisper = off, ignore = off } })
end

-- Who someone is ---------------------------------------------------------------------------

local function short(m) return m.name and (type(Ambiguate) == "function" and Ambiguate(m.name, "short") or m.name) or "..." end

local function who(m)
    local class = m.className or ""
    if m.specName then class = string.format(CLUB_FINDER_LOOKING_FOR_CLASS_SPEC or "%s %s", m.specName, class) end
    if not m.level then return class end
    local side = type(PLAYER_FACTION_GROUP) == "table" and m.faction and PLAYER_FACTION_GROUP[m.faction]
    local other = side and side ~= UnitFactionGroup("player") and Apply.Faction(m.faction)
    if other then return string.format(UNIT_TYPE_LEVEL_FACTION_TEMPLATE or L["Level %d %s (%s)"], m.level, class, other) end
    return string.format(UNIT_TYPE_LEVEL_TEMPLATE or L["Level %d %s"], m.level, class)
end

local function ilvl(m)
    local v = entry and entry.info and entry.info.isPvpActivity and m.pvpIlvl or m.ilvl
    return v and math.floor(v) or nil
end

-- { text, color }: the number in the rating column, or nil where there is none.
local function rating(a, i, m)
    local info = entry and entry.info
    if not info or not (info.isMythicPlusActivity or info.isRatedPvpActivity) then return nil end
    local pvp = ask("GetApplicantPvpRatingInfoForListing", a.id, i, entry.act)
    if type(pvp) == "table" and not DUI.IsSecret(pvp) and plain(pvp.rating) then return { text = tostring(pvp.rating), pvp = pvp } end
    local score = m.score or 0
    return { text = tostring(score), color = C_ChallengeMode.GetDungeonScoreRarityColor(score), none = m.score == nil }
end

local MEDALS = {
    { "TANK", 23690, 23687, 23684 }, { "HEALER", 23691, 23688, 23685 }, { "DAMAGER", 23689, 23686, 23683 },
}
local function medals(a, i)
    local stats, out = ask("GetApplicantMemberStats", a.id, i), {}
    if type(stats) ~= "table" or DUI.IsSecret(stats) then return out end
    for _, m in ipairs(MEDALS) do
        for n, medal in ipairs({ { "GOLD", L["Gold"] }, { "SILVER", L["Silver"] }, { "BRONZE", L["Bronze"] } }) do
            local v = plain(stats[m[n + 1]])
            if type(v) == "number" and v > 0 then
                out[#out + 1] = _G["LFG_LIST_PROVING_" .. m[1] .. "_" .. medal[1]] or Retail.RoleName(m[1]) .. ": " .. medal[2]
                break
            end
        end
    end
    return out
end

local function done(run) return type(run) == "table" and not DUI.IsSecret(run) and plain(run.finishedSuccess) == true and (plain(run.mapScore) or 0) ~= 0 end

-- Says it all through `to` (Line, Text, Head, Rio), for the card and the tooltip alike.
function Mine.Describe(a, i, to)
    local m, info = Mine.Member(a, i), entry and entry.info or {}
    local level = ilvl(m)
    if level then to.Line(info.isPvpActivity and L["PvP item level"] or L["Item level"], tostring(level)) end
    if info.useHonorLevel and m.honor then to.Line(L["Honor level"], tostring(m.honor)) end
    local r = rating(a, i, m)
    local here, best
    if r and r.pvp then
        local tier = type(PVPUtil) == "table" and PVPUtil.GetTierName(r.pvp.tier)
        to.Line(plain(r.pvp.activityName) or L["PvP rating"], tier and r.text .. "  " .. tier or r.text)
    elseif r then
        local none = ink("OFF", DUNGEON_SCORE_LINK_NO_SCORE or L["None"])
        to.Line(L["Rating"], colored(r.color, r.text))
        here, best = ask("GetApplicantDungeonScoreForListing", a.id, i, entry.act), ask("GetApplicantBestDungeonScore", a.id, i)
        local level_ = done(here) and Apply.Level(here)
        to.Line(L["Best here"], level_ and ink("GOOD", string.format(L["%s in time"], level_)) or none)
        to.Line(L["Best run"], done(best) and Apply.Run(best, plain(best.mapScore)) or none)
    end
    if m.relation == "friend" then to.Line(L["Known as"], (FRIENDS_BNET_NAME_COLOR_CODE or Parts.Hex(Style.INK.VALUE)) .. (FRIEND or L["Friend"]) .. "|r")
    elseif m.relation == "guild" then to.Line(L["Known as"], ink("GOOD", LFG_LIST_GUILD_MEMBER or L["Guild member"])) end
    if m.leaver then to.Text(MYTHIC_PLUS_DESERTER or L["Left a key early"], "BAD") end
    local won = medals(a, i)
    if #won > 0 then
        to.Head(LFG_LIST_PROVING_GROUND_TITLE or L["Proving Grounds"])
        for _, text in ipairs(won) do to.Text(text, "VALUE") end
    end
    local known = Retail.RaiderIO.Read(m.name, entry and entry.act, entry and entry.info, m.score, { done(here) and here or false, best })
    if known then to.Rio(known) end
end

local function tip(owner, a, i)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    Tips.Clear()
    local m = Mine.Member(a, i)
    Tips.Title(m.name or "...", Style.ClassTextColor(m.class))
    Tips.Sub(who(m))
    local note = plain(a.note)
    if note and note ~= "" then Tips.Text('"' .. note .. '"') end
    Mine.Describe(a, i, {
        Line = function(label, value) Tips.Line(label, value) end,
        Text = function(text, role) Tips.Text(text, Style.INK[role]) end,
        Head = function(text) Tips.Gap(); Tips.Text(text) end,
        Rio = Retail.RaiderIO.Tip,
    })
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

-- A sign-up's row ------------------------------------------------------------------------------

local function sound() DUI.Sound.Play("click") end

local function makeRole(m, i)
    local r = CreateFrame("Button", nil, m)
    r:SetSize(TIGHT.role, WIDE.role)
    r.art = W.Role(r, 21)
    r.art:SetPoint("CENTER", r, "CENTER", 0, 0)
    r.art:EnableMouse(false)
    local function can() return m.a ~= nil and m.roles[i] ~= nil and m.roles[i] ~= m.who.role and Mine.Answers() and Mine.State(m.a).open == true end
    r:SetScript("OnEnter", function()
        if m.roles[i] == nil then return end
        Parts.Light(m.hi, true)
        local name = Retail.RoleName(m.roles[i])
        if can() then
            r.art.Set(m.roles[i], false)
            W.Tooltip(r, name, L["Click to have them come as this role."])
        else W.NameTip(r, name) end
    end)
    r:SetScript("OnLeave", function()
        Parts.Light(m.hi, false)
        W.HideTooltip()
        if m.roles[i] then r.art.Set(m.roles[i], m.roles[i] ~= m.who.role) end
    end)
    r:SetScript("OnClick", function()
        if not can() then return end
        sound()
        Mine.SetRole(m.a.id, m.i, m.roles[i])
    end)
    return r
end

local function makeMember(b, i)
    local m = CreateFrame("Button", nil, b)
    m:SetHeight(ROW)
    m:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -(i - 1) * ROW)
    m:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, -(i - 1) * ROW)
    m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    m.i, m.roles = i, {}
    m.hi = m:CreateTexture(nil, "BACKGROUND", nil, 2)
    m.hi:SetTexture(Parts.WHITE)
    m.hi:SetAllPoints(m)
    DUI.Palette.Paint(m.hi, "SetVertexColor", Parts.HI, Parts.HI[4] or 1)
    m.hi:Hide()
    m.icon = m:CreateTexture(nil, "ARTWORK")
    m.icon:SetSize(ICON, ICON)
    m.icon:SetPoint("LEFT", m, "LEFT", 9, 0)
    m.rating = Style.Text(m, Style.SIZE.body, "RIGHT")
    m.ilvl = Style.Text(m, Style.SIZE.body, "RIGHT")
    Style.InkText(m.ilvl, "VALUE")
    m.spots = {}
    for k = 1, 3 do m.spots[k] = makeRole(m, k) end
    m.name = Style.Text(m, Style.SIZE.head, "LEFT")
    m.name:SetWordWrap(false)
    m.fresh = Style.Text(m, Style.SIZE.small, "LEFT")
    m.fresh:SetPoint("BOTTOMLEFT", m.name, "BOTTOMRIGHT", 6, 1)
    m.fresh:SetText(NEW or L["New"])
    m.sub = Style.Text(m, Style.SIZE.small, "LEFT")
    m.sub:SetWordWrap(false)
    Style.InkText(m.sub, "LABEL")
    m:SetScript("OnEnter", function() Parts.Light(m.hi, true); tip(m, m.a, i) end)
    m:SetScript("OnLeave", function()
        Parts.Light(m.hi, false)
        if GameTooltip and GameTooltip:IsOwned(m) then GameTooltip:Hide() end
    end)
    m:SetScript("OnClick", function(_, button)
        sound()
        if button == "RightButton" then return menu(m, m.a, i) end
        Mine.Pick(b.data.page, m.a.id, i)
    end)
    return m
end

local function whyTip(b, why)
    b:SetMotionScriptsWhileDisabled(true)
    b:HookScript("OnEnter", function(self)
        local text = why()
        if text then W.Tooltip(self, self.text:GetText(), text) end
    end)
    b:HookScript("OnLeave", function() W.HideTooltip() end)
end

local function make(b, n)
    b.people = {}
    for i = 1, n do b.people[i] = makeMember(b, i) end
    b.acts = CreateFrame("Frame", nil, b)
    b.acts:SetFrameLevel(b:GetFrameLevel() + 5)
    b.acts:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    b.acts:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 1)
    b.acts:SetWidth(ACTION)
    b.no = W.Button(b.acts, DECLINE or L["Decline"], 24)
    b.no.FitWidth(54)
    b.no:SetPoint("RIGHT", b.acts, "RIGHT", -8, 0)
    b.no:SetScript("OnClick", function() Mine.Decline(b.data.id) end)
    b.go = W.Button(b.acts, "", 24)
    b.go.SetActive(true)
    b.go:SetPoint("RIGHT", b.no, "LEFT", -8, 0)
    b.go:SetScript("OnClick", function() Mine.Invite(b.data.id) end)
    whyTip(b.go, function() return Mine.Full(b.data.a) end)
    b.stop = W.Close(b.acts, function() Mine.Decline(b.data.id) end, 18, 9)
    b.stop:SetPoint("RIGHT", b.acts, "RIGHT", -8, 0)
    b.stop:HookScript("OnEnter", function(self) W.NameTip(self, L["Take off the list"]) end)
    b.stop:HookScript("OnLeave", function() W.HideTooltip() end)
    b.state = Style.Text(b.acts, Style.SIZE.small, "RIGHT")
    b.state:SetWidth(ACTION - 36)
    b.state:SetWordWrap(false)
    local rule = Parts.Rule(b)
    rule:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
end

local function inviteWords(a)
    if a.n == 2 then return L["Invite both"] end
    if a.n > 2 then return string.format(L["Invite all %d"], a.n) end
    return INVITE or L["Invite"]
end

local function fillMember(m, a, s)
    local p = Mine.Member(a, m.i)
    m.a, m.who = a, p
    local file, l, r, t, b = Style.ClassIcon(p.class, p.spec)
    m.icon:SetShown(file ~= nil)
    if file then
        m.icon:SetTexture(file)
        m.icon:SetTexCoord(l or 0, r or 1, t or 0, b or 1)
    end
    m.icon:SetDesaturated(s.over == true)
    m.icon:SetAlpha(s.over and 0.5 or 1)

    -- From the right: the buttons, the rating where there is one, the item level, the roles.
    local x, col = -m.page.action, m.page.wide < 560 and TIGHT or WIDE
    m.rating:SetWidth(col.rating)
    m.ilvl:SetWidth(col.ilvl)
    local score = not s.over and rating(a, m.i, p) or nil
    m.rating:ClearAllPoints()
    m.rating:SetPoint("RIGHT", m, "RIGHT", x, 0)
    m.rating:SetText(score and score.text or "")
    if score and score.color then m.rating:SetTextColor(score.color.r, score.color.g, score.color.b) else Style.InkText(m.rating, "VALUE") end
    if m.page.rated then x = x - col.rating - col.gap end
    m.ilvl:ClearAllPoints()
    m.ilvl:SetPoint("RIGHT", m, "RIGHT", x, 0)
    m.ilvl:SetText(not s.over and tostring(ilvl(p) or "") or "")
    x = x - col.ilvl - col.gap

    for k in pairs(m.roles) do m.roles[k] = nil end
    if not s.over then
        for _, role in ipairs(Queue.ROLES) do if p.offers[role] or p.role == role then m.roles[#m.roles + 1] = role end end
    end
    local n = #m.roles
    for k, spot in ipairs(m.spots) do
        spot:SetShown(k <= n)
        spot:ClearAllPoints()
        spot:SetPoint("RIGHT", m, "RIGHT", x - (n - k) * col.role, 0)
        if k <= n and not spot:IsMouseOver() then spot.art.Set(m.roles[k], m.roles[k] ~= p.role) end
    end

    local fresh = m.i == 1 and s.open == true and not Mine.seen[a.id]
    m.fresh:SetShown(fresh)
    Style.InkText(m.fresh, "pop")
    x = x - n * col.role - 6
    local room = m.page.wide + x - 48 - (fresh and 8 + math.ceil(m.fresh:GetStringWidth() or 0) or 0)
    m.name:SetText(short(p))
    if s.over then Style.InkText(m.name, "OFF") else m.name:SetTextColor(Style.ClassTextColor(p.class)) end
    m.name:ClearAllPoints()
    m.name:SetPoint("BOTTOMLEFT", m.icon, "RIGHT", 11, 1)
    m.name:SetWidth(0)
    if (m.name:GetStringWidth() or 0) > room then m.name:SetWidth(math.max(24, room)) end
    local sub = { p.specName or p.className or "" }
    if p.relation == "friend" then sub[2] = (FRIENDS_BNET_NAME_COLOR_CODE or Parts.Hex(Style.INK.VALUE)) .. (FRIEND or L["Friend"]) .. "|r"
    elseif p.relation == "guild" then sub[2] = ink("GOOD", LFG_LIST_GUILD_MEMBER or L["Guild member"]) end
    if p.leaver then sub[#sub + 1] = ink("BAD", L["Left a key early"]) end
    m.sub:SetText(table.concat(sub, "  ·  "))
    m.sub:ClearAllPoints()
    m.sub:SetPoint("TOPLEFT", m.icon, "RIGHT", 11, -3)
    m.sub:SetPoint("RIGHT", m, "RIGHT", x, 0)
    -- The tooltip under the mouse says what the row says now.
    if GameTooltip and GameTooltip:IsOwned(m) and m:IsMouseOver() then tip(m, a, m.i) end
end

local function fill(b, d)
    local a = d.a
    local s = Mine.State(a)
    for _, m in ipairs(b.people) do
        m.page = d.page
        fillMember(m, a, s)
    end
    b.acts:SetWidth(d.page.action)
    b.go:SetShown(s.open == true)
    b.no:SetShown(s.open == true)
    b.stop:SetShown(s.over == true)
    b.state:SetShown(not s.open)
    b.state:SetText(s.text or "")
    Style.InkText(b.state, s.ink or "LABEL")
    b.state:ClearAllPoints()
    b.state:SetPoint("RIGHT", b.acts, "RIGHT", s.over and -30 or -8, 0)
    if s.open then
        b.go.text:SetText(inviteWords(a))
        b.go.FitWidth(56)
        local full = Mine.Full(a) ~= nil
        b.go.SetActive(not full)
        b.go.SetOff(full)
    end
end

-- A row is as high as its people: one kind of row per number of them.
local function perKind(value)
    return setmetatable({}, { __index = function(t, kind)
        t[kind] = value(tonumber(string.match(kind, "%d+$")) or 1)
        return t[kind]
    end })
end

-- The card ------------------------------------------------------------------------------------

local function newCard(mine)
    local card
    card = Card.New(mine, { plain = true, under = 38, onGo = function() if card.a then Mine.Invite(card.a.id) end end,
        side = { text = DECLINE or L["Decline"], width = 70, onClick = function() if card.a then Mine.Decline(card.a.id) end end } })
    Card.Person(card)
    card.whisper = W.Button(card, WHISPER or L["Whisper"], LINE)
    card.whisper:SetWidth(Card.W - 2 * Card.SIDE - 62)
    card.whisper:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", Card.SIDE, Card.FOOT)
    card.whisper:SetScript("OnClick", function() if card.a then ns.Data.Whisper(Mine.Member(card.a, card.i).name) end end)
    card.more = W.Button(card, L["More"], LINE)
    card.more:SetWidth(54)
    card.more:SetPoint("LEFT", card.whisper, "RIGHT", 8, 0)
    card.more:SetScript("OnClick", function(b) if card.a then menu(b, card.a, card.i) end end)

    local to = {
        Line = function(label, value) card.Line(label, value) end,
        Text = function(text, role) card.body:Text(text, { color = Style.INK[role], gap = 4 }) end,
        Head = function(text) card.body:Section(text) end,
        Rio = function(d) Retail.RaiderIO.Card(card, d) end,
    }
    function card.Fill()
        local a, body = card.a, card.body
        local key = a and a.id .. ":" .. card.i or ""
        local at = card.key == key and body:Scrolled() or 0
        card.key = key
        local s = a and Mine.State(a) or {}
        body:Begin()
        if a then
            local m = Mine.Member(a, card.i)
            local file, l, r, t, b = Style.ClassIcon(m.class, m.spec)
            card.icon:SetTexture(file)
            card.icon:SetTexCoord(l or 0, r or 1, t or 0, b or 1)
            card.title:SetText(short(m))
            card.title:SetTextColor(Style.ClassTextColor(m.class))
            card.sub:SetText(who(m))
            Apply.Quote(body, a.note)
            Mine.Describe(a, card.i, to)
            card.whisper.SetOff(m.name == nil)
        elseif Mine.Answers() then
            body:Text(#Mine.rows > 0 and L["Click someone to see what they bring."] or L["Whoever signs up shows here, with what they bring."])
        end
        body:End()
        for _, r in ipairs({ card.icon, card.title, card.sub, card.whisper, card.more }) do r:SetShown(a ~= nil) end
        local answers = a ~= nil and Mine.Answers()
        card.go:SetShown(answers and s.open == true)
        card.Slot(false, answers and s.open == true)
        local why = a and (s.text or Mine.Full(a)) or nil
        card.Foot(nil, nil, a and inviteWords(a) or "", why)
        card.reason:SetShown(a ~= nil)
        Style.InkText(card.reason, s.ink or "WARN")
        card.reason:ClearAllPoints()
        card.reason:SetPoint("BOTTOM", card, "BOTTOM", 0, Card.FOOT + 38)
        if at > 0 then body:ScrollTo(at) end
    end
    return card
end

-- The page -------------------------------------------------------------------------------------

local function buildStrip(mine)
    local s = CreateFrame("Frame", nil, mine)
    s:SetHeight(STRIP)
    s:SetPoint("TOPLEFT", mine, "TOPLEFT", Parts.EDGE, -TOP)
    s:SetPoint("TOPRIGHT", mine, "TOPRIGHT", -mine.right - Parts.EDGE, -TOP)
    s:EnableMouse(true)
    local one = DUI.Pixel.Px(s, 1)
    local edge = s:CreateTexture(nil, "BACKGROUND", nil, 1)
    edge:SetTexture(Parts.WHITE)
    edge:SetAllPoints(s)
    DUI.Palette.Paint(edge, "SetVertexColor", W.BUTTON.bandMain, 1)
    local well = s:CreateTexture(nil, "BACKGROUND", nil, 2)
    well:SetTexture(Parts.WHITE)
    well:SetPoint("TOPLEFT", s, "TOPLEFT", one, -one)
    well:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -one, one)
    DUI.Palette.Paint(well, "SetVertexColor", W.BUTTON.fillTop, 1)
    Parts.ItemIcon(s, PIC - 2)
    s.edge:SetPoint("LEFT", s, "LEFT", 12, 0)
    Parts.FitItemIcon(s)
    DUI.Palette.Paint(s.edge, "SetVertexColor", Style.BAND, 1)
    s.delist = W.Button(s, GROUP_FINDER_DELIST or L["Delist"], LINE)
    s.delist.FitWidth(56)
    s.delist:SetPoint("RIGHT", s, "RIGHT", -12, 0)
    s.delist:SetScript("OnClick", function() if Groups.Leads() then Post.Remove() end end)
    s.change = W.Button(s, EDIT or L["Edit"], LINE)
    s.change.FitWidth(46)
    s.change:SetPoint("RIGHT", s.delist, "LEFT", -12, 0)
    s.change:SetScript("OnClick", function() Retail.Form.Edit() end)
    whyTip(s.change, function() return Post.WhyEdit() end)
    s.places = Find.MakePlaces(s)
    s.title = Style.Text(s, Style.SIZE.head, "LEFT")
    s.show = W.Link(s)
    s.show.SetLabel(CENSORED_LFG_GROUP_SHOW or L["Show"])
    s.show:SetScript("OnClick", function()
        ask("RevealCensoredActiveEntry")
        Mine.Fill(mine)
    end)
    s.sub = Style.Text(s, Style.SIZE.small, "LEFT")
    s.sub:SetMaxLines(2)
    Style.InkText(s.sub, "LABEL")
    s:SetScript("OnEnter", function() Mine.StripTip(s) end)
    s:SetScript("OnLeave", function() if GameTooltip and GameTooltip:IsOwned(s) then GameTooltip:Hide() end end)
    return s
end

local function noteOf(e)
    if e.censored then return CENSORED_LFG_GROUP_HEADER_WARNNG or L["Others see it without its name and details."] end
    if (e.note or "") == "" and (e.questID or 0) ~= 0 and type(LFGListUtil_GetQuestDescription) == "function" then
        local ok, text = DUI.SafeReturn(LFGListUtil_GetQuestDescription, e.questID)
        return ok and plain(text) or nil
    end
    return (e.note or "") ~= "" and e.note or nil
end

local function place(e) return Groups.Place({ act = e.act, info = e.info }) end

-- What it asks for, a word or two each. short: for the line under the name.
local function needs(e, short)
    local out = {}
    local style = ns.Data.PlaystyleWord(e.generalPlaystyle)
    if style then out[1] = colored(ns.Data.PlaystyleInk(e.generalPlaystyle), style) end
    if (e.requiredItemLevel or 0) > 0 then 
        local n = math.floor(e.requiredItemLevel) .. "+"
        out[#out + 1] = short and n or string.format(L["item level %s"], n)
    end
    if (e.requiredDungeonScore or 0) > 0 then out[#out + 1] = string.format(L["rating %s"], e.requiredDungeonScore .. "+") end
    if (e.requiredPvpRating or 0) > 0 then out[#out + 1] = string.format(L["PvP rating %s"], e.requiredPvpRating .. "+") end
    local voice = Apply.Voice(e)
    if voice then out[#out + 1] = voice end
    if e.privateGroup then out[#out + 1] = LFG_LIST_PRIVATE or L["Friends and guild only"] end
    return out
end

local function leavers()
    local a, b, c = ask("GetGroupLeaverCountsByRole")
    return (plain(a) or 0) + (plain(b) or 0) + (plain(c) or 0)
end

function Mine.StripTip(s)
    local e = entry
    if not (e and GameTooltip) then return end
    GameTooltip:SetOwner(s, "ANCHOR_BOTTOMLEFT")
    Tips.Clear()
    if e.censored then Tips.Title(CENSORED_LFG_GROUP_NAME or L["Group name hidden"], unpack(Style.INK.BAD))
    else Tips.Title(plain(e.title) or place(e)) end
    Tips.Sub(place(e))
    local note = noteOf(e)
    if note then Tips.Text(e.censored and note or '"' .. note .. '"', e.censored and Style.INK.WARN or nil) end
    for _, text in ipairs(needs(e)) do Tips.Text(text) end
    local counts, n = Post.Counts(e.info)
    Tips.Gap()
    Tips.Line(MEMBERS or L["Members"], tostring(n))
    for _, role in ipairs(Queue.ROLES) do if counts[role] > 0 then Tips.Line(W.RoleText(role, 14) .. " " .. Retail.RoleName(role), tostring(counts[role])) end end
    if leavers() > 0 then Tips.Text(MYTHIC_PLUS_DESERTER_GROUP_WARNING or L["Someone in this group left a key early."], Style.INK.BAD) end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local function fillStrip(mine)
    local s, e = mine.strip, entry
    local leads = Groups.Leads()
    s.change:SetShown(leads)
    s.delist:SetShown(leads)
    s.change.SetOff(Post.WhyEdit() ~= nil)
    s.places:ClearAllPoints()
    s.places:SetPoint("RIGHT", leads and s.change or s, leads and "LEFT" or "RIGHT", -12, 0)
    if not e then return end
    Find.Square(s.icon, e.info)
    local counts, n = Post.Counts(e.info)
    local tank, healer, damage = ask("GetGroupLeaverCountsByRole")
    counts.leaversByRole = { TANK = plain(tank), HEALER = plain(healer), DAMAGER = plain(damage) }
    Find.FillPlaces(s.places, { info = e.info, counts = counts, numMembers = n })
    s.places:SetShown(e.info ~= nil)

    Groups.Say(s.title, e.censored and (CENSORED_LFG_GROUP_NAME or L["Group name hidden"]) or e.title or place(e))
    s.title:SetWordWrap(false)
    Style.InkText(s.title, e.censored and "BAD" or "VALUE")
    local parts, title = needs(e, true), plain(e.title)
    -- The dungeon's name isn't said twice.
    local group = e.info and (e.info.groupFinderActivityGroupID or 0) ~= 0 and plain((ask("GetActivityGroupInfo", e.info.groupFinderActivityGroupID)))
    local twice = title and group and e.info.shortName and not e.censored and string.find(title, group, 1, true)
    table.insert(parts, 1, twice and (e.info.isMythicPlusActivity and L["Mythic+"] or e.info.shortName) or place(e))
    local note = noteOf(e)
    -- The warning goes first: the line ends after two rows.
    if note then table.insert(parts, e.censored and 1 or #parts + 1, ink(e.censored and "WARN" or "TEXT", e.censored and note or '"' .. note .. '"')) end
    s.sub:SetText(table.concat(parts, "  ·  "))
    local room = mine.wide - 12 - PIC - 12 - (leads and s.change:GetWidth() + s.delist:GetWidth() + 24 or 0) - s.places:GetWidth() - 24
    s.sub:SetWidth(math.max(80, room))
    local two = (s.sub:GetStringHeight() or 0) > 18
    s.title:ClearAllPoints()
    s.title:SetPoint("TOPLEFT", s.edge, "TOPRIGHT", 12, two and 2 or -5)
    s.title:SetWidth(0)
    local wide = s.title:GetStringWidth()
    local most = math.max(80, room - (e.censored and 60 or 0))
    if DUI.IsSecret(wide) or wide > most then s.title:SetWidth(most) end
    s.show:SetShown(e.censored == true)
    s.show:ClearAllPoints()
    s.show:SetPoint("LEFT", s.title, "RIGHT", 8, 0)
    s.sub:ClearAllPoints()
    s.sub:SetPoint("TOPLEFT", s.title, "BOTTOMLEFT", 0, -4)
end

local function layout(mine, line)
    local w = (mine:GetWidth() or 0) + Win.GoalGrowth(mine:GetParent()) - mine.right - 2 * Parts.EDGE
    mine.wide = w > 200 and w or 640
    local y = TOP + STRIP + (line and 30 or 0) + 10
    mine.head:ClearAllPoints()
    mine.head:SetPoint("TOPLEFT", mine, "TOPLEFT", Parts.EDGE, -y)
    mine.refresh:ClearAllPoints()
    mine.refresh:SetPoint("RIGHT", mine, "TOPRIGHT", -mine.right - Parts.EDGE, -y - 6)
    mine.rule:ClearAllPoints()
    mine.rule:SetPoint("TOPLEFT", mine, "TOPLEFT", Parts.EDGE, -y - 19)
    mine.rule:SetPoint("TOPRIGHT", mine, "TOPRIGHT", -mine.right - Parts.EDGE, -y - 19)
    local top = y + 19 - W.COLUMN_H
    if mine.table.opts.top ~= top then
        mine.table.opts.top = top
        mine.table:Place(mine.right, 12)
        mine.table:Layout()
    end
end

function Mine.New(page)
    local mine = CreateFrame("Frame", nil, page)
    mine:SetAllPoints(page)
    mine.right = Card.W + Win.RAIL_INSET
    mine.strip = buildStrip(mine)

    mine.auto = W.Switch(mine)
    mine.auto:SetPoint("LEFT", mine, "TOPLEFT", Parts.EDGE, -TOP - STRIP - 19)
    mine.auto.label = Style.Text(mine.auto, Style.SIZE.body, "LEFT")
    mine.auto.label:SetPoint("LEFT", mine.auto, "RIGHT", 8, 0)
    mine.auto.label:SetText(LFG_LIST_AUTO_ACCEPT or L["Invite everyone who signs up"])
    mine.auto:SetHitRectInsets(0, -math.ceil(mine.auto.label:GetStringWidth() or 0) - 8, -4, -4)
    mine.auto:SetMotionScriptsWhileDisabled(true)
    mine.auto:SetScript("OnClick", function()
        Post.SetAutoAccept(not (entry and entry.autoAccept))
        Mine.Fill(mine)
    end)
    mine.auto:SetScript("OnEnter", function(b)
        if b.why then W.Tooltip(b, b.label:GetText(), b.why) end
    end)
    mine.auto:SetScript("OnLeave", function() W.HideTooltip() end)

    mine.browse = W.Link(mine)
    mine.browse.SetLabel(GROUP_FINDER_BROWSE or L["Browse other groups"])
    mine.browse:SetPoint("RIGHT", mine, "TOPRIGHT", -mine.right - Parts.EDGE, -TOP - STRIP - 19)
    mine.browse:SetScript("OnClick", Mine.Browse)

    mine.head = Style.Text(mine, Parts.HEAD, "LEFT")
    mine.refresh = W.Link(mine)
    mine.refresh.SetLabel(LFG_LIST_REFRESH or L["Refresh"])
    mine.refresh:SetScript("OnClick", function() ask("RefreshApplicants") end)
    mine.order = Style.Text(mine, Style.SIZE.small, "RIGHT")
    mine.order:SetPoint("RIGHT", mine.refresh, "LEFT", -14, 0)
    mine.order:SetText(L["Newest last"])
    Style.InkText(mine.order, "LABEL")
    mine.rule = Parts.Rule(mine)
    mine.table = Parts.Table(mine, { head = {}, top = 100, right = mine.right, bottom = 12,
        rowHeight = perKind(function(n) return n * ROW + 1 end), make = perKind(function(n) return function(b) make(b, n) end end),
        fill = perKind(function() return fill end) })
    mine.table.head:Hide()
    mine.table:Place(mine.right, 12)

    mine.note = Style.Text(mine, Style.SIZE.body, "CENTER")
    mine.note:SetPoint("CENTER", mine.table.view, "CENTER", 0, 20)
    mine.note:SetWidth(380)
    Style.InkText(mine.note, "TEXT")

    -- As wide as the longest button this language has, so the columns stay in line.
    local b = W.Button(mine, "", 24)
    b:Hide()
    local function wide(text) b.text:SetText(text); b.FitWidth(54); return b:GetWidth() end
    local no, most = wide(DECLINE or L["Decline"]), 0
    for _, n in ipairs({ 1, 2, 5 }) do most = math.max(most, wide(inviteWords({ n = n }))) end
    mine.action = math.max(ACTION, math.ceil(no + most) + 24)

    mine.card = newCard(mine)
    mine:SetScript("OnHide", function()
        mine.on = nil
        mine.card.a = nil
        for id in pairs(Mine.known) do Mine.seen[id] = true end
        Mine.Tell()
    end)
    return mine
end

function Mine.Pick(mine, id, i)
    local a = Mine.known[id]
    mine.card.a, mine.card.i = a, i
    if a then Mine.seen[id] = true end
    Mine.Draw(mine)
    Mine.Tell()
end

-- The rows and the card again, from what was last read.
function Mine.Draw(mine)
    local answers, card = Mine.Answers(), mine.card
    local rows, keep, new = {}, {}, {}
    mine.rated = entry and entry.info and (entry.info.isMythicPlusActivity or entry.info.isRatedPvpActivity) and true or false
    for i, a in ipairs(answers and Mine.rows or {}) do
        local d = mine.data and mine.data[a.id]
        if not d or d.a.n ~= a.n then
            d = { kind = "people" .. a.n, id = a.id, page = mine }
            if mine.on then new[i] = true end
        end
        d.a = a
        rows[i], keep[a.id] = d, d
    end
    -- The first one is picked for you, but never in place of someone who just left: the
    -- buttons would then belong to another person under your mouse.
    local none = mine.data == nil or next(mine.data) == nil
    if (not mine.on or none) and card.a == nil and rows[1] then card.a, card.i = rows[1].a, 1 end
    if card.a then card.a = keep[card.a.id] and keep[card.a.id].a or nil end
    mine.data = keep
    mine.head:SetText(Style.Upper(L["Signed up"]) .. (#rows > 0 and "  " .. ink("LABEL", tostring(Mine.People())) or ""))
    Style.InkText(mine.head, "pop")
    for _, r in ipairs({ mine.head, mine.refresh, mine.order, mine.rule }) do r:SetShown(answers) end
    mine.note:SetShown(#rows == 0)
    mine.note:SetText(answers and (LFG_LIST_NO_APPLICANTS or L["Nobody signed up yet."]) or LFG_LIST_GROUP_FORMING or L["Your group is forming. The leader picks who joins."])
    mine.table:SetRows(rows, mine.on == true)
    local at
    for i, d in ipairs(rows) do if card.a and d.id == card.a.id then at = i end end
    mine.table:Pick(at)
    for i in pairs(new) do
        local b = mine.table:Row(i)
        if b then Parts.Shine(b) end
    end
    card.Fill()
end

function Mine.Fill(mine)
    if not mine.on then ask("RefreshApplicants"); Mine.Calm() end
    Mine.Entry()
    Mine.Refresh(mine.on == true)
    local leads, e = Groups.Leads(), entry or {}
    local can = ask("CanActiveEntryUseAutoAccept") == true and (leads or Mine.Answers() or e.autoAccept == true)
    mine.auto:SetShown(can)
    mine.auto.why = not leads and (LFG_LIST_NOT_LEADER or L["Only the leader can do that."]) or Post.HiddenNow() or nil
    mine.auto.off = mine.auto.why ~= nil
    mine.auto:SetEnabled(not mine.auto.off)
    mine.auto.SetOn(e.autoAccept == true)
    Style.InkText(mine.auto.label, mine.auto.off and "OFF" or "TEXT")
    mine.browse:SetShown(leads)
    layout(mine, can or leads)
    fillStrip(mine)
    Mine.Draw(mine)
    mine.on = true
end

-- The rail, the header and the eye -----------------------------------------------------------------

-- People, not sign-ups: a premade counts for each of them. new: only the ones not seen.
function Mine.People(new)
    local n = 0
    for _, a in ipairs(Mine.rows) do
        local s = Mine.State(a)
        if not s.over and not (new and (Mine.seen[a.id] or not s.open)) then n = n + a.n end
    end
    return n
end
function Mine.Badge()
    if not (Data.Listed() and Mine.Answers()) then return nil end
    local n = Mine.People(true)
    return n > 0 and { text = string.format(L["%d new"], n), ink = "pop" } or nil
end
Retail.Status[#Retail.Status + 1] = function()
    if not Data.Listed() then return nil end
    local n = Mine.Answers() and Mine.People() or 0
    return L["Your group is listed"] .. (n > 0 and "  ·  " .. string.format(L["%d signed up"], n) or "")
end
Mine.Tell = Win.Soon(function() return Retail.frame end, function()
    Retail.Badge("group")
    Retail.Header()
end)

-- The minimap eye glows and pings for a sign-up until a page of groups is seen. Only
-- its animation is touched: anything written on the button would follow the game's code
-- into places where it may no longer read a sign-up.
local calmed
local function glow()
    local eye = _G.QueueStatusButton
    return type(eye) == "table" and eye.EyeHighlightAnim or nil
end
function Mine.Calm()
    local anim = glow()
    if anim then anim:Stop(); calmed = true end
end

-- What the game says --------------------------------------------------------------------------------

-- One sign-up changed: its row is drawn again where it stands, and every other one's
-- button, as an invite can fill the group.
local touched = {}
local repaint = Win.Soon(shown, function(mine)
    for id in pairs(touched) do
        touched[id] = nil
        local a = Mine.Read(id)
        local d = a and mine.data and mine.data[id]
        if d then
            d.a = a
            for i, old in ipairs(Mine.rows) do if old.id == id then Mine.rows[i] = a end end
            if mine.card.a and mine.card.a.id == id then mine.card.a = a end
        end
    end
    for i, b in pairs(mine.table.shown) do fill(b, mine.table.rows[i]) end
    mine.card.Fill()
end)
function Mine.Touch(id)
    touched[id] = true
    repaint()
end

local again = Win.Soon(shown, Mine.Fill)
local function closeAsk() if W.Asking() and W.Asking().key == "lfg:raid" then W.CloseAsk() end end

DUI.RegisterEvent("LFG_LIST_APPLICANT_LIST_UPDATED", function(_, new, known)
    if not entry then Mine.Entry() end
    Mine.Refresh()
    if shown() then again() end
    if Retail.Looking() then Mine.Calm()
    -- An assistant's eye is lit by the game once until its own page is seen.
    elseif calmed and new and known and Mine.Answers() and entry and not entry.autoAccept then
        calmed = nil
        local anim = glow()
        if anim then anim:Play() end
    end
    Mine.Tell()
end)
DUI.RegisterEvent("LFG_LIST_APPLICANT_UPDATED", function(_, id)
    if type(id) ~= "number" or DUI.IsSecret(id) then return end
    local a = Mine.known[id] and Mine.Read(id)
    if a then for i, old in ipairs(Mine.rows) do if old.id == id then Mine.rows[i] = a end end end
    if Mine.asking == id and not (a and Mine.State(a).open) then Mine.asking = nil; closeAsk() end
    Mine.Touch(id)
    Mine.Tell()
end)
DUI.RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE", function()
    if not Data.Listed() then closeAsk() end
    Mine.Entry()
    Mine.Refresh()
    Mine.Tell()
end)
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "PARTY_LEADER_CHANGED", "LFG_LIST_AVAILABILITY_UPDATE", "TRIAL_STATUS_UPDATE", "PLAYER_REGEN_ENABLED" }) do
    DUI.RegisterEvent(event, function() again(); Mine.Tell() end)
end
