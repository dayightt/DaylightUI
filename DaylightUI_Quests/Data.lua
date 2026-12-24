-- Reads the game into a plain snapshot for the tracker: watched quests grouped by
-- zone (the quest log's headers), their objectives, items and timers, and tracked
-- achievements. No frames here. Every call is checked, so a missing API hides that
-- part instead of erroring.

local _, ns = ...

local Data = {}
ns.Data = Data

local L = DaylightUI.L
Data.READY = L["Ready to turn in"]   -- turn-in line when the game gives none
Data.AUTO = L["Click to complete"]
Data.OTHER = L["Other"]              -- quests the log lists under no header
Data.LOG_MAX = 25                 -- fallback when the game doesn't say
-- The client's pop-up list (the game's AutoQuestPopUpTracker): a quest started by
-- an item, or accepted by itself, waits there for a click.
Data.POPUP_OFFER = L["Quest discovered · Click to view"]
Data.POPUP_COMPLETE = L["Quest complete · Click to complete"]

local function pick(ok, ...) if ok then return ... end end
-- Calls fn if it exists. Does nothing (no error) if it doesn't or if it fails.
local function call(fn, ...)
    if type(fn) == "function" then return pick(pcall(fn, ...)) end
end
local function api(t, name) return type(t) == "table" and t[name] or nil end

-- "5/8 Murloc Fin" or "Murloc Fin: 5/8" -> "Murloc Fin", true. Anything else
-- comes back unchanged, false.
function Data.SplitObjective(text)
    if type(text) ~= "string" then return "", false end
    local rest = text:match("^%s*%d+%s*/%s*%d+%s+(.+)$")
    if rest then return rest, true end
    rest = text:match("^(.-):?%s*%d+%s*/%s*%d+%s*$")
    if rest and rest ~= "" then return rest, true end
    return text, false
end

