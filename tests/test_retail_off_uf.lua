-- Unit frames, nameplates and the core on retail (12.1.7): what only WoW: Forever
-- has stays off there, whatever the profile says, and its options rows are gone.
-- Each part is checked on Forever too, where nothing may change.
local stub = require("stub")

local function errors() return tostring(stub.errors[1]) end

-- A setting's row and its page, looked up among the pages shown now.
local function row(DUI, key, pageId)
    for _, page in DUI.Options.Pages() do
        if pageId == nil or page.id == pageId then
            for _, group in ipairs(page.groups) do
                for _, item in ipairs(group.items) do
                    if item.key == key then return item, page end
                end
            end
        end
    end
end

-- Checks that a row exists and is hidden, or isn't.
local function rowHidden(DUI, key, pageId, want)
    local item, page = row(DUI, key, pageId)
    T.truthy(item, key .. ": the row exists")
    if item then T.eq(DUI.Options.IsHidden(page, item), want, key .. ": hidden") end
end

local function has(list, v)
    for _, x in ipairs(list) do if x == v then return true end end
    return false
end

local function login(game, before)
    local DUI, ns = stub.Load({ game = game, module = true, before = before })
    stub.RunTimers()
    return DUI, ns
end

-- ---------------------------------------------------------------------
-- Swing timer
-- ---------------------------------------------------------------------

local function warrior()
    stub.units.player = { name = "Daylight", isPlayer = true, class = "WARRIOR", health = 50, maxHealth = 50 }
end

