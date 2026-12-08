local stub = require("stub")
local LW = require("lfgworld")

-- Who comes first in the group finder's lists (Lfg/Order.lua).

local function load(spec)
    stub.Load({ before = LW.world(spec) })
    return stub.lfg
end

-- A fake friend list and guild roster that count every call and refuse anything but a
-- plain string, as the game refuses a secret name. spec: friends, guild (name -> true),
-- inGuild (default true). Runs fn, then puts the game's calls back.
local function with(ns, spec, fn)
    local calls = { inGuild = 0, member = 0, friend = 0, legacy = 0, bnet = 0, roster = 0 }
    local FL = _G.C_FriendList
    local was = { IsInGuild = _G.IsInGuild, C_GuildInfo = _G.C_GuildInfo, BNGetNumFriends = _G.BNGetNumFriends,
        GetFriendInfo = FL.GetFriendInfo, IsLegacy = FL.IsLegacyFriendSystemEnabled }
    local function plainName(n)
        if type(n) ~= "string" or issecretvalue(n) then error("bad argument: a name must be a plain string", 2) end
    end
    _G.IsInGuild = function() calls.inGuild = calls.inGuild + 1; return spec.inGuild ~= false end
    _G.C_GuildInfo = setmetatable({ MemberExistsByName = function(n)
        plainName(n)
        calls.member = calls.member + 1
        return (spec.guild or {})[n] == true
    end, GuildRoster = function() calls.roster = calls.roster + 1 end }, { __index = was.C_GuildInfo })
    FL.GetFriendInfo = function(n)
        plainName(n)
        calls.friend = calls.friend + 1
        if (spec.friends or {})[n] then return { name = n, connected = true } end
        return nil
    end
    FL.IsLegacyFriendSystemEnabled = function() calls.legacy = calls.legacy + 1; return true end
    _G.BNGetNumFriends = function() calls.bnet = calls.bnet + 1; return 0, 0 end
    ns.Order.Forget()
    local ok, err = pcall(fn, calls)
    _G.IsInGuild, _G.C_GuildInfo, _G.BNGetNumFriends = was.IsInGuild, was.C_GuildInfo, was.BNGetNumFriends
    FL.GetFriendInfo, FL.IsLegacyFriendSystemEnabled = was.GetFriendInfo, was.IsLegacy
    ns.Order.Forget()
    if not ok then error(err, 0) end
end

local function asked(calls)
    return calls.inGuild + calls.member + calls.friend + calls.legacy + calls.bnet + calls.roster
end

-- A listing shaped like Data.Result's.
local function listing(id, o)
    o = o or {}
    return { id = id, mine = o.mine == true, age = o.age, solo = o.solo == true, roles = o.roles,
        leader = o.noLeader and nil or { name = o.name, class = o.class, level = o.level } }
end

