-- Retail: the watched reputation on the panel's bars, the game's difficulty badge
-- on the map, a key's upgrade marks, and which slots take an enchant.
local stub = require("stub")
local PW = require("panelworld")
local SW = require("scenarioworld")

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

-- ---------------------------------------------------------------------
-- The watched reputation
-- ---------------------------------------------------------------------

local REP_GLOBALS = { "C_Reputation", "C_MajorFactions", "C_GossipInfo", "BLUE_FONT_COLOR", "RENOWN_LEVEL_LABEL",
    "MAX_REPUTATION_REACTION", "GetText", "UnitSex" }
local STANDINGS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }

-- w = the watched faction: its data's fields, plus renown = { level, earned, threshold, max },
-- friend = { reaction, standing, reactionThreshold, nextThreshold, level }, paragon = { value, threshold, pending }.
local w
local function repWorld()
    local old = {}
    for _, n in ipairs(REP_GLOBALS) do old[n] = _G[n] end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function() for _, n in ipairs(REP_GLOBALS) do _G[n] = old[n] end end
    local function is(id) return w ~= nil and w.factionID == id end
    _G.BLUE_FONT_COLOR, _G.RENOWN_LEVEL_LABEL, _G.MAX_REPUTATION_REACTION = { r = 0, g = 0.7, b = 0.9 }, "Renown %d", 8
    _G.GetText = function(key) return STANDINGS[tonumber(key:match("(%d+)$"))] end
    _G.UnitSex = function() return 2 end
    _G.C_Reputation = {
        GetWatchedFactionData = function()
            if not w then return nil end
            local d = {}
            for k, v in pairs(w) do d[k] = v end
            return d
        end,
        IsMajorFaction = function(id) return is(id) and w.renown ~= nil end,
        IsFactionParagonForCurrentPlayer = function(id) return is(id) and w.paragon ~= nil end,
        GetFactionParagonInfo = function(id)
            if is(id) and w.paragon then return w.paragon.value, w.paragon.threshold, 1, w.paragon.pending == true, false, 0 end
        end,
        IsAccountWideReputation = function() return false end,
    }
    _G.C_MajorFactions = {
        GetMajorFactionData = function(id)
            if not (is(id) and w.renown) or w.renown.unknown then return nil end
            return { factionID = id, name = w.name, renownLevel = w.renown.level, renownReputationEarned = w.renown.earned,
                     renownLevelThreshold = w.renown.threshold, isUnlocked = true }
        end,
        HasMaximumRenown = function(id) return is(id) and w.renown ~= nil and w.renown.max == true end,
    }
    _G.C_GossipInfo = {
        GetFriendshipReputation = function(id)
            local d = { friendshipFactionID = 0, standing = 0, reaction = "" }
            if is(id) and w.friend then
                d.friendshipFactionID = id
                for k, v in pairs(w.friend) do d[k] = v end
            end
            return d
        end,
        GetFriendshipReputationRanks = function(id)
            local f = is(id) and w.friend
            return { currentLevel = f and f.level or 0, maxLevel = f and 6 or 0 }
        end,
    }
end

local function faction(name, fields)
    local f = { name = name, factionID = #name * 7, reaction = 5, currentReactionThreshold = 0,
                nextReactionThreshold = 0, currentStanding = 0 }
    for k, v in pairs(fields) do f[k] = v end
    return f
end

local function login(game, capped)
    local DUI = stub.Load({ game = game, infopanel = true, before = function()
        PW.world()
        repWorld()
        _G.IsPlayerAtEffectiveMaxLevel = function() return capped ~= false end
    end })
    stub.RunTimers()
    DUI:Set("InfoPanel", "xp.showText", true)
    DUI:Set("InfoPanel", "xp.showPercent", false)
    DUI:Set("InfoPanel", "rep.enabled", true)
    DUI:Set("InfoPanel", "rep.showText", true)
    DUI:Set("InfoPanel", "rep.showPercent", false)
    stub.RunTimers()
    return DUI, stub.infopanel.XP, stub.infopanel.RepBar
