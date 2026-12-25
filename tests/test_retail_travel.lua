-- Retail: a click on the Hearthstone data text opens a list of every way this
-- character can travel, with cooldowns; a click on a row runs it.
local stub = require("stub")
local RW = require("retailworld")

local G   -- what the fake character has
local function world(w)
    G = w
    G.used = {}
    local function use(kind) return function(...) G.used[#G.used + 1] = { kind, ... } end end
    local I = {}
    local item = {
        GetItemCount = function(id) return G.bags and G.bags[id] or 0 end,
        GetItemNameByID = function(id) return not (G.unnamed and G.unnamed[id]) and "Item " .. id or nil end,
        GetItemIconByID = function(id) return id end,
        GetItemCooldown = function(id) local c = (G.cd or {})[id] or { 0, 0 }; return c[1], c[2], true end,
        RequestLoadItemDataByID = function(id) G.requests = (G.requests or 0) + 1 end,
        IsEquippableItem = function(id) return G.gear ~= nil and (G.gear[id] == true or G.gear[tonumber(tostring(id):match("%d+"))] == true) end,
        IsEquippedItem = function(id) return G.worn == (tonumber(id) or tonumber(tostring(id):match("%d+"))) end,
        UseItemByName = use("item"), EquipItemByName = use("equip"),
    }
    _G.C_Item = _G.C_Item or {}
    for k, v in pairs(item) do I[k] = C_Item[k] or false; C_Item[k] = v end
    local keep = {}
    for k, v in pairs({
        PlayerHasToy = function(id) return G.toys ~= nil and G.toys[id] ~= nil end,
        C_ToyBox = { IsToyUsable = function(id) return G.toys[id] end },
        C_PlayerInfo = setmetatable({ CanUseItem = function(id) return not (G.cant and G.cant[id]) end }, { __index = _G.C_PlayerInfo }),
        UseToy = use("toy"),
        GetBindLocation = function() return "Dornogal" end,
        GetRealZoneText = function(map) return map and "Map " .. map or "Here" end,
        GetFlyoutInfo = function(id) local f = G.flyouts and G.flyouts[id]; return "F", "", f and #f or 0, true end,
        GetFlyoutSlotInfo = function(id, i) local s = G.flyouts[id][i]; return s[1], s[1], s[2], "S", 0 end,
        C_Housing = { GetPlayerOwnedHouses = function() G.houseAsks = (G.houseAsks or 0) + 1 end,
            GetVisitCooldownInfo = function() return { startTime = 0, duration = 0, isEnabled = true } end,
            TeleportHome = use("house"), ReturnAfterVisitingHouse = use("return") },
        C_HousingNeighborhood = { CanReturnAfterVisitingHouse = function() return G.inHouse == true end },
        C_SpellBook = setmetatable({ IsSpellKnown = function(id) return G.spells ~= nil and G.spells[id] == true end }, { __index = _G.C_SpellBook }),
        C_Spell = setmetatable({ GetSpellName = function(id) return "Spell " .. id end, GetSpellTexture = function(id) return id end,
            GetSpellCooldown = function(id) local c = (G.cd or {})[id] or { 0, 0 }; return { startTime = c[1], duration = c[2] } end },
            { __index = _G.C_Spell }),
    }) do keep[k] = _G[k] or false; _G[k] = v end
    stub.CastSpell = use("spell")
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        for k, v in pairs(keep) do _G[k] = v or nil end
        for k, v in pairs(I) do if _G.C_Item then C_Item[k] = v or nil end end
        stub.CastSpell = nil
    end
end

-- The question waits while the setup guide is up, as it is for a character new to it.
local function ask(DUI)
    DUI.InstallerUI.IsShown = function() return false end
    stub.infopanel.Travel.Ask()
end

local function login(w, game, sv)
    local DUI = stub.Load({ infopanel = true, module = true, game = game or "retail", before = function()
        if game ~= "forever" then RW.Player({ class = "MAGE", spec = 1 }) end
        world(w)
        local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
        _G.GameTooltip = tip
        function tip:IsOwned() return false end
        local mm = CreateFrame("Frame", "Minimap", CreateFrame("Frame", "MinimapCluster", UIParent))
        function mm:GetZoom() return 2 end
        if sv then DaylightUIDB = sv end
    end })
    stub.RunTimers()
    return DUI
end

local function slotted(DUI)
    DUI:Set("InfoPanel", "data.slot4", "hearth")
    stub.RunTimers()
    local s = stub.infopanel.DataTexts.slots[4]
    s.GetLeft, s.GetBottom = function() return 1700 end, function() return 900 end
    return s
end

local function click(s)
    s:GetScript("OnEnter")(s)
    s:GetScript("OnClick")(s, "LeftButton")
end

local function strip(t) return ((t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- The rows on screen: { text = side }, in order.
local function rows(DUI)
    local out, by = {}, {}
    for i = 1, 40 do
        local r = DUI.Widgets.MenuRow(i)
        if not r then break end
        out[#out + 1] = strip(r.text:GetText())
        by[out[#out]] = r
    end
    return out, by
end

local function pressRow(r)
    r.GetLeft, r.GetBottom = function() return 1700 end, function() return 800 end
    r:GetScript("OnEnter")(r)
    local b = _G.DaylightUIMenuCast
    T.truthy(b and b:IsShown(), "a secure button lies over the row")
    stub.SecureClick(b, "LeftButton")
end

local MAGE = function()
    return { bags = { [6948] = 1, [37863] = 1, [63206] = 1, [46874] = 1 }, cant = { [46874] = true },
        gear = { [63206] = true }, toys = { [110560] = true, [172179] = true, [48933] = false },
        spells = { [556] = false }, cd = {},
        flyouts = { [1] = { { 3567, false } }, [8] = { { 3561, true }, { 446540, true } }, [12] = { { 10059, true } },
                    [244] = { { 1286828, true }, { 1286831, false } }, [223] = { { 1286828, true } } } }
end

T.test("retail travel: a click lists only what the character can use, in sections", function()
    local DUI = login(MAGE())
    local s = slotted(DUI)
    click(s)
    T.falsy(_G.DaylightUIDataHearth and _G.DaylightUIDataHearth:IsShown(), "the click opens the menu, it doesn't hearth")
    local text = table.concat((rows(DUI)), "\n")
    T.eq(text, table.concat({ "HOME", "Hearthstone", "Item 110560", "TELEPORTS", "Spell 3561", "Spell 446540", "PORTALS", "Spell 10059",
        "DUNGEONS", "Map 1877", "ITEMS", "Item 37863", "Item 63206" }, "\n"),
        "no Horde teleport, no toy or item that can't be used, a dungeon listed twice shows once, by its name")
end)

T.test("retail travel: a row shows Ready or the time left, and counts down", function()
    local w = MAGE()
    w.cd = { [110560] = { GetTime() - 60, 660 }, [1286828] = { GetTime(), 8 * 3600 }, [3561] = { GetTime(), 1.5 } }
    local DUI = login(w)
    w.cd[110560] = { GetTime() - 60, 660 }
    w.cd[1286828] = { GetTime(), 8 * 3600 }
    w.cd[3561] = { GetTime(), 1.5 }
    click(slotted(DUI))
    local _, by = rows(DUI)
    T.eq(by["Hearthstone"].side:GetText(), "Ready")
    T.eq(by["Item 110560"].side:GetText(), "10:00")
    T.eq(by["Map 1877"].side:GetText(), "8h 0m")
    T.eq(by["Spell 3561"].side:GetText(), "Ready", "the global cooldown doesn't count")
    T.eq(by["Item 63206"].side:GetText(), "Equip", "a cloak has to be put on first")
    w.cd[110560] = { 0, 0 }
    DUI.Widgets.RefreshMenuSide()
    T.eq(by["Item 110560"].side:GetText(), "Ready")
end)

T.test("retail travel: a click on a row uses that spell, toy or item, and the menu closes", function()
    local DUI = login(MAGE())
    local s = slotted(DUI)
    for name, want in pairs({ ["Spell 446540"] = { "spell", 446540 }, ["Item 110560"] = { "toy", 110560 },
                              ["Hearthstone"] = { "item", "item:6948" }, ["Item 63206"] = { "equip", "item:63206" } }) do
        G.used = {}
        click(s)
        local _, by = rows(DUI)
        pressRow(by[name])
        T.eq(#G.used, 1, name)
        T.eq(G.used[1][1], want[1], name); T.eq(G.used[1][2], want[2], name)
        T.isnil(DUI.Widgets.menuOwner, "closed")
        T.falsy(_G.DaylightUIMenuCast:IsShown(), "no invisible button stays behind")
    end
end)

T.test("retail travel: the house joins when the game answers, and inside it is the way out", function()
    local DUI = login(MAGE())
    local s = slotted(DUI)
    click(s)
    T.eq(G.houseAsks, 1)
    stub.FireEvent("PLAYER_HOUSE_LIST_UPDATED", { { houseGUID = "h1", neighborhoodGUID = "n1", plotID = 7 } })
    local _, by = rows(DUI)
    T.truthy(by["Your house"], "the open menu gains the row")
    pressRow(by["Your house"])
    T.eq(G.used[1][1], "house"); T.eq(G.used[1][2], "n1"); T.eq(G.used[1][3], "h1"); T.eq(G.used[1][4], 7)
    G.inHouse, G.used = true, {}
    click(s)
    _, by = rows(DUI)
    T.falsy(by["Your house"])
    pressRow(by["Leave the house"])
    T.eq(G.used[1][1], "return")
end)

T.test("retail travel: a fight starting under the open menu takes the button away and says why; secret cooldowns don't break it", function()
    local DUI = login(MAGE())
    click(slotted(DUI))
    local _, by = rows(DUI)
    local r = by["Spell 3561"]
    r.GetLeft, r.GetBottom = function() return 1700 end, function() return 800 end
    r:GetScript("OnEnter")(r)
    G.cd[3561] = { stub.Secret and stub.Secret(5) or 0, stub.Secret and stub.Secret(60) or 0 }
    stub.EnterCombat()
    T.falsy(_G.DaylightUIMenuCast:IsShown())
    local list, now = rows(DUI)
    T.eq(list[1], "You can travel after the fight")
    if stub.Secret then T.eq(now["Spell 3561"].side:GetText(), "-") end
    now["Spell 3561"]:GetScript("OnClick")(now["Spell 3561"], "LeftButton")
    T.eq(#G.used, 0)
    stub.LeaveCombat()
end)

T.test("retail travel: an item the game can't name is asked for once, not forever", function()
    local w = MAGE()
    w.unnamed = { [37863] = true }
    local DUI = login(w)
    click(slotted(DUI))
    for _ = 1, 5 do stub.FireEvent("ITEM_DATA_LOAD_RESULT", 37863, false) end
    T.eq(G.requests, 1)
end)

T.test("retail travel: a character with nothing still gets an answer", function()
    local DUI = login({})
    click(slotted(DUI))
    T.eq(rows(DUI)[1], "Nothing to travel with yet.")
end)

local function old(modules)
    return { version = "3.1", notesSeen = "3.1", installerSeen = 2, barFxAsked = true,
             profileData = { ["DPS/Tank"] = { general = {}, modules = modules, positions = {} } } }
end

T.test("retail travel: an existing player's click still hearths until they say yes", function()
    for _, where in ipairs({ { data = { slot2 = "hearth" } }, { databar = { enabled = true, left1 = "hearth" } },
                             { data = { panels = { mine = { slot1 = "hearth" } } } } }) do
        local DUI = login(MAGE(), "retail", old({ InfoPanel = where }))
        T.eq(DUI:Get("InfoPanel", "data.hearthClick"), "ask")
        T.falsy(stub.infopanel.DataTexts.HearthMenu())
    end
    local DUI = login(MAGE(), "retail", old({ InfoPanel = { data = { slot4 = "hearth" } } }))
    local s = stub.infopanel.DataTexts.slots[4]
    s.GetLeft, s.GetBottom = function() return 1700 end, function() return 900 end
    click(s)
    T.truthy(_G.DaylightUIDataHearth:IsShown(), "the hearthstone button, as before")
    T.isnil(DUI.Widgets.menuOwner)
    ask(DUI)
    T.eq(stub.Asked(), "travelMenu")
    stub.Answer(false)
    T.eq(DUI:Get("InfoPanel", "data.hearthClick"), "use")
    ask(DUI)
    T.falsy(stub.Asked(), "asked once")
    DUI = login(MAGE(), "retail", old({ InfoPanel = { data = { slot4 = "hearth" } } }))
    ask(DUI)
    stub.Answer(true)
    T.truthy(stub.infopanel.DataTexts.HearthMenu())
end)

T.test("retail travel: a player without the Hearthstone text is never asked", function()
    local DUI = login(MAGE(), "retail", old({}))
    T.eq(DUI:Get("InfoPanel", "data.hearthClick"), "menu")
    stub.Dismiss()
    ask(DUI)
    T.falsy(stub.Asked())
end)

T.test("forever: no travel menu, no question, nothing marked in the profile", function()
    local DUI = login({ bags = { [6948] = 1 } }, "forever", old({ InfoPanel = { data = { slot4 = "hearth" } } }))
    T.falsy(stub.infopanel.DataTexts.HearthMenu())
    T.isnil(DUI.DB.Active().travelMenu1)
    T.isnil(DUI:Get("InfoPanel", "data.hearthClick"))
    local s = stub.infopanel.DataTexts.slots[4]
    s.GetLeft, s.GetBottom = function() return 1700 end, function() return 900 end
    click(s)
    T.truthy(_G.DaylightUIDataHearth:IsShown())
    T.isnil(DUI.Widgets.menuOwner)
end)
