-- Loot sparkles: lootable quest objects keep their sparkle. One game setting
-- does it, and a graphics preset turns it off, so it is set again a moment
-- after a preset. If the player changes it by hand, it is theirs from then on.
-- The outline mode is never touched: it also draws the character's Self
-- Highlight outline, and the sparkle shows with the outline on.

local _, ns = ...
local DUI = DaylightUI

local Sparkles = {}
ns.Sparkles = Sparkles
ns.features[#ns.features + 1] = Sparkles

-- The game settings, and the value each needs for the sparkle.
Sparkles.CVARS = {
    outlineModeShowLootEffectWhenDisabled = "1",
}
-- What switching it off puts back when the client can't say its own default.
Sparkles.FALLBACK = { outlineModeShowLootEffectWhenDisabled = "0" }
-- Older versions also turned these off, which took away the Self Highlight
-- outline. Each one still at that "0" gets the player's own value back once.
Sparkles.OUTLINE = { "graphicsOutlineMode", "OutlineEngineMode", "raidGraphicsOutlineMode", "RAIDOutlineEngineMode" }
Sparkles.DELAY = 1   -- seconds after a graphics change: a preset sets many settings at once
-- The game's graphics quality slider writes these after the settings it holds.
Sparkles.PRESETS = { graphicsquality = true, raidgraphicsquality = true }

local watched = {}
for name in pairs(Sparkles.CVARS) do watched[name:lower()] = name end

local mod, applied, pending, preset
local changed = {}

local function get(name)
    if type(GetCVar) ~= "function" then return nil end
    local ok, v = pcall(GetCVar, name)
    return ok and v ~= nil and tostring(v) or nil
end

local function set(name, v)
    if type(SetCVar) == "function" and get(name) ~= v then DUI.SafeCall(SetCVar, name, v) end
end

local function default(name)
    local fn = (C_CVar and C_CVar.GetCVarDefault) or GetCVarDefault
    if type(fn) == "function" then
        local ok, v = pcall(fn, name)
        if ok and v ~= nil then return tostring(v) end
    end
    return Sparkles.FALLBACK[name]
end

local function wanted() return mod and mod.db and mod.db.lootSparkles == true end

-- With `keep`, the player just turned it on, so their old values are saved
-- (ns.KeepCVar) and restored when it's turned off. Nothing saved means the game's default.
-- A setting the player set by hand while this was on is skipped both ways: never
-- taken back, and left as they have it when this is turned off.
local function apply(on, keep)
    applied = on
    if keep then
        for name in pairs(Sparkles.CVARS) do
            ns.SetOwnCVar(name, nil)   -- a fresh yes: the sparkle takes them again
            ns.KeepCVar(name)
        end
    end
    DUI.AfterCombat(function()
        if wanted() ~= on then return end   -- switched again while waiting
        for name, v in pairs(Sparkles.CVARS) do
            if ns.OwnCVar(name) ~= nil then
                if not on then ns.SetOwnCVar(name, nil); ns.GiveBackCVar(name) end
            else
                set(name, on and v or (ns.GiveBackCVar(name) or default(name)))
            end
        end
    end, "qol:sparkles")
end

-- Once the changes settle: a preset gets the sparkle settings again; a setting
-- changed on its own (console, the game's options) is the player's choice.
local function settle()
    pending = false
    local wasPreset = preset
    preset = false
    local names = changed
    changed = {}
    if not wanted() then return end
    if wasPreset then apply(true) return end
    for name in pairs(names) do
        local v = get(name)
        if v ~= nil and v ~= Sparkles.CVARS[name] and ns.OwnCVar(name) == nil then ns.SetOwnCVar(name, v) end
    end
end

local function onCVar(_, name)
    if not wanted() or type(name) ~= "string" then return end
    local key = name:lower()
    if Sparkles.PRESETS[key] then
        preset = true
    elseif watched[key] then
        changed[watched[key]] = true
    else
        return
    end
    if pending then return end
    pending = true
    C_Timer.After(Sparkles.DELAY, settle)
end

-- The outline settings an older version held: the kept value goes back while
-- the setting is still the "0" it wrote, and a value the player set since stays.
local function outlineBack()
    local root = DUI.DB.Root()
    if root.sparkleOutlineBack then return end
    DUI.AfterCombat(function()
        if root.sparkleOutlineBack then return end
        for _, name in ipairs(Sparkles.OUTLINE) do
            local own = ns.OwnCVar(name)
            ns.SetOwnCVar(name, nil)
            local v = ns.GiveBackCVar(name)
            if own == nil and v ~= nil and get(name) == "0" then set(name, v) end
        end
        root.sparkleOutlineBack = true
    end, "qol:sparkleoutline")
end

-- Only acts when the setting changes (or on login while it is on), so a player
-- who never touches it keeps their own game settings.
function Sparkles.Enable(m)
    mod = m
    DUI.RegisterEvent("CVAR_UPDATE", onCVar)
    outlineBack()
    if wanted() then apply(true) else applied = false end
end

function Sparkles.Refresh(m)
    mod = m
    local on = wanted()
    if on ~= applied then apply(on, on) end
end
