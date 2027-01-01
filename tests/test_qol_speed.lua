local stub = require("stub")

-- Work the small QoL pieces skip when nothing they show has changed.

-- The reputation banner

local factions, order
local function faction(id, name, reaction, now, lo, hi)
    factions[id] = { factionID = id, name = name, reaction = reaction, currentStanding = now,
        currentReactionThreshold = lo, nextReactionThreshold = hi }
end

-- counts.index and counts.id: factions read by row and by id.
local function repLogin(game)
    factions, order = {}, { 72, 47 }
    faction(72, "Stormwind", 5, 8000, 3000, 9000)
    faction(47, "Ironforge", 4, 100, 0, 3000)
    faction(54, "Gnomeregan", 5, 8900, 3000, 9000)   -- in a folded group
    local counts = { index = 0, id = 0 }
    stub.Load({ qol = true, game = game, before = function()
        _G.FACTION_STANDING_LABEL6 = "Honored"
        _G.C_Reputation = {
            GetNumFactions = function() return #order end,
            GetFactionDataByIndex = function(i) counts.index = counts.index + 1; return factions[order[i]] end,
            GetFactionDataByID = function(id) counts.id = counts.id + 1; return factions[id] end,
        }
    end })
    DaylightUI:Set("QoL", "repBanner", true)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    counts.index, counts.id = 0, 0
    return counts
end

for _, game in ipairs({ "forever", "retail" }) do
    T.test("qol speed (" .. game .. "): a reputation change reads each listed faction once", function()
        local counts = repLogin(game == "retail" and "retail" or nil)
        stub.FireEvent("UPDATE_FACTION"); stub.FireEvent("UPDATE_FACTION")
        stub.RunTimers()
        T.eq(counts.index, 2, "both rows, once")
        T.eq(counts.id, 0, "and not again by id")
        -- A folded faction once seen is still followed, by id.
        stub.FireEvent("FACTION_STANDING_CHANGED", 54, 8900); stub.RunTimers()
        counts.id = 0
        stub.FireEvent("UPDATE_FACTION"); stub.RunTimers()
        T.eq(counts.id, 1, "only the folded one by id")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("qol speed: a standing gone up in the list still shows, and a secret one is left alone", function()
    repLogin()
    faction(47, "Ironforge", stub.Secret(5), 3100, 3000, 9000)
    faction(72, "Stormwind", 6, 9600, 9000, 21000)
    stub.FireEvent("UPDATE_FACTION")
    stub.RunTimersOnce()
    local f = _G.DaylightUIRepBanner
    T.truthy(f and f:IsShown(), "shown")
    T.eq(f.faction:GetText(), "Stormwind")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Arathi Basin's "wins in" line

local AB, AB_MAP, SCORE = 529, 1461, 7467

local function score(ally, horde)
    stub.widgets[SCORE] = { leftBarMax = 2000, leftBarValue = ally, rightBarValue = horde }
    stub.FireEvent("UPDATE_UI_WIDGET", { widgetID = SCORE })
end

-- Three bases for the Alliance, two for the Horde.
local function basin()
    stub.Load({ qol = true, before = function()
        stub.SetUnits({ player = { name = "Daylight", class = "WARRIOR", isPlayer = true, health = 100, maxHealth = 100 } })
    end })
    stub.areaPois[AB_MAP] = {}
    for i, s in ipairs({ { "Stables", 38 }, { "Lumber Mill", 23 }, { "Gold Mine", 18 }, { "Blacksmith", 30 }, { "Farm", 35 } }) do
        stub.SetPoi(AB_MAP, 100 + i, { name = s[1], textureIndex = s[2], x = i / 10, y = 0.5 }, true)
    end
    stub.SetInstance("pvp")
    stub.instanceID = AB
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    score(1200, 900)
    return stub.qol.Battleground, _G.DaylightUIBgTimers
end

local function frame(h, dt)
    stub.Advance(dt)
    if h:GetScript("OnUpdate") then stub.RunOnUpdate(h, dt) end
end

local function words(fs) return (stub.Text(fs) or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end

T.test("qol speed: the win line is written once a second, on the second", function()
    local Bg, h = basin()
    T.eq((words(h.win)), "Alliance wins in 8:00")
    local built, hex = 0, DaylightUI.Win.Parts.Hex
    DaylightUI.Win.Parts.Hex = function(...) built = built + 1; return hex(...) end
    for _ = 1, 40 do frame(h, 0.05) end
    DaylightUI.Win.Parts.Hex = hex
    T.truthy(built <= 3, "two seconds of frames, built " .. built .. " times")
    -- Never a second behind.
    for _ = 1, 30 do
        frame(h, 0.05)
        local side, secs = Bg.Win()
        secs = math.ceil(secs - 0.001)
        T.eq((words(h.win)), string.format("%s wins in %d:%02d", side, math.floor(secs / 60), secs % 60))
    end
    -- The score turns the match in a fight under the match's restrictions.
    stub.EnterCombat()
    stub.SetRestriction("PvPMatch", true)
    score(1200, 1990)
    frame(h, 0.05)
    T.truthy(words(h.win):find("^Horde wins in 0:"), "the other side at once: " .. words(h.win))
    stub.SetRestriction("PvPMatch", false)
    stub.LeaveCombat()
    stub.SetInstance(nil)
    stub.instanceID = nil
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
