local stub = require("stub")

-- Nameplate work that came all in one frame, or for nothing: a plate laid out
-- again for the other side, a pull's tooltips, the login set, plates past it, and
-- the quest log walked with no plate up.

local plates

local function newPlate(i)
    local np = CreateFrame("Frame", "NamePlate" .. i, UIParent)
    np.UnitFrame = CreateFrame("Button", nil, np)
    np.UnitFrame.castBar = CreateFrame("StatusBar", nil, np.UnitFrame)
    np.UnitFrame.WidgetContainer = CreateFrame("Frame", nil, np.UnitFrame)
    np.UnitFrame.name = np.UnitFrame:CreateFontString(nil, "OVERLAY")
    function np:CanChangeHitTestPoints() return true end
    function np:SetAllHitTestPoints() end
    function np:SetHitTestPoints() end
    function np:ClearAllHitTestPoints() end
    function np:SetStackingBoundsFrame() end
    function np.UnitFrame.UpdateHitTestArea() end
    return np
end

local function world()
    plates = {}
    if not _G.C_CVar then
        local bits = {}
        _G.C_CVar = {
            SetCVarBitfield = function(_, i, v) bits[i] = v end,
            GetCVarBitfield = function(_, i) return bits[i] == true end,
        }
    end
    _G.C_NamePlate = { GetNamePlateForUnit = function(unit)
        local i = tonumber(string.match(unit, "%d+"))
        if not i or not stub.units[unit] then return nil end
        plates[i] = plates[i] or newPlate(i)
        return plates[i]
    end }
    _G.issecure = function() return false end
    _G.UnitCanAttack = function(_, u) local x = stub.units[u]; return x ~= nil and x.hostile == true end
    _G.UnitReaction = function(u) local x = stub.units[u]; return x and x.reaction end
    _G.IsInInstance = function() return false end
    Enum.TooltipDataLineType = { QuestObjective = 8, QuestTitle = 17, QuestPlayer = 18 }
    _G.C_TooltipInfo = { GetUnit = function(u) return stub.tooltips and stub.tooltips[u] end }
    stub.tooltips = nil
    stub.units = {
        player = { name = "Me", class = "PRIEST", isPlayer = true },
        nameplate1 = { name = "Whelp", hostile = true, reaction = 2, health = 60, maxHealth = 100, pct = 60, level = 20 },
        nameplate2 = { name = "Jaina", isPlayer = true, class = "MAGE", reaction = 5, health = 90, maxHealth = 100 },
    }
end

local GAMES = { forever = false, retail = "retail" }

-- Logged in, with none of the frames after it run yet.
local function load(game, before)
    stub.Load({ nameplates = true, game = game or nil, before = function()
        world()
        if before then before() end
    end })
    return stub.nameplates
end

local function login(game)
    local NP = load(game)
    stub.RunTimers()
    return NP
end

local function mob(i)
    stub.units["nameplate" .. i] = { name = "Mob " .. i, hostile = true, reaction = 2, health = 50, maxHealth = 100, pct = 50, level = 20 }
    stub.tooltips = stub.tooltips or {}
    stub.tooltips["nameplate" .. i] = { lines = { { leftText = "Mob " .. i }, { leftText = "Vendor " .. i } } }
end
local function add(i) stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate" .. i) end
local function remove(i) stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i) end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

-- Whole layouts since the last call (a plate that keeps its layout never gets here).
local function countLayouts(NP)
    local n, real = 0, NP.Minion.Layout
    NP.Minion.Layout = function(...) n = n + 1; return real(...) end
    return function() local was = n; n = 0; return was end
end

