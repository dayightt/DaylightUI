-- Retail's talents for the fake game (stub.Load({ game = "retail" })): a level 80
-- Frost Death Knight's tree as the client answered it, 206 nodes with 94 of them
-- hidden. Use TW.world(spec) as stub.Load's `before`; it plays the game's window
-- too (bookworld.lua: BW.Open(2)).
--
-- What retail does that Forever doesn't:
--   One tree holds the class, spec and hero talents. A node's cost says which pool
--   of points it takes from, and subTreeID which hero tree it belongs to.
--   The config in use is GetActiveConfigID's; GetCombatConfigIDForSpecGroup answers
--   another number.
--   activeRank follows a point as it is staged, and counts free ranks, which
--   ranksPurchased leaves out (the first class talent, a hero tree's first).
--   One learned talent above is enough to open the next (Forever needs them all).
--   Learned talents can be taken back. Taking one back leaves those that leaned on
--   it learned but broken (meetsEdgeRequirements false), unless clearEdges is set.
--   A choice talent and the hero tree are picked with SetSelection.
-- Guesses: the gates' numbers (8 and 20 points) and the capstone's level (81).
--
-- spec: ranks = { [nodeID] = n } over the saved ones, blank = nothing spent, level,
--   hero = false for none picked, left = { class, spec, hero }.
-- TW.Node(id) is a node, TW.Calls(kind) what was called.
local stub = require("stub")
local BW = require("bookworld")
local RW = require("retailworld")

local TW = {}

TW.CONFIG, TW.OTHER, TW.TREE = 6761397, 6761396, 750
TW.CLASS, TW.SPEC, TW.HERO33, TW.HERO32 = 2801, 2800, 2986, 2987
TW.DEATHBRINGER, TW.RIDER, TW.PICKER = 33, 32, 99821
TW.CAPSTONE, TW.CAPSTONE_LEVEL, TW.HERO_LEVEL = 110400, 81, 71
TW.COMMIT_DELAY = 5
TW.FREE = { [76081] = true, [95062] = true, [95066] = true }
TW.GATES = { { y = 3600, points = 8 }, { y = 5400, points = 20 } }

-- id, x, y, type, max, bought, flags, entry, hero tree, arrows to, name. A hidden
-- node has the first four only.
TW.NODES = [[
76033,13800,5400,0,2,1,0,96161,0,76108.76095,Icebreaker
76037,10800,4800,0,1,0,0,96165,0,76122,Howling Blades
76039,10800,4800,0
76040,13800,6600,0
76041,13800,5400,0
76042,11400,4200,0
76043,13200,4800,0
76044,3000,2400,0,1,1,8,96172,0,101708,Blinding Sleet
76045,3000,1800,0,1,1,8,96173,0,76044.76084.76052,Runic Attenuation
76046,4800,4200,0,1,1,8,96174,0,76058.76078,Anti-Magic Barrier
76048,4200,4200,0,1,0,8,96176,0,76078,Assimilation
76050,3600,6600,0,1,0,8,96178,0,,Unyielding Will
76051,3600,5400,0,1,1,8,96179,0,76079.76080,Insidious Chill
76052,3600,2400,0,2,2,8,96180,0,76068.76066.101708,Gloom Ward
76053,6000,6600,0,1,0,8,96181,0,,Vestigial Shell
76054,5400,6000,0,2,2,8,96182,0,102007.76053,Will of the Necropolis
76055,4800,5400,0,1,0,8,96183,0,76054.76080,Runic Protection
76056,6000,5400,0,1,1,8,96184,0,76054,Blood Draw
76057,6000,4200,0,1,0,8,96186,0,76058,Grip of the Dead
76058,5400,4800,0,1,1,8,96187,0,76056.76055,Unholy Endurance
76059,5400,2400,0,1,0,8,96188,0,76061,Control Undead
76060,6000,3000,0,1,0,9,96189,0,76076,Blood Bond
76061,5400,3000,0,1,1,8,96190,0,76076,Brittle
76064,3600,4200,2,1,1,9,136526,0,76078.76087,Asphyxiate
76065,4200,3600,0,1,1,8,96194,0,76064.76048.76046,Anti-Magic Zone
76066,3600,3000,0,1,1,8,96195,0,76065.76085.110030,Permafrost
76067,4200,1800,0,1,1,8,96196,0,76069.76074.76052,Improved Death Strike
76068,4200,3000,0,1,1,8,96197,0,76065,Veteran of the Third War
76069,4800,2400,0,2,2,8,96198,0,76075.76068.76061,Unholy Momentum
76071,4200,1200,0,1,1,8,96200,0,76067,Death Strike
76072,5400,1200,0,1,1,8,96201,0,76073,Raise Dead
76073,5400,1800,0,1,1,8,96202,0,76059.76069.110029,Cleaving Strikes
76074,4200,2400,2,1,0,9,0,0,76068,March of Darkness
76075,4800,3000,0,1,0,8,96204,0,76076.76065.110031,Death Pact
76076,5400,3600,0,1,1,8,96205,0,76057.76046,Unholy Bond
76078,4200,4800,0,1,1,8,96207,0,76055.76051,Blood Scent
76079,3000,6000,0,2,2,8,96208,0,76050.102008,Rune Mastery
76080,4200,6000,0,1,1,8,96209,0,102007.76050,Subduing Grasp
76081,3000,1200,0,1,0,8,96210,0,76045,Icebound Fortitude
76083,2400,3000,0,1,1,8,96212,0,76085,Coldthirst
76084,2400,2400,0,1,1,8,96213,0,101708.76083,Mind Freeze
76085,3000,3600,0,1,1,8,96214,0,76064.76086,Icy Talons
76086,2400,4200,0,1,0,8,96215,0,76087,Ice Prison
76087,3000,4800,0,1,1,8,96216,0,76088.76051,Suppression
76088,2400,5400,0,1,0,8,96217,0,76079,Osmosis
76091,10800,6000,0,1,1,0,96220,0,76123,Obliteration
76092,13800,4200,0,1,1,0,96221,0,76099.76109,Frigid Executioner
76093,14400,6600,0,1,0,0,96222,0,,Breath of Sindragosa
76094,13200,6600,0,1,1,0,96223,0,,Frostbane
76095,13200,6000,0,1,1,0,96224,0,76094,Shattering Blade
76096,12600,2400,0,1,1,0,96225,0,76102.76103.109258,Empower Rune Weapon
76098,12000,3600,0,1,0,0,96228,0,76121,Frostreaper
76099,13800,4800,0,1,1,0,96229,0,76105.76033,Everfrost
76100,10800,3600,0,1,0,0,96230,0,76037.76121,Inexorable Assault
76101,12000,5400,0,1,0,0,96231,0,101933,Smothering Offense
76102,13200,3000,0,2,0,0,96232,0,106791,Runic Command
76103,12000,3000,0,2,1,0,96233,0,76098,Runic Overflow
76105,13200,5400,0,1,1,0,96235,0,76095,Avalanche
76106,12600,4800,0,1,1,0,96236,0,76105.76101,Frostwyrm's Fury
76108,14400,6000,0,1,0,0,96238,0,76093,Hyperpyrexia
76109,14400,4800,0,1,1,0,96239,0,76033,Northwinds
76110,14400,3600,0,1,0,0,96240,0,76109.76092,Gathering Storm
76112,13800,3000,0,1,1,0,96242,0,106791.76110.76092,Biting Cold
76113,13800,2400,0,1,1,0,96243,0,76112.76102,Frostscythe
76114,13200,1800,0,1,1,0,96244,0,76113.76096,Howling Blast
76115,12600,1200,0,1,1,0,96245,0,76116.76114,Frost Strike
76116,12000,1800,0,1,1,0,96246,0,76117.76096,Obliterate
76117,11400,2400,0,1,1,0,96247,0,76118.76103,Killing Machine
76118,11400,3000,0,1,1,0,96248,0,76098.76121.76100,Arctic Assault
76121,11400,4200,0,1,1,0,96252,0,106790.76037,Murderous Efficiency
76122,11400,5400,0,2,2,0,96253,0,101933.76091,Bonegrinder
76123,10800,6600,0,1,1,0,96254,0,,Killing Streak
76124,13800,3600,0
76125,12600,6000,0
76126,13200,3000,0
76127,11400,6600,0
76128,11400,6000,0
76129,12600,4200,0
76130,12600,4800,0
76131,12000,6000,0
76132,13800,6000,0
76133,12000,6600,0
76135,11400,3600,0
76137,13200,3600,0
76138,12600,3600,0
76139,12000,5400,0
76140,12000,3000,0
76141,13800,4200,0
76142,12000,4200,0
76143,12000,4800,0
76144,11400,3000,0
76145,10800,3600,0
76146,13800,3000,0
76147,14400,3600,0
76148,13800,3600,0
76149,13800,6000,0
76150,13200,6000,0
76152,12000,6000,0
76155,11400,4200,0
76156,12000,4200,0
76160,10800,4800,0
76162,11400,3000,0
76166,13200,4200,0
76167,12000,3600,0
76168,12000,1800,0
76169,12600,1200,0
76170,13200,1800,0
76171,13200,2400,0
76172,12600,5400,0
76173,12000,2400,0
76174,14400,4800,0
76176,12600,4800,0
76178,12000,4800,0
76179,13200,3600,0
76181,14400,4800,0
76182,13800,6600,0
76184,13200,4800,0
76185,13800,2400,0
76186,12600,3000,0
76187,14400,3600,0
76189,12600,1200,0
76190,12000,1800,0
76191,13200,1800,0
76192,12000,3600,0
76193,11400,3600,0
76194,14400,4200,0
76196,12600,4200,0
76197,10800,3600,0
95032,7200,3000,0,1,0,9,117629,33,95068,Swift and Painful
95033,14700,2400,0
95034,7800,2400,0,1,1,8,117631,33,95057,Grim Reaper
95035,8400,2400,2,1,1,9,117632,33,95049,Pact of the Deathbringer
95036,7200,1800,0,1,1,9,117633,33,95061,Wave of Souls
95037,8400,4800,2,1,0,9,0,32,95063,Horsemen's Aid
95040,15300,3000,0
95041,8100,6600,0,1,0,8,117638,32,,Apocalypse Now
95042,7800,6000,2,1,0,9,0,32,95041,Fury of the Horsemen
95043,8400,1800,0,1,1,9,117640,33,95035,Bind in Darkness
95044,7200,6000,0,1,0,8,117641,32,95041,Hungering Thirst
95045,14700,3000,0
95046,15900,2400,0
95047,7200,5400,0,1,0,8,117644,32,95044,Whitemane's Famine
95048,15300,1800,0
95049,8400,3000,2,1,0,9,0,33,95068,Death's Messenger
95051,15600,1200,0
95053,15600,3600,0
95054,8400,6000,0,1,0,8,117651,32,95041,Mawsworn Menace
95055,15900,3000,0
95056,15900,1800,0
95057,7800,3000,2,1,1,9,117654,33,95068,Dark Talons
95058,7800,1800,0,1,1,9,117655,33,95034,Wither Away
95059,7800,5400,0,1,0,8,117656,32,95042,Nazgrim's Conquest
95060,7200,4800,2,1,0,9,0,32,95047,On a Paler Horse
95061,7200,2400,0,1,1,8,117658,33,95032,Soul Rupture
95062,8100,1200,0,1,0,8,117659,33,95058.95036.95043.109735,Reaper's Mark
95063,8400,5400,0,1,0,8,117660,32,95054,Trollbane's Icy Fury
95064,14700,1800,0
95065,15300,2400,0
95066,8100,4200,0,1,0,8,117663,32,95060.95067.95037.109741,Rider's Champion
95067,7800,4800,0,1,0,8,117664,32,95059,Mograine's Might
95068,8100,3600,0,1,1,8,117665,33,,Exterminate
99820,9300,600,0
99821,8400,600,3,1,1,9,123324,0,,
99822,7500,600,0
101708,3000,3000,0,1,0,8,125606,0,76085,Proliferating Chill
101882,13800,4200,0
101929,12600,3600,0,1,1,0,125874,0,101930.102009.101931,Pillar of Frost
101930,12600,4200,0,1,1,1,125875,0,76106,Enduring Strength
101931,12000,4200,0,1,1,0,125876,0,76101.106790.76106,Rage of the Frozen Champion
101932,12000,6600,0,1,1,0,125877,0,,The Long Winter
101933,12000,6000,0,1,1,0,125878,0,101932,Icy Death Torrent
102007,4800,6600,0,1,1,8,126015,0,,Death's Echo
102008,2400,6600,0,1,0,8,126016,0,,Null Magic
102009,13200,4200,0,1,1,0,126017,0,76105.76099.76106,Frozen Dominion
102242,13200,5400,0
102243,11400,5400,0
102244,13200,6000,0
102245,13200,6600,0
106790,11400,4800,0,1,1,0,131618,0,76101.76122,Cryogenic Chamber
106791,13200,3600,0,1,0,0,131619,0,76092,Icy Onslaught
108124,11400,6600,0
108126,11400,5400,0
108127,11400,6000,0
108129,12600,2400,0
108130,13800,5400,0
108131,11400,2400,0
108151,12600,5400,0
109258,12600,3000,0,1,1,1,133362,0,101929.106791.76098,Frostbound Will
109392,13200,4200,0
109458,12600,6600,0
109733,9000,3000,0,1,0,9,135991,33,95068,Echoing Fury
109734,9000,2400,0,1,0,9,135992,33,109733,Deathly Blows
109735,9000,1800,0,1,0,9,135993,33,109734,Frigid Resolve
109736,16500,3000,0
109737,16500,1800,0
109738,16500,2400,0
109739,9000,6000,0,1,0,8,135997,32,95041,Unholy Armaments
109740,9000,5400,0,1,0,8,135998,32,109739,Let Terror Reign
109741,9000,4800,0,1,0,8,135999,32,109740,Ride or Die!
110029,6000,2400,0,1,0,9,136523,0,76060.76061,Enfeeble
110030,3600,3600,0,1,0,8,136524,0,76064,Death Notes
110031,4800,3600,0,1,0,8,136525,0,76046,Death Defiance
110260,13800,3000,0
110353,12600,7350,0
110354,12600,7350,0
110400,12600,7350,1,4,0,264,136968,0,,Chosen of Frostbrood
]]

local function S() return TW.state end
local function record(kind, ...) table.insert(S().calls, { kind = kind, args = { n = select("#", ...), ... } }) end
function TW.Calls(kind)
    local out = {}
    for _, c in ipairs(S().calls) do if c.kind == kind then out[#out + 1] = c.args end end
    return out
end

local function parse()
    local list, byID = {}, {}
    for line in string.gmatch(TW.NODES, "[^\n]+") do
        local f = {}
        for v in string.gmatch(line .. ",", "([^,]*),") do f[#f + 1] = v end
        local n = { id = tonumber(f[1]), x = tonumber(f[2]), y = tonumber(f[3]), type = tonumber(f[4]), to = {}, from = {} }
        if f[5] then
            n.visible = true
            n.max, n.bought, n.flags = tonumber(f[5]), tonumber(f[6]), tonumber(f[7])
            local entry, sub = tonumber(f[8]), tonumber(f[9])
            n.sub = sub ~= 0 and sub or nil
            for id in string.gmatch(f[10], "%d+") do n.to[#n.to + 1] = tonumber(id) end
            n.name = f[11]
            -- Only the picked entry was saved; the others are made up beside it.
            local first = entry ~= 0 and entry or n.id + 400000
            if n.type == 3 then
                n.entries = { first, first + 1 }
                n.trees = { TW.DEATHBRINGER, TW.RIDER }
            elseif n.type == 2 then n.entries = { first, first + 700000 }
            elseif n.type == 1 then n.entries = { first, first + 700000, first + 800000 }
            else n.entries = { first } end
            if n.type >= 2 and n.bought > 0 then n.pick = first end
            n.currency = n.sub == TW.DEATHBRINGER and TW.HERO33 or n.sub == TW.RIDER and TW.HERO32
                or n.type ~= 3 and (n.x < 7000 and TW.CLASS or TW.SPEC) or nil
        end
        list[#list + 1], byID[n.id] = n, n
    end
    for _, n in ipairs(list) do
        for _, to in ipairs(n.to) do if byID[to] then table.insert(byID[to].from, n) end end
    end
    return list, byID
end

function TW.Node(id) return S().byID[id] end

local function activeTree()
    local n = TW.Node(TW.PICKER)
    for i, e in ipairs(n.entries) do if e == n.pick then return n.trees[i] end end
end
TW.ActiveTree = activeTree

local function free(n) return TW.FREE[n.id] and (not n.sub or n.sub == activeTree()) and S().level >= (n.sub and TW.HERO_LEVEL or 1) end
local function rankOf(n) return free(n) and n.max or n.bought or 0 end

local function spent(currency)
    local sum = 0
    for _, n in ipairs(S().nodes) do if n.currency == currency then sum = sum + n.bought end end
    return sum
end

local function conditions(n)
    local out = {}
    if n.currency == TW.CLASS or n.currency == TW.SPEC then
        for i, g in ipairs(TW.GATES) do if n.y >= g.y then out[#out + 1] = n.currency * 10 + i end end
    end
    if n.id == TW.CAPSTONE then out[#out + 1] = 1 end
    return out
end

local function condition(id)
    if id == 1 then
        local met = S().level >= TW.CAPSTONE_LEVEL
        return { condID = 1, isAlwaysMet = false, isGate = false, isMet = met, isSufficient = false, type = 0,
            playerLevel = TW.CAPSTONE_LEVEL, tooltipFormat = "Requires Level %d", tooltipText = "Requires Level " .. TW.CAPSTONE_LEVEL }
    end
    local currency, gate = math.floor(id / 10), TW.GATES[id % 10]
    local need = math.max(gate.points - spent(currency), 0)
    return { condID = id, isAlwaysMet = false, isGate = true, isMet = need == 0, isSufficient = false, type = 0,
        spentAmountRequired = need, traitCurrencyID = currency,
        tooltipFormat = "Spend %d more |4point:points; to unlock this row", tooltipText = "Spend " .. need .. " more points to unlock this row" }
end

local function available(n)
    if n.type == 3 then return S().level >= TW.HERO_LEVEL end
    if n.sub and S().level < TW.HERO_LEVEL then return false end
    for _, id in ipairs(conditions(n)) do if not condition(id).isMet then return false end end
    return true
end

local function edgesMet(n)
    local any = false
    for _, src in ipairs(n.from) do
        if src.visible then
            any = true
            if rankOf(src) >= src.max then return true end
        end
    end
    return not any
end

local function total(currency)
    return S().total[currency] or 0
end
local function left(currency) return total(currency) - spent(currency) end
TW.Left = left

local function broken(n) return n.visible and n.bought > 0 and n.type ~= 3 and (not n.sub or n.sub == activeTree()) and (not edgesMet(n) or not available(n)) end

-- The entry a tiered (capstone) node is on: the first holds one rank, the second
-- two, the third one.
local TIER = { 1, 2, 1 }
local function entryOf(n)
    if n.type >= 2 then return n.pick end
    if n.type == 1 then
        local r = n.bought
        for i, max in ipairs(TIER) do
            if r <= max then return n.entries[i] end
            r = r - max
        end
    end
    return n.entries[1]
end

local function nodeInfo(id)
    local n = TW.Node(id)
    if not (n and n.visible) then
        return { ID = id, posX = n and n.x or 0, posY = n and n.y or 0, type = n and n.type or 0, flags = 0, isVisible = false, isAvailable = false,
            entryIDs = {}, entryIDsWithCommittedRanks = {}, groupIDs = {}, visibleEdges = {}, conditionIDs = {}, ranksPurchased = 0,
            activeRank = 0, currentRank = 0, maxRanks = 0, totalMaxRanks = 0, meetsEdgeRequirements = false,
            canPurchaseRank = false, canRefundRank = false, isCascadeRepurchasable = false, ranksIncreased = 0 }
    end
    local rank, entry = rankOf(n), entryOf(n)
    local subActive
    if n.sub then subActive = n.sub == activeTree() end
    local edges = {}
    for _, to in ipairs(n.to) do
        edges[#edges + 1] = { targetNode = to, type = 2, visualStyle = 1, isActive = rank >= n.max }   -- SufficientForAvailability
    end
    local committed = {}
    if n.was > 0 or free(n) then committed[1] = n.wasPick or entry end
    return {
        ID = id, posX = n.x, posY = n.y, type = n.type, flags = n.flags, entryIDs = { unpack(n.entries) },
        entryIDsWithCommittedRanks = committed, groupIDs = {}, conditionIDs = conditions(n), visibleEdges = edges,
        ranksPurchased = n.bought, activeRank = rank, currentRank = rank, ranksIncreased = 0,
        maxRanks = n.max, totalMaxRanks = n.max, activeEntry = entry and { entryID = entry, rank = rank } or nil,
        canPurchaseRank = n.type ~= 3 and rank < n.max and available(n) and edgesMet(n) and subActive ~= false,
        canRefundRank = n.bought > 0 and n.type ~= 3, isAvailable = available(n), isVisible = true,
        meetsEdgeRequirements = edgesMet(n), isDisplayError = false, isCascadeRepurchasable = broken(n),
        subTreeID = n.sub, subTreeActive = subActive,
    }
end

local function ownerOf(entryID)
    for _, n in ipairs(S().nodes) do
        for i, e in ipairs(n.entries or {}) do if e == entryID then return n, i end end
    end
end
TW.OwnerOf = ownerOf

local function changed(n)
    stub.FireEvent("TRAIT_NODE_CHANGED", n.id)
    stub.FireEvent("TRAIT_TREE_CURRENCY_INFO_UPDATED", TW.TREE)
end

local loadoutCalls
local function mine(configID) return configID == TW.CONFIG and not S().committing end

local function dropBroken()
    local again = true
    while again do
        again = false
        for _, n in ipairs(S().nodes) do
            if broken(n) and not edgesMet(n) then n.bought, n.pick, again = 0, nil, true; changed(n) end
        end
    end
end

local function purchase(configID, id)
    record("PurchaseRank", configID, id)
    local n = TW.Node(id)
    if not mine(configID) or not n or n.type >= 2 or not nodeInfo(id).canPurchaseRank or left(n.currency) < 1 then return false end
    n.bought = n.bought + 1
    changed(n)
    return true
end

local function refund(configID, id, clear)
    record("RefundRank", configID, id, clear)
    local n = TW.Node(id)
    if not mine(configID) or not n or not nodeInfo(id).canRefundRank then return false end
    n.bought = n.bought - 1
    if n.type == 2 then n.pick = nil end
    changed(n)
    if clear then dropBroken() end
    return true
end

local function select_(configID, id, entryID, clear)
    record("SetSelection", configID, id, entryID, clear)
    local n = TW.Node(id)
    if not mine(configID) or not n or n.type < 2 then return false end
    if entryID == nil then
        if n.type == 3 or n.bought < 1 then return false end
        n.bought, n.pick = 0, nil
    else
        local has = false
        for _, e in ipairs(n.entries) do has = has or e == entryID end
        if not has or not available(n) then return false end
        if n.bought < 1 and n.type == 2 and (left(n.currency) < 1 or not nodeInfo(id).canPurchaseRank) then return false end
        n.bought, n.pick = 1, entryID
    end
    changed(n)
    if n.type == 3 then stub.FireEvent("TRAIT_SUB_TREE_CHANGED", activeTree()) end
    if clear then dropBroken() end
    return true
end

local function staged()
    local buys, backs, swaps = {}, {}, {}
    for _, n in ipairs(S().nodes) do
        if n.visible then
            if n.bought > n.was then buys[#buys + 1] = n.id
            elseif n.bought < n.was then backs[#backs + 1] = n.id
            elseif n.pick ~= n.wasPick then swaps[#swaps + 1] = n.id end
        end
    end
    return buys, backs, swaps
end
local function hasStaged()
    local a, b, c = staged()
    return #a + #b + #c > 0
end

local function keep() for _, n in ipairs(S().nodes) do n.was, n.wasPick = n.bought, n.pick end end
TW.Keep = keep

local function rollback(configID)
    record("RollbackConfig", configID)
    if not mine(configID) then return false end
    for _, n in ipairs(S().nodes) do
        if n.visible and (n.bought ~= n.was or n.pick ~= n.wasPick) then
            n.bought, n.pick = n.was, n.wasPick
            stub.FireEvent("TRAIT_NODE_CHANGED", n.id)
        end
    end
    stub.FireEvent("TRAIT_TREE_CURRENCY_INFO_UPDATED", TW.TREE)
    return true
end

-- Every point has to be spent before the game takes the changes, hero points too.
local function canChange()
    if stub.combat then return false, false, "You can't do that while in combat." end
    if S().cantChange then return false, false, S().cantChange end
    local heroLeft = activeTree() == TW.RIDER and left(TW.HERO32) or activeTree() and left(TW.HERO33) or 0
    if S().mustSpend and left(TW.CLASS) + left(TW.SPEC) + heroLeft > 0 then
        return false, false, "You must spend all available talent points to apply changes"
    end
    return true, true, nil
end

-- A five second cast; moving cuts it short with CONFIG_COMMIT_FAILED (state.interrupt).
local function commit(savedID)
    record("CommitConfig", savedID)
    if S().committing or not hasStaged() or not canChange() then return false end
    for _, n in ipairs(S().nodes) do if broken(n) then return false end end
    S().committing = true
    local function answer()
        S().committing = nil
        if S().interrupt then stub.FireEvent("CONFIG_COMMIT_FAILED", TW.CONFIG) return end
        keep()
        stub.FireEvent("SPELLS_CHANGED")
        if savedID then stub.FireEvent("TRAIT_CONFIG_UPDATED", savedID) end   -- the loadout first
        stub.FireEvent("TRAIT_CONFIG_UPDATED", TW.CONFIG)
    end
    if S().instant then answer() else C_Timer.After(TW.COMMIT_DELAY, answer) end
    return true
end

-- Saved loadouts (spec.loadouts = { { name, ranks = { [nodeID] = n }, shared } }, ids from
-- TW.SAVED up). LoadConfig stages one and starts the cast by itself when the game allows
-- it: 1 nothing to change, 2 under way, 3 staged only, 0 refused. A new loadout holds the
-- talents in use, and the game says TRAIT_CONFIG_CREATED a moment later.
-- state.starter: "off" (there, not in use) or "on". Dropping it drops what's staged.
TW.SAVED, TW.STARTER, TW.MAX = 7000001, -2, 10

local function snapshot()
    local out = {}
    for _, n in ipairs(S().nodes) do if n.bought > 0 then out[n.id] = { n.bought, n.pick } end end
    return out
end

function TW.Loadout(name, talents, shared)
    local id = TW.SAVED + #S().order
    while S().loadouts[id] do id = id + 1 end
    S().order[#S().order + 1] = id
    S().loadouts[id] = { name = name, talents = talents or snapshot(), shared = shared }
    return id
end

loadoutCalls = function()
    local function mark(kind, fn)
        return function(...) record(kind, ...) return fn(...) end
    end
    local function made(id)
        C_Timer.After(0, function() stub.FireEvent("TRAIT_CONFIG_CREATED", { ID = id, type = 1, name = S().loadouts[id].name }) end)
        return true
    end
    return {
        GetConfigIDsBySpecID = function() local out = {} for i, id in ipairs(S().order) do out[i] = id end return out end,
        GetLastSelectedSavedConfigID = function() return S().last end,
        UpdateLastSelectedSavedConfigID = mark("UpdateLastSelectedSavedConfigID", function(_, id)
            S().last = id
            stub.FireEvent("SELECTED_LOADOUT_CHANGED")
        end),
        GetHasStarterBuild = function() return S().starter ~= nil end,
        GetStarterBuildActive = function() return S().starter == "on" end,
        GetNextStarterBuildPurchase = function() if S().starter == "on" then return S().nextStarter end end,
        SetStarterBuildActive = mark("SetStarterBuildActive", function(on)
            S().starter = on and "on" or "off"
            if not on then rollback(TW.CONFIG) end
            return 1
        end),
        CanCreateNewConfig = function() return #S().order < TW.MAX end,
        IsConfigPopulated = function() return true end,
        HasUnspentTalentPoints = function() return left(TW.CLASS) + left(TW.SPEC) > 0 end,
        HasUnspentHeroTalentPoints = function() return left(TW.HERO33) > 0 end,
        RequestNewConfig = mark("RequestNewConfig", function(name)
            if #S().order >= TW.MAX then return false end
            return made(TW.Loadout(name))
        end),
        ImportLoadout = mark("ImportLoadout", function(_, entries, name)
            local talents = {}
            for _, e in ipairs(entries) do
                if e.ranksPurchased > 0 then
                    local t = talents[e.nodeID] or { 0 }
                    local type = TW.Node(e.nodeID).type
                    talents[e.nodeID] = { t[1] + e.ranksPurchased, type >= 2 and e.selectionEntryID or nil }
                end
            end
            return made(TW.Loadout(name, talents)), ""
        end),
        RenameConfig = mark("RenameConfig", function(id, name) S().loadouts[id].name = name; stub.FireEvent("TRAIT_CONFIG_LIST_UPDATED") return true end),
        SetUsesSharedActionBars = mark("SetUsesSharedActionBars", function(id, on) S().loadouts[id].shared = on end),
        DeleteConfig = mark("DeleteConfig", function(id)
            for i, have in ipairs(S().order) do if have == id then table.remove(S().order, i) end end
            S().loadouts[id] = nil
            stub.FireEvent("TRAIT_CONFIG_DELETED", id)
            return true
        end),
        LoadConfig = mark("LoadConfig", function(id, auto)
            if S().committing or stub.combat then return 0, "You can't do that right now.", {} end
            if S().loadError then return 0, S().loadError, {} end
            for _, n in ipairs(S().nodes) do
                local t = S().loadouts[id].talents[n.id]
                n.bought, n.pick = t and t[1] or 0, t and t[2] or nil
            end
            stub.FireEvent("TRAIT_TREE_CURRENCY_INFO_UPDATED", TW.TREE)
            if not hasStaged() then return 1, nil, {} end
            if not auto or not canChange() then return 3, nil, {} end
            commit(id)
            return 2, nil, {}
        end),
    }
end

TW.SPECS = {
    { id = 250, name = "Blood", desc = "Guards itself with blood.", icon = 1, role = "TANK" },
    { id = 251, name = "Frost", desc = "Channels the cold.", icon = 2, role = "DAMAGER" },
    { id = 252, name = "Unholy", desc = "Raises the dead.", icon = 3, role = "DAMAGER" },
}
TW.SPEC_CAST = 200749
TW.PVP_LEVEL = { 20, 30, 40 }
TW.PVP = {
    [801] = { name = "Bitter Chill" }, [802] = { name = "Delirium" }, [803] = { name = "Shroud of Winter", unmet = "Needs Frost Fever." },
    [804] = { name = "Strangulate" }, [805] = { name = "Dark Simulacrum", level = 85 },
}

TW.SUBTREES = {
    [33] = { name = "Deathbringer", desc = "Become the emissary of death.", icon = "talents-heroclass-deathknight-deathbringer", currency = TW.HERO33, x = 8100, y = 1200 },
    [32] = { name = "Rider of the Apocalypse", desc = "Call upon the Horsemen for aid.", icon = "talents-heroclass-deathknight-rideroftheapocalypse", currency = TW.HERO32, x = 8100, y = 4200 },
}

local function install()
    local CT = {
        GetActiveConfigID = function() return TW.CONFIG end,
        CanEditTalents = function() return S().cantEdit == nil, S().cantEdit or "" end,
        CanChangeTalents = canChange,
        CommitConfig = commit,
        GetHeroTalentSpecsForClassSpec = function() return { 33, 32 }, TW.HERO_LEVEL end,
        GetActiveHeroTalentSpec = activeTree,
    }
    for k, fn in pairs(loadoutCalls()) do CT[k] = fn end
    _G.C_ClassTalents = CT
    -- SharedXML's UnitUtil.lua.
    _G.PlayerUtil = { GetCurrentSpecID = function() return S().spec or 251 end, GetSpecName = function() return "Frost" end }
    -- The specs (state.specs) and PvP talents. SetSpecialization starts a cast; the spec
    -- changes when it ends, or not at all when it's cut short (state.interrupt).
    local SI = C_SpecializationInfo
    SI.CanPlayerUseTalentSpecUI = function() return S().noSpecs == nil, S().noSpecs or "" end
    SI.GetSpecializationInfo = function(i)
        local s = TW.SPECS[i]
        if s then return s.id, s.name, s.desc, s.icon, s.role, 1, 0, nil, 0, true end
    end
    SI.GetSpellsDisplay = function(id) return { id + 1000, id + 1001, id + 1002, id + 1003, id + 1004, id + 1005 } end
    _G.IsSpecializationActivateSpell = function(id) return id == TW.SPEC_CAST end
    SI.SetSpecialization = function(i)
        record("SetSpecialization", i)
        if stub.combat then return false end
        C_Timer.After(5, function()
            if S().interrupt then stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "cast", TW.SPEC_CAST) return end
            require("retailworld").SetSpec(i)
        end)
        return true
    end
    SI.GetPvpTalentSlotInfo = function(i)
        local open = S().level >= TW.PVP_LEVEL[i]
        return { enabled = open, level = TW.PVP_LEVEL[i], selectedTalentID = S().pvp[i], availableTalentIDs = { 805, 801, 802, 803, 804 } }
    end
    SI.GetPvpTalentSlotUnlockLevel = function(i) return TW.PVP_LEVEL[i] end
    SI.GetPvpTalentInfo = function(id)
        local t = TW.PVP[id]
        return t and { talentID = id, name = t.name, icon = 1000 + id, spellID = id, unlocked = S().level >= (t.level or 0),
            selected = tContains(S().pvp, id) or false, dependenciesUnmet = t.unmet ~= nil, dependenciesUnmetReason = t.unmet }
    end
    SI.GetPvpTalentUnlockLevel = function(id) return TW.PVP[id].level or 0 end
    SI.GetAllSelectedPvpTalentIDs = function()
        local out = {}
        for i = 1, 3 do out[#out + 1] = S().pvp[i] end
        return out
    end
    SI.IsPvpTalentLocked = function(id) return S().newPvp == id end
    SI.SetPvpTalentLocked = function(id, on) if not on and S().newPvp == id then S().newPvp = nil end end
    _G.LearnPvpTalent = function(id, i)
        record("LearnPvpTalent", id, i)
        C_Timer.After(1, function()
            if S().interrupt then return end
            for k = 1, 3 do if S().pvp[k] == id then S().pvp[k] = nil end end
            S().pvp[i] = id
            stub.FireEvent("PLAYER_PVP_TALENT_UPDATE")
        end)
    end
    _G.PickupPvpTalent = function(id) record("PickupPvpTalent", id) end
    _G.GetPvpTalentLink = function(id) return "|cff71d5ff|Hpvptal:" .. id .. "|h[" .. TW.PVP[id].name .. "]|h|r" end
    _G.C_PvP = _G.C_PvP or {}
    C_PvP.IsWarModeDesired = function() return S().war == true end
    C_PvP.ToggleWarMode = function() error("ToggleWarMode is the game's own to call") end
    C_SpecializationInfo.GetCombatConfigIDForSpecGroup = function(g) return g == 1 and TW.OTHER or nil end
    _G.C_Traits = {
        GetConfigInfo = function(id)
            if id == TW.OTHER then return { ID = id, name = "Combat", treeIDs = {}, type = 0, usesSharedActionBars = false } end
            local l = S().loadouts and S().loadouts[id]
            if l then return { ID = id, name = l.name, treeIDs = { TW.TREE }, type = 1, usesSharedActionBars = l.shared or false } end
            if id == TW.CONFIG then return { ID = id, name = "Frost", treeIDs = { TW.TREE }, type = 1, usesSharedActionBars = false } end
        end,
        GetTreeNodes = function(treeID)
            local ids = {}
            for i, n in ipairs(treeID == TW.TREE and S().nodes or {}) do ids[i] = n.id end
            return ids
        end,
        GetNodeInfo = function(_, id) return nodeInfo(id) end,
        GetNodeCost = function(_, id)
            local n = TW.Node(id)
            return n and n.currency and { { ID = n.currency, amount = 1 } } or {}
        end,
        GetEntryInfo = function(_, entryID)
            local n, i = ownerOf(entryID)
            if not n then return nil end
            return { definitionID = n.type ~= 3 and entryID + 1000000 or nil, subTreeID = n.trees and n.trees[i], type = n.type == 0 and 2 or 1,
                maxRanks = n.type == 1 and TIER[i] or n.max, isAvailable = true, isDisplayError = false, conditionIDs = {} }
        end,
        GetDefinitionInfo = function(id) return ownerOf(id - 1000000) and { spellID = TW.SpellOf(id - 1000000) } or nil end,
        GetConditionInfo = function(_, id) return condition(id) end,
        GetGroupDisplayInfoByTreeID = function() return {} end,
        GetTreeInfo = function(_, id) return { ID = id, buttonSize = 40, cannotRefund = false, gates = {} } end,
        GetSubTreeInfo = function(_, id)
            local t = TW.SUBTREES[id]
            return { ID = id, name = t.name, description = t.desc, iconElementID = t.icon, traitCurrencyID = t.currency,
                isActive = activeTree() == id, subTreeSelectionNodeIDs = { TW.PICKER }, posX = t.x, posY = t.y }
        end,
        GetTreeCurrencyInfo = function()
            local out = {}
            for i, id in ipairs({ TW.CLASS, TW.SPEC, TW.HERO33, TW.HERO32, 2988 }) do
                out[i] = { traitCurrencyID = id, quantity = left(id), maxQuantity = total(id), spent = spent(id), spentInTree = spent(id) }
            end
            return out
        end,
        GetTraitDescription = function(entryID, rank) return string.format("Entry %d, rank %d.", entryID, rank) end,
        PurchaseRank = purchase, RefundRank = refund, SetSelection = select_, RollbackConfig = rollback,
        ConfigHasStagedChanges = function() return hasStaged() end,
        GetLoadoutSerializationVersion = function() return 2 end,
        GetTreeHash = function() return S().hash or { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 } end,
        GetStagedChanges = function() if hasStaged() then return staged() end end,
        ResetTreeByCurrency = function(configID, treeID, currency)
            record("ResetTreeByCurrency", configID, treeID, currency)
            if not mine(configID) then return false end
            for _, n in ipairs(S().nodes) do if n.currency == currency and n.bought > 0 then n.bought, n.pick = 0, nil; changed(n) end end
            return true
        end,
    }
    C_TooltipInfo.GetTraitEntry = function(entryID, rank)
        if not ownerOf(entryID) then return nil end
        return { type = 0, lines = { { leftText = string.format("Entry %d, rank %d.", entryID, rank), leftColor = { r = 1, g = 0.82, b = 0 } } } }
    end
    for _, n in ipairs(S().nodes) do
        for i, e in ipairs(n.type ~= 3 and n.entries or {}) do
            stub.spells[TW.SpellOf(e)] = { name = i == 1 and n.name or (n.name .. " " .. i), icon = 200000 + n.id % 1000 + i, talent = true }
        end
    end
end

function TW.SpellOf(entryID) return entryID + 5000000 end

function TW.world(spec)
    spec = spec or {}
    return function()
        BW.world(spec.book or {})()
        RW.Player({ class = "DEATHKNIGHT", spec = 2 })
        local list, byID = parse()
        TW.state = { calls = {}, nodes = list, byID = byID, level = spec.level or 80, total = {} }
        stub.units.player.level = S().level
        for _, n in ipairs(list) do
            n.bought = n.bought or 0
            if n.visible and spec.blank then n.bought, n.pick = 0, nil end
        end
        if spec.hero == false or S().level < TW.HERO_LEVEL then
            for _, n in ipairs(list) do if n.sub or n.type == 3 then n.bought, n.pick = 0, nil end end
        end
        for id, r in pairs(spec.ranks or {}) do byID[id].bought = r end
        local more = spec.left or { 0, 0, 2 }
        S().total = { [TW.CLASS] = spent(TW.CLASS) + more[1], [TW.SPEC] = spent(TW.SPEC) + more[2],
            [TW.HERO33] = S().level >= TW.HERO_LEVEL and spent(TW.HERO33) + more[3] or 0,
            [TW.HERO32] = S().level >= TW.HERO_LEVEL and 10 or 0, [2988] = 10 }
        keep()
        install()
        S().loadouts, S().order, S().starter, S().nextStarter = {}, {}, spec.starter, spec.nextStarter
        for _, l in ipairs(spec.loadouts or {}) do
            local talents = snapshot()
            for id, r in pairs(l.ranks or {}) do talents[id] = r > 0 and { r } or nil end
            TW.Loadout(l.name, talents, l.shared)
        end
        S().last = spec.last
        S().pvp = spec.pvp or { 801, 802 }
        if spec.before then spec.before() end
    end
end

return TW
