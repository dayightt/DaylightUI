-- What WoW: Forever has and retail doesn't stays off on retail: nothing of it starts,
-- its options are left off, and nothing that calls into it errors. Each test plays the
-- same steps on both games, so a part that stopped starting on Forever fails here too.
local stub = require("stub")

local GAMES = { "retail", "forever" }

local function clean(where)
    T.eq(#stub.errors, 0, where .. ": " .. tostring(stub.errors[1]))
end

-- The rows of a page's card, by the card's label (nil: every card's).
local function rowsOf(page, card)
    local out = {}
    for _, g in ipairs(page.groups) do
        if card == nil or g.label == card then
            for _, item in ipairs(g.items) do out[#out + 1] = item end
        end
    end
    return out
end
local function rowOf(page, what)
    for _, item in ipairs(rowsOf(page)) do
        if item.key == what or item.label == what then return item end
    end
end
-- Whether each named row (its key, or a button's label) is left off the page.
local function expectRows(pageId, names, hidden, where)
    local O = DaylightUI.Options
    local page = O.GetPage(pageId)
    T.truthy(page, where .. ": the page " .. pageId)
    for _, name in ipairs(names) do
        local item = rowOf(page, name)
        T.truthy(item, where .. ": no row " .. name)
        T.eq(O.IsHidden(page, item), hidden, where .. ": " .. name)
    end
end
-- On retail not one row of the card is left, so the card itself isn't drawn.
local function expectCardGone(pageId, card, where)
    local O = DaylightUI.Options
    local page = O.GetPage(pageId)
    local rows = rowsOf(page, card)
    T.truthy(#rows > 0, where .. ": no card " .. card)
    for _, item in ipairs(rows) do
        T.eq(O.IsHidden(page, item), true, where .. ": " .. card .. ", " .. tostring(item.label))
    end
end
local function hasTestPart(key)
    for _, p in ipairs(DaylightUI.TestBox.parts) do if p.key == key then return true end end
    return false
end
local function set(scope, key, v)
    DaylightUI:Set(scope, key, v)
    stub.RunTimers()
end

-- ---------------------------------------------------------------------
-- Legacy
-- ---------------------------------------------------------------------

T.test("retail off: the Legacy window is never made, and its settings change with no error", function()
    local LW = require("legacyworld")
    for _, game in ipairs(GAMES) do
        local retail = game == "retail"
        stub.Load({ game = game, before = LW.world() })
        local W = stub.legacy.Window
        T.eq(W.frame ~= nil, not retail, game .. ": the window")
        T.eq(W.swap ~= nil, not retail, game .. ": the switch between the two windows")
        expectRows("windows", { "Daylight UI style Legacy window", "Legacy window scale" }, retail, game)
        if retail then expectCardGone("windows", "Legacy", game) end
        set("Legacy", "scale", 1.1)
        set("Legacy", "enabled", false)
        set("Legacy", "enabled", true)
        set("general", "accent", "class")
        T.eq(W.frame ~= nil, not retail, game .. ": the window after its settings changed")
        clean(game)
    end
end)

-- ---------------------------------------------------------------------
-- Group finder
-- ---------------------------------------------------------------------

T.test("retail off: Forever's group finder window is never made, retail has its own", function()
    local LW = require("lfgworld")
    for _, game in ipairs(GAMES) do
        local retail = game == "retail"
        stub.Load({ game = game, before = LW.world() })
        local ns = stub.lfg
        T.eq(ns.Window.frame ~= nil, not retail, game .. ": the window")
        T.eq(ns.Window.swap ~= nil, not retail, game .. ": the switch between the two windows")
        T.truthy(ns.Data and ns.Rows, game .. ": the pieces other windows use are there")
        stub.FireEvent("CHAT_MSG_WHISPER", "need a tank?", "Mira Dawnsong", "", "", "Mira Dawnsong", "", 0, 0, "", 0, 7, "")
        T.eq(#ns.Whispers.Log(), 1, game .. ": whispers kept")
        stub.FireEvent("WHO_LIST_UPDATE")
        T.eq(ns.Window.whoAt ~= nil, not retail, game .. ": a /who answer heard")
        stub.RunTimers()
        expectRows("windows", { "Sort activities by", "Sort solo players by" }, retail, game)
        expectRows("windows", { "Daylight UI style group finder window", "Whispers kept" }, false, game)
        expectRows("windows", { retail and "Ask to Join message" or "Ask to Join and Invite messages" }, false, game)
        set("GroupFinder", "scale", 1.1)
        set("GroupFinder", "whisperLog", 50)
        set("GroupFinder", "enabled", false)
        set("GroupFinder", "enabled", true)
        T.eq(ns.Window.frame ~= nil, not retail, game .. ": the window after its settings changed")
        clean(game)
    end
end)

-- Listed as a tank, a group forms and the client hands out Damage: on Forever the role
-- goes back to tank. On retail Daylight UI never sets a role.
T.test("retail off: the group role is never set by Daylight UI", function()
    local LW = require("lfgworld")
    for _, game in ipairs(GAMES) do
        local retail = game == "retail"
        stub.Load({ game = game, before = LW.world() })
        LW.state.roles = { tank = true, healer = false, dps = false }
        LW.state.entry = { activityIDs = { 1 } }
        stub.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
        LW.Group(2, true)
        LW.ClientRole("DAMAGER")
        stub.FireEvent("LFG_LIST_ROLE_UPDATE")
        stub.RunTimers()
        if retail then
            T.eq(#LW.Calls("UnitSetRole"), 0, "retail: UnitSetRole never called")
            T.eq(LW.state.role, "DAMAGER", "retail: the role the game gave stays")
            -- Started by hand it still does nothing.
            stub.lfg.Listing.WatchRole()
            LW.Group(1, true)
            stub.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
            LW.Group(2, true)
            LW.ClientRole("HEALER")
            T.eq(#LW.Calls("UnitSetRole"), 0, "retail: nor after asking it to watch")
        else
            T.truthy(#LW.Calls("UnitSetRole") > 0, "forever: the listed role is put back")
            T.eq(LW.state.role, "TANK", "forever: tank again")
        end
        clean(game)
    end
end)

-- ---------------------------------------------------------------------
-- Quality of life
-- ---------------------------------------------------------------------

T.test("retail off: the campfire and the sleeping bag timer never start", function()
    for _, game in ipairs(GAMES) do
        local retail = game == "retail"
        stub.Load({ game = game, qol = true, before = function() stub.SetAuras("player", "HELPFUL", {}) end })
        local C = stub.qol.Campfire
        set("QoL", "sleepingBag", true)
        stub.SetAuras("player", "HELPFUL", { { spellId = 1229739, name = "Welcoming Campfire",
            expirationTime = GetTime() + 60, duration = 60 } })
        stub.FireEvent("UNIT_AURA", "player")
        T.eq(C.state, retail and "idle" or "sitting", game .. ": sitting by a fire")
        T.eq(_G.DaylightUICampfire ~= nil, not retail, game .. ": its frame")
        T.eq(DaylightUI.Fade.Hushed() and true or false, not retail, game .. ": the bars fade")
        for _, name in ipairs({ "campfire", "sleepingbag" }) do
            T.eq(DaylightUI.HasCommand(name), not retail, game .. ": /dui " .. name)
        end
        T.eq(DaylightUI.API.Campfire().state, C.state, game .. ": what a plugin is told")
        set("QoL", "campfire", false)
        set("QoL", "campfire", true)
        T.eq(_G.DaylightUICampfire ~= nil, not retail, game .. ": its frame after its settings changed")
        expectRows("QoL.qol", { "campfire", "campfireAll", "campfireChat", "campfireRest", "Preview the campfire glow",
            "sleepingBag", "Preview the sleeping bag timer" }, retail, game)
        expectRows("QoL.qol", { "afkScreen", "lastLight" }, false, game)
        clean(game)
    end
end)

T.test("retail off: battleground timers never start, so the game's own countdown stays", function()
    for _, game in ipairs(GAMES) do
        local retail = game == "retail"
        stub.Load({ game = game, qol = true })
        local Bg = stub.qol.Battleground
        stub.SetInstance("pvp")
        stub.instanceID = 529
        stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
        stub.FireEvent("START_TIMER", Enum.StartTimerType.PvPBeginTimer, 30, 120)
        T.eq(_G.DaylightUIBgCount ~= nil, not retail, game .. ": the start countdown")
        T.eq(_G.DaylightUIBgClock ~= nil, not retail, game .. ": its clock")
        for _, name in ipairs({ "bg", "bgstart" }) do
            T.eq(DaylightUI.HasCommand(name), not retail, game .. ": /dui " .. name)
        end
        T.eq(hasTestPart(Bg.TEST_PART), not retail, game .. ": its test part")
        set("QoL", "bgTimers", false)
        set("QoL", "bgTimers", true)
        T.eq(_G.DaylightUIBgCount ~= nil, not retail, game .. ": the countdown after its settings changed")
        expectRows("QoL.qol", { "bgTimers", "Preview battleground timers", "Preview the battleground start countdown",
            "bgStart", "bgBurst", "bgCountSize", "bgSides", "bgWin", "bgChips", "bgChipSeconds", "bgScale", "bgTextSize",
            "bgSideWidth", "bgSideHeight", "bgChipWidth", "bgChipHeight", "bgChipTextSize", "bgFrame.global" }, retail, game)
        if retail then
            expectCardGone("QoL.qol", "Battlegrounds", game)
            expectCardGone("QoL.qol", "Battleground borders and background", game)
        end
        clean(game)
        stub.SetInstance(nil)
        stub.instanceID = nil
    end
end)

-- ---------------------------------------------------------------------
-- The world map
-- ---------------------------------------------------------------------

T.test("retail off: map pins and zone levels stay off the map, unexplored areas work on it; the quest area still fades with it", function()
    for _, game in ipairs(GAMES) do
        local retail = game == "retail"
        local label, blob, fill
        stub.Load({ game = game, skins = true, before = function()
            _G.DaylightUIDB = { modules = { Skins = { mapReveal = true } } }
            local f = CreateFrame("Frame", "WorldMapFrame", UIParent)
            f:SetSize(1000, 700)
            f.NineSlice, f.Bg = CreateFrame("Frame", nil, f), f:CreateTexture()
            f.TitleContainer = CreateFrame("Frame", nil, f)
            f.TitleContainer.TitleText = f.TitleContainer:CreateFontString()
            f.ScrollContainer = CreateFrame("ScrollFrame", nil, f)
            f.ScrollContainer.Child = CreateFrame("Frame", nil, f.ScrollContainer)
            f.ScrollContainer.Child:SetSize(1000, 700)
            label = CreateFrame("Frame", nil, f)
            label.Name = label:CreateFontString(nil, "OVERLAY")
            f.dataProviders = { [{ Label = label }] = true }
            blob = CreateFrame("Frame", nil, f)
            blob.SetFillAlpha = function(_, v) fill = v end
            blob.SetBorderAlpha = function() end
            blob:SetScript("OnUpdate", function() end)
            f.EnumeratePinsByTemplate = function(_, template)
                local done = template ~= "QuestBlobPinTemplate"
                return function() if not done then done = true; return blob end end
            end
        end })
        stub.RunTimers()
        local ns = stub.skins
        T.eq(ns.MapPins.frame ~= nil, not retail, game .. ": pins")
        T.truthy(ns.MapReveal.frame, game .. ": unexplored areas")
        T.eq(ns.MapRevealArt ~= nil, retail, game .. ": retail's pieces")
        T.eq(ns.MapRevealData ~= nil, not retail, game .. ": Forever's pieces")
        T.eq(label:GetScript("OnUpdate") ~= nil, not retail, game .. ": zone levels")
        WorldMapFrame:SetAlpha(0.5)
        blob:GetScript("OnUpdate")(blob, 0.016)
        T.eq(fill, 64, game .. ": the quest area fades with the map")
        for _, key in ipairs({ "mapDungeons", "mapLevels", "mapReveal" }) do
            set("Skins", key, false)
            set("Skins", key, true)
        end
        T.eq(ns.MapPins.frame ~= nil, not retail, game .. ": pins after their settings changed")
        T.eq(ns.MapPins.On(), not retail, game .. ": pins on")
        T.eq(ns.MapReveal.On(), true, game .. ": unexplored areas on")
        T.eq(ns.MapLevels.On(), not retail, game .. ": zone levels on")
        expectRows("Skins.skins", { "mapLevels", "mapDungeons", "mapFlights", "mapTravel",
            "mapFlightsAll", "mapPinScale", "mapPinAlpha" }, retail, game)
        expectRows("Skins.skins", { "mapLogBeside", "mapReveal", "mapRevealDim" }, false, game)
        clean(game)
    end
end)

-- Retail's maps change their art with the story, one map id with several arts, so
-- its pieces are kept by art.
T.test("retail: unexplored areas are drawn from the art the map wears now, less what you've explored", function()
    local f, set2, art, explored = nil, nil, 62, {}
    stub.Load({ game = "retail", skins = true, before = function()
        _G.EventRegistry = _G.EventRegistry or {}
        local was = EventRegistry.RegisterCallback
        EventRegistry.RegisterCallback = function(self, event, fn, owner, ...)
            if event == "MapCanvas.MapSet" and owner == stub.skins.MapReveal then set2 = function(id) fn(owner, id) end end
            if was then return was(self, event, fn, owner, ...) end
        end
        f = CreateFrame("Frame", "WorldMapFrame", UIParent)
        f:SetSize(1002, 668)
        f.ScrollContainer = CreateFrame("ScrollFrame", nil, f)
        f.ScrollContainer.Child = CreateFrame("Frame", nil, f.ScrollContainer)
        f.mapID = 62
        f:Hide()
        _G.C_Map = _G.C_Map or {}
        C_Map.GetMapArtID = function() return art end
        C_Map.GetMapArtLayers = function() return { { tileWidth = 256, tileHeight = 256 } } end
        _G.C_MapExplorationInfo = { GetExploredMapTextures = function() return explored end }
    end })
    stub.RunTimers()
    local R = stub.skins.MapReveal
    stub.skins.MapRevealArt = {
        [62] = { "256:256:10:20:101", "300:100:0:0:102,103", "128:128:5:5:104t" },
        [63] = { "256:256:10:20:201" },
    }
    local function shown()
        local n = {}
        for _, r in ipairs({ R.frame:GetRegions() }) do
            if r:IsShown() then n[#n + 1] = r end
        end
        return n
    end
    f:Show()
    T.eq(#shown(), 0, "off by default")
    set("Skins", "mapReveal", true)
    stub.RunTimers()
    T.eq(#shown(), 4)
    local top = 0
    for _, r in ipairs(shown()) do
        local _, sub = r:GetDrawLayer()
        if sub == 1 then top = top + 1; T.eq(r:GetTexture(), 104) end
    end
    T.eq(top, 1, "a piece the game keeps on top is over the others")
    explored = { { textureWidth = 128, textureHeight = 128, offsetX = 5, offsetY = 5 } }
    stub.FireEvent("MAP_EXPLORATION_UPDATED")
    T.eq(#shown(), 3, "one explored")
    -- The same map in another phase of the story.
    art = 63
    set2(62)
    T.eq(#shown(), 1, "the new art's pieces")
    art = nil
    set2(62)
    T.eq(#shown(), 0, "no art, nothing drawn")
    clean("retail")
end)

T.test("retail: every piece in the unexplored list is whole", function()
    stub.Load({ game = "retail", skins = true })
    local arts, bad = 0, {}
    for id, list in pairs(stub.skins.MapRevealArt) do
        arts = arts + 1
        for _, piece in ipairs(list) do
            local w, h, files = piece:match("^(%d+):(%d+):%d+:%d+:([%d,]+)t?$")
            local n = 0
            for _ in (files or ""):gmatch("%d+") do n = n + 1 end
            if not w or n ~= math.ceil(w / 256) * math.ceil(h / 256) then bad[#bad + 1] = id .. ": " .. piece end
        end
    end
    T.eq(bad[1], nil)
    T.truthy(arts > 200, arts .. " arts")
end)

-- ---------------------------------------------------------------------
-- Auction House
-- ---------------------------------------------------------------------

T.test("retail off: Forever's item suffix numbers are never asked for", function()
    local AHW = require("ahworld")
    local LINK = "|cnIQ2:|Hitem:7418::::::::27:1491:::1:12753::::::|h[Phalanx Girdle of the Defender]|h|r"
    for _, game in ipairs(GAMES) do
        local retail = game == "retail"
        local M = AHW.Mog({ game = game, ah = { items = { [7418] = { name = "Phalanx Girdle", classID = 4 } } } })
        local had, asked = _G.C_TooltipInfo, 0
        _G.C_TooltipInfo = { GetItemKey = function(itemID, _, suffix)
            asked = asked + 1
            return { hyperlink = "|Hitem:" .. itemID .. "::::::::27:1491:::1:" .. (suffix - 1580) .. "::::::|h[Phalanx Girdle]|h" }
        end }
        local key, _, unplaced = M.Items.Key(LINK)
        _G.C_TooltipInfo = had
        T.eq(asked > 0, not retail, game .. ": item keys asked for")
        T.eq(key, retail and "7418" or "7418:14333", game .. ": the link's price key")
        T.eq(unplaced == true, retail, game .. ": no price of its own rather than a wrong one")
        T.eq(next(M.DB.Table("suffixBonus")) ~= nil, not retail, game .. ": pairs learned")
        clean(game)
    end
end)

-- ---------------------------------------------------------------------
-- Missing buffs
-- ---------------------------------------------------------------------

T.test("retail: missing buffs run, without the rows for what only WoW: Forever has", function()
    for _, game in ipairs(GAMES) do
        local retail = game == "retail"
        stub.Load({ game = game, buffs = true, before = function()
            _G.GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
            CreateFrame("Frame", "BuffFrame", UIParent)
            CreateFrame("Frame", "DebuffFrame", UIParent)
            stub.SetUnits({ player = { name = "Me", class = "MAGE", isPlayer = true, health = 100, maxHealth = 100 } })
        end })
        local BL = stub.buffs
        local R = BL.Reminder
        stub.RunTimers()
        T.eq(DaylightUI:Get("Buffs", "settings.reminder.enabled"), true, game .. ": the setting itself is the same")
        T.eq(R.Enabled(), true, game .. ": on")
        T.truthy(R.Registered() > 0, game .. ": events held")
        T.truthy(BL.ReminderRow.holder, game .. ": the row")
        stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
        stub.FireEvent("UNIT_AURA", "player")
        DaylightUI.Fire("BuffRemindersChanged")
        stub.RunTimers()
        set("Buffs", "settings.reminder.size", 50)
        set("Buffs", "settings.reminder.enabled", false)
        set("Buffs", "settings.reminder.enabled", true)
        DaylightUI.SetTestMode(true)
        DaylightUI.SetTestMode(false)
        stub.RunTimers()
        T.truthy(R.Registered() > 0, game .. ": events held after its settings changed")
        expectRows("Buffs.buffs", { "settings.reminder.enabled", "settings.reminder.size", "settings.reminder.raid.others",
            "settings.reminder.items.wellFed" }, false, game)
        expectRows("Buffs.buffs", { "settings.reminder.self.gather", "settings.reminder.self.treasure",
            "settings.reminder.items.camp", "settings.reminder.items.bag", "settings.reminder.items.censer",
            "settings.reminder.items.stronger" }, retail, game)
        if retail then expectRows("Buffs.buffs", { "settings.reminder.items.flask", "settings.reminder.items.rune" }, false, game) end
        clean(game)
    end
end)

-- ---------------------------------------------------------------------
-- Proc Alerts
-- ---------------------------------------------------------------------

T.test("retail: Proc Alerts run with no WoW: Forever proc; another addon's alert shows too", function()
    local OVERPOWER = 7384
    for _, game in ipairs(GAMES) do
        local retail = game == "retail"
        stub.Load({ game = game, procs = true, before = function()
            stub.SpellReads()
            stub.SetUnits({ player = { name = "Me", class = "WARRIOR", isPlayer = true },
                            target = { name = "Mob", reaction = 2, health = 100, maxHealth = 100 } })
            stub.knownSpells[OVERPOWER] = true
        end })
        local ns, API = stub.procs, DaylightUI.API
        T.eq(DaylightUI:Get("Procs", "enabled"), true, game .. ": on by default")
        T.truthy(#ns.Data.Mine() > 0, game .. ": procs of its own")
        T.eq(ns.Data.BY.overpower ~= nil, not retail, game .. ": Overpower")
        T.truthy(#API.ProcAlerts() > 0, game .. ": the list a plugin reads")

        stub.EnterCombat()
        stub.spellUsable[OVERPOWER] = { true, false }
        stub.FireEvent("SPELL_UPDATE_USABLE")
        stub.RunTimers(); stub.RunTickers(); stub.RunTimers()
        T.eq(ns.Flares.Shown("overpower"), not retail, game .. ": Overpower usable in a fight")
        T.eq(ns.Engine.Polling(), not retail, game .. ": checking in a fight")

        DaylightUI.RegisterPlugin("ProcPlugin", { title = "Proc Plugin", needs = { 1, 16 } })
        local me = API.For("ProcPlugin")
        T.eq(me.AddProcAlert("bloodlust", { name = "Bloodlust", design = "sun", anim = "pulse" }), true, game)
        T.eq(me.ShowProcAlert("bloodlust", { left = 30, dur = 40 }), true, game .. ": another addon's alert")
        T.truthy(ns.Flares.Shown("ProcPlugin:bloodlust"), game .. ": it's up")
        set("Procs", "scale", 1.2)
        T.truthy(ns.Flares.Shown("ProcPlugin:bloodlust"), game .. ": still up after a setting changed")
        stub.LeaveCombat()
        set("Procs", "enabled", false)
        T.falsy(ns.Flares.Shown("ProcPlugin:bloodlust"), game .. ": gone with every alert switched off")

        expectRows("Procs.alerts", { "Alert", "Design", "Sound", "Show it now" }, false, game)
        expectRows("Procs.alerts", { "enabled" }, false, game)
        expectRows("Procs.general", { "scale", "alpha", "soundOn" }, false, game)
        T.truthy(DaylightUI.Options.GetPage("Procs.alerts").sample, game .. ": the picked alert's preview")
        clean(game)
    end
    stub.knownSpells[OVERPOWER] = nil
end)