for name, game in pairs(GAMES) do
    T.test("plates speed (" .. name .. "): an enemy gets the spare an enemy left, not a friend's to lay out again", function()
        local NP = login(game)
        local by = NP.Manager.byUnit
        local enemy, friend = by.nameplate1, by.nameplate2
        local layouts = countLayouts(NP)
        for _ = 1, 3 do
            remove(1); remove(2) -- the friend's is the last one back
            add(1); add(2)
            stub.RunTimers()
        end
        T.eq(layouts(), 0, "nobody's plate laid out again")
        T.eq(by.nameplate1, enemy); T.eq(by.nameplate2, friend)
        T.truthy(enemy.hp:IsShown() and not enemy.friendly, "with its bar")
        T.falsy(friend.hp:IsShown(), "just a name")
        -- One that can't be used any more is passed over.
        remove(1); remove(2)
        function enemy:IsForbidden() return true end
        add(1)
        T.falsy(by.nameplate1 == enemy, "never the marked one")
        T.truthy(by.nameplate1.hp:IsShown())
        -- A setting changed while the spares lay there: the new size counts.
        remove(1)
        DaylightUI:Set("Nameplates", "width", NP.cfg.width + 20)
        stub.RunTimers()
        add(1)
        T.near(by.nameplate1.hp:GetWidth(), NP.cfg.width, 0.01, "the new width")
        clean()
    end)

    T.test("plates speed (" .. name .. "): a pull's tooltips are read a few a frame, your target's first", function()
        local NP = login(game)
        local by, reads = NP.Manager.byUnit, 0
        local get = C_TooltipInfo.GetUnit
        C_TooltipInfo.GetUnit = function(u) reads = reads + 1; return get(u) end
        for i = 3, 17 do mob(i) end
        stub.units.target = stub.units.nameplate17
        for i = 3, 17 do add(i) end
        T.eq(reads, 0, "none as they come up")
        stub.RunTimersOnce()
        T.eq(reads, NP.Plate.TIPS_PER_FRAME, "the first few")
        T.eq(by.nameplate17.sub:GetText(), "Vendor 17", "your target didn't wait")
        local waiting
        for i = 3, 17 do
            local p = by["nameplate" .. i]
            if p.level:IsShown() then T.eq((p.level:GetText() or ""):match("%d+"), "20", "levels don't wait") end
            if p.sub:GetText() ~= "Vendor " .. i then waiting = waiting or i end
        end
        T.truthy(waiting, "some still wait")
        -- One leaves while it waits, and its plate goes to another mob at once.
        remove(waiting)
        mob(20)
        add(20)
        local most, last = 0, reads
        for _ = 1, 8 do
            stub.RunTimersOnce()
            most, last = math.max(most, reads - last), reads
        end
        T.truthy(most <= NP.Plate.TIPS_PER_FRAME, "never more in a frame: " .. most)
        T.eq(reads, 15, "each mob once, the one that left never")
        for i = 3, 20 do
            local p = by["nameplate" .. i]
            if p then T.eq(p.sub:GetText(), "Vendor " .. i, "its own title") end
        end
        stub.units.target = nil
        clean()
    end)

    T.test("plates speed (" .. name .. "): the login set is built over the next frames, or whole for a fight", function()
        local NP = load(game)
        local M = NP.Manager
        T.eq(M.Spares(), M.PREPARE_FIRST - 2, "a few at once; two were up already")
        local last = M.Spares()
        for _ = 1, 9 do
            stub.RunTimersOnce()
            T.truthy(M.Spares() - last <= M.FRESH_PER_FRAME, "a few a frame")
            last = M.Spares()
        end
        T.eq(last, M.PREPARE - 2, "all of them, and no more")
        -- A fight starts before they're done.
        M = load(game).Manager
        stub.RunTimersOnce()
        T.truthy(M.Spares() < M.PREPARE - 2)
        stub.EnterCombat()
        T.eq(M.Spares(), M.PREPARE - 2, "the rest right away")
        stub.RunTimers()
        T.eq(M.Spares(), M.PREPARE - 2, "once")
        stub.LeaveCombat()
        -- Loaded in with a fight going on.
        M = load(game, function() stub.units.player.combat = true end).Manager
        T.eq(M.Spares(), M.PREPARE - 2, "whole at once")
        clean()
    end)

    T.test("plates speed (" .. name .. "): spares are topped up a couple a frame before a crowd runs out, in a fight too", function()
        local NP = login(game)
        local M = NP.Manager
        local made, real = 0, NP.Plate.Create
        NP.Plate.Create = function(...) made = made + 1; return real(...) end
        stub.EnterCombat()
        for i = 3, 38 do mob(i); add(i) end
        T.eq(made, 0, "none built as they come up")
        T.eq(M.Spares(), 2)
        for _ = 1, 6 do
            local before = made
            stub.RunTimersOnce()
            T.truthy(made - before <= M.TOP_UP, "a couple a frame")
        end
        T.eq(M.Spares(), M.LOW, "enough again, then it stops")
        made = 0
        for i = 39, 38 + M.LOW do mob(i); add(i) end
        T.eq(made, 0, "the next group finds its plates ready")
        for i = 39, 38 + M.LOW do T.truthy(M.byUnit["nameplate" .. i]:IsVisible()) end
        NP.Plate.Create = real
        stub.LeaveCombat()
        clean()
    end)

    T.test("plates speed (" .. name .. "): with no plate up the quest log isn't walked, and marks are right after", function()
        local NP = login(game)
        local walks, real = 0, NP.Plate.QuestSig
        NP.Plate.QuestSig = function(...) walks = walks + 1; return real(...) end
        stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
        T.eq(walks, 1, "with plates up it is")
        remove(1); remove(2)
        for _ = 1, 5 do
            stub.FireEvent("QUEST_LOG_UPDATE")
            stub.RunTimers()
        end
        T.eq(walks, 1, "with none it isn't")
        add(1)
        stub.RunTimers()
        local p = NP.Manager.byUnit.nameplate1
        T.falsy(p.quest:IsShown())
        stub.tooltips = { nameplate1 = { lines = {
            { type = 17, leftText = "Whelp Hunt" },
            { type = 8, leftText = "Whelp slain: 1/5" },
        } } }
        stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
        T.truthy(p.quest:IsShown(), "the first change with a plate up checks every plate")
        NP.Plate.QuestSig = real
        clean()
    end)
end
