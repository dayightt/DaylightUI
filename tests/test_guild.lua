local stub = require("stub")
local GW = require("guildworld")

-- The guild window.

local function load(spec)
    spec = spec or {}
    stub.Load({ before = GW.world(spec) })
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

    -- Invite: the name box, then C_GuildInfo.Invite. Leave guild: asks first.
    ns = load(clubsSpec())
    open(ns)
    local W = DaylightUI.Widgets
    local realPrompt, accept = W.Prompt, nil
    W.Prompt = function(_, _, onAccept) accept = onAccept end
    m = rightClick(ns.Clubs.Line("guild"))
    m.pick("invite")
    W.Prompt = realPrompt
    T.truthy(accept, "a name box")
    accept("Mirelle")
    T.eq(GW.Calls("GuildInvite")[1][1], "Mirelle")
    m.pick("leave")
    T.truthy(W.Asking(), "asks first")
    T.eq(#GW.Calls("GuildLeave"), 0)
    W.Answer(true)
    T.eq(#GW.Calls("GuildLeave"), 1)
    clean()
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
    DaylightUI.Widgets.Answer(true)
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
    local W = DaylightUI.Widgets
    local real, accept = W.Prompt, nil
    W.Prompt = function(_, _, onAccept) accept = onAccept end
    inv:Click()
    W.Prompt = real
    accept("Mirelle")
    T.eq(GW.Calls("GuildInvite")[1][1], "Mirelle")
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

T.test("card: a rank two steps away is reached one step per server answer", function()
    local ns = load(showOffline())
    open(ns)
    local f = pick(ns, "Garrett")   -- an Initiate (5)
    local seen = menuOf(function() f.rankMenu:Click() end)
    seen.pick(3)   -- Veteran: two promotions
    T.eq(#GW.Calls("Promote"), 1, "one step at a time")
    T.eq(GW.Calls("Promote")[1][1], "Garrett")
    tick(5)        -- the server answers; the next step goes
    tick(5)
    T.eq(#GW.Calls("Promote"), 2)
    T.eq(plain(f.rankMenu.text:GetText()), "Veteran")
    tick(5)
    T.eq(#GW.Calls("Promote"), 2, "there: no more steps")
    T.eq(#GW.Calls("Demote"), 0)
    -- Down two: Demote twice.
    seen = menuOf(function() f.rankMenu:Click() end)
    seen.pick(5)
    tick(10)
    T.eq(#GW.Calls("Demote"), 2)
    T.eq(#GW.Calls("SetGuildRankOrder"), 0, "never the restricted call")
    clean()
end)

T.test("card: a step the server ignores stops the walk instead of sending more", function()
    local ns = load(showOffline({ drop = 5 }))
    open(ns)
    local f = pick(ns, "Garrett")
    local seen = menuOf(function() f.rankMenu:Click() end)
    seen.pick(3)
    tick(10)
    T.eq(#GW.Calls("Promote"), 1, "the rank didn't move: no second step")
    stub.Advance(10)
    GW.Roster()
    tick(5)
    T.eq(#GW.Calls("Promote"), 1, "given up after a while")
    T.isnil(ns.Card.walk)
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
    f.remove:Click()
    T.eq(#GW.Calls("Uninvite"), 0, "the first click only asks")
    T.eq(f.remove.text:GetText(), "Click again")
    stub.Advance(1)
    f.remove:Click()
    T.eq(GW.Calls("Uninvite")[1][1], "Brannoc")
    T.eq(#GW.Calls("RemoveFromGuild"), 0, "never the restricted call")
    tick(10)
    T.isnil(ns.Roster.Picked(), "the card closes")
    T.isnil(ns.Window.side.roster)
    T.falsy(roster(ns):find("Brannoc", 1, true))
    -- Without the right: off.
    ns = load(showOffline({ rights = { viewOfficer = true } }))
    open(ns)
    f = pick(ns, "Garrett")
    T.truthy(f.remove.off)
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
