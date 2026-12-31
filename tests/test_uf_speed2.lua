local stub = require("stub")

-- More work the unit frames did that a player never saw: a raid tile's dispel
-- buttons styled twice, and a boss's threat painted again on every update.

local function login(game)
    local DUI, ns = stub.Load({ game = game, module = true })
    stub.RunTimers()
    return DUI, ns
end

local function tile(ns, unit)
    local h = ns.Raid.header
    stub.units[unit] = { name = "Teft", isPlayer = true, class = "WARRIOR", health = 60, maxHealth = 80 }
    local b = CreateFrame("Button", h:GetName() .. "UnitButton1", h)
    b:SetAttribute("unit", unit)
    h.initialConfigFunction(h, b:GetName())
    stub.RunTimers()
    return b
end

-- Counts calls of t[name] until the returned function is called.
local function count(t, name)
    local real, n = t[name], 0
    t[name] = function(...)
        n = n + 1
        return real(...)
    end
    return function()
        t[name] = real
        return n
    end
end

for _, game in ipairs({ "forever", "retail" }) do
    local G = game == "retail" and "retail" or nil

    T.test("speed: " .. game .. ", a new raid tile styles each dispel button once", function()
        local _, ns = login(G)
        local real, times = ns.GroupParts.StyleGlowParts, {}
        ns.GroupParts.StyleGlowParts = function(btn, ...)
            times[btn] = (times[btn] or 0) + 1
            return real(btn, ...)
        end
        local b = tile(ns, "raid3")
        T.truthy(#b.glowBtns > 0, "the tile has glow buttons")
        for i, btn in ipairs(b.glowBtns) do T.eq(times[btn], 1, "button " .. i) end
        -- The same layout again has nothing to do.
        local n = count(ns.GroupParts, "StyleDispelButton")
        ns.GroupParts.LayoutDispel(b, b.dispelCfg)
        T.eq(n(), 0, "laid out again unchanged")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)

    T.test("speed: " .. game .. ", a dispel setting, a color, the softness and a resize still reach every button", function()
        local DUI, ns = login(G)
        local b = tile(ns, "raid3")
        local all = #b.glowBtns + #b.dispelBtns
        local function restyled(what, change)
            change()
            local n = count(ns.GroupParts, "StyleDispelButton")
            ns.GroupParts.LayoutDispel(b, b.dispelCfg)
            T.eq(n(), all, what)
        end
        local cfg = {}
        for k, v in pairs(b.dispelCfg) do cfg[k] = v end
        b.dispelCfg = cfg
        restyled("the glow off", function() cfg.dispelGlow = not cfg.dispelGlow end)
        restyled("the glow back", function() cfg.dispelGlow = not cfg.dispelGlow end)
        restyled("the border", function() cfg.dispelHighlight = cfg.dispelHighlight == "border" and "tint" or "border" end)
        restyled("a dispel color", function() ns.Auras.DISPEL_COLORS.Magic = { 1, 0.5, 0 } end)
        restyled("the softness", function() DUI.DB.General().softness = 0.05 end)
        restyled("the tile's height", function() b:SetHeight(b:GetHeight() + 9) end)
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("speed: a dispel change made in a battleground reaches the buttons once they unlock", function()
    local _, ns = login()
    local b = tile(ns, "raid3")
    stub.SetRestriction("PvPMatch", true)
    local n = count(ns.GroupParts, "StyleDispelButton")
    local cfg = {}
    for k, v in pairs(b.dispelCfg) do cfg[k] = v end
    cfg.dispelGlow = not cfg.dispelGlow
    ns.GroupParts.LayoutDispel(b, cfg)
    T.eq(n(), 0, "locked: left alone")
    n = count(ns.GroupParts, "StyleDispelButton")
    stub.SetRestriction("PvPMatch", false)
    stub.RunTimers()
    T.eq(n(), #b.glowBtns + #b.dispelBtns)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("speed: registering a dispel edge softens no color it already has", function()
    local DUI, ns = login()
    local btn = CreateFrame("AuraButton", nil, UIParent)
    ns.Auras.RegisterDispelEdge(btn, btn:CreateTexture())
    local n = count(DUI.Style, "Soften")
    for _ = 1, 20 do ns.Auras.RegisterDispelEdge(btn, btn:CreateTexture()) end
    T.eq(n(), 0)
end)

-- A boss's numbers are secret, its state is not.
local function boss(level)
    stub.units.target = { name = "Ragnaros", canAttack = true, boss = true, health = 80, maxHealth = 100, level = -1 }
    stub.inGroup = true
    stub.SetRestriction("Encounter", true)
    DaylightUI.Threat.Level = function() return level[1] end
    _G.UnitDetailedThreatSituation = function() return stub.Secret(true), stub.Secret(3), stub.Secret(90), stub.Secret(90), stub.Secret(5000) end
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.RunTimers()
end

T.test("speed: a boss's threat is painted once per change, not once per update", function()
    local _, ns = login()
    local level = { "aggro" }
    boss(level)
    local f = ns.frames.target
    local painted = count(ns.UF, "ApplyThreat")
    local tag = count(ns.UF, "ShowThreatTag")
    for _ = 1, 20 do ns.UF.UpdateThreat(f) end
    T.truthy(painted() <= 1, "one look, one paint")
    T.eq(tag(), 20, "the secret percent is handed over every time")
    painted = count(ns.UF, "ApplyThreat")
    level[1] = "warn"; ns.UF.UpdateThreat(f)
    level[1] = "safe"; ns.UF.UpdateThreat(f)
    level[1] = "aggro"; ns.UF.UpdateThreat(f)
    T.eq(painted(), 3, "each change is painted at once")
    -- With no plain state, the secret answer goes to the client every time.
    level[1] = nil
    painted = count(ns.UF, "ApplyThreat")
    for _ = 1, 3 do ns.UF.UpdateThreat(f) end
    T.eq(painted(), 3)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("speed: painting a gradient bar in the colors it has rebuilds nothing over it", function()
    local DUI = login()
    local Style, Gradients = DUI.Style, DUI.Gradients
    local bar = Style.Bar(UIParent)
    local ways = {
        pair = function() Gradients.Paint(bar, "MAGE") end,
        ["from one color"] = function() Gradients.PaintFrom(bar, { 0.2, 0.6, 1 }) end,
        accent = function() Style.PaintAccentBar(bar) end,
        ["two stops"] = function() Style.PaintBarStops(bar, { { 1, 0, 0 }, { 0, 0, 1 } }) end,
    }
    DUI:Set("general", "accent", "classGradient")
    stub.RunTimers()
    for what, paint in pairs(ways) do
        Style.SetBarColor(bar, 0.1, 0.2, 0.3)
        local n = count(DUI.BarFx, "Painted")
        paint()
        T.eq(n(), 1, what .. ": new colors count once")
        n = count(DUI.BarFx, "Painted")
        paint()
        T.eq(n(), 0, what .. ": the same again is nothing new")
        n = count(DUI.BarFx, "Painted")
        Style.SetBarColor(bar, 0.1, 0.2, 0.3)
        T.eq(n(), 1, what .. ": a flat color after it still counts")
    end
end)

T.test("speed: asking which aura filters the client takes dresses no buttons", function()
    local real, sweeps = nil, 0
    local _, ns = stub.Load({ module = true, login = false, before = function()
        real = CreateFrame
        _G.CreateFrame = function(kind, ...)
            if kind == "Cooldown" then sweeps = sweeps + 1 end
            return real(kind, ...)
        end
    end })
    _G.CreateFrame = real
    T.truthy(ns.Auras, "the unit frames are loaded")
    T.eq(sweeps, 0, "aura buttons dressed while loading")
end)

T.test("speed: retail, a tile's defensive light is laid once, and follows its color", function()
    local _, ns = login("retail")
    local real, times = ns.GroupParts.StyleDefensive, 0
    ns.GroupParts.StyleDefensive = function(...) times = times + 1; return real(...) end
    local b = tile(ns, "raid3")
    T.truthy(#b.defBtns > 0)
    T.eq(times, #b.defBtns, "once each")
    local cfg = b.group:Config()
    ns.GroupParts.LayoutDefensive(b, cfg)
    T.eq(times, #b.defBtns, "unchanged")
    cfg.auras.defensives.edgeColor = { 0, 1, 0 }
    ns.GroupParts.LayoutDefensive(b, cfg)
    T.eq(times, 2 * #b.defBtns, "a new color")
    local r, g = b.defBtns[1].highlight.strips[1]:GetVertexColor()
    T.near(r, 0, 0.01); T.near(g, 1, 0.01)
end)

-- A target picked with none before it comes in twice at one moment: the target
-- event, then the unit watch showing the frame on the same frame's update
-- (SecureStateDriver.lua: the event only sets the watch's timer to 0). Each
-- drew the whole frame, portrait included.
for _, game in ipairs({ "forever", "retail" }) do
    local G = game == "retail" and "retail" or nil
    local MINER = { name = "Kobold Miner", guid = "Creature-1", isPlayer = false, reaction = 2, level = 30, health = 50, maxHealth = 100 }
    local WHELP = { name = "Whelp", guid = "Creature-2", isPlayer = false, reaction = 2, level = 31, health = 20, maxHealth = 100 }

    local function copy(t, guid)
        local c = {}
        for k, v in pairs(t) do c[k] = v end
        if guid then c.guid = guid end
        return c
    end
    -- The event, then the watch, as the game runs them.
    local function pick(unit, theirs)
        stub.units.target, stub.units.targettarget = unit, theirs
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.UnitWatch()
    end
    -- How often each frame is drawn in full (its portrait is only in that pass).
    local function paints(ns)
        local real, n = ns.UF.UpdatePortrait, {}
        ns.UF.UpdatePortrait = function(f, ...)
            n[f] = (n[f] or 0) + 1
            return real(f, ...)
        end
        return n
    end
    local function world()
        local _, ns = login(G)
        stub.units.target, stub.units.targettarget = nil, nil
        stub.UnitWatch()
        local f, tot = ns.frames.target, ns.frames.targettarget
        T.falsy(f:IsShown(), "no target, no frame")
        T.falsy(tot:IsShown(), "nor its target's")
        stub.Advance(1)
        return ns, f, tot
    end
    local function shows(f, unit, what)
        T.truthy(f:IsShown(), what .. ": shown")
        T.eq(f.nameText:GetText(), unit.name, what .. ": its name")
        T.eq(stub.Plain(f.health:GetValue()), unit.health, what .. ": its health")
    end

    T.test("speed: " .. game .. ", a target picked from none is painted once, and so is its target", function()
        local ns, f, tot = world()
        local n = paints(ns)
        pick(copy(MINER), copy(WHELP))
        shows(f, MINER, "the target")
        shows(tot, WHELP, "its target")
        T.truthy(f.arriving, "the target still arrives with its fill growing")
        T.eq(n[f], 1, "the target's paints")
        T.eq(n[tot], 1, "its target's paints")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)

    T.test("speed: " .. game .. ", a target picked while the last one still leaves is painted once", function()
        local ns, f = world()
        pick(copy(MINER))
        stub.Advance(1)
        -- In a fight the frame can't hide, so it waits out of sight.
        stub.EnterCombat()
        pick(nil)
        T.truthy(f.gone and f:IsShown(), "on its way out")
        stub.Advance(1)
        local n = paints(ns)
        pick(copy(WHELP))
        shows(f, WHELP, "the new target")
        T.falsy(f.gone, "back for good")
        T.eq(n[f], 1, "paints")
        stub.LeaveCombat()
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)

    T.test("speed: " .. game .. ", a swap from mob to mob is still painted, two in one moment too", function()
        local ns, f = world()
        pick(copy(MINER))
        local n = paints(ns)
        -- No time passes, so the first pick's paint can't stand in for these.
        pick(copy(WHELP))
        T.eq(n[f], 1, "the swap")
        shows(f, WHELP, "the second mob")
        pick(copy(MINER))
        T.eq(n[f], 2, "and back")
        shows(f, MINER, "the first mob again")
        -- The same mob with new health, by the event alone.
        local hurt = copy(MINER)
        hurt.health = 12
        pick(hurt)
        shows(f, hurt, "the same mob, hurt")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)

    T.test("speed: " .. game .. ", a target with a hidden GUID is painted, whoever it is by the time the frame shows", function()
        local ns, f = world()
        local n = paints(ns)
        pick(copy(MINER, stub.Secret("Player-A")))
        T.truthy((n[f] or 0) >= 1, "painted")
        shows(f, MINER, "a hidden GUID")
        pick(copy(WHELP, stub.Secret("Player-B")))
        shows(f, WHELP, "a swap at the same moment")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))

        -- Someone else by the time the watch looks.
        for _, hidden in ipairs({ true, false }) do
            ns, f = world()
            stub.units.target = copy(MINER, hidden and stub.Secret("Player-A") or nil)
            stub.FireEvent("PLAYER_TARGET_CHANGED")
            stub.units.target = copy(WHELP, hidden and stub.Secret("Player-B") or nil)
            stub.UnitWatch()
            shows(f, WHELP, hidden and "hidden GUIDs" or "plain GUIDs")
            T.eq(#stub.errors, 0, tostring(stub.errors[1]))
        end
    end)

    T.test("speed: " .. game .. ", a target frame shown again later is painted again", function()
        local ns, f = world()
        pick(copy(MINER))
        f:Hide()
        stub.Advance(1)
        stub.units.target.health = 33
        local n = paints(ns)
        f:Show()
        T.eq(n[f], 1, "shown with no target event")
        T.eq(stub.Plain(f.health:GetValue()), 33, "the health it has now")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end