end

local function settle(DUI)
    local d = DUI.Motion.Driver()
    for _ = 1, d and 40 or 0 do stub.RunOnUpdate(d, 0.05) end
end

local function watch(DUI, f, event)
    w = f
    stub.FireEvent(event or "UPDATE_FACTION")   -- no timers here: the turn back to experience is one
    settle(DUI)
end

-- What a bar's hover details say: { sub = the line under the title, line = the value, ink }.
local function tip(DUI, frame)
    local Tips, got = DUI.Tips, {}
    local sub, line = Tips.Sub, Tips.Line
    Tips.Sub = function(text) got.sub = text; sub(text) end
    Tips.Line = function(label, value, color) got.line, got.ink = value, color; line(label, value, color) end
    frame:GetScript("OnEnter")(frame)
    frame:GetScript("OnLeave")(frame)
    Tips.Sub, Tips.Line = sub, line
    return got
end

-- Both bars at once: fill, text, and what each says on hover.
local function both(DUI, XP, Rep, value, max, text, name)
    for _, x in ipairs({ { XP.bar, XP.text, text }, { Rep.bar, Rep.text, name .. "   " .. text } }) do
        T.eq(select(2, x[1]:GetMinMaxValues()), max, name .. ": the bar's length")
        T.eq(x[1]:GetValue(), value, name .. ": the bar's fill")
        T.eq(x[2]:GetText(), x[3])
    end
end

T.test("w1 rep: a renown faction fills by its renown, not by the old standing's numbers", function()
    w = nil
    local DUI, XP, Rep = login("retail")
    watch(DUI, faction("Council of Dornogal", { reaction = 4, currentReactionThreshold = 0, nextReactionThreshold = 3000,
        currentStanding = 0, renown = { level = 12, earned = 1200, threshold = 2500 } }))
    both(DUI, XP, Rep, 1200, 2500, "1,200 / 2,500", "Council of Dornogal")
    for _, f in ipairs({ XP.frame, Rep.frame }) do
        local t = tip(DUI, f)
        T.eq(t.sub, "Renown 12"); T.eq(t.line, "1,200 / 2,500  (48%)")
    end
    T.rgb(XP.Read().color, { 0, 0.7, 0.9 }, "renown's blue, no standing's color")
    T.eq(XP.Read().key, false)
    clean()
end)

T.test("w1 rep: the last renown is a full bar that says so", function()
    w = nil
    local DUI, XP, Rep = login("retail")
    watch(DUI, faction("The Weavers", { renown = { level = 25, earned = 0, threshold = 2500, max = true } }))
    both(DUI, XP, Rep, 1, 1, "Renown 25", "The Weavers")
    local t = tip(DUI, Rep.frame)
    T.eq(t.sub, "Renown 25"); T.isnil(t.line, "no numbers left to tell")
    clean()
end)

T.test("w1 rep: a paragon faction runs to its next cache, and a cache waiting fills the bar and says so", function()
    w = nil
    local DUI, XP, Rep = login("retail")
    local f = faction("Argent Dawn", { reaction = 8, currentReactionThreshold = 42000, nextReactionThreshold = 42000,
        currentStanding = 42000, paragon = { value = 23500, threshold = 10000 } })
    watch(DUI, f)
    both(DUI, XP, Rep, 3500, 10000, "3,500 / 10,000", "Argent Dawn")
    T.eq(tip(DUI, XP.frame).sub, "Exalted")
    f.paragon.value, f.paragon.pending = 30100, true
    watch(DUI, f)
    both(DUI, XP, Rep, 10000, 10000, "Reward ready", "Argent Dawn")
    for _, frame in ipairs({ XP.frame, Rep.frame }) do
        local t = tip(DUI, frame)
        T.eq(t.line, "Reward ready"); T.rgb(t.ink, DUI.Style.INK.GOOD)
    end
    f.paragon.pending = nil
    watch(DUI, f)
    both(DUI, XP, Rep, 100, 10000, "100 / 10,000", "Argent Dawn")
    -- Paragon on a renown faction too.
    watch(DUI, faction("The Assembly", { renown = { level = 25, earned = 0, threshold = 2500, max = true }, paragon = { value = 400, threshold = 10000 } }))
    both(DUI, XP, Rep, 400, 10000, "400 / 10,000", "The Assembly")
    T.eq(tip(DUI, Rep.frame).sub, "Renown 25")
    clean()
end)

