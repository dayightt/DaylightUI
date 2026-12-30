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
