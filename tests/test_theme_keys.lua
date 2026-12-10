-- Which settings a theme may set. tests/theme_keys.lua classes every setting:
-- L look, S size, D design (a theme's), P position, B behavior (the player's).
local stub = require("stub")

local ALL = { module = true, actionbars = true, buffs = true, skins = true, bags = true, nameplates = true,
    tooltip = true, procs = true, qol = true, auctionhouse = true, chat = true, infopanel = true, quests = true }
local KEYS = dofile("tests/theme_keys.lua")

local function settle()
    stub.RunTimers()
    stub.RunTimers()
end

local function leaves(t, prefix, out)
    for k, v in pairs(t) do
        local path = prefix and (prefix .. "." .. tostring(k)) or tostring(k)
        if type(v) ~= "table" then out[path] = true
        elseif next(v) ~= nil then
            local numbers = true
            for i, x in pairs(v) do
                if type(i) ~= "number" or type(x) ~= "number" then numbers = false break end
            end
            if numbers then out[path] = true else leaves(v, path, out) end
        end
    end
    return out
end

T.test("theme keys: every setting is classed, and nothing classed is gone", function()
    local DUI = stub.Load(ALL)
    local missing, gone = {}, {}
    for _, scope in ipairs(DUI.DB.Scopes()) do
        local have = leaves(DUI.DB.Defaults(nil, scope), nil, {})
        local known = KEYS[scope] or {}
        for path in pairs(have) do
            if not known[path] then missing[#missing + 1] = scope .. " " .. path end
        end
        for path in pairs(known) do
            if not have[path] then gone[#gone + 1] = scope .. " " .. path end
        end
    end
    table.sort(missing) table.sort(gone)
    T.eq(#missing, 0, "not in tests/theme_keys.lua (look or behavior?): " .. table.concat(missing, ", ", 1, math.min(#missing, 12)))
    T.eq(#gone, 0, "in tests/theme_keys.lua but no longer a setting: " .. table.concat(gone, ", ", 1, math.min(#gone, 12)))
end)

T.test("theme keys: a theme may set every look, size and design setting and no position or behavior", function()
    local DUI = stub.Load(ALL)
    local wrong, n = {}, 0
    for scope, list in pairs(KEYS) do
        for path, class in pairs(list) do
            n = n + 1
            local want = class == "L" or class == "S" or class == "D"
            if DUI.Themes.Allowed(scope, path) ~= want then
                wrong[#wrong + 1] = scope .. " " .. path .. " (" .. class .. ")"
            end
        end
    end
    table.sort(wrong)
    T.truthy(n > 7000, "the whole list was walked")
    T.eq(#wrong, 0, #wrong .. " wrong: " .. table.concat(wrong, ", ", 1, math.min(#wrong, 15)))
end)

T.test("theme keys: a theme's module look lands, its positions and switches are left out with one chat line each", function()
    local DUI = stub.Load({ module = true, nameplates = true })
    local said = {}
    local print0 = DUI.Print
    DUI.Print = function(text) said[#said + 1] = text end
    DUI.Themes.Register("Dusk", { label = "Dusk",
        settings = { ["sct.outline"] = "THICKOUTLINE", ["sct.enabled"] = false, sct = { streams = { hits = { size = 30, align = "LEFT" } } } },
        modules = { Nameplates = { width = 150, enabled = false, ["fade.alpha"] = 0.2, threat = false } } })
    DUI.Themes.Use("Dusk")
    settle()
    DUI.Print = print0
    local base = DUI.DB.Defaults(nil, "Nameplates")
    T.eq(DUI:Get("Nameplates", "width"), 150)
    T.eq(DUI:Get("Nameplates", "enabled"), base.enabled)
    T.eq(DUI:Get("Nameplates", "threat"), base.threat)
    T.eq(DUI:Get("general", "sct.outline"), "THICKOUTLINE")
    T.eq(DUI:Get("general", "sct.enabled"), DUI.DB.GENERAL_DEFAULTS.sct.enabled)
    T.eq(DUI:Get("general", "sct.streams.hits.size"), 30)
    T.eq(DUI:Get("general", "sct.streams.hits.align"), DUI.DB.GENERAL_DEFAULTS.sct.streams.hits.align)
    T.eq(#said, 5, table.concat(said, " | "))
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)