function Data.Objectives(questID)
    local list = call(api(C_QuestLog, "GetQuestObjectives"), questID)
    local out = {}
    if type(list) ~= "table" then return out end
    for i, o in ipairs(list) do
        if type(o) == "table" then
            local text = type(o.text) == "string" and o.text or ""
            local obj = { index = i, done = o.finished == true, type = o.type }
            if o.type == "progressbar" then
                local pct = call(GetQuestProgressBarPercent, questID)
                obj.kind = "bar"
                obj.pct = type(pct) == "number" and math.floor(pct + 0.5) or 0
                obj.text = (text:gsub(":?%s*%d+%%%s*$", ""))
            else
                local label, counted = Data.SplitObjective(text)
                obj.text = label
                if counted and type(o.numRequired) == "number" and o.numRequired > 0 then
                    obj.kind, obj.have, obj.need = "count", o.numFulfilled or 0, o.numRequired
                else
                    obj.kind = "text"
                end
            end
            if obj.text ~= "" or obj.kind == "bar" then out[#out + 1] = obj end
        end
    end
    return out
end

-- questID -> its quest log header, and each header's position in the log. Also
-- questID -> its log index and log info, read once here so Data.Quest doesn't
-- have to look them up again.
function Data.Headers()
    local of, rank, indexOf, infoOf = {}, {}, {}, {}
    local n = call(api(C_QuestLog, "GetNumQuestLogEntries"))
    local header
    for i = 1, (type(n) == "number" and n or 0) do
        local info = call(api(C_QuestLog, "GetInfo"), i)
        if type(info) == "table" then
            if info.isHeader then
                header = info.title
                if type(header) == "string" and not rank[header] then rank[header] = i end
            elseif type(info.questID) == "number" then
                of[info.questID] = header
                if not indexOf[info.questID] then indexOf[info.questID], infoOf[info.questID] = i, info end
            end
        end
    end
    return of, rank, indexOf, infoOf
end

-- Each log header's place in the tracker, kept for the session. The log's own
-- order isn't steady: opening the world map refilters it for the map's zone and
-- headers can trade places, which made the tracker's zones jump around. A header
-- keeps the place it got when first seen; a new one slots in after the header
-- the log lists before it. Headers gone from the log give their place up.
Data.seats = {}
function Data.Seats(rank)
    local seats, names = Data.seats, {}
    for name in pairs(seats) do if not rank[name] then seats[name] = nil end end
    for name in pairs(rank) do names[#names + 1] = name end
    table.sort(names, function(a, b) return rank[a] < rank[b] end)
    local lo = 0
    for _, name in ipairs(names) do
        if not seats[name] then
            local hi
            for _, n in pairs(seats) do if n > lo and (not hi or n < hi) then hi = n end end
            seats[name] = hi and (lo + hi) / 2 or lo + 1
        end
        lo = seats[name]
    end
    return seats
end

-- A watched quest the log walk didn't place under a header (a collapsed header can
-- leave its quests out), so ask for its header directly.
function Data.HeaderFor(questID)
    local i = call(api(C_QuestLog, "GetHeaderIndexForQuest"), questID)
    local info = type(i) == "number" and call(api(C_QuestLog, "GetInfo"), i)
    return type(info) == "table" and type(info.title) == "string" and info.title or nil
end

function Data.Timers()
    local out = {}
    local list = call(api(C_QuestLog, "GetQuestTimers"))
    if type(list) ~= "table" then return out end
    for _, t in ipairs(list) do
        if type(t) == "table" and type(t.questID) == "number" and type(t.questTimer) == "number" then
            out[t.questID] = t.questTimer
        end
    end
    return out
end

-- Seconds left on a quest, or nil if it isn't timed. Uses the timer list, else
-- what the game's own tracker checks (total, elapsed, elapsed < total).
function Data.TimeLeft(questID, timers)
    if timers and timers[questID] then return timers[questID] end
    local total, elapsed = call(api(C_QuestLog, "GetTimeAllowed"), questID)
    if type(total) == "number" and type(elapsed) == "number" and elapsed < total then
        return total - elapsed
    end
end

-- A quest's type as the game's own log tags it: elite | dungeon | raid | pvp, or
-- nil. The core reads it, since the NPC window tags quests the same way.
Data.TAGS = DaylightUI.Npc.Data.TAGS
function Data.Tag(questID) return DaylightUI.Npc.Data.Tag(questID) end

-- How many party members are on this quest, the game's own count
-- (QuestUtils_GetNumPartyMembersOnQuest, the log's "[2]"). In a raid, only the
-- player's subgroup.
function Data.PartyOn(questID)
    local members = call(GetNumSubgroupMembers)
    local n = 0
    for i = 1, type(members) == "number" and members or 0 do
        if call(api(C_QuestLog, "IsUnitOnQuest"), "party" .. i, questID) == true then n = n + 1 end
    end
    return n
end

-- index, info: the quest's log index and log info if the caller already read them.
-- focus: the priority quest's id, same idea. Anything missing is looked up here.
function Data.Quest(questID, timers, zone, index, info, focus)
    local QL = C_QuestLog
    if type(index) ~= "number" or type(info) ~= "table" then
        index = call(api(QL, "GetLogIndexForQuestID"), questID)
        if type(index) ~= "number" then return nil end
        info = call(api(QL, "GetInfo"), index)
    end
    if type(info) ~= "table" then return nil end
    local title = type(info.title) == "string" and info.title or call(api(QL, "GetTitleForQuestID"), questID)
    local q = { id = questID, logIndex = index, level = info.level, zone = zone,
                title = type(title) == "string" and title or "?" }
    q.diff = DaylightUI.Npc.Data.QuestColor(questID, info.level)
    q.tag = Data.Tag(questID)
    q.party = Data.PartyOn(questID)
    -- Voiced by Spoken: a Play button on its title (Voice.lua).
    q.voice = ns.Voice ~= nil and ns.Voice.Has(questID) or nil
    if call(api(QL, "IsFailed"), questID) then
        q.state = "failed"
    elseif call(api(QL, "IsComplete"), questID) or call(api(QL, "ReadyForTurnIn"), questID) then
        q.state = "ready"
    else
        q.state = "active"
    end
    -- Room other addons keep on its title (DaylightUI.API's AddQuestSlot).
    local R = DaylightUI.APIReport
    q.slots = type(R) == "table" and R.QuestSlots and R.QuestSlots(q) or nil
    q.auto = q.state == "ready" and info.isAutoComplete == true
    if q.state == "ready" then
        local text = call(GetQuestLogCompletionText, index)
        q.turnIn = q.auto and Data.AUTO or ((type(text) == "string" and text ~= "") and text or Data.READY)
    end
    q.objs = Data.Objectives(questID)
    -- The gold it still asks for, as the game's tracker shows it: only while you
    -- carry less (Data.Snapshot says to follow your money while any quest asks).
    q.money = call(api(QL, "GetRequiredMoney"), questID)
    if type(q.money) ~= "number" then q.money = 0 end
    if q.state == "active" and q.money > 0 then
        local have = call(GetMoney)
        if type(have) == "number" and have < q.money then
            q.objs[#q.objs + 1] = { index = "money", kind = "text", done = false,
                                    text = DaylightUI.MoneyString(have) .. " / " .. DaylightUI.MoneyString(q.money) }
        end
    end
    -- A ready quest's item goes, unless the game says it's still needed then.
    local link, icon, charges, whenReady = call(GetQuestLogSpecialItemInfo, index)
    if type(link) == "string" and (q.state ~= "ready" or whenReady == true) then
        q.item = { link = link, icon = icon, charges = charges }
    end
    q.timer = Data.TimeLeft(questID, timers)
    if focus == nil then focus = call(api(C_SuperTrack, "GetSuperTrackedQuestID")) end
    q.focus = focus == questID
    -- The game's tracker leads the priority quest through another zone first with a line.
    if q.focus and q.state ~= "failed" then
        local way = call(api(QL, "GetNextWaypointText"), questID)
        if type(way) == "string" and way ~= "" then
            local fmt = q.state == "active" and WAYPOINT_OBJECTIVE_FORMAT_OPTIONAL
            q.waypoint = type(fmt) == "string" and fmt:format(way) or way
        end
    end
    return q
end

function Data.Achievements()
    local out = {}
    local kinds = type(Enum) == "table" and Enum.ContentTrackingType
    local ids = kinds and kinds.Achievement and call(api(C_ContentTracking, "GetTrackedIDs"), kinds.Achievement)
    if type(ids) ~= "table" then return out end
    for _, id in ipairs(ids) do
        local _, name, _, completed = call(GetAchievementInfo, id)
        if type(name) == "string" then
            local a = { id = id, title = name, done = completed == true, objs = {} }
            local n = call(GetAchievementNumCriteria, id)
            for i = 1, (type(n) == "number" and n or 0) do
                local text, _, got, have, need = call(GetAchievementCriteriaInfo, id, i)
                if type(text) == "string" and text ~= "" and not got then
                    local o = { index = i, text = text, done = false, kind = "text" }
                    if type(need) == "number" and need > 1 then o.kind, o.have, o.need = "count", have or 0, need end
                    a.objs[#a.objs + 1] = o
                end
            end
            out[#out + 1] = a
        end
    end
    return out
end

-- Quests to show: the watch list, or (filter "log") every quest in log order
-- without adding watches.
local function questIDs(filter, indexOf)
    local out = {}
    if filter == "log" then
        for id in pairs(indexOf) do out[#out + 1] = id end
        table.sort(out, function(a, b) return indexOf[a] < indexOf[b] end)
        return out
    end
    local n = call(api(C_QuestLog, "GetNumQuestWatches"))
    for i = 1, (type(n) == "number" and n or 0) do
        local id = call(api(C_QuestLog, "GetQuestIDForQuestWatchIndex"), i)
        if type(id) == "number" then out[#out + 1] = id end
    end
    return out
end

-- Where the player is, using the quest log's own name for it. Inside a dungeon the
-- zone text can differ from the log header (The Stockade, for one), so use the
-- instance or map name, whichever the log uses. has(name) says whether the log
-- has a header by that name.
function Data.Here(has)
    local real = call(GetRealZoneText)
    if type(real) ~= "string" or has(real) or not call(IsInInstance) then return real end
    local inst = call(GetInstanceInfo)
    if type(inst) == "string" and has(inst) then return inst end
    local M = C_Map
    local mapID = call(api(M, "GetBestMapForUnit"), "player")
    local info = mapID and call(api(M, "GetMapInfo"), mapID)
    if type(info) == "table" and type(info.name) == "string" and has(info.name) then return info.name end
    return real
end

-- The player's map and spot on it: map, x, y (0-1), or nil inside an instance or
-- under restrictions. The game's map position is a new table on every read, and
-- the arrow and marker ask every frame, so it's read again only when the plain
-- world position (UnitPosition, no table) or the map changed. Once a second it's
-- read anyway: if the map spot moved while the world position didn't, the world
-- position can't be trusted here and every call reads the map from then on.
Data.SPOT_CHECK = 1
local spot = { trust = true, check = 0 }
local function secret(v) return DaylightUI.IsSecret(v) end
local function plainNumber(v) return type(v) == "number" and not secret(v) end

local function readSpot(map)
    local pos = call(api(C_Map, "GetPlayerMapPosition"), map, "player")
    if type(pos) ~= "table" then return nil end
    local x, y = pos.x, pos.y
    if type(pos.GetXY) == "function" then x, y = pos:GetXY() end
    if not (plainNumber(x) and plainNumber(y)) then return nil end
    return x, y
end

function Data.PlayerSpot()
    local map = call(api(C_Map, "GetBestMapForUnit"), "player")
    if not plainNumber(map) then return nil end
    local wx, wy
    if spot.trust then
        local a, b = call(_G.UnitPosition, "player")
        if plainNumber(a) and plainNumber(b) then wx, wy = a, b end
    end
    local now = GetTime()
    local still = wx ~= nil and spot.map == map and spot.wx == wx and spot.wy == wy
    if still and now < spot.check then
        if spot.x then return map, spot.x, spot.y end
        return nil
    end
    local x, y = readSpot(map)
    if still and (x ~= spot.x or y ~= spot.y) then spot.trust = false end
    spot.map, spot.wx, spot.wy, spot.x, spot.y, spot.check = map, wx, wy, x, y, now + Data.SPOT_CHECK
    if x then return map, x, y end
    return nil
end

local function mapKind(name, fallback)
    local kinds = type(Enum) == "table" and Enum.UIMapType
    return type(kinds) == "table" and kinds[name] or fallback
end

-- The player's map and the ones above it, up to the continent: every name on the
-- way and the zone's map id. Past the continent it keeps going to the world map,
-- so a zone on another continent is known as a zone too.
local function mapChain()
    local M = C_Map
    local names, zoneMap, top = {}, nil, nil
    local id = call(api(M, "GetBestMapForUnit"), "player")
    local continent = false
    for _ = 1, 10 do
        local info = type(id) == "number" and call(api(M, "GetMapInfo"), id)
        if type(info) ~= "table" then break end
        if not continent and type(info.name) == "string" then names[info.name] = true end
        if info.mapType == mapKind("Zone", 3) and not zoneMap then zoneMap = id end
        if info.mapType == mapKind("Continent", 2) then continent = true end
        if continent then top = id end
        if info.mapType == mapKind("World", 1) or info.mapType == mapKind("Cosmic", 0) then break end
        id = info.parentMapID
    end
    return names, zoneMap, top
end

-- Names of every map under a map (zones, cities, dungeons), kept per map.
local mapNames = {}
local function mapsUnder(top)
    if not top then return nil end
    if mapNames[top] then return mapNames[top] end
    local list = call(api(C_Map, "GetMapChildrenInfo"), top, nil, true)
    if type(list) ~= "table" or #list == 0 then return nil end
    local set = {}
    for _, m in ipairs(list) do
        if type(m) == "table" and type(m.name) == "string" then set[m.name] = true end
    end
    mapNames[top] = set
    return set
end

-- Every quest log header that counts as where the player is, as a set. The log
-- files a starting area's quests under its own name (Northshire Valley) while the
-- zone text says Elwynn Forest, and the subzone text names it only in the open
-- valley. So a header also counts when it's the subzone, a map the player is on,
-- or a part of the zone that's no map's name anywhere and whose quests show on the
-- zone's map.
-- groups = { { name, quests = { { id } } } }. main = Data.Here's answer.
function Data.HereSet(groups, main)
    local here = {}
    if type(main) == "string" then here[main] = true end
    local names, zoneMap, top = mapChain()
    for _, fn in ipairs({ "GetRealZoneText", "GetZoneText", "GetSubZoneText", "GetMinimapZoneText" }) do
        local n = call(_G[fn])
        if type(n) == "string" and n ~= "" then names[n] = true end
    end
    local known, onMap = mapsUnder(top), nil
    for _, g in ipairs(groups) do
        if names[g.name] then
            here[g.name] = true
        elseif known and zoneMap and not known[g.name] then
            if not onMap then
                onMap = {}
                local list = call(api(C_QuestLog, "GetQuestsOnMap"), zoneMap)
                for _, info in ipairs(type(list) == "table" and list or {}) do
                    if type(info) == "table" and type(info.questID) == "number" then onMap[info.questID] = true end
                end
            end
            for _, q in ipairs(g.quests) do
                if onMap[q.id] then here[g.name] = true; break end
            end
        end
    end
    return here
end

-- The set as one string, to tell whether a move changed it.
function Data.HereKey(here)
    local list = {}
    for name in pairs(here) do list[#list + 1] = name end
    table.sort(list)
    return table.concat(list, "\n")
end

-- The client's pop-ups, newest last, as the game's tracker reads them. A quest
-- whose title isn't known yet waits (the game's does too).
function Data.Popups()
    local out = {}
    local n = call(GetNumAutoQuestPopUps)
    for i = 1, type(n) == "number" and n or 0 do
        local id, kind = call(GetAutoQuestPopUp, i)
        local title = type(id) == "number" and call(api(C_QuestLog, "GetTitleForQuestID"), id)
        if type(title) == "string" and title ~= "" and call(api(C_QuestLog, "IsQuestBounty"), id) ~= true then
            out[#out + 1] = { id = id, title = title, popup = kind == "COMPLETE" and "COMPLETE" or "OFFER",
                              state = "popup", objs = {}, diff = DaylightUI.Npc.Data.QuestColor(id) }
        end
    end
    return out, type(n) == "number" and n or 0
end

function Data.Snapshot(filter)
    local QL = C_QuestLog
    local snap = { groups = {}, achievements = Data.Achievements() }
    local _, numQuests = call(api(QL, "GetNumQuestLogEntries"))
    snap.logCount = type(numQuests) == "number" and numQuests or 0
    local most = call(api(QL, "GetMaxNumQuestsCanAccept"))
    snap.logMax = type(most) == "number" and most or Data.LOG_MAX
    snap.realZone = call(GetRealZoneText)
    local headerOf, rank, indexOf, infoOf = Data.Headers()
    local timers = Data.Timers()
    local focus = call(api(C_SuperTrack, "GetSuperTrackedQuestID"))
    local byZone, campaign = {}, {}
    local X = ns.Sections
    local retail = X ~= nil and X.ON
    for _, id in ipairs(questIDs(filter, indexOf)) do
        local zone = not (retail and X.Skips(id)) and (headerOf[id] or Data.HeaderFor(id) or Data.OTHER)
        local q = zone and Data.Quest(id, timers, zone, indexOf[id], infoOf[id], focus)
        if q then
            if q.money > 0 then snap.money = true end
            local g = byZone[zone]
            if retail and X.IsCampaign(id) then
                g = { quests = campaign }
            elseif not g then
                g = { name = zone, quests = {} }
                byZone[zone] = g
                snap.groups[#snap.groups + 1] = g
            end
            g.quests[#g.quests + 1] = q
        end
    end
    snap.popups, snap.popupCount = Data.Popups()
    snap.zone = Data.Here(function(name) return byZone[name] ~= nil end)
    snap.here = Data.HereSet(snap.groups, snap.zone)
    local seats = Data.Seats(rank)
    table.sort(snap.groups, function(a, b)
        local am, bm = a.name == snap.zone, b.name == snap.zone
        if am ~= bm then return am end
        local ah, bh = snap.here[a.name] == true, snap.here[b.name] == true
        if ah ~= bh then return ah end
        return (seats[a.name] or math.huge) < (seats[b.name] or math.huge)
    end)
    if retail then
        snap.campaign = campaign
        snap.sections = X.Read(campaign, focus)
        snap.scenario = ns.Scenario.Read()
        ns.Scenario.WatchPowers(snap.scenario)
    end
    return snap
end
