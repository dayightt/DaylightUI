local stub = require("stub")
local GW = require("guildworld")

-- The guild window.

local function load(spec)
    spec = spec or {}
    -- spec.saved: the saved variables of an earlier session (a /reload).
    local world = GW.world(spec)
    stub.Load({ before = function() world(); if spec.saved then _G.DaylightUIDB = spec.saved end end })
    local ns = stub.guild
    ns.Data.Start()   -- the module's OnEnable, before the clubs load
    if spec.loaded ~= false then GW.ClubsLoad() end
    return ns
end

-- A frame of the world: timers (DUI.Soon runs on the next one).
local function frame(n)
    for _ = 1, n or 1 do stub.RunTimers() end
end

local function clean()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end

local function names(rows)
    local out = {}
    for _, r in ipairs(rows) do out[#out + 1] = r.name end
    return table.concat(out, ", ")
end

-- Data

T.test("data: members come back as plain rows in the game's default order", function()
    local ns = load()
    frame()
    local rows = ns.Data.Members()
    T.eq(#rows, 12)
    -- CommunitiesUtil CompareMembers: online, mobile, away, busy, offline; then level
    -- (highest first), rank order, role, name.
    T.eq(names(rows), "Aldric, Ysella, Corvin, Sunwalker, Brannoc, Lirien, Thessaly, Dorrik, Fenwick, Halvar, Odessa, Garrett")
    local me
    for _, r in ipairs(rows) do if r.isSelf then me = r end end
    T.eq(me.name, "Sunwalker")
    T.eq(me.class, "SHAMAN")
    T.eq(me.rank, "Officer")
    T.eq(me.rankOrder, 2)
    T.eq(me.presence, "online")
    T.eq(rows[6].presence, "mobile")
    T.eq(rows[7].presence, "away")
    T.eq(rows[8].presence, "busy")
    T.eq(rows[9].presence, "offline")
    T.eq(rows[9].lastOnline, 53)           -- hours since, from the year/month/day/hour fields
    T.eq(rows[10].lastOnline, 1)
    T.isnil(rows[1].lastOnline)
    T.eq(rows[1].race, "Human")
    for _, r in ipairs(rows) do
        for k, v in pairs(r) do T.falsy(issecretvalue(v), r.name .. "." .. k .. " is secret") end
    end
    T.falsy(ns.Data.Locked())
    T.eq(ns.Data.Club().name, "Lanterns of the Vale")
    clean()
end)

T.test("data: under chat lockdown Locked() is true and no field is compared", function()
    -- Locked before the first read: the client hands back secret ids, which
    -- GetMemberInfo refuses from addon code. Nothing is read, nothing errors.
    local ns = load()
    stub.SetRestriction("PvPMatch", true)
    stub.SetRestriction("Chat", true)
    frame()
    T.truthy(ns.Data.Locked())
    T.eq(#ns.Data.Members(), 0)
    T.eq(#GW.Calls("GetMemberInfo"), 0)
    clean()

    -- Read before the lockdown: the list stays as it was, and nothing is asked
    -- again until the lockdown ends.
    ns = load()
    frame()
    T.eq(#ns.Data.Members(), 12)
    local asked = #GW.Calls("GetMemberInfo")
    stub.SetRestriction("Chat", true)
    GW.Presence("Odessa", "Online")
    frame()
    T.truthy(ns.Data.Locked())
    T.eq(#ns.Data.Members(), 12)
    T.eq(#GW.Calls("GetMemberInfo"), asked)
    for _, r in ipairs(ns.Data.Members()) do T.falsy(issecretvalue(r.name)) end
    stub.SetRestriction("Chat", false)
    frame()
    T.falsy(ns.Data.Locked())
    local rows = ns.Data.Members()
    local odessa
    for _, r in ipairs(rows) do if r.name == "Odessa" then odessa = r end end
    T.eq(odessa.presence, "online")
    clean()
end)

T.test("data: a burst of roster events fires GuildRoster once", function()
    local ns = load()
    frame()
    local fired = 0
    DaylightUI.On("GuildRoster", function() fired = fired + 1; ns.Data.Members() end)
    ns.Data.Members()
    local asked = #GW.Calls("GetMemberInfo")
    for _ = 1, 40 do GW.Presence("Thessaly", "Online"); GW.Roster() end
    frame()
    T.eq(fired, 1)
    T.eq(#GW.Calls("GetMemberInfo") - asked, 12)   -- one read of the twelve
    clean()
end)

T.test("data: until the clubs load nothing is read and the roster waits", function()
    local ns = load({ loaded = false })
    frame()
    T.falsy(ns.Data.Ready())
    T.eq(#ns.Data.Members(), 0)
    T.eq(#GW.Calls("GetMemberInfo"), 0)
    T.eq(#GW.Calls("C_Club.early") > 0 and GW.Calls("C_Club.early")[1][1] or "none", "none")
    local fired = 0
    DaylightUI.On("GuildRoster", function() fired = fired + 1 end)
    GW.ClubsLoad()
    frame()
    T.truthy(ns.Data.Ready())
    T.eq(fired, 1)
    T.eq(#ns.Data.Members(), 12)
    clean()
end)

T.test("data: not in a guild, no club and no rows", function()
    local ns = load({ inGuild = false })
    frame()
    T.isnil(ns.Data.Club())
    T.eq(#ns.Data.Members(), 0)
    clean()
end)

T.test("data: sorts as the game's column header does", function()
    local ns = load()
    frame()
    local D = ns.Data
    local rows = D.Members()
    -- Name: the server's own order, reversed on the second click.
    T.eq(names(D.Sort(rows, "name")), "Aldric, Brannoc, Corvin, Dorrik, Fenwick, Garrett, Halvar, Lirien, Odessa, Sunwalker, Thessaly, Ysella")
    T.eq(D.Sort(rows, "name", true)[1].name, "Ysella")
    -- Numbers: the game's first click puts the lowest first; reversed, the highest.
    T.eq(D.Sort(rows, "level")[1].name, "Garrett")
    T.eq(D.Sort(rows, "level", true)[1].level, 60)
    -- Rank order: guild master first on the first click.
    T.eq(D.Sort(rows, "rankOrder")[1].name, "Aldric")
    -- Zone: members with a last-online time first, longest away first (the
    -- fields are time since: TimeUtil.GetRecentTimeDate), as the game's first click.
    local z = D.Sort(rows, "zone")
    T.eq(z[1].name, "Garrett")
    T.eq(z[2].name, "Fenwick")
    T.eq(z[3].name, "Odessa")
    T.eq(z[4].name, "Halvar")
    T.eq(D.Sort(rows, "zone", true)[1].name ~= "Garrett", true)
    -- The list handed in is left as it was.
    T.eq(rows[1].name, "Aldric")
    clean()
end)

T.test("data: the player's guild rights", function()
    local ns = load({ rights = { invite = true, editNote = true } })
    local r = ns.Data.Rights()
    T.truthy(r.invite)
    T.truthy(r.editNote)
    T.falsy(r.remove)
    T.falsy(r.viewOfficer)
    T.falsy(r.leader)
    clean()
end)

-- The window

-- A frame of the world for the window: timers, the follower's look, the moves.
local function tick(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        local d = DaylightUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

-- The guild key (the game's ToggleGuildFrame) opens ours.
local function open(ns)
    GW.Toggle()
    tick(20)
    return ns.Window.frame
end

local function tab(ns, id)
    stub.Key(function() ns.Window.ShowTab(id, true) end)
    tick(20)
end

local Win = function() return DaylightUI.Win end

-- The fake game doesn't lay frames out: give a control a spot on screen, so the
-- hand-over button can lie over it.
local function onScreen(b)
    b.GetLeft, b.GetBottom = function() return 600 end, function() return 700 end
    b.GetWidth, b.GetHeight = function() return 20 end, function() return 20 end
    return b
end

-- Hover a hand-over control and click the secure button laid over it.
local function handOver(b)
    onScreen(b)
    b:GetScript("OnEnter")(b)
    local hand = _G.DaylightUIGuildHand
    T.truthy(hand and hand:IsShown(), "the hand-over button sits on it")
    stub.SecureClick(hand, "LeftButton")
    return hand
end

T.test("window: the guild key opens ours in the game's place", function()
    local ns = load()
    local f = open(ns)
    T.truthy(f and Win().IsOpen(f), "ours open")
    T.eq(CommunitiesFrame:GetParent(), Win().Followers.hidden, "the game's frame is parked")
    T.eq(#GW.Calls("GameOnShow"), 0, "parked: the game's OnShow never ran")
    T.truthy(#GW.Calls("GuildRoster") > 0, "ours asks for the roster itself")
    T.eq(f.title:GetText(), "Lanterns of the Vale")
    local sub = f.sub:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    T.eq(sub, "7 online · 12 members · Officer")   -- online, away, busy count; the phone app doesn't (ML.lua UpdateMemberCount)
    T.eq(#f.tabs, 4)
    T.eq(f.tabs[1].id, "roster")
    T.eq(f.tabs[4].id, "info")
    clean()
end)

T.test("window: built from the kit: header, tabs, swap icon, nothing of the game's", function()
    local ns = load()
    local f = open(ns)
    T.truthy(f.portrait and f.portrait:IsShown(), "the tabard in the portrait")
    T.truthy(f.swap and f.swap:IsShown(), "the swap icon")
    T.eq(f.spec.w, ns.Window.W + ns.Window.RAIL)
    T.eq(f:GetWidth(), ns.Window.W + ns.Window.RAIL)
    T.eq(f:GetHeight(), ns.Window.H)
    clean()
end)

T.test("window: closing ours hides the game's; the key again closes ours", function()
    local ns = load()
    local f = open(ns)
    ns.Window.Close()
    tick(20)
    T.falsy(CommunitiesFrame:IsShown(), "the game's frame hidden too")
    T.falsy(Win().IsOpen(f))
    open(ns)
    T.truthy(Win().IsOpen(f))
    GW.Toggle()
    tick(20)
    T.falsy(Win().IsOpen(f), "ours follows")
    clean()
end)

T.test("window: Escape closes", function()
    local ns = load()
    local f = open(ns)
    GW.Escape()
    tick(20)
    T.falsy(Win().IsOpen(f))
    clean()
end)

T.test("window: opens in a fight", function()
    -- Pressed in a fight before the game's frame was ever parked: the game's shows
    -- as itself (parking waits for the fight's end); ours takes over after.
    local ns = load()
    stub.secure = true
    stub.EnterCombat()
    GW.Toggle()
    tick(20)
    T.truthy(CommunitiesFrame:IsVisible(), "the game's window shows in the fight")
    T.falsy(ns.Window.frame and Win().IsOpen(ns.Window.frame), "ours waits")
    GW.Toggle()
    tick(5)
    stub.LeaveCombat()
    stub.secure = false
    tick(5)
    local f = open(ns)
    T.truthy(Win().IsOpen(f), "after the fight the key opens ours")
    T.eq(CommunitiesFrame:GetParent(), Win().Followers.hidden)
    -- Parked, it opens and closes in a fight too (nothing of it is protected).
    GW.Toggle()
    tick(20)
    stub.secure = true
    stub.EnterCombat()
    open(ns)
    T.truthy(Win().IsOpen(f))
    GW.Toggle()
    tick(20)
    T.falsy(Win().IsOpen(f))
    stub.LeaveCombat()
    stub.secure = false
    clean()
end)

T.test("window: opens on Roster the first time, then on the tab last used", function()
    local ns = load()
    local f = open(ns)
    T.eq(f.tab, "roster")
    tab(ns, "news")
    ns.Window.Close()
    tick(20)
    open(ns)
    T.eq(f.tab, "news")
    T.eq(ns.module.db.tab, "news", "kept for next time")
    clean()
end)

T.test("window: no minimize button", function()
    local ns = load()
    local f = open(ns)
    for _, b in ipairs({ f:GetChildren() }) do
        T.falsy(b.minimize or b.MaximizeButton or b.MinimizeButton, "a minimize button")
    end
    T.isnil(f.minimize)
    clean()
end)

T.test("window: the swap icon hands over to the game's window and it stays picked", function()
    stub.Load({ before = function() GW.world({ communities = true })() end, skins = true })
    local ns = stub.guild
    GW.ClubsLoad()
    local f = open(ns)
    T.truthy(Win().IsOpen(f))
    T.isnil(stub.skins.Kit.ShellOf(CommunitiesFrame), "the skins leave it alone while covered")
    -- Hovering the icon lays the secure hand-over button on it; its click lets go
    -- of the game's window, then clicks the game's guild button.
    local hand = handOver(f.swap)
    T.eq(hand:GetAttribute("macrotext1"), "/click GuildMicroButton")
    tick(10)
    local shows = GW.Calls("GameOnShow")
    T.eq(#shows, 1)
    T.eq(shows[1][1], "game", "the game's OnShow ran as the game's own code, untainted")
    T.eq(DaylightUI:Get("Guild", "enabled"), false, "the pick is saved")
    T.falsy(Win().IsOpen(f), "ours steps aside")
    T.eq(CommunitiesFrame:GetParent(), UIParent, "the game's window is back")
    T.truthy(CommunitiesFrame:IsVisible(), "and shows")
    T.truthy(ns.Window.swap.link:IsShown(), "with its way back")
    T.falsy(ns.Window.Covers())
    stub.RunTimers()
    T.truthy(stub.skins.Kit.ShellOf(CommunitiesFrame), "in the Daylight UI look")
    GW.Close()
    tick(10)
    GW.Toggle()
    tick(20)
    T.falsy(Win().IsOpen(f), "the key opens the game's window next time")
    T.truthy(CommunitiesFrame:IsVisible())
    clean()
end)

T.test("window: in a fight the swap icon waits, and never shows the game's window from Daylight UI's code", function()
    local ns = load({ communities = true })
    local f = open(ns)
    stub.secure = true
    stub.EnterCombat()
    T.falsy(_G.DaylightUIGuildHand and _G.DaylightUIGuildHand:IsShown())
    f.swap:Click()
    tick(5)
    T.truthy(Win().IsOpen(f), "nothing changes in the fight")
    stub.LeaveCombat()
    stub.secure = false
    tick(10)
    T.eq(DaylightUI:Get("Guild", "enabled"), false)
    T.falsy(Win().IsOpen(f))
    T.falsy(CommunitiesFrame:IsShown(), "closed, not shown from Daylight UI's code")
    for _, c in ipairs(GW.Calls("GameOnShow")) do T.eq(c[1], "game") end
    GW.Toggle()
    tick(10)
    T.truthy(CommunitiesFrame:IsVisible(), "the key opens the game's window")
    clean()
end)

T.test("window: the game's window's link switches back, no reload", function()
    stub.Load({ before = function() GW.world({ enabled = false, communities = true })() end, skins = true })
    local ns = stub.guild
    GW.ClubsLoad()
    GW.Toggle()
    tick(5)
    T.isnil(ns.Window.frame, "nothing built while the game's is picked")
    local b = ns.Window.swap.link
    T.truthy(b and b:IsShown(), "the game's window has the switch")
    b:Click()
    tick(20)
    T.eq(DaylightUI:Get("Guild", "enabled"), true)
    local f = ns.Window.frame
    T.truthy(f and Win().IsOpen(f), "ours opens in its place")
    T.eq(CommunitiesFrame:GetParent(), Win().Followers.hidden)
    T.truthy(CommunitiesFrame:IsShown(), "still open underneath, so the key closes both")
    GW.Toggle()
    tick(20)
    T.falsy(Win().IsOpen(f))
    clean()
end)

T.test("window: switched off, the game's window stays the game's", function()
    local ns = load({ enabled = false })
    T.isnil(ns.Window.frame, "nothing built")
    GW.Toggle()
    tick(5)
    T.eq(CommunitiesFrame:GetParent(), UIParent, "not parked")
    T.truthy(CommunitiesFrame:IsVisible())
    clean()
end)

T.test("window: a profile saved before this release opens ours", function()
    local saved = require("release_check").Copy(require("release_data").saved)
    stub.Load({ before = function() GW.world()(); DaylightUIDB = saved end })
    local ns = stub.guild
    ns.Data.Start()
    GW.ClubsLoad()
    T.eq(DaylightUI:Get("Guild", "enabled"), true)
    local f = open(ns)
    T.truthy(f and Win().IsOpen(f))
    clean()
end)

T.test("window: the window never calls ToggleGuildFrame or loads a game addon", function()
    local ns = load()
    local f = open(ns)
    for _, id in ipairs(ns.Window.PAGES) do tab(ns, id) end
    ns.Window.Close()
    tick(20)
    for _, c in ipairs(GW.Calls("ToggleGuildFrame")) do T.eq(c[1], "game", "ToggleGuildFrame from Daylight UI's code") end
    T.eq(#GW.Calls("AddonLoad"), 0, "a game addon loaded from Daylight UI's code")
    T.truthy(f)
    clean()
end)

T.test("window: not in a guild, it says so", function()
    local ns = load({ inGuild = false })
    local f = open(ns)
    T.truthy(Win().IsOpen(f))
    T.eq(f.title:GetText(), GUILD or "Guild")
    T.truthy(f.sub:GetText():find("not in a guild", 1, true), f.sub:GetText())
    clean()
end)

-- The left column

-- Two communities (one a favorite), a Battle.net group and an invitation.
local CLUBS = {
    { id = 501, name = "Deadmines Regulars", type = "Character", joined = 300,
        streams = { { id = 1, name = "General", type = 0, unread = true } } },
    { id = 502, name = "Stormwind Crafters", type = "Character", joined = 200, favorite = 50,
        streams = { { id = 1, name = "General", type = 0 } } },
    { id = 503, name = "Old Friends", type = "BattleNet", joined = 400,
        streams = { { id = 1, name = "General", type = 0, unread = true, filter = 0 } } },
}
local INVITES = { { id = 601, name = "Night Owls", type = "Character" } }

local function clubsSpec(extra)
    local spec = { clubs = CLUBS, invitations = INVITES }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return spec
end

local function cards(ns)
    local out = {}
    for _, c in ipairs(ns.Clubs.Cards()) do
        if c.kind ~= "join" and c.kind ~= "find" and c.kind ~= "finder" then
            out[#out + 1] = c.name .. (c.unread and "*" or "")
        end
    end
    return table.concat(out, ", ")
end

-- Our menu (W.OpenMenu): its keys, a pick, and its options.
local function menuOf(fn)
    local W = DaylightUI.Widgets
    local seen
    local real = W.OpenMenu
    W.OpenMenu = function(_, keys, values, _, onPick, _, opts) seen = { keys = keys, values = values, pick = onPick, opts = opts } end
    fn()
    W.OpenMenu = real
    return seen
end

local function rightClick(b) return menuOf(function() b:GetScript("OnClick")(b, "RightButton") end) end

T.test("clubs: the left column lists the guild first, then favorites, then communities, with unread marks", function()
    local ns = load(clubsSpec())
    open(ns)
    -- CommunitiesUtil.SortClubs: the guild, favorites, character communities before
    -- Battle.net groups, the latest joined first. Invitations come after, as the
    -- picked mock-up has them. The Battle.net group's channel is set to None: no mark.
    T.eq(cards(ns), "Lanterns of the Vale, Stormwind Crafters, Deadmines Regulars*, Old Friends, Night Owls*")
    T.eq(ns.Clubs.Cards()[1].kind, "guild")
    T.eq(ns.Clubs.Cards()[5].kind, "invite")
    local line = ns.Clubs.Line("guild")
    T.truthy(line and line:IsShown(), "the guild's card shows")
    T.eq(line:GetHeight(), ns.Clubs.CARD)
    T.eq(ns.Clubs.W, 156)
    T.truthy(line.lineSpec.picked, "the guild's card is the picked one")
    T.truthy(ns.Clubs.Line("club:501").dot:IsShown(), "unread mark on the avatar")
    T.falsy(ns.Clubs.Line("club:502").dot:IsShown())
    -- Something new in the guild's channel marks the guild's card.
    GW.Unread(GW.CLUB, 1)
    tick(5)
    T.truthy(ns.Clubs.Line("guild").dot:IsShown())
    clean()

    -- Chat switched off for the account (C_SocialRestrictions): no marks at all.
    ns = load(clubsSpec({ canChat = false }))
    open(ns)
    T.eq(cards(ns), "Lanterns of the Vale, Stormwind Crafters, Deadmines Regulars, Old Friends, Night Owls")
    clean()
end)

T.test("clubs: an invitation shows as a card; a click lends the game's window on that page", function()
    local ns = load(clubsSpec({ communities = true }))
    local f = open(ns)
    local line = ns.Clubs.Line("invite:601")
    T.eq(line.sub:GetText(), ns.Clubs.Kind("invite"))
    handOver(line)
    tick(10)
    local shows = GW.Calls("GameOnShow")
    T.eq(#shows, 1)
    T.eq(shows[1][1], "game", "shown by the game's own code")
    T.eq(C_CVar.GetCVar("lastSelectedClubId"), "601", "the game's window opens on it (UpdateClubSelection)")
    T.falsy(Win().IsOpen(f), "ours steps aside")
    T.eq(DaylightUI:Get("Guild", "enabled"), true, "only lent: ours stays the pick")
    -- Closed, the game's window is parked again and the key opens ours.
    GW.Close()
    tick(10)
    open(ns)
    T.truthy(Win().IsOpen(f))
    clean()
end)

T.test("clubs: a community's card lends the game's window on that community", function()
    local ns = load(clubsSpec({ communities = true }))
    local f = open(ns)
    local hand = handOver(ns.Clubs.Line("club:501"))
    T.eq(hand:GetAttribute("type2"), "macro", "a right-click hands over too: its menu is the game's")
    tick(10)
    T.eq(#GW.Calls("GameOnShow"), 1)
    T.eq(GW.Calls("GameOnShow")[1][1], "game")
    T.eq(C_CVar.GetCVar("lastSelectedClubId"), "501")
    T.falsy(Win().IsOpen(f))
    -- The guild's own card isn't a hand-over: a click stays here.
    GW.Close()
    tick(10)
    open(ns)
    local g = onScreen(ns.Clubs.Line("guild"))
    g:GetScript("OnEnter")(g)
    T.falsy(_G.DaylightUIGuildHand:IsShown() and _G.DaylightUIGuildHand.row == g, "no hand-over on the guild's card")
    -- In a fight nothing is laid over a card, and a click shows nothing of the game's.
    stub.secure = true
    stub.EnterCombat()
    local c = onScreen(ns.Clubs.Line("club:501"))
    c:GetScript("OnEnter")(c)
    c:GetScript("OnClick")(c, "LeftButton")
    tick(5)
    T.eq(#GW.Calls("GameOnShow"), 1, "nothing shown from Daylight UI's code")
    stub.LeaveCombat()
    stub.secure = false
    clean()
end)

T.test("clubs: right-click the guild's card: the game's menu, its show rules and what each does", function()
    -- An officer: no Guild Control (leader only); Leave guild (not the leader).
    local ns = load(clubsSpec({ communities = true }))
    open(ns)
    local m = rightClick(ns.Clubs.Line("guild"))
    T.eq(table.concat(m.keys, ","), "title,clear,invite,notify,leave")
    T.eq(m.values.title, "Lanterns of the Vale")
    -- Guild Recruitment only with the club finder on; Invite only with the right.
    ns = load(clubsSpec({ communities = true, finder = true, rights = { officer = true } }))
    open(ns)
    m = rightClick(ns.Clubs.Line("guild"))
    T.eq(table.concat(m.keys, ","), "title,clear,recruit,notify,leave")
    -- The guild master: Guild Control, no Leave guild.
    local mem = GW.Members()
    mem[1].rank, mem[2].rank = 1, 2
    ns = load(clubsSpec({ communities = true, members = mem }))
    open(ns)
    m = rightClick(ns.Clubs.Line("guild"))
    T.eq(table.concat(m.keys, ","), "title,clear,invite,control,notify")

    -- Clear unread advances every channel's marker.
    GW.Unread(GW.CLUB, 1)
    GW.Unread(GW.CLUB, 2)
    tick(5)
    T.truthy(ns.Clubs.Line("guild").dot:IsShown())
    m.pick("clear")
    T.eq(#GW.Calls("AdvanceStreamViewMarker"), 2)
    tick(5)
    T.falsy(ns.Clubs.Line("guild").dot:IsShown())

    -- Guild Control, Notification settings and Guild Recruitment are the game's
    -- window: the row gets the hand-over button; nothing opens them from
    -- Daylight UI's code.
    T.truthy(m.opts and m.opts.over, "the menu lays hand-over rows")
    for _, key in ipairs({ "control", "notify" }) do
        local row = onScreen(CreateFrame("Button", nil, UIParent))
        m.opts.over(row, key)
        row:GetScript("OnEnter")(row)
        T.truthy(_G.DaylightUIGuildHand:IsShown(), key .. ": hand-over on its row")
        _G.DaylightUIGuildHand:Hide()
        m.opts.over(row, nil)   -- the row reused by another menu
        row:GetScript("OnEnter")(row)
        T.falsy(_G.DaylightUIGuildHand:IsShown(), key .. ": nothing left on a reused row")
    end
    local row = onScreen(CreateFrame("Button", nil, UIParent))
    m.opts.over(row, "clear")
    row:GetScript("OnEnter")(row)
    T.falsy(_G.DaylightUIGuildHand:IsShown(), "Clear unread is Daylight UI's own")
    T.eq(#GW.Calls("AddonLoad"), 0)
    clean()

    -- Leave guild: asks first, then the game's /gquit.
    ns = load(clubsSpec())
    open(ns)
    local W = DaylightUI.Widgets
    m = rightClick(ns.Clubs.Line("guild"))
    m.pick("leave")
    T.truthy(W.Asking(), "asks first")
    T.eq(#GW.Calls("GuildLeave"), 0)
    stub.ClickReload()
    T.eq(#GW.Calls("GuildLeave"), 1)
    clean()

    -- Invite: the client refuses C_GuildInfo.Invite from addon code and from any
    -- macro, the game's own /ginvite too. So the row hands over: the game's
    -- window opens on the guild and its own Invite button opens its name box.
    ns = load(clubsSpec())
    open(ns)
    m = rightClick(ns.Clubs.Line("guild"))
    local row = onScreen(CreateFrame("Button", nil, UIParent))
    m.opts.over(row, "invite")
    row:GetScript("OnEnter")(row)
    T.truthy(_G.DaylightUIGuildHand:IsShown(), "invite: hand-over on its row")
    stub.SecureClick(_G.DaylightUIGuildHand, "LeftButton")
    T.eq(#GW.Calls("GameInviteBox"), 1, "the game's own name box")
    T.eq(GW.Calls("GameInviteBox")[1][1], "game")
    GW.AcceptInvite("Mirelle")
    T.eq(#GW.Calls("GuildInvite"), 1)
    T.eq(GW.Calls("GuildInvite")[1][1], "Mirelle")
    T.eq(#GW.Calls("AddonLoad"), 0)
    clean()
    -- The old way, a secure /ginvite macro button, gets the game's "A macro
    -- script has been blocked" box.
    local mac = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    mac:SetAttribute("useOnKeyDown", false)
    mac:SetAttribute("type", "macro")
    mac:SetAttribute("macrotext", "/ginvite Kaelen")
    stub.SecureClick(mac, "LeftButton")
    T.eq(#GW.Calls("GuildInvite"), 1, "refused")
    T.eq(stub.errors[1], "MACRO_ACTION_FORBIDDEN: C_GuildInfo.Invite()")
    stub.errors = {}
end)

T.test("clubs: Join or create opens the game's dialog through the game's own command", function()
    -- AddCommunitiesFlow_Toggle lives in Blizzard_Communities, which Daylight UI never
    -- loads: the row's secure button runs the game's /community join instead.
    local ns = load(clubsSpec())
    local f = open(ns)
    local line = ns.Clubs.Line("join")
    T.truthy(line and line:IsShown())
    T.eq(line:GetHeight(), ns.Clubs.QUIET)
    local hand = handOver(line)
    T.eq(hand:GetAttribute("macrotext1"), "/community join")
    tick(10)
    T.eq(GW.Calls("AddCommunitiesFlow")[1][1], "game")
    T.eq(GW.Calls("GameOnShow")[1][1], "game")
    T.falsy(Win().IsOpen(f))
    T.eq(#GW.Calls("AddonLoad"), 0)
    clean()
    -- No communities on this realm (ShouldAllowClubType): no row.
    ns = load(clubsSpec({ communitiesOn = false }))
    open(ns)
    T.isnil(ns.Clubs.Line("join"))
    clean()
end)

T.test("clubs: finder rows only when the finder is on, off with the game's reason", function()
    local ns = load(clubsSpec())
    open(ns)
    T.isnil(ns.Clubs.Line("find"), "the finder is off on Forever: no row")
    T.isnil(ns.Clubs.Line("finder"))
    ns = load(clubsSpec({ finder = true }))
    open(ns)
    T.truthy(ns.Clubs.Line("find"), "Find a community")
    -- Guild finder: first of the foot when not in a guild, last when in one.
    local foot = {}
    for _, c in ipairs(ns.Clubs.Cards()) do if c.quiet then foot[#foot + 1] = c.kind end end
    T.eq(table.concat(foot, ","), "find,join,finder")
    ns = load(clubsSpec({ finder = true, inGuild = false }))
    open(ns)
    foot = {}
    for _, c in ipairs(ns.Clubs.Cards()) do if c.quiet then foot[#foot + 1] = c.kind end end
    T.eq(table.concat(foot, ","), "finder,find,join")
    ns = load(clubsSpec({ finder = true, finderReason = 1 }))
    open(ns)
    local line = ns.Clubs.Line("find")
    T.truthy(line.lineSpec.dim, "off")
    T.truthy(ns.Clubs.Reason("find"), "with the game's reason")
    clean()
end)

T.test("clubs: under chat lockdown the column keeps its last read", function()
    local ns = load(clubsSpec())
    open(ns)
    local before = cards(ns)
    stub.SetRestriction("PvPMatch", true)
    stub.SetRestriction("Chat", true)
    GW.Unread(502, 1)
    tick(5)
    T.eq(cards(ns), before)
    clean()
end)

-- The roster

local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- The roster's rows as names (sections as "[ONLINE n]"), from the table itself.
local function roster(ns)
    local out = {}
    for _, d in ipairs(ns.Roster.page.table.rows) do
        if d.kind == "sec" then out[#out + 1] = "[" .. d.id .. " " .. d.n .. "]"
        else out[#out + 1] = d.r.name end
    end
    return table.concat(out, ", ")
end

-- The frame showing a member's row.
local function rowOf(ns, name)
    local t = ns.Roster.page.table
    for i, d in ipairs(t.rows) do
        if d.kind == "member" and d.r.name == name then return t.shown[i], d, i end
    end
end

local function head(ns, id) return ns.Roster.page.table.head.cells[id] end

local function showOffline(spec)
    spec = spec or {}
    spec.cvars = { communitiesShowOffline = "1" }
    return spec
end

T.test("roster: the game's columns in its order, rows in the game's default order under Online and Offline", function()
    local ns = load(showOffline())
    open(ns)
    local ids = {}
    for _, c in ipairs(ns.Roster.page.table.head.cols) do ids[#ids + 1] = c.id end
    T.eq(table.concat(ids, ","), "classID,name,level,zone,rankOrder,note")
    T.eq(roster(ns), "[on 8], Aldric, Ysella, Corvin, Sunwalker, Brannoc, Lirien, Thessaly, Dorrik, [off 4], Fenwick, Halvar, Odessa, Garrett")
    local b = rowOf(ns, "Brannoc")
    T.truthy(b and b:IsShown(), "a row on screen")
    T.eq(b:GetHeight(), ns.Roster.ROW)
    T.eq(b.zone:GetText(), "Badlands")
    T.eq(b.rank:GetText(), "Veteran")
    T.eq(b.level:GetText(), "52")
    clean()
end)

T.test("roster: a member's class icon follows the class icon set picked in the unit frames", function()
    local ns = load(showOffline())
    local DUI = _G.DaylightUI
    local was = DUI.ClassIcon
    DUI.ClassIcon = function(token) return "Pack\\" .. token .. ".tga", 0.125, 0.25, 0.5, 0.625 end
    open(ns)
    ns.Roster.Render(true)
    local b = rowOf(ns, "Aldric")
    T.eq(b.class:GetTexture(), "Pack\\WARRIOR.tga", "the picked set's art")
    local l, r, t, bt = b.class:GetTexCoord()
    T.eq(table.concat({ l, r, t, bt }, ","), "0.125,0.25,0.5,0.625", "its cell")
    -- Unit frames off: Daylight UI's own set, not the game's round icons.
    DUI.ClassIcon = nil
    ns.Roster.Render(true)
    T.eq(b.class:GetTexture(), DUI.MEDIA .. "class\\warrior.tga", "Daylight UI's own")
    DUI.ClassIcon = was
    clean()
end)

T.test("roster: a header click sorts, again reverses; Level starts highest first", function()
    local ns = load(showOffline())
    open(ns)
    head(ns, "level"):Click()
    tick(2)
    T.eq(roster(ns):match("^%[on 8%], (%a+)"), "Aldric", "highest first")
    T.eq(roster(ns):match("%[on 8%], [^%[]*, (%a+), %[off"), "Dorrik", "lowest last among the online")
    head(ns, "level"):Click()
    tick(2)
    T.eq(roster(ns):match("^%[on 8%], (%a+)"), "Dorrik", "again: lowest first")
    -- A text column starts the game's way: Z to A (CompareMembersByAttribute(rhs, lhs)).
    head(ns, "zone"):Click()
    tick(2)
    clean()
end)

T.test("roster: name sorts in the server's order; zone puts the longest away first among the offline", function()
    local ns = load(showOffline())
    open(ns)
    head(ns, "name"):Click()
    tick(2)
    T.eq(roster(ns), "[on 8], Aldric, Brannoc, Corvin, Dorrik, Lirien, Sunwalker, Thessaly, Ysella, [off 4], Fenwick, Garrett, Halvar, Odessa")
    head(ns, "zone"):Click()
    tick(2)
    T.eq(roster(ns):match("%[off 4%], (.*)$"), "Garrett, Fenwick, Odessa, Halvar")
    clean()
end)

T.test("roster: Offline folds, and the fold is the game's show-offline CVar", function()
    local ns = load()
    open(ns)
    T.eq(roster(ns):match("%[off 4%].*$"), "[off 4]", "folded: the game's default hides offline members")
    local t = ns.Roster.page.table
    local _, _, i
    for n, d in ipairs(t.rows) do if d.kind == "sec" and d.id == "off" then i = n end end
    t.shown[i]:Click()
    tick(2)
    T.eq(C_CVar.GetCVar("communitiesShowOffline"), "1", "the game's own setting")
    T.truthy(roster(ns):find("Garrett", 1, true))
    clean()
end)

T.test("roster: zone shows last online for offline members and Mobile for mobile ones; offline dimmed, names in class color", function()
    local ns = load(showOffline())
    open(ns)
    local b = rowOf(ns, "Lirien")
    T.eq(b.zone:GetText(), COMMUNITIES_PRESENCE_MOBILE_CHAT or "Mobile")
    local o = rowOf(ns, "Garrett")
    T.truthy(o.zone:GetText() ~= "" and o.zone:GetText() ~= "Offline", "when last online: " .. tostring(o.zone:GetText()))
    local r, g, bl = o.name:GetTextColor()
    local off = DaylightUI.Style.INK.OFF
    T.near(r, off[1], 0.01); T.near(g, off[2], 0.01); T.near(bl, off[3], 0.01)
    local y = rowOf(ns, "Ysella")
    local cr, cg, cb = DaylightUI.Style.ClassTextColor("PRIEST")
    local yr, yg, yb = y.name:GetTextColor()
    T.near(yr, cr, 0.01); T.near(yg, cg, 0.01); T.near(yb, cb, 0.01)
    T.truthy(rowOf(ns, "Aldric").crown:IsShown(), "the guild master wears the crown")
    T.falsy(rowOf(ns, "Brannoc").crown:IsShown())
    clean()
end)

T.test("roster: hover shows rank, level race class, zone, note", function()
    local ns = load(showOffline())
    open(ns)
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    local Tips, text, saved = DaylightUI.Tips, {}, {}
    for _, k in ipairs({ "Title", "Sub", "Text", "Line" }) do
        saved[k] = Tips[k]
        Tips[k] = function(a, b, ...)
            text[#text + 1] = plain(a) .. (type(b) == "string" and (" " .. plain(b)) or "")
            return saved[k](a, b, ...)
        end
    end
    local b, d = rowOf(ns, "Sunwalker")
    ns.Roster.Tip(b, d.r)
    for k, fn in pairs(saved) do Tips[k] = fn end
    local all = table.concat(text, " | ")
    for _, want in ipairs({ "Sunwalker", "Officer", "58", "Shaman", "Stranglethorn Vale", "Resto, Thu raids" }) do
        T.truthy(all:find(want, 1, true), want .. " in: " .. all)
    end
    clean()
end)

T.test("roster: until the client has the members it says it's loading, and asks for them as the game does", function()
    local ns = load({ ready = false })
    open(ns)
    tick(5)
    local page = ns.Roster.page
    T.truthy(page.empty:IsShown())
    T.eq(page.empty:GetText(), DaylightUI.L["Loading members..."])
    T.truthy(#GW.Calls("FocusMembers") >= 1, "the member list is focused, as the game's does on show")
    GW.state.ready = true
    stub.FireEvent("CLUB_MEMBERS_UPDATED", GW.CLUB)
    tick(5)
    T.falsy(page.empty:IsShown())
    T.truthy(roster(ns):find("Sunwalker", 1, true))
    clean()
end)

T.test("roster: a member of the other faction gets the game's faction mark and its tooltip lines", function()
    local members = GW.Members()
    members[4].faction = 0
    local ns = load(showOffline({ members = members }))
    open(ns)
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    local b, d = rowOf(ns, "Brannoc")
    T.truthy(b.faction:IsShown(), "Horde in an Alliance player's list")
    T.falsy(rowOf(ns, "Ysella").faction:IsShown(), "your own faction: no mark")
    local Tips, text, saved = DaylightUI.Tips, {}, {}
    for _, k in ipairs({ "Title", "Sub", "Text", "Line" }) do
        saved[k] = Tips[k]
        Tips[k] = function(a, ...) text[#text + 1] = plain(a); return saved[k](a, ...) end
    end
    ns.Roster.Tip(b, d.r)
    for k, fn in pairs(saved) do Tips[k] = fn end
    local all = table.concat(text, " | ")
    T.truthy(all:find("Horde Player", 1, true), all)
    T.truthy(all:find("This player is Horde", 1, true), all)
    clean()
end)

T.test("roster: a click opens the card, the same row again closes it", function()
    local ns = load(showOffline())
    local f = open(ns)
    local b = rowOf(ns, "Brannoc")
    b:Click()
    tick(20)
    T.truthy(ns.Window.side.roster, "the window makes room for the card")
    T.eq(ns.Roster.Picked().name, "Brannoc")
    b = rowOf(ns, "Brannoc")
    b:Click()
    tick(20)
    T.isnil(ns.Window.side.roster)
    T.isnil(ns.Roster.Picked())
    T.truthy(f)
    clean()
end)

T.test("roster: right-click is the game's member menu, in its order, with its show rules", function()
    local ns = load(showOffline())
    open(ns)
    local function keysFor(name)
        local b = rowOf(ns, name)
        local m = rightClick(b)
        return table.concat(m.keys, ","), m
    end
    -- An online member, as an officer: no Promote (leader only), no Leave (own row).
    T.eq((keysFor("Brannoc")), "title,friend,interact,invite,whisper,ignore,other,copy")
    -- On the phone app or offline: no invite, no whisper.
    T.eq((keysFor("Lirien")), "title,friend,interact,ignore,other,copy")
    T.eq((keysFor("Garrett")), "title,friend,interact,ignore,other,copy")
    -- Your own row: Leave guild, nothing to interact with.
    T.eq((keysFor("Sunwalker")), "title,other,leave")
    -- The guild master sees Promote on others.
    local mem = GW.Members()
    mem[1].rank, mem[2].rank = 1, 2
    ns = load(showOffline({ members = mem }))
    open(ns)
    local keys, m = keysFor("Brannoc")
    T.eq(keys, "title,friend,interact,invite,whisper,ignore,promote,other,copy")
    m.pick("promote")
    T.truthy(DaylightUI.Widgets.Asking(), "asks first")
    stub.ClickReload()
    T.eq(GW.Calls("SetLeader")[1][1], "Brannoc")
    clean()
end)

T.test("roster: Invite to guild is off with the game's reason when full or not allowed; the name box invites", function()
    local ns = load(showOffline())
    open(ns)
    local foot = ns.Roster.page.footer
    T.truthy(foot.frame:IsShown())
    local inv = foot.buttons[1]
    T.eq(plain(inv.text:GetText()), "Invite to guild")
    T.falsy(inv.spec.off)
    handOver(inv)
    T.eq(GW.Calls("GameInviteBox")[1][1], "game", "the game's own name box")
    GW.AcceptInvite("Mirelle")
    T.eq(GW.Calls("GuildInvite")[1][1], "Mirelle")
    -- The + beside the search box does the same.
    ns = load(showOffline())
    open(ns)
    handOver(ns.Roster.page.add)
    GW.AcceptInvite("Kaelen")
    T.eq(GW.Calls("GuildInvite")[1][1], "Kaelen")
    -- Full: 12 of 12.
    ns = load(showOffline({ capacity = 12 }))
    open(ns)
    inv = ns.Roster.page.footer.buttons[1]
    T.truthy(inv.spec.off, "off when full")
    T.eq(ns.Roster.InviteOff(), CLUB_INVITER_FAIL_GUILD_CAPACITY or "The guild is full.")
    -- No right to invite (an officer without it): off, with the game's reason.
    ns = load(showOffline({ rights = { officer = true } }))
    open(ns)
    T.truthy(ns.Roster.page.footer.buttons[1].spec.off)
    clean()
end)

T.test("roster: Guild Control shows for the leader or an officer and hands over; a member sees no footer", function()
    local ns = load(showOffline({ communities = true }))
    open(ns)
    local foot = ns.Roster.page.footer
    local gc = foot.buttons[2]
    T.eq(plain(gc.text:GetText()), GUILD_CONTROL_BUTTON_TEXT or "Guild Control")
    handOver(gc)
    tick(10)
    T.eq(GW.Calls("GameOnShow")[1][1], "game", "the game's window, by the game's own code")
    T.eq(#GW.Calls("AddonLoad"), 0)
    -- A plain member: no footer at all.
    ns = load(showOffline({ rights = {} }))
    open(ns)
    T.falsy(ns.Roster.page.footer.frame:IsShown())
    clean()
end)

T.test("roster: under chat lockdown the rows stay as last read and nothing errors", function()
    local ns = load(showOffline())
    open(ns)
    local before = roster(ns)
    stub.SetRestriction("PvPMatch", true)
    stub.SetRestriction("Chat", true)
    GW.Presence("Garrett", "Online")
    tick(5)
    head(ns, "level"):Click()
    tick(2)
    T.truthy(roster(ns):find("Garrett", 1, true))
    T.truthy(before ~= "")
    clean()
end)

-- The member card

local function pick(ns, name)
    local b = rowOf(ns, name)
    b:Click()
    tick(20)
    return ns.Card.frame
end

local function ranksOf(seen)
    local out = {}
    for _, k in ipairs(seen.keys) do
        out[#out + 1] = plain(seen.values[k]) .. ((seen.opts.hints or {})[k] and "(off)" or "")
    end
    return table.concat(out, ", ")
end

T.test("card: name in its class color, level race and class, zone, rank, last online", function()
    local ns = load(showOffline())
    open(ns)
    local f = pick(ns, "Brannoc")
    T.truthy(f:IsShown())
    T.eq(f.name:GetText(), "Brannoc")
    local r, g, b = f.name:GetTextColor()
    local wr, wg, wb = DaylightUI.Style.ClassTextColor("WARRIOR")
    T.near(r, wr, 0.01); T.near(g, wg, 0.01); T.near(b, wb, 0.01)
    T.eq(plain(f.sub:GetText()), "Level 52 Human Warrior")
    T.eq(f.zone:GetText(), "Badlands")
    T.eq(plain(f.rankMenu.text:GetText()), "Veteran")
    T.eq(f.online:GetText(), GUILD_ONLINE_LABEL or "Online")
    -- Someone away for two days: when they were last on, as the roster says it.
    f = pick(ns, "Fenwick")
    T.eq(f.name:GetText(), "Fenwick")
    T.eq(f.online:GetText(), ns.Roster.Ago(ns.Roster.Picked()))
    clean()
end)

T.test("card: your own note and, with the right, others' notes are boxes that hand over to the game's window", function()
    local ns = load(showOffline({ communities = true }))
    open(ns)
    local f = pick(ns, "Sunwalker")
    T.truthy(f.note.edit, "your own note")
    T.eq(f.note.Value(), "Resto, Thu raids")
    handOver(f.note)
    tick(10)
    T.eq(GW.Calls("GameOnShow")[1][1], "game", "the game's window, by the game's own code")
    T.eq(#GW.Calls("SetNote"), 0, "Daylight UI never writes a note itself")
    -- Without the right, someone else's note is plain words, and nothing hands over.
    ns = load(showOffline({ rights = { promote = true, viewOfficer = true } }))
    open(ns)
    f = pick(ns, "Ysella")
    T.falsy(f.note.edit)
    T.eq(f.note.Value(), "Heals")
    T.falsy(f.note.handAttrs, "no hand-over on words you can't change")
    clean()
end)

T.test("card: the officer note hides without the right to see it, and is plain words without the right to edit it", function()
    local ns = load(showOffline({ rights = { promote = true } }))
    open(ns)
    local f = pick(ns, "Aldric")
    T.falsy(f.officer:IsShown())
    T.falsy(f.officerLabel:IsShown())
    ns = load(showOffline({ rights = { viewOfficer = true } }))
    open(ns)
    f = pick(ns, "Aldric")
    T.truthy(f.officer:IsShown())
    T.falsy(f.officer.edit)
    T.eq(f.officer.Value(), "Founder")
    ns = load(showOffline())
    open(ns)
    f = pick(ns, "Aldric")
    T.truthy(f.officer.edit)
    clean()
end)

T.test("card: the rank menu lists only the ranks you may give; one needing an authenticator is off", function()
    -- You are an officer (rank 2): you may give ranks 3 to 5.
    local ns = load(showOffline({ authRanks = { [3] = true } }))
    open(ns)
    local f = pick(ns, "Thessaly")
    T.truthy(f.rankMenu:IsShown())
    local seen = menuOf(function() f.rankMenu:Click() end)
    T.eq(ranksOf(seen), "Veteran(off), Member, Initiate")
    T.eq(seen.keys[2], 4)
    -- The guild master and another officer: their rank is plain words.
    f = pick(ns, "Aldric")
    T.falsy(f.rankMenu:IsShown())
    T.eq(f.rank:GetText(), "Guild Master")
    f = pick(ns, "Ysella")
    T.falsy(f.rankMenu:IsShown())
    -- Without promote or demote rights: plain words.
    ns = load(showOffline({ rights = { viewOfficer = true } }))
    open(ns)
    f = pick(ns, "Thessaly")
    T.falsy(f.rankMenu:IsShown())
    T.eq(f.rank:GetText(), "Member")
    clean()
end)

-- A rank row of the menu: hovered, it carries the secure button; clicked, the
-- game's own /gpromote or /gdemote runs, once per rank between.
local function rankRow(seen, rank)
    local row = onScreen(CreateFrame("Button", nil, UIParent))
    seen.opts.over(row, rank)
    return handOver(row)
end

T.test("card: a rank two steps away is two of the game's /gpromote in one click", function()
    local ns = load(showOffline())
    open(ns)
    local f = pick(ns, "Garrett")   -- an Initiate (5)
    local seen = menuOf(function() f.rankMenu:Click() end)
    local hand = rankRow(seen, 3)   -- Veteran: two promotions
    T.eq(hand:GetAttribute("macrotext1"), "/gpromote Garrett\n/gpromote Garrett")
    T.eq(#GW.Calls("Promote"), 2)
    T.eq(GW.Calls("Promote")[1][1], "Garrett")
    tick(10)
    T.eq(plain(f.rankMenu.text:GetText()), "Veteran")
    T.eq(#GW.Calls("Demote"), 0)
    -- Down two: Demote twice.
    seen = menuOf(function() f.rankMenu:Click() end)
    rankRow(seen, 5)
    tick(10)
    T.eq(#GW.Calls("Demote"), 2)
    T.eq(#GW.Calls("SetGuildRankOrder"), 0, "never the restricted call")
    -- On a controller, A on the row clicks the same macro.
    seen = menuOf(function() f.rankMenu:Click() end)
    T.eq(seen.opts.secure(4).macrotext, "/gpromote Garrett")
    clean()
end)

T.test("card: a plain click on a rank row calls nothing the client refuses", function()
    local ns = load(showOffline())
    open(ns)
    local f = pick(ns, "Garrett")
    local seen = menuOf(function() f.rankMenu:Click() end)
    stub.Key(function() seen.pick(3) end)
    tick(10)
    T.eq(#GW.Calls("Promote"), 0)
    -- A rank that needs an authenticator gets no button.
    ns = load(showOffline({ authRanks = { [3] = true } }))
    open(ns)
    f = pick(ns, "Garrett")
    seen = menuOf(function() f.rankMenu:Click() end)
    local row = onScreen(CreateFrame("Button", nil, UIParent))
    seen.opts.over(row, 3)
    row:GetScript("OnEnter")(row)
    T.falsy(_G.DaylightUIGuildHand and _G.DaylightUIGuildHand:IsShown() and _G.DaylightUIGuildHand.row == row)
    clean()
end)

T.test("card: Remove is off unless you may remove and they rank below you; it asks first, then removes and closes", function()
    local ns = load(showOffline())
    open(ns)
    local f = pick(ns, "Aldric")
    T.truthy(f.remove.off, "the guild master ranks above you")
    f = pick(ns, "Ysella")
    T.truthy(f.remove.off, "the same rank")
    f = pick(ns, "Brannoc")
    T.falsy(f.remove.off)
    onScreen(f.remove)
    stub.MouseEnter(f.remove)
    stub.Key(function() f.remove:Click() end)
    T.eq(#GW.Calls("Uninvite"), 0, "the first click only asks")
    T.eq(f.remove.text:GetText(), "Click again")
    -- Armed, the game's /gremove sits on it: the client refuses Uninvite from
    -- addon code, even in a click.
    local hand = _G.DaylightUIGuildHand
    T.truthy(hand and hand:IsShown() and hand.row == f.remove, "the secure button sits on the armed Remove")
    T.eq(hand:GetAttribute("macrotext1"), "/gremove Brannoc")
    stub.Advance(1)
    stub.SecureClick(hand, "LeftButton")
    T.eq(GW.Calls("Uninvite")[1][1], "Brannoc")
    T.eq(#GW.Calls("RemoveFromGuild"), 0, "never the restricted call")
    tick(10)
    T.isnil(ns.Roster.Picked(), "the card closes")
    T.isnil(ns.Window.side.roster)
    T.falsy(roster(ns):find("Brannoc", 1, true))
    -- Left armed, it lets go after a while and the secure button goes with it.
    f = pick(ns, "Garrett")
    onScreen(f.remove)
    stub.MouseEnter(f.remove)
    stub.Key(function() f.remove:Click() end)
    T.truthy(hand:IsShown() and hand.row == f.remove)
    stub.Advance(DaylightUI.Widgets.CONFIRM + 1)
    tick(5)
    T.falsy(hand:IsShown(), "no secure /gremove left on a disarmed Remove")
    -- Without the right: off.
    ns = load(showOffline({ rights = { viewOfficer = true } }))
    open(ns)
    f = pick(ns, "Garrett")
    T.truthy(f.remove.off)
    clean()
end)

T.test("card: a long invite word gets its own row instead of spilling out of the button", function()
    local real, word = _G.GetDisplayedInviteType, _G.REQUEST_INVITE
    _G.REQUEST_INVITE = "Request to Join Group"   -- the game's English string
    local kind = "INVITE"
    _G.GetDisplayedInviteType = function() return kind end
    local ns = load(showOffline())
    open(ns)
    local function inside(f, b)
        local tw, bw = b.text:GetStringWidth(), b:GetWidth()
        return tw + ns.Card.BUTTON_ROOM <= bw + 0.5, ("%s: text %d in a %d button"):format(b.text:GetText(), tw, bw)
    end
    local f = pick(ns, "Corvin")
    T.falsy(f.wide, "a plain Invite shares the row with Whisper")
    T.truthy(inside(f, f.invite)); T.truthy(inside(f, f.whisper))
    kind = "REQUEST_INVITE"
    f = pick(ns, "Lirien"); f = pick(ns, "Corvin")
    T.eq(f.invite.text:GetText(), REQUEST_INVITE)
    T.truthy(f.wide, "Request to Join Group takes the full width")
    T.truthy(inside(f, f.invite))
    local point, rel, relPoint = f.whisper:GetPoint(1)
    T.eq(point .. " " .. relPoint, "BOTTOMLEFT TOPLEFT", "Whisper sits above Invite, not on top of it")
    T.truthy(rel == f.invite)
    kind = "INVITE"
    f = pick(ns, "Lirien"); f = pick(ns, "Corvin")
    T.falsy(f.wide, "back on one row for the next member")
    _G.GetDisplayedInviteType, _G.REQUEST_INVITE = real, word
    clean()
end)

T.test("card: Whisper and Invite are off for offline, mobile and remote-chat members, and for yourself", function()
    local spec = showOffline()
    spec.members = GW.Members()
    spec.members[#spec.members + 1] = { id = 13, name = "Quill", class = "PRIEST", level = 60, zone = "Darnassus", rank = 4, remote = true }
    local ns = load(spec)
    open(ns)
    local f = pick(ns, "Corvin")
    T.falsy(f.invite.off); T.falsy(f.whisper.off)
    for _, who in ipairs({ "Garrett", "Lirien", "Quill", "Sunwalker" }) do
        f = pick(ns, who)
        T.truthy(f.invite.off, who .. " can't be invited")
        T.truthy(f.whisper.off, who .. " can't be whispered")
    end
    f = pick(ns, "Corvin")
    local said
    local S = DaylightUI.Social.Data
    local real = S.Invite
    S.Invite = function(name) said = name end
    f.invite:Click()
    S.Invite = real
    T.eq(said, "Corvin")
    clean()
end)

T.test("card: a roster update refreshes the open card", function()
    local ns = load(showOffline())
    open(ns)
    local f = pick(ns, "Corvin")
    for _, m in ipairs(GW.state.members) do if m.name == "Corvin" then m.zone = "Westfall"; m.note = "Tank" end end
    GW.Roster()
    tick(5)
    T.eq(f.zone:GetText(), "Westfall")
    T.eq(f.note.Value(), "Tank")
    clean()
end)

T.test("card: the member leaving the guild, or you leaving it, closes the card", function()
    local ns = load(showOffline())
    open(ns)
    pick(ns, "Corvin")
    for i, m in ipairs(GW.state.members) do if m.name == "Corvin" then table.remove(GW.state.members, i); break end end
    GW.Roster()
    tick(10)
    T.isnil(ns.Roster.Picked())
    T.falsy(ns.Card.frame:IsShown())
    pick(ns, "Brannoc")
    GW.state.inGuild = false
    stub.FireEvent("PLAYER_GUILD_UPDATE")
    tick(10)
    T.isnil(ns.Roster.Picked())
    clean()
end)

T.test("card: another tab closes it, and the list gives the card its room", function()
    local ns = load(showOffline())
    open(ns)
    pick(ns, "Corvin")
    local t = ns.Roster.page.table
    T.eq(t.right, ns.Window.SIDE, "the list ends where the card starts")
    tab(ns, "info")
    T.isnil(ns.Roster.Picked())
    T.isnil(ns.Window.side.roster)
    tab(ns, "roster")
    T.eq(t.right, 0)
    clean()
end)

T.test("card: under chat lockdown it keeps its last read and a rank pick sends nothing", function()
    local ns = load(showOffline())
    open(ns)
    local f = pick(ns, "Garrett")
    local seen = menuOf(function() f.rankMenu:Click() end)
    stub.SetRestriction("Chat", true)
    seen.pick(3)
    tick(5)
    T.eq(#GW.Calls("Promote"), 0)
    T.eq(f.name:GetText(), "Garrett")
    clean()
end)

T.test("card: Remove keeps its refusal color through the two-click ask", function()
    local ns = load(showOffline())
    open(ns)
    local f = pick(ns, "Brannoc")
    local r, g, b = f.remove.text:GetTextColor()
    local bad = DaylightUI.Style.INK.BAD
    T.near(r, bad[1], 0.01); T.near(g, bad[2], 0.01); T.near(b, bad[3], 0.01)
    clean()
end)

-- Chat

local DAY = 86400
local NOW = 1700000000   -- the fake clock's wall time, near enough: messages a day before it

local function chatSpec(extra)
    local spec = extra or {}
    spec.chat = spec.chat or {
        [1] = {
            { who = "Aldric", text = "raid at eight", at = NOW - DAY - 600 },
            { who = "Ysella", text = "I can heal", at = NOW - 300 },
            { who = "Corvin", text = "count me in", at = NOW - 120 },
        },
        [2] = { { who = "Aldric", text = "officers only", at = NOW - 200 } },
    }
    return spec
end

local function chatTab(ns)
    open(ns)
    tab(ns, "chat")
    return ns.Chat.page
end

T.test("chat: the game font preserves Russian letters on an English client", function()
    local originalLocale, originalFace, originalFactory = _G.GetLocale, _G.STANDARD_TEXT_FONT, _G.CreateFontFamily
    local ok, err = pcall(function()
        _G.GetLocale = function() return "enUS" end
        _G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
        local ns = load(chatSpec({ enabled = true }))
        _G.CreateFontFamily = function(name, definitions)
            local family = CreateFont(name)
            local members = {}
            for _, definition in ipairs(definitions) do
                local member = CreateFont(nil)
                member:SetFont(definition.file, definition.height, definition.flags)
                members[definition.alphabet] = member
            end
            family:SetFont(definitions[1].file, definitions[1].height, definitions[1].flags)
            rawset(family, "GetFontObjectForAlphabet", function(_, alphabet) return members[alphabet] end)
            return family
        end
        DaylightUI:Set("general", "font", "game")
        DaylightUI.Style.PickFont()
        local page = chatTab(ns)
        local family = page.log:GetFontObject()
        T.truthy(family and family.GetFontObjectForAlphabet, "the chat log uses an alphabet font family")
        T.eq(family:GetFontObjectForAlphabet("roman"):GetFont(), "Fonts\\FRIZQT__.TTF")
        T.eq(family:GetFontObjectForAlphabet("russian"):GetFont(), "Fonts\\FRIZQT___CYR.TTF")
    end)
    _G.GetLocale, _G.STANDARD_TEXT_FONT, _G.CreateFontFamily = originalLocale, originalFace, originalFactory
    if not ok then error(err, 0) end
    clean()
end)

T.test("chat: hovering an item link in a line shows its tooltip; a name link or a secret one doesn't", function()
    local ns = load(chatSpec())
    local page = chatTab(ns)
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    local linked
    GameTooltip.SetHyperlink = function(_, l) linked = l end
    local enter, leave = page.log:GetScript("OnHyperlinkEnter"), page.log:GetScript("OnHyperlinkLeave")
    T.truthy(enter and leave, "the log answers link hovers")
    enter(page.log, "item:19019::::::::60", "[Thunderfury]")
    T.eq(linked, "item:19019::::::::60")
    T.truthy(GameTooltip:IsShown())
    leave(page.log)
    T.falsy(GameTooltip:IsShown())
    linked = nil
    enter(page.log, "playerCommunity:Aldric:1:1:1:1", "Aldric")
    T.eq(linked, nil, "a name has its own clicks, no tooltip")
    enter(page.log, stub.Secret("item:1"), "x")
    T.eq(linked, nil, "a secret link is never read")
    GameTooltip.SetHyperlink = nil
    clean()
end)

-- A line as plain words: colors, links and textures taken out.
local function words(s)
    s = tostring(s or "")
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

T.test("chat: a line from Discord says what it carried, as the game writes it", function()
    local ns = load(chatSpec())
    chatTab(ns)
    local function line(info, content)
        return words(ns.Chat.Format(1, { messageId = { epoch = NOW * 1000000, position = 1 }, content = content or "hi",
            author = { name = "Aldric", discordInfo = info } }))
    end
    local L = DaylightUI.L
    T.truthy(line({ fromDiscord = true, hasAttachment = true }):find(L["[Attachment]"] .. " hi", 1, true))
    T.truthy(line({ fromDiscord = true, hasForwardedMessage = true, forwardedMessage = "fwd" }):find(L["[Forwarded]"] .. " fwd", 1, true))
    T.truthy(line({ fromDiscord = true, hasError = true }):find(L["Failed to send to Discord."], 1, true))
    T.falsy(line({ fromDiscord = true, hasError = true }):find("hi", 1, true))
    T.truthy(line({ fromDiscord = false, hasAttachment = true }):find("Aldric: hi", 1, true), "not from Discord: as typed")
    T.truthy(line({ fromDiscord = stub.Secret(true), hasAttachment = stub.Secret(true) }):find("hi", 1, true), "secret flags are never tested")
    clean()
end)

local function lines(page)
    local out = {}
    for _, l in ipairs(page.log.lines) do
        local w = words(l[1])
        if w ~= "" then out[#out + 1] = w end
    end
    return out
end

local function lastLine(page) return page.log.lines[#page.log.lines] end

local function chipIds(page)
    local out = {}
    for _, b in ipairs(page.chips.list) do if b:IsShown() then out[#out + 1] = words(b.text:GetText()) end end
    return table.concat(out, ",")
end

local function enter(box) stub.Key(function() box:GetScript("OnEnterPressed")(box) end) end

T.test("chat: channels Guild and Officer in the game's order, Discord when linked, Officer only when the server lists it", function()
    local ns = load(chatSpec())
    local page = chatTab(ns)
    T.eq(chipIds(page), "Guild,Officer")
    T.eq(ns.Chat.stream, 1, "Guild first")
    ns = load(chatSpec({ guildStreams = { { id = 3, name = "Discord", type = 3 }, { id = 2, name = "Officer", type = 2 }, { id = 1, name = "Guild", type = 1 } } }))
    page = chatTab(ns)
    T.eq(chipIds(page), "Guild,Officer,Discord")
    ns = load(chatSpec({ guildStreams = { { id = 1, name = "Guild", type = 1 } } }))
    page = chatTab(ns)
    T.eq(chipIds(page), "Guild")
    clean()
end)

T.test("chat: each line has its time, the name in its class color as a link, the words in the channel's color", function()
    local ns = load(chatSpec())
    local page = chatTab(ns)
    local l = lastLine(page)
    T.truthy(l[1]:find("|HplayerCommunity:Corvin:", 1, true), "the name is a link")
    T.truthy(words(l[1]):find("Corvin", 1, true))
    T.truthy(words(l[1]):find("count me in", 1, true))
    T.truthy(words(l[1]):find(date("%H:%M", NOW - 120), 1, true), "the time, by the chat's own setting")
    local c = ChatTypeInfo.GUILD
    T.near(l[2], c.r, 0.01); T.near(l[3], c.g, 0.01); T.near(l[4], c.b, 0.01)
    -- The officer channel in its own color.
    stub.Key(function() page.chips.byId[2]:Click() end)
    tick(5)
    l = lastLine(page)
    c = ChatTypeInfo.OFFICER
    T.near(l[2], c.r, 0.01); T.near(l[3], c.g, 0.01)
    clean()
end)

T.test("chat: a day line between days, and the New line before the first unread message", function()
    local spec = chatSpec({ guildStreams = { { id = 1, name = "Guild", type = 1, marker = (NOW - 400) * 1000000 }, { id = 2, name = "Officer", type = 2 } } })
    local ns = load(spec)
    local page = chatTab(ns)
    local all = table.concat(lines(page), " | ")
    local today = COMMUNITIES_CHAT_FRAME_TODAY_NOTIFICATION or "Today"
    local new = COMMUNITIES_CHAT_FRAME_UNREAD_MESSAGES_NOTIFICATION or "New"
    T.truthy(all:find("raid at eight | " .. today, 1, true), "a day line after yesterday's message: " .. all)
    T.truthy(all:find(new .. " | ", 1, true) and all:find(new, 1, true) < all:find("I can heal", 1, true), "New before the first unread: " .. all)
    T.truthy(all:find(new, 1, true) > all:find(today, 1, true))
    clean()
end)

T.test("chat: opening a channel focuses it and marks it read; leaving the tab lets go", function()
    local ns = load(chatSpec())
    chatTab(ns)
    T.eq(GW.Calls("FocusStream")[1][2], 1)
    T.eq(GW.Calls("AutoAdvance")[1][2], 1)
    local adv = GW.Calls("AdvanceStreamViewMarker")
    T.eq(adv[#adv][2], 1)
    tab(ns, "roster")
    T.eq(#GW.Calls("UnfocusStream"), 1)
    T.eq(#GW.Calls("ClearAutoAdvance"), 1)
    clean()
end)

T.test("chat: older lines come 100 at a time when scrolled near the top, never past the most kept", function()
    local list = {}
    for i = 1, 250 do list[i] = { who = "Aldric", text = "line " .. i, at = NOW - 10000 + i } end
    local ns = load(chatSpec({ chat = { [1] = list }, held = 100 }))
    local page = chatTab(ns)
    local before = page.log:GetNumMessages()
    T.truthy(before >= 100 and before < 110, "the 100 the client holds: " .. before)
    page.log:ScrollToTop()
    tick(5)
    T.eq(GW.Calls("RequestMore")[1][2], 100)
    T.truthy(page.log:GetNumMessages() >= 200, "100 more back-filled: " .. page.log:GetNumMessages())
    T.truthy(lines(page)[1]:find("line 51", 1, true), "the oldest of them on top: " .. lines(page)[1])
    -- At the most kept, no more are asked for.
    local most = ns.Chat.MOST
    ns.Chat.MOST = page.log:GetNumMessages()
    local asked = #GW.Calls("RequestMore")
    page.log:ScrollToBottom()
    page.log:ScrollToTop()
    tick(5)
    T.eq(#GW.Calls("RequestMore"), asked)
    ns.Chat.MOST = most
    clean()
end)

-- What was said while you were offline: the client holds none of it until asked,
-- and the game asks once the channel is connected (RequestInitialMessages).
local function hasHistory(page)
    local all = table.concat(lines(page), " | ")
    return all:find("raid at eight", 1, true) ~= nil and all:find("count me in", 1, true) ~= nil, all
end

T.test("chat: lines from while you were offline come in once the channel connects after opening", function()
    local ns = load(chatSpec({ held = 0, lateSubscribe = true }))
    local page = chatTab(ns)
    tick(5)
    local ok, all = hasHistory(page)
    T.truthy(ok, "the offline lines show: " .. all)
    -- Officer connects the same way when picked.
    page.chips.byId[2]:Click()
    tick(5)
    T.truthy(table.concat(lines(page), " | "):find("officers only", 1, true), "Officer's lines too")
    clean()
end)

T.test("chat: an empty range the client holds is asked for, as the game's RangeIsEmpty does", function()
    local ns = load(chatSpec({ held = 0, emptyRange = true }))
    local page = chatTab(ns)
    tick(5)
    local ok, all = hasHistory(page)
    T.truthy(ok, "the offline lines show: " .. all)
    clean()
end)

T.test("chat: opened in chat lockdown, the offline lines are asked for once it ends", function()
    local ns = load(chatSpec({ held = 0, lateSubscribe = true }))
    stub.SetRestriction("Chat", true)
    local page = chatTab(ns)
    tick(5)
    T.eq(#GW.Calls("RequestMore"), 0, "nothing asked while locked")
    stub.SetRestriction("Chat", false)
    GW.Presence("Odessa", "Online")   -- the roster changes, so the page draws again
    tick(5)
    local ok, all = hasHistory(page)
    T.truthy(ok, "the offline lines show: " .. all)
    T.eq(#GW.Calls("RequestMore"), 1, "asked once")
    clean()
end)

T.test("chat: Enter sends from the key press, empties the box and lets go of the keyboard; empty sends nothing", function()
    local ns = load(chatSpec())
    local page = chatTab(ns)
    local box = page.box
    T.eq(box.maxLetters, 255)
    box:SetFocus()
    box:SetText("hi all")
    enter(box)
    local sent = GW.Calls("SendMessage")
    T.eq(#sent, 1)
    T.eq(sent[1][1], GW.CLUB); T.eq(sent[1][2], 1); T.eq(sent[1][3], "hi all")
    T.eq(box:GetText(), "")
    T.falsy(box:HasFocus())
    tick(5)
    T.truthy(words(lastLine(page)[1]):find("hi all", 1, true), "your line comes back from the server")
    enter(box)
    T.eq(#GW.Calls("SendMessage"), 1, "nothing typed: nothing sent")
    -- The Send button does the same from its click.
    box:SetText("again")
    stub.Key(function() page.send:Click() end)
    T.eq(#GW.Calls("SendMessage"), 2)
    clean()
end)

T.test("chat: without the right to speak in guild chat, the game's permission line and nothing sent", function()
    local ns = load(chatSpec({ rights = { officer = true, viewOfficer = true } }))
    local page = chatTab(ns)
    page.box:SetText("hello?")
    enter(page.box)
    T.eq(#GW.Calls("SendMessage"), 0)
    T.truthy(words(lastLine(page)[1]):find(ERR_GUILD_PERMISSIONS or "You don't have permission", 1, true))
    -- The officer channel has no such check in the game: the server decides.
    stub.Key(function() page.chips.byId[2]:Click() end)
    tick(5)
    page.box:SetText("officer words")
    enter(page.box)
    T.eq(#GW.Calls("SendMessage"), 1)
    clean()
end)

T.test("chat: a name click whispers, a right-click opens the member's menu; other links go through SetItemRef", function()
    local ns = load(chatSpec())
    local page = chatTab(ns)
    local S = DaylightUI.Social.Data
    local whispered
    local realW = S.Whisper
    S.Whisper = function(name) whispered = name end
    local refs = {}
    local realRef = _G.SetItemRef
    _G.SetItemRef = function(link) refs[#refs + 1] = link end
    local link = lastLine(page)[1]:match("|H(playerCommunity:[^|]+)|h")
    local onLink = page.log:GetScript("OnHyperlinkClick")
    onLink(page.log, link, "[Corvin]", "LeftButton")
    T.eq(whispered, "Corvin")
    local seen = menuOf(function() onLink(page.log, link, "[Corvin]", "RightButton") end)
    T.truthy(seen and seen.values.whisper, "the member menu")
    onLink(page.log, "item:19019", "[Thunderfury]", "LeftButton")
    T.eq(refs[1], "item:19019")
    T.eq(#refs, 1, "never SetItemRef for a name: from Daylight UI's code it taints the game's menu")
    S.Whisper, _G.SetItemRef = realW, realRef
    clean()
end)

T.test("chat: a community invite never goes to SetItemRef from the guild page; Shift pastes it", function()
    local ns = load(chatSpec())
    local page = chatTab(ns)
    local club = stub.Communities()
    local realRef = _G.SetItemRef
    _G.SetItemRef = stub.ClubTicketLink
    local onLink = page.log:GetScript("OnHyperlinkClick")
    onLink(page.log, "clubTicket:ABC123", "[Join: Friends]", "LeftButton")
    T.eq(club.taint, nil, "the game's invite listener isn't made from Daylight UI's click")
    T.eq(#club.requested, 0)
    local pasted
    local realInsert = DaylightUI.InsertLink
    DaylightUI.InsertLink = function(text) pasted = text return true end
    local realMod = _G.IsModifiedClick
    _G.IsModifiedClick = function(what) return what == "CHATLINK" end
    onLink(page.log, "clubTicket:ABC123", "[Join: Friends]", "LeftButton")
    T.eq(pasted, "[Join: Friends]")
    _G.IsModifiedClick, DaylightUI.InsertLink, _G.SetItemRef = realMod, realInsert, realRef
    clean()
end)

T.test("chat: Delete message only with the right; it shows the line as removed", function()
    local ns = load(chatSpec({ privileges = { own = true, other = false } }))
    local page = chatTab(ns)
    local onLink = page.log:GetScript("OnHyperlinkClick")
    local function linkOf(name)
        for i = #page.log.lines, 1, -1 do
            local l = page.log.lines[i][1]:match("|H(playerCommunity:" .. name .. ":[^|]+)|h")
            if l then return l end
        end
    end
    local seen = menuOf(function() onLink(page.log, linkOf("Corvin"), "", "RightButton") end)
    T.isnil(seen.values.delete, "someone else's line, no right to delete it")
    page.box:SetText("oops")
    enter(page.box)
    tick(5)
    seen = menuOf(function() onLink(page.log, linkOf("Sunwalker"), "", "RightButton") end)
    T.truthy(seen.values.delete, "your own line")
    stub.Key(function() seen.pick("delete") end)
    T.eq(#GW.Calls("DestroyMessage"), 1)
    tick(5)
    T.truthy(words(lastLine(page)[1]):find(COMMUNITIES_CHAT_MESSAGE_DESTROYED_BY and "" or "removed", 1, true))
    T.falsy(words(lastLine(page)[1]):find("oops", 1, true), "its words are gone")
    clean()
end)

T.test("chat: a new message lands on the shown channel; another channel's gets a dot on its chip", function()
    local ns = load(chatSpec())
    local page = chatTab(ns)
    GW.Say(1, "Brannoc", "on my way")
    tick(2)
    T.truthy(words(lastLine(page)[1]):find("on my way", 1, true))
    GW.Say(2, "Aldric", "for officers")
    GW.Unread(GW.CLUB, 2)
    tick(2)
    T.falsy(words(lastLine(page)[1]):find("for officers", 1, true), "not on the guild channel")
    T.truthy(page.chips.byId[2].dot:IsShown(), "the officer chip says it has something new")
    stub.Key(function() page.chips.byId[2]:Click() end)
    tick(5)
    T.falsy(page.chips.byId[2].dot:IsShown(), "read")
    clean()
end)

T.test("chat: under chat lockdown lines still draw, nothing is compared, and sending says why it waits", function()
    local ns = load(chatSpec())
    local page = chatTab(ns)
    stub.SetRestriction("Chat", true)
    GW.Say(1, "Brannoc", "in the raid")
    tick(2)
    local l = lastLine(page)[1]
    T.truthy(issecretvalue(l) or tostring(l):find("in the raid", 1, true), "drawn as given")
    page.box:SetText("hello")
    enter(page.box)
    T.eq(#GW.Calls("SendMessage"), 0)
    T.eq(page.box:GetText(), "hello", "the words stay for later")
    clean()
end)

T.test("chat: the Chat tab is off with the game's reason when the account is muted or chat is switched off", function()
    local ns = load(chatSpec({ muted = true }))
    local f = open(ns)
    local chatTabButton
    for _, b in ipairs(f.tabs) do if b.id == "chat" then chatTabButton = b end end
    T.truthy(chatTabButton.off)
    T.eq(ns.Chat.Off(), ERR_PARENTAL_CONTROLS_CHAT_MUTED or "Chat is muted for this account.")
    ns = load(chatSpec({ chatDisabled = true }))
    f = open(ns)
    for _, b in ipairs(f.tabs) do if b.id == "chat" then chatTabButton = b end end
    T.truthy(chatTabButton.off)
    ns = load(chatSpec())
    f = open(ns)
    for _, b in ipairs(f.tabs) do if b.id == "chat" then chatTabButton = b end end
    T.falsy(chatTabButton.off)
    clean()
end)

-- Info

local function infoSpec(extra)
    local spec = extra or {}
    spec.motd = spec.motd or "Raid Thursday at eight, bring fire resist."
    spec.info = spec.info or "Discord: discord.gg/lanterns\nLoot by council."
    spec.log = spec.log or {
        { "invite", "Aldric", "Corvin", nil, 0, 0, 3, 0 },
        { "join", "Corvin", nil, nil, 0, 0, 3, 0 },
        { "promote", "Aldric", "Corvin", "Officer", 0, 0, 1, 2 },
        { "demote", "Aldric", "Brannoc", "Member", 0, 0, 0, 5 },
        { "remove", "Aldric", "Vhalian", nil, 0, 0, 0, 2 },
        { "quit", "Taravast", nil, nil, 0, 0, 0, 1 },
    }
    return spec
end

-- Every text the Info page shows, in order, as plain words.
local function infoWords(ns)
    local out = {}
    local s = ns.Info.page.stack
    for _, b in ipairs(s.pieces) do
        for _, k in ipairs({ "text", "value", "caption" }) do
            local fs = b[k]
            if type(fs) == "table" and fs.GetText and fs:IsShown() then
                local w = words(stub.Plain(fs:GetText()))
                if w ~= "" then out[#out + 1] = w end
            end
        end
        if b.tiles then
            for _, t in ipairs(b.tiles) do out[#out + 1] = words(t.value:GetText()) .. " " .. words(t.caption:GetText()) end
        end
    end
    return table.concat(out, " | ")
end

local function infoTab(ns)
    open(ns)
    tab(ns, "info")
    return ns.Info.page
end

local function sectionAction(ns, label)
    for _, b in ipairs(ns.Info.page.stack.pieces) do
        if b.isSection and words(b.text:GetText()):lower() == label:lower() and b.action:IsShown() then return b.action end
    end
end

T.test("info: MOTD and guild information show; Edit only with the right", function()
    local ns = load(infoSpec())
    infoTab(ns)
    local all = infoWords(ns)
    T.truthy(all:find("Raid Thursday at eight", 1, true), all)
    T.truthy(all:find("Loot by council", 1, true), all)
    T.truthy(sectionAction(ns, GUILD_MOTD_LABEL2 or "Message of the day"), "Edit for the MOTD")
    T.truthy(sectionAction(ns, GUILD_INFORMATION or "Guild information"), "Edit for the information")
    ns = load(infoSpec({ rights = { invite = true } }))
    infoTab(ns)
    T.falsy(sectionAction(ns, GUILD_MOTD_LABEL2 or "Message of the day"))
    T.falsy(sectionAction(ns, GUILD_INFORMATION or "Guild information"))
    clean()
end)

T.test("info: a web address in the guild information is a link; a click shows it selected to copy", function()
    local ns = load(infoSpec({ info = "Join https://discord.gg/rFgwBWNRSR, or discord.gg/lanterns | loot 1.5/2 and/or www.lanterns.org." }))
    infoTab(ns)
    local piece
    for _, b in ipairs(ns.Info.page.stack.pieces) do
        local t = b.text and b.text.GetText and b.text:GetText()
        if type(t) == "string" and t:find("lanterns", 1, true) then piece = b end
    end
    T.truthy(piece, "the guild information's text")
    local shown = piece.text:GetText()
    local links = {}
    for link, word in shown:gmatch("|H(.-)|h(.-)|h") do links[#links + 1] = { link, word } end
    T.eq(#links, 3, shown)
    T.eq(links[1][2], "[https://discord.gg/rFgwBWNRSR]", "the comma stays outside the link")
    T.eq(links[2][2], "[discord.gg/lanterns]", "an address written without https")
    T.eq(links[3][2], "[www.lanterns.org]")
    T.truthy(shown:find("|| loot 1.5/2 and/or", 1, true), "the rest stays plain words: " .. shown)
    T.truthy(piece:GetHyperlinksEnabled(), "its links take clicks")
    piece:GetScript("OnHyperlinkClick")(piece, links[1][1], links[1][2], "LeftButton")
    tick(2)
    local ask = _G.DaylightUIAsk
    T.truthy(ask and ask:IsShown(), "the copy box")
    T.eq(ask.input:GetText(), "https://discord.gg/rFgwBWNRSR")
    ask:Hide()
    -- The same pooled text piece drawn again without links takes no clicks.
    ns = load(infoSpec())
    infoTab(ns)
    for _, b in ipairs(ns.Info.page.stack.pieces) do
        local t = b.text and b.text.GetText and b.text:GetText()
        if type(t) == "string" and t:find("joined the guild", 1, true) then
            T.falsy(b.GetHyperlinksEnabled and b:GetHyperlinksEnabled(), "a log line has no links")
        end
    end
    clean()
end)

T.test("info: a web address in the message of the day is a link, on the Info page and in the strip over the other pages", function()
    local ns = load(infoSpec({ motd = "Raid at eight | sign up at discord.gg/lanterns." }))
    GW.Motd("Raid at eight | sign up at discord.gg/lanterns.")
    open(ns)
    local strip = ns.Window.frame.motd
    T.truthy(strip:IsShown(), "the strip over the roster")
    local shown = strip.text:GetText()
    local link, word = shown:match("|H(.-)|h(.-)|h")
    T.eq(word, "[discord.gg/lanterns]", shown)
    T.truthy(shown:find("eight || sign", 1, true), shown)
    T.truthy(strip:GetHyperlinksEnabled(), "the strip's links take clicks")
    local was = strip.open
    strip:GetScript("OnHyperlinkClick")(strip, link, word, "LeftButton")
    tick(2)
    local ask = _G.DaylightUIAsk
    T.truthy(ask and ask:IsShown(), "the copy box")
    T.eq(ask.input:GetText(), "discord.gg/lanterns")
    T.eq(strip.open, was, "a click on the link doesn't fold or unfold the strip")
    ask:Hide()
    tab(ns, "info")
    local piece
    for _, b in ipairs(ns.Info.page.stack.pieces) do
        local t = b.text and b.text.GetText and b.text:GetText()
        if type(t) == "string" and t:find("Raid at eight", 1, true) then piece = b end
    end
    T.truthy(piece, "the MOTD on the Info page")
    T.truthy(piece.text:GetText():find("|H" .. link .. "|h", 1, true), piece.text:GetText())
    T.truthy(piece:GetHyperlinksEnabled())
    clean()
end)

T.test("info: Edit hands over to the game's window; Daylight UI never writes the MOTD or the information", function()
    local ns = load(infoSpec({ communities = true }))
    infoTab(ns)
    handOver(sectionAction(ns, GUILD_MOTD_LABEL2 or "Message of the day"))
    tick(10)
    T.eq(GW.Calls("GameOnShow")[1][1], "game", "the game's window, by the game's own code")
    T.eq(#GW.Calls("SetMOTD"), 0)
    T.eq(#GW.Calls("SetInfoText"), 0)
    clean()
end)

T.test("info: the texts are read only inside a click; opened on Info by the key, nothing is blocked", function()
    local ns = load(infoSpec())
    infoTab(ns)
    stub.Key(function() ns.Window.Close() end)
    tick(20)
    -- A new session's window, opened by the key straight on the Info tab.
    ns = load(infoSpec())
    ns.module.db.tab = "info"
    open(ns)
    T.eq(#GW.Calls("GetInfoText"), 0, "never from the window opening (a ticker)")
    local all = infoWords(ns)
    T.falsy(all:find("Loot by council", 1, true))
    local show = ns.Info.page.show
    T.truthy(show and show:IsShown(), "a link to show it")
    stub.Key(function() show:Click() end)
    tick(5)
    T.truthy(infoWords(ns):find("Loot by council", 1, true))
    clean()
end)

T.test("info: clicked in a fight, nothing is read and the last texts stay", function()
    local ns = load(infoSpec())
    infoTab(ns)
    tab(ns, "roster")
    local reads = #GW.Calls("GetMOTD")
    stub.EnterCombat()
    tab(ns, "info")
    T.eq(#GW.Calls("GetMOTD"), reads, "no read in a fight")
    T.truthy(infoWords(ns):find("Loot by council", 1, true), "the last read stays")
    stub.LeaveCombat()
    tick(5)
    clean()
end)

T.test("info: a GUILD_MOTD event changes the line at once; under chat lockdown the last one stays", function()
    local ns = load(infoSpec())
    infoTab(ns)
    GW.Motd("Dungeon night moved to Friday.")
    tick(2)
    local all = infoWords(ns)
    T.truthy(all:find("Dungeon night moved to Friday.", 1, true), all)
    T.falsy(all:find("Raid Thursday", 1, true))
    T.eq(ns.Data.Motd(), "Dungeon night moved to Friday.")
    stub.SetRestriction("Chat", true)
    GW.Motd("Secret words")
    tick(2)
    T.truthy(infoWords(ns):find("Dungeon night moved to Friday.", 1, true), "kept the plain one")
    stub.SetRestriction("Chat", false)
    clean()
end)

T.test("info: the log lists invites, joins, promotions, demotions, removals and quits, newest first", function()
    local ns = load(infoSpec())
    infoTab(ns)
    T.eq(#GW.Calls("QueryGuildEventLog"), 1, "asked for when the tab opens")
    tick(3)
    local all = infoWords(ns)
    local order = { "Taravast", "Vhalian", "Brannoc", "Officer", "Corvin" }
    local at = 0
    for _, w in ipairs(order) do
        local i = all:find(w, at + 1, true)
        T.truthy(i, w .. " in: " .. all)
        at = i
    end
    T.truthy(all:find(string.format(GUILDEVENT_TYPE_QUIT or "%s has quit the guild.", "Taravast"), 1, true), all)
    clean()
end)

T.test("info: four tiles: online, members, your rank, members at the top level", function()
    local ns = load(infoSpec())
    infoTab(ns)
    local tiles
    for _, b in ipairs(ns.Info.page.stack.pieces) do if b.tiles then tiles = b.tiles end end
    T.eq(#tiles, 4)
    local online, all = ns.Window.Counts()
    T.eq(words(tiles[1].value:GetText()), tostring(online))
    T.eq(words(tiles[2].value:GetText()), tostring(all))
    T.eq(words(tiles[3].value:GetText()), "Officer")
    local top = 0
    for _, r in ipairs(ns.Data.Members()) do if r.level == 60 then top = top + 1 end end
    T.eq(words(tiles[4].value:GetText()), tostring(top))
    clean()
end)

-- News

local LINK = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r"

local function newsSpec(extra)
    local spec = extra or {}
    spec.motd = spec.motd or "Raid Thursday at eight."
    spec.news = spec.news or {
        { isHeader = true, weekday = 2, day = 13, month = 10 },
        { newsType = GW.NEWS.ITEM_LOOTED, who = "Aldric", what = LINK, id = 19019, isSticky = true },
        { newsType = GW.NEWS.PLAYER_ACHIEVEMENT, who = "Ysella", what = "Level 60", id = 6 },
        { isHeader = true, weekday = 1, day = 12, month = 10 },
        { newsType = GW.NEWS.ITEM_CRAFTED, who = "Brannoc", what = "|cffa335ee|Hitem:12345::::::::60:::::|h[Arcanite Reaper]|h|r", id = 12345 },
        { newsType = GW.NEWS.GUILD_CREATE, who = "Aldric" },
    }
    return spec
end

local function newsTab(ns)
    open(ns)
    tab(ns, "news")
    tick(5)
    return ns.News.page
end

local function newsRows(ns)
    local out = {}
    for _, d in ipairs(ns.News.page.table.rows) do out[#out + 1] = d.kind .. ":" .. words(d.text) end
    return out
end

local function newsRow(ns, kind, find)
    for i, d in ipairs(ns.News.page.table.rows) do
        if d.kind == kind and (not find or words(d.text):find(find, 1, true)) then return d, i end
    end
end

T.test("news: asked for when the tab opens; the MOTD row, then the news under day heads", function()
    local ns = load(newsSpec())
    newsTab(ns)
    T.eq(#GW.Calls("QueryGuildNews"), 1)
    T.eq(GW.Calls("GuildNewsSort")[1][1], 0, "the game's normal sort")
    local rows = newsRows(ns)
    T.eq(rows[1], "motd:" .. words(string.format(GUILD_NEWS_MOTD or "Message of the day: %s", "Raid Thursday at eight.")))
    T.eq(#rows, 7, table.concat(rows, " / "))
    T.eq(rows[2]:sub(1, 4), "day:")
    T.truthy(rows[3]:find("Aldric", 1, true) and rows[3]:find("Thunderfury", 1, true), rows[3])
    T.truthy(rows[4]:find("Ysella", 1, true) and rows[4]:find("Level 60", 1, true), rows[4])
    T.eq(rows[5]:sub(1, 4), "day:")
    T.falsy(ns.News.page.impeach:IsShown(), "no impeach row without the right")
    clean()
end)

T.test("news: an item row's hover is the item's tooltip, with Shift compare", function()
    local ns = load(newsSpec())
    newsTab(ns)
    local d = newsRow(ns, "news", "Thunderfury")
    local link = ns.News.Tip(UIParent, d)
    T.eq(link, LINK, "the item link, which the shared hover compares on Shift")
    clean()
end)

T.test("news: right-click: View achievement or Link item; sticky only with the right to edit the MOTD", function()
    local ns = load(newsSpec())
    newsTab(ns)
    local seen = menuOf(function() ns.News.Menu(UIParent, (newsRow(ns, "news", "Thunderfury"))) end)
    T.truthy(seen.values.link, "an item: Link item")
    T.truthy(seen.values.unsticky, "a sticky row: Remove sticky")
    local inserted
    local real = DaylightUI.InsertLink
    DaylightUI.InsertLink = function(l) inserted = l; return true end
    seen.pick("link")
    DaylightUI.InsertLink = real
    T.eq(inserted, LINK)
    seen.pick("unsticky")
    T.eq(GW.Calls("GuildNewsSetSticky")[1][2], 0)
    seen = menuOf(function() ns.News.Menu(UIParent, (newsRow(ns, "news", "Level 60"))) end)
    T.truthy(seen.values.achievement, "an achievement: View achievement")
    T.truthy(seen.values.sticky)
    ns = load(newsSpec({ rights = { invite = true } }))
    newsTab(ns)
    seen = menuOf(function() ns.News.Menu(UIParent, (newsRow(ns, "news", "Level 60"))) end)
    T.isnil(seen.values.sticky)
    clean()
end)

T.test("news: the filters are the game's by id in one menu of switches; the ones the game hides stay hidden", function()
    local ns = load(newsSpec({ newsFilters = { [2] = false } }))
    local page = newsTab(ns)
    T.truthy(page.filterButton:IsShown())
    local point, rel, relPoint = page.filterButton:GetPoint(1)
    T.eq(point .. " " .. relPoint, "RIGHT RIGHT", "held at the page's right edge, never past it")
    T.eq(rel, page.filterRow)
    local seen = menuOf(function() page.filterButton:Click() end)
    T.eq(table.concat(seen.keys, ","), "2,4,5,6,9", "guild achievements and boss kills are off on this server")
    T.truthy(seen.opts.keepOpen, "stays open while ticking")
    T.falsy(seen.opts.checked(2), "off as the game has it")
    T.truthy(seen.opts.checked(4))
    T.falsy(table.concat(newsRows(ns), " "):find("Level 60", 1, true), "its news hidden")
    stub.Key(function() seen.pick(2) end)
    tick(5)
    T.eq(GW.Calls("SetGuildNewsFilter")[1][1], 2)
    T.eq(GW.Calls("SetGuildNewsFilter")[1][2], 1)
    T.truthy(seen.opts.checked(2))
    T.truthy(table.concat(newsRows(ns), " "):find("Level 60", 1, true))
    stub.Key(function() seen.pick(4) end)
    tick(5)
    T.eq(GW.Calls("SetGuildNewsFilter")[2][2], 0)
    T.falsy(seen.opts.checked(4), "off stays off after the game's update")
    clean()
end)

T.test("news: the impeach row shows with the right and asks first", function()
    local ns = load(newsSpec({ rights = { impeach = true } }))
    local page = newsTab(ns)
    T.truthy(page.impeach:IsShown())
    local asked
    local W = DaylightUI.Widgets
    local real = W.Ask
    W.Ask = function(spec) asked = spec end
    stub.Key(function() page.impeach:Click() end)
    W.Ask = real
    T.truthy(asked, "a question first")
    T.eq(#GW.Calls("ReplaceGuildMaster"), 0)
    stub.Key(function() asked.onYes() end)
    T.eq(#GW.Calls("ReplaceGuildMaster"), 1)
    clean()
end)


-- The new ideas (the roster's tools, the MOTD strip, since you last looked...)

local function chip(ns, id) return ns.Roster.page.chips.byId[id] end
local function click(b) stub.Key(function() b:Click() end); tick(5) end
local function hover(b) b:GetScript("OnEnter")(b); tick(5) end
local function unhover(b) b:GetScript("OnLeave")(b); tick(5) end
local function search(ns, text) ns.Roster.page.search:SetText(text); tick(5) end
local function members(ns)
    local out = {}
    for _, d in ipairs(ns.Roster.page.table.rows) do if d.kind == "member" then out[#out + 1] = d.r.name end end
    table.sort(out)
    return table.concat(out, ", ")
end

T.test("roster: search filters by name, rank, zone, class and note; off under lockdown", function()
    local ns = load(showOffline())
    open(ns)
    search(ns, "iron")
    T.eq(members(ns), "Aldric, Ysella", "zone")
    search(ns, "officer")
    T.eq(members(ns), "Sunwalker, Ysella", "rank")
    search(ns, "warlock")
    T.eq(members(ns), "Fenwick", "class")
    search(ns, "heals")
    T.eq(members(ns), "Ysella", "note")
    search(ns, "BRAN")
    T.eq(members(ns), "Brannoc", "name, any case")
    search(ns, "nobody here")
    T.eq(members(ns), "")
    T.truthy(ns.Roster.page.empty:IsShown(), "says nothing matches")
    -- A folded Offline still shows its matches while searching.
    ns = load()
    open(ns)
    search(ns, "garrett")
    T.eq(members(ns), "Garrett")
    -- Lockdown: the box is off and the list is the whole roster, unfiltered.
    search(ns, "iron")
    stub.SetRestriction("Chat", true)
    GW.Roster()
    tick(5)
    T.truthy(ns.Data.Locked())
    T.truthy(ns.Roster.page.search.off, "the search box is off")
    T.truthy(#ns.Roster.page.table.rows > 3, "nothing filtered")
    stub.SetRestriction("Chat", false)
    clean()
end)

T.test("roster: the chips filter: Online, My zone, Near my level (5 levels)", function()
    local ns = load(showOffline())
    open(ns)
    T.truthy(chip(ns, "all").on, "All at first")
    click(chip(ns, "online"))
    T.truthy(chip(ns, "online").on)
    T.falsy(chip(ns, "all").on)
    T.falsy(roster(ns):find("%[off"), "no offline section")
    T.eq(members(ns), "Aldric, Brannoc, Corvin, Dorrik, Lirien, Sunwalker, Thessaly, Ysella")
    click(chip(ns, "zone"))
    T.eq(members(ns), "Sunwalker", "only who's in Stranglethorn Vale with you")
    click(chip(ns, "level"))
    -- You're 58: 53 to 63, online or not.
    T.eq(members(ns), "Aldric, Corvin, Fenwick, Halvar, Lirien, Sunwalker, Thessaly, Ysella")
    click(chip(ns, "all"))
    T.eq(#ns.Roster.page.table.rows, 14)
    clean()
end)

T.test("roster: hovering an online row shows Whisper and Invite; not on your own row, not for mobile or offline", function()
    local ns = load(showOffline())
    open(ns)
    local whispered
    local S = DaylightUI.Social.Data
    local real = S.Whisper
    S.Whisper = function(name) whispered = name end
    local b = rowOf(ns, "Brannoc")
    T.falsy(b.quick:IsShown(), "hidden at rest")
    hover(b)
    T.truthy(b.quick:IsShown())
    stub.Key(function() b.whisperBtn:Click() end)
    T.eq(whispered, "Brannoc")
    unhover(b)
    T.falsy(b.quick:IsShown())
    for _, name in ipairs({ "Sunwalker", "Lirien", "Fenwick" }) do
        local r = rowOf(ns, name)
        hover(r)
        T.falsy(r.quick:IsShown(), name)
        unhover(r)
    end
    S.Whisper = real
    clean()
end)

T.test("roster: the MOTD line shows on each tab but Info; a changed MOTD is marked new until opened", function()
    local ns = load(newsSpec({ motd = "Raid Thursday at eight." }))
    GW.Motd("Raid Thursday at eight.")
    local f = open(ns)
    local strip = f.motd
    T.truthy(strip:IsShown())
    T.eq(strip.text:GetText(), "Raid Thursday at eight.")
    T.truthy(strip.new:IsShown(), "never read: new")
    for _, id in ipairs({ "chat", "news" }) do
        tab(ns, id)
        T.truthy(strip:IsShown(), id)
    end
    tab(ns, "info")
    T.falsy(strip:IsShown(), "Info has its own")
    tab(ns, "roster")
    stub.Key(function() strip:Click() end)
    tick(10)
    T.falsy(strip.new:IsShown(), "opened: read")
    T.truthy(strip.open, "opened whole")
    T.eq(DaylightUI.DB.Character().guildMotdRead, "Raid Thursday at eight.")
    GW.Motd("Bring fire resistance.")
    tick(5)
    T.truthy(strip.new:IsShown(), "a new message: new again")
    -- The Edit link hands over to the game's window, for those who may.
    T.truthy(strip.edit:IsShown())
    ns = load(newsSpec({ motd = "x", rights = { invite = true } }))
    GW.Motd("x")
    f = open(ns)
    T.falsy(f.motd.edit:IsShown())
    clean()
end)

T.test("roster: since you last looked: who joined, left, was promoted or leveled", function()
    local ns = load(showOffline())
    open(ns)
    T.falsy(ns.Roster.page.since:IsShown(), "nothing to compare the first time")
    GW.Close()
    tick(5)
    T.truthy(DaylightUI.DB.Character().guildSeen, "the roster as it was, kept on close")
    local list = GW.state.members
    for i = #list, 1, -1 do
        local m = list[i]
        if m.name == "Brannoc" then m.level = 54 end
        if m.name == "Dorrik" then m.rank = 3 end
        if m.name == "Garrett" then table.remove(list, i) end
    end
    list[#list + 1] = { id = 13, name = "Mirelle", class = "PRIEST", level = 20, zone = "Elwynn Forest", rank = 5 }
    GW.Roster()
    tick(5)
    open(ns)
    local since = ns.Roster.page.since
    T.truthy(since:IsShown())
    local t = plain(since.text:GetText())
    T.truthy(t:find("1 joined", 1, true), t)
    T.truthy(t:find("1 leveled up", 1, true), t)
    T.truthy(t:find("1 promoted", 1, true), t)
    T.truthy(t:find("1 left", 1, true), t)
    T.eq(plain(rowOf(ns, "Brannoc").up:GetText()), "+2 levels")
    T.truthy(rowOf(ns, "Brannoc").up:IsShown())
    T.falsy(rowOf(ns, "Aldric").up:IsShown())
    -- Closed again: the new roster is what was seen.
    GW.Close()
    tick(5)
    open(ns)
    T.falsy(ns.Roster.page.since:IsShown())
    -- Never written under lockdown.
    local before = DaylightUI.DB.Character().guildSeen
    stub.SetRestriction("Chat", true)
    GW.Roster()
    tick(5)
    GW.Close()
    tick(5)
    T.eq(DaylightUI.DB.Character().guildSeen, before)
    stub.SetRestriction("Chat", false)
    clean()
end)

T.test("roster: the class makeup bar has one part per class online; hover lists the counts", function()
    local ns = load(showOffline())
    open(ns)
    local bar = ns.Roster.page.makeup
    T.truthy(bar:IsShown())
    local parts = bar.Parts()
    -- Online, not the phone app: Aldric, Ysella, Corvin, Sunwalker, Brannoc, Thessaly, Dorrik.
    T.eq(parts[1].key, "WARRIOR")
    T.eq(parts[1].n, 2)
    T.eq(#parts, 6)
    local total = 0
    for _, p in ipairs(parts) do total = total + p.n end
    T.eq(total, 7)
    local tipped
    local Tips = DaylightUI.Tips
    local real = Tips.Line
    Tips.Line = function(label, value, ...) tipped = (tipped or "") .. plain(label) .. " " .. value .. ";"; return real(label, value, ...) end
    _G.GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
    hover(bar.parts[1])
    Tips.Line = real
    T.truthy(tipped and tipped:find("Warrior 2;", 1, true), tostring(tipped))
    unhover(bar.parts[1])
    _G.GameTooltip = nil
    stub.SetRestriction("Chat", true)
    GW.Roster()
    tick(5)
    T.falsy(bar:IsShown(), "hidden under lockdown")
    stub.SetRestriction("Chat", false)
    clean()
end)

T.test("roster: sort, filter and folds survive a reload", function()
    local ns = load(showOffline())
    open(ns)
    head(ns, "level"):Click()
    click(chip(ns, "online"))
    ns.Roster.Fold("on")
    tick(2)
    ns = load(showOffline({ saved = DaylightUIDB }))
    open(ns)
    T.eq(ns.Roster.state.sort, "level")
    T.truthy(chip(ns, "online").on)
    T.truthy(ns.Roster.Folded("on"))
    clean()
end)

T.test("news: Shift-click links the item, Ctrl tries it on", function()
    local ns = load(newsSpec())
    newsTab(ns)
    local _, i = newsRow(ns, "news", "Thunderfury")
    local b = ns.News.page.table.shown[i]
    local handed = {}
    local real = _G.HandleModifiedItemClick
    _G.HandleModifiedItemClick = function(link)
        handed[#handed + 1] = link
        return IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")
    end
    stub.shift = true
    b:GetScript("OnClick")(b, "LeftButton")
    stub.shift = nil
    stub.ctrl = true
    b:GetScript("OnClick")(b, "LeftButton")
    stub.ctrl = nil
    _G.HandleModifiedItemClick = real
    T.eq(#handed, 2)
    T.eq(handed[1], LINK)
    clean()
end)

T.test("roster: the Chat tab counts unread guild lines", function()
    local spec = chatSpec({ guildStreams = { { id = 1, name = "Guild", type = 1, marker = (NOW - 400) * 1000000 }, { id = 2, name = "Officer", type = 2 } } })
    local ns = load(spec)
    local f = open(ns)
    local chatB
    for _, b in ipairs(f.tabs) do if b.id == "chat" then chatB = b end end
    T.truthy(plain(chatB.text:GetText()):find("2", 1, true), plain(chatB.text:GetText()))
    tab(ns, "chat")
    tab(ns, "roster")
    T.falsy(plain(chatB.text:GetText()):find("%d"), "read: no count")
    clean()
end)

T.test("roster: Away 30 days+ shows only to officers and lists who's been away that long; nothing is removed", function()
    local ns = load(showOffline())
    open(ns)
    T.truthy(chip(ns, "gone"):IsShown())
    click(chip(ns, "gone"))
    T.eq(members(ns), "Garrett")
    T.eq(#GW.Calls("Uninvite"), 0)
    ns = load(showOffline({ rights = { invite = true } }))
    open(ns)
    T.falsy(chip(ns, "gone"):IsShown())
    clean()
end)

T.test("roster: Shift-click a name puts it in the open chat box", function()
    local ns = load(showOffline())
    open(ns)
    local inserted
    local real = DaylightUI.InsertLink
    DaylightUI.InsertLink = function(l) inserted = l; return true end
    local b = rowOf(ns, "Brannoc")
    stub.shift = true
    b:GetScript("OnClick")(b, "LeftButton")
    stub.shift = nil
    DaylightUI.InsertLink = real
    T.eq(inserted, "Brannoc")
    T.isnil(ns.Roster.state.picked, "no card")
    clean()
end)

T.test("roster: your own row carries the you tag", function()
    local ns = load(showOffline())
    open(ns)
    T.truthy(rowOf(ns, "Sunwalker").you:IsShown())
    T.falsy(rowOf(ns, "Aldric").you:IsShown())
    clean()
end)

-- The gear, and what stays the game's

T.test("window: the gear: Clear unread, Notification settings, Chat settings, Guild Recruitment, Leave guild", function()
    local ns = load(clubsSpec({ communities = true, finder = true }))
    local f = open(ns)
    T.truthy(f.gear and f.gear:IsShown(), "a gear left of the swap icon")
    local m = menuOf(function() f.gear:Click() end)
    T.eq(table.concat(m.keys, ","), "title,clear,invite,recruit,notify,chat,leave")
    T.truthy(m.opts and m.opts.over, "Notification settings and Recruitment hand over")
    stub.Key(function() m.pick("chat") end)
    T.eq(GW.Calls("OpenSettings")[1][1], Settings.SOCIAL_CATEGORY_ID, "the game's Social settings")
    -- In a fight the game's settings can't be opened from Daylight UI's code:
    -- the row says so instead.
    stub.EnterCombat()
    m = menuOf(function() f.gear:Click() end)
    T.truthy(m.opts.hints and m.opts.hints.chat, "Chat settings is a quiet line in a fight")
    stub.LeaveCombat()
    T.eq(#GW.Calls("AddonLoad"), 0)
    clean()
end)

T.test("roster: Guild Control is off in a fight, with a line saying why", function()
    local ns = load(showOffline())
    open(ns)
    local gc = ns.Roster.page.footer.buttons[2]
    T.falsy(gc.spec.off)
    stub.EnterCombat()
    tick(5)
    gc = ns.Roster.page.footer.buttons[2]
    T.truthy(gc.spec.off, "off in a fight")
    stub.LeaveCombat()
    tick(5)
    gc = ns.Roster.page.footer.buttons[2]
    T.falsy(gc.spec.off, "back after it")
    for _, c in ipairs(GW.Calls("ToggleGuildFrame")) do T.eq(c[1], "game", "only the player's key opens the game's window") end
    T.eq(#GW.Calls("AddonLoad"), 0)
    clean()
end)

T.test("window: the forced-rename warning line lends the game's window, for those who may rename", function()
    local mem = GW.Members()
    mem[1].rank, mem[2].rank = 1, 2
    local ns = load(showOffline({ renameRequired = true, members = mem }))
    local f = open(ns)
    T.truthy(f.alert:IsShown(), "the warning line")
    T.eq(f.alert.text:GetText(), GUILD_NAME_ALERT or "Your guild needs a new name.")
    handOver(f.alert)
    tick(10)
    T.eq(GW.Calls("GameOnShow")[1][1], "game", "the game's own window, on its rename page")
    -- Renamed: the line goes.
    ns = load(showOffline({ renameRequired = true, members = mem }))
    f = open(ns)
    GW.RenameRequired(false)
    tick(5)
    T.falsy(f.alert:IsShown())
    -- A plain member can't rename: no line (the game shows them no page either).
    ns = load(showOffline({ renameRequired = true, rights = {} }))
    f = open(ns)
    T.falsy(f.alert:IsShown())
    clean()
end)

-- Only what Forever has: voice is on (the probe), so the headset

T.test("window: the headset joins the picked channel's voice, then leaves it; only with voice on", function()
    local ns = load(chatSpec({ voice = true }))
    local f = open(ns)
    local v = f.voice
    T.truthy(v and v:IsShown(), "the headset in the header")
    T.falsy(v.on, "not in voice yet")
    stub.Key(function() v:Click() end)
    tick(5)
    local join = GW.Calls("VoiceJoin")[1]
    T.eq(join and join[2], 1, "the Guild channel's voice")
    T.truthy(v.on, "lit while in voice")
    stub.Key(function() v:Click() end)
    tick(5)
    T.eq(#GW.Calls("VoiceDeactivate"), 1, "again: leaves")
    T.falsy(v.on)
    -- The Chat page's picked channel is the one it joins.
    tab(ns, "chat")
    stub.Key(function() ns.Chat.Pick(2) end)
    tick(5)
    stub.Key(function() v:Click() end)
    tick(5)
    T.eq(GW.Calls("VoiceJoin")[2][2], 2, "Officer")
    clean()
    -- Voice off on the server: no headset. Not allowed: off, saying why.
    ns = load(chatSpec())
    f = open(ns)
    T.falsy(f.voice:IsShown())
    ns = load(chatSpec({ voice = true, voiceError = 1 }))
    f = open(ns)
    T.truthy(f.voice.off)
    stub.Key(function() f.voice:Click() end)
    T.eq(#GW.Calls("VoiceJoin"), 0)
    clean()
end)

T.test("data: a battleground that starts before the window was ever opened still has the roster", function()
    -- Nothing asks for Members() before the lockdown: the window was never opened.
    local ns = load()
    frame()
    stub.SetRestriction("PvPMatch", true)
    stub.SetRestriction("Chat", true)
    frame()
    T.truthy(ns.Data.Locked())
    T.eq(#ns.Data.Members(), 12)
    for _, r in ipairs(ns.Data.Members()) do T.falsy(issecretvalue(r.name)) end
    -- Opened in the battleground: the rows show, the line keeps the counts and says it's paused.
    local f = open(ns)
    T.eq(#ns.Roster.page.table.rows > 0, true, "rows drawn")
    T.falsy(ns.Roster.page.empty:IsShown())
    local sub = f.sub:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    T.eq(sub, "7 online · 12 members · Roster paused · Officer")
    stub.SetRestriction("Chat", false)
    stub.SetRestriction("PvPMatch", false)
    clean()
end)

T.test("data: the background read waits READ_EVERY seconds between reads", function()
    local ns = load()
    frame()
    local asked = #GW.Calls("GetMemberInfo")
    T.eq(asked, 12, "read once with the window closed")
    -- The fake timers run at once whatever their delay, so look at the delay asked.
    local waits = {}
    local after = C_Timer.After
    C_Timer.After = function(t, fn) waits[#waits + 1] = t; return after(t, fn) end
    GW.Presence("Odessa", "Online")
    frame()
    C_Timer.After = after
    local longest = 0
    for _, w in ipairs(waits) do longest = math.max(longest, w) end
    T.eq(longest, ns.Data.READ_EVERY)
    clean()
end)

T.test("data: a lockdown the client didn't report doesn't stop the roster for good", function()
    -- The client hands back secret ids while InChatMessagingLockdown still says no.
    local ns = load()
    frame()
    local said = C_ChatInfo.InChatMessagingLockdown
    C_ChatInfo.InChatMessagingLockdown = function() return false end
    stub.SetRestriction("Chat", true)
    GW.Roster()
    frame()
    T.truthy(ns.Data.Locked(), "the secret read marks it locked")
    T.eq(#ns.Data.Members(), 12, "the last read stays")
    stub.SetRestriction("Chat", false)
    GW.Presence("Odessa", "Online")
    frame()
    T.falsy(ns.Data.Locked(), "read again once it ends")
    local odessa
    for _, r in ipairs(ns.Data.Members()) do if r.name == "Odessa" then odessa = r end end
    T.eq(odessa.presence, "online")
    C_ChatInfo.InChatMessagingLockdown = said
    clean()
end)

-- The game draws a guild's emblem from its big emblem sheet, cut by the
-- tabard's emblemStyle and 7/8 as wide as it is tall (SetLargeGuildTabardTextures).
-- The emblem file alone sat off center in the round portrait.
T.test("header: the guild's emblem is cut from the game's sheet and centered", function()
    local ns = load()
    local function color(r, g, b) return { GetRGB = function() return r, g, b end } end
    _G.C_GuildInfo.GetGuildTabardInfo = function()
        return { backgroundColor = color(0.2, 0.1, 0.1), borderColor = color(1, 1, 1),
            emblemColor = color(1, 0.4, 0.6), emblemFileID = 135026, emblemStyle = 18 }
    end
    local f = open(ns)
    local e = f.emblem
    T.truthy(e:IsShown(), "the emblem shows")
    T.truthy(tostring(e:GetTexture()):find("GuildEmblemsLG_01", 1, true), "from the game's emblem sheet")
    local l, r, t, b = e:GetTexCoord()
    T.near(l, (18 % 16) / 16, 1e-6, "its column on the sheet")
    T.near(r, (18 % 16 + 1) / 16, 1e-6, "one cell wide")
    T.near(t, 1 / 16, 1e-6, "its row on the sheet")
    T.near(b, 2 / 16, 1e-6, "one cell tall")
    local h = f.portrait:GetHeight()
    T.near(e:GetHeight(), h, 0.01, "as tall as the portrait")
    T.near(e:GetWidth(), h * 7 / 8, 0.01, "7/8 as wide, as the game draws it")
    local p, rel, rp = e:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, f.portrait); T.eq(rp, "CENTER")
    clean()
end)

-- The header's icons are a row other addons reach through the API. Hiding the
-- headset there closes its gap; voice chat off keeps the room it always had.
T.test("window: the header's icons are a row named after the window, and the API can take one out", function()
    local ns = load(chatSpec({ voice = true }))
    local f = open(ns)
    local API = DaylightUI.API
    local function names()
        local out = {}
        for i, e in ipairs(API.Icons(ns.Window.NAME)) do out[i] = e.key .. (e.shown and "" or "-") end
        return table.concat(out, " ")
    end
    T.eq(names(), "voice options swap")
    T.eq(f.headerRight, f.voice)
    local room = f.headerRoom
    local h = API.For("Neon").HideIcon(ns.Window.NAME, "voice")
    T.falsy(f.voice:IsShown())
    T.eq(names(), "voice- options swap")
    T.eq(f.headerRight, f.gear, "the tabs hang on the gear now")
    T.eq(f.headerRoom, room - 26)
    T.eq(select(2, f.tabs[#f.tabs]:GetPoint(1)), f.gear)
    API.Off(h)
    T.truthy(f.voice:IsShown())
    T.eq(f.headerRoom, room)
    T.eq(select(2, f.tabs[#f.tabs]:GetPoint(1)), f.voice)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    clean()
    ns = load(chatSpec())
    f = open(ns)
    T.falsy(f.voice:IsShown(), "voice chat off: no headset")
    T.eq(f.headerRoom, room, "its room stays")
    T.eq(f.headerRight, f.voice)
    clean()
end)


-- On a controller A clicks the control itself, never a button laid over it, so
-- each hand-over has to sit on the A button too.
T.test("guild on a controller: A opens the game's window where a click does, and removes a member once armed", function()
    local ns = load(showOffline())
    local pad = require("padhand").On()
    local f = open(ns)
    T.eq(DaylightUI.Pad.focused, f, "the window has the D-pad")
    local f2 = pick(ns, "Garrett")
    pad.At(f2.note)
    T.truthy(stub.overrides.PAD1, "a note: A is taken")
    pad.A()
    tick(5)
    T.eq(#GW.Calls("GameOnShow"), 1, "A on a note opens the game's window, as a click does")
    T.falsy(DaylightUI.Win.IsOpen(f), "in Daylight UI's place")
    clean()

    ns = load(showOffline())
    pad = require("padhand").On()
    f = open(ns)
    f2 = pick(ns, "Brannoc")
    pad.At(f2.remove)
    T.isnil(stub.overrides.PAD1, "Remove not armed: A is an ordinary click")
    pad.A()
    T.eq(f2.remove.text:GetText(), "Click again")
    T.truthy(stub.overrides.PAD1, "armed: A carries the game's command at once")
    stub.Advance(1)
    pad.A()
    T.eq(GW.Calls("Uninvite")[1] and GW.Calls("Uninvite")[1][1], "Brannoc")
    clean()
end)

T.test("guild on a controller: A picks the guild menu's rows that open the game's window", function()
    local ns = load(clubsSpec({ rights = { leader = true } }))
    local pad = require("padhand").On()
    open(ns)
    ns.Menus.Club(ns.Window.frame.gear, true)
    stub.RunTimers()
    local W = DaylightUI.Widgets
    local rows = {}
    for i = 1, 12 do
        local r = W.MenuRow(i)
        if r and r.key ~= nil then rows[r.key] = r end
    end
    T.truthy(rows.notify, "Notification settings is listed")
    pad.At(rows.clear)
    T.isnil(stub.overrides.PAD1, "Clear unread: an ordinary click")
    pad.At(rows.notify)
    T.truthy(stub.overrides.PAD1, "Notification settings: A is taken")
    pad.A()
    tick(5)
    T.eq(#GW.Calls("GameOnShow"), 1, "the game's window opens")
    T.isnil(W.menuOwner, "the menu is closed")
    clean()
end)

T.test("guild on a controller: Y opens a member's menu and a news line's, as a right-click does", function()
    local ns = load(showOffline())
    require("padhand").On()
    open(ns)
    local row = rowOf(ns, "Brannoc")
    local fn = row.padMore and row.padMore(row)
    T.truthy(fn, "a member has a menu on Y")
    local seen = menuOf(function() fn(row) end)
    T.truthy(seen and seen.values.whisper, "the member menu")
    ns = load(newsSpec())
    require("padhand").On()
    newsTab(ns)
    local d = newsRow(ns, "news", "Thunderfury")
    local t = ns.News.page.table
    local more = t.opts.padMore and t.opts.padMore(d)
    T.truthy(more, "a looted item has a menu on Y")
    seen = menuOf(function() more(UIParent) end)
    T.truthy(seen and seen.values.link, "Link item")
    T.isnil(t.opts.padMore({ kind = "day" }), "a day heading has none")
    clean()
end)