T.test("w1 rep: a friendship counts between its own ranks, and the best one is full", function()
    w = nil
    local DUI, XP, Rep = login("retail")
    local f = faction("Nat Pagle", { reaction = 4, nextReactionThreshold = 3000,
        friend = { reaction = "Buddy", standing = 10400, reactionThreshold = 8400, nextThreshold = 16800, level = 2 } })
    watch(DUI, f)
    both(DUI, XP, Rep, 2000, 8400, "2,000 / 8,400", "Nat Pagle")
    T.eq(tip(DUI, Rep.frame).sub, "Buddy")
    f.friend = { reaction = "Best Friend", standing = 42999, reactionThreshold = 42000, level = 6 }
    watch(DUI, f)
    both(DUI, XP, Rep, 1, 1, "Best Friend", "Nat Pagle")
    clean()
end)

T.test("w1 rep: an exalted faction is full; a plain one under way reads as before", function()
    w = nil
    local DUI, XP, Rep = login("retail")
    watch(DUI, faction("Stormwind", { reaction = 8, currentReactionThreshold = 42000, nextReactionThreshold = 42000, currentStanding = 42000 }))
    both(DUI, XP, Rep, 1, 1, "Exalted", "Stormwind")
    watch(DUI, faction("Darnassus", { reaction = 6, currentReactionThreshold = 9000, nextReactionThreshold = 21000, currentStanding = 12000 }))
    both(DUI, XP, Rep, 3000, 12000, "3,000 / 12,000", "Darnassus")
    T.isnil(tip(DUI, XP.frame).sub)
    T.eq(tip(DUI, Rep.frame).sub, "Honored")
    clean()
end)

T.test("w1 rep: unwatched, unnamed, or a renown the client can't describe: no bar rather than a wrong one", function()
    w = nil
    local DUI, XP, Rep = login("retail")
    watch(DUI, faction("The Weavers", { renown = { level = 3, earned = 10, threshold = 2500 } }))
    T.truthy(XP.bar:IsShown()); T.truthy(Rep.frame:IsShown())
    for _, none in ipairs({ false, { name = "", factionID = 0, reaction = 0 }, faction("Hidden", { renown = { unknown = true } }) }) do
        watch(DUI, none or nil)
        T.isnil(XP.ReadRep())
        T.falsy(XP.bar:IsShown()); T.falsy(Rep.frame:IsShown())
        tip(DUI, XP.frame); tip(DUI, Rep.frame)
    end
    clean()
end)

