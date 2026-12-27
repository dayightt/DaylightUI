-- A boss fight's timeline and warnings for the fake game: C_EncounterTimeline and
-- C_EncounterWarnings the way both games answer (their API docs, and
-- Blizzard_EncounterTimeline and Blizzard_EncounterWarnings). Use inside
-- stub.Load's `before`: BW.Install().
--   BW.Add{ name, time, icon }  an ability comes, returns its id
--   BW.Tick(seconds)            time passes; one that runs out finishes
--   BW.Warn{ text, caster, target }
local stub = require("stub")

local W = {}

W.EVENT = { Active = 0, Paused = 1, Finished = 2, Canceled = 3 }

-- What the docs mark secret in a boss fight; id, source and the times never are.
local HIDDEN = { spellName = true, spellID = true, iconFileID = true, icons = true, severity = true, isApproximate = true }

local function shown(info)
    local out = {}
    for k, v in pairs(info) do out[k] = W.fight and HIDDEN[k] and stub.Secret(v) or v end
    return out
end

local function color(r, g, b)
    if W.fight then r, g, b = stub.Secret(r), stub.Secret(g), stub.Secret(b) end
    return { r = r, g = g, b = b, GetRGB = function() return r, g, b end }
end

local function gameFrame(name)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(100, 40)
    return f
end

