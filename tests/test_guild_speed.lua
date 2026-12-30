local stub = require("stub")
local GW = require("guildworld")

-- Work the guild window skips: a big guild's roster is read only while the window
-- is in use, only for the guild's own events, and never in one long frame with the
-- window closed. Each test counts the reads, then checks the list is still right.

local function load(spec, game)
    stub.Load({ game = game, before = GW.world(spec or {}) })
    GW.ClubsLoad()
    return stub.guild
end

local function frame(n) for _ = 1, n or 1 do stub.RunTimers() end end

local function tick(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        for _, d in ipairs({ DaylightUI.Win.Feel.Driver() or false, DaylightUI.Motion.Driver() or false }) do
            if d then stub.RunOnUpdate(d, 1 / 30) end
        end
    end
end

local function open(ns) GW.Toggle(); tick(20); return ns.Window.frame end
local function tab(ns, id) stub.Key(function() ns.Window.ShowTab(id, true) end); tick(20) end
local function reads() return #GW.Calls("GetMemberInfo") end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

local function member(name)
    for _, m in ipairs(GW.state.members) do if m.name == name then return m end end
end
local function rowOf(rows, name)
    for _, r in ipairs(rows) do if r.name == name then return r end end
end
local function names(rows)
    local out = {}
    for i, r in ipairs(rows) do out[i] = r.name end
    return table.concat(out, ",")
end

-- A guild of n, you first.
local function crowd(n)
    local out = { { id = 1, name = "Sunwalker", class = "SHAMAN", level = 58, zone = "Tanaris", rank = 2, isSelf = true } }
    for i = 2, n do
        out[i] = { id = i, name = string.format("Member%03d", i), class = i % 2 == 0 and "MAGE" or "ROGUE",
            level = 10 + i % 50, zone = "Ironforge", rank = 4 }
    end
    return out
end

local function offThenOn(spec, game)
    local ns = load(spec, game)
    frame()
    T.eq(DaylightUI:Get("Guild", "enabled"), false)
    GW.Presence("Odessa", "Online"); GW.Roster(); frame()
    T.eq(reads(), 0, "the game's own window is picked: nothing read")
    GW.Motd("Raid at eight.")
    T.eq(ns.Data.Motd(), "Raid at eight.", "the message of the day is still kept")

    DaylightUI:Set("Guild", "enabled", true)
    frame(3)
    T.truthy(ns.Window.frame, "built")
    T.eq(reads(), 12, "read at once, the clubs having loaded long ago")
    stub.SetRestriction("Chat", true)
    frame()
    T.eq(#ns.Data.Members(), 12, "a lockdown before it was ever opened has a list")
    T.eq(rowOf(ns.Data.Members(), "Odessa").presence, "online")
    stub.SetRestriction("Chat", false)
    frame()

    DaylightUI:Set("Guild", "enabled", false)
    frame(3)
    local before = reads()
    GW.Presence("Odessa", "Offline"); GW.Roster(); frame()
    T.eq(reads(), before, "switched off again: nothing read")
    DaylightUI:Set("Guild", "enabled", true)
    frame(3)
    T.eq(rowOf(ns.Data.Members(), "Odessa").presence, "offline", "what changed meanwhile is there")
    clean()
end

T.test("guild speed: the roster is read only while Daylight UI's window is picked, and at once when switched on", function()
    offThenOn({ enabled = false })
end)

T.test("guild speed: on retail, where the game's window is the default, nothing is read either", function()
    offThenOn({}, "retail")
end)

T.test("guild speed: another community's members never re-read the guild, and a new community still shows", function()
    local ns = load({ clubs = { { id = 501, name = "Regulars", type = "Character", joined = 5, streams = {} } } })
    frame()
    local before, fired = reads(), 0
    DaylightUI.On("GuildRoster", function() fired = fired + 1 end)
    for i = 1, 10 do
        stub.FireEvent("CLUB_MEMBER_PRESENCE_UPDATED", 501, i, GW.PRESENCE.Online)
        stub.FireEvent("CLUB_MEMBER_UPDATED", 501, i)
        stub.FireEvent("CLUB_MEMBERS_UPDATED", 501)
    end
    frame()
    T.eq(reads(), before, "no read")
    T.eq(fired, 0, "no redraw")
    -- An id that can't be read may be the guild's.
    member("Brannoc").level = 53
    stub.FireEvent("CLUB_MEMBER_UPDATED", stub.Secret(GW.CLUB), stub.Secret(4))
    frame()
    T.eq(rowOf(ns.Data.Members(), "Brannoc").level, 53)
    -- The left column follows communities joined, renamed and left.
    open(ns)
    local clubs = GW.state.clubs
    clubs[2] = { id = 777, name = "New Folks", type = "Character", joined = 9, streams = {} }
    stub.FireEvent("CLUB_ADDED", 777); tick(3)
    T.truthy(names(ns.Clubs.Cards()):find("New Folks", 1, true), "joined")
    clubs[2].name = "Old Folks"
    stub.FireEvent("CLUB_UPDATED", 777); tick(3)
    T.truthy(names(ns.Clubs.Cards()):find("Old Folks", 1, true), "renamed")
    clubs[2] = nil
    stub.FireEvent("CLUB_REMOVED", 777); tick(3)
    T.falsy(names(ns.Clubs.Cards()):find("Old Folks", 1, true), "left")
    clean()
end)

T.test("guild speed: race and class names are asked once each, not per member and read", function()
    local ns = load()
    local asked, C = 0, C_CreatureInfo
    local class, race = C.GetClassInfo, C.GetRaceInfo
    C.GetClassInfo = function(...) asked = asked + 1; return class(...) end
    C.GetRaceInfo = function(...) asked = asked + 1; return race(...) end
    frame()
    T.truthy(asked > 0 and asked <= 10, "nine classes and one race at most: " .. asked)
    asked = 0
    GW.Roster(); frame()
    ns.Data.Members()
    T.eq(asked, 0, "none on the next read")
    local r = rowOf(ns.Data.Members(), "Ysella")
    T.eq(r.race, "Human"); T.eq(r.class, "PRIEST"); T.eq(r.className, "Priest")
    clean()
end)

T.test("guild speed: with the window closed a fight holds the read, and its end brings the news", function()
    local ns = load()
    frame()
    local before = reads()
    stub.EnterCombat()
    frame()
    member("Ysella").presence = "Offline"
    for _ = 1, 5 do GW.Roster(); GW.Presence("Odessa", "Online"); frame() end
    T.eq(reads(), before, "nothing read in the fight")
    stub.LeaveCombat()
    frame()
    T.eq(reads(), before + 12, "one read after it")
    stub.SetRestriction("Chat", true)
    T.eq(rowOf(ns.Data.Members(), "Ysella").presence, "offline")
    T.eq(rowOf(ns.Data.Members(), "Odessa").presence, "online")
    stub.SetRestriction("Chat", false)
    clean()
end)

T.test("guild speed: the fight starting and ending is no reason to read, and the open window still follows it", function()
    local ns = load()
    open(ns)
    local before = reads()
    stub.EnterCombat(); tick(2)
    T.eq(reads(), before, "a fight alone reads nothing")
    GW.Presence("Odessa", "Online"); tick(2)
    local shown
    for _, d in ipairs(ns.Roster.page.table.rows) do if d.r and d.r.name == "Odessa" then shown = d.r end end
    T.eq(shown and shown.presence, "online", "drawn in the fight")
    stub.LeaveCombat()
    clean()
end)

T.test("guild speed: a reload in a fight still reads the first list", function()
    stub.Load({ before = GW.world({}) })
    stub.EnterCombat()
    GW.ClubsLoad()
    frame()
    stub.SetRestriction("Chat", true)
    T.eq(#stub.guild.Data.Members(), 12)
    stub.SetRestriction("Chat", false)
    stub.LeaveCombat()
    clean()
end)

-- One frame at a time: the most members read in one, and how many frames read any.
local function framesOf(n)
    local most, busy = 0, 0
    for _ = 1, n do
        local before = reads()
        stub.RunTimersOnce()
        local got = reads() - before
        most = math.max(most, got)
        if got > 0 then busy = busy + 1 end
    end
    return most, busy
end

T.test("guild speed: a big guild read with the window closed is spread over frames", function()
    local ns = load({ members = crowd(160) })
    local most, busy = framesOf(12)
    T.eq(reads(), 160)
    T.truthy(most <= ns.Data.SLICE, "at most a slice a frame: " .. most)
    T.eq(busy, 4)
    stub.SetRestriction("Chat", true)
    T.eq(#ns.Data.Members(), 160, "whole once it's done")
    stub.SetRestriction("Chat", false)
    clean()
end)

-- Runs frames until the background read is part way through.
local function partWay(before)
    for _ = 1, 10 do
        stub.RunTimersOnce()
        if reads() > before then return end
    end
    error("the read never started")
end

T.test("guild speed: a read under way gives way to the window, a lockdown and a fight", function()
    local ns = load({ members = crowd(160) })
    frame(2)
    -- The window (anyone asking for the list) wants it now: whole and current.
    local before = reads()
    member("Member150").presence = "Offline"
    GW.Roster()
    partWay(before)
    T.eq(#ns.Data.Members(), 160)
    T.eq(rowOf(ns.Data.Members(), "Member150").presence, "offline")
    local after = reads()
    framesOf(10)
    T.eq(reads(), after, "the one under way is dropped")

    -- A lockdown half way: the old list stays whole and plain, and is read after.
    member("Member150").presence = "Online"
    GW.Roster()
    partWay(after)
    stub.SetRestriction("Chat", true)
    framesOf(10)
    T.eq(#ns.Data.Members(), 160)
    T.eq(rowOf(ns.Data.Members(), "Member150").presence, "offline", "the last whole read")
    for _, r in ipairs(ns.Data.Members()) do T.falsy(issecretvalue(r.name)) end
    stub.SetRestriction("Chat", false)
    frame(2)
    T.eq(rowOf(ns.Data.Members(), "Member150").presence, "online")

    -- A fight half way: held, then started over.
    before = reads()
    member("Member150").presence = "Busy"
    GW.Roster()
    partWay(before)
    stub.EnterCombat()
    before = reads()
    framesOf(10)
    T.eq(reads(), before, "held in the fight")
    stub.LeaveCombat()
    frame(2)
    stub.SetRestriction("Chat", true)
    T.eq(rowOf(ns.Data.Members(), "Member150").presence, "busy")
    stub.SetRestriction("Chat", false)
    clean()
end)

T.test("guild speed: a member's own change reads that member alone, in the place a whole read gives", function()
    local ns = load()
    open(ns)
    local held = rowOf(ns.Data.Members(), "Odessa")
    local before = reads()
    GW.Presence("Odessa", "Online"); tick(2)
    T.eq(reads(), before + 1, "only the one named")
    T.eq(held.presence, "offline", "a row someone holds never changes under them")
    T.eq(rowOf(ns.Data.Members(), "Odessa").presence, "online")
    before = reads()
    GW.Presence("Aldric", "Offline"); GW.Presence("Fenwick", "Away")
    member("Dorrik").level = 60
    stub.FireEvent("CLUB_MEMBER_UPDATED", GW.CLUB, 6)
    member("Brannoc").role = 2
    stub.FireEvent("CLUB_MEMBER_ROLE_UPDATED", GW.CLUB, 4, 2)
    tick(2)
    T.eq(reads(), before + 4, "several at once")
    T.eq(rowOf(ns.Data.Members(), "Dorrik").level, 60)
    T.eq(rowOf(ns.Data.Members(), "Brannoc").role, 2)
    local quick = names(ns.Data.Members())
    before = reads()
    GW.Roster(); tick(2)
    T.eq(reads(), before + 12, "the roster's own update reads everyone")
    T.eq(names(ns.Data.Members()), quick, "the same order")
    clean()
end)

T.test("guild speed: someone new, someone gone or a change under lockdown still reads everyone", function()
    local ns = load()
    open(ns)
    local mem = GW.state.members
    mem[#mem + 1] = { id = 40, name = "Newcomer", class = "MAGE", level = 5, zone = "Elwynn Forest", rank = 5 }
    stub.FireEvent("CLUB_MEMBER_UPDATED", GW.CLUB, 40); tick(2)   -- before their ADDED
    T.truthy(rowOf(ns.Data.Members(), "Newcomer"))
    table.remove(mem)
    stub.FireEvent("CLUB_MEMBER_UPDATED", GW.CLUB, 4)
    stub.FireEvent("CLUB_MEMBER_REMOVED", GW.CLUB, 40); tick(2)
    T.isnil(rowOf(ns.Data.Members(), "Newcomer"))
    T.eq(#ns.Data.Members(), 12)
    stub.SetRestriction("Chat", true)
    tick(2)
    GW.Presence("Odessa", "Online")
    member("Corvin").level = 61   -- said nothing the addon could read
    tick(2)
    T.eq(rowOf(ns.Data.Members(), "Odessa").presence, "offline")
    stub.SetRestriction("Chat", false)
    tick(2)
    T.eq(rowOf(ns.Data.Members(), "Odessa").presence, "online")
    T.eq(rowOf(ns.Data.Members(), "Corvin").level, 61)
    clean()
end)

T.test("guild speed: a page is built the first time its tab shows, with what happened before", function()
    local ns = load({ motd = "Raid at eight.", news = { { newsType = GW.NEWS.GUILD_CREATE, who = "Aldric" } },
        chat = { [1] = { { who = "Aldric", text = "Hello", at = 1700000000 } } } })
    frame()
    for _, P in ipairs({ "Roster", "Chat", "News", "Info" }) do T.isnil(ns[P].page, P .. " at login") end
    stub.FireEvent("GUILD_NEWS_UPDATE"); stub.FireEvent("GUILD_EVENT_LOG_UPDATE")
    stub.FireEvent("CLUB_STREAM_SUBSCRIBED", GW.CLUB, 1)
    GW.Say(1, "Ysella", "Good evening")
    GW.Motd("Raid at nine.")
    stub.EnterCombat(); stub.LeaveCombat()
    frame()
    clean()
    open(ns)
    T.truthy(#ns.Roster.page.table.rows > 0, "the roster, drawn")
    T.isnil(ns.News.page); T.isnil(ns.Info.page); T.isnil(ns.Chat.page)
    tab(ns, "chat")
    T.truthy(#ns.Chat.page.log.lines >= 2, "both lines")
    tab(ns, "news")
    T.truthy(#ns.News.page.table.rows > 0, "the news")
    tab(ns, "info")
    T.truthy(#ns.Info.page.stack.pieces > 0, "the info page")
    local page = ns.Roster.page
    tab(ns, "roster")
    T.eq(ns.Roster.page, page, "built once")
    clean()
end)

T.test("guild speed: closing the window keeps who was there last, even when the roster tab never showed", function()
    local ns = load()
    frame()
    ns.module.db.tab = "news"
    open(ns)
    T.isnil(ns.Roster.page)
    ns.Window.Close()
    tick(20)
    local seen = DaylightUI.DB.Character().guildSeen
    T.truthy(seen and seen.m.Ysella, "kept for next time")
    clean()
end)
