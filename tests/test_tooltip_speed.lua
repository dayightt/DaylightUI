local stub = require("stub")

-- Work the tooltips spread out or skip: the walk over every frame after a loading
-- screen, and the order of an item's lines, asked again five times a second.

local LINE = { None = 0, SellPrice = 11, ItemEnchantmentPermanent = 15, ItemBinding = 20, EquipSlot = 21, ItemName = 22,
    ItemLevel = 31, ItemUpgradeLevel = 32, FlavorText = 37, ItemSpellTriggerOnUse = 44, ItemSpellTriggerOnEquip = 45,
    ItemSpellTriggerOnProc = 46 }

local function login(game)
    stub.Load({ tooltip = true, game = game, before = function()
        if game == "retail" then require("retailworld").Player({ class = "DRUID", spec = 1 }) end
        Enum.TooltipDataType = { Item = 0, Spell = 1, Unit = 2 }
        Enum.TooltipDataLineType = LINE
        local none = function() end
        _G.TooltipDataProcessor = { AllTypes = "ALL", AddTooltipPreCall = none, AddTooltipPostCall = none,
            AddLinePreCall = none, AddLinePostCall = none }
        local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
        tip.NineSlice = CreateFrame("Frame", nil, tip)
        stub.TooltipSizes(tip)
        function tip:AddLineDataText() end
        CreateFrame("StatusBar", "GameTooltipStatusBar", tip)
        tip:Hide()
    end })
    stub.RunTimers()
    return stub.tooltip
end

-- 1000 plain frames with an addon's tooltip after them. Returns what was looked at.
local function manyFrames()
    local seen = { n = 0 }
    local list, at = {}, {}
    for i = 1, 1000 do
        list[i] = { GetObjectType = function() seen.n = seen.n + 1; return "Frame" end }
    end
    local late = CreateFrame("GameTooltip", "LateAddonTooltip", UIParent)
    late.NineSlice = CreateFrame("Frame", nil, late)
    list[1001] = late
    for i, f in ipairs(list) do at[f] = i end
    local real = _G.EnumerateFrames
    _G.EnumerateFrames = function(prev) return list[prev and at[prev] + 1 or 1] end
    return seen, late, function() _G.EnumerateFrames = real end
end

local function loadingScreen()
    stub.FireEvent("ADDON_LOADED", "Blizzard_Demo")
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
end

T.test("tooltip speed: a loading screen's walk over the frames is spread out, and finds every tooltip", function()
    local Tip = login().Tooltip
    local seen, late, undo = manyFrames()
    loadingScreen()
    T.truthy(seen.n <= Tip.WALK, "the first frame looked at " .. seen.n)
    T.falsy(Tip.Shell(late), "not reached yet")
    local before = seen.n
    stub.RunTimersOnce()
    T.truthy(seen.n - before <= Tip.WALK, "and the next at " .. (seen.n - before))
    stub.RunTimers()
    T.eq(seen.n, 1000, "each looked at once")
    T.truthy(Tip.Shell(late), "the addon's tooltip in the Daylight look")
    undo()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("tooltip speed: a fight or a restriction starting midway holds the walk, and it goes on after", function()
    local Tip = login().Tooltip
    local seen, late, undo = manyFrames()
    loadingScreen()
    stub.EnterCombat()
    local before = seen.n
    stub.RunTimers()
    T.eq(seen.n, before, "no frame looked at in the fight")
    -- Another loading screen while it waits starts it over, once.
    stub.SetRestriction("PvPMatch", true)
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(seen.n, before, "nor under the match's restrictions")
    loadingScreen()
    T.eq(seen.n, before)
    stub.SetRestriction("PvPMatch", false)
    stub.RunTimers()
    T.eq(seen.n - before, 1000, "then every frame, once")
    T.truthy(Tip.Shell(late), "skinned after")
    -- And the next loading screen walks again.
    before = seen.n
    loadingScreen(); stub.RunTimers()
    T.eq(seen.n - before, 1000)
    undo()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- An enchanted item, its effects as lines the game gave no kind.
local function dagger(effect)
    local lines = {
        { type = 22, leftText = "Soul Fang" },
        { type = 31, leftText = "Item Level 334" },
        { type = 0, leftText = "+549 Intellect" },
        { type = 15, leftText = "Enchanted: Acuity" },
        { type = 0, leftText = "Requires Level 90" },
    }
    if effect then table.insert(lines, 5, { type = 0, leftText = effect }) end
    return lines, lines[4]
end

T.test("tooltip speed (retail): a refilled item's lines are searched for effects once", function()
    local ns = login("retail")
    local Tip, Items = ns.Tooltip, ns.RichItems
    local asked, real = 0, Items.Trigger
    Items.Trigger = function(...) asked = asked + 1; return real(...) end
    local function plan(effect)
        local lines, enchant = dagger(effect)
        Tip.PlanLines(GameTooltip, { type = 0, lines = lines })
        return Tip.HoldLine(GameTooltip, enchant)
    end
    T.truthy(plan("|cnGREEN_FONT_COLOR:Equip: Drains a nearby enemy.|r"), "the enchant waits for the effect")
    T.truthy(asked > 0)
    asked = 0
    for _ = 1, 5 do
        T.truthy(plan("|cnGREEN_FONT_COLOR:Equip: Drains a nearby enemy.|r"), "planned the same each refill")
    end
    T.eq(asked, 0, "no line searched again")
    -- Another item in the same tooltip gets its own order.
    T.falsy(plan(nil), "no effect: the enchant stays where it is")
    T.truthy(plan("Use: Heals you."), "a new effect is found")
    T.truthy(asked > 0)
    -- A secret line moves nothing, and the plan before it is gone.
    local lines, enchant = dagger("Use: Heals you.")
    lines[3].leftText = stub.Secret("+549 Intellect")
    Tip.PlanLines(GameTooltip, { type = 0, lines = lines })
    T.falsy(Tip.HoldLine(GameTooltip, enchant), "secret: the game's own order")
    Items.Trigger = real
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
