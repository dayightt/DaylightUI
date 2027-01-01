-- The guild window's left column: your guild, then your communities and
-- invitations as cards, with the game's finder and "Join or create" rows at its foot.
--
-- Only the guild is Daylight UI's: every community, invitation and finder row
-- hands over to the game's own window (Window.Handing), whose code then shows it
-- untainted. A community's card tells it which club to open through the game's
-- own CVar, lastSelectedClubId (read by its UpdateClubSelection on show).
--
-- Club names are secret in chat lockdown, so the column is read only while chat
-- isn't locked down; during one the last read stays.

local _, DUI = ...
local ns = DUI.Guild
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Clubs = {}
ns.Clubs = Clubs

Clubs.W = 156       -- the column's width (Window.RAIL)
Clubs.CARD = 44     -- a club's card
Clubs.QUIET = 34    -- a row at the foot (find, join)
Clubs.GAP = 3
Clubs.PAD = 8       -- above the first card
Clubs.SIDE = 6

local secret = DUI.IsSecret
local function str(v) return type(v) == "string" and not secret(v) and v ~= "" and v or nil end
local function num(v) return type(v) == "number" and not secret(v) and v or nil end
local function call(t, name, ...)
    local fn = type(t) == "table" and t[name]
    if type(fn) == "function" then return fn(...) end
end

local KIND = {
    guild = GUILD or L["Guild"],
    club = L["Community"],
    bnet = L["Battle.net group"],
    invite = L["Invitation"],
}
function Clubs.Kind(kind) return KIND[kind] end

local state = { cards = {}, lines = {}, reasons = {} }

function Clubs.Cards() return state.cards end
-- The shown card or row for a key: "guild", "club:<id>", "invite:<id>", "find",
-- "finder", "join".
function Clubs.Line(key) return state.lines[key] end
function Clubs.Reason(key) return state.reasons[key] end

local CLUB_TYPE = function() return type(Enum) == "table" and Enum.ClubType or {} end
local FILTER_ALL = 2   -- Enum.ClubStreamNotificationFilter.All

-- CommunitiesUtil.DoesCommunityHaveUnreadMessages: a channel set to notify on
-- everything that has a view marker. Never when chat is off for the account.
local function unread(clubId)
    if call(C_SocialRestrictions, "CanReceiveChat") ~= true then return false end
    local settings = call(C_Club, "GetClubStreamNotificationSettings", clubId)
    if type(settings) ~= "table" then return false end
    local all = type(Enum) == "table" and Enum.ClubStreamNotificationFilter and Enum.ClubStreamNotificationFilter.All or FILTER_ALL
    for _, s in ipairs(settings) do
        local id = type(s) == "table" and num(s.streamId)
        if id and s.filter == all and call(C_Club, "GetStreamViewMarker", clubId, id) ~= nil then return true end
    end
    return false
end
Clubs.Unread = unread

-- CommunitiesUtil.SortClubs: the guild, favorites (oldest first), character
-- communities before Battle.net groups, the latest joined first.
local function sortClubs(a, b)
    local T = CLUB_TYPE()
    if a.clubType == T.Guild then return b.clubType ~= T.Guild end
    if b.clubType == T.Guild then return false end
    if a.favorite and b.favorite then
        if a.favorite ~= b.favorite then return a.favorite < b.favorite end
    elseif a.favorite or b.favorite then
        return a.favorite ~= nil
    end
    if a.clubType ~= b.clubType then return a.clubType == T.Character end
    return (a.joined or 0) > (b.joined or 0)
end

-- The game's reasons a finder row is off (CommunitiesList.lua:544-564).
local REASONS = { [0] = "COMMUNITY_FEATURE_UNAVAILABLE_MUTED", [1] = "COMMUNITY_FEATURE_UNAVAILABLE_SILENCED",
    [2] = "CLUB_FINDER_DISABLE_REASON_VETERAN_TRIAL" }
local function finderReason(clubType)
    local why = num(call(C_ClubFinder, "GetClubFinderDisableReason"))
    if why then return _G[REASONS[why] or ""] or L["Not available right now."] end
    if clubType and call(C_Club, "ShouldAllowClubType", clubType) ~= true then
        return COMMUNITY_TYPE_UNAVAILABLE or L["Not available right now."]
    end
end

