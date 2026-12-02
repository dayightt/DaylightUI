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
