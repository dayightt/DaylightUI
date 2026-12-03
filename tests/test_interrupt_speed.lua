-- DUI.Interrupt in a fight: how often the cast bars are told to redraw their
-- interrupt mark, and how much a redraw costs.

local stub = require("stub")

-- A warrior in berserker stance with Pummel, its cooldown as cd says.
local savedCooldown
local function load(cd)
    local DUI = stub.Load({ before = function()
        stub.units.player = { name = "Me", class = "WARRIOR", isPlayer = true }
    end })
    stub.RunTimers()
    stub.knownSpells = { [6552] = true }
    _G.GetShapeshiftForm = function() return 3 end
    savedCooldown = _G.C_Spell.GetSpellCooldown
    _G.C_Spell.GetSpellCooldown = function()
        if cd.secret then
            return { isActive = true, isEnabled = true, startTime = stub.Secret(1), duration = stub.Secret(10) }
        end
        return { isActive = cd.on == true, isEnabled = true, startTime = cd.on and 1 or 0, duration = cd.on and 10 or 0 }
    end
    stub.FireEvent("SPELLS_CHANGED")
    return DUI
end

local function done()
    _G.C_Spell.GetSpellCooldown = savedCooldown
    stub.knownSpells = {}
    _G.GetShapeshiftForm = nil
end

T.test("interrupt: a burst of secret cooldown events in one frame tells the cast bars at once, then once more", function()
    local cd = { secret = true }
    local DUI = load(cd)
    local told = 0
    DUI.On("InterruptChanged", function() told = told + 1 end)
    stub.RunTimers()
    stub.Advance(0.1)
    told = 0
    for _ = 1, 6 do stub.FireEvent("SPELL_UPDATE_COOLDOWN") end
    T.eq(told, 1, "the first of the frame goes out right away")
    stub.RunTimers()
    T.eq(told, 2, "the other five fold into one on the next frame")
    stub.Advance(0.1)
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    T.eq(told, 3, "a new frame's first event goes out right away again")
    stub.RunTimers()
    T.eq(told, 3, "nothing left over")
    done()
end)

T.test("interrupt: a plain change is still told at once, even in a secret burst's frame", function()
    local cd = { secret = true }
    local DUI = load(cd)
    local told = 0
    DUI.On("InterruptChanged", function() told = told + 1 end)
    stub.RunTimers()
    stub.Advance(0.1)
    told = 0
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    cd.secret, cd.on = false, false
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    T.eq(told, 2, "ready again: told without waiting")
    stub.RunTimers()
    T.eq(told, 2, "the folded event sees nothing new")
    done()
end)

T.test("interrupt: placing the mark again on the same bar moves its values, not its anchors", function()
    local DUI = load({})
    local I = DUI.Interrupt
    local bar = CreateFrame("StatusBar", nil, UIParent)
    bar:SetSize(200, 12)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    local m = I.NewMark(bar)
    local points = 0
    for _, r in ipairs({ m.clip, m.tick }) do
        local real = r.SetPoint
        r.SetPoint = function(...)
            points = points + 1
            return real(...)
        end
    end
    I.PlaceMark(m, 0, 3, 1, false)
    T.eq(points, 7, "the first time: clip and tick anchored")
    T.eq(m.clip:GetNumPoints(), 4)
    T.eq(m.tick:GetNumPoints(), 3)
    points = 0
    I.PlaceMark(m, 10, 13, 12, false)
    T.eq(points, 0, "the same bar again: no anchoring")
    T.eq(stub.Plain(m.probe:GetValue()), 12, "the ready time still moves")
    local lo, hi = m.probe:GetMinMaxValues()
    T.eq(stub.Plain(lo), 10); T.eq(stub.Plain(hi), 13)
    I.PlaceMark(m, 10, 13, 12, true)
    T.eq(points, 7, "a channel drains the other way: laid out again")
    local _, rel, relPoint = m.tick:GetPoint(3)
    T.truthy(rel == m.probe:GetStatusBarTexture() and relPoint == "LEFT", "the tick sits on the probe's far edge")
    done()
end)
