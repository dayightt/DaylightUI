local stub = require("stub")

-- The border glow in a fight: a locked aura button is never touched (its line
-- lights up once the restriction lifts, and it never gets a halo), and a
-- secret aggro flag turns a tile's glow with no texture made mid-fight.

local function sites()
    local out = {}
    for site, n in pairs(stub.lockSites or {}) do out[#out + 1] = string.format("%4d  %s", n, site) end
    table.sort(out)
    return "\n" .. table.concat(out, "\n")
end

local function shown(set)
    if not set then return false end
    for _, t in pairs(set) do if t:IsShown() then return true end end
    return false
end

local BLUE = { 0.184, 0.420, 1.000 }
local function blueGlow(DUI)
    DUI:Set("general", "glowColor", "custom")
    DUI:Set("general", "glowCustom", { BLUE[1], BLUE[2], BLUE[3] })
end
local function lineColor(s)
    local r, g, b = s.border.TOP:GetVertexColor()
    return { r, g, b }
end

T.test("turned on in a PvP match: locked aura buttons wait for AfterRestrictions", function()
    local _, ns = stub.Load({ module = true })
    local DUI = DaylightUI
    blueGlow(DUI)
    stub.RunTimers()
    local btn = ns.auras.buffs.__groups.buffs.button
    local s = DUI.Style.GetShell(btn)
    T.truthy(s and s.lean, "a target buff wears a lean shell")
    local plain = lineColor(s)
    local regions = s:GetNumRegions()
    stub.SetRestriction("PvPMatch", true)
    DUI:Set("general", "glow", "soft")
    stub.RunTimers()
    T.eq(stub.lockErrors, 0, sites())
    T.rgb(lineColor(s), plain, "a locked button is left as it was")
    stub.SetRestriction("PvPMatch", false)
    stub.RunTimers()
    T.rgb(lineColor(s), BLUE, "its line lights up once the match ends")
    T.eq(s:GetNumRegions(), regions, "and no halo is made on a small icon")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("aura buttons made while the glow is on are lit inside initializeFrame, with no halo", function()
    local DUI = stub.Load()
    blueGlow(DUI)
    DUI:Set("general", "glow", "neon")
    stub.RunTimers()
    stub.SetRestriction("PvPMatch", true)
    local c = CreateFrame("AuraContainer", nil, UIParent)
    local made
    c:AddAuraGroup("g", "HELPFUL", { initializeFrame = function(btn)
        btn:SetSize(30, 30)
        made = DUI.Style.Shell(btn, { lean = true, borderPx = 1, noBackground = true, noBevel = true })
    end })
    stub.RunTimers()
    T.eq(stub.lockErrors, 0, sites())
    T.truthy(made, "the button got its shell")
    T.rgb(lineColor(made), BLUE, "its line is lit as it is made")
    T.falsy(made.glow and (made.glow.wide or made.glow.tight or made.glow.core), "no halo, no core on a small icon")
end)

T.test("secret aggro flips a raid tile's glow by alpha, nothing is created under restrictions", function()
    local DUI, ns = stub.Load({ module = true })
    DUI:Set("general", "glow", "neon")
    stub.RunTimers()
    local tiles = {}
    for i = 1, 40 do
        local b = CreateFrame("Button", "DaylightUIRaidHeaderUnitButtonG" .. i, ns.Raid.header)
        local unit = "raid" .. i
        b:SetAttribute("unit", unit)
        stub.units[unit] = { name = "Raider" .. i, isPlayer = true, class = "PRIEST", health = 10, maxHealth = 10 }
        ns.Raid.header.initialConfigFunction(ns.Raid.header, b:GetName())
        tiles[i] = b
    end
    stub.RunTimers()
    local before = {}
    for i, b in ipairs(tiles) do
        local s = DUI.Style.GetShell(b)
        T.truthy(s.glow and s.glow.alarm, "tile " .. i .. ": its alarm ring is ready before the pull")
        before[i] = s:GetNumRegions()
    end
    -- The pull: a boss, threat secret, aggro jumping between tiles.
    stub.SetRestriction("PvPMatch", true)
    local red = ns.UF.THREAT_COLORS.aggro
    for round = 1, 3 do
        for i, b in ipairs(tiles) do
            ns.UF.ApplyThreat(b, nil, stub.Secret((i + round) % 3 == 0))
        end
    end
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
    for i, b in ipairs(tiles) do
        local s = DUI.Style.GetShell(b)
        T.eq(s:GetNumRegions(), before[i], "tile " .. i .. ": no texture made in the fight")
        local w, a = s.glow.wide.TOP.__alphaFromBoolean, s.glow.alarm.TOP.__alphaFromBoolean
        T.truthy(w and a, "tile " .. i .. ": the client picks the ring")
        T.eq(w[2], 0, "resting ring hides on aggro")
        T.eq(a[3], 0, "alarm ring hides without it")
        local r, g, bb = s.glow.alarm.TOPLEFT:GetVertexColor()
        T.rgb({ r, g, bb }, red, "the alarm ring is the aggro color")
    end
    -- Threat dropped: back to the resting ring.
    for _, b in ipairs(tiles) do ns.UF.ApplyThreat(b, nil, nil) end
    for i, b in ipairs(tiles) do
        local s = DUI.Style.GetShell(b)
        T.falsy(shown(s.glow.alarm), "tile " .. i .. ": the alarm ring is put away")
    end
    stub.SetRestriction("PvPMatch", false)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)
