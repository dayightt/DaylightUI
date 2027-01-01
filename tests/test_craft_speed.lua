local stub = require("stub")
local PW = require("craftworld")

-- A skill point reads again only what the skill decides, for the recipes you know.

local function frame(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        local d = DaylightUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

-- Tailoring with 60 more recipes, every other one not learned.
local function open()
    local profs = PW.Sample()
    local list = profs[1].recipes
    for i = 1, 60 do
        list[#list + 1] = { id = 1000 + i, name = "Pattern " .. i, cat = 10, difficulty = 1, learned = i % 2 == 0,
            mats = { { 4306, 2 } }, out = 4305, quality = 1 }
    end
    stub.Load({ before = PW.world({ profs = profs }) })
    PW.Open(197)
    frame(20)
    return stub.craft, list
end

-- Runs work() and returns how often the whole list was read, how often a recipe you
-- don't know was asked about, and how often one you know was.
local function reads(ns, work)
    local whole, unknown, known = 0, 0, 0
    local read, info = ns.Data.Read, C_TradeSkillUI.GetRecipeInfo
    ns.Data.Read = function(...) whole = whole + 1; return read(...) end
    C_TradeSkillUI.GetRecipeInfo = function(id, ...)
        local r = info(id, ...)
        if r and r.learned then known = known + 1 else unknown = unknown + 1 end
        return r
    end
    local ok, err = pcall(work)
    ns.Data.Read, C_TradeSkillUI.GetRecipeInfo = read, info
    if not ok then error(err, 0) end
    return whole, unknown, known
end

T.test("craft speed: a skill point asks once about each recipe you know and never about the others", function()
    local ns, list = open()
    list[1].difficulty = 1   -- the hood, orange to yellow
    local whole, unknown, known = reads(ns, function()
        PW.SkillUp()
        stub.FireEvent("SKILL_LINES_CHANGED")
        frame(3)
    end)
    T.eq(whole .. " / " .. unknown .. " / " .. known, "0 / 0 / 34")
    T.eq(ns.List.data.byID[101].difficulty, 1)
    frame(60)
    T.rgb({ ns.List.lines[101].name:GetTextColor() }, ns.Data.Color(1), "its name took the new color")
    T.eq(ns.List.data.prof.skill, 149)
    -- The next list event with nothing moved asks nothing.
    local _, _, again = reads(ns, function() stub.FireEvent("TRADE_SKILL_LIST_UPDATE"); frame(3) end)
    T.eq(again, 0)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("craft speed: a skill point with the materials it used moves the counts too", function()
    local ns = open()
    PW.state.bags[4306] = 4
    PW.SkillUp()
    frame(60)
    T.eq(ns.List.lines[102].value:GetText(), "1")
    T.eq(ns.List.lines[1002].value:GetText(), "2")
end)

T.test("craft speed: a recipe the new skill unlocks, or locks, shows it", function()
    local ns, list = open()
    list[2].disabled = "Needs more skill."
    PW.SkillUp()
    frame(60)
    local r = ns.List.data.byID[102]
    T.eq(r.disabled, true)
    T.eq(r.disabledWhy, "Needs more skill.")
    T.rgb({ ns.List.lines[102].name:GetTextColor() }, DaylightUI.Style.INK.OFF)
    list[2].disabled = nil
    PW.SkillUp()
    frame(60)
    T.falsy(r.disabled)
    T.rgb({ ns.List.lines[102].name:GetTextColor() }, ns.Data.Color(1))
end)

T.test("craft speed: with Skill-ups on, a recipe with nothing left to teach leaves the list", function()
    local ns, list = open()
    ns.List.pane.skill:Click()
    frame(3)
    T.truthy(ns.List.lines[102] and ns.List.lines[102]:IsShown())
    list[2].difficulty = 3
    PW.SkillUp()
    frame(10)
    T.isnil(ns.List.lines[102])
end)

T.test("craft speed: a recipe learned with the skill point joins the list", function()
    local ns, list = open()
    T.isnil(ns.List.lines[1001])
    list[6].learned = true
    PW.SkillUp()
    stub.FireEvent("NEW_RECIPE_LEARNED", 1001)
    frame(10)
    T.truthy(ns.List.lines[1001] and ns.List.lines[1001]:IsShown())
    -- One gone from what you know is noticed without an event.
    list[6].learned = false
    PW.SkillUp()
    frame(10)
    T.isnil(ns.List.lines[1001])
end)
