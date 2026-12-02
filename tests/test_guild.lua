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
