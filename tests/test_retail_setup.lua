-- The setup guide on retail asks nothing about parts made for WoW: Forever alone.
local stub = require("stub")

local function asked(game)
    local DUI = stub.Load({ game = game, procs = true, buffs = true, unitframes = true })
    local P = DUI.InstallerPages
    local out = {}
    for _, q in ipairs(P.Questions("tour")) do out[q.id] = q end
    return out, P
end

T.test("retail setup: no question about proc alerts or missing buffs, and no swing timers in the cast bar's words", function()
    local qs, P = asked("retail")
    T.isnil(qs.procs, "proc alerts"); T.isnil(qs.buffReminder, "missing buffs")
    T.falsy(P.Asks(P.Question("procs"))); T.falsy(P.Asks(P.Question("buffReminder")))
    local cast = P.Question("cast")
    for _, p in ipairs(cast.presets) do T.falsy(p.sub:lower():find("swing", 1, true), p.sub) end
    T.truthy(qs.accent or qs.font, "the rest of the tour is still there")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("forever setup: proc alerts, missing buffs and the swing timers are asked about as before", function()
    local qs, P = asked("forever")
    T.truthy(qs.procs); T.truthy(qs.buffReminder)
    local seen = false
    for _, p in ipairs(P.Question("cast").presets) do if p.sub:find("swing timers", 1, true) then seen = true end end
    T.truthy(seen)
end)
