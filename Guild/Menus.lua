-- The guild window's menus. Club(owner): the guild card's right-click, the game's
-- GUILDS_GUILD menu in its order and with its show rules (UnitPopup menus).
--
-- Guild Control, notification settings and recruitment are the game's own
-- windows: their rows get the hand-over button (Window.Handing), so the game's
-- code opens its window and the player picks them there.

local _, DUI = ...
local ns = DUI.Guild
local L = DUI.L

local Menus = {}
ns.Menus = Menus

local function call(t, name, ...)
    local fn = type(t) == "table" and t[name]
    if type(fn) == "function" then return fn(...) end
end

-- The rows that open the game's window.
Menus.HAND = { control = true, notify = true, recruit = true }

-- Every channel of the guild marked read (CommunitiesUtil.ClearAllUnreadNotifications).
function Menus.ClearUnread(clubId)
    if not clubId or ns.Data.Locked() then return end
    for _, s in ipairs(call(C_Club, "GetStreams", clubId) or {}) do
        local id = type(s) == "table" and s.streamId
        if type(id) == "number" and not DUI.IsSecret(id) then C_Club.AdvanceStreamViewMarker(clubId, id) end
    end
    DUI.Fire("GuildRoster")
end

-- The client refuses the guild's rank, removal, leader and leave calls from any
-- addon code, even inside a click (seen in game: the "blocked from an action
-- only available to the Blizzard UI" box). The game's own secure slash commands
-- make the same calls, and a secure macro button runs them as the game's code.
-- So each of these is a macro line clicked by the player: W.Ask's macro Yes, or
-- a menu row's hand-over button.
local SLASH = { remove = "GUILD_UNINVITE", promote = "GUILD_PROMOTE",
                demote = "GUILD_DEMOTE", leader = "GUILD_LEADER", leave = "GUILD_LEAVE" }
local SLASH_WORD = { remove = "/gremove", promote = "/gpromote",
                     demote = "/gdemote", leader = "/gleader", leave = "/gquit" }

-- The macro line for one of the actions above: "/gpromote Name". A name can't
-- carry a line break into the macro.
function Menus.Slash(action, name)
    local word = _G["SLASH_" .. SLASH[action] .. "1"]
    if type(word) ~= "string" or word == "" then word = SLASH_WORD[action] end
    if name == nil then return word end
    if type(name) ~= "string" or DUI.IsSecret(name) then return nil end
    name = strtrim((string.gsub(name, "%c", "")))
    if name == "" then return nil end
    return word .. " " .. name
end

-- Inviting is stricter still: the client refuses C_GuildInfo.Invite from any
-- macro too, the game's own /ginvite in a secure button included (seen in game:
-- "A macro script has been blocked from an action only available to the
-- Blizzard UI"). Only the game's own Add Guild Member box may send it. So an
-- invite control hands over: one secure click opens the game's guild window on
-- the guild (its OnShow switches its Invite button on) and then clicks that
-- Invite button through a secure click button, which opens the game's box.
Menus.INVITE_CLICKER = "DaylightUIGuildInvite"
Menus.INVITE_ATTRS = { type1 = "macro",
    macrotext1 = "/click GuildMicroButton\n/click " .. Menus.INVITE_CLICKER }

-- The secure button the macro's second line clicks, aimed at the game's Invite
-- button. Made and aimed just before the click, out of combat.
function Menus.InviteClicker()
    if InCombatLockdown() then return end
    local b = Menus.clicker
    if not b then
        b = CreateFrame("Button", Menus.INVITE_CLICKER, UIParent, "SecureActionButtonTemplate")
        b:Hide()
        b:RegisterForClicks("AnyUp")
        b:SetAttribute("useOnKeyDown", false)   -- /click sends an up click
        b:SetAttribute("type", "click")
        Menus.clicker = b
    end
    local g = _G.CommunitiesFrame
    b:SetAttribute("clickbutton", type(g) == "table" and type(g.InviteButton) == "table" and g.InviteButton or nil)
end

-- Lays the invite hand-over on a control: the game's window lent on the guild,
-- then the clicks above. enter and leave as Window.Handing's.
function Menus.InviteHand(control, enter, leave)
    local lend = ns.Clubs.LendOn(ns.Data.ClubId())
    ns.Window.Handing(control, function(button) Menus.InviteClicker(); lend(button) end, enter, leave, Menus.INVITE_ATTRS)
end

-- The game's CONFIRM_GUILD_LEAVE, asked with W.Ask.
function Menus.Leave()
    local name = (GetGuildInfo("player"))
    local text = CONFIRM_GUILD_LEAVE and name and string.format(CONFIRM_GUILD_LEAVE, name) or L["Leave the guild?"]
    DUI.Widgets.Ask({ key = "guildLeave", text = text, yes = ACCEPT or L["Accept"], no = CANCEL or L["Cancel"],
        macro = Menus.Slash("leave") })
end

-- The game's CONFIRM_GUILD_PROMOTE: hands the guild over, asked first.
function Menus.Promote(name)
    local text = CONFIRM_GUILD_PROMOTE and string.format(CONFIRM_GUILD_PROMOTE, name) or string.format(L["Make %s the guild master?"], name)
    DUI.Widgets.Ask({ key = "guildPromote", text = text, yes = ACCEPT or L["Accept"], no = CANCEL or L["Cancel"],
        macro = Menus.Slash("leader", name) })
end

local function social() return DUI.Social and DUI.Social.Data end

-- Invite, Suggest or Request, by what the game would offer for this member
-- (GetDisplayedInviteType through Social's Data.InviteKind).
function Menus.InviteKind(r)
    local S = social()
    return S and S.InviteKind and S.InviteKind({ guid = r.guid }) or "INVITE"
end
local INVITE_WORD = { INVITE = "PARTY_INVITE", SUGGEST_INVITE = "SUGGEST_INVITE", REQUEST_INVITE = "REQUEST_INVITE" }

-- Whisper and invite only reach someone in the game itself (not offline, not on
-- the phone app), and never yourself (UnitPopup's IsPlayerOffline and isMobile).
function Menus.Reachable(r) return r ~= nil and r.online and r.presence ~= "mobile" and not r.isSelf end

function Menus.InviteMember(r)
    local S = social()
    if not (S and Menus.Reachable(r) and r.name) then return end
    if Menus.InviteKind(r) == "REQUEST_INVITE" and type(C_PartyInfo) == "table" and type(C_PartyInfo.RequestInviteFromUnit) == "function" then
        C_PartyInfo.RequestInviteFromUnit(r.name)
    else
        S.Invite(r.name)
    end
end

-- A member's right-click: the game's COMMUNITIES_GUILD_MEMBER menu (camelot), in
-- its order. The roster gives no unit, so there's no Target. Notes, rank and
-- removal are on the member card, as in the game.
-- extra (optional): { delete = fn }: a chat line's "Delete message", for one you
-- may delete (the game's FRIEND menu puts it under Other).
function Menus.Member(r, owner, extra)
    if not r then return end
    local S = social()
    local rights = ns.Data.Rights()
    local keys, values, titles = {}, {}, {}
    local function add(key, text) keys[#keys + 1] = key; values[key] = text end
    local function title(key, text) add(key, text); titles[key] = true end
    title("title", r.name or "")
    local isFriend = S and S.IsFriendName and S.IsFriendName(r.name)
    -- Not the game's ADD_FRIEND: in Russian it says only "Add".
    if not r.isSelf and not isFriend then add("friend", L["Add friend"]) end
    title("interact", UNIT_FRAME_DROPDOWN_SUBSECTION_TITLE_INTERACT or L["Interact"])
    local inGroup = S and S.InGroup and S.InGroup(r.name)
    if Menus.Reachable(r) and not inGroup then
        local kind = Menus.InviteKind(r)
        add("invite", _G[INVITE_WORD[kind]] or L["Invite"])
    end
    if Menus.Reachable(r) then add("whisper", WHISPER or L["Whisper"]) end
    if not r.isSelf then
        local ignored = type(C_FriendList) == "table" and type(C_FriendList.IsOnIgnoredList) == "function" and C_FriendList.IsOnIgnoredList(r.name) == true
        add(ignored and "unignore" or "ignore", ignored and (IGNORE_REMOVE or L["Unignore"]) or (IGNORE or L["Ignore"]))
    end
    if rights.leader and not r.isSelf then add("promote", GUILD_PROMOTE or L["Promote to guild master"]) end
    title("other", UNIT_FRAME_DROPDOWN_SUBSECTION_TITLE_OTHER or L["Other"])
    if extra and extra.delete then add("delete", COMMUNITY_MESSAGE_DROP_DOWN_DELETE or L["Delete message"]) end
    if r.isSelf then add("leave", GUILD_LEAVE or L["Leave guild"]) end
    if S and S.CanReport and S.CanReport(r.guid) then add("report", REPORT_CLUB_MEMBER or L["Report@@player"]) end
    if not r.isSelf then add("copy", COPY_CHARACTER_NAME or L["Copy character name"]) end
    -- A title with nothing under it goes (Interact for yourself, say).
    local kept, kv = {}, {}
    for i, k in ipairs(keys) do
        local nextKey = keys[i + 1]
        if not (titles[k] and k ~= "title" and (nextKey == nil or titles[nextKey])) then kept[#kept + 1] = k; kv[k] = values[k] end
    end
    DUI.Widgets.OpenMenu(owner, kept, kv, nil, function(k)
        if k == "friend" then S.AddFriend(r.name)
        elseif k == "invite" then Menus.InviteMember(r)
        elseif k == "whisper" then S.Whisper(r.name)
        elseif k == "ignore" then S.Ignore(r.name)
        elseif k == "unignore" then S.Unignore(r.name)
        elseif k == "promote" then Menus.Promote(r.name)
        elseif k == "leave" then Menus.Leave()
        elseif k == "report" then S.Report("ClubMember", r.name, r.guid)
        elseif k == "copy" then S.CopyName(r.name)
        elseif k == "delete" then extra.delete() end
    end, nil, { atCursor = true, titles = titles, whisper = Menus.Reachable(r) and { whisper = { name = r.name } } or nil })
end

-- The game's Social settings, where its chat options are (the game's Chat tab
-- opens them on Shift-click, CommunitiesTabs.lua:11-20). The call underneath is
-- restricted: from a click, out of a fight.
function Menus.ChatSettings()
    if InCombatLockdown() then return end
    local S = type(Settings) == "table" and Settings or nil
    if S and S.SOCIAL_CATEGORY_ID and type(S.OpenToCategory) == "function" then
        DUI.SafeCall(S.OpenToCategory, S.SOCIAL_CATEGORY_ID)
    end
end

-- The guild card's right-click; gear = true for the header's gear, which adds
-- Chat settings and opens under it rather than at the mouse.
function Menus.Club(owner, gear)
    local club = ns.Data.Club()
    if not club then return end
    local rights = ns.Data.Rights()
    local keys, values = { "title" }, { title = club.name or GUILD or L["Guild"] }
    local hints
    local function add(key, text) keys[#keys + 1] = key; values[key] = text end
    add("clear", COMMUNITIES_LIST_DROP_DOWN_CLEAR_UNREAD_NOTIFICATIONS or L["Clear unread"])
    if rights.invite then add("invite", COMMUNITIES_LIST_DROP_DOWN_INVITE or L["Invite"]) end
    if rights.leader then add("control", GUILD_CONTROL_BUTTON_TEXT or L["Guild Control"]) end
    -- Recruitment: the club finder on, no account reason against it, not banned,
    -- the leader or an officer.
    if call(C_ClubFinder, "IsEnabled") == true and call(C_ClubFinder, "GetClubFinderDisableReason") == nil
        and call(C_ClubFinder, "IsPostingBanned", club.id) ~= true and (rights.leader or rights.officer) then
        add("recruit", GUILD_RECRUITMENT or L["Guild Recruitment"])
    end
    add("notify", COMMUNITIES_LIST_DROP_DOWN_COMMUNITIES_NOTIFICATION_SETTINGS or L["Notification settings"])
    if gear and type(Settings) == "table" and Settings.SOCIAL_CATEGORY_ID then
        if InCombatLockdown() then
            add("chat", L["Chat settings: not in a fight"])
            hints = { chat = true }
        else
            add("chat", COMMUNITIES_ADD_TO_CHAT_DROP_DOWN_CHAT_SETTINGS or L["Chat settings"])
        end
    end
    local me = club.id and call(C_Club, "GetMemberInfoForSelf", club.id)
    if type(me) == "table" and me.isSelf == true and not rights.leader then add("leave", GUILD_LEAVE or L["Leave guild"]) end
    local lend = ns.Clubs.LendOn(club.id)
    local function lit(row, on) if row.hl then row.hl:SetShown(on) end end
    DUI.Widgets.OpenMenu(owner, keys, values, nil, function(key)
        if key == "clear" then Menus.ClearUnread(club.id)
        elseif key == "chat" then Menus.ChatSettings()
        elseif key == "leave" then Menus.Leave() end
        -- The game's windows open only through the hand-over button (out of
        -- combat): a plain click on those rows can't open them.
    end, nil, {
        atCursor = not gear, titles = { title = true }, hints = hints,
        over = function(row, key)
            if key == "invite" then
                Menus.InviteHand(row, function(r) lit(r, true) end, function(r) lit(r, false) end)
            elseif key and Menus.HAND[key] then
                ns.Window.Handing(row, lend, function(r) lit(r, true) end, function(r) lit(r, false) end)
            else
                ns.Window.Handing(row, nil)
            end
        end,
        secure = function(key)
            for i = 1, #keys do
                local row = DUI.Widgets.MenuRow(i)
                if row and row.key == key then return ns.Window.PadHand(row) end
            end
        end,
    })
end