local function ids(list)
    local out = {}
    for _, r in ipairs(list) do out[#out + 1] = tostring(r.id) end
    return table.concat(out, ",")
end

T.test("lfg: your listing, then friends, then guild members, then the rest", function()
    local ns = load()
    with(ns, { friends = { ["Amy Vale"] = true }, guild = { ["Bo Stone"] = true } }, function()
        local list = {
            listing(1, { name = "Cy Moor", age = 1 }),
            listing(2, { name = "Bo Stone", age = 900 }),
            listing(3, { name = "Dee Fern", age = 5 }),
            listing(4, { name = "Amy Vale", age = 600 }),
            listing("mine", { name = "Me Self", age = 1200, mine = true }),
        }
        T.eq(ids(ns.Order.Sort(list, false)), "mine,4,2,1,3", "yours, the friend, the guild member, then the rest newest first")
        T.eq(ns.Order.Rank(list[2]), ns.Order.FRIEND, "Rank names the friend's bucket")
        T.eq(ns.Order.Kind("Amy Vale"), "friend")
        T.eq(ns.Order.Kind("Bo Stone"), "guild")
        T.isnil(ns.Order.Kind("Cy Moor"), "a stranger has no mark")
        T.eq(ns.Order.Sort({}, true) and #ns.Order.Sort({}, true), 0, "an empty list sorts")
    end)
    -- A friend added later is seen once the game says the friend list changed.
    local friends = {}
    with(ns, { friends = friends }, function(calls)
        T.isnil(ns.Order.Kind("Cy Moor"))
        local before = calls.friend
        T.isnil(ns.Order.Kind("Cy Moor"), "asked again")
        T.eq(calls.friend, before, "the answer is kept, not asked again")
        friends["Cy Moor"] = true
        stub.FireEvent("FRIENDLIST_UPDATE")
        T.eq(ns.Order.Kind("Cy Moor"), "friend", "the new friend is marked after FRIENDLIST_UPDATE")
    end)
end)

T.test("lfg: groups are newest first", function()
    local ns = load()
    DaylightUI:Set("GroupFinder", "soloSort", "oldest")
    with(ns, {}, function()
        local list = {
            listing(1, { age = 30 }), listing(2, { age = 5 }), listing(3, { age = 100 }), listing(4, { age = 5 }),
        }
        T.eq(ids(ns.Order.Sort(list, false)), "2,4,1,3", "smallest age first, ties by id; the solo setting plays no part")
    end)
end)

T.test("lfg: solo players sort by the setting", function()
    local ns = load()
    with(ns, {}, function()
        local function players()
            return {
                listing(2, { solo = true, age = 40, level = 30, class = "MAGE", name = "Amy", roles = { dps = true } }),
                listing(1, { solo = true, age = 10, level = 20, class = "WARRIOR", name = "Zed", roles = { tank = true, dps = true } }),
                listing(4, { solo = true, age = 30, level = 30, class = "MAGE", name = "Ann", roles = { healer = true, dps = true } }),
                listing(3, { solo = true, age = 20, level = 25, class = "PRIEST", name = "Bo", roles = { healer = true } }),
            }
        end
        T.eq(ids(ns.Order.Sort(players(), true)), "1,3,4,2", "unset: newest first")
        local want = {
            newest = "1,3,4,2",
            oldest = "2,4,3,1",
            levelHigh = "4,2,3,1",   -- two at 30: the newer first
            levelLow = "1,3,4,2",
            class = "2,4,3,1",       -- Mage (Amy, Ann), Priest, Warrior
            role = "1,3,4,2",        -- tank, healers newest first, damage
        }
        T.eq(#ns.Order.SOLO_SORTS, 6, "six orders")
        for _, key in ipairs(ns.Order.SOLO_SORTS) do
            DaylightUI:Set("GroupFinder", "soloSort", key)
            T.eq(ids(ns.Order.Sort(players(), true)), want[key], key)
            T.truthy(type(ns.Order.SortWord(key)) == "string" and ns.Order.SortWord(key) ~= "", key .. " has a label")
        end
        DaylightUI:Set("GroupFinder", "soloSort", "nonsense")
        T.eq(ids(ns.Order.Sort(players(), true)), "1,3,4,2", "an unknown saved value: newest first")
    end)
end)

T.test("lfg: a guild member who is a friend counts as guild", function()
    local ns = load()
    with(ns, { friends = { ["Amy Vale"] = true, ["Bo Stone"] = true }, guild = { ["Amy Vale"] = true } }, function()
        T.eq(ns.Order.Kind("Amy Vale"), "guild", "both: guild")
        T.eq(ns.Order.Kind("Bo Stone"), "friend")
        local list = { listing(1, { name = "Amy Vale", age = 1 }), listing(2, { name = "Bo Stone", age = 50 }) }
        T.eq(ids(ns.Order.Sort(list, false)), "2,1", "the friend above the guild member who is also a friend")
        T.eq(ns.Order.Word("guild"), _G.GUILD or "Guild")
        T.eq(ns.Order.Word("friend"), _G.FRIEND or "Friend")
        T.isnil(ns.Order.Word(nil))
    end)
end)

T.test("lfg: with marks off no friend or guild call is made", function()
    local ns = load()
    DaylightUI:Set("GroupFinder", "marks", false)
    with(ns, { friends = { ["Amy Vale"] = true }, guild = { ["Bo Stone"] = true } }, function(calls)
        T.isnil(ns.Order.Kind("Amy Vale"))
        T.isnil(ns.Order.Kind("Bo Stone"))
        local list = { listing(1, { name = "Amy Vale", age = 9 }), listing(2, { name = "Bo Stone", age = 1 }) }
        T.eq(ids(ns.Order.Sort(list, false)), "2,1", "no buckets: newest first")
        T.eq(asked(calls), 0, "nothing asked of the game")
        DaylightUI:Set("GroupFinder", "marks", true)
        T.eq(ns.Order.Kind("Amy Vale"), "friend", "marks on again: asked and found")
    end)
    -- Not in a guild: the roster is never asked.
    with(ns, { inGuild = false, guild = { ["Bo Stone"] = true } }, function(calls)
        T.isnil(ns.Order.Kind("Bo Stone"))
        T.eq(calls.member, 0, "no guild lookup outside a guild")
    end)
end)

T.test("lfg: a secret or missing name is never asked about", function()
    local ns = load()
    with(ns, { friends = { Amy = true }, guild = { Amy = true } }, function(calls)
        for _, name in ipairs({ stub.Secret("Amy"), false, "", 5 }) do
            T.isnil(ns.Order.Kind(name))
        end
        T.isnil(ns.Order.Kind(nil))
        local list = {
            listing(1, { name = stub.Secret("Amy"), age = 3 }),
            listing(2, { age = 2 }),
            listing(3, { noLeader = true, age = 1 }),
        }
        T.noerror(function() ns.Order.Sort(list, false) end, "sorting hidden names")
        T.eq(ids(list), "3,2,1")
        T.eq(asked(calls), 0, "nothing asked of the game")
    end)
end)

T.test("lfg: sorting survives missing ages and levels", function()
    local ns = load()
    with(ns, {}, function()
        local function messy()
            local out = { listing("mine", { mine = true, solo = true }) }
            local ages = { 7, false, "x", 3, stub.Secret(1), 0 / 0, 12 }
            local levels = { 10, "y", false, 60, stub.Secret(5) }
            local classes = { "MAGE", false, "ROGUE", stub.Secret("MAGE") }
            for i = 1, 40 do
                local age = ages[i % #ages + 1]
                local level = levels[i % #levels + 1]
                out[#out + 1] = listing(i, { solo = true, age = age ~= false and age or nil,
                    level = level ~= false and level or nil, class = classes[i % #classes + 1] or nil,
                    name = (i % 3 == 0) and ("P" .. i) or nil, roles = (i % 4 == 0) and { healer = true } or nil })
            end
            return out
        end
        for _, key in ipairs(ns.Order.SOLO_SORTS) do
            DaylightUI:Set("GroupFinder", "soloSort", key)
            local list = messy()
            T.noerror(function() ns.Order.Sort(list, true) end, key)
            T.eq(#list, 41, key .. ": nothing lost")
            T.eq(list[1].id, "mine", key .. ": yours still first")
        end
        local list = messy()
        T.noerror(function() ns.Order.Sort(list, false) end, "groups")
        -- With ages: the known ones first, smallest first, the rest after.
        local seenMissing = false
        local last = -1
        for i = 2, #list do
            local a = list[i].age
            if type(a) == "number" and a == a then
                T.falsy(seenMissing, "a known age after a missing one")
                T.truthy(a >= last, "ages climb")
                last = a
            else
                seenMissing = true
            end
        end
        T.truthy(seenMissing, "some ages were missing")
    end)
end)

T.test("lfg: a Battle.net friend's character counts as a friend", function()
    local ns = load()
    local S = DaylightUI.Social.Data
    local was = S.Friends
    S.Friends = function()
        return {
            { inGame = true, char = "Kai Rook" },
            { inGame = true, char = "Far Away", realmName = "Other Realm" },
            { inGame = false, char = "Not Here" },
            { inGame = false, others = { { inGame = true, char = "Alt Char" } } },
        }
    end
    local ok, err = pcall(with, ns, {}, function()
        T.eq(ns.Order.Kind("Kai Rook"), "friend", "the character in focus")
        T.eq(ns.Order.Kind("kai rook"), "friend", "whatever the case")
        T.eq(ns.Order.Kind("Alt Char"), "friend", "a character on the friend's other game account")
        T.eq(ns.Order.Kind("Far Away-OtherRealm"), "friend", "a friend on another realm, named with it")
        T.isnil(ns.Order.Kind("Not Here"), "a character not in this game")
        T.isnil(ns.Order.Kind("Stranger"))
        local list = { listing(1, { name = "Stranger", age = 1 }), listing(2, { name = "Alt Char", age = 99 }) }
        T.eq(ids(ns.Order.Sort(list, false)), "2,1", "the friend's row first")
    end)
    S.Friends = was
    if not ok then error(err, 0) end
end)

T.test("lfg: opening the finder asks for the guild roster once, and not when marks are off or out of a guild", function()
    local ns = load()
    with(ns, {}, function(calls)
        ns.Order.Wake()
        ns.Order.Wake()
        T.eq(calls.roster, 1, "asked once")
    end)
    ns = load()
    DaylightUI:Set("GroupFinder", "marks", false)
    with(ns, {}, function(calls)
        ns.Order.Wake()
        T.eq(asked(calls), 0, "marks off: nothing asked, not even IsInGuild")
    end)
    ns = load()
    with(ns, { inGuild = false }, function(calls)
        ns.Order.Wake()
        T.eq(calls.roster, 0, "out of a guild: no roster asked")
    end)
end)