function W.Install(opts)
    opts = opts or {}
    W.events, W.next, W.fight, W.asked, W.sounds, W.said = {}, 1, false, 0, {}, {}
    W.available = opts.available ~= false
    W.cvars = { encounterTimelineEnabled = "1", encounterWarningsEnabled = "1", combatWarningsEnabled = "1", encounterWarningsLevel = "0",
        encounterTimelineIconographyEnabled = "1" }
    for k, v in pairs(opts.cvars or {}) do W.cvars[k] = v end
    Enum.EncounterTimelineEventState = W.EVENT
    Enum.EncounterTimelineTrack = { Queued = 0, Short = 1, Medium = 2, Long = 3, Indeterminate = 4 }
    Enum.EncounterTimelineViewType = { None = 0, Timeline = 1, Bars = 2 }
    _G.Constants = _G.Constants or {}
    Constants.EncounterTimelineIconMasks = { EncounterTimelineTankAlertIcons = 128, EncounterTimelineHealerAlertIcons = 256,
        EncounterTimelineDamageAlertIcons = 512, EncounterTimelineDeadlyIcons = 1, EncounterTimelineDispelIcons = 124,
        EncounterTimelineEnrageIcons = 2, EncounterTimelineAllIcons = 1023, EncounterTimelineRoleIcons = 896,
        EncounterTimelineOtherIcons = 127, EncounterTimelineNoIcons = 0 }
    local old = {}
    local function put(t, k, v) old[#old + 1] = { t, k, rawget(t, k) }; t[k] = v end
    local cv = _G.C_CVar or {}
    put(_G, "C_CVar", setmetatable({
        GetCVar = function(k) if W.cvars[k] then return W.cvars[k] end return cv.GetCVar and cv.GetCVar(k) end,
        GetCVarBool = function(k) if W.cvars[k] then return W.cvars[k] == "1" end return cv.GetCVarBool and cv.GetCVarBool(k) end,
        SetCVar = function(k, v) if W.cvars[k] then W.cvars[k] = tostring(v) return true end return cv.SetCVar and cv.SetCVar(k, v) end,
        GetCVarBitfield = function(k, i)
            if k == "encounterTimelineIconographyHiddenMask" then return W.hidden ~= nil and W.hidden[i] == true end
            return cv.GetCVarBitfield and cv.GetCVarBitfield(k, i)
        end,
    }, { __index = cv }))
    -- "RequiresValidTimelineEvent": a gone event answers with nothing at all.
    local function of(fn)
        return function(id, ...)
            if issecretvalue(id) then error("secret argument refused", 2) end
            W.asked = W.asked + 1
            local e = W.events[id]
            if e then return fn(e, ...) end
        end
    end
    put(_G, "C_EncounterTimeline", {
        IsFeatureAvailable = function() return W.available end,
        IsFeatureEnabled = function() return W.available and W.cvars.encounterTimelineEnabled == "1" and W.cvars.combatWarningsEnabled == "1" end,
        GetEventHighlightTime = function() return 5 end,
        GetEventList = function() local t = {}; for id in pairs(W.events) do t[#t + 1] = id end; return t end,
        GetEventInfo = of(function(e) return shown(e.info) end),
        GetEventState = of(function(e) return e.state end),
        GetEventTrack = of(function(e) return e.track end),
        GetEventTimeRemaining = of(function(e) return W.hideTimes and stub.Secret(e.left) or e.left end),
        IsEventBlocked = of(function(e) return e.blocked end),
        GetEventColor = of(function() return color(0.9, 0.3, 0.3) end),
        SetEventIconTextures = of(function(e, mask, textures)
            for _, t in ipairs(textures) do assert(t.SetTexture, "a texture") end
            e.marks = e.marks or {}
            e.marks[#e.marks + 1] = mask
        end),
        SetViewType = function() error("the view stays the game's: its own code breaks on None") end,
    })
    put(_G, "C_EncounterWarnings", {
        IsFeatureAvailable = function() return W.available end,
        IsFeatureEnabled = function() return W.available and W.cvars.encounterWarningsEnabled == "1" end,
        PlaySound = function(s) W.sounds[#W.sounds + 1] = s end,
    })
    put(_G, "C_InstanceEncounter", { IsEncounterInProgress = function() return W.fight end,
        ShouldShowTimelineForEncounter = function() return W.fight end })
    put(_G, "C_ColorUtil", setmetatable({ WrapTextInColor = function(text, c)
        assert(type(c) == "table", "a color")
        return stub.Secret("|cff" .. stub.Plain(text) .. "|r")
    end }, { __index = _G.C_ColorUtil }))
    for _, n in ipairs({ "EncounterTimeline", "CriticalEncounterWarnings", "MediumEncounterWarnings", "MinorEncounterWarnings" }) do
        put(_G, n, gameFrame(n))
    end
    put(_G, "GameTooltip", CreateFrame("GameTooltip", "GameTooltip", UIParent))
    GameTooltip.IsOwned = function(t, f) return t:IsShown() and t.owner == f end
    GameTooltip.SetOwner = function(t, f, at) t.owner, t.ownAnchor = f, at end
    GameTooltip.SetSpellByID = function(t, spell) t.spell = stub.Plain(spell) end
    GameTooltip:Hide()
    put(_G, "GameTooltip_SetDefaultAnchor", function(t, f) t:SetOwner(f) end)
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        for i = #old, 1, -1 do old[i][1][old[i][2]] = old[i][3] end
        Enum.EncounterTimelineEventState, Enum.EncounterTimelineTrack, Enum.EncounterTimelineViewType = nil, nil, nil
        if _G.Constants then Constants.EncounterTimelineIconMasks = nil end
    end
end

function W.Fight(on)
    W.fight = on
    if on then stub.EnterCombat() else stub.LeaveCombat() end
    stub.SetRestriction("Encounter", on)
    stub.FireEvent("ENCOUNTER_STATE_CHANGED", on)
end

function W.Add(o)
    local id = W.next
    W.next = id + 1
    W.events[id] = { left = o.time, state = o.state or 0, track = o.track or 1, blocked = o.blocked == true, info = { id = id, source = o.source or 0,
        spellName = o.name, spellID = 1000 + id, iconFileID = o.icon or 136201, duration = o.time, maxQueueDuration = 0, icons = 1,
        severity = 1, isApproximate = false } }
    stub.FireEvent("ENCOUNTER_TIMELINE_EVENT_ADDED", shown(W.events[id].info))
    stub.FireEvent("ENCOUNTER_TIMELINE_STATE_UPDATED")
    return id
end

function W.State(id, state)
    W.events[id].state = W.EVENT[state]
    stub.FireEvent("ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED", id)
    if state == "Finished" or state == "Canceled" then
        W.events[id] = nil
        stub.FireEvent("ENCOUNTER_TIMELINE_EVENT_REMOVED", id)
    end
end

function W.Set(id, key, value, event)
    W.events[id][key] = value
    stub.FireEvent("ENCOUNTER_TIMELINE_EVENT_" .. event, id)
end

function W.Frames(n)
    for _ = 1, n or 30 do
        local d = DaylightUI.Motion.Driver()
        if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.05) end
        local v = DaylightUI.BossTimeline.Live()
        if v and v.frame:GetScript("OnUpdate") and v.frame:IsVisible() then stub.RunOnUpdate(v.frame, 0.05) end
    end
    stub.RunTimers()
end

function W.Tick(seconds)
    for _, e in pairs(W.events) do if e.state == 0 then e.left = math.max(0, e.left - seconds) end end
    W.Frames()
end

function W.Warn(o)
    local S = stub.Secret
    stub.FireEvent("ENCOUNTER_WARNING", { text = S(o.text or "%s is coming for %s!"), casterGUID = S("Creature-1"), casterName = S(o.caster or "Shadow Crash"),
        targetGUID = S("Player-1"), targetName = S(o.target or "Navani"), iconFileID = S(136201), tooltipSpellID = S(1234), isDeadly = S(o.deadly == true),
        color = { GetRGB = function() return S(1), S(0.6), S(0.5) end }, duration = o.time or 4, severity = o.severity or 2,
        shouldPlaySound = o.sound ~= false, shouldShowChatMessage = o.chat == true, shouldShowWarning = o.show ~= false })
end

return W