T.test("w1 rep: a new renown in a fight counts as a gain though its numbers start over, a collected cache doesn't", function()
    w = nil
    local DUI, XP = login("retail", false)
    DUI:Set("InfoPanel", "rep.enabled", false)
    stub.RunTimers()
    local f = faction("The Weavers", { renown = { level = 3, earned = 2400, threshold = 2500 } })
    watch(DUI, f)
    T.eq(XP.repBar:GetAlpha(), 0, "the first read only remembers")
    stub.EnterCombat()
    f.renown.level, f.renown.earned = 4, 50
    watch(DUI, f, "MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
    T.eq(XP.repBar:GetAlpha(), 1, "the bar turns to it")
    T.eq(XP.repBar:GetValue(), 50)
    stub.LeaveCombat()
    stub.Advance(XP.REP_HOLD); stub.RunTimers(); settle(DUI)
    T.eq(XP.repBar:GetAlpha(), 0)
    f.renown.max, f.paragon = true, { value = 10100, threshold = 10000, pending = true }
    watch(DUI, f)
    stub.Advance(XP.REP_HOLD); stub.RunTimers(); settle(DUI)
    f.paragon.pending = nil
    watch(DUI, f)
    T.eq(XP.repBar:GetAlpha(), 0, "opening the cache is no gain")
    clean()
end)

T.test("w1 rep: reputation per hour counts across renown ranks, and an opened cache takes nothing away", function()
    w = nil
    local DUI = login("retail")
    local DT = stub.infopanel.DataTexts
    -- Counted by an older version: a standing with no rank, which says nothing about renown.
    DUI.DB.Character().repSession = nil
    local f = faction("The Weavers", { currentStanding = 0, nextReactionThreshold = 3000, reaction = 4,
        renown = { level = 3, earned = 2400, threshold = 2500 } })
    watch(DUI, f); DT.RepSeen()
    f.renown.earned = 2450; DT.RepSeen()
    f.renown.level, f.renown.earned = 4, 70; DT.RepSeen()
    stub.Advance(3600)
    local _, _, gained = DT.ReadRepRate()
    T.eq(gained, 170, "50, then the last 50 of renown 3 and 70 of renown 4")
    f.renown.max, f.renown.level, f.renown.earned = true, 5, 0
    DT.RepSeen()
    T.eq(select(3, DT.ReadRepRate()), 170 + 2430, "the last rank reached")
    f.paragon = { value = 9000, threshold = 10000 }; DT.RepSeen()
    local before = select(3, DT.ReadRepRate())
    f.paragon.value, f.paragon.pending = 10100, true; DT.RepSeen()
    f.paragon.pending = nil; DT.RepSeen()
    T.eq(select(3, DT.ReadRepRate()), before + 1000)
    clean()
end)

T.test("w1 rep: Forever never asks for renown and reads its factions as before", function()
    w = nil
    local DUI, XP, Rep = login("forever")
    local asked = 0
    for _, t in ipairs({ C_MajorFactions, C_GossipInfo }) do
        -- The Legacy window asks about its own faction, so only the watched one counts.
        for k in pairs(t) do t[k] = function(id) if w and id == w.factionID then asked = asked + 1 end end end
    end
    watch(DUI, faction("Darnassus", { reaction = 6, currentReactionThreshold = 9000, nextReactionThreshold = 21000, currentStanding = 12000 }))
    both(DUI, XP, Rep, 3000, 12000, "3,000 / 12,000", "Darnassus")
    T.eq(asked, 0)
    clean()
end)

-- ---------------------------------------------------------------------
-- The difficulty badge
-- ---------------------------------------------------------------------

-- Blizzard_Minimap/Mainline/Minimap.lua makes it on the cluster; Camelot's leaves it out.
local function badged()
    local b = CreateFrame("Frame", nil, MinimapCluster)
    b:SetSize(35.5, 36.5)
    b:SetPoint("TOPRIGHT", MinimapCluster, "BOTTOMRIGHT", 0, 0)
    for _, k in ipairs({ "Default", "Guild", "ChallengeMode" }) do b[k] = CreateFrame("Frame", nil, b); b[k]:Hide() end
    b:SetScript("OnEnter", function() end)
    MinimapCluster.InstanceDifficulty = b
end

local function mapLogin(game, badge)
    local DUI = stub.Load({ game = game, infopanel = true, before = function()
        PW.world()
        if badge then badged() end
    end })
    stub.RunTimers()
    return DUI, stub.infopanel.Minimap
end

T.test("w1 badge: the game's difficulty badge stands on the map, clear of the buttons, and fades with it", function()
    local DUI, Map = mapLogin("retail", true)
    local b, D = MinimapCluster.InstanceDifficulty, stub.infopanel.Drawer
    T.eq(b:GetParent(), Minimap, "not in the see-through cluster")
    local p, rel, rp, x, y = b:GetPoint(1)
    T.eq(p, "TOPRIGHT"); T.eq(rel, Minimap); T.eq(rp, "TOPRIGHT"); T.eq(x, -Map.BUTTON_INSET)
    T.truthy(-y >= Map.BUTTON_INSET + 2 * D.SIZE + Map.BUTTON_GAP, "under the calendar and the tracking button")
    T.truthy(b:GetFrameLevel() > Minimap:GetFrameLevel())
    T.eq(b:GetWidth(), 35.5, "the game's own size")
    Minimap:SetAlpha(0)
    T.eq(b:GetEffectiveAlpha(), 0, "gone with the map")
    Minimap:SetAlpha(1)
    DUI:Set("InfoPanel", "map.buttons", false); stub.RunTimers()
    T.eq(select(5, b:GetPoint(1)), -Map.BUTTON_INSET, "no buttons: the corner itself")
    T.eq(b:GetParent(), Minimap)
    clean()
end)

T.test("w1 badge: put back by the game in a fight, it returns to the map at the next layout", function()
    local _, Map = mapLogin("retail", true)
    local b = MinimapCluster.InstanceDifficulty
    stub.EnterCombat()
    b:ClearAllPoints(); b:SetPoint("BOTTOMRIGHT", MinimapCluster, "TOPRIGHT", 0, 0)
    stub.FireEvent("EDIT_MODE_LAYOUTS_UPDATED"); stub.RunTimers()
    T.eq(select(2, b:GetPoint(1)), Minimap); T.eq(select(4, b:GetPoint(1)), -Map.BUTTON_INSET)
    stub.LeaveCombat()
    clean()
end)

T.test("w1 badge: empty in the open world it leaves the map's dots alone, and never takes a click", function()
    mapLogin("retail", true)
    local b = MinimapCluster.InstanceDifficulty
    T.eq(b:IsMouseMotionEnabled(), false); T.eq(b:IsMouseClickEnabled(), false)
    b.Default:Show()
    T.eq(b:IsMouseMotionEnabled(), true, "its tooltip works"); T.eq(b:IsMouseClickEnabled(), false)
    b.Default:Hide()
    T.eq(b:IsMouseMotionEnabled(), false)
    clean()
end)

T.test("w1 badge: on a round map of any size its corner stays inside the ring", function()
    local DUI, Map = mapLogin("retail", true)
    for _, size in ipairs({ 120, 226, 400, 2800 }) do
        for _, buttons in ipairs({ true, false }) do
            local x, y = Map.BadgeSpot(size, true, buttons)
            local r = size / 2
            T.truthy((r + x) ^ 2 + (r + y) ^ 2 <= r * r, size .. ": inside")
        end
    end
    DUI:Set("InfoPanel", "map.shape", "round"); stub.RunTimers()
    T.eq(select(4, MinimapCluster.InstanceDifficulty:GetPoint(1)), (Map.BadgeSpot(stub.infopanel.Panel.mapSize, true, true)))
    clean()
end)

T.test("w1 badge: Forever's cluster has none, and nothing is made up for it", function()
    local _, Map = mapLogin("forever", false)
    T.isnil(Map.badge)
    clean()
end)

-- ---------------------------------------------------------------------
-- A key's upgrade marks
-- ---------------------------------------------------------------------

-- Seconds left on a dungeon of 33 minutes, where +2 needs 396 and +3 needs 792.
local function marks(key)
    stub.Load({ game = "retail", quests = true, before = SW.world({ instance = "Windrunner Spire", scenario = SW.dungeon(true), key = key }) })
    -- The plain labels: with their times they may move apart to fit (test_retail_tracker).
    DaylightUI:Set("Quests", "keyDetails", false)
    stub.FireEvent("PLAYER_ENTERING_WORLD"); for _ = 1, 3 do stub.RunTimers() end
    local ns = stub.quests
    local INK = DaylightUI.Style.INK
    local function lit(m)
        local r, g, b = m.label:GetTextColor()
        return math.abs(r - INK.GOOD[1]) + math.abs(g - INK.GOOD[2]) + math.abs(b - INK.GOOD[3]) < 0.01
    end
    return function(left)
        key.elapsed = key.limit - left
        ns.Tracker.TickTimers()
        local f = ns.Tracker.frames["scen:run"]
        return lit(f.marks[1]), lit(f.marks[2]), f
    end
end

local function spots(f, limit)
    for i, need in ipairs({ 396, 792 }) do
        local want = f.bar:GetWidth() * need / limit
        T.near(select(4, f.marks[i].line:GetPoint(1)), want, 0.01, "the line on the bar")
        T.near(select(4, f.marks[i].label:GetPoint(1)), want, 0.01, "its label")
    end
end

T.test("w1 key: with Challenger's Peril the added 90 seconds don't count toward +2 and +3", function()
    local at = marks({ level = 14, affixes = { 9, 10, 152 }, limit = 1980 + 90, elapsed = 0 })
    local two, three, f = at(792)
    T.truthy(two); T.truthy(three, "+3 to the second")
    spots(f, 2070)
    two, three = at(791)
    T.truthy(two); T.falsy(three, "a second later it's gone")
    T.truthy((at(396))); T.falsy((at(395)), "the same for +2")
    clean()
end)

T.test("w1 key: without it the shares are of the whole limit, and the affix coming late moves the marks", function()
    local key = { level = 8, affixes = { 9, 165 }, limit = 1980, elapsed = 0 }
    local at = marks(key)
    local _, three, f = at(792)
    T.truthy(three); spots(f, 1980)
    _, three = at(791)
    T.falsy(three)
    key.affixes, key.limit = { 9, 152 }, 2070
    stub.FireEvent("CHALLENGE_MODE_START"); for _ = 1, 3 do stub.RunTimers() end
    _, three, f = at(792)
    T.truthy(three); spots(f, 2070)
    clean()
end)

-- ---------------------------------------------------------------------
-- Slots that take an enchant
-- ---------------------------------------------------------------------

local WEAPON, SHIELD, HELD = { 2, 7 }, { 4, 6 }, { 4, 0 }
-- A question to ask in this game: would this item in this slot be missing an enchant?
local function asker(game)
    local DUI = stub.Load({ game = game })
    return function(key, item)
        local had = C_Item.GetItemInfoInstant
        C_Item.GetItemInfoInstant = function() return 1, "", "", "", 0, item[1], item[2] end
        local ok, got = pcall(DUI.Char.Gear.MissingEnchant, { key = key, link = "item:1" })
        C_Item.GetItemInfoInstant = had
        assert(ok, got)
        return got == true
    end
end

T.test("w1 enchants: retail asks for the slots Midnight has enchants for, Forever for its own", function()
    local want = {
        retail = { Head = true, Shoulder = true, Chest = true, Legs = true, Feet = true, Finger0 = true, Finger1 = true, MainHand = true },
        forever = { Head = true, Shoulder = true, Back = true, Chest = true, Wrist = true, Hands = true, Legs = true, Feet = true, MainHand = true },
    }
    for game, slots in pairs(want) do
        local missing = asker(game)
        for _, key in ipairs({ "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist", "Hands", "Waist", "Legs",
                               "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand" }) do
            T.eq(missing(key, WEAPON), slots[key] == true, game .. " " .. key)
        end
    end
end)

T.test("w1 enchants: an off hand counts as a weapon in both games, as a shield on Forever only", function()
    for _, game in ipairs({ "retail", "forever" }) do
        local missing = asker(game)
        T.eq(missing("SecondaryHand", WEAPON), true, game .. " weapon")
        T.eq(missing("SecondaryHand", SHIELD), game == "forever", game .. " shield")
        T.eq(missing("SecondaryHand", HELD), false, game .. " held")
    end
end)