local function read()
    if not ns.Data.Ready() or ns.Data.Locked() then return end
    local list = call(C_Club, "GetSubscribedClubs")
    if type(list) ~= "table" then return end
    local T = CLUB_TYPE()
    local clubs = {}
    for _, c in ipairs(list) do
        local id = type(c) == "table" and num(c.clubId)
        -- A secret name: chat lockdown the client didn't report. Keep the last read.
        if type(c) == "table" and secret(c.name) then return end
        if id then
            local guild = c.clubType == T.Guild
            clubs[#clubs + 1] = { kind = guild and "guild" or "club", key = guild and "guild" or ("club:" .. id), id = id,
                name = str(c.name) or "", clubType = c.clubType, avatar = num(c.avatarId),
                favorite = num(c.favoriteTimeStamp), joined = num(c.joinTime),
                sub = guild and KIND.guild or (c.clubType == T.BattleNet and KIND.bnet or KIND.club) }
        end
    end
    table.sort(clubs, sortClubs)
    -- Not in a guild yet, or the guild's club not loaded: the guild still leads.
    if IsInGuild and IsInGuild() and (not clubs[1] or clubs[1].kind ~= "guild") then
        local g = ns.Data.Club()
        if g then table.insert(clubs, 1, { kind = "guild", key = "guild", id = g.id, name = g.name or "", sub = KIND.guild, clubType = T.Guild }) end
    end
    for _, c in ipairs(clubs) do c.unread = c.id ~= nil and unread(c.id) end
    -- Invitations, after your clubs (as the picked design has them). One not yet
    -- seen in the game's own list carries the mark (DISPLAYED_COMMUNITIES_INVITATIONS).
    local seen = type(DISPLAYED_COMMUNITIES_INVITATIONS) == "table" and DISPLAYED_COMMUNITIES_INVITATIONS or {}
    local chat = call(C_SocialRestrictions, "CanReceiveChat") == true
    for _, inv in ipairs(call(C_Club, "GetInvitationsForSelf") or {}) do
        local c = type(inv) == "table" and inv.club
        local id = type(c) == "table" and num(c.clubId)
        if id and not secret(c.name) then
            clubs[#clubs + 1] = { kind = "invite", key = "invite:" .. id, id = id, name = str(c.name) or "",
                sub = KIND.invite, clubType = c.clubType, avatar = num(c.avatarId), unread = chat and not seen[id] }
        end
    end
    -- The foot: the finder rows when the finder is on, and "Join or create" when
    -- communities are (CommunitiesListMixin:Update).
    local inGuild = IsInGuild and IsInGuild() == true
    state.reasons = {}
    local finder = call(C_ClubFinder, "IsEnabled") == true
    local function quiet(kind, text, clubType)
        local why = finderReason(clubType)
        state.reasons[kind] = why
        clubs[#clubs + 1] = { kind = kind, key = kind, name = text, quiet = true, reason = why }
    end
    if finder and not inGuild then quiet("finder", COMMUNITIES_GUILD_FINDER or L["Guild finder"], T.Guild) end
    if finder and call(C_ClubFinder, "IsCommunityFinderEnabled") == true then
        quiet("find", COMMUNITY_FINDER_FIND_COMMUNITY or L["Find a community"], T.Character)
    end
    if call(C_Club, "ShouldAllowClubType", T.Character) == true or call(C_Club, "ShouldAllowClubType", T.BattleNet) == true then
        clubs[#clubs + 1] = { kind = "join", key = "join", name = COMMUNITIES_JOIN_COMMUNITY or L["Join or create"], quiet = true }
    end
    if finder and inGuild then quiet("finder", COMMUNITIES_GUILD_FINDER or L["Guild finder"], T.Guild) end
    state.cards = clubs
end

-- ---------------------------------------------------------------------
-- Drawing
-- ---------------------------------------------------------------------

local INVITE_ATLAS = "communities-icon-invitemail"
Clubs.COMMUNITY_ICON = "Interface\\Icons\\INV_Misc_GroupNeedMore"
local QUIET_ATLAS = { join = "communities-icon-addgroupplus", find = "communities-icon-searchmagnifyingglass",
    finder = "communities-icon-searchmagnifyingglass" }

-- Lend the game's window, opening on this club when it has one.
local function lendOn(clubId)
    return function()
        DUI.Widgets.CloseMenu()
        if clubId and type(C_CVar) == "table" and type(C_CVar.SetCVar) == "function" then
            DUI.SafeCall(C_CVar.SetCVar, "lastSelectedClubId", tostring(clubId))
        end
        ns.Window.Lend()
    end
end
Clubs.LendOn = lendOn

-- The game's own /community join: its join-or-create dialog lives in
-- Blizzard_Communities, which only the game's code may open.
function Clubs.JoinMacro()
    local slash, join = _G.SLASH_COMMUNITY1, _G.COMMUNITY_COMMAND_JOIN
    if type(slash) == "string" and type(join) == "string" then return slash .. " " .. string.lower(join) end
end

local function lit(b, on)
    Win.Parts.Light(b.hi, on and not (b.lineSpec and b.lineSpec.dim))
    if on then
        local spec = b.lineSpec
        local why = spec and spec.card and spec.card.reason
        if why then DUI.Widgets.Tooltip(b, why)
        elseif b.name:IsTruncated() then DUI.Widgets.Tooltip(b, b.name:GetText()) end
    else
        DUI.Widgets.HideTooltip()
    end
end

local function avatar(card)
    return function(icon, b)
        icon:SetDesaturated(false)
        icon:SetVertexColor(1, 1, 1, 1)
        if b.emblem then b.emblem:Hide() end
        if card.kind == "guild" then
            if not b.emblem then
                b.emblem = b:CreateTexture(nil, "OVERLAY")
                b.emblem:SetAllPoints(icon)
                if b.roundMask then b.emblem:AddMaskTexture(b.roundMask) end
            end
            ns.Window.Tabard(icon, b.emblem)
        elseif card.kind == "invite" then
            icon:SetAtlas(INVITE_ATLAS)
        elseif card.quiet then
            icon:SetAtlas(QUIET_ATLAS[card.kind])
            icon:SetDesaturated(true)
            DUI.Palette.Paint(icon, "SetVertexColor", Style.INK.LABEL, 1)
        else
            -- The club's own picture can't be drawn: C_Club.SetAvatarTexture is
            -- blocked from addon code, even out of a fight (seen in game). A group
            -- icon stands in for it.
            icon:SetTexture(Clubs.COMMUNITY_ICON)
            Style.CropIcon(icon)
        end
    end
end

local function hook(b)
    if b.clubsHooked then return end
    b.clubsHooked = true
    b:HookScript("OnEnter", function(self) if self.lineSpec and self.lineSpec.card then lit(self, true) end end)
    b:HookScript("OnLeave", function(self) if self.lineSpec and self.lineSpec.card then DUI.Widgets.HideTooltip() end end)
end

local function line(stack, card, first)
    local quiet = card.quiet
    local b = stack:Line({
        id = card.key, card = card, text = card.name, sub = not quiet and card.sub or nil,
        color = quiet and Style.INK.LABEL or (card.kind == "guild" and Style.INK.VALUE or Style.INK.TEXT),
        h = quiet and Clubs.QUIET or Clubs.CARD, gap = first and 0 or Clubs.GAP, small = true, round = true,
        dot = not quiet and card.unread == true, paint = avatar(card), dim = card.reason ~= nil,
        picked = card.kind == "guild",
        onClick = function() end,
        onRightClick = card.kind == "guild" and function(self) ns.Menus.Club(self) end or nil,
    })
    hook(b)
    if card.kind == "guild" or card.reason then
        ns.Window.Handing(b, nil)
    elseif card.kind == "join" then
        local macro = Clubs.JoinMacro()
        ns.Window.Handing(b, lendOn(nil), function(row) lit(row, true) end, function(row) lit(row, false) end,
            macro and { type1 = "macro", macrotext1 = macro } or nil)
    else
        -- A right-click hands over too: a community's menu is the game's.
        ns.Window.Handing(b, lendOn(card.kind ~= "finder" and card.kind ~= "find" and card.id or nil),
            function(row) lit(row, true) end, function(row) lit(row, false) end,
            { type1 = "macro", macrotext1 = ns.Window.GAME_CLICK, type2 = "macro", macrotext2 = ns.Window.GAME_CLICK })
    end
    state.lines[card.key] = b
    return b
end

function Clubs.Fill()
    local f = Clubs.frame
    if not f then return end
    read()
    state.lines = {}
    local top, foot = {}, {}
    for _, c in ipairs(state.cards) do
        if c.quiet then foot[#foot + 1] = c else top[#top + 1] = c end
    end
    f.cards:Begin()
    for i, c in ipairs(top) do line(f.cards, c, i == 1) end
    f.cards:End()
    -- The foot rows sit at the column's bottom, under whatever the cards leave.
    local h = #foot > 0 and (#foot * Clubs.QUIET + (#foot - 1) * Clubs.GAP + Clubs.PAD) or 0
    f.foot:SetHeight(math.max(h, 1))
    f.foot:SetShown(#foot > 0)
    f.footList:Begin()
    for i, c in ipairs(foot) do line(f.footList, c, i == 1) end
    f.footList:End()
end

function Clubs.Build(win)
    local f = CreateFrame("Frame", nil, win)
    f:SetPoint("TOPLEFT", win, "TOPLEFT", 0, -Win.HEADER - 1)
    f:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 0, 0)
    f:SetWidth(Clubs.W)
    -- A hairline between the column and the pages.
    f.rule = Win.Parts.Rule(f, true)
    f.rule:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    f.rule:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    f.foot = CreateFrame("Frame", nil, f)
    f.foot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    f.foot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    f.foot:SetHeight(1)
    f.list = CreateFrame("Frame", nil, f)
    f.list:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.list:SetPoint("BOTTOMRIGHT", f.foot, "TOPRIGHT", 0, 0)
    f.cards = Win.Parts.Stack(f.list, { top = Clubs.PAD, bottom = Clubs.GAP, side = Clubs.SIDE })
    f.footList = Win.Parts.Stack(f.foot, { top = 0, bottom = Clubs.PAD, side = Clubs.SIDE })
    Clubs.frame = f
    win.clubs = f
    -- The roster's own refresh (Window.Refresh) fills the column too, but only for
    -- the guild: a community joined, left or renamed is heard here.
    local refresh = Win.Soon(function() return ns.Window.frame end, Clubs.Fill)
    for _, e in ipairs({ "STREAM_VIEW_MARKER_UPDATED", "CLUB_INVITATION_ADDED_FOR_SELF", "CLUB_INVITATION_REMOVED_FOR_SELF",
        "CHAT_DISABLED_CHANGED", "CLUB_FINDER_PLAYER_PENDING_LIST_RECIEVED", "CLUB_ADDED", "CLUB_REMOVED", "CLUB_UPDATED" }) do
        DUI.RegisterEvent(e, function() refresh() end)
    end
    return f
end
