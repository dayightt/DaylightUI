local stub = require("stub")
local ABW = require("abworld")
local RW = require("retailworld")

-- The tray a grouped spell opens from a bar (DaylightUI_ActionBars/Flyouts.lua).

local GROUPS

-- groups[id] = { { spellID, known, name, level, override } }
local function login(game)
    GROUPS = {
        [7] = { { 101, true, "Instant Poison" }, { 102, false, "Deadly Poison" }, { 103, true, "Crippling Poison" } },
        [8] = { { 201, true, "Greater Blessing", 52 }, { 202, true, "Greater Blessing", 60 }, { 203, true, "Kings", 60 } },
        [9] = { { 883, true, "Call Pet 1" }, { 83242, true, "Call Pet 2" } },
    }
    return stub.Load({ actionbars = true, game = game, before = function()
        ABW.newWorld({ slots = { [2] = { texture = "strike", spellID = 1 }, [4] = { texture = "poison", flyout = 7 },
                                 [5] = { texture = "bless", flyout = 8 }, [6] = { texture = "pets", flyout = 9 } } })
        if game then RW.Player({ class = "ROGUE", spec = 1 }) end
        _G.GetFlyoutInfo = function(id) local g = GROUPS[id]; return "Group", "", g and #g or 0, g ~= nil end
        _G.GetFlyoutSlotInfo = function(id, i) local s = GROUPS[id][i]; return s[1], s[5] or s[1], s[2], s[3], 0 end
        _G.GetCallPetSpellInfo = function(id)
            if id == 883 then return 1, "Misha" elseif id == 83242 then return 2, "" end
        end
        C_Spell.GetSpellLevelLearned = function(id)
            for _, g in pairs(GROUPS) do for _, s in ipairs(g) do if s[1] == id then return s[4] or 1 end end end
        end
        C_Spell.GetSpellTexture = function(id) return "tex" .. id end
        C_Spell.GetSpellDisplayCount = function() return "" end
        C_Spell.IsCurrentSpell = function() return false end
        C_Spell.IsSpellUsable = function() return true, false end
        stub.casts = {}
        stub.CastSpell = function(id) stub.casts[#stub.casts + 1] = id end
    end })
end
local function F() return stub.actionbars.Flyouts end
local function btn(i) return stub.actionbars.Bars.buttons.main[i] end
local function clean() T.eq(table.concat(stub.errors, "\n"), "") end
local function held()
    local out = {}
    for i = 1, 12 do
        local b = _G["DaylightUIFlyoutButton" .. i]
        if b and b:IsVisible() then out[#out + 1] = b:GetAttribute("spell") end
    end
    return table.concat(out, ",")
end
local function pick(i) stub.SecureClick(_G["DaylightUIFlyoutButton" .. i], "LeftButton") end

for _, game in ipairs({ "forever", "retail" }) do
    local g = game == "retail" and game or nil
    T.test("flyouts: a poison picked from the bar's tray casts, in a fight too (" .. game .. ")", function()
        login(g)
        for _, fight in ipairs({ false, true }) do
            if fight then stub.EnterCombat() end
            stub.casts = {}
            stub.SecureClick(btn(4), "LeftButton")
            T.truthy(F().OpenOn(btn(4)), "the tray opens")
            T.eq(held(), "101,103", "only the known ones")
            pick(2)
            T.eq(stub.casts[1], 103)
            T.falsy(F().tray:IsShown(), "a cast closes it")
        end
        clean()
        stub.LeaveCombat()
    end)
end

T.test("flyouts: a bar button never holds the game's tray, so a spell put there later still casts in a fight", function()
    login()
    stub.slots[4] = { texture = "frostbolt", spellID = 4 }
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 4)
    stub.RunTimers()
    T.isnil(rawget(btn(4), "popup"))
    T.falsy(btn(4):HasPopup(), "no arrow on a plain spell")
    stub.EnterCombat()
    stub.SecureClick(btn(4), "LeftButton")
    T.falsy(F().tray:IsShown())
    clean()
    stub.LeaveCombat()
end)

T.test("flyouts: the highest rank of each, and no empty pet slot", function()
    login()
    stub.SecureClick(btn(5), "LeftButton")
    T.eq(held(), "202,203")
    stub.SecureClick(btn(6), "LeftButton")
    T.truthy(F().OpenOn(btn(6)), "another group takes over")
    T.eq(held(), "883")
    clean()
end)

T.test("flyouts: a second click, another button, Escape and a page change close it", function()
    login()
    local function open() stub.SecureClick(btn(4), "LeftButton"); T.truthy(F().tray:IsShown()) end
    open(); stub.SecureClick(btn(4), "LeftButton"); T.falsy(F().tray:IsShown(), "second click")
    open(); stub.SecureClick(btn(2), "LeftButton"); T.falsy(F().tray:IsShown(), "another button")
    open()
    T.eq(stub.overrides.ESCAPE.click, "DaylightUIFlyoutClose")
    stub.SecureClick(_G.DaylightUIFlyoutClose, "LeftButton"); T.falsy(F().tray:IsShown(), "Escape")
    T.isnil(stub.overrides.ESCAPE, "Escape is the game's again")
    open(); stub.RunSnippet(F().tray, F().tray:GetAttribute("_onstate-page")); T.falsy(F().tray:IsShown(), "page")
    clean()
end)

T.test("flyouts: it keeps above every bar and opens away from the edge", function()
    login()
    btn(4):SetAttribute("flyoutDirection", "DOWN")
    stub.SecureClick(btn(4), "LeftButton")
    local p, rel, rp = F().tray:GetPoint(1)
    T.eq(p, "TOP"); T.eq(rel, btn(4)); T.eq(rp, "BOTTOM")
    T.eq(F().tray:GetFrameStrata(), "DIALOG")
    T.truthy(F().OpenIn(stub.actionbars.Bars.holders.main), "its bar stays lit")
    clean()
end)

T.test("flyouts: something on the mouse goes into the slot, the tray stays shut", function()
    login()
    stub.cursor = { "spell", 5 }
    stub.SecureClick(btn(4), "LeftButton")
    T.falsy(F().tray:IsShown())
    stub.cursor = nil
    stub.SecureClick(btn(4), "LeftButton")
    T.truthy(F().tray:IsShown())
    clean()
end)

T.test("flyouts: a group on the scroll wheel leaves the wheel to the house editor (retail)", function()
    login("retail")
    stub.bindings = stub.bindings or {}
    local was = _G.GetBindingKey
    _G.GetBindingKey = function(cmd) if cmd == btn(4).commandName then return "MOUSEWHEELUP" end return was(cmd) end
    local house = false
    _G.C_HouseEditor = { IsHouseEditorActive = function() return house end }
    local function tell() stub.FireEvent("HOUSE_EDITOR_MODE_CHANGED", house and 1 or 0); stub.RunTimers() end
    tell()
    local before = stub.overrides.MOUSEWHEELUP
    house = true; tell()
    local inside = stub.overrides.MOUSEWHEELUP
    house = false; tell()
    local after = stub.overrides.MOUSEWHEELUP
    _G.GetBindingKey, _G.C_HouseEditor = was, nil
    T.eq(before and before.click, btn(4):GetName())
    T.isnil(inside)
    T.eq(after and after.click, btn(4):GetName(), "and back")
    clean()
end)

T.test("flyouts: a spell learned joins its tray", function()
    login()
    GROUPS[7][2][2] = true
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    stub.SecureClick(btn(4), "LeftButton")
    T.eq(held(), "101,102,103")
    clean()
end)
