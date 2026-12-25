-- Talking heads (retail): the box with an NPC's face and words at the bottom of
-- the screen, hidden or silenced, each on its own.
--
-- Hidden means the game's frame never hears that a line started. It was never
-- shown, so the alerts that stack above it have no gap to keep and nothing waits
-- for it to close. The frame is also what plays the voice, so with the voice kept
-- it is played from here the way the frame does it.

local _, ns = ...
local DUI = DaylightUI
local isSecret = DUI.IsSecret

local TalkingHead = {}
ns.TalkingHead = TalkingHead
ns.features[#ns.features + 1] = TalkingHead

TalkingHead.FADE = 2000   -- ms the voice takes to fade when a line is cut short, as in the game

local mod, listening, taken, voice

local function hidden() return mod and mod.db and mod.db.hideTalkingHead == true end
local function muted() return mod and mod.db and mod.db.muteTalkingHead == true end

local function stopOurs(fade)
    if voice and type(StopSound) == "function" then StopSound(voice, fade or 0) end
    voice = nil
end

-- The voice the game's own frame is playing.
local function stopGame()
    local f = TalkingHeadFrame
    if f and f.voHandle and type(StopSound) == "function" then StopSound(f.voHandle) end
end

local function speak()
    local T = C_TalkingHead
    if not (T and type(T.GetCurrentLineInfo) == "function") or type(PlaySound) ~= "function" then return end
    local display, _, sound = T.GetCurrentLineInfo()
    if isSecret(display) or isSecret(sound) then return end
    if not display or display == 0 or type(sound) ~= "number" then return end
    DUI.SafeCall(function()
        local played, handle = PlaySound(sound, "Talking Head", true, true)
        if played then voice = handle end
    end)
end

local function onLine()
    stopOurs()
    if hidden() then
        stopGame()   -- a head that was up when this was turned on
        if not muted() then speak() end
    elseif muted() then
        -- The game's frame may hear the line after this does.
        stopGame()
        C_Timer.After(0, function() if muted() then stopGame() end end)
    end
end

local function listen()
    if listening then return end
    listening = true
    DUI.RegisterEvent("TALKINGHEAD_REQUESTED", onLine)
    DUI.RegisterEvent("TALKINGHEAD_CLOSE", function() stopOurs(TalkingHead.FADE) end)
    DUI.RegisterEvent("LOADING_SCREEN_ENABLED", function() stopOurs() end)
    DUI.RegisterEvent("SOUNDKIT_FINISHED", function(_, handle)
        if voice and not isSecret(handle) and handle == voice then voice = nil end
    end)
end

-- Only the start of a line is taken from the frame. A head already up still
-- hears its end and closes by itself.
local function apply()
    local f = TalkingHeadFrame
    if not DUI.IS_RETAIL or not f then return end
    if hidden() or muted() then listen() end
    if hidden() and not taken then
        taken = true
        f:UnregisterEvent("TALKINGHEAD_REQUESTED")
    elseif not hidden() and taken then
        taken = false
        f:RegisterEvent("TALKINGHEAD_REQUESTED")
    end
    if muted() then
        stopOurs()
        stopGame()
    end
end

function TalkingHead.Enable(m)
    mod = m
    apply()
end

function TalkingHead.Refresh(m)
    mod = m
    apply()
end
