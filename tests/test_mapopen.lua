local stub = require("stub")
local QW = require("questworld")

-- Opening the world map runs the game's own code inside its Show: the map's
-- OnShow lays out the quest list beside it, then refreshes every pin on the map.
-- Daylight UI code on any piece inside the map ran before that, so the refresh
-- went on tainted, and in a fight the game blocked it: "the game blocked
-- Button:SetPassThroughButtons()" as a quest pin was placed (pressing M mid-fight).
-- Only hooks on the map frame itself, which run after the game's, may react, and
-- the pieces inside it are dressed quietly (their looks read while it's shown).

local function load()
    stub.Load({ skins = true, before = function()
        _G.DaylightUIDB = { modules = { Skins = { mapReveal = true } } }
        QW.world({ quests = { QW.quest(1, "Princess Must Die!", { zone = "Elwynn Forest", level = 10 }) },
            zone = "Elwynn Forest", map = true })()
        local map, qm = WorldMapFrame, QuestMapFrame
        map.QuestLog = qm
        -- The pieces the skin dresses inside the map (Blizzard_WorldMap.xml,
        -- QuestMapFrame.xml): title bar, its buttons, the filter with its badge,
        -- the side toggle, the log's tabs and search.
        local border = CreateFrame("Frame", nil, map)
        map.BorderFrame = border
        border.CloseButton = CreateFrame("Button", nil, border)
        border.TitleContainer = CreateFrame("Frame", nil, border)
        border.TitleContainer.TitleText = border.TitleContainer:CreateFontString()
        border.MaximizeMinimizeFrame = CreateFrame("Frame", nil, border)
        border.MaximizeMinimizeFrame.MinimizeButton = CreateFrame("Button", nil, border.MaximizeMinimizeFrame)
        border.MaximizeMinimizeFrame.MaximizeButton = CreateFrame("Button", nil, border.MaximizeMinimizeFrame)
        -- The controller's focus glow. The map keeps it on its title bar, and shows
        -- it itself just before its controller buttons (UpdateStateChangeIndicators).
        map.FocusFrameParent = "BorderFrame"
        border.FrameGlow = CreateFrame("Frame", nil, border)
        border.FrameGlow.GlowTexture = border.FrameGlow:CreateTexture()
        border.FrameGlow:Hide()
        local filter = CreateFrame("Button", nil, map)
        map.WorldMapTrackingOptionsButton = filter
        filter.ResetButton = CreateFrame("Button", nil, filter)
        map.SidePanelToggle = CreateFrame("Frame", nil, map)
        map.SidePanelToggle.OpenButton = CreateFrame("Button", nil, map.SidePanelToggle)
        map.SidePanelToggle.CloseButton = CreateFrame("Button", nil, map.SidePanelToggle)
        for _, key in ipairs({ "QuestsTab", "EventsTab", "MapLegendTab" }) do
            qm[key] = CreateFrame("Button", nil, qm)
            qm[key].Icon = qm[key]:CreateTexture()
        end
        QuestScrollFrame.SearchBox = CreateFrame("EditBox", nil, QuestScrollFrame)
        QuestScrollFrame.Contents = CreateFrame("Frame", nil, QuestScrollFrame)
        QuestScrollFrame.ScrollBar = CreateFrame("Frame", nil, QuestScrollFrame)
        local count = CreateFrame("Frame", "QuestLogCount", QuestScrollFrame)
        count:CreateFontString():SetText("Quests: 1/25")
        -- A quest's page, with its buttons along the bottom.
        local d = CreateFrame("Frame", nil, qm)
        qm.DetailsFrame = d
        d.BackFrame = CreateFrame("Frame", nil, d)
        d.BackFrame.BackButton = CreateFrame("Button", nil, d.BackFrame)
        for _, key in ipairs({ "AbandonButton", "ShareButton", "TrackButton" }) do
            d[key] = CreateFrame("Button", nil, d)
            d[key]:SetText(key)
        end
        d.ScrollFrame = CreateFrame("ScrollFrame", nil, d)
        d.ScrollFrame.ScrollBar = CreateFrame("Frame", nil, d.ScrollFrame)
    end })
    stub.RunTimers()
end

T.test("map open: no Daylight UI code runs inside the world map while the game shows it", function()
    load()
    QW.ShowLog(true)
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local Kit = stub.skins.Kit
    T.truthy(Kit.ShellOf(WorldMapFrame), "the map wears our window look")
    T.truthy(Kit.ShellOf(WorldMapFrame.SidePanelToggle.OpenButton), "the side toggle is dressed")
    T.truthy(Kit.RowOf(QuestMapFrame.QuestsTab), "the log's tabs are dressed")
    T.truthy(Kit.InputOf(QuestScrollFrame.SearchBox), "the log's search is dressed")
    T.truthy(Kit.ShellOf(QuestLogCount), "the quest count is dressed")
    T.truthy(Kit.ButtonOf(QuestMapFrame.DetailsFrame.TrackButton), "a quest page's buttons are dressed")
    T.truthy(stub.skins.MapPins.frame, "our pins are on the map")
    T.truthy(stub.skins.MapReveal.frame, "our unexplored areas are on the map")
    local inside = stub.AddonScriptsInside(WorldMapFrame, { "OnShow", "OnHide", "OnSizeChanged", "OnEnable", "OnDisable" })
    T.eq(#inside, 0, "Daylight UI code inside the world map: " .. table.concat(inside, ", "))
end)

-- A report: closing the map with the controller, "the game blocked
-- SetPreferredGamepadInteractTarget()". The game shows the glow in the middle of
-- focusing the map, and puts the map's controller buttons on right after, so
-- Daylight UI code on the glow's OnShow left those buttons tainted. The glow must
-- still take the saved opacity, from the game's own notice that the focus moved.
T.test("map open: the controller's focus glow runs no Daylight UI code, and keeps the saved opacity", function()
    local getCVar, registry = _G.GetCVar, _G.CVarCallbackRegistry
    local opacity, glows = "0.4", {}
    _G.GetCVar = function(k, ...)
        if k == "GamepadFocusStateOpacity" then return opacity end
        return getCVar and getCVar(k, ...)
    end
    _G.CVarCallbackRegistry = { GetCallbacksByEvent = function(_, kind, event)
        if kind == 2 and event == "GamepadFocusStateOpacity" then return glows end
    end }
    load()
    local glow = WorldMapFrame.BorderFrame.FrameGlow
    glows[glow] = function() end
    QW.ShowLog(true)
    glow:Show()
    local inside = stub.AddonScriptsInside(WorldMapFrame.BorderFrame, { "OnShow", "OnHide" })
    EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
    local alpha = glow:GetAlpha()
    opacity = "0"
    EventRegistry:TriggerEvent("Gamepad.RefreshFrameFocus")
    local off = glow:GetAlpha()
    _G.GetCVar, _G.CVarCallbackRegistry = getCVar, registry
    T.eq(#inside, 0, "Daylight UI code on the map's title bar: " .. table.concat(inside, ", "))
    T.eq(alpha, 0.4, "the saved opacity")
    T.eq(off, 0, "and a changed one, the next time the focus moves")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The pins and unexplored areas still redraw each time the map opens, from the
-- map's own OnShow hook, after the game has picked the map it shows.
T.test("map open: pins and unexplored areas still draw on every open", function()
    load()
    local P, R = stub.skins.MapPins, stub.skins.MapReveal
    local pins, reveal = 0, 0
    local pDraw, rDraw = P.Draw, R.Draw
    P.Draw = function(...) pins = pins + 1; return pDraw(...) end
    R.Draw = function(...) reveal = reveal + 1; return rDraw(...) end
    QW.ShowLog(true)
    QW.ShowLog(false)
    QW.ShowLog(true)
    P.Draw, R.Draw = pDraw, rDraw
    T.eq(pins, 2, "pins drawn on each open")
    T.eq(reveal, 2, "unexplored areas drawn on each open")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A report: the map's bottom right corner could not be dragged, and its grip did
-- not light under the mouse. The map is drawn as one picture, and the quest
-- journal lies outside it, so the journal covered the grip whatever its level.
T.test("map open: the corner grip lies over the quest journal, and in the map without it", function()
    stub.Load({ skins = true, quests = true, before = function()
        QW.world({ quests = { QW.quest(1, "Princess Must Die!", { zone = "Elwynn Forest", level = 10 }) },
            zone = "Elwynn Forest", map = true })()
        _G.UpdateUIPanelPositions = function() end
    end })
    stub.RunTimers()
    local J, M = stub.quests.Journal, stub.skins.MapMove
    local map, grip, journal = WorldMapFrame, M.grip, J.frame
    map:SetSize(1000, 500)
    map.__center = { 600, 500 }
    QW.ShowLog(true)
    stub.RunTimers()
    T.eq(journal:IsVisible(), true)
    T.eq(grip:IsVisible(), true)
    T.truthy(stub.DrawnOver(grip, journal), "the grip over the journal")
    T.truthy(stub.DrawnOver(grip, journal.quest.footer.frame), "and over its footer")
    T.eq(select(2, grip:GetPoint(1)), map, "still in the map's corner")

    -- A drag still sizes the map.
    stub.cursorPos = { 1100, 250 }
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    stub.cursorPos = { 1000, 250 }
    M.SizeStep()
    T.near(map:GetScale(), 0.9, 0.011)
    grip:GetScript("OnMouseUp")(grip, "LeftButton")
    stub.RunOnUpdate(J.holder, 0.02)
    T.near(grip:GetEffectiveScale(), map:GetEffectiveScale(), 0.001, "as big as the map makes it")
    map:SetAlpha(0.5)
    stub.RunOnUpdate(J.holder, 0.02)
    T.near(grip:GetEffectiveAlpha(), 0.5, 0.001, "fades with the map as you move")
    map:SetAlpha(1)

    -- The quest list folded away: the grip stays, now in the map itself.
    QuestMapFrame:Hide(); UpdateUIPanelPositions(map)
    T.eq(journal:IsVisible(), false)
    T.eq(grip:IsVisible(), true, "no journal: the grip is still there")
    T.eq(grip:GetFrameStrata(), "HIGH")
    T.eq(grip:GetFrameLevel(), M.GRIP_LEVEL)

    -- Opened again in a fight.
    stub.combat = true
    QuestMapFrame:Show(); UpdateUIPanelPositions(map)
    T.truthy(stub.DrawnOver(grip, journal), "over it in a fight too")
    stub.combat = false

    -- Maximized it's the game's: no grip. Back to small it returns.
    map.isMaximized = true
    M.Apply()
    T.eq(grip:IsVisible(), false)
    map.isMaximized = false
    M.Apply()
    T.eq(grip:IsVisible(), true)
    T.truthy(stub.DrawnOver(grip, journal))

    QW.ShowLog(false)
    T.eq(grip:IsVisible(), false, "gone with the map")

    -- The journal switched off with the map open.
    QW.ShowLog(true)
    stub.RunTimers()
    DaylightUI:Set("Quests", "journal", false)
    stub.RunTimers()
    T.eq(J.holder:IsShown(), false)
    T.eq(grip:IsVisible(), true, "the game's own quest list: the grip is in the map")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    _G.UpdateUIPanelPositions = nil
end)

-- A report: the quest log's background opacity did nothing. The map window's own
-- background lay behind the whole log, so 50% on top of its 85% still looked solid.
T.test("map open: the map's background leaves the quest log's area, so its opacity shows", function()
    stub.Load({ skins = true, quests = true, before = function()
        QW.world({ quests = { QW.quest(1, "Princess Must Die!", { zone = "Elwynn Forest", level = 10 }) },
            zone = "Elwynn Forest", map = true })()
        WorldMapFrame:SetSize(1000, 500)
        WorldMapFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        WorldMapFrame.QuestLog = QuestMapFrame
        QuestMapFrame:ClearAllPoints()
        QuestMapFrame:SetPoint("TOPRIGHT", WorldMapFrame, "TOPRIGHT", -3, -25)
        QuestMapFrame:SetPoint("BOTTOMRIGHT", WorldMapFrame, "BOTTOMRIGHT", -3, 3)
        _G.UpdateUIPanelPositions = function() end
    end })
    stub.RunTimers()
    local J, DUI = stub.quests.Journal, DaylightUI
    local s = DUI.Style.GetShell(WorldMapFrame)
    local function open() return s.hole ~= nil end
    QW.ShowLog(true)
    stub.RunTimers()
    T.eq(J.frame:IsVisible(), true)
    T.eq(open(), true, "nothing of the map's behind the log")
    local to = {}
    for i = 1, s.bg:GetNumPoints() do to[#to + 1] = (select(2, s.bg:GetPoint(i))) end
    T.truthy(to[2] == QuestMapFrame and to[3] == QuestMapFrame, "the map's background ends at the log")
    for _, t in pairs(s.holeParts) do
        local a, b = { t:GetVertexColor() }, { s.bg:GetVertexColor() }
        T.deq(a, b, "the strips around it in the same color")
    end
    -- The panel folded away, and another addon's tab in it: the window is whole again.
    QuestMapFrame:Hide(); UpdateUIPanelPositions(WorldMapFrame)
    T.eq(open(), false, "whole without the log")
    QuestMapFrame:Show(); UpdateUIPanelPositions(WorldMapFrame)
    T.eq(open(), true)
    -- A repaint keeps it, and the journal switched off gives the game's log its back.
    DUI.Style.LayoutShell(s)
    T.truthy(select(2, s.bg:GetPoint(2)) == QuestMapFrame, "a repaint keeps the gap")
    DUI:Set("Quests", "journal", false)
    stub.RunTimers()
    T.eq(open(), false, "the game's own log has the map's background")
    T.eq(select(2, s.bg:GetPoint(2)), s, "laid over the whole window")
    for _, t in pairs(s.holeParts) do T.eq(t:IsShown(), false) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
