-- Retail's talking head (an NPC talking to you on screen), run from the game's own
-- TalkingHeadUI.lua and .xml. HW.Say plays a line, HW.Close ends the talk, and the
-- animation groups end only when a test says so (HW.Faded).
local stub = require("stub")
local Blizz = require("blizzard")

local HW = {}

function HW.Install()
    HW.sounds, HW.stopped, HW.ignored, HW.line = {}, {}, 0, nil
    _G.C_TalkingHead = {
        GetCurrentLineInfo = function()
            local l = HW.line
            if not l then return end
            return l.display, l.camera or 1, l.vo or 9, l.duration, l.line, l.lines, l.name, l.text, l.new, l.kit
        end,
        GetCurrentLineAnimationInfo = function()
            local l = HW.line
            if not l then return end
            return 0, 0, 60, l.duration
        end,
        IgnoreCurrentTalkingHead = function() HW.ignored = HW.ignored + 1 end,
    }
    local game = Blizz.Game()
    HW.game = game
    local G = game.G
    G.C_TalkingHead = _G.C_TalkingHead
    G.CreateColor = function(r, g, b, a)
        return { GetRGB = function() return r, g, b end, GetRGBA = function() return r, g, b, a or 1 end }
    end
    G.Model_ApplyUICamera = function(m, id) m.__camera = id end
    G.SetupTextureKitOnRegions = function(kit, f, formats)
        for key, format in pairs(formats) do if f[key] then f[key]:SetAtlas(string.format(format, kit)) end end
    end
    G.SetupAtlasesOnRegions = function(f, atlases)
        for key, atlas in pairs(atlases) do if f[key] then f[key]:SetAtlas(atlas) end end
    end
    G.TextureKitConstants = { DoNotSetVisibility = false, UseAtlasSize = true }
    game.Space("C_Texture", { GetAtlasExists = function() return true end })
    G.PlaySound = function(vo) HW.sounds[#HW.sounds + 1] = vo; return true, #HW.sounds end
    G.StopSound = function(h) HW.stopped[#HW.stopped + 1] = h end
    G.AlertFrame = { AddExternallyAnchoredSubSystem = function() return {} end, SetSubSystemAnchorPriority = function() end }
    game.Load("TalkingHeadUI.lua")
    game.made = function(f)
        -- What the client's frames have and the fake ones don't.
        f.StopAnimating = f.StopAnimating or function() end
        if f.GetObjectType and f:GetObjectType() == "PlayerModel" then
            function f:SetDisplayInfo(id) self.__display = id end
            function f:GetDisplayInfo() return self.__display end
            for _, k in ipairs({ "RefreshCamera", "SetAnimation", "StopAnimKit", "PlayAnimKit" }) do f[k] = function() end end
        end
    end
    game.UI("TalkingHeadUI.xml")
    local g = _G.TalkingHeadFrame or G.TalkingHeadFrame
    _G.TalkingHeadFrame, G.TalkingHeadFrame = g, g
    HW.frame = g
    g:SetFrameStrata("HIGH")
    g:SetFrameLevel(1)
    -- The XML's useParentLevel.
    for _, key in ipairs({ "NameFrame", "TextFrame", "BackgroundFrame", "MainFrame" }) do
        local h = g[key]
        h:SetFrameLevel(1)
        -- A guess, the strict way: a frame on its parent's level takes no level of its own.
        local own, set = false, h.SetFrameLevel
        function h:SetUsingParentLevel(v) own = not v end
        function h:SetFrameLevel(l) set(self, own and l or g:GetFrameLevel()) end
    end
    g.MainFrame.CloseButton:SetScript("OnClick", function() game.Run(function() g:CloseImmediately() end) end)
    g.GetRect = function() return 675, 96, 570, 155 end
    g:HookScript("OnShow", HW.Reparent)
    return g
end

-- The game puts the frame under its bottom container each time it shows, and again when
-- the whole UI comes back (ManagedFrameSystem.lua, UpdateFrame). The frame keeps its own
-- level, but what is inside its main frame lands right above that one.
function HW.Reparent()
    local main = HW.frame.MainFrame
    main:SetFrameLevel(HW.frame:GetFrameLevel())
    for _, piece in ipairs({ main.Model, main.Overlay, main.CloseButton }) do piece:SetFrameLevel(main:GetFrameLevel() + 1) end
end

-- The next line of a talk. new: a talk of its own, not the last one going on.
function HW.Say(l)
    HW.line = l
    l.display, l.duration = l.display or 4527, l.duration or 5
    stub.FireEvent("TALKINGHEAD_REQUESTED")
    stub.RunTimers()
end

function HW.Close(voiceOver)
    if voiceOver then stub.FireEvent("SOUNDKIT_FINISHED", #HW.sounds) end
    stub.FireEvent("TALKINGHEAD_CLOSE")
    stub.RunTimers()
end

-- The game's own fade out ends: it hides its frame.
function HW.Faded() HW.game.Run(function() HW.frame:Close_OnFinished() end) end

return HW
