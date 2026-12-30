local stub = require("stub")

-- The game's nameplates: a plate frame per unit, each with the game's own
-- unit frame on it.
local plates

local function newPlate(i)
    local np = CreateFrame("Frame", "NamePlate" .. i, UIParent)
    np.UnitFrame = CreateFrame("Button", nil, np)
    np.UnitFrame.castBar = CreateFrame("StatusBar", nil, np.UnitFrame)
    np.UnitFrame.WidgetContainer = CreateFrame("Frame", nil, np.UnitFrame)
    np.UnitFrame.name = np.UnitFrame:CreateFontString(nil, "OVERLAY")
    np.UnitFrame:RegisterEvent("UNIT_HEALTH")
    np.UnitFrame.castBar:RegisterEvent("UNIT_SPELLCAST_START")
    function np:CanChangeHitTestPoints() return true end
    function np:SetAllHitTestPoints(f) self.__hit = f end
    function np:SetHitTestPoints() self.__hit = "the game's" end
    function np:ClearAllHitTestPoints() self.__hit = nil end
    function np:SetStackingBoundsFrame(f) self.__stack = f end
    -- The game's own click area, hung from its frame's pieces (UpdateHitTestArea).
    function np.UnitFrame.UpdateHitTestArea() np:SetHitTestPoints({}) end
    return np
end

local function world()
    plates = {}
    -- The game always has C_CVar. The stacking tests swap in one that keeps its bits.
    if not _G.C_CVar then
        local bits = {}
        _G.C_CVar = {
            SetCVarBitfield = function(_, i, v) bits[i] = v end,
            GetCVarBitfield = function(_, i) return bits[i] == true end,
        }
    end
    _G.C_NamePlate = { GetNamePlateForUnit = function(unit)
        local i = tonumber(string.match(unit, "%d+"))
        if not i or not stub.units[unit] then return nil end
        plates[i] = plates[i] or newPlate(i)
        return plates[i]
    end }
    _G.issecure = function() return false end
    _G.UnitCanAttack = function(_, u) local x = stub.units[u]; return x ~= nil and x.hostile == true end
    _G.UnitReaction = function(u) local x = stub.units[u]; return x and x.reaction end
    _G.IsInInstance = function() return false end
    _G.UnitGroupRolesAssigned = function() return stub.role or "DAMAGER" end
    Enum.TooltipDataLineType = { QuestObjective = 8, QuestTitle = 17, QuestPlayer = 18 }
    _G.C_TooltipInfo = { GetUnit = function(u) return stub.tooltips and stub.tooltips[u] end }
    stub.units = {
        player = { name = "Me", class = "PRIEST", isPlayer = true },
        nameplate1 = { name = "Searing Whelp", hostile = true, reaction = 2, health = 60, maxHealth = 100, pct = 60 },
        nameplate2 = { name = "Jaina", isPlayer = true, class = "MAGE", reaction = 5, health = 90, maxHealth = 100 },
    }
end

local function login(before)
    stub.Load({ nameplates = true, before = function()
        world()
        if before then before() end
    end })
    stub.RunTimers()
    -- The shipped default is the class gradient; most tests are about plain colors.
    DaylightUI:Set("Nameplates", "healthColor", "class")
    DaylightUI:Set("Nameplates", "nameColor", "class")
    DaylightUI:Set("Nameplates", "friendly.nameColor", "class")
    DaylightUI:Set("Nameplates", "friendly.healthColor", "class")
    -- Off as shipped (tested below). The threat tests want them on.
    DaylightUI:Set("Nameplates", "threat", true)
    stub.RunTimers()
    return stub.nameplates
end

-- A plate put up, and the frame after it, when its level, guild or job line,
-- quest mark and raid marker arrive (Plate.UpdateFirst).
local function added(unit)
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", unit)
    stub.RunTimers()
    return stub.nameplates.Manager.byUnit[unit]
end

-- The bar's fill color, whichever way it was set.
local function fillRed(p)
    local tex = p.health:GetStatusBarTexture()
    if tex and tex.__vertex then return tex.__vertex[1] end
    return p.health.__barColor and p.health.__barColor[1]
end

-- The game's stacking setting, kept in a table the way the client keeps it.
local function stackWorld(bits)
    Enum.NamePlateStackType = { None = 0, Enemy = 1, Friendly = 2 }
    _G.C_CVar = {
        SetCVarBitfield = function(_, i, v) bits[i] = v end,
        GetCVarBitfield = function(_, i) return bits[i] == true end,
    }
end

-- The game shares plate frames from a pool and hands one out as a plate gets
-- its unit, which can be after the addon's event handler ran. Its OnEvent
-- hands the frame out. The last argument stands in for the pool's choice so
-- a test can pick the frame. As in the game's Blizzard_NamePlates: handing a
-- frame out puts it on the plate (AcquireUnitFrame), its SetUnit registers its
-- unit events and sets the plate's click area from its pieces; the options update
-- (UpdateNamePlateOptions, on DISPLAY_SIZE_CHANGED, VARIABLES_LOADED and its
-- option CVars) does the last two for every plate.
local function driver()
    local d = CreateFrame("Frame")
    d.optionCVars = { nameplateShowClassColor = true, nameplateShowFriendlyClassColor = true }
    for _, e in ipairs({ "NAME_PLATE_UNIT_REMOVED", "DISPLAY_SIZE_CHANGED", "VARIABLES_LOADED", "CVAR_UPDATE" }) do
        d:RegisterEvent(e)
    end
    local function setUnit(np)
        np.UnitFrame:RegisterEvent("UNIT_HEALTH")
        np:SetHitTestPoints({})
    end
    function d:OnNamePlateAdded(unit, uf)
        local np = C_NamePlate.GetNamePlateForUnit(unit)
        np.UnitFrame = uf or CreateFrame("Button", nil, np)
        np.UnitFrame:SetParent(np)
        np.UnitFrame:SetAllPoints(np)
        setUnit(np)
    end
    function d:UpdateNamePlateOptions()
        -- The game sets its own plate size here (UpdateNamePlateSize).
        if C_NamePlate.SetNamePlateSize then C_NamePlate.SetNamePlateSize(110, 45) end
        for _, np in pairs(plates) do
            if np.UnitFrame then setUnit(np) end
        end
    end
    d:SetScript("OnEvent", function(self, event, unit, uf)
        if event == "NAME_PLATE_UNIT_ADDED" then self:OnNamePlateAdded(unit, uf)
        elseif event == "DISPLAY_SIZE_CHANGED" or event == "VARIABLES_LOADED" then self:UpdateNamePlateOptions()
        elseif event == "CVAR_UPDATE" and self.optionCVars[unit] then self:UpdateNamePlateOptions()
        end
    end)
    _G.NamePlateDriverFrame = d
end
local function driverEvent(event, ...)
    NamePlateDriverFrame:GetScript("OnEvent")(NamePlateDriverFrame, event, ...)
end

T.test("nameplates: the raid marker is our own icon", function()
    local NP = login()
    T.truthy(string.find(NP.Plate.MARKER_SHEET, "Media\\markers.png", 1, true))
end)

T.test("nameplates: the stacking box keeps its size when you target (the game re-stacks every plate when it changes)", function()
    login()
    DaylightUI:Set("Nameplates", "stackFriendly", true) -- the second plate is a friendly player's
    local a = added("nameplate1")
    local b = added("nameplate2")
    local function box(p) return { p.stack:GetWidth(), p.stack:GetHeight(), p.stack:GetScale(), p.stack:GetNumPoints() } end
    local before = box(b)
    T.eq(before[4], 1, "one anchor and its own size: not pinned to the bar's corners")
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.deq(box(b), before, "another plate shrinking: its stacking box doesn't")
    T.near(a.stack:GetEffectiveScale(), b.stack:GetEffectiveScale(), 1e-6, "the target's box: its plain size, not the zoom")
    stub.units.target = nil
end)

-- Alt-tab can change the UI scale for a moment. A plate laid out in that moment
-- kept a stacking box of the wrong size after the scale came back, and the game
-- stacked every enemy plate by it.
T.test("nameplates: the stacking box follows the UI scale back after a moment's change", function()
    login()
    local base = UIParent:GetScale()
    UIParent:SetScale(base * 0.25)
    local a = added("nameplate1")
    UIParent:SetScale(base)
    local b = added("nameplate2")
    T.near(a.stack:GetEffectiveScale(), b.stack:GetEffectiveScale(), 1e-6, "same box as a plate laid out after")
    T.falsy(a.stack:IsIgnoringParentScale(), "it takes the game plate's scale, as EllesmereUI's does")
end)

T.test("nameplates: by default only your target grows; the other plates aren't touched on a target switch", function()
    login()
    local P = stub.nameplates.Plate
    local a, b = added("nameplate1"), added("nameplate2")
    local ui = UIParent:GetEffectiveScale()
    local laid = {}
    local layout = P.Layout
    P.Layout = function(p, ...) laid[p] = (laid[p] or 0) + 1; return layout(p, ...) end
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.near(a:GetScale(), ui * 1.15, 1e-6, "the target grows")
    T.eq(b:GetScale(), ui, "the rest stay their size")
    T.isnil(laid[b], "and aren't laid out again (each layout costs the game a redraw)")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.isnil(laid[b], "nor when you clear it")
    P.Layout = layout
end)

-- What one plate asks the client to draw: every texture shown under it, and
-- how many of those go through a mask (the slow kind of drawing).
local function Style_back(p) return DaylightUI.Style.BarBack(p.health) end

-- What a plate draws, leaving out its aura buttons (the client's own, only
-- there while an aura shows).
local function drawCost(root)
    local shown, masked, masks = 0, 0, 0
    local skip = {}
    for _, c in pairs(root.auras or {}) do skip[c] = true end
    local function walk(f)
        for _, w in ipairs(stub.Children(f)) do
            if w.__type == "Texture" and w:IsVisible() then
                shown = shown + 1
                if w.__masks and #w.__masks > 0 then
                    masked = masked + 1
                    masks = masks + #w.__masks
                end
            end
            if not skip[w] then walk(w) end
        end
    end
    walk(root)
    return shown, masked, masks
end