T.test("retail off: no swing timer, even from a client that has the API, and no options for it", function()
    local DUI, ns = login("retail", warrior)
    T.eq(DUI:Get("UnitFrames", "swing.enabled"), true, "the setting says on")
    T.isnil(ns.swing, "none built")
    local api, kinds = _G.C_SwingTimer, Enum.PlayerSwingType
    _G.C_SwingTimer = {}
    Enum.PlayerSwingType = kinds or { MainHand = 0, OffHand = 1, Ranged = 2 }
    local supported, made = ns.Swing.Supported(), ns.Swing.Create()
    _G.C_SwingTimer, Enum.PlayerSwingType = api, kinds
    T.eq(supported, false)
    T.isnil(made)
    T.isnil(DUI.Movers.Get("unitframes.swing"), "nothing to unlock")
    T.isnil(DUI.Options.GetPage("UnitFrames.swing"), "its page is gone")
    rowHidden(DUI, "personal.swing", "UnitFrames.personal", true)
    T.falsy(has(ns.Layers.Shown("player"), "swing"), "not in the draw order list")
    -- With no cast bar either, nothing hangs under the player frame.
    DUI:Set("UnitFrames", "playerCastbar.enabled", false)
    stub.RunTimers()
    T.eq(ns.UF.BarUnder(ns.frames.player), false)
    -- The sample goes through without one.
    T.truthy(DUI.SetTestMode(true))
    T.isnil(ns.swing)
    DUI.SetTestMode(false)
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever: the swing timer, its page and its rows are there", function()
    local DUI, ns = login(nil, warrior)
    T.truthy(ns.Swing.Supported())
    T.truthy(ns.swing)
    T.truthy(DUI.Movers.Get("unitframes.swing"))
    T.truthy(DUI.Options.GetPage("UnitFrames.swing"))
    rowHidden(DUI, "personal.swing", "UnitFrames.personal", false)
    T.truthy(has(ns.Layers.Shown("player"), "swing"))
    DUI:Set("UnitFrames", "playerCastbar.enabled", false)
    stub.RunTimers()
    T.eq(ns.UF.BarUnder(ns.frames.player), true, "the swing timer hangs there")
    T.truthy(DUI.SetTestMode(true))
    T.truthy(ns.swing.test, "a sample swing")
    DUI.SetTestMode(false)
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- Druid form bars
-- ---------------------------------------------------------------------

local function druid()
    stub.units.player = { name = "Leafy", isPlayer = true, class = "DRUID", powerType = 0, powerToken = "MANA",
                          mana = 800, maxMana = 1000, power = 0, maxPower = 100 }
    stub.knownSpells[5487], stub.knownSpells[768] = true, true
end

T.test("retail off: the druid form bars never turn on, the mana strip stays", function()
    local DUI, ns = login("retail", druid)
    DUI:Set("UnitFrames", "druid.enabled", true)
    stub.RunTimers()
    local h = ns.DruidBars.Holder()
    T.truthy(h, "the holder is still made: its handle hangs on it")
    T.falsy(h:IsShown())
    T.eq(#ns.DruidBars.Wanted(), 0)
    T.eq(ns.DruidBars.Room(), 0, "no room kept over the cast bar")
    T.falsy(ns.DruidBars.ShowsMana())
    T.falsy(ns.DruidBars.Ticking())
    T.falsy(h:IsEventRegistered("UPDATE_SHAPESHIFT_FORM"), "listens to nothing")
    -- Unlocked, every bar of a druid in use shows to be placed: none here.
    DUI.Movers.Unlock()
    T.falsy(h:IsShown())
    DUI.Movers.Lock()
    T.isnil(DUI.Options.GetPage("UnitFrames.druidbars"), "its page is gone")
    T.falsy(has(ns.Layers.Shown("player"), "druid"))
    rowHidden(DUI, "player.druidMana", "UnitFrames.player", false)
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever: the druid form bars turn on, and their page is there", function()
    local DUI, ns = login(nil, druid)
    DUI:Set("UnitFrames", "druid.enabled", true)
    stub.RunTimers()
    local h = ns.DruidBars.Holder()
    T.truthy(h:IsShown())
    T.eq(#ns.DruidBars.Wanted(), 2, "Bear's rage and Cat's energy")
    T.truthy(h:IsEventRegistered("UPDATE_SHAPESHIFT_FORM"))
    T.truthy(DUI.Options.GetPage("UnitFrames.druidbars"))
    T.truthy(has(ns.Layers.Shown("player"), "druid"))
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- Pet happiness
-- ---------------------------------------------------------------------

-- A hunter with a content pet, on a client that would even answer about it.
local function hunter()
    stub.units.player = { name = "Hunts", isPlayer = true, class = "HUNTER" }
    _G.HasPetUI = function() return true, true end
    _G.C_PetInfo = {
        GetPetHappiness = function() return 2, 125, 1 end,
        GetPetFoodTypes = function() return { "Meat" } end,
    }
end
local HAPPINESS = { "happiness", "happinessLook", "happinessSide", "happinessSpot", "happinessSize", "happinessX",
                    "happinessY", "happinessBar" }

local function petSample(ns)
    local s = ns.PageSample.New("pet", CreateFrame("Frame", nil, UIParent))
    s.Refresh(600, 120)
    return s
end
local function hasPart(s, label)
    for _, p in ipairs(s.Parts()) do if p.label == label then return true end end
    return false
end

T.test("retail off: no pet happiness, live, in test mode or on the pet page", function()
    local DUI, ns = login("retail", hunter)
    T.isnil(ns.happiness)
    -- The look that takes a strip of the frame: no room kept, the bars full width.
    DUI:Set("UnitFrames", "pet.happinessLook", "frame")
    DUI:Set("UnitFrames", "pet.happinessBar", true)
    stub.RunTimers()
    local cfg = ns.module.db.pet
    T.eq(ns.Happiness.Integrated(cfg), false)
    T.isnil(ns.Happiness.Prepare(ns.frames.pet, cfg))
    T.isnil((ns.Happiness.BarColor(ns.happiness, ns.frames.pet)), "no mood color on the bar")
    T.truthy(DUI.SetTestMode(true))
    T.isnil(ns.happiness)
    DUI.SetTestMode(false)
    local s = petSample(ns)
    T.isnil(s.f.happiness)
    T.falsy(hasPart(s, "Pet happiness"))
    for _, key in ipairs(HAPPINESS) do rowHidden(DUI, "pet." .. key, "UnitFrames.pet", true) end
    rowHidden(DUI, "pet.width", "UnitFrames.pet", false)
    T.falsy(has(ns.Layers.Shown("pet"), "happiness"))
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever: pet happiness shows, live, in test mode and on the pet page", function()
    local DUI, ns = login(nil, hunter)
    T.truthy(ns.happiness and ns.happiness:IsShown())
    T.truthy(DUI.SetTestMode(true))
    T.truthy(ns.happiness.test)
    DUI.SetTestMode(false)
    local s = petSample(ns)
    T.truthy(s.f.happiness)
    T.truthy(hasPart(s, "Pet happiness"))
    for _, key in ipairs(HAPPINESS) do rowHidden(DUI, "pet." .. key, "UnitFrames.pet", false) end
    T.truthy(has(ns.Layers.Shown("pet"), "happiness"))
    DUI:Set("UnitFrames", "pet.happinessLook", "frame")
    stub.RunTimers()
    T.eq(ns.Happiness.Integrated(ns.module.db.pet), true)
    T.truthy(ns.Happiness.Prepare(ns.frames.pet, ns.module.db.pet), "its strip is kept")
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- Mana regen sweep and ticks
-- ---------------------------------------------------------------------

local function mage()
    stub.units.player = { name = "Frosty", isPlayer = true, class = "MAGE", powerType = 0, powerToken = "MANA",
                          mana = 500, maxMana = 1000, power = 500, maxPower = 1000 }
end

T.test("retail off: no mana regen sweep or ticks, with both switched on", function()
    local DUI, ns = login("retail", mage)
    DUI:Set("UnitFrames", "player.regenSweep", "spark")
    DUI:Set("UnitFrames", "player.regenTicks", true)
    stub.RunTimers()
    local PB = ns.PowerBar
    T.truthy(PB.HasMana(), "a mage has mana")
    T.eq(PB.RegenLook(), "off")
    T.isnil(next(PB.regen.sweeps), "nothing made")
    T.falsy(PB.regen.listening); T.falsy(PB.regen.listeningTicks)
    rowHidden(DUI, "player.regenSweep", "UnitFrames.player", true)
    rowHidden(DUI, "player.regenTicks", "UnitFrames.player", true)
    rowHidden(DUI, "player.costPreview", "UnitFrames.player", false)
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever: the mana regen sweep and ticks still run", function()
    local DUI, ns = login(nil, mage)
    DUI:Set("UnitFrames", "player.regenSweep", "spark")
    DUI:Set("UnitFrames", "player.regenTicks", true)
    stub.RunTimers()
    local PB = ns.PowerBar
    T.eq(PB.RegenLook(), "spark")
    T.truthy(PB.regen.sweeps[ns.frames.player.power])
    T.truthy(PB.regen.listening); T.truthy(PB.regen.listeningTicks)
    rowHidden(DUI, "player.regenSweep", "UnitFrames.player", false)
    rowHidden(DUI, "player.regenTicks", "UnitFrames.player", false)
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- DoT damage left
-- ---------------------------------------------------------------------

local COR, casts = 172, 0
local function warlock()
    stub.units.player = { name = "Me", isPlayer = true, class = "WARLOCK", guid = "Player-1" }
    stub.units.target = { name = "Kobold", reaction = 2, hostile = true, guid = "Creature-1", health = 30, maxHealth = 300 }
    stub.spells = { [COR] = { name = "Corruption", desc = "Corrupts the target, causing 40 Shadow damage over 12 sec." } }
end
local function cast(id)
    casts = casts + 1
    stub.FireEvent("UNIT_SPELLCAST_SENT", "player", "", "Cast-" .. casts, id)
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. casts, id)
end

T.test("retail off: no DoT damage left on the target frame", function()
    local DUI, ns = login("retail", warlock)
    local f = ns.frames.target
    T.truthy(f.dotVeil and f.dotSkull, "the pieces are made, every caller lays them out")
    cast(COR)
    T.isnil(DUI.Dots.Left("target"), "not tracked")
    T.falsy(f.dotVeil:IsShown()); T.falsy(f.dotSkull:IsShown())
    -- Asked straight out, as the plates do, and with a number handed in.
    T.eq(DUI.Dots.Paint("target", f.dotVeil, f.dotSkull), false)
    DUI.Dots.PaintSample(f.dotVeil, f.dotSkull, 100, 24, true)
    T.falsy(f.dotVeil:IsShown()); T.falsy(f.dotSkull:IsShown())
    T.truthy(DUI.SetTestMode(true))
    T.falsy(f.dotVeil:IsShown()); T.falsy(f.dotSkull:IsShown())
    DUI.SetTestMode(false)
    rowHidden(DUI, "target.dotTint", "UnitFrames.target", true)
    rowHidden(DUI, "target.dotSkull", "UnitFrames.target", true)
    rowHidden(DUI, "colors.dotTint", "UnitFrames.colors", true)
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever: DoT damage left shows on the target frame", function()
    local DUI, ns = login(nil, warlock)
    DUI.Dots.Forget()
    local f = ns.frames.target
    cast(COR)
    T.eq(DUI.Dots.Left("target"), 40)
    T.truthy(f.dotVeil:IsShown()); T.truthy(f.dotSkull:IsShown())
    T.truthy(DUI.SetTestMode(true))
    T.truthy(f.dotVeil:IsShown()); T.truthy(f.dotSkull:IsShown())
    DUI.SetTestMode(false)
    rowHidden(DUI, "target.dotTint", "UnitFrames.target", false)
    rowHidden(DUI, "target.dotSkull", "UnitFrames.target", false)
    rowHidden(DUI, "colors.dotTint", "UnitFrames.colors", false)
    T.eq(#stub.errors, 0, errors())
end)

-- The game's plate, set up as tests/test_dots_frames.lua does.
local function gamePlates()
    warlock()
    stub.units.nameplate1 = stub.units.target
    local made
    local function newPlate()
        local np = CreateFrame("Frame", "NamePlate1", UIParent)
        np.UnitFrame = CreateFrame("Button", nil, np)
        np.UnitFrame.castBar = CreateFrame("StatusBar", nil, np.UnitFrame)
        np.UnitFrame.WidgetContainer = CreateFrame("Frame", nil, np.UnitFrame)
        np.UnitFrame.name = np.UnitFrame:CreateFontString(nil, "OVERLAY")
        function np:CanChangeHitTestPoints() return true end
        function np:SetAllHitTestPoints(f) self.__hit = f end
        function np:SetHitTestPoints() self.__hit = "the game's" end
        function np:ClearAllHitTestPoints() self.__hit = nil end
        function np:SetStackingBoundsFrame(f) self.__stack = f end
        return np
    end
    _G.C_NamePlate = { GetNamePlateForUnit = function(unit)
        if unit ~= "nameplate1" or not stub.units[unit] then return nil end
        made = made or newPlate()
        return made
    end }
    _G.issecure = function() return false end
    _G.UnitCanAttack = function(_, u) local x = stub.units[u]; return x ~= nil and x.hostile == true end
    _G.IsInInstance = function() return false end
    _G.C_TooltipInfo = { GetUnit = function() return nil end }
end
local function plate(game)
    local DUI = stub.Load({ game = game, nameplates = true, before = gamePlates })
    stub.RunTimers()
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
    stub.RunTimers()
    return DUI, stub.nameplates.Manager.byUnit.nameplate1
end
local PLATE_ROWS = { "dotSkull", "dotSkullPos", "dotSkullX", "dotSkullY", "dotTint" }

T.test("retail off: no DoT damage left on nameplates", function()
    local DUI, p = plate("retail")
    T.truthy(p and p.dotVeil and p.dotSkull, "the plate has its pieces")
    cast(COR)
    T.falsy(p.dotVeil:IsShown()); T.falsy(p.dotSkull:IsShown())
    for _, key in ipairs(PLATE_ROWS) do rowHidden(DUI, key, nil, true) end
    -- Even with the Does It Die addon there.
    local was = _G.DoesItDie
    _G.DoesItDie = { GetRemainingDamage = function() return 50 end, RegisterCallback = function() end,
                     UnregisterCallback = function() end }
    DUI:Set("Nameplates", "dotsDoesItDie", false)
    DUI:Set("Nameplates", "dotsDoesItDie", true)
    stub.RunTimers()
    T.isnil(DUI.Dots.Left("target"))
    rowHidden(DUI, "dotsDoesItDie", nil, true)
    _G.DoesItDie = was
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever: DoT damage left shows on nameplates", function()
    local DUI, p = plate()
    DUI.Dots.Forget()
    cast(COR)
    T.truthy(p.dotVeil:IsShown()); T.truthy(p.dotSkull:IsShown())
    for _, key in ipairs(PLATE_ROWS) do rowHidden(DUI, key, nil, false) end
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- Overpower's dodge window
-- ---------------------------------------------------------------------

local function dodgeWindows(game)
    local DUI = login(game, function()
        warrior()
        stub.units.target = { name = "Kobold", reaction = 2, guid = "Creature-1", health = 30, maxHealth = 300 }
    end)
    local n = 0
    DUI.On("TargetDodgedYou", function() n = n + 1 end)
    DUI.Dodges.Watch()
    DUI.Dodges.Watch()   -- asked again and again, as the Cooldown Manager does
    stub.MyDodge(0.05)
    T.eq(#stub.errors, 0, errors())
    return n
end

T.test("retail off: a dodge opens no Overpower window; on Forever it does", function()
    T.eq(dodgeWindows("retail"), 0)
    T.eq(dodgeWindows(), 1)
end)

-- ---------------------------------------------------------------------
-- Arena frames
-- ---------------------------------------------------------------------

local function arenaWorld()
    _G.CompactArenaFrame = CreateFrame("Frame", "CompactArenaFrame", UIParent)
    _G.ArenaEnemyFramesContainer = CreateFrame("Frame", "ArenaEnemyFramesContainer", UIParent)
end
local function enemySeen()
    stub.units.arena1 = { name = "Dalinar", class = "WARRIOR", isPlayer = true, enemy = true, reaction = 2,
                          health = 40, maxHealth = 100 }
    stub.FireEvent("ARENA_OPPONENT_UPDATE", "arena1", "seen")
    stub.RunTimers()
end

T.test("retail off: the game's arena frames are left alone, and Daylight UI shows none beside them", function()
    local DUI, ns = login("retail", arenaWorld)
    T.eq(DUI:Get("UnitFrames", "arena.enabled"), true, "the setting says on")
    enemySeen()
    ns.Blizzard.HideArena()
    for _, f in ipairs({ CompactArenaFrame, ArenaEnemyFramesContainer }) do
        T.truthy(f:IsShown(), f:GetName())
        T.eq(f:GetParent(), UIParent, f:GetName())
    end
    for _, b in ipairs(ns.Arena.buttons) do
        T.falsy(b:IsShown())
        T.falsy(b.__unitWatch, "never shows for an arena enemy")
    end
    T.truthy(DUI.SetTestMode(true))
    T.falsy(ns.Arena.buttons[1]:IsShown(), "no samples")
    DUI.SetTestMode(false)
    stub.RunTimers()
    T.falsy(ns.Arena.buttons[1].__unitWatch, "still off after test mode")
    T.truthy(DUI.Movers.Get("unitframes.arena").suspended, "no handle to place")
    T.isnil(DUI.Options.GetPage("UnitFrames.arena"), "its page is gone")
    T.eq(#stub.errors, 0, errors())
    _G.CompactArenaFrame, _G.ArenaEnemyFramesContainer = nil, nil
end)

T.test("forever: the PvP frames replace the game's arena frames", function()
    local DUI, ns = login(nil, arenaWorld)
    enemySeen()
    for _, f in ipairs({ CompactArenaFrame, ArenaEnemyFramesContainer }) do
        T.falsy(f:IsShown(), f:GetName())
        T.eq(f:GetParent(), ns.Blizzard.hiddenParent, f:GetName())
    end
    T.truthy(ns.Arena.buttons[1].__unitWatch)
    T.falsy(DUI.Movers.Get("unitframes.arena").suspended)
    T.truthy(DUI.Options.GetPage("UnitFrames.arena"))
    T.eq(#stub.errors, 0, errors())
    _G.CompactArenaFrame, _G.ArenaEnemyFramesContainer = nil, nil
end)