T.test("nameplates: a plate stays light: the border has no masks, the fill one", function()
    login()
    local p = added("nameplate1")
    stub.RunTimers()
    -- Before the lean rebuild this was 41 shown, 24 masked (59 / 37 casting),
    -- with 69 mask textures built per plate.
    local s, m = drawCost(p)
    -- The fill's angled moving edge, and the heal and shield bars' edges (empty
    -- unless something is incoming).
    T.truthy(m <= 3, "an enemy plate draws only its fills masked, got " .. m .. " of " .. s)
    T.truthy(s <= 30, "and at most 30 textures, got " .. s)
    stub.units.nameplate1.cast = { name = "Fireball", texture = 1, notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    s, m = drawCost(p)
    T.truthy(m <= 5, "casting: and the cast fill and its light, got " .. m .. " of " .. s)
    T.truthy(s <= 46, "casting: at most 46 textures, got " .. s)
    stub.units.nameplate1.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "nameplate1")
    -- Built, shown or not, masks go only where a fill moves.
    local built = 0
    local function walk(f)
        for _, w in ipairs(stub.Children(f)) do
            if w.__type == "MaskTexture" then built = built + 1 end
            walk(w)
        end
    end
    walk(p)
    -- The health, heal, shield and cast fills, the target outline's two rounded
    -- corners (on your target only), the crowd-control icon's round cut (the
    -- client's aura button), and your DoTs' veil's angled back end (only while
    -- your DoTs are on it). It was 69 before the lean rebuild.
    T.truthy(built <= 8, "at most 8 mask textures on a plate, got " .. built)
    -- The border's angled end is one leaned texture per ring, no mask.
    local L = p.body.layers.outline
    T.eq(#(L.mid.__masks or {}), 0, "the outline's angled end: no mask")
    T.truthy(L.mid.__vertexOffsets and L.mid.__vertexOffsets[4][1] < 0, "leaned along the cut")
    T.eq(#(Style_back(p).__masks or {}), 0, "the bar's back: leaned, no mask")
end)

T.test("nameplates: a see-through border (Border opacity) wears the shell itself; full opacity the lean rings", function()
    login()
    local p = added("nameplate1")
    stub.units.nameplate1.cast = { name = "Fireball", texture = 1, notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    local S = DaylightUI.Style
    T.isnil(S.GetShell(p.hp), "full opacity (the default): no shell built at all")
    DaylightUI:Set("general", "borderAlpha", 0.5)
    stub.RunTimers()
    -- Stacked rings would show through each other, so it's the usual shell.
    T.truthy(p.body.shellMode, "see-through: the shell")
    local sh = S.GetShell(p.hp)
    T.truthy(sh and sh:IsShown(), "built and shown")
    T.falsy(p.body.holder:IsShown(), "the rings hidden")
    T.eq(S.GetSlant(p.hp).side, "right", "cut at its angled end")
    local csl = S.GetSlant(p.cast)
    T.truthy(csl and csl.ref and csl.ref.frame == p.hp, "the cast bar's shell carries the bar's angle on")
    -- Threat on the border reaches the shell.
    p.body.borderColor = nil
    stub.nameplates.Body.SetColors(p.body, { 1, 0, 0 }, { 0.5, 0, 0 })
    T.rgb(sh.opts.borderColor, { 1, 0, 0 }, "threat colors on the shell")
    stub.nameplates.Body.SetColors(p.body, nil, nil)
    DaylightUI:Set("general", "borderAlpha", 1)
    stub.RunTimers()
    T.falsy(p.body.shellMode)
    T.falsy(sh:IsShown(), "back to full: the shell hidden")
    T.truthy(p.body.holder:IsShown(), "the rings back")
    stub.units.nameplate1.cast = nil
end)

T.devtest("nameplates: /dui platecost (dev) takes the border away, hides plates, and puts them back", function()
    login()
    local p = added("nameplate1")
    local dev = {}
    assert(loadfile("DaylightUI_Dev/PlateCost.lua"))("DaylightUI_Dev", dev)
    local shell = p.body.holder
    DaylightUI.RunCommand("platecost noborder")
    T.falsy(shell:IsShown(), "no border")
    T.truthy(p.health:IsVisible(), "the bar stays")
    DaylightUI.RunCommand("platecost hidden")
    T.eq(p:GetAlpha(), 0, "not drawn")
    DaylightUI.RunCommand("platecost full")
    T.truthy(shell:IsShown(), "border back")
    T.eq(p:GetAlpha(), 1)
end)

-- How much work the moments that drop frames cost: a plate appearing, a
-- target switch, quest and threat events, in a crowd of ten.
local function crowd()
    login()
    for i = 3, 10 do
        stub.units["nameplate" .. i] = { name = "Whelp " .. i, hostile = true, reaction = 2, health = 50, maxHealth = 100, pct = 50 }
    end
    local scans = 0
    local get = C_TooltipInfo.GetUnit
    C_TooltipInfo.GetUnit = function(u) scans = scans + 1; return get(u) end
    local B = stub.nameplates.Body
    local function work(fn)
        B.TakeLayoutCount(); scans = 0
        fn()
        return B.TakeLayoutCount(), scans
    end
    return work
end

T.test("nameplates: a plate appearing, a target switch and quest events do little work", function()
    -- This made the game stutter when turning the camera in a crowd or switching
    -- targets (/dui perf showed the core over 5 ms on 58 frames in 10 s).
    local work = crowd()
    for i = 3, 9 do added("nameplate" .. i) end
    stub.RunTimers()
    local layouts, scans = work(function() stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate10") end)
    -- Before the fix: 9 layouts and 3 reads (laid out twice, tooltip read three times).
    T.eq(layouts, 2, "a new plate: its bar and its cast bar, once each")
    T.eq(scans, 0, "the tooltip waits for the frame after (the camera turning puts up many at once)")
    local p10 = stub.nameplates.Manager.byUnit.nameplate10
    T.truthy(p10.name.__text, "the name is there at once")
    layouts, scans = work(function()
        for i = 11, 13 do
            stub.units["nameplate" .. i] = { name = "Whelp " .. i, hostile = true, reaction = 2, health = 50, maxHealth = 100, pct = 50 }
            added("nameplate" .. i)
        end
        stub.RunTimers()
    end)
    T.eq(scans, 4, "then one read per new plate, in one pass (job line and quest mark share it)")
    for i = 11, 13 do stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i) end
    layouts, scans = work(function()
        stub.units.target = stub.units.nameplate5
        stub.FireEvent("PLAYER_TARGET_CHANGED")
    end)
    T.eq(layouts, 0, "targeting only zooms the plate: no new layout")
    T.eq(scans, 0, "and no tooltip read")
    layouts, scans = work(function()
        stub.units.target = stub.units.nameplate6
        stub.FireEvent("PLAYER_TARGET_CHANGED")
    end)
    T.eq(layouts, 0, "a target switch: before, 8 layouts and 2 reads")
    T.eq(scans, 0)
    layouts, scans = work(function() stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate9") end)
    T.eq(layouts + scans, 0, "a plate going does nothing to the rest")
    layouts, scans = work(function()
        for _ = 1, 5 do stub.FireEvent("QUEST_LOG_UPDATE") end
        stub.RunTimers()
    end)
    T.eq(scans, 8, "five quest-log events: one pass over the 8 plates, not five (40 before)")
    -- Progress on a quest you have re-reads only plates that were quest units.
    -- A mob that isn't one can't become one without a quest coming or going.
    layouts, scans = work(function()
        for _ = 1, 5 do stub.FireEvent("QUEST_LOG_UPDATE") end
        stub.RunTimers()
    end)
    T.eq(scans, 0, "objective progress: no plate was a quest unit, none read (8 before)")
    stub.tooltips = { nameplate4 = { lines = {
        { type = 17, leftText = "Whelp Hunt" },
        { type = 8, leftText = "Whelp slain: 1/5" },
    } } }
    layouts, scans = work(function() stub.FireEvent("QUEST_ACCEPTED", 7); stub.RunTimers() end)
    T.eq(scans, 8, "a quest taken: every plate is read again")
    T.truthy(stub.nameplates.Manager.byUnit.nameplate4.quest:IsShown(), "and the new quest's mob is marked")
    layouts, scans = work(function() stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers() end)
    T.eq(scans, 1, "progress: only the quest unit is read")
    local QL0 = _G.C_QuestLog
    _G.C_QuestLog = { GetNumQuestLogEntries = function() return 3, 3 end }
    layouts, scans = work(function() stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers() end)
    T.eq(scans, 8, "the log's count changed (a quest came or went): every plate")
    layouts, scans = work(function() stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers() end)
    T.eq(scans, 1, "the same count: the quest unit only")
    _G.C_QuestLog = QL0
    stub.tooltips = nil
    layouts, scans = work(function() stub.FireEvent("QUEST_REMOVED", 7); stub.RunTimers() end)
    T.eq(scans, 8, "a quest gone: every plate again")
    T.falsy(stub.nameplates.Manager.byUnit.nameplate4.quest:IsShown())
    -- Players are never quest targets, and an empty quest log needs no reads.
    stub.units.nameplate3.isPlayer = true
    layouts, scans = work(function() stub.FireEvent("QUEST_ACCEPTED", 8); stub.RunTimers() end)
    T.eq(scans, 7, "a player's plate: no tooltip read")
    stub.units.nameplate3.isPlayer = nil
    local QL = _G.C_QuestLog
    _G.C_QuestLog = { GetNumQuestLogEntries = function() return 0, 0 end }
    layouts, scans = work(function() stub.FireEvent("QUEST_ACCEPTED", 9); stub.RunTimers() end)
    _G.C_QuestLog = QL
    T.eq(scans, 0, "no quests in the log: no tooltip read")
    -- Nothing changed: the marks and the raid markers aren't moved again.
    local moves = 0
    for _, q in pairs(stub.nameplates.Manager.byUnit) do
        local orig = q.marker.ClearAllPoints
        q.marker.ClearAllPoints = function(...) moves = moves + 1; return orig(...) end
    end
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.eq(moves, 0, "an unchanged quest log moves nothing")
    -- Marks off: quest events read nothing at all.
    DaylightUI:Set("Nameplates", "quest", false); stub.RunTimers()
    layouts, scans = work(function()
        stub.FireEvent("QUEST_LOG_UPDATE")
        stub.RunTimers()
    end)
    T.eq(scans, 0, "marks off: no tooltip read")
    stub.units.target = nil
end)

-- A quest log the plates can read finished flags from, using C_QuestLog's
-- GetInfo / GetQuestObjectives fields.
local function questLog(obj)
    return {
        GetNumQuestLogEntries = function() return 2, 1 end,
        GetInfo = function(i)
            if i == 1 then return { isHeader = true, title = "Elwynn Forest" } end
            if i == 2 then return { questID = 7, title = "Whelp Hunt" } end
        end,
        GetQuestObjectives = function(id)
            if id == 7 then return { obj } end
        end,
    }
end
local WHELP_TIP = { nameplate4 = { lines = {
    { type = 17, leftText = "Whelp Hunt" },
    { type = 8, leftText = "Whelp Fang: 9/10" },
} } }

T.test("nameplates: an objective that opens again (some sold) marks its mob again", function()
    local work = crowd()
    for i = 3, 9 do added("nameplate" .. i) end
    local QL0 = _G.C_QuestLog
    local obj = { text = "Whelp Fang: 9/10", finished = false, numFulfilled = 9, numRequired = 10 }
    _G.C_QuestLog = questLog(obj)
    stub.tooltips = WHELP_TIP
    stub.FireEvent("QUEST_ACCEPTED", 7); stub.RunTimers()
    local p4 = stub.nameplates.Manager.byUnit.nameplate4
    T.truthy(p4.quest:IsShown(), "the quest's mob is marked")
    -- All ten: the tooltip's line goes, the mark with it.
    obj.finished, obj.numFulfilled = true, 10
    stub.tooltips = nil
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.falsy(p4.quest:IsShown(), "done: no mark")
    -- Some sold: the objective is open again while the plate stays up.
    obj.finished, obj.numFulfilled = false, 9
    stub.tooltips = WHELP_TIP
    local _, scans = work(function() stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers() end)
    T.truthy(p4.quest:IsShown(), "open again: marked again")
    T.eq(scans, 8, "what's done changed: every plate read once (the 8 the perf test reads)")
    -- A tick of progress that finishes nothing: only the marked plate.
    obj.text = "Whelp Fang: 9/10"
    _, scans = work(function() stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers() end)
    T.eq(scans, 1, "nothing finished or opened: the marked plate only")
    _G.C_QuestLog = QL0
    stub.tooltips = nil
end)

-- The tooltip's quest lines can lag the accept, so there's one more pass a moment later.
T.test("nameplates: a quest taken reads every plate again a moment later", function()
    crowd()
    for i = 3, 9 do added("nameplate" .. i) end
    local QL0 = _G.C_QuestLog
    _G.C_QuestLog = questLog({ finished = false })
    local late, After = {}, C_Timer.After
    C_Timer.After = function(d, fn)
        if d >= 0.5 then late[#late + 1] = fn else After(d, fn) end
    end
    stub.tooltips = nil
    stub.FireEvent("QUEST_ACCEPTED", 7); stub.RunTimers()
    local p4 = stub.nameplates.Manager.byUnit.nameplate4
    T.falsy(p4.quest:IsShown(), "the tooltip hadn't its quest lines yet")
    stub.tooltips = WHELP_TIP
    T.eq(#late, 1, "one more pass waits")
    for _, fn in ipairs(late) do fn() end
    stub.RunTimers()
    C_Timer.After = After
    T.truthy(p4.quest:IsShown(), "a moment later: marked")
    _G.C_QuestLog = QL0
    stub.tooltips = nil
end)

T.test("nameplates: a threat event that doesn't change the threat color repaints nothing", function()
    crowd()
    local p = added("nameplate3")
    local P = stub.nameplates.Plate
    local painted = 0
    local real = P.UpdateColor
    P.UpdateColor = function(...) painted = painted + 1; return real(...) end
    for _ = 1, 5 do P.OnEvent(p, "UNIT_THREAT_LIST_UPDATE", "nameplate3") end
    T.eq(painted, 0, "same color: left alone")
    P.OnEvent(p, "UNIT_FACTION", "nameplate3")
    T.eq(painted, 1, "other color events still repaint")
    P.UpdateColor = real
end)

T.test("nameplates: a fight's events do little work (health, flags, combat)", function()
    crowd()
    for i = 3, 10 do added("nameplate" .. i) end
    local ns = stub.nameplates
    local P, M = ns.Plate, ns.Manager
    local p = M.byUnit.nameplate3
    -- Health: the heal and absorb amounts have their own events.
    local reads, realHeals = 0, _G.UnitGetIncomingHeals
    _G.UnitGetIncomingHeals = function(...) reads = reads + 1; return realHeals(...) end
    for _ = 1, 10 do P.OnEvent(p, "UNIT_HEALTH", "nameplate3") end
    T.eq(reads, 0, "a hit doesn't re-read incoming heals")
    P.OnEvent(p, "UNIT_MAXHEALTH", "nameplate3")
    T.eq(reads, 1, "a new max does")
    _G.UnitGetIncomingHeals = realHeals
    -- The bar's range: set by a new max, not by every hit.
    local ranges, realRange = 0, p.health.SetMinMaxValues
    p.health.SetMinMaxValues = function(...) ranges = ranges + 1; return realRange(...) end
    for _ = 1, 10 do P.OnEvent(p, "UNIT_HEALTH", "nameplate3") end
    T.eq(ranges, 0, "a hit leaves the range alone")
    stub.units.nameplate3.maxHealth = 200
    P.OnEvent(p, "UNIT_MAXHEALTH", "nameplate3")
    T.eq(ranges, 1, "a new max sets it")
    T.eq(select(2, p.health:GetMinMaxValues()), 200)
    p.health.SetMinMaxValues = realRange
    -- Flags (tagging, entering combat) and threat: the bar, not the name.
    local names, realName = 0, P.UpdateName
    P.UpdateName = function(...) names = names + 1; return realName(...) end
    for _ = 1, 5 do P.OnEvent(p, "UNIT_FLAGS", "nameplate3") end
    T.eq(names, 0, "flags leave the name alone")
    -- Combat starting and a roster burst cost one pass over the bars, the frame after.
    local bars, realBar = 0, P.UpdateBarColor
    P.UpdateBarColor = function(...) bars = bars + 1; return realBar(...) end
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    for _ = 1, 10 do stub.FireEvent("GROUP_ROSTER_UPDATE") end
    T.eq(bars, 0, "nothing in the same frame")
    stub.RunTimers()
    local plates = 0
    for _ in pairs(M.byUnit) do plates = plates + 1 end
    T.eq(bars, plates, "one pass over the plates, not 11")
    T.eq(names, 0, "and no names")
    -- A roster burst that changes neither "in a group" nor "the tank": nothing.
    bars = 0
    for _ = 1, 10 do stub.FireEvent("GROUP_ROSTER_UPDATE") end
    stub.RunTimers()
    T.eq(bars, 0, "same group state: no repaint")
    -- Flags that change neither tapped nor the reaction: no repaint.
    for _ = 1, 5 do P.OnEvent(p, "UNIT_FLAGS", "nameplate3") end
    T.eq(bars, 0, "unchanged flags: bar left alone")
    stub.units.nameplate3.tapped = true
    P.OnEvent(p, "UNIT_FLAGS", "nameplate3")
    T.eq(bars, 1, "tapped by someone else: repainted")
    stub.units.nameplate3.tapped = nil
    P.UpdateName, P.UpdateBarColor = realName, realBar
    -- The class layers stay hidden without being touched again.
    local shows = 0
    for _, tex in pairs(p.classLayers) do
        local orig = tex.SetShown
        tex.SetShown = function(...) shows = shows + 1; return orig(...) end
    end
    P.UpdateColor(p)
    T.eq(shows, 0, "class layers already hidden: untouched")
end)

T.test("nameplates: the mouse lights only the plate it's on, asking only that plate", function()
    crowd()
    for i = 3, 10 do added("nameplate" .. i) end
    local M = stub.nameplates.Manager
    -- The game answers "mouseover" with that unit's plate.
    local get = C_NamePlate.GetNamePlateForUnit
    C_NamePlate.GetNamePlateForUnit = function(unit, ...)
        if unit == "mouseover" then
            for u, data in pairs(stub.units) do
                if data == stub.units.mouseover and u:find("^nameplate") then return get(u, ...) end
            end
            return nil
        end
        return get(unit, ...)
    end
    local asks, real = 0, _G.UnitIsUnit
    _G.UnitIsUnit = function(a, b) if b == "mouseover" then asks = asks + 1 end; return real(a, b) end
    local a, b = M.byUnit.nameplate4, M.byUnit.nameplate7
    stub.units.mouseover = stub.units.nameplate4; stub.FireEvent("UPDATE_MOUSEOVER_UNIT")
    T.truthy(a.hover:IsShown(), "the plate under the mouse lights")
    stub.units.mouseover = stub.units.nameplate7; stub.FireEvent("UPDATE_MOUSEOVER_UNIT")
    T.falsy(a.hover:IsShown(), "the one it left goes out")
    T.truthy(b.hover:IsShown())
    T.truthy(asks <= 2, "only the plate under the mouse is asked (" .. asks .. ", 20 before)")
    stub.units.mouseover = nil
    stub.RunOnUpdate(M.hoverWatcher, 0.01)
    T.falsy(b.hover:IsShown(), "the mouse off every unit: out")
    -- Its strength is the player's choice: brighter, or none at all.
    DaylightUI:Set("Nameplates", "hoverLight", 0.4)
    stub.units.mouseover = stub.units.nameplate4; stub.FireEvent("UPDATE_MOUSEOVER_UNIT")
    T.truthy(a.hover:IsShown())
    T.near(a.hover:GetAlpha(), 0.4, 0.001)
    stub.units.mouseover = nil
    stub.RunOnUpdate(M.hoverWatcher, 0.01)
    DaylightUI:Set("Nameplates", "hoverLight", 0)
    stub.units.mouseover = stub.units.nameplate4; stub.FireEvent("UPDATE_MOUSEOVER_UNIT")
    T.falsy(a.hover:IsShown(), "at 0 a plate never lights")
    stub.units.mouseover = nil
    stub.RunOnUpdate(M.hoverWatcher, 0.01)
    _G.UnitIsUnit, C_NamePlate.GetNamePlateForUnit = real, get
end)

T.test("nameplates: the mouse going straight from a totem to another plate puts the badge's light out", function()
    login()
    stub.units.nameplate3 = { name = "Searing Totem", minion = true, hostile = true, reaction = 2, health = 5, maxHealth = 5 }
    local totem, mob = added("nameplate3"), added("nameplate1")
    local get = C_NamePlate.GetNamePlateForUnit
    C_NamePlate.GetNamePlateForUnit = function(unit, ...)
        if unit == "mouseover" then
            for u, data in pairs(stub.units) do
                if data == stub.units.mouseover and u:find("^nameplate") then return get(u, ...) end
            end
            return nil
        end
        return get(unit, ...)
    end
    stub.units.mouseover = stub.units.nameplate3; stub.FireEvent("UPDATE_MOUSEOVER_UNIT")
    T.truthy(totem.badge.hover:IsShown(), "the badge lights under the mouse")
    stub.units.mouseover = stub.units.nameplate1; stub.FireEvent("UPDATE_MOUSEOVER_UNIT")
    T.falsy(totem.badge.hover:IsShown(), "and goes out when the mouse moves on")
    T.truthy(mob.hover:IsShown())
    C_NamePlate.GetNamePlateForUnit = get
end)

T.test("nameplates: a rogue's target switch moves the combo row without rebuilding it", function()
    local ns = login(function() stub.units.player.class = "ROGUE" end)
    for i = 3, 6 do
        stub.units["nameplate" .. i] = { name = "Whelp " .. i, hostile = true, reaction = 2, health = 50, maxHealth = 100, pct = 50 }
        added("nameplate" .. i)
    end
    stub.units.target = stub.units.nameplate3
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local S = DaylightUI.Style
    local shells, slants = 0, 0
    local realShell, realSlant = S.Shell, S.Slant
    S.Shell = function(...) shells = shells + 1; return realShell(...) end
    S.Slant = function(...) slants = slants + 1; return realSlant(...) end
    for i = 4, 6 do
        stub.units.target = stub.units["nameplate" .. i]
        stub.FireEvent("PLAYER_TARGET_CHANGED")
    end
    S.Shell, S.Slant = realShell, realSlant
    local row = ns.Combo.row
    T.eq(row:GetParent(), ns.Manager.byUnit.nameplate6, "on the new target")
    T.eq(shells, 0, "same-size plates: the pips keep their shells (15 before)")
    T.eq(slants, 0, "no pip slants, no hidden cast bars laid out (21 before)")
    -- A setting change still lays the pips out again.
    DaylightUI:Set("Nameplates", "comboHeight", 7); stub.RunTimers()
    T.eq(row.pips[1]:GetHeight(), 7)
    stub.units.target = nil
end)

T.test("nameplates: a plate coming or going doesn't check every other plate", function()
    crowd()
    for i = 3, 9 do added("nameplate" .. i) end
    local M = stub.nameplates.Manager
    local checks, real = 0, M.Usable
    M.Usable = function(...) checks = checks + 1; return real(...) end
    added("nameplate10")
    T.truthy(checks <= 3, "a new plate checks itself, not the other nine (" .. checks .. ")")
    local names, realName = 0, stub.nameplates.Plate.UpdateName
    stub.nameplates.Plate.UpdateName = function(...) names = names + 1; return realName(...) end
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate10")
    added("nameplate10")
    stub.nameplates.Plate.UpdateName = realName
    T.eq(names, 1, "set up: its name written once")
    checks = 0
    checks = 0
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate4")
    T.truthy(checks <= 2, "a plate going: the same (" .. checks .. ")")
    M.Usable = real
    -- Your target coming into view still sizes everything.
    stub.units.target = stub.units.nameplate6
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate6")
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    added("nameplate6")
    T.truthy(M.byUnit.nameplate6.isTarget)
    T.eq(M.byUnit.nameplate6.sizeGroup, "target")
    stub.units.target = nil
end)

T.test("nameplates: a rogue's energy ticks don't walk every plate", function()
    local ns = login(function() stub.units.player.class = "ROGUE" end)
    for i = 3, 10 do
        stub.units["nameplate" .. i] = { name = "Whelp " .. i, hostile = true, reaction = 2, health = 50, maxHealth = 100, pct = 50 }
        added("nameplate" .. i)
    end
    stub.units.target = stub.units.nameplate5
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local row = ns.Combo.row
    T.eq(row:GetParent(), ns.Manager.byUnit.nameplate5)
    local checks, real = 0, ns.Manager.StillUsable
    ns.Manager.StillUsable = function(...) checks = checks + 1; return real(...) end
    stub.comboPoints = 2
    for _ = 1, 20 do stub.FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS") end
    ns.Manager.StillUsable = real
    T.eq(checks, 0, "20 ticks on the same target: no plate walked")
    T.eq(row.pips[2].bar:GetValue(), 2, "the count still follows")
    -- Energy ticks (the same event, another power) leave the row alone.
    local placed, realPlace = 0, ns.Combo.Place
    ns.Combo.Place = function(...) placed = placed + 1; return realPlace(...) end
    for _ = 1, 20 do stub.FireEvent("UNIT_POWER_FREQUENT", "player", "ENERGY") end
    T.eq(placed, 0, "energy ticks: no combo update")
    T.falsy(ns.Combo.row:IsEventRegistered("UNIT_POWER_UPDATE"), "one power event, not two")
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", stub.Secret("COMBO_POINTS"))
    T.eq(placed, 1, "a secret power type still updates")
    ns.Combo.Place = realPlace
    stub.units.target = nil
end)

T.devtest("nameplates: /dui platecost (dev) noauras and off switch the aura containers and the plates off, and full puts them back", function()
    login()
    local p = added("nameplate1")
    local dev = {}
    assert(loadfile("DaylightUI_Dev/PlateCost.lua"))("DaylightUI_Dev", dev)
    local d = p.auras.debuffs
    T.truthy(d:IsShown(), "debuffs on to start")
    DaylightUI.RunCommand("platecost noauras")
    T.falsy(d:IsShown(), "aura containers off")
    T.truthy(p:IsShown(), "the plate stays")
    DaylightUI.RunCommand("platecost off")
    T.falsy(p:IsShown(), "the plate hidden for real")
    DaylightUI.RunCommand("platecost full")
    T.truthy(p:IsShown())
    T.truthy(d:IsShown(), "aura containers back")
end)


-- Locked aura buttons under restrictions
local function lockSites()
    local out = {}
    for site, n in pairs(stub.lockSites) do out[#out + 1] = string.format("%4d  %s", n, site) end
    table.sort(out)
    return "\n" .. table.concat(out, "\n")
end

T.test("nameplates: a plate put up in a battleground touches no locked aura button; a new size waits for the match's end", function()
    local NP = login()
    stub.units.nameplate3 = { name = "Kobold", hostile = true, reaction = 2, health = 10, maxHealth = 10 }
    stub.SetRestriction("PvPMatch", true)
    local p = added("nameplate3")    -- a fresh plate from the spares, laid out from scratch
    T.truthy(p, "put up")
    T.eq(stub.lockErrors, 0, lockSites())
    local btn = p.auras.debuffs.__groups.mine.button
    local w = btn:GetWidth()
    DaylightUI:Set("Nameplates", "debuffSize", 30)
    stub.RunTimers()
    T.eq(stub.lockErrors, 0, lockSites())
    T.eq(btn:GetWidth(), w, "waits for the match to end")
    stub.SetRestriction("PvPMatch", false)
    stub.RunTimers()
    T.eq(btn:GetWidth(), 30, "then takes the new size")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The client's duration cooldown on one of a plate's debuff icons.
local function debuffClock(p)
    local btn = p.auras.debuffs.__groups.mine.button
    for _, child in ipairs({ btn:GetChildren() }) do
        if child:GetObjectType() == "Cooldown" then return child end
    end
end

T.test("nameplates: the debuff cooldown swipe switch reaches every plate, and waits out a battleground", function()
    login()
    stub.units.nameplate3 = { name = "Kobold", hostile = true, reaction = 2, health = 10, maxHealth = 10 }
    local p = added("nameplate1")
    local cd = debuffClock(p)
    T.truthy(cd, "the icon has its clock")
    T.falsy(cd:GetDrawSwipe(), "off by default")
    DaylightUI:Set("Nameplates", "debuffSwipe", true)
    stub.RunTimers()
    T.truthy(cd:GetDrawSwipe(), "on for a plate already up")
    T.truthy(cd.__cdReverse, "darkens as the time runs out, like the unit frames'")
    local icon = cd:GetParent()
    for _, fs in ipairs({ icon.__time, icon.__count }) do
        T.truthy(fs:GetParent():GetFrameLevel() > cd:GetFrameLevel(), "the time and count are over the sweep")
    end
    T.truthy(debuffClock(added("nameplate3")):GetDrawSwipe(), "and a plate put up afterwards")
    -- Under the client's restrictions the icons are locked: the change waits.
    stub.SetRestriction("PvPMatch", true)
    DaylightUI:Set("Nameplates", "debuffSwipe", false)
    stub.RunTimers()
    T.eq(stub.lockErrors, 0, lockSites())
    T.truthy(cd:GetDrawSwipe(), "waits for the match to end")
    stub.SetRestriction("PvPMatch", false)
    stub.RunTimers()
    T.falsy(cd:GetDrawSwipe(), "then goes off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a unit leaving after the game took its frame back is fine", function()
    login()
    added("nameplate1")
    local uf = plates[1].UnitFrame
    plates[1].UnitFrame = nil      -- the game releases its frame to its pool first
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(stub.nameplates.Manager.IsHeld(uf), "held until the game hands it out again")
    T.isnil(stub.nameplates.Manager.byUnit.nameplate1)
end)

T.test("nameplates: an error while putting ours on leaves nothing half done", function()
    local NP = login()
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")    -- up since login
    local spares = NP.Manager.Spares()
    local real = NP.Plate.Anchor
    NP.Plate.Anchor = function() error("boom") end
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
    NP.Plate.Anchor = real
    stub.RunTimers()
    T.isnil(NP.Manager.byUnit.nameplate1, "not counted as ours")
    T.eq(NP.Manager.Spares(), spares, "our plate back with the spares")
    T.eq(plates[1].UnitFrame:GetAlpha(), 1, "the game's plate still in view")
    T.truthy(#stub.errors >= 1, "the error is reported")
end)

-- The game's plate keeps pointing at the last stacking frame it was handed. So
-- each game plate has one of its own that never leaves it, like its click frame.
T.test("nameplates: a game plate keeps its own stacking frame after our plate leaves", function()
    login()
    local p = added("nameplate1")
    local np = plates[1]
    local box = np.__stack
    T.eq(p.stack, box, "our plate sizes this game plate's frame")
    T.eq(box:GetParent(), np, "right on the game's plate")
    local _, rel = box:GetPoint(1)
    T.eq(rel, np, "pinned to it, never through our frames")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.eq(np.__stack, box, "still its own")
    T.eq(box:GetParent(), np, "still on it")
    T.isnil(p.stack, "our plate carries none away")
    T.eq(np.__hit:GetParent(), np, "its click frame stays on that game plate, never one that moves on")
end)

T.test("nameplates: our plate moving on leaves the first game plate's stacking frame behind", function()
    login()
    local p = added("nameplate1")
    local first = plates[1].__stack
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate2")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1") -- last back with the spares, so first out again
    -- The same kind of unit, so its plate needs no new layout and is the one picked.
    stub.units.nameplate2 = stub.units.nameplate1
    local q = added("nameplate2")
    T.eq(q, p, "the same plate of ours, on another game plate")
    T.truthy(plates[2].__stack ~= first, "the second game plate has a frame of its own")
    T.eq(plates[2].__stack:GetParent(), plates[2])
    T.eq(plates[1].__stack, first, "the first still points at its own")
    T.eq(first:GetParent(), plates[1], "which never left it")
    -- Emptied as ours left, EllesmereUI's way: the next unit on that game plate is
    -- spaced by nothing of Daylight UI's until a plate of ours sizes it again.
    T.falsy(first:IsShown(), "hidden")
    T.eq(first:GetNumPoints(), 0, "and pinned nowhere")
end)

T.test("nameplates: a plate of ours that can't be used any more leaves the game plate's stacking frame on it", function()
    local NP = login()
    added("nameplate1")
    local box = plates[1].__stack
    local real = NP.Manager.Usable
    NP.Manager.Usable = function() return false end
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    NP.Manager.Usable = real
    T.eq(box:GetParent(), plates[1])
    T.eq(plates[1].__stack, box)
end)

T.test("nameplates: our plate sizes the stacking frame of the game plate it lands on", function()
    login()
    DaylightUI:Set("Nameplates", "stackFriendly", true) -- its next plate is a friendly player's
    local p = added("nameplate1")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    local NP = stub.nameplates
    local np = plates[2]
    NP.Plate.Attach(p, np)         -- as Manager.Added puts a spare on the next game plate
    NP.Plate.Install(p, "nameplate2")
    T.eq(p.stack:GetParent(), np)
    local _, rel = p.stack:GetPoint(1)
    T.eq(rel, np, "pinned to the new one, not the old")
    T.truthy(p.stack:IsShown())
    T.truthy(p.stack:GetWidth() > 1 and p.stack:GetHeight() > 1, "sized for this plate")
end)

T.test("nameplates: the stacking frames are built at login, one for each plate the game can show", function()
    local made = 0
    local NP = login()
    local real = _G.CreateFrame
    _G.CreateFrame = function(...) made = made + 1 return real(...) end
    added("nameplate1")
    _G.CreateFrame = real
    T.eq(made, 0, "none built as a plate comes up")
    T.truthy(NP.Manager.stackOf[plates[1]], "this game plate's own")
end)

T.test("nameplates: the pool covers every plate the game can show, built at login", function()
    local NP = login()
    T.eq(NP.Manager.PREPARE, 40)
    for i = 3, 40 do
        stub.units["nameplate" .. i] = { name = "Mob" .. i, hostile = true, reaction = 2, health = 10, maxHealth = 10 }
    end
    local made, real = 0, NP.Plate.Create
    NP.Plate.Create = function(...) made = made + 1; return real(...) end
    stub.EnterCombat()
    for i = 1, 40 do stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate" .. i) end
    NP.Plate.Create = real
    T.eq(made, 0, "no plate built mid-fight")
end)

T.test("nameplates: a walk over the plates asks each plate once, not its pieces", function()
    local NP = login()
    local p = added("nameplate1")
    local asks = 0
    for _, f in ipairs({ p, p.hp, p.cast }) do
        local real = f.GetEffectiveScale
        f.GetEffectiveScale = function(...) asks = asks + 1; return real(...) end
    end
    NP.Manager.Each(function() end)
    T.eq(asks, 1)
end)

T.test("nameplates: a settings refresh writes the name once", function()
    local NP = login()
    local p = added("nameplate2")
    local names, real = 0, NP.Plate.UpdateName
    NP.Plate.UpdateName = function(...) names = names + 1; return real(...) end
    local texts, realC = 0, NP.Plate.UpdateClassText
    NP.Plate.UpdateClassText = function(...) texts = texts + 1; return realC(...) end
    NP.Plate.UpdateAll(p)
    NP.Plate.UpdateName, NP.Plate.UpdateClassText = real, realC
    T.eq(names, 1)
    T.eq(texts, 1)
end)

T.test("nameplates: an interrupt slices the cast bar (a line across, then it splits in two); a new cast or the plate going ends it", function()
    login()
    local DUI = DaylightUI
    stub.units.player.guid = "Player-1-00000001"
    local p = added("nameplate1")
    local k = p.blade
    T.truthy(k and not k:IsShown(), "built with the plate, hidden")
    T.eq(k:GetParent(), p, "on the plate, so it outlives the bar's hold")
    local u = stub.units.nameplate1
    u.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", "Cast-1", 133, "Player-1-00000001", nil)
    T.truthy(k:IsShown(), "your kick")
    local r, g, b = DUI.Style.Accent()
    T.rgb(k.line.__vertex, { r, g, b }, "cut in the accent")
    T.truthy(p.cast.light:GetAlpha() > 0.8, "the bar flashes")
    T.falsy(k.halves[1]:IsShown(), "the bar holds while the line runs across")
    local d = DUI.Motion.Driver()
    for _ = 1, 12 do stub.RunOnUpdate(d, 1 / 60) end
    T.truthy(k.halves[1]:IsShown() and k.halves[2]:IsShown(), "then it splits in two")
    T.eq(p.cast:GetAlpha(), 0, "the halves stand in for the bar")
    T.rgb(k.halves[1].fill.__vertex, stub.nameplates.Cast.INTERRUPTED, "in the interrupted red")
    u.cast = nil
    stub.RunTimers()
    for _ = 1, 120 do
        if not (d and d:GetScript("OnUpdate")) then break end
        stub.RunOnUpdate(d, 1 / 60)
    end
    T.falsy(k:IsShown(), "then gone")
    T.eq(p.cast:GetAlpha(), 1, "the bar's own alpha back for the next cast")
    -- Someone else's, or a secret one under restrictions: warm white.
    local W = DUI.Motion.BLADE_EDGE
    u.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    stub.SetRestriction("Encounter", true)
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", "Cast-1", 133, "Player-1-00000001", nil)
    stub.SetRestriction("Encounter", false)
    T.truthy(k:IsShown())
    T.rgb(k.line.__vertex, W, "a secret kicker: warm white")
    for _ = 1, 12 do stub.RunOnUpdate(d, 1 / 60) end
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.falsy(k:IsShown(), "a new cast ends it")
    T.eq(p.cast:GetAlpha(), 1, "and shows its bar")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", "Cast-1", 133, "Player-1-00000002", nil)
    T.rgb(k.line.__vertex, W, "someone else's: warm white")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.falsy(k:IsShown(), "the plate going ends it")
    local masks = #(k.line.__masks or {}) + #(k.tip.__masks or {}) + #(k.burst.__masks or {})
    for _, h in ipairs(k.halves) do masks = masks + #(h.edge.__masks or {}) + #(h.fill.__masks or {}) end
    T.eq(masks, 0, "no masks")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: every interrupt animation plays, stands in for the bar, and gives it back (no masks)", function()
    login()
    local DUI = DaylightUI
    stub.units.player.guid = "Player-1-00000001"
    local p = added("nameplate1")
    local k, u = p.blade, stub.units.nameplate1
    local d
    for _, style in ipairs(DUI.Motion.KICKS) do
        DUI:Set("Nameplates", "kickStyle", style)
        u.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) }
        stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
        stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", "Cast-1", 133, "Player-1-00000001", nil)
        T.truthy(k:IsShown(), style .. " plays")
        T.eq(k.style, style, style .. " is the one picked")
        d = d or DUI.Motion.Driver()
        for _ = 1, 20 do stub.RunOnUpdate(d, 1 / 60) end
        local shown = 0
        for _, h in ipairs(k.pieces) do if h:IsShown() then shown = shown + 1 end end
        T.truthy(shown > 0, style .. ": its pieces stand in for the bar")
        T.eq(p.cast:GetAlpha(), 0, style .. ": the bar hidden under them")
        u.cast = nil
        stub.RunTimers()
        for _ = 1, 120 do
            if not d:GetScript("OnUpdate") then break end
            stub.RunOnUpdate(d, 1 / 60)
        end
        T.falsy(k:IsShown(), style .. ": then gone")
        T.eq(p.cast:GetAlpha(), 1, style .. ": the bar's alpha back")
    end
    local masks = 0
    for _, h in ipairs(k.pieces) do masks = masks + #(h.edge.__masks or {}) + #(h.fill.__masks or {}) end
    for _, e in ipairs(k.sparks) do masks = masks + #(e.__masks or {}) end
    T.eq(masks, 0, "no masks")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: 'Kicked by' names who interrupted in their class color, secret or not; the plate going hides it", function()
    login()
    local DUI = DaylightUI
    stub.units.player.guid = "Player-1-00000001"
    stub.units.party1 = { name = "Valeera", isPlayer = true, class = "ROGUE", guid = "Player-1-00000002" }
    local p = added("nameplate1")
    local t, u = p.kickTag, stub.units.nameplate1
    T.truthy(t and not t:IsShown(), "built with the plate, hidden")
    u.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", "Cast-1", 133, "Player-1-00000002", nil)
    T.truthy(t:IsShown(), "shown")
    T.eq(stub.Text(t.name), "Valeera")
    T.eq(stub.Text(t.label), "Kicked by")
    T.rgb(t.name.__textColor, { DUI.Style.ClassTextColor("ROGUE") }, "in the rogue's class color")
    local _, rel = t:GetPoint(1)
    T.eq(rel, p.cast, "beside the cast bar")
    -- Under restrictions the client hands the GUID over as a secret. The name
    -- still shows (SetText takes it) and the color falls back to white.
    u.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    stub.SetRestriction("Encounter", true)
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", "Cast-1", 133, "Player-1-00000002", nil)
    stub.SetRestriction("Encounter", false)
    T.eq(stub.Text(t.name), "Valeera", "a secret kicker's name still shows")
    stub.RunTimers()
    local d = DUI.Motion.Driver()
    for _ = 1, 60 do
        if not d:GetScript("OnUpdate") then break end
        stub.RunOnUpdate(d, 1 / 60)
    end
    T.falsy(t:IsShown(), "then it fades out")
    -- Switched off: nothing.
    DUI:Set("Nameplates", "kickedBy", false)
    u.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", "Cast-1", 133, "Player-1-00000002", nil)
    T.falsy(t:IsShown(), "off: no tag")
    DUI:Set("Nameplates", "kickedBy", true)
    u.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", "Cast-1", 133, "Player-1-00000002", nil)
    T.truthy(t:IsShown())
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.falsy(t:IsShown(), "the plate going hides it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the target outline runs along a gradient accent: Daylight's image, or the class pair", function()
    login()
    stub.units.player = stub.units.player or { name = "Me", isPlayer = true }
    stub.units.player.class = "MAGE"
    local p = added("nameplate1")
    stub.units.target = stub.units.nameplate1
    DaylightUI:Set("Nameplates", "targetAccent", true)
    DaylightUI:Set("general", "accent", "classGradient")
    stub.RunTimers()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local S = DaylightUI.Style
    local lo, hi = S.AccentPair()
    local top = p.outline.pieces.TOP
    T.eq(top.__texture, stub.nameplates.Plate.LINE, "a plain line")
    T.truthy(top.__gradient, "the class pair across the long edge")
    T.near(top.__gradient[2].r, lo[1], 1e-6); T.near(top.__gradient[3].r, hi[1], 1e-6)
    T.near(p.outline.pieces.RIGHT.__vertex[1], hi[1], 1e-6, "the right end its light color")
    DaylightUI:Set("general", "accent", "gradient")
    stub.RunTimers()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(top.__texture, S.GRADIENT_FILE, "the Daylight sweep's image")
    stub.units.target = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: an enemy totem is a round badge in its element's color, and the game's minion plates are switched on", function()
    local cvars = {}
    login(function()
        _G.SetCVar = function(k, v) cvars[k] = v end
        stub.spells = { [3599] = { name = "Searing Totem" }, [8143] = { name = "Tremor Totem" } }
    end)
    T.eq(cvars.nameplateShowEnemyMinions, "1", "the game shows enemy pets and totems")
    stub.units.nameplate3 = { name = "Searing Totem III", minion = true, hostile = true, reaction = 2, health = 5, maxHealth = 5 }
    local NP = stub.nameplates
    local p = added("nameplate3")
    T.truthy(p.badge:IsShown(), "a badge")
    T.falsy(p.hp:IsShown(), "no bar")
    T.falsy(p.name:IsShown(), "no name")
    T.eq(p.badge.icon.__portraitUnit, "nameplate3", "its portrait, drawn by the game")
    T.rgb(p.badge.ring.__vertex, NP.Minion.COLORS.fire, "the fire color (any rank)")
    -- The ring fills only RING_OUTER of its image: drawn at the badge's size, the
    -- portrait stuck out past it.
    local s = p.badge:GetWidth()
    T.near(p.badge.ring:GetWidth() * NP.Minion.RING_OUTER, s, 0.01, "the ring's outer edge is the badge's edge")
    T.truthy(p.badge.icon:GetWidth() < s, "the portrait sits inside the ring")
    local enemy = added("nameplate1")
    T.falsy(enemy.badge:IsShown(), "a mob keeps its bar")
    T.truthy(enemy.hp:IsShown())
    -- Targeted: the accent glow eases in.
    stub.units.target = stub.units.nameplate3
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 30 do if d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 1 / 60) end end
    T.truthy(p.badge.glow:GetAlpha() > 0.5, "glows as your target")
    stub.units.target = nil
    -- Switched off: the bar again, and the game's switch off too.
    DaylightUI:Set("Nameplates", "minions", false)
    stub.RunTimers()
    T.falsy(p.badge:IsShown())
    T.truthy(p.hp:IsShown(), "a bar again")
    T.eq(cvars.nameplateShowEnemyMinions, "0")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a friendly totem is a badge instead of its name, a friendly pet keeps its name", function()
    login(function()
        stub.spells = { [5394] = { name = "Healing Stream Totem" } }
    end)
    stub.units.nameplate3 = { name = "Healing Stream Totem III", minion = true, reaction = 5, health = 5, maxHealth = 5 }
    stub.units.nameplate4 = { name = "Wolf", minion = true, reaction = 5, health = 50, maxHealth = 50 }
    local NP = stub.nameplates
    local p = added("nameplate3")
    T.truthy(p.friendly, "friendly")
    T.truthy(p.badge:IsShown(), "a badge")
    T.falsy(p.name:IsShown(), "no long name")
    T.rgb(p.badge.ring.__vertex, NP.Minion.COLORS.water, "ringed in its element's color")
    local pet = added("nameplate4")
    T.falsy(pet.badge:IsShown(), "a pet isn't a totem")
    T.truthy(pet.name:IsShown(), "it keeps its name")
    DaylightUI:Set("Nameplates", "friendly.totems", false)
    stub.RunTimers()
    T.falsy(p.badge:IsShown(), "switched off")
    T.truthy(p.name:IsShown(), "the name again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: friendly totem badges: their own size, picture, shape and border", function()
    login(function()
        stub.spells = { [5394] = { name = "Healing Stream Totem" } }
        C_Spell.GetSpellTexture = function(id) return 1000 + id end
    end)
    stub.units.nameplate3 = { name = "Healing Stream Totem III", minion = true, reaction = 5, health = 5, maxHealth = 5 }
    local NP = stub.nameplates
    local set = function(k, v) DaylightUI:Set("Nameplates", k, v); stub.RunTimers() end
    local p = added("nameplate3")
    local b = p.badge
    T.eq(b:GetWidth(), DaylightUI:Get("Nameplates", "minionSize"), "0: the enemy badges' size, as before")
    set("friendly.totemSize", 44)
    T.eq(b:GetWidth(), 44, "its own size")
    set("friendly.totemIcon", "spell")
    T.eq(b.icon.__texture, 1000 + 5394, "the spell's own icon, every rank by its first")
    T.truthy(b.masked, "cut round in a round badge")
    set("friendly.totemIcon", "element")
    T.eq(b.icon.__texture, NP.Minion.ELEMENT_ICONS.water, "its element's picture")
    set("friendly.totemShape", "square")
    T.falsy(b.ring:IsShown(), "no ring on a square")
    T.falsy(b.masked, "a square icon needs no mask")
    T.truthy(b.back:IsShown())
    for _, e in ipairs(b.edges) do
        T.truthy(e:IsShown(), "an edge on each side")
        T.rgb(e.__vertex, NP.Minion.COLORS.water, "in the element's color")
    end
    set("friendly.totemBorder", false)
    for _, e in ipairs(b.edges) do T.falsy(e:IsShown(), "border off") end
    T.eq(b.icon:GetWidth(), 44, "the picture takes the whole badge")
    set("friendly.totemShape", "round")
    T.falsy(b.ring:IsShown(), "no ring with the border off")
    set("friendly.totemIcon", "portrait")
    T.falsy(b.masked, "the game's portrait is round already")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a totem put down for the first time gets its picture once the game has it", function()
    login(function() stub.spells = { [5394] = { name = "Healing Stream Totem" } } end)
    stub.units.nameplate3 = { name = "Healing Stream Totem", minion = true, reaction = 5, health = 5, maxHealth = 5 }
    -- A model the client hasn't loaded yet draws no portrait; it sends
    -- UNIT_PORTRAIT_UPDATE (or UNIT_MODEL_CHANGED) once it has.
    local real = _G.SetPortraitTexture
    _G.SetPortraitTexture = function() end
    local p = added("nameplate3")
    T.truthy(p.badge:IsShown(), "a badge")
    T.eq(p.badge.icon.__portraitUnit, nil, "no picture yet")
    _G.SetPortraitTexture = real
    stub.FireEvent("UNIT_PORTRAIT_UPDATE", "nameplate3")
    T.eq(p.badge.icon.__portraitUnit, "nameplate3", "the picture once the game has it")
    p.badge.icon.__portraitUnit = nil
    stub.FireEvent("UNIT_MODEL_CHANGED", "nameplate3")
    T.eq(p.badge.icon.__portraitUnit, "nameplate3", "and when its model changes")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: friendly plates off in instances hands the player's own switches back on the way out", function()
    local cvars = { nameplateShowFriendlyPlayers = "1", nameplateShowFriendlyNpcs = "0" }
    login(function()
        _G.SetCVar = function(k, v) cvars[k] = v end
        _G.GetCVar = function(k) return cvars[k] end
    end)
    local root = DaylightUI.DB.Root()
    T.eq(cvars.nameplateShowFriendlyPlayers, "1", "off by default: left alone")
    DaylightUI:Set("Nameplates", "friendly.hideInInstance", true)
    stub.RunTimers()
    T.eq(cvars.nameplateShowFriendlyPlayers, "1", "the open world: left alone")
    T.eq(root.friendlyPlatesWas, nil)
    stub.instance = "party"; _G.IsInInstance = function() return stub.instance ~= nil end
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    T.eq(cvars.nameplateShowFriendlyPlayers, "0", "a dungeon: friendly players off")
    T.eq(cvars.nameplateShowFriendlyNpcs, "0")
    T.eq(root.friendlyPlatesWas.nameplateShowFriendlyPlayers, "1", "kept to hand back (saved: logging out inside)")
    -- Turned on again by the player inside, the kept value stays the first one.
    stub.FireEvent("ZONE_CHANGED_NEW_AREA")
    stub.RunTimers()
    T.eq(root.friendlyPlatesWas.nameplateShowFriendlyPlayers, "1")
    stub.instance = nil
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    T.eq(cvars.nameplateShowFriendlyPlayers, "1", "out: the player's own back")
    T.eq(cvars.nameplateShowFriendlyNpcs, "0", "their NPC plates were off: still off")
    T.eq(root.friendlyPlatesWas, nil)
    -- Switched off while inside: back at once.
    stub.instance = "raid"
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    T.eq(cvars.nameplateShowFriendlyPlayers, "0")
    DaylightUI:Set("Nameplates", "friendly.hideInInstance", false)
    stub.RunTimers()
    T.eq(cvars.nameplateShowFriendlyPlayers, "1", "the setting off: back")
    stub.instance = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a reused plate for the next totem shows its badge again (and the slim bar its portrait)", function()
    login(function() stub.spells = { [3599] = { name = "Searing Totem" } } end)
    stub.units.nameplate3 = { name = "Searing Totem", minion = true, hostile = true, reaction = 2, health = 5, maxHealth = 5 }
    local p = added("nameplate3")
    T.truthy(p.badge:IsShown())
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    local again = added("nameplate3")
    T.eq(again, p, "the same plate, reused")
    T.truthy(again.badge:IsShown(), "the badge again, not an empty plate")
    DaylightUI:Set("Nameplates", "minionStyle", "bar")
    stub.RunTimers()
    T.truthy(p.badge.mini:IsShown())
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    added("nameplate3")
    T.truthy(p.badge.mini:IsShown(), "the slim bar's portrait again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: in a battleground a minion's name is hidden: still a badge, in the enemy color", function()
    login(function() stub.spells = { [3599] = { name = "Searing Totem" } } end)
    stub.units.nameplate3 = { name = stub.Secret("Searing Totem"), minion = true, hostile = true, reaction = 2, health = 5, maxHealth = 5 }
    local p = added("nameplate3")
    T.truthy(p.badge:IsShown(), "a badge all the same")
    local r = p.badge.ring.__vertex[1]
    T.truthy(r > p.badge.ring.__vertex[3], "the enemy red, not an element")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the slim bar look: a short bar in the totem's color, its portrait beside it, the name above", function()
    login(function() stub.spells = { [5394] = { name = "Healing Stream Totem" } } end)
    DaylightUI:Set("Nameplates", "minionStyle", "bar")
    stub.RunTimers()
    stub.units.nameplate3 = { name = "Healing Stream Totem", minion = true, hostile = true, reaction = 2, health = 5, maxHealth = 5 }
    local NP = stub.nameplates
    local p = added("nameplate3")
    local enemy = added("nameplate1")
    T.falsy(p.badge:IsShown(), "no badge")
    T.truthy(p.hp:IsShown(), "a bar")
    T.truthy(p.name:IsShown(), "and its name")
    T.falsy(p.level:IsShown(), "no level")
    T.truthy(p.hp:GetWidth() < enemy.hp:GetWidth(), "shorter than a mob's")
    T.truthy(p.badge.mini:IsShown(), "its portrait beside it")
    T.eq(p.badge.mini.__portraitUnit, "nameplate3")
    local grad = p.health:GetStatusBarTexture().__gradient
    T.truthy(grad, "a gradient fill")
    local hi = grad[3]
    T.truthy(hi.b > hi.r, "in the water color")
    -- Back to the badge: the bar goes, the portrait beside it too.
    DaylightUI:Set("Nameplates", "minionStyle", "badge")
    stub.RunTimers()
    T.truthy(p.badge:IsShown())
    T.falsy(p.badge.mini:IsShown())
    T.falsy(p.hp:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: Fade other plates dims every plate but your target and a casting one", function()
    login()
    stub.units.nameplate3 = { name = "Wolf", hostile = true, reaction = 2 }
    local a, b, c = added("nameplate1"), added("nameplate2"), added("nameplate3")
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(c:GetAlpha(), 1, "off by default: nothing fades")
    DaylightUI:Set("Nameplates", "dimOthers", true)
    DaylightUI:Set("Nameplates", "dimAlpha", 0.4)
    stub.RunTimers()
    -- Eased down, not a jump.
    local d = DaylightUI.Motion.Driver()
    stub.RunOnUpdate(d, 0.05)
    local mid = c:GetAlpha()
    T.truthy(mid < 1 and mid > 0.4, "on its way down")
    for _ = 1, 30 do if d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 1 / 60) end end
    T.eq(a:GetAlpha(), 1, "your target stays full")
    T.near(b:GetAlpha(), 0.4, 1e-6, "a friendly plate fades")
    T.near(c:GetAlpha(), 0.4, 1e-6, "another enemy fades")
    -- A cast brings it back to full; its end fades it again.
    DaylightUI.DB.General().motion = false
    stub.units.nameplate3.cast = { name = "Howl", texture = 1, notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate3")
    T.eq(c:GetAlpha(), 1, "casting: full")
    stub.units.nameplate3.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "nameplate3")
    T.near(c:GetAlpha(), 0.4, 1e-6, "cast over: faded again")
    -- A plate put up while you have a target starts faded.
    stub.units.nameplate4 = { name = "Boar", hostile = true, reaction = 2 }
    T.near(added("nameplate4"):GetAlpha(), 0.4, 1e-6, "a new plate starts faded")
    -- No target: every plate full.
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(b:GetAlpha(), 1); T.eq(c:GetAlpha(), 1)
    -- A plate going away is handed on full.
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    T.eq(c:GetAlpha(), 1, "reset for its next unit")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: Fade out of range enemies by your class's attacks", function()
    login()
    DaylightUI.DB.General().motion = false
    stub.units.player.class = "MAGE"
    stub.knownSpells[133] = true -- Fireball
    stub.FireEvent("SPELLS_CHANGED")
    stub.units.nameplate3 = { name = "Wolf", hostile = true, reaction = 2, spellRange = false }
    local a, b, c = added("nameplate1"), added("nameplate2"), added("nameplate3")
    stub.RunTickers()
    T.eq(c:GetAlpha(), 1, "off by default: nothing fades")
    DaylightUI:Set("Nameplates", "rangeFade", true)
    DaylightUI:Set("Nameplates", "rangeAlpha", 0.3)
    stub.RunTimers()
    stub.RunTickers()
    T.near(c:GetAlpha(), 0.3, 1e-6, "Fireball can't reach it: faded")
    T.eq(b:GetAlpha(), 1, "a friendly plate never fades")
    -- Walks into range.
    stub.units.nameplate3.spellRange = true
    stub.RunTickers()
    T.eq(c:GetAlpha(), 1, "in reach: full")
    stub.units.nameplate3.spellRange = false
    stub.RunTickers()
    -- Your target and a casting plate stay full.
    stub.units.target = stub.units.nameplate3
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(c:GetAlpha(), 1, "your target stays full")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.near(c:GetAlpha(), 0.3, 1e-6)
    stub.units.nameplate3.cast = { name = "Howl", texture = 1, notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate3")
    T.eq(c:GetAlpha(), 1, "casting: full")
    stub.units.nameplate3.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "nameplate3")
    T.near(c:GetAlpha(), 0.3, 1e-6, "cast over: faded again")
    -- Nothing known that can tell: no fade.
    stub.knownSpells[133] = nil
    stub.RunTickers()
    T.eq(c:GetAlpha(), 1, "no attack known: full")
    -- A hunter: Auto Shot says no up close, Wing Clip reaches. Raptor Strike
    -- goes off on the next swing and says yes at any distance, so it can't tell.
    stub.knownSpells[75], stub.knownSpells[2973], stub.knownSpells[2974] = true, true, true
    stub.units.player.class = "HUNTER"
    stub.FireEvent("SPELLS_CHANGED")
    stub.units.nameplate3.spellRange = { [75] = false, [2974] = true }
    stub.RunTickers()
    T.eq(c:GetAlpha(), 1, "melee reach counts")
    stub.units.nameplate3.spellRange = { [75] = false, [2974] = false }
    stub.RunTickers()
    T.near(c:GetAlpha(), 0.3, 1e-6, "neither reaches: faded, whatever Raptor Strike says")
    stub.knownSpells[75], stub.knownSpells[2973], stub.knownSpells[2974] = nil, nil, nil
    -- A warrior with Heroic Strike and Rend, far away: Rend says no.
    stub.knownSpells[78], stub.knownSpells[772] = true, true
    stub.units.player.class = "WARRIOR"
    stub.FireEvent("SPELLS_CHANGED")
    stub.units.nameplate3.spellRange = { [772] = false }
    stub.RunTickers()
    T.near(c:GetAlpha(), 0.3, 1e-6, "warrior out of reach: faded, whatever Heroic Strike says")
    stub.units.nameplate3.spellRange = { [772] = true }
    stub.RunTickers()
    T.eq(c:GetAlpha(), 1, "Rend reaches: full")
    stub.knownSpells[78], stub.knownSpells[772] = nil, nil
    -- Off again: every plate back to full, and a removed plate leaves full.
    DaylightUI:Set("Nameplates", "rangeFade", false)
    stub.RunTimers()
    T.eq(c:GetAlpha(), 1, "off: full")
    DaylightUI:Set("Nameplates", "rangeFade", true)
    stub.RunTimers()
    stub.RunTickers()
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    T.eq(c:GetAlpha(), 1, "reset for its next unit")
    T.eq(a:GetAlpha(), 1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- As in the client, the curve is evaluated inside the game and the answer
-- comes back secret. Runs fn(alpha) with that in place.
local function withExecuteCurves(fn)
    local saved = { curves = _G.C_CurveUtil, pct = _G.UnitHealthPercent }
    _G.C_CurveUtil = { CreateCurve = function()
        local c = { pts = {} }
        function c:AddPoint(x, y) self.pts[#self.pts + 1] = { x, y } end
        function c:Eval(x)
            for i = 2, #self.pts do
                local a, b = self.pts[i - 1], self.pts[i]
                if x <= b[1] then return a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1]) end
            end
            return self.pts[#self.pts][2]
        end
        return c
    end }
    _G.UnitHealthPercent = function(u, predicted, curve)
        if type(curve) ~= "table" or not curve.Eval then return saved.pct(u, predicted, curve) end
        local x = stub.units[u]
        return stub.Secret(curve:Eval(stub.Plain(x.health) / stub.Plain(x.maxHealth)))
    end
    local function alpha(t)
        local a = t:GetAlpha()
        if type(a) == "table" then return stub.Plain(a) end
        return a
    end
    local ok, err = pcall(fn, alpha)
    _G.C_CurveUtil, _G.UnitHealthPercent = saved.curves, saved.pct
    if not ok then error(err, 0) end
end

T.test("nameplates: friendly bars can wait for a fight, and name only until then", function()
    login()
    DaylightUI:Set("Nameplates", "friendly.enabled", true)
    DaylightUI:Set("Nameplates", "friendly.barWhen", "combat")
    stub.RunTimers()
    local p, mob = added("nameplate2"), added("nameplate1")
    T.falsy(p.hp:IsShown(), "out of a fight: just the name")
    T.truthy(mob.hp:IsShown(), "enemies keep their bar")
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.truthy(p.hp:IsShown(), "a fight: the bar shows at once")
    T.eq(stub.Plain(p.health:GetValue()), stub.units.nameplate2.health, "with today's health")
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    T.falsy(p.hp:IsShown(), "back to the name after it")
    DaylightUI:Set("Nameplates", "friendly.barWhen", "always")
    stub.RunTimers()
    T.truthy(p.hp:IsShown(), "always: as before")
end)

T.test("nameplates: friendly bars can show when hurt, through the full-health curve", function()
    withExecuteCurves(function(alpha)
        login()
        DaylightUI:Set("Nameplates", "friendly.enabled", true)
        DaylightUI:Set("Nameplates", "friendly.barWhen", "hurt")
        stub.RunTimers()
        stub.units.nameplate2.health = 100
        local p = added("nameplate2")
        T.truthy(p.hp:IsShown(), "laid out, so it can show the moment they're hurt")
        T.eq(alpha(p.hp), 0, "full health: see-through")
        T.eq(type(p.hp:GetAlpha()), "table", "the curve's secret answer, handed on whole")
        stub.units.nameplate2.health = 40
        stub.FireEvent("UNIT_HEALTH", "nameplate2")
        T.eq(alpha(p.hp), 1, "hurt: it shows")
        stub.units.nameplate2.health = 100
        stub.FireEvent("UNIT_HEALTH", "nameplate2")
        stub.FireEvent("PLAYER_REGEN_DISABLED")
        T.eq(alpha(p.hp), 1, "in a fight it always shows")
        stub.FireEvent("PLAYER_REGEN_ENABLED")
        T.eq(alpha(p.hp), 0)
        DaylightUI:Set("Nameplates", "friendly.barWhen", "always")
        stub.RunTimers()
        T.eq(alpha(p.hp), 1, "always: back to full")
    end)
end)


T.test("nameplates: a hidden hurt bar takes your target's outline, glow and arrows with it", function()
    withExecuteCurves(function(alpha)
        login()
        DaylightUI:Set("Nameplates", "friendly.enabled", true)
        DaylightUI:Set("Nameplates", "friendly.barWhen", "hurt")
        DaylightUI:Set("Nameplates", "targetArrows", "sides")
        stub.RunTimers()
        stub.units.nameplate2.health = 100
        local p = added("nameplate2")
        stub.units.target = stub.units.nameplate2
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.RunTimers()
        T.truthy(p.outline:IsShown(), "your target is marked")
        T.eq(alpha(p.hp), 0, "full health: bar hidden")
        T.eq(alpha(p.outline), 0, "no outline round a hidden bar")
        T.eq(alpha(p.arrows.left:GetParent()), 0, "no arrows pointing at nothing")
        T.eq(p.focusMark[1]:GetParent(), p.arrows.left:GetParent(), "the group focus mark goes with them")
        DaylightUI:Set("Nameplates", "targetStyle", "glow")
        stub.RunTimers()
        T.eq(alpha(p.glow), 0, "no glow either")
        stub.units.nameplate2.health = 40
        stub.FireEvent("UNIT_HEALTH", "nameplate2")
        T.eq(alpha(p.glow), 1, "hurt: the mark comes back with the bar")
        T.eq(alpha(p.outline), 1)
        stub.units.nameplate2.health = 100
        stub.FireEvent("UNIT_HEALTH", "nameplate2")
        stub.FireEvent("PLAYER_REGEN_DISABLED")
        T.eq(alpha(p.glow), 1, "in a fight it always shows")
        stub.FireEvent("PLAYER_REGEN_ENABLED")
        DaylightUI:Set("Nameplates", "friendly.barWhen", "always")
        stub.RunTimers()
        T.eq(alpha(p.glow), 1, "always: back to full")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end)

T.test("nameplates: the execute range lights up once an enemy is in it (health secret)", function()
    withExecuteCurves(function(alpha)
        local ns = login()
        local p = added("nameplate1")
        T.eq(DaylightUI:Get("Nameplates", "execute"), "off", "off by default")
        T.falsy(p.exec:IsShown(), "off: nothing")
        DaylightUI:Set("Nameplates", "execute", "auto")
        stub.RunTimers()
        T.falsy(p.exec:IsShown(), "Your class: a priest has no execute, nothing")
        DaylightUI:Set("Nameplates", "execute", "on")
        stub.RunTimers()
        T.truthy(p.exec:IsShown(), "Always: shown")
        -- The fake game doesn't size an anchored bar, so give it a width to measure.
        p.health:SetWidth(150)
        ns.Plate.LayoutExecute(p, true)
        T.near(p.exec.band:GetWidth(), 30, 1, "the band reaches 20% of the bar")
        -- The health fill's angled end has its top corner at the value and its
        -- bottom pulled back, so the band's end must lean the same way, or it
        -- reads a slant's width past the %.
        local side, cut = DaylightUI.Style.GetFillAngle(p.health)
        T.eq(side, "right", "the fill's free end is angled")
        local vo = p.exec.band.__vertexOffsets or {}
        T.falsy(vo[3] and vo[3][1] ~= 0, "the band's top corner stays at the %")
        T.eq(vo[4] and vo[4][1], -cut, "its bottom corner is pulled back like the fill's")
        local lo = p.exec.line.__vertexOffsets or {}
        T.eq(lo[2] and lo[2][1], -cut, "the line leans with it")
        T.falsy(lo[1] and lo[1][1] ~= 0, "the line's top stays at the %")
        T.eq(alpha(p.exec.lit), 0, "at 60%: not lit")
        stub.units.nameplate1.health = stub.Secret(15)
        stub.FireEvent("UNIT_HEALTH", "nameplate1")
        T.eq(alpha(p.exec.lit), 1, "at 15%: lit")
        DaylightUI:Set("Nameplates", "executePct", 0.1)
        stub.RunTimers()
        T.eq(alpha(p.exec.lit), 0, "the range set to 10%: 15% is out of it")
        T.falsy(added("nameplate2").exec:IsShown(), "never on a friendly plate")
        DaylightUI:Set("Nameplates", "execute", "off")
        stub.RunTimers()
        T.falsy(p.exec:IsShown(), "Off: gone")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end)

T.test("nameplates: the execute range's styles, color, texture and line", function()
    withExecuteCurves(function(alpha)
        local ns = login(function() stub.units.player.class = "WARRIOR" end)
        local p = added("nameplate1")
        local e = p.exec
        local function set(k, v) DaylightUI:Set("Nameplates", k, v); stub.RunTimers() end
        set("execute", "auto")
        T.truthy(e.band:IsShown() and e.line:IsShown(), "Band (default): the faint band and the line")
        T.eq(e.hotTex, e.lit, "the band is what lights")
        T.falsy(e.pulse:IsPlaying(), "still")

        set("executeStyle", "line")
        T.falsy(e.band:IsShown(), "Line only: no band")
        T.falsy(e.lit:IsShown(), "...nothing lights")
        T.truthy(e.line:IsShown(), "...the line stays")

        set("executeStyle", "bar")
        T.truthy(e.fill and e.fill:IsShown(), "Whole bar: a light over the fill")
        T.falsy(e.lit:IsShown(), "...not the band")
        T.eq(alpha(e.fill), 0, "at 60%: not lit")
        stub.units.nameplate1.health = stub.Secret(15)
        stub.FireEvent("UNIT_HEALTH", "nameplate1")
        T.eq(alpha(e.fill), 1, "at 15%: the whole bar lights")

        set("executeStyle", "pulse")
        T.falsy(e.fill:IsShown(), "back to a band: the fill's light goes")
        T.eq(alpha(e.lit), 1, "the band lights at once")
        T.truthy(e.pulse:IsPlaying(), "Band, breathing: it pulses")
        set("executeStyle", "band")
        T.falsy(e.pulse:IsPlaying(), "Band: still again")

        set("executeAccent", false)
        set("executeColor", { 0.1, 0.8, 0.2 })
        local r, g = e.line:GetVertexColor()
        T.near(r, 0.1, 0.01, "accent off: the player's own color")
        T.near(g, 0.8, 0.01)

        set("executeStrength", 0.9)
        T.near(select(4, e.lit:GetVertexColor()), 0.9, 0.01, "brightness: how strongly it lights")
        set("executeTexture", "bar")
        T.eq(e.lit:GetTexture(), DaylightUI.Style.BarFile("fill"), "Bar texture: the shared bar texture")
        set("executeTexture", "fade")
        T.eq(e.lit:GetTexture(), ns.Plate.LINE, "Fade in: a plain fill, faded")

        set("executeLineSize", 0)
        T.falsy(e.line:IsShown(), "line 0: no line")
        set("executeRest", false)
        T.falsy(e.band:IsShown(), "no faint band")
        T.truthy(e.lit:IsShown(), "...the lit band still there")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end)

T.test("nameplates: the execute range is off by default, a warrior too; Your class shows it", function()
    login(function() stub.units.player.class = "WARRIOR" end)
    local p = added("nameplate1")
    T.falsy(p.exec:IsShown(), "off by default")
    DaylightUI:Set("Nameplates", "execute", "auto")
    stub.RunTimers()
    T.truthy(p.exec:IsShown(), "Your class: a warrior has Execute")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ---------------------------------------------------------------------
-- The quest mark in the addon's objective symbols (the Quests module names
-- the kind through DaylightUI.QuestKindForUnit)
-- ---------------------------------------------------------------------

local WOLF = { lines = { { type = 17, leftText = "Wolves at the Door" }, { type = 8, leftText = "Gray Wolf slain: 3/8" } } }

local function questUnit(kindFn, guid, plain)
    login(function()
        stub.tooltips = { nameplate1 = { lines = { WOLF.lines[1], { type = 8, leftText = WOLF.lines[2].leftText } } } }
        stub.units.nameplate1 = stub.units.nameplate1 or {}
        stub.units.nameplate1.guid = guid or "Creature-0-1-2-3-7-0"
    end)
    DaylightUI.QuestKindForUnit = kindFn
    -- The symbols are off by default because the plain ! reads better on a plate.
    if not plain then DaylightUI:Set("Nameplates", "questIcon", true) end
    stub.RunTimers()
    local p = added("nameplate1")
    return p
end

T.test("plate icon: a reused plate shows no quest symbol of its last mob, not even for a frame", function()
    local p = questUnit(function() return "kill", 1, 1, 1 end)
    T.truthy(p.questArt:IsShown())
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    DaylightUI.QuestKindForUnit, stub.tooltips = nil, nil
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
    T.eq(stub.nameplates.Manager.byUnit.nameplate1, p, "the same plate")
    T.falsy(p.questArt:IsShown(), "no symbol from before")
    T.falsy(p.quest:IsShown())
end)

T.test("plate icon: by default the plain !", function()
    local p = questUnit(function() return "kill", 1, 1, 1 end, nil, true)
    T.truthy(p.quest:IsShown())
    T.eq(p.quest:GetText(), "!")
    T.falsy(p.questArt:IsShown())
    DaylightUI.QuestKindForUnit, stub.tooltips = nil, nil
end)

T.test("plate icon: a needed mob shows the sword", function()
    local asked
    local p = questUnit(function(guid) asked = guid; return "kill", 0.9, 0.2, 0.1 end)
    T.eq(asked, "Creature-0-1-2-3-7-0")
    T.truthy(p.quest:IsShown())
    T.truthy(p.questArt:IsShown(), "our symbol")
    T.eq(p.questArt.icon.__texture, DaylightUI.MEDIA .. "objective-kill.png")
    T.eq(p.questArt.icon.__vertex[1], 0.9, "in the quest's color")
    -- The text only holds the mark's place, with an image that really exists:
    -- the game draws nothing and says nothing for a missing file.
    local held = p.quest:GetText():match("^|T(.-):0|t$")
    T.truthy(held, "an inline image holds the mark's place")
    local file = held:gsub("\\", "/"):gsub("^Interface/AddOns/DaylightUI/", "")
    local fh = io.open(file, "rb")
    T.truthy(fh, "a file in the addon: " .. file)
    if fh then fh:close() end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    DaylightUI.QuestKindForUnit, stub.tooltips = nil, nil
end)

T.test("plate icon: a secret GUID draws nothing", function()
    local called = false
    local p = questUnit(function() called = true; return "kill", 1, 1, 1 end, stub.Secret("Creature-0-1-2-3-7-0"))
    T.falsy(called, "a secret GUID never asked")
    T.falsy(p.questArt:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    DaylightUI.QuestKindForUnit, stub.tooltips = nil, nil
end)

T.test("plate icon: Quests off draws nothing", function()
    local p = questUnit(nil)
    T.truthy(p.quest:IsShown(), "the game's quest line still marks it")
    T.eq(p.quest:GetText(), "!")
    T.falsy(p.questArt:IsShown())
    stub.tooltips = nil
end)

T.test("plate icon: done objective clears", function()
    local p = questUnit(function() return "loot", 1, 1, 1 end)
    T.truthy(p.questArt:IsShown())
    stub.tooltips.nameplate1.lines[2].leftText = "Gray Wolf slain: 8/8"
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.falsy(p.quest:IsShown()); T.falsy(p.questArt:IsShown())
    DaylightUI.QuestKindForUnit, stub.tooltips = nil, nil
end)

T.test("nameplates: an elite's dragon wraps the bar's end, sized by the bar's height; rares silver; + stays", function()
    local NP = login(function()
        _G.UnitLevel = function() return 20 end
        -- An earlier test leaves its own classification answer behind.
        _G.UnitClassification = function(u) local x = stub.units[u]; return x and x.classification or "normal" end
    end)
    stub.units.nameplate1.classification = "elite"
    local p = added("nameplate1")
    local D = NP.Plate.DRAGON
    T.truthy(p.dragon:IsShown(), "an enemy elite")
    T.eq(p.dragon.__texture, D.file)
    T.rgb(p.dragon.__vertex, NP.Plate.DRAGON_COLORS.gold, "gold")
    local h = p.hp:GetHeight()
    T.near(p.dragon:GetWidth(), D.w * h, 0.01, "as wide as its share of the bar's height")
    T.near(p.dragon:GetHeight(), D.h * h, 0.01, "never stretched: both sides from the height")
    local point, rel, relPoint, x, y = p.dragon:GetPoint(1)
    T.eq(point, "TOPLEFT"); T.eq(rel, p.hp); T.eq(relPoint, "TOPRIGHT")
    T.near(x, -D.endX * h, 0.01); T.near(y, D.topY * h, 0.01, "pinned to the bar's top-right corner")
    T.eq(p.level.__text, "20+", "the level keeps its +")
    -- A taller bar: a bigger dragon, the same shape.
    DaylightUI:Set("Nameplates", "height", 24)
    stub.RunTimers()
    T.near(p.dragon:GetHeight(), D.h * p.hp:GetHeight(), 0.01)
    T.near(p.dragon:GetWidth() / p.dragon:GetHeight(), D.w / D.h, 0.001, "same proportions")
    -- A rare: silver; a plain mob: none.
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    stub.units.nameplate1.classification = "rare"
    p = added("nameplate1")
    T.rgb(p.dragon.__vertex, NP.Plate.DRAGON_COLORS.silver, "silver")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    stub.units.nameplate1.classification = "normal"
    p = added("nameplate1")
    T.falsy(p.dragon:IsShown(), "a plain mob: no dragon")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the elite dragon has an off switch, and no friendly or name-only plate gets one", function()
    local NP = login(function()
        _G.UnitLevel = function() return 20 end
        -- An earlier test leaves its own classification answer behind.
        _G.UnitClassification = function(u) local x = stub.units[u]; return x and x.classification or "normal" end
    end)
    stub.units.nameplate1.classification = "elite"
    local p = added("nameplate1")
    T.truthy(p.dragon:IsShown())
    DaylightUI:Set("Nameplates", "eliteDragon", false)
    stub.RunTimers()
    T.falsy(p.dragon:IsShown(), "switched off")
    T.eq(p.level.__text, "20+", "the + stays")
    DaylightUI:Set("Nameplates", "eliteDragon", true)
    stub.RunTimers()
    T.truthy(p.dragon:IsShown(), "back on")
    stub.units.nameplate2.classification = "elite"
    local f = added("nameplate2")
    T.falsy(f.dragon:IsShown(), "a friendly plate: none")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Friend or foe isn't fixed for a plate's whole life. The game's own plate
-- re-asks on UNIT_FACTION (OnUnitFactionChanged), and you can't attack
-- anything while dead, so everything that comes into view on the run back
-- answers "can't attack".
local function deadWorld(login_)
    local dead = true
    login_()
    local attack = _G.UnitCanAttack
    _G.UnitIsDeadOrGhost = function() return dead end
    _G.UnitIsFriend = function(_, u) local x = stub.units[u]; return x ~= nil and x.hostile ~= true end
    _G.UnitCanAttack = function(a, u) if dead then return false end return attack(a, u) end
    return function(now) dead = now end, function()
        _G.UnitIsDeadOrGhost, _G.UnitIsFriend, _G.UnitCanAttack = nil, nil, attack
    end
end

T.test("nameplates: a mob seen while you're dead keeps its bar, alive or ghost", function()
    local _, undo = deadWorld(login)
    local p = added("nameplate1")
    T.truthy(p.hp:IsShown(), "still an enemy: the bar stays")
    T.falsy(p.friendly, "not friendly")
    local f = added("nameplate2")
    T.falsy(f.hp:IsShown(), "a friend is still just a name")
    undo()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a plate put up as friendly becomes an enemy when the game says so", function()
    local NP = login()
    stub.units.nameplate3 = { name = "Turned Guard", reaction = 4, health = 50, maxHealth = 100 }
    local p = added("nameplate3")
    T.falsy(p.hp:IsShown(), "name only at first")
    stub.units.nameplate3.hostile = true
    stub.units.nameplate3.reaction = 2
    NP.Plate.OnEvent(p, "UNIT_FACTION", "nameplate3")
    stub.RunTimers()
    T.truthy(p.hp:IsShown(), "a bar now")
    T.falsy(p.friendly)
    stub.units.nameplate3.hostile = false
    NP.Plate.OnEvent(p, "UNIT_FLAGS", "nameplate3")
    stub.RunTimers()
    T.falsy(p.hp:IsShown(), "and back to a name when it calms down")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A mob you killed and can loot keeps its game plate (the engine leaves it
-- for the loot sparkle and interact icon). The game shows only its widgets
-- there, so the addon's plate goes too, whether the plate stays on the
-- corpse or the engine hands it over again. Plates used to stay on corpses.
T.test("nameplates: a lootable corpse shows no plate of ours, only the game's loot icon", function()
    local NP = login()
    local p = added("nameplate1")
    T.truthy(p:IsShown(), "alive: ours")
    local mob = stub.units.nameplate1
    mob.dead, mob.hostile, mob.health, mob.widgetsOnly = true, false, 0, true
    NP.Plate.OnEvent(p, "UNIT_HEALTH", "nameplate1")
    NP.Plate.OnEvent(p, "UNIT_FLAGS", "nameplate1")
    stub.RunTimers()
    T.falsy(p:IsShown(), "dead and lootable: ours gone at once")
    -- handed over again as a corpse
    local again = added("nameplate1")
    T.truthy(again == nil or not again:IsShown(), "re-added as a corpse: still nothing of ours")
    -- a corpse the engine doesn't mark widgets-only is still a corpse
    stub.units.nameplate4 = { name = "Dead Boar", reaction = 2, health = 0, maxHealth = 100, dead = true }
    local d = added("nameplate4")
    T.truthy(d == nil or not d:IsShown(), "a dead mob: no plate of ours")
    -- a dead player keeps theirs (the game shows it)
    stub.units.nameplate5 = { name = "Fallen Friend", isPlayer = true, class = "MAGE", reaction = 5, health = 0, maxHealth = 100, dead = true }
    local f = added("nameplate5")
    T.truthy(f and f:IsShown(), "a dead player: still shown")
    -- nothing lost from the pool
    local up = 0
    for _ in pairs(NP.Manager.byUnit) do up = up + 1 end
    T.eq(NP.Manager.Spares() + up, NP.Manager.PREPARE, "nothing leaked")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game also gives a plate to the unit you face (the soft interact or soft
-- friend target: the interact key, a controller), even with
-- that kind of plate switched off in its options (Blizzard_NamePlates only reads
-- the show switches through the engine). Players with friendly plates off saw
-- vendors and unflagged players of the other faction blink up as friendly
-- Daylight UI plates while turning the camera.
T.test("nameplates: a friendly unit you only face gets no plate while friendly plates are off", function()
    local cvars = { nameplateShowFriendlyPlayers = "0", nameplateShowFriendlyNpcs = "0" }
    local NP = login(function()
        _G.SetCVar = function(k, v) cvars[k] = v end
        _G.GetCVar = function(k) return cvars[k] end
    end)
    local vendor = { name = "Felicia Doa", reaction = 5, health = 100, maxHealth = 100 }
    stub.units.nameplate3 = vendor
    stub.units.softinteract = vendor
    local p = added("nameplate3")
    T.truthy(p == nil or not p:IsShown(), "the interact target with friendly NPC plates off: nothing of ours")
    -- an unflagged player of the other faction, picked as the soft friend
    local other = { name = "Mknor Naw", isPlayer = true, class = "SHAMAN", reaction = 4, health = 100, maxHealth = 100 }
    stub.units.nameplate4 = other
    stub.units.softinteract, stub.units.softfriend = nil, other
    stub.FireEvent("PLAYER_SOFT_INTERACT_CHANGED")
    local o = added("nameplate4")
    T.truthy(o == nil or not o:IsShown(), "a soft friend with friendly player plates off: nothing of ours")
    T.falsy(p:IsShown(), "turned away before the game takes the plate back: no blink")
    -- friendly NPC plates switched on: the vendor's plate is a real one now
    cvars.nameplateShowFriendlyNpcs = "1"
    stub.units.softinteract = vendor
    stub.FireEvent("CVAR_UPDATE", "nameplateShowFriendlyNpcs", "1")
    stub.RunTimers()
    T.truthy(p:IsShown(), "friendly NPC plates on: shown")
    -- an enemy you face keeps its plate (the enemy switch is the player's own)
    stub.units.nameplate5 = { name = "Boar", reaction = 2, hostile = true, health = 100, maxHealth = 100 }
    stub.units.softinteract = stub.units.nameplate5
    T.truthy(added("nameplate5"):IsShown(), "an enemy: shown")
    stub.units.softinteract, stub.units.softfriend = nil, nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: coming back to life re-asks every plate, also a moment later", function()
    login()
    stub.units.nameplate3 = { name = "Turned Guard", reaction = 4, health = 50, maxHealth = 100 }
    local p = added("nameplate3")
    T.falsy(p.hp:IsShown(), "name only at first")
    stub.units.nameplate3.hostile = true
    stub.FireEvent("PLAYER_UNGHOST")
    stub.RunTimers()
    T.truthy(p.hp:IsShown(), "bar back on the event")
    stub.units.nameplate3.hostile = false
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    T.falsy(p.hp:IsShown(), "a loading screen re-asks too")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A layer or phase change swaps every unit around you with no loading screen.
-- What the game sends then isn't in its Lua source (the engine does it), so
-- a plate must survive a swap whatever arrives. No plate may stay on a unit
-- that's gone, or on a game plate that moved on to another unit. Every plate
-- is either on a unit or with the spares.
local function noneLost(NP)
    local up = 0
    for _ in pairs(NP.Manager.byUnit) do up = up + 1 end
    T.eq(NP.Manager.Spares() + up, NP.Manager.PREPARE, "nothing leaked")
end

T.test("nameplates: a game plate handed to a new unit with no removal takes the old plate of ours off it", function()
    local NP = login()
    local old = added("nameplate1")
    local np = old.nameplate
    stub.units.nameplate3, stub.units.nameplate1 = stub.units.nameplate1, nil
    local get = C_NamePlate.GetNamePlateForUnit
    C_NamePlate.GetNamePlateForUnit = function(u) if u == "nameplate3" then return np end return get(u) end
    local new = added("nameplate3")
    C_NamePlate.GetNamePlateForUnit = get
    T.falsy(NP.Manager.byUnit.nameplate1, "the gone unit is forgotten")
    T.eq(new.nameplate, np, "ours is on the game's plate")
    noneLost(NP)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a swap the game never announced heals itself", function()
    local NP = login()
    added("nameplate1")
    added("nameplate2")
    -- nameplate1 gone without a word, nameplate4 here without a word
    stub.units.nameplate1 = nil
    stub.units.nameplate4 = { name = "New Wolf", hostile = true, reaction = 2, health = 50, maxHealth = 100 }
    NP.Manager.Sync()
    stub.RunTimers()
    T.falsy(NP.Manager.byUnit.nameplate1, "gone")
    T.truthy(NP.Manager.byUnit.nameplate2, "the plate that stayed is left alone")
    T.truthy(NP.Manager.byUnit.nameplate4, "the new one is up")
    noneLost(NP)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a plate left standing isn't rebuilt by the check", function()
    local NP = login()
    local p = added("nameplate1")
    local installs, real = 0, NP.Plate.Install
    NP.Plate.Install = function(...) installs = installs + 1; return real(...) end
    NP.Manager.Sync()
    NP.Plate.Install = real
    T.eq(installs, 0, "nothing to do")
    T.eq(NP.Manager.byUnit.nameplate1, p)
end)

-- /dui platecheck: what a player sends in when a plate is missing.
local function checkText(NP) return table.concat(NP.Manager.CheckLines(), "\n") end

T.test("nameplates: /dui platecheck says when all is well", function()
    local NP = login()
    added("nameplate1")
    local text = checkText(NP)
    T.truthy(text:find("Game plates 2, ours 2", 1, true), text)
    T.truthy(text:find("nameplate1: enemy", 1, true), text)
    T.truthy(text:find("Nothing looks wrong", 1, true), text)
end)

-- The game's copy of a few plate settings, left tainted by an addon's write until
-- /reload, is the lead for every plate vanishing: the check names it and who.
T.test("nameplates: /dui platecheck says whether the game's plate settings copy is tainted", function()
    local NP = login()
    local reg = _G.CVarCallbackRegistry
    _G.CVarCallbackRegistry = { cvarValueCache = { SoftTargetIconInteract = "1" } }
    T.truthy(checkText(NP):find("Plate settings: clean", 1, true), checkText(NP))
    stub.Mark(_G.CVarCallbackRegistry.cvarValueCache, "SoftTargetIconInteract", "Lueur")
    local text = checkText(NP)
    T.truthy(text:find("Plate settings tainted: SoftTargetIconInteract by Lueur", 1, true), text)
    _G.CVarCallbackRegistry = reg
end)

T.test("nameplates: /dui platecheck names a plate of ours that is on but not showing", function()
    local NP = login()
    local p = added("nameplate1")
    p:Hide()
    local text = checkText(NP)
    T.truthy(text:find("ours shown=false", 1, true), text)
    T.truthy(text:find("LOOKS WRONG", 1, true), text)
end)

T.test("nameplates: /dui platecheck names a game plate we refused", function()
    local NP = login()
    local real = NP.Plate.Attach
    NP.Plate.Attach = function() error("nope") end
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
    NP.Plate.Attach = real
    local text = checkText(NP)
    T.truthy(text:find("Game plates 2, ours 1", 1, true), text)
    T.truthy(text:find("no plate of ours, refused=true", 1, true), text)
    T.truthy(text:find("LOOKS WRONG", 1, true), text)
end)

T.test("nameplates: /dui platecheck reads a see-through game plate and never a secret", function()
    local NP = login()
    local p = added("nameplate1")
    p.nameplate:SetAlpha(0)
    local text = checkText(NP)
    T.truthy(text:find("game plate shown=true visible=true alpha=0.00", 1, true), text)
    T.truthy(text:find("LOOKS WRONG", 1, true), text)
    _G.UnitCanAttack = function() return stub.Secret(true) end
    T.truthy(pcall(NP.Manager.CheckLines), "a secret answer doesn't stop it")
end)

-- Where the game has put a plate can't be read, and that is the one thing a
-- vanished plate doesn't tell. A marker drawn on the screen itself, pinned to
-- the plate, shows it in a screenshot.
T.test("nameplates: /dui platecheck marks on screen where the game has each plate", function()
    login()
    added("nameplate1")
    local R = DaylightUI.PlateReport
    local n = R.Mark()
    T.eq(n, 2, "one for each game plate")
    local m = R.marks[1]
    local _, rel = m.dot:GetPoint(1)
    T.eq(rel, plates[1], "pinned to the game's plate")
    T.eq(R.markLayer:GetParent(), UIParent, "but drawn on the screen, not on the plate")
    T.truthy(m.dot:IsShown(), "the dot is on")
    local _, refused = R.Mark()
    T.eq(refused, 0, "and nothing of it is something the game refuses on a plate")
    T.eq(m.text.__text, "1", "numbered like the check's lines")
    T.truthy(R.markLayer:IsShown())
    T.truthy(R.marksOn)
    stub.RunTimers()
    T.falsy(R.marksOn, "gone again after a while")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A plate listed by the check with no dot on screen says nothing by itself:
-- the check has to say that the game refused the marker, and why.
T.test("nameplates: /dui platecheck says why when the game refuses a marker", function()
    login()
    added("nameplate1")
    local R = DaylightUI.PlateReport
    R.Mark()
    R.marks[2].dot.SetPoint = function() error("no pin to a plate") end
    local n, refused, why = R.Mark()
    T.eq(n, 1, "the other plate keeps its dot")
    T.truthy(R.marks[1].dot:IsShown())
    T.falsy(R.marks[2].dot:IsShown(), "a refused dot isn't left on screen")
    T.eq(refused, 1)
    T.truthy(tostring(why):find("no pin to a plate", 1, true), tostring(why))
    local said = R.MarkSaid(n, refused, why)
    T.truthy(said:find("1 marker on screen", 1, true), said)
    T.truthy(said:find("refused", 1, true), said)
    T.truthy(said:find("no pin to a plate", 1, true), said)

    R.marks[1].dot.SetPoint = function() error("no pin to a plate") end
    n, refused, why = R.Mark()
    T.eq(n, 0)
    T.eq(refused, 2)
    said = R.MarkSaid(n, refused, why)
    T.falsy(said:find("no game nameplates", 1, true), "the plates are there: " .. said)
    T.truthy(said:find("no pin to a plate", 1, true), said)
    T.truthy(R.ReleaseSaid(n, refused, why):find("no pin to a plate", 1, true), "platefix says it too")
    T.eq(R.MarkSaid(0, 0), "platecheck: no game nameplates to mark right now.")
end)

T.test("nameplates: /dui platecheck says what the game answers about the camera, and who is friendly", function()
    local NP = login()
    added("nameplate1")
    _G.C_NamePlateManager = { IsNamePlateUnitBehindCamera = function(u) return u == "nameplate1" end }
    local text = checkText(NP)
    _G.C_NamePlateManager = nil
    T.truthy(text:find("nameplate1: enemy", 1, true), text)
    T.truthy(text:find("behindCamera=true", 1, true), text)
    T.truthy(text:find("nameplate2: friendly, player=true", 1, true), text)
    T.truthy(text:find("behindCamera=false", 1, true), text)
    T.truthy(text:find("box=ours", 1, true), "whether the game plate has its stacking frame")
end)

T.test("nameplates: /dui plateprobe hands each plate it can reach its own stacking frame", function()
    local NP = login()
    local p = added("nameplate1")
    local np = p.nameplate
    T.eq(np.__stack, p.stack)
    local done, failed = NP.Manager.Probe()
    T.eq(np.__stack, np)
    T.truthy(done >= 1)
    T.eq(failed, 0)
end)

T.test("nameplates: Group names paints your party and raid on friendly plates in their own color, and follows the roster", function()
    login()
    local DUI = DaylightUI
    local set = function(k, v) DUI:Set("Nameplates", k, v) end
    local p = added("nameplate2")
    local class = { DUI.Style.ClassTextColor("MAGE") }
    T.rgb(p.name.__textColor, class, "off by default: class color")
    stub.units.nameplate2.party = true
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    T.rgb(p.name.__textColor, class, "in the group, switch off: still class color")
    set("friendly.partyName", true); stub.RunTimers()
    T.rgb(p.name.__textColor, DUI:Get("Nameplates", "friendly.partyCustom"), "in the group: the group color")
    set("friendly.partyCustom", { 0.2, 0.9, 0.3 }); stub.RunTimers()
    T.rgb(p.name.__textColor, { 0.2, 0.9, 0.3 }, "the picked color")
    set("friendly.nameColor", "classGradient"); stub.RunTimers()
    T.eq(stub.Text(p.name), "Jaina", "no per-letter gradient over the group color")
    set("friendly.nameColor", "class"); stub.RunTimers()
    -- Left the group: back to class color on the roster event.
    stub.units.nameplate2.party = nil
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    T.rgb(p.name.__textColor, class, "left the group: class color again")
    -- A raid member counts too.
    stub.units.nameplate2.raid = true
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    T.rgb(p.name.__textColor, { 0.2, 0.9, 0.3 }, "raid member: the group color")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: Only my group hides friendly players outside your party or raid, follows the roster, and leaves NPCs", function()
    login()
    local DUI = DaylightUI
    local set = function(k, v) DUI:Set("Nameplates", k, v) end
    stub.units.nameplate3 = { name = "Stormwind Guard", reaction = 5, health = 100, maxHealth = 100 }
    stub.units.nameplate4 = { name = "Thrall", isPlayer = true, class = "SHAMAN", reaction = 5, health = 100, maxHealth = 100, party = true }
    local stranger, guard, mate = added("nameplate2"), added("nameplate3"), added("nameplate4")
    T.eq(DUI:Get("Nameplates", "friendly.groupOnly"), false, "off as shipped")
    T.truthy(stranger:IsShown() and guard:IsShown() and mate:IsShown(), "off: every friendly plate shows")
    set("friendly.groupOnly", true); stub.RunTimers()
    T.falsy(stranger:IsShown(), "a friendly player outside the group: no plate")
    T.eq(stranger.nameplate.__hit, nil, "and nothing to click where it was")
    T.truthy(mate:IsShown(), "a party member keeps theirs")
    T.truthy(mate.nameplate.__hit ~= nil, "still clickable")
    T.truthy(guard:IsShown(), "friendly NPCs keep theirs")
    -- Joins mid-fight, by raid: shows on the roster event, clickable again.
    stub.inCombat = true
    stub.units.nameplate2.raid = true
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    T.truthy(stranger:IsShown(), "joined the raid: the plate comes back")
    T.truthy(stranger.nameplate.__hit ~= nil, "clickable again")
    stub.units.nameplate2.raid = nil
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    T.falsy(stranger:IsShown(), "left: hidden again")
    stub.inCombat = false
    -- A new plate for someone outside the group arrives hidden.
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate2"); stub.RunTimers()
    T.falsy(added("nameplate2"):IsShown(), "arrives hidden")
    -- Switched off: everyone back.
    set("friendly.groupOnly", false); stub.RunTimers()
    T.truthy(stub.nameplates.Manager.byUnit.nameplate2:IsShown(), "off again: back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: Group mark marks your group's friendly plates beside the name, which keeps its class color", function()
    login()
    local DUI = DaylightUI
    local set = function(k, v) DUI:Set("Nameplates", k, v) end
    local p = added("nameplate2")
    local m = p.groupMarks
    local class = { DUI.Style.ClassTextColor("MAGE") }
    stub.units.nameplate2.party = true
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    T.falsy(m.before:IsShown() or m.after:IsShown(), "off by default")
    set("friendly.partyMark", "before"); stub.RunTimers()
    T.truthy(m.before:IsShown(), "a mark before the name")
    T.falsy(m.after:IsShown())
    T.rgb(p.name.__textColor, class, "the name keeps its class color")
    T.rgb({ m.before:GetVertexColor() }, DUI:Get("Nameplates", "friendly.partyCustom"), "in the group color")
    local _, rel = m.before:GetPoint(1)
    T.eq(rel, p.nameEdge, "by the name's letters")
    T.eq(stub.Text(p.nameEdge), stub.Text(p.name), "the unseen copy holds the name")
    T.eq(p.nameEdge:GetAlpha(), 0, "and is never seen")
    set("friendly.partyMark", "around"); stub.RunTimers()
    T.truthy(m.before:IsShown() and m.after:IsShown(), "one each side")
    -- A name that can't be measured (a secret one) keeps its marks: nothing reads its width.
    local Plate = stub.nameplates.Plate
    stub.units.nameplate2.name = stub.Secret("Jaina")
    Plate.UpdateNameColor(p); stub.RunTimers()
    T.truthy(m.before:IsShown() and m.after:IsShown(), "a secret name still gets its marks")
    stub.units.nameplate2.name = "Jaina"
    Plate.UpdateNameColor(p); stub.RunTimers()
    stub.units.nameplate2.party = nil
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    T.falsy(m.before:IsShown() or m.after:IsShown(), "left the group: no mark")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: enemy players' bars in their own color, off by default", function()
    local ns = login()
    local DUI, P = DaylightUI, ns.Plate
    local S = DUI.Style
    stub.units.nameplate3 = { name = "Enemy", isPlayer = true, class = "ROGUE", hostile = true,
        reaction = 2, health = 50, maxHealth = 100, powerType = 0, powerToken = "MANA" }
    local foe, friend, mob = added("nameplate3"), added("nameplate2"), added("nameplate1")
    DUI:Set("Nameplates", "healthColor", "class")
    DUI:Set("Nameplates", "friendly.healthColor", "class")
    stub.RunTimers()
    local friendWas = { unpack(friend.health.__barColor) }
    local mobWas = { unpack(mob.health.__barColor) }
    T.rgb(foe.health.__barColor, { S.ClassColor("ROGUE") }, "off: the class color")
    DUI:Set("Nameplates", "casterBar", true)
    stub.RunTimers()
    T.eq(foe.kind, nil, "a player is no caster")
    DUI:Set("Nameplates", "casterBar", false)
    DUI:Set("Nameplates", "enemyPlayerColor", { 1, 0.5, 0 })
    DUI:Set("Nameplates", "enemyPlayerBar", true)
    stub.RunTimers()
    T.rgb(foe.health.__barColor, { S.Soften(1, 0.5, 0) }, "on: their own color")
    T.rgb(mob.health.__barColor, mobWas, "mobs keep theirs")
    T.rgb(friend.health.__barColor, friendWas, "friends keep theirs")
    -- Whatever Health bar color is, and health changing doesn't paint over it.
    local orange
    for _, mode in ipairs({ "classGradient", "gradient", "customGradient" }) do
        DUI:Set("Nameplates", "healthColor", mode); stub.RunTimers()
        local g = foe.health:GetStatusBarTexture().__gradient
        T.truthy(g, mode .. ": a gradient made from the color")
        local lo = { g[2].r, g[2].g, g[2].b }
        orange = orange or lo
        T.rgb(lo, orange, mode .. ": the same orange")
        T.truthy(lo[1] > lo[3], mode .. ": orange")
        stub.units.nameplate3.health = 20
        stub.FireEvent("UNIT_HEALTH", "nameplate3"); stub.RunTimers()
        g = foe.health:GetStatusBarTexture().__gradient[2]
        T.rgb({ g.r, g.g, g.b }, orange, mode .. ": still orange after a hit")
    end
    DUI:Set("Nameplates", "healthColor", "custom"); stub.RunTimers()
    T.rgb(foe.health.__barColor, { S.Soften(1, 0.5, 0) }, "over One color")
    -- Threat on the bar wins, as for a boss.
    DUI:Set("Nameplates", "healthColor", "class")
    DUI:Set("Nameplates", "threat", true)
    DUI:Set("Nameplates", "threatBar", true)
    stub.RunTimers()
    local old = P.ThreatColor
    P.ThreatColor = function() return { 1, 1, 0 } end
    P.UpdateColor(foe)
    T.rgb(foe.health.__barColor, { S.Soften(1, 1, 0) }, "threat over it")
    P.ThreatColor = old
    P.UpdateColor(foe)
    -- A duel ends: friendly again, then attackable again.
    local u = stub.units.nameplate3
    u.hostile, u.reaction = false, 4
    stub.FireEvent("UNIT_FACTION", "nameplate3"); stub.RunTimers()
    T.truthy(foe.friendly, "can't be attacked")
    T.rgb(foe.health.__barColor, { S.ClassColor("ROGUE") }, "a friendly plate's color")
    u.hostile, u.reaction = true, 2
    stub.FireEvent("UNIT_FACTION", "nameplate3"); stub.RunTimers()
    T.rgb(foe.health.__barColor, { S.Soften(1, 0.5, 0) }, "an enemy again")
    DUI:Set("Nameplates", "enemyPlayerBar", false); stub.RunTimers()
    T.rgb(foe.health.__barColor, { S.ClassColor("ROGUE") }, "off again: the class color")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: enemy players' own bar color covers a class the game hides", function()
    local ns = login()
    local DUI = DaylightUI
    stub.units.nameplate3 = { name = "Rival", isPlayer = true, class = "MAGE", classHidden = true,
        reaction = 2, hostile = true, health = 80, maxHealth = 100 }
    local foe = added("nameplate3")
    for _, mode in ipairs({ "class", "classGradient" }) do
        DUI:Set("Nameplates", "enemyPlayerBar", false)
        DUI:Set("Nameplates", "healthColor", mode); stub.RunTimers()
        T.truthy(foe.classLayers.MAGE:IsShown(), mode .. ": class layers while off")
        DUI:Set("Nameplates", "enemyPlayerBar", true); stub.RunTimers()
        for token, tex in pairs(foe.classLayers) do T.falsy(tex:IsShown(), mode .. ": no " .. token .. " layer over it") end
    end
    DUI:Set("Nameplates", "enemyPlayerBar", false); stub.RunTimers()
    T.truthy(foe.classLayers.MAGE:IsShown(), "off again: the class is back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: Blizzard red overrides enemy player names and leaves friends alone", function()
    local ns = login()
    local DUI, P = DaylightUI, ns.Plate
    DUI:Set("Nameplates", "redEnemyPlayers", true)
    stub.units.nameplate3 = { name = "Enemy", isPlayer = true, class = "ROGUE", hostile = true,
        reaction = 2, pvp = true, health = 50, maxHealth = 100 }
    local foe, friend = added("nameplate3"), added("nameplate2")
    for _, mode in ipairs({ "white", "class", "classGradient", "reaction" }) do
        DUI:Set("Nameplates", "nameColor", mode); stub.RunTimers()
        T.rgb(foe.name.__textColor, { 1, 0, 0 }, mode .. ": exact Blizzard red")
        T.eq(stub.Text(foe.name), "Enemy", "no gradient escapes")
        T.eq(foe.name:GetAlpha(), 1, "no class copies cover red")
    end
    DUI:Set("Nameplates", "friendly.nameColor", "white"); stub.RunTimers()
    T.rgb(friend.name.__textColor, DUI.Style.INK.VALUE, "friendly white preserved")
    -- Enemy identity remains readable when the class and PvP flag are hidden.
    local oldClass, oldPvp = UnitClass, UnitIsPVP
    _G.UnitClass = function() return stub.Secret("Rogue"), stub.Secret("ROGUE"), stub.Secret(4) end
    _G.UnitIsPVP = function() return stub.Secret(true) end
    P.UpdateNameColor(foe)
    T.rgb(foe.name.__textColor, { 1, 0, 0 }, "hidden class still red")
    T.eq(foe.name:GetAlpha(), 1)
    _G.UnitClass, _G.UnitIsPVP = oldClass, oldPvp
    stub.units.nameplate3.hostile, stub.units.nameplate3.pvp = false, false
    stub.units.nameplate3.reaction = 4
    stub.FireEvent("UNIT_FACTION", "nameplate3"); stub.RunTimers()
    T.truthy(foe.friendly, "unflagged opponent is friendly")
    T.rgb(foe.name.__textColor, DUI.Style.INK.VALUE, "unflagged opponent keeps friendly white")
    DUI:Set("Nameplates", "redEnemyPlayers", false)
    DUI:Set("Nameplates", "nameColor", "white")
    stub.units.nameplate3.hostile, stub.units.nameplate3.reaction = true, 2
    stub.FireEvent("UNIT_FACTION", "nameplate3"); stub.RunTimers()
    T.rgb(foe.name.__textColor, DUI.Style.INK.VALUE, "override off restores chosen color")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: Reaction names paint enemy players red, not their class color", function()
    login()
    local DUI = DaylightUI
    T.eq(stub.nameplates.DEFAULTS.nameColor, "reaction", "the default for enemy plates")
    T.eq(stub.nameplates.DEFAULTS.friendly.nameColor, "class", "friendly plates keep class colors")
    DUI:Set("Nameplates", "nameColor", "reaction")
    stub.units.nameplate3 = { name = "Stabitha", isPlayer = true, class = "ROGUE", hostile = true, reaction = 2,
        health = 50, maxHealth = 100 }
    local p = added("nameplate3")
    local S = DUI.Style
    local r, g, b = S.ReactionColor(2)
    T.rgb(p.name.__textColor, { S.Lighten(r, g, b, stub.nameplates.Plate.NAME_LIGHTEN) }, "an enemy player in hostile red")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a player of the other faction gets the faction crest by the name", function()
    login()
    local DUI = DaylightUI
    local set = function(k, v) DUI:Set("Nameplates", k, v) end
    stub.units.player.faction = "Horde"
    stub.units.nameplate3 = { name = "Stabitha", isPlayer = true, class = "ROGUE", hostile = true, reaction = 2,
        faction = "Alliance", health = 50, maxHealth = 100 }
    stub.units.nameplate2.faction = "Horde"
    local foe, friend = added("nameplate3"), added("nameplate2")
    T.truthy(foe.factionIcon:IsShown(), "on by default, on the other faction's player")
    T.eq(foe.factionIcon.__atlas, "UI-HUD-UnitFrame-Player-PVP-AllianceIcon", "their faction's crest")
    local _, rel = foe.factionIcon:GetPoint(1)
    T.eq(rel, foe.nameEdge, "by the name's letters")
    T.falsy(friend.factionIcon:IsShown(), "none on your own faction")
    -- Not flagged for PvP, the other faction reads friendly, but the crest still says who they are.
    stub.units.nameplate2.faction = "Alliance"
    stub.FireEvent("UNIT_FACTION", "nameplate2"); stub.RunTimers()
    T.truthy(friend.factionIcon:IsShown(), "a friendly plate of the other faction too")
    set("factionIcon", false); stub.RunTimers()
    T.falsy(foe.factionIcon:IsShown() or friend.factionIcon:IsShown(), "switched off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: Crest size scales the faction crest with the name, away from the bar", function()
    login()
    local DUI = DaylightUI
    local Plate = stub.nameplates.Plate
    local set = function(k, v) DUI:Set("Nameplates", k, v); stub.RunTimers() end
    stub.units.player.faction = "Horde"
    stub.units.nameplate3 = { name = "Stabitha", isPlayer = true, class = "ROGUE", hostile = true, reaction = 2,
        faction = "Alliance", health = 50, maxHealth = 100 }
    stub.units.nameplate4 = { name = "Kobold", reaction = 2, hostile = true, health = 50, maxHealth = 100 }
    local foe, mob = added("nameplate3"), added("nameplate4")
    local function crestY() return (select(5, foe.factionIcon:GetPoint(1))) or 0 end
    local function debuffsY(p) return (select(5, p.auras.debuffs:GetPoint(1))) end
    local usual, row = foe.factionIcon:GetWidth(), debuffsY(foe)
    T.eq(usual, 15, "the size it always had by a 13 px name")
    T.eq(crestY(), 0, "level with the name")
    T.eq(row, debuffsY(mob), "taking no room from the debuffs")
    set("factionIconScale", 2)
    T.eq(foe.factionIcon:GetWidth(), 26, "twice the name's size")
    T.eq(foe.factionIcon:GetHeight(), 26)
    T.eq(crestY() - 26 / 2, -usual / 2, "its bottom edge stays put, off the health bar")
    T.eq(debuffsY(foe), row + 26 - usual, "your debuffs move up past it")
    T.eq(debuffsY(mob), row, "not on a plate with no crest")
    set("nameSize", 20)
    T.eq(foe.factionIcon:GetWidth(), 40, "it follows the name's size")
    set("nameSize", 13)
    set("namePos", "below")
    T.eq(crestY() + 26 / 2, usual / 2, "under the bar it grows down")
    set("namePos", "left")
    T.eq(crestY(), 0, "on the bar it stays level with the name")
    set("namePos", "above")
    -- The plate goes to a unit with no crest, then back.
    stub.units.nameplate3.faction = "Horde"
    stub.FireEvent("UNIT_FACTION", "nameplate3"); stub.RunTimers()
    T.eq(debuffsY(foe), row, "no crest, no room taken")
    stub.units.nameplate3.faction = "Alliance"
    stub.FireEvent("UNIT_FACTION", "nameplate3"); stub.RunTimers()
    T.eq(debuffsY(foe), row + 26 - usual, "and back with it")
    set("factionIconScale", 0.5)
    T.eq(foe.factionIcon:GetWidth(), 8, "never too small to read")
    T.eq(crestY(), 0); T.eq(debuffsY(foe), row)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the PvP flag crest shows by anyone flagged, NPCs too, when switched on", function()
    login()
    local DUI = DaylightUI
    stub.units.player.faction = "Horde"
    stub.units.nameplate3 = { name = "Stormwind Guard", reaction = 2, hostile = true, faction = "Alliance", pvp = true,
        health = 50, maxHealth = 100 }
    stub.units.nameplate4 = { name = "Kobold", reaction = 2, hostile = true, health = 50, maxHealth = 100 }
    local guard, mob = added("nameplate3"), added("nameplate4")
    T.falsy(guard.factionIcon:IsShown(), "off by default")
    DUI:Set("Nameplates", "pvpIcon", true); stub.RunTimers()
    T.truthy(guard.factionIcon:IsShown(), "a flagged NPC gets its faction's crest")
    T.eq(guard.factionIcon.__atlas, "UI-HUD-UnitFrame-Player-PVP-AllianceIcon")
    T.falsy(mob.factionIcon:IsShown(), "an unflagged mob none")
    stub.units.nameplate3.pvp = false
    stub.FireEvent("UNIT_FACTION", "nameplate3"); stub.RunTimers()
    T.falsy(guard.factionIcon:IsShown(), "unflagged: gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a friendly player's class icon sits by the name, in the picked icon style", function()
    login()
    local DUI = DaylightUI
    local Plate = stub.nameplates.Plate
    local set = function(k, v) DUI:Set("Nameplates", k, v) end
    stub.units.nameplate3 = { name = "Stabitha", isPlayer = true, class = "ROGUE", hostile = true, reaction = 2,
        health = 50, maxHealth = 100 }
    stub.units.nameplate4 = { name = "Innkeeper Allison", reaction = 5, health = 100, maxHealth = 100 }
    local friend, foe, npc = added("nameplate2"), added("nameplate3"), added("nameplate4")
    T.falsy(friend.classIcon:IsShown(), "off by default")
    set("friendly.classIcon", "before"); stub.RunTimers()
    T.truthy(friend.classIcon:IsShown(), "on a friendly player")
    T.eq(friend.classIcon.icon:GetTexture(), DUI.MEDIA .. "class\\mage.tga", "Daylight UI's own with the unit frames off")
    local point, rel, relPoint = friend.classIcon:GetPoint(1)
    T.eq(rel, friend.nameEdge, "by the name's letters")
    T.eq(point .. relPoint, "RIGHTLEFT", "before the name")
    T.falsy(foe.classIcon:IsShown(), "never on an enemy plate")
    T.falsy(npc.classIcon:IsShown(), "an NPC has no class")
    set("friendly.classIcon", "after"); stub.RunTimers()
    point, rel, relPoint = friend.classIcon:GetPoint(1)
    T.eq(point .. relPoint, "LEFTRIGHT", "after the name")
    set("friendly.classIcon", "above"); stub.RunTimers()
    point, rel, relPoint = friend.classIcon:GetPoint(1)
    T.eq(point .. relPoint, "BOTTOMTOP", "over a name-only plate's name")
    set("friendly.enabled", true); set("friendly.namePos", "left"); stub.RunTimers()
    point, rel, relPoint = friend.classIcon:GetPoint(1)
    T.eq(point .. relPoint, "RIGHTLEFT", "a name on the bar keeps it before the name, off the bar")
    set("friendly.enabled", false); set("friendly.namePos", "above"); stub.RunTimers()
    local small = friend.classIcon:GetWidth()
    set("friendly.classIconScale", 2); stub.RunTimers()
    local big = friend.classIcon:GetWidth()
    T.truthy(big > small, "a bigger share is a bigger icon")
    T.eq(big, math.floor(Plate.NameSize(friend, Plate.Cfg(friend)) * 2 + 0.5), "a share of the name's size")
    set("friendly.classIconScale", 0.5); stub.RunTimers()
    T.truthy(friend.classIcon:GetWidth() < small, "a smaller share is a smaller icon")
    -- The icon picked for the class on the unit frames wins.
    local was = DUI.ClassIcon
    DUI.ClassIcon = function(token) return "picked\\" .. token, 0, 0.5, 0, 0.5 end
    stub.nameplates.Plate.UpdateNameColor(friend)
    DUI.ClassIcon = was
    T.eq(friend.classIcon.icon:GetTexture(), "picked\\MAGE", "the unit frames' pick for the class")
    set("friendly.classIcon", "none"); stub.RunTimers()
    T.falsy(friend.classIcon:IsShown(), "switched off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the class icon follows the icons picked on Portrait Icons right away", function()
    login()
    local DUI = DaylightUI
    DUI:Set("Nameplates", "friendly.classIcon", "before")
    stub.RunTimers()
    local friend = added("nameplate2")
    T.eq(friend.classIcon.icon:GetTexture(), DUI.MEDIA .. "class\\mage.tga")
    local was = DUI.ClassIcon
    DUI.ClassIcon = function(token) return "picked\\" .. token, 0, 1, 0, 1 end
    DUI.Fire("SettingChanged", "UnitFrames", "portraits.icons")
    DUI.ClassIcon = was
    T.eq(friend.classIcon.icon:GetTexture(), "picked\\MAGE")
end)

T.test("nameplates: the class icon keeps clear of the group mark and the faction crest", function()
    login()
    local DUI = DaylightUI
    local Plate = stub.nameplates.Plate
    DUI:Set("Nameplates", "friendly.classIcon", "before")
    DUI:Set("Nameplates", "friendly.partyMark", "before")
    stub.units.player.faction = "Horde"
    stub.units.nameplate2.faction = "Alliance"
    stub.units.nameplate2.party = true
    stub.RunTimers()
    local p = added("nameplate2")
    local c = Plate.Cfg(p)
    T.truthy(p.classIcon:IsShown() and p.factionIcon:IsShown(), "both up")
    local _, _, _, x = p.classIcon:GetPoint(1)
    T.eq(x, -(Plate.CLASS_ICON_GAP + Plate.GroupMarkRoom(p, c, "before")), "past the group mark")
    local _, _, _, fx = p.factionIcon:GetPoint(1)
    T.eq(fx, -(Plate.FACTION_GAP + Plate.GroupMarkRoom(p, c, "before") + Plate.ClassIconRoom(p, c, "before")),
        "the crest past the class icon")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: custom friendly names: players, NPCs and the other faction each in their picked color", function()
    login()
    local DUI = DaylightUI
    local set = function(k, v) DUI:Set("Nameplates", k, v) end
    stub.units.player.faction = "Horde"
    stub.units.nameplate2.faction = "Horde"
    stub.units.nameplate3 = { name = "Rock", reaction = 5, health = 100, maxHealth = 100 }
    stub.units.nameplate4 = { name = "Navani", isPlayer = true, class = "PRIEST", reaction = 4, faction = "Alliance",
        health = 100, maxHealth = 100 }
    local friend, npc, other = added("nameplate2"), added("nameplate3"), added("nameplate4")
    set("friendly.nameColor", "custom")
    set("friendly.namePlayer", { 0.1, 0.2, 0.9 })
    set("friendly.nameNpc", { 0.1, 0.9, 0.2 })
    set("friendly.nameOther", { 0.9, 0.6, 0.1 }); stub.RunTimers()
    T.rgb(friend.name.__textColor, { 0.1, 0.2, 0.9 }, "a friendly player")
    T.rgb(npc.name.__textColor, { 0.1, 0.9, 0.2 }, "a friendly NPC")
    T.rgb(other.name.__textColor, { 0.9, 0.6, 0.1 }, "a player of the other faction")
    -- Your group's own color still wins.
    set("friendly.partyName", true)
    stub.units.nameplate2.party = true
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    T.rgb(friend.name.__textColor, DUI:Get("Nameplates", "friendly.partyCustom"), "the group color first")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- /dui platefix tries one step per run while plates are invisible. The step
-- that brings them back names the cause.
local function fixWorld(cvars)
    _G.SetCVar = function(k, v) cvars[k] = v end
    _G.GetCVar = function(k) return cvars[k] end
    _G.C_CVar = _G.C_CVar or {}
    C_CVar.GetCVarDefault = function(k) return "default:" .. k end
end

T.test("nameplates: /dui platefix waits for the fight to end", function()
    local NP = login()
    stub.combat = true
    T.truthy(NP.Manager.Fix():find("leave combat", 1, true))
    T.isnil(NP.Manager.fixStep, "no step used up")
    stub.combat = false
end)

T.test("nameplates: /dui platefix step 1 sets the plate size and click area again", function()
    local size
    local NP = login(function()
        C_NamePlate.SetNamePlateSize = function(w, h) size = { w, h } end
    end)
    size = nil
    local text = NP.Manager.Fix()
    T.truthy(size, "the size set again")
    T.truthy(text:find("platefix 1/" .. NP.Manager.FIX_STEPS, 1, true), text)
end)

T.test("nameplates: /dui platefix step 2 hands every plate back, and takes none until step 3 is done", function()
    local cvars = { nameplateShowEnemies = "1", nameplateShowFriendlyPlayers = "1" }
    local NP = login(function() fixWorld(cvars) end)
    local p = added("nameplate1")
    local uf = plates[1].UnitFrame
    NP.Manager.Fix()
    NP.Manager.Fix()
    T.isnil(NP.Manager.byUnit.nameplate1, "ours off")
    T.falsy(p:IsShown())
    T.eq(uf:GetAlpha(), 1, "the game's own frame seen again")
    T.isnil(added("nameplate2"), "a new plate stays the game's for now")
    NP.Manager.Sync()
    T.isnil(NP.Manager.byUnit.nameplate1, "the 2 s check leaves them too")
    -- 3: off and on again, then ours back.
    local text = NP.Manager.Fix()
    T.truthy(text:find("platefix 3/" .. NP.Manager.FIX_STEPS, 1, true), text)
    T.eq(cvars.nameplateShowEnemies, "0", "off a moment")
    stub.RunTimers()
    T.eq(cvars.nameplateShowEnemies, "1", "back on")
    T.isnil(cvars.nameplateShowFriendlyNpcs, "a switch it didn't have is left alone")
    T.isnil(NP.Manager.fixPaused, "ours take plates again")
    T.truthy(NP.Manager.byUnit.nameplate1, "ours back on")
end)

T.test("nameplates: /dui platefix step 4 puts our plate settings to the game's defaults, then starts over", function()
    local cvars = {}
    local NP = login(function() fixWorld(cvars) end)
    for _ = 1, 3 do NP.Manager.Fix() end
    stub.RunTimers()
    NP.Manager.Fix()
    T.eq(cvars.nameplateMaxDistance, "default:nameplateMaxDistance")
    T.eq(cvars.nameplateMinScale, "default:nameplateMinScale")
    T.eq(cvars.nameplateShowEnemyMinions, "default:nameplateShowEnemyMinions")
    for _ = 5, NP.Manager.FIX_STEPS do
        NP.Manager.Fix()
        stub.RunTimers()
        stub.RunTimers()
    end
    T.truthy(NP.Manager.Fix():find("every step", 1, true), "the end")
    T.truthy(NP.Manager.Fix():find("platefix 1/" .. NP.Manager.FIX_STEPS, 1, true), "and round again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: missing health opacity lets the world show through the empty part, the plate's dark inside with it", function()
    stub.AlphaRule = true    -- a texture's one alpha, as in game
    local ok, err = pcall(function()
    login()
    local p = added("nameplate1")
    local S = DaylightUI.Style
    local back = S.BarBack(p.health)
    T.near(back:GetAlpha(), S.BAR_BACK_ALPHA, 0.001, "as ever by default")
    T.falsy(p.body.shellMode, "the lean rings by default: no shell, no masks")
    DaylightUI:Set("Nameplates", "backAlpha", 0)
    stub.RunTimers()
    T.near(back:GetAlpha(), 0, 0.001, "the empty part see-through")
    stub.FireEvent("UNIT_FACTION", "nameplate1")
    stub.RunTimers()
    T.near(back:GetAlpha(), 0, 0.001, "a repaint keeps it see-through (its color carries the same alpha)")
    DaylightUI:Set("Nameplates", "backAlpha", 0.4)
    stub.RunTimers()
    T.near(back:GetAlpha(), 0.4, 0.001, "the value picked, not more")
    DaylightUI:Set("Nameplates", "backAlpha", 0)
    stub.RunTimers()
    T.truthy(p.body.shellMode, "the shell: stacked rings would fill the inside")
    local sh = S.GetShell(p.hp)
    T.eq(sh.opts.bgAlpha, 0, "the plate's inside see-through")
    T.falsy(p.body.holder:IsShown(), "the rings hidden")
    DaylightUI:Set("Nameplates", "backAlpha", 0.8)
    stub.RunTimers()
    T.near(back:GetAlpha(), S.BAR_BACK_ALPHA, 0.001, "back to the usual")
    T.falsy(p.body.shellMode)
    T.truthy(p.body.holder:IsShown(), "the rings back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
    stub.AlphaRule = nil
    if not ok then error(err, 0) end
end)

-- The empty part's color, without its alpha.
local function backRGB(bar)
    local r, g, b = DaylightUI.Style.BarBack(bar):GetVertexColor()
    return { r, g, b }
end

T.test("nameplates: the empty part of health and power bars takes Bar background color and brightness, as on unit frames", function()
    login()
    DaylightUI:Set("general", "smoothBars", false)
    local mob = stub.units.nameplate1
    mob.power, mob.maxPower = 40, 100
    local p = added("nameplate1")
    DaylightUI:Set("Nameplates", "power", true)
    stub.RunTimers()
    local S = DaylightUI.Style
    T.eq(DaylightUI:Get("Nameplates", "backMode"), "dim", "the dimmed bar color by default, as ever")
    T.near(DaylightUI:Get("Nameplates", "backBrightness"), S.BAR_BACK_DIM, 0.001, "at the usual brightness")
    local before, powerBefore = backRGB(p.health), backRGB(p.power.bar)
    -- Twice the brightness: the empty part keeps the bar's color, twice as bright.
    DaylightUI:Set("Nameplates", "backBrightness", S.BAR_BACK_DIM * 2)
    stub.RunTimers()
    local now = backRGB(p.health)
    for i = 1, 3 do T.near(now[i], before[i] * 2, 0.002, "health back, channel " .. i) end
    local pw = backRGB(p.power.bar)
    for i = 1, 3 do T.near(pw[i], powerBefore[i] * 2, 0.002, "power back, channel " .. i) end
    -- One color, on every way of coloring the bar.
    DaylightUI:Set("Nameplates", "backColor", { 0.1, 0.2, 0.3 })
    DaylightUI:Set("Nameplates", "backMode", "custom")
    for _, mode in ipairs({ "classGradient", "class", "gradient", "custom", "customGradient" }) do
        DaylightUI:Set("Nameplates", "healthColor", mode)
        stub.RunTimers()
        T.rgb(backRGB(p.health), { 0.1, 0.2, 0.3 }, mode)
    end
    T.rgb(backRGB(p.power.bar), { 0.1, 0.2, 0.3 }, "power")
    stub.FireEvent("UNIT_FACTION", "nameplate1")
    stub.RunTimers()
    T.rgb(backRGB(p.health), { 0.1, 0.2, 0.3 }, "a repaint keeps it")
    T.near(S.BarBack(p.health):GetAlpha(), S.BAR_BACK_ALPHA, 0.001, "at the usual opacity")
    -- Back to the default: as before.
    DaylightUI:Set("Nameplates", "backMode", "dim")
    DaylightUI:Set("Nameplates", "backBrightness", S.BAR_BACK_DIM)
    DaylightUI:Set("Nameplates", "healthColor", "class")
    stub.RunTimers()
    T.rgb(backRGB(p.health), before, "the usual look back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: Bar background color reaches a threat-colored bar and a plugin's fill", function()
    login()
    local p = added("nameplate1")
    DaylightUI:Set("Nameplates", "backColor", { 0.1, 0.2, 0.3 })
    DaylightUI:Set("Nameplates", "backMode", "custom")
    stub.RunTimers()
    local Plate = stub.nameplates.Plate
    local owned = Plate.Owned
    Plate.Owned = function(part) return part == "healthFill" end
    local ok, err = pcall(function()
        Plate.UpdateBarColor(p)
        T.rgb(backRGB(p.health), { 0.1, 0.2, 0.3 }, "a plugin's fill")
    end)
    Plate.Owned = owned
    if not ok then error(err, 0) end
    Plate.PaintThreatBar(p, Plate.Cfg(p))
    T.rgb(backRGB(p.health), { 0.1, 0.2, 0.3 }, "a threat pair")
    Plate.PaintKindBar(p.health, Plate.Cfg(p), { 0.9, 0.5, 0.1 })
    T.rgb(backRGB(p.health), { 0.1, 0.2, 0.3 }, "a special mob's color")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: target arrows (off by default) point at your target from both sides or over it, and its name can be bigger", function()
    login()
    local p = added("nameplate1")
    local a = p.arrows
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.RunTimers()
    T.falsy(a.left:IsShown() or a.right:IsShown() or a.top:IsShown(), "no arrows by default")
    DaylightUI:Set("Nameplates", "targetArrows", "sides")
    stub.RunTimers()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.RunTimers()
    T.truthy(a.left:IsShown() and a.right:IsShown(), "both sides")
    T.falsy(a.top:IsShown())
    T.near(a.left.__rotation, math.pi / 2, 0.001, "the left one turned to point in")
    local _, rel = a.left:GetPoint(1)
    T.eq(rel, p.hp, "beside the bar")
    T.rgb({ a.left:GetVertexColor() }, { DaylightUI.Style.Accent() }, "in the accent")
    DaylightUI:Set("Nameplates", "targetArrowPaint", "custom")
    DaylightUI:Set("Nameplates", "targetArrows", "top")
    stub.RunTimers()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.RunTimers()
    T.truthy(a.top:IsShown(), "over it")
    T.falsy(a.left:IsShown(), "the side ones gone")
    T.rgb({ a.top:GetVertexColor() }, { 0.85, 0.22, 0.20 }, "its own color")
    -- The target's name.
    local before = select(2, p.name:GetFont())
    DaylightUI:Set("Nameplates", "target.nameSize", 22)
    stub.RunTimers()
    T.eq(select(2, p.name:GetFont()), 22, "your target's name bigger (was " .. tostring(before) .. ")")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.RunTimers()
    T.falsy(a.top:IsShown(), "untargeted: gone")
    T.eq(select(2, p.name:GetFont()), before, "the name back to the rest's size")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Matched to EllesmereUI call for call: what Daylight UI hands the game's plates,
-- and how often, during play.

T.test("nameplates: a plate leaving empties its game plate's stacking frame", function()
    login()
    added("nameplate1")
    local np = plates[1]
    local box = np.__stack
    T.truthy(box:IsShown(), "sized and shown while ours is on it")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.falsy(box:IsShown(), "hidden once ours left")
    T.eq(box:GetNumPoints(), 0, "unpinned")
    T.eq(box:GetParent(), np, "still the game plate's own")
    added("nameplate1")
    T.truthy(box:IsShown(), "back for the next unit")
    local _, rel = box:GetPoint(1)
    T.eq(rel, np, "pinned to its game plate again")
end)

T.test("nameplates: the game's plate scales are written once at login, never on a repaint", function()
    local writes, cvars = 0, {}
    local getWas, setWas = _G.GetCVar, _G.SetCVar
    login(function()
        _G.GetCVar = function(k) return cvars[k] end
        _G.SetCVar = function(k, v)
            cvars[k] = v
            if k == "nameplateMinScale" then writes = writes + 1 end
        end
    end)
    T.eq(writes, 1, "once at login")
    DaylightUI:Set("Nameplates", "width", DaylightUI:Get("Nameplates", "width") + 4)
    stub.nameplates.Manager.Refresh()
    stub.RunTimers()
    T.eq(writes, 1, "a setting or style change leaves them alone")
    _G.GetCVar, _G.SetCVar = getWas, setWas
end)

T.test("nameplates: the plate size is written only when it changes or the game reset it", function()
    local sizes = 0
    local NP = login(function()
        driver()
        C_NamePlate.SetNamePlateSize = function() sizes = sizes + 1 end
    end)
    local before = sizes
    NP.Manager.Refresh()
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    T.eq(sizes, before, "a repaint or a loading screen with the same size writes nothing")
    DaylightUI:Set("Nameplates", "clickPad", DaylightUI:Get("Nameplates", "clickPad") + 2)
    stub.RunTimers()
    T.eq(sizes, before + 1, "a new size is written once")
end)

T.test("nameplates: the game's own options update gets the plate size set back", function()
    local size
    local NP = login(function()
        driver()
        C_NamePlate.SetNamePlateSize = function(w, h) size = { w, h } end
    end)
    local w, h = NP.Manager.PlateSize()
    driverEvent("VARIABLES_LOADED") -- the game sets its own size in it
    stub.RunTimers()
    T.near(size[1], w, 1e-6, "ours again, as EllesmereUI does after UpdateNamePlateOptions")
    T.near(size[2], h, 1e-6)
end)

T.test("nameplates: the stacking setting changing doesn't hand every plate its frame again", function()
    local bits = {}
    login(function() stackWorld(bits) end)
    added("nameplate1")
    local hands, np = 0, plates[1]
    local real = np.SetStackingBoundsFrame
    np.SetStackingBoundsFrame = function(self, f) hands = hands + 1; return real(self, f) end
    bits[1] = false
    stub.FireEvent("CVAR_UPDATE", "nameplateStackingTypes")
    DaylightUI:Set("Nameplates", "stacking", "overlap")
    stub.RunTimers()
    T.eq(hands, 0, "handed once, when the plate came up")
end)

T.test("nameplates: plates on the game's plates flatten their layers, as EllesmereUI's do", function()
    local flat, real = {}, _G.CreateFrame
    login(function()
        _G.CreateFrame = function(...)
            local f = real(...)
            f.SetFlattensRenderLayers = function(self, on) flat[self] = on end
            return f
        end
    end)
    _G.CreateFrame = real
    local p = added("nameplate1")
    T.eq(flat[p], true)
    T.eq(flat[p.hp], nil, "only the plate itself")
    DaylightUI.RunCommand("flatoff")
    T.eq(flat[p], false, "the player command switches the visible plate off")
    local nextPlate = added("nameplate2")
    T.eq(flat[nextPlate], false, "a plate taken from the spare pool stays off")
    stub.EnterCombat()
    DaylightUI.RunCommand("flatoff")
    T.eq(flat[p], false, "combat leaves the toggle alone")
    stub.LeaveCombat()
    DaylightUI.RunCommand("flatoff")
    T.eq(flat[p], true)
    T.eq(flat[nextPlate], true)
end)


T.test("nameplates: a repaint with nothing changed for plates leaves them alone", function()
    local NP = login()
    added("nameplate1")
    stub.RunTimers()
    local layouts, real = 0, NP.Plate.Layout
    NP.Plate.Layout = function(...) layouts = layouts + 1; return real(...) end
    DaylightUI.RepaintStyle()
    stub.RunTimers()
    T.eq(layouts, 0, "the same look: nothing laid out again")
    DaylightUI:Set("general", "borderPx", (DaylightUI:Get("general", "borderPx") or 2) + 1)
    stub.RunTimers()
    NP.Plate.Layout = real
    T.truthy(layouts > 0, "a General change still reaches every plate")
end)

T.test("nameplates: power text on the power bar, off as shipped; a secret amount written whole", function()
    login()
    local mob = stub.units.nameplate1
    mob.power, mob.maxPower = 40, 100
    local p = added("nameplate1")
    DaylightUI:Set("Nameplates", "power", true)
    stub.RunTimers()
    T.falsy(p.power.text:IsShown(), "off by default")
    DaylightUI:Set("Nameplates", "powerText", true)
    stub.RunTimers()
    T.truthy(p.power.text:IsShown(), "on: shown on the bar")
    T.truthy(p.power.text:GetText():find("40", 1, true), "the amount written")
    DaylightUI:Set("Nameplates", "powerFormat", "valuemax")
    stub.RunTimers()
    T.eq(p.power.text:GetText(), "40 / 100")
    mob.power = stub.Secret(25)
    stub.FireEvent("UNIT_POWER_UPDATE", "nameplate1", "MANA")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: Shorten long names keeps the last word, initials before it; short and secret names stay", function()
    local ns = login()
    local P = ns.Plate
    local c = { shortNames = true }
    T.eq(P.ShortName("Scarlet Crusade Commander", c), "S. C. Commander")
    T.eq(P.ShortName("Captain of the Stormwind Guard", c), "C. S. Guard", "joining words go")
    T.eq(P.ShortName("Defias Pillager", c), "Defias Pillager", "short enough: whole")
    T.eq(P.ShortName("Scarlet Crusade Commander", { shortNames = false }), "Scarlet Crusade Commander", "off: whole")
    local secret = stub.Secret("Scarlet Crusade Commander")
    T.eq(P.ShortName(secret, c), secret, "a secret name is handed on untouched")
    stub.units.nameplate1.name = "Scarlet Crusade Commander"
    DaylightUI:Set("Nameplates", "shortNames", true)
    stub.RunTimers()
    local p = added("nameplate1")
    T.eq(p.name:GetText(), "S. C. Commander")
end)

T.test("nameplates: a custom gradient on the health bar; a tapped mob still goes gray", function()
    login()
    DaylightUI:Set("Nameplates", "healthColor", "customGradient")
    stub.RunTimers()
    local p = added("nameplate1")
    local S = DaylightUI.Style
    local fill = p.health:GetStatusBarTexture()
    T.eq(#S.FillStops(fill), 3, "three colors by default")
    stub.units.nameplate1.tapped = true
    stub.FireEvent("UNIT_FLAGS", "nameplate1")
    T.isnil(S.FillStops(fill), "tapped: gray")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.units.nameplate1.tapped = false
    stub.FireEvent("UNIT_FLAGS", "nameplate1")
    T.eq(#S.FillStops(fill), 3, "and back")
end)

T.test("nameplates: a mob's channel with no display name still shows its bar", function()
    login()
    local p = added("nameplate1")
    stub.units.nameplate1.channel = { name = "Mind Flay", displayName = false, texture = 1, notInterruptible = false, duration = stub.Duration(3) }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "nameplate1")
    T.truthy(p.cast:IsShown(), "the channel shows")
    T.eq(stub.Text(p.cast.text), "Mind Flay", "named by the spell when the display name is missing")
end)

T.test("nameplates: a channel shows its spell's name, not the word Channeling", function()
    login()
    local was = _G.CHANNELING
    _G.CHANNELING = "Channeling"
    local p = added("nameplate1")
    stub.units.nameplate1.channel = { name = "Drain Life", displayName = "Channeling", texture = 1, notInterruptible = false, duration = stub.Duration(3) }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "nameplate1")
    T.eq(stub.Text(p.cast.text), "Drain Life", "out of a fight")
    stub.EnterCombat()
    stub.SetRestriction("Encounter", true)
    T.truthy(issecretvalue((UnitChannelInfo("nameplate1"))), "the name is secret now")
    stub.units.nameplate1.channel.name = "Mind Flay"
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "nameplate1")
    T.eq(stub.Text(p.cast.text), "Mind Flay", "in a boss fight")
    stub.SetRestriction("Encounter", false)
    stub.LeaveCombat()
    _G.CHANNELING = was
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the Slant angle sets how far the health bar's end leans, live, and the cast bar follows", function()
    login()
    local DUI = DaylightUI
    local p = added("nameplate1")
    local Pixel = DaylightUI.Pixel
    local hh = p.hp:GetHeight()
    T.near(p.hpCut, Pixel.Snap(p.hp, hh * 0.6), 1e-6, "60% by default, as ever")
    DUI:Set("Nameplates", "slantAngle", 1)
    stub.RunTimers()
    T.near(p.hpCut, Pixel.Snap(p.hp, hh), 1e-6, "100%: the cut as wide as the bar is tall, on a plate already up")
    local g = p.cast.body.geo
    T.near(g.cutBottom - g.cutTop, p.hpCut * p.cast:GetHeight() / hh, 1e-6, "the cast bar carries the new angle on down")
    DUI:Set("Nameplates", "slant", false)
    stub.RunTimers()
    T.eq(p.hpCut, 0, "the angled end switched off still wins")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Each end of the health bar is set on its own (Options.EndRows): straight, its
-- top corner out (the usual way) or flipped. Pixel units throughout.
local function maskCount(tex) return #(tex.__masks or {}) end

T.test("nameplates: the health bar's left end angles too, either way, live, and everything round the bar follows", function()
    login()
    local DUI = DaylightUI
    local Cast = stub.nameplates.Cast
    local p = added("nameplate1")
    local fill = p.health:GetStatusBarTexture()
    local hh, cut = p.hp:GetHeight(), p.hpCut
    T.truthy(cut > 0, "the right end angled, as shipped")
    T.falsy(p.body.geo.l.angled, "the left end straight, as shipped")
    T.eq(maskCount(fill), 1, "the fill wears only its moving edge's mask")
    -- The left end the usual way (\): its top corner out, the bottom one pulled in.
    DUI:Set("Nameplates", "slantLeft", true)
    stub.RunTimers()
    local l = p.body.geo.l
    T.truthy(l.angled, "on a plate already up")
    T.eq(l.top, 0); T.near(l.bottom, cut, 1e-6, "pulled in at the bottom by the same cut")
    T.eq(maskCount(fill), 2, "the fill gets one mask for its left end")
    T.truthy(DUI.Style.GetSlant(p.health) and DUI.Style.GetSlant(p.health).side == "left", "cut at the left")
    for _, tex in pairs(p.classLayers) do T.eq(maskCount(tex), 2, "the hidden-class layers over the fill too") end
    local veil = p.dotVeil.bar:GetStatusBarTexture()
    T.truthy(maskCount(veil) <= 3, "the DoT veil keeps within the client's three masks")
    -- The outline leans with it.
    local L = p.outline.pieces.LEFT
    T.eq(select(4, L:GetPoint(1)), 0, "the outline's left side from the top corner")
    T.near(L.__vertexOffsets[2][1], cut, 1e-6, "and leaning in to the bottom one")
    T.near(p.outline.edges.bottomStart, cut, 1e-6, "its bottom edge starting past the cut")
    -- The cast bar carries the line on down.
    local cg = p.cast.body.geo
    T.near(cg.l.top, cut * (hh + Cast.GAP) / hh, 1e-6, "the cast bar's left end on the same line")
    T.near(cg.l.bottom - cg.l.top, cut * p.cast:GetHeight() / hh, 1e-6, "at the same angle")
    -- Flipped (/): the bottom corner out.
    DUI:Set("Nameplates", "slantUnderLeft", true)
    stub.RunTimers()
    T.near(l.top, cut, 1e-6); T.eq(l.bottom, 0, "flipped: the top corner pulled in")
    T.truthy(DUI.Style.GetSlant(p.health).under == "left", "the fill's mask leans the other way")
    -- A bar under a flipped end leans back in from its bottom corner (a chevron).
    T.near(cg.l.top, cut * Cast.GAP / hh, 1e-6, "the cast bar's line starts at the health bar's bottom corner")
    T.truthy(cg.l.bottom > cg.l.top, "and leans back in")
    -- Back to straight: the extra mask goes.
    DUI:Set("Nameplates", "slantLeft", false)
    DUI:Set("Nameplates", "slantUnderLeft", false)
    stub.RunTimers()
    T.falsy(p.body.geo.l.angled)
    T.eq(maskCount(fill), 1, "back to one mask")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The lights laid over a fill (threat breathing, the execute range's "Whole bar",
-- the cast's interrupt hit) wore only the fill's moving-edge mask, so with an
-- angled left end a square corner of light showed past the border, as an upright
-- line left of the plate (seen in game while threat breathed).
local function wearsFillMasks(tex, fill)
    local has = {}
    for _, m in ipairs(tex.__masks or {}) do has[m] = true end
    for _, m in ipairs(fill.__masks or {}) do
        if not has[m] then return false end
    end
    return maskCount(tex) == maskCount(fill)
end

T.test("nameplates: the lights over a fill are cut like it at an angled left end, turned on live, flipped and off again", function()
    withExecuteCurves(function()
        login(function() stub.units.player.class = "WARRIOR" end)
        local DUI = DaylightUI
        local real = _G.UnitThreatSituation
        stub.inGroup = true
        _G.UnitThreatSituation = function() return 3 end
        DUI:Set("Nameplates", "execute", "auto")
        DUI:Set("Nameplates", "executeStyle", "bar")
        stub.RunTimers()
        -- Up, breathing and lit before the left end is angled: the worst order, as
        -- the lights already wear the fill's masks when a new one comes.
        local p = added("nameplate1")
        stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
        T.truthy(p.threatLight:IsShown(), "threat breathes on the fill")
        T.truthy(p.exec.fill and p.exec.fill:IsShown(), "the execute range lights the whole fill")
        local fill, castFill = p.health:GetStatusBarTexture(), p.cast.bar:GetStatusBarTexture()
        local lights = { { p.threatLight, fill, "the threat light" }, { p.exec.fill, fill, "the execute light" },
                         { p.cast.light, castFill, "the cast's interrupt light" } }
        local function check(n, when)
            for _, l in ipairs(lights) do
                T.eq(maskCount(l[2]), n, l[3] .. "'s fill, " .. when)
                T.truthy(wearsFillMasks(l[1], l[2]), l[3] .. " is cut like its fill, " .. when)
            end
        end
        check(1, "square left end")
        DUI:Set("Nameplates", "slantLeft", true)
        stub.RunTimers()
        check(2, "left end angled")
        DUI:Set("Nameplates", "slantUnderLeft", true)
        stub.RunTimers()
        check(2, "left end flipped")
        -- A cast interrupted right then flashes inside the bar too.
        stub.units.player.guid = "Player-1-00000001"
        stub.units.nameplate1.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) }
        stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
        stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", "Cast-1", 133, "Player-1-00000001", nil)
        T.truthy(p.cast.light:GetAlpha() > 0, "the hit flashes")
        check(2, "while the hit flashes")
        -- Back to straight: no mask is left behind on a light.
        DUI:Set("Nameplates", "slantLeft", false)
        DUI:Set("Nameplates", "slantUnderLeft", false)
        stub.RunTimers()
        check(1, "square again")
        DUI:Set("Nameplates", "slantLeft", true)
        stub.RunTimers()
        check(2, "angled again")
        _G.UnitThreatSituation = real
        stub.inGroup = false
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end)

-- A picked bar texture over the Daylight gradient (the core's grain layer, made
-- the first time the gradient is painted) copied the fill's clip only if the fill
-- had one then. On a cast bar painted while its left end was square, turning the
-- angled left end on later left that layer square, past the border.
T.test("nameplates: a cast bar's bar texture over the Daylight gradient follows an angled left end turned on later, and off again", function()
    login()
    local DUI = DaylightUI
    DUI:Set("general", "barTexture", "glass")
    DUI:Set("Nameplates", "castFill", "daylight")
    stub.RunTimers()
    local p = added("nameplate1")
    local u = stub.units.nameplate1
    u.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    local bar = p.cast.bar
    local fill = bar:GetStatusBarTexture()
    local grain
    for _, r in ipairs({ bar:GetRegions() }) do
        if r ~= fill and (r.__texture or ""):find("bar%-glass%-shade") then grain = r end
    end
    T.truthy(grain, "the picked texture's shade laid over the gradient")
    T.eq(maskCount(fill), 1, "square left end: the fill wears its moving edge's mask")
    T.truthy(wearsFillMasks(grain, fill), "and so does the layer over it")
    u.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "nameplate1")
    DUI:Set("Nameplates", "slantLeft", true)
    stub.RunTimers()
    T.eq(maskCount(fill), 2, "left end angled later: one more mask on the fill")
    T.truthy(wearsFillMasks(grain, fill), "the layer over it is cut the same way")
    DUI:Set("Nameplates", "slantUnderLeft", true)
    stub.RunTimers()
    T.truthy(wearsFillMasks(grain, fill), "flipped too")
    DUI:Set("Nameplates", "slantLeft", false)
    DUI:Set("Nameplates", "slantUnderLeft", false)
    stub.RunTimers()
    T.eq(maskCount(fill), 1)
    T.truthy(wearsFillMasks(grain, fill), "straight again: no left mask left behind on it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: reverse health keeps prediction, DoTs and execute at the correct end", function()
    local ns = login()
    local DUI = DaylightUI
    DUI:Set("Nameplates", "execute", "on")
    DUI:Set("Nameplates", "executePct", 0.2)
    DUI:Set("Nameplates", "executeSpark", true)
    DUI:Set("Nameplates", "executeTexture", "fade")
    local p = added("nameplate1")
    local lowColor, highColor
    local rest = DUI:Get("Nameplates", "executeRestStrength")
    for _, reverse in ipairs({ true, false, true, false }) do
        DUI:Set("Nameplates", "reverseFill", reverse)
        DUI:Set("Nameplates", "slantLeft", true)
        stub.RunTimers()
        T.eq(p.health:GetReverseFill(), reverse)
        for _, key in ipairs({ "heals", "absorbs" }) do
            T.eq(p[key]:GetReverseFill(), reverse, key)
            local point, rel, at = p[key]:GetPoint(1)
            T.eq(point, reverse and "TOPRIGHT" or "TOPLEFT", key .. " starts at health edge")
            T.eq(at, reverse and "TOPLEFT" or "TOPRIGHT")
            T.eq(rel, key == "heals" and p.health:GetStatusBarTexture() or p.heals:GetStatusBarTexture())
        end
        T.eq(p.dotVeil.bar:GetReverseFill(), not reverse, "DoTs grow back into health")
        local side = DUI.Style.GetFillAngle(p.health)
        T.eq(side, reverse and "left" or "right", "moving cut follows fill")
        local _, rel, at, x = p.exec.line:GetPoint(1)
        T.eq(rel, p.health)
        T.eq(at, reverse and "TOPRIGHT" or "TOPLEFT", "execute threshold origin")
        T.near(x, (reverse and -1 or 1) * DUI.Pixel.Snap(p.health, p.health:GetWidth() * 0.2), 1e-6)
        T.truthy(p.health:GetStatusBarTexture():GetNumMaskTextures() <= 3, "mask budget across switches")
        local gradient = p.exec.band.__gradient
        T.near(gradient[2].a, reverse and rest or 0, 1e-6, "fade starts at the low-health end")
        T.near(gradient[3].a, reverse and 0 or rest, 1e-6, "fade follows the fill direction")
        if lowColor then
            T.eq(gradient[2], lowColor, "repaints keep the cached low color")
            T.eq(gradient[3], highColor, "repaints keep the cached high color")
        end
        lowColor, highColor = gradient[2], gradient[3]
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the right end flipped leans the other way, the fill and the bars under it too", function()
    login()
    local DUI = DaylightUI
    local Cast = stub.nameplates.Cast
    local p = added("nameplate1")
    local hh, cut = p.hp:GetHeight(), p.hpCut
    DUI:Set("Nameplates", "slantUnder", true)
    stub.RunTimers()
    local r = p.body.geo.r
    T.near(r.top, cut, 1e-6); T.eq(r.bottom, 0, "the bottom corner out")
    local side, fillCut, under = DUI.Style.GetFillAngle(p.health)
    T.eq(side, "right"); T.truthy(fillCut > 0); T.truthy(under, "the fill's moving edge leans under")
    -- The bar reaches the bottom corner, so a full bar ends on the angle.
    local _, _, _, x = p.health:GetPoint(2)
    local g, Tb = p.body.geo, p.body.T
    T.near(-x, r.top + r.lean * (g.H - Tb) / g.H + Tb * r.slope, 1e-6, "the bar's right edge at the outer (bottom) corner")
    local cg = p.cast.body.geo
    T.near(cg.r.top, cut * Cast.GAP / hh, 1e-6, "the cast bar leans back in from the bottom corner")
    T.near(p.outline.edges.topEnd, cut, 1e-6, "the outline's top edge stops at the pulled-in corner")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: both ends angled on your target while its outline sweeps on, with its light and combo row", function()
    local ns = login(function() stub.units.player.class = "ROGUE" end)
    local DUI = DaylightUI
    DUI:Set("Nameplates", "targetLight", "circle")
    DUI:Set("Nameplates", "comboSlant", true)
    local p = added("nameplate1")
    stub.comboPoints = 3
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    -- Changed mid-sweep: the sweep keeps going from the new left end.
    DUI:Set("Nameplates", "slantLeft", true)
    DUI:Set("Nameplates", "slantUnder", true)
    stub.RunTimers()
    local cut = p.hpCut
    local ring = p.outline
    T.near(ring.glowCutBL, cut, 1e-6, "the light walks in along the left end")
    T.near(ring.glowCutTR, cut, 1e-6, "and the flipped right end")
    T.eq(ring.glowCut, 0, "whose bottom corner sticks out")
    local _, _, _, tx = ring.pieces.TOP:GetPoint(1)
    T.eq(tx, ring.edges.topStart, "the sweep's top edge starts at the left end")
    -- Combo row under the bar: centered on the bottom edge's straight part. The
    -- usual left end pulls the bottom corner in, the flipped right one doesn't.
    local row = ns.Combo.row
    T.truthy(row:IsShown())
    local _, _, _, x = row:GetPoint(1)
    local w = p.hp:GetWidth()
    local span = row:GetWidth()
    T.near(x, cut + (w - cut - span) / 2, 1e-6, "clear of the left end's cut")
    local pip = row.pips[1].body.geo
    T.truthy(pip.l.angled and pip.r.angled, "angled pips lean like both ends")
    T.truthy(pip.r.lean < 0, "the right one flipped like the bar's")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: friendly plates stay square whatever the ends", function()
    login()
    DaylightUI:Set("Nameplates", "slantLeft", true)
    DaylightUI:Set("Nameplates", "friendly.enabled", true)
    stub.RunTimers()
    local p = added("nameplate2")
    T.falsy(p.body.geo.l.angled); T.falsy(p.body.geo.r.angled)
    T.eq(#(p.health:GetStatusBarTexture().__masks or {}), 0, "no masks")
end)

T.test("nameplates: the General page has a menu for each end of the health bar", function()
    login()
    local found = {}
    for _, pg in ipairs(stub.nameplates.OPTIONS.pages) do
        for _, grp in ipairs(pg.groups or {}) do
            for _, it in ipairs(grp.items or {}) do
                if it.ends then found[it.ends.side] = it end
            end
        end
    end
    T.eq(found.left and found.left.ends.on, "slantLeft"); T.eq(found.left.ends.flip, "slantUnderLeft")
    T.eq(found.right and found.right.ends.on, "slant"); T.eq(found.right.ends.flip, "slantUnder")
    local S = DaylightUI.Style
    T.eq(S.EndGlyph("right", true, false), "slash", "the shipped right end reads / as before")
end)

T.test("nameplates: a thick round border's band runs round the inner curve", function()
    login()
    DaylightUI:Set("general", "borderPx", 3)
    DaylightUI:Set("general", "cornerPx", 24)
    stub.RunTimers()
    local p = added("nameplate1")
    local b = p.body
    stub.nameplates.Body.Layout(b)
    local g = b.geo
    T.truthy(g.heavy and g.R > g.T, "a thick border, rounder than it is thick")
    local F = b.fillet.TOPLEFT:GetWidth()
    -- The dark cap alone left the inner line a wedge at each corner.
    local cap = b.bandCap.TOPLEFT
    T.truthy(cap and cap:IsShown(), "a band-colored cap over the dark one")
    T.near(cap:GetWidth(), F + g.one, 1e-6, "a pixel outside the inner curve")
    T.rgb({ cap:GetVertexColor() }, { b.layers.band.mid:GetVertexColor() }, "in the band's color")
    T.truthy(select(2, cap:GetDrawLayer()) > select(2, b.fillet.TOPLEFT:GetDrawLayer()), "drawn over the dark cap")
    DaylightUI:Set("general", "cornerPx", 0)
    stub.RunTimers()
    stub.nameplates.Body.Layout(b)
    T.falsy(cap:IsShown(), "square corners: no caps")
end)

T.test("nameplates: the body wears General's border color and shadow color", function()
    login()
    local S = DaylightUI.Style
    local red, blue = { 0.9, 0.1, 0.1 }, { 0.1, 0.2, 0.9 }
    local p = added("nameplate1")
    local b = p.body
    T.rgb({ b.layers.outline.mid:GetVertexColor() }, S.BORDER, "Daylight UI's outline by default")
    T.rgb({ b.shadow.TOPLEFT:GetVertexColor() }, { 0, 0, 0 }, "a black shadow by default")
    DaylightUI:Set("general", "borderColor", "custom")
    DaylightUI:Set("general", "borderCustom", red)
    DaylightUI:Set("general", "shadowColor", "custom")
    DaylightUI:Set("general", "shadowCustom", blue)
    stub.RunTimers()
    T.rgb({ b.layers.outline.mid:GetVertexColor() }, red, "the picked outline")
    T.rgb({ b.fillet.TOPLEFT:GetVertexColor() }, red, "its caps")
    if b.geo.heavy then
        local k = S.BAND_K
        T.rgb({ b.layers.band.mid:GetVertexColor() }, { red[1] * k, red[2] * k, red[3] * k }, "a darker band")
    end
    T.rgb({ b.shadow.TOPLEFT:GetVertexColor() }, blue, "the picked shadow")
    T.near(b.shadow.TOP.__gradient[2].b, blue[3], 1e-6, "its edges too")
end)

-- The target outline's long edges carry the accent's two colors. A target
-- switch repaints them: with the same two color objects each time, not two
-- new ones per edge (the game's color objects are big).
T.test("nameplates: switching targets repaints the outline's gradient with kept colors", function()
    login()
    for i = 3, 5 do
        stub.units["nameplate" .. i] = { name = "Whelp " .. i, hostile = true, reaction = 2, health = 50, maxHealth = 100, pct = 50 }
    end
    local p3 = added("nameplate3")
    added("nameplate4")
    local top = p3.outline.pieces.TOP
    local seen = {}
    local real = top.SetGradient
    top.SetGradient = function(self, o, a, b)
        seen[#seen + 1] = { a, b }
        return real(self, o, a, b)
    end
    for _ = 1, 3 do
        stub.units.target = stub.units.nameplate3
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.units.target = stub.units.nameplate4
        stub.FireEvent("PLAYER_TARGET_CHANGED")
    end
    top.SetGradient = real
    T.truthy(#seen >= 2, "the outline painted on each switch to it (" .. #seen .. ")")
    T.truthy(seen[1][1] == seen[#seen][1] and seen[1][2] == seen[#seen][2], "the same two colors kept")
    local lo = DaylightUI.Style.AccentPair()
    T.near(seen[#seen][1].r, lo[1], 1e-6, "in the accent's colors")
    stub.units.target = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- UNIT_QUEST_LOG_CHANGED comes for every party member's log too. The marks
-- count only your own objectives, so only yours is followed.
T.test("nameplates: a party member's quest log changing reads nothing", function()
    local work = crowd()
    for i = 3, 6 do added("nameplate" .. i) end
    stub.RunTimers()
    local Plate = stub.nameplates.Plate
    local real, sigs = Plate.QuestSig, 0
    Plate.QuestSig = function(...)
        sigs = sigs + 1
        return real(...)
    end
    local ok, err = pcall(function()
        local _, scans = work(function()
            for _ = 1, 5 do stub.FireEvent("UNIT_QUEST_LOG_CHANGED", "party1") end
            stub.RunTimers()
        end)
        T.eq(sigs, 0, "a party member's log: the quest log isn't walked")
        T.eq(scans, 0, "and no tooltip read")
        stub.FireEvent("UNIT_QUEST_LOG_CHANGED", "player")
        stub.RunTimers()
        T.eq(sigs, 1, "your own: followed")
    end)
    Plate.QuestSig = real
    if not ok then error(err, 0) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The border glow on plates: the lit border and the halos only (no core line),
-- no masks, and a Border glow menu of their own.
T.test("nameplates: the border is the light, with halos, no core, no masks; the plates' own Border glow turns it off or picks its own", function()
    login()
    local p = added("nameplate1")
    local s0, m0 = drawCost(p)
    local outline = p.body.layers.outline
    local r0, g0, b0 = outline.left:GetVertexColor()
    DaylightUI:Set("general", "glowColor", "custom")
    DaylightUI:Set("general", "glowCustom", { 0.1, 0.8, 0.8 })
    DaylightUI:Set("general", "glow", "neon")
    stub.RunTimers()
    local g = p.body.glow
    T.rgb({ outline.left:GetVertexColor() }, { 0.1, 0.8, 0.8 }, "the plate's border is lit in the glow's color")
    T.rgb({ p.body.layers.band.left:GetVertexColor() }, { 0.1, 0.8, 0.8 }, "its band too")
    DaylightUI:Set("general", "glowColor", "border")
    stub.RunTimers()
    T.truthy(g and g.wide and g.wide.TOP:IsShown(), "the wide halo")
    T.truthy(g.tight and g.tight.TOP:IsShown(), "the tight one")
    T.isnil(g.core, "no core line on a plate")
    T.falsy(p.body.shadow.TOP:IsShown(), "in the shadow's place")
    local u = DaylightUI.Pixel.Px(p.body.holder, 1)
    local _, _, _, _, y = g.wide.TOP:GetPoint(2)
    T.near(y, DaylightUI:Get("general", "glowPx") * u, 1e-6, "its reach")
    local s, m = drawCost(p)
    T.eq(m, m0, "no masked texture added")
    T.truthy(s <= s0 + 16, "at most the two halos' pieces, got " .. s .. " from " .. s0)
    -- Threat on the border turns the glow on Match the border.
    stub.nameplates.Body.SetColors(p.body, { 1, 0, 0 }, { 0.5, 0, 0 })
    local r, gg, b = g.wide.TOPLEFT:GetVertexColor()
    T.rgb({ r, gg, b }, { 1, 0, 0 }, "aggro")
    T.rgb({ outline.left:GetVertexColor() }, { 1, 0, 0 }, "and the border shows aggro, not the light")
    T.rgb({ p.body.layers.band.left:GetVertexColor() }, { 0.5, 0, 0 })
    stub.nameplates.Body.SetColors(p.body, nil, nil)
    DaylightUI:Set("Nameplates", "plateGlow.glowPart", "off")
    stub.RunTimers()
    T.falsy(g.wide.TOP:IsShown(), "the plates' own Off: none")
    T.truthy(p.body.shadow.TOP:IsShown(), "the shadow back")
    T.rgb({ outline.left:GetVertexColor() }, { r0, g0, b0 }, "the plain border back")
    -- Their own style, with General's off.
    DaylightUI:Set("general", "glow", "off")
    DaylightUI:Set("Nameplates", "plateGlow.glowPart", "soft")
    DaylightUI:Set("Nameplates", "plateGlow.glowPx", 5)
    stub.RunTimers()
    T.truthy(g.wide.TOP:IsShown(), "the plates' own Soft glows with General off")
    _, _, _, _, y = g.wide.TOP:GetPoint(2)
    T.near(y, 5 * u, 1e-6, "at its own size")
end)

T.test("nameplates: Light the border off keeps a plate's border as it is, with the halos lit around it", function()
    login()
    local p = added("nameplate1")
    local outline, band = p.body.layers.outline, p.body.layers.band
    local r0, g0, b0, a0 = outline.left:GetVertexColor()
    local br, bg, bb, ba = band.left:GetVertexColor()
    local lit0 = select(4, p.body.lit:GetVertexColor())
    DaylightUI:Set("general", "glowColor", "custom")
    DaylightUI:Set("general", "glowCustom", { 0.1, 0.8, 0.8 })
    DaylightUI:Set("general", "glowLit", false)
    DaylightUI:Set("general", "glow", "neon")
    stub.RunTimers()
    local g = p.body.glow
    T.truthy(g and g.wide and g.wide.TOP:IsShown(), "the wide halo")
    T.rgb({ g.wide.TOPLEFT:GetVertexColor() }, { 0.1, 0.8, 0.8 }, "lit in the glow's color")
    T.truthy(g.tight and g.tight.TOP:IsShown(), "the tight one")
    T.falsy(p.body.shadow.TOP:IsShown(), "in the shadow's place")
    local r, gg, b, a = outline.left:GetVertexColor()
    T.rgb({ r, gg, b }, { r0, g0, b0 }, "the plate's border keeps its color")
    T.near(a, a0, 1e-6, "and its opacity")
    r, gg, b, a = band.left:GetVertexColor()
    T.rgb({ r, gg, b }, { br, bg, bb }, "its band too")
    T.near(a, ba, 1e-6)
    T.near(select(4, p.body.lit:GetVertexColor()), lit0, 1e-6, "the pale line along the band stays")
    -- Threat still shows on the border.
    stub.nameplates.Body.SetColors(p.body, { 1, 0, 0 }, { 0.5, 0, 0 })
    T.rgb({ outline.left:GetVertexColor() }, { 1, 0, 0 }, "aggro on the border")
    stub.nameplates.Body.SetColors(p.body, nil, nil)
    T.rgb({ outline.left:GetVertexColor() }, { r0, g0, b0 }, "and back")
    DaylightUI:Set("general", "glowLit", true)
    stub.RunTimers()
    T.rgb({ outline.left:GetVertexColor() }, { 0.1, 0.8, 0.8 }, "on again: the border is the light")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a see-through plate (a real shell) glows through the shell path", function()
    login()
    local p = added("nameplate1")
    DaylightUI:Set("general", "glow", "soft")
    DaylightUI:Set("general", "borderAlpha", 0.5)
    stub.RunTimers()
    local sh = DaylightUI.Style.GetShell(p.hp)
    T.truthy(sh.glow and sh.glow.wide.TOP:IsShown(), "the shell glows")
    DaylightUI:Set("Nameplates", "plateGlow.glowPart", "off")
    stub.RunTimers()
    T.falsy(sh.glow.wide.TOP:IsShown(), "and follows the plates' own Border glow")
end)

-- The plates' own borders and shadows: General's until their global style is
-- switched off, then their own, on the lean rings and the see-through shell.
T.test("nameplates: plates take their own border and shadow once their global style is off", function()
    login()
    local p = added("nameplate1")
    local body = p.body
    local Px = DaylightUI.Pixel.Px
    local u = Px(body.holder, 1)
    local outline = body.layers.outline
    local T0, R0 = body.T, body.radius
    local r0, g0, b0 = outline.left:GetVertexColor()
    local _, _, _, _, s0 = body.shadow.TOP:GetPoint(2)
    -- Switching it off changes nothing by itself.
    DaylightUI:Set("Nameplates", "frameStyle.global", false)
    stub.RunTimers()
    T.near(body.T, T0, 1e-6, "same thickness right after the switch")
    T.near(body.radius, R0, 1e-6, "same corners")
    T.rgb({ outline.left:GetVertexColor() }, { r0, g0, b0 }, "same color")
    -- Its own values.
    DaylightUI:Set("Nameplates", "frameStyle.borderPx", 5)
    DaylightUI:Set("Nameplates", "frameStyle.cornerPx", 0)
    DaylightUI:Set("Nameplates", "frameStyle.borderColor", "custom")
    DaylightUI:Set("Nameplates", "frameStyle.borderCustom", { 0.2, 0.6, 0.9 })
    DaylightUI:Set("Nameplates", "frameStyle.shadowPx", 9)
    stub.RunTimers()
    T.near(body.T, 5 * u, 1e-6, "its own thickness, as the slider says")
    T.near(body.radius, 0, 1e-6, "its own corners")
    T.rgb({ outline.left:GetVertexColor() }, { 0.2, 0.6, 0.9 }, "its own border color")
    local _, _, _, _, s1 = body.shadow.TOP:GetPoint(2)
    T.near(s1, 9 * u, 1e-6, "its own shadow size")
    T.near(p.cast.body.radius, 0, 1e-6, "the cast bar under it follows")
    -- General no longer reaches the plates.
    DaylightUI:Set("general", "borderColor", "custom")
    DaylightUI:Set("general", "borderCustom", { 0.9, 0.1, 0.1 })
    DaylightUI:Set("general", "shadowPx", 2)
    stub.RunTimers()
    T.rgb({ outline.left:GetVertexColor() }, { 0.2, 0.6, 0.9 }, "General's color stays off the plates")
    _, _, _, _, s1 = body.shadow.TOP:GetPoint(2)
    T.near(s1, 9 * u, 1e-6, "and General's shadow size")
    -- A see-through border of their own uses the real shell, in the plates' look.
    T.falsy(body.shellMode, "solid so far")
    DaylightUI:Set("Nameplates", "frameStyle.borderAlpha", 0.5)
    stub.RunTimers()
    T.truthy(body.shellMode, "their own Border opacity makes the plate see-through")
    local sh = DaylightUI.Style.GetShell(p.hp)
    T.rgb((DaylightUI.Style.RestColors(sh)), { 0.2, 0.6, 0.9 }, "the shell wears the plates' color")
    T.eq(DaylightUI.Style.ShellLook(sh).borderPx, 5, "and their thickness")
    DaylightUI:Set("Nameplates", "frameStyle.borderAlpha", 1)
    -- Back on the global style: General's again.
    DaylightUI:Set("Nameplates", "frameStyle.global", true)
    stub.RunTimers()
    T.falsy(body.shellMode, "solid again")
    T.near(body.T, T0, 1e-6, "General's thickness back")
    T.rgb({ outline.left:GetVertexColor() }, { 0.9, 0.1, 0.1 }, "General's color back")
end)

T.test("nameplates: the page has the border and shadow rows, without a second glow or a background", function()
    login()
    local keys = {}
    for _, page in ipairs(stub.nameplates.OPTIONS.pages) do
        for _, group in ipairs(page.groups or {}) do
            for _, item in ipairs(group.items or {}) do if item.key then keys[item.key] = true end end
        end
    end
    for _, k in ipairs({ "global", "heavyBorder", "gradientBorder", "borderPx", "cornerPx", "borderAlpha", "borderColor",
                         "borderCustom", "shadowPx", "shadowAlpha", "shadowColor", "shadowCustom" }) do
        T.truthy(keys["frameStyle." .. k], "row " .. k)
    end
    T.isnil(keys["frameStyle.glowPart"], "the plates' Border glow stays the one on the page")
    T.isnil(keys["frameStyle.windowAlpha"], "no background opacity: Missing health opacity is the plates'")
    T.isnil(keys["frameStyle.windowTint"])
    -- General's Apply to all turns the plates' own look back off.
    DaylightUI:Set("Nameplates", "frameStyle.global", false)
    DaylightUI.Options.ApplyGlobalStyle()
    T.eq(DaylightUI:Get("Nameplates", "frameStyle.global"), true, "Apply global style reaches the plates")
end)

-- Moving a spot makes the client lay the texture out again, and two marks sweep on
-- a target switch (the old target's and the new one's). So only sizes may change.
for _, game in ipairs({ "forever", "retail" }) do
    T.test("nameplates (" .. game .. "): the target mark's sweep anchors its pieces once, not every frame", function()
        stub.Load({ nameplates = true, game = game == "retail" and "retail" or nil, before = world })
        stub.RunTimers()
        local a = added("nameplate1")
        local ring, Plate = a.outline, stub.nameplates.Plate
        local e, gl, moved = ring.pieces, ring.gleams, 0
        local all = { gl.TOP.blob, gl.TOP.tail, gl.BOTTOM.blob, gl.BOTTOM.tail }
        for _, tex in pairs(e) do all[#all + 1] = tex end
        stub.units.target = stub.units.nameplate1
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.RunTimers()
        local d = DaylightUI.Motion.Driver()
        stub.RunOnUpdate(d, 0.02)
        T.eq(ring.wipeDir, "in", "sweeping")
        for _, tex in ipairs(all) do
            for _, name in ipairs({ "SetPoint", "ClearAllPoints" }) do
                local real = tex[name]
                tex[name] = function(...) moved = moved + 1; return real(...) end
            end
        end
        local before = e.TOP:GetWidth()
        for _ = 1, 5 do stub.RunOnUpdate(d, 0.02) end
        T.eq(ring.wipeDir, "in", "still sweeping")
        T.truthy(e.TOP:GetWidth() > before, "the edge grew")
        T.eq(moved, 0, "and nothing was anchored again")
        -- Laid out anew halfway: the pieces go to the new spots, not the old ones.
        Plate.LayoutRing(ring, a.hp, 3, 0, 7, 0)
        local _, _, _, x, y = e.BOTTOMRIGHT:GetPoint(1)
        T.eq(e.BOTTOMRIGHT:GetNumPoints(), 1)
        T.near(x, -7, 1e-6, "the corner follows the new end")
        T.near(y, -3, 1e-6)
        T.eq(e.TOP:GetNumPoints(), 1, "the edge still grows from its left end")
        -- Finished, then off again: hung again for the way back.
        for _ = 1, 60 do if ring.wipeDir then stub.RunOnUpdate(d, 1 / 60) end end
        T.eq(e.TOP:GetNumPoints(), 2, "whole")
        stub.units.target = nil
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.RunOnUpdate(d, 0.1)
        T.eq(e.TOP:GetNumPoints(), 1, "drawing off")
        T.truthy(gl.TOP.blob:IsShown(), "with its gleam")
        for _ = 1, 60 do if ring.wipeDir then stub.RunOnUpdate(d, 1 / 60) end end
        T.falsy(ring:IsShown(), "gone")
        T.falsy(gl.TOP.blob:IsShown())
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end
