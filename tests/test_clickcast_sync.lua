local stub = require("stub")

-- The frames are first dressed while the game may not give the last name yet,
-- so the saved entry read then is the old "First-Realm" one. A left-click spell
-- saved there must not stay on the frames once this character's own list (the
-- one the options page shows) is known.

local SUFFIX = { LeftButton = "1", RightButton = "2" }
local function clickOn(f, button)
    local t = f:GetAttribute("", "type", SUFFIX[button])
    if t == "spell" then return "spell", f:GetAttribute("", "spell", SUFFIX[button]) end
    return t
end

local function spellWorld()
    _G.C_Spell.GetSpellName = function(id) return id == 118 and "Polymorph" or nil end
    _G.C_Spell.GetSpellInfo = function(q)
        if q == "Polymorph" or q == 118 then return { spellID = 118, name = "Polymorph" } end
    end
    _G.C_Spell.GetSpellTexture = function() return 136071 end
    _G.IsPlayerSpell = function(id) return id == 118 end
end

-- A mage whose old short key still holds a left-click Polymorph, while the
-- character's own entry has nothing bound. The last name isn't readable yet
-- when the unit frames are built.
local function login()
    local realm = _G.GetRealmName
    local DUI, ns = stub.Load({ module = true, before = function()
        spellWorld()
        _G.GetRealmName = function() return "R" end
        stub.units.player = { name = "Hed", class = "MAGE", isPlayer = true }
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = false } } } },
            characters = {
                ["Hed-R"] = { clickCast = { { { mods = "", button = "LeftButton", spell = 118, name = "Polymorph", byName = true } } } },
                ["Hed Smith-R"] = { clickCast = {}, fromShort = true },
            } }
    end })
    spellWorld()
    return DUI, ns, ns.ClickCast, function() _G.GetRealmName = realm end
end

local function page(ns)
    local list = ns.ClickCastPage.groups[3].items[1]
    local row = CreateFrame("Frame", nil, UIParent)
    list.build(row)
    return list, row
end

T.test("a binding read under another saved entry at login leaves the frames once the page shows this character's", function()
    local DUI, ns, CC, done = login()
    stub.units.player.lastName = "Smith"
    T.eq(DUI.DB.CharKey(), "Hed Smith-R", "the character is known now")
    T.eq(#CC.List(), 0, "this character has nothing bound")
    local list, row = page(ns)
    list.update(row)
    T.eq(row.count, 0, "the page lists nothing")
    for _, f in ipairs({ ns.frames.player, ns.frames.target, ns.frames.focus }) do
        T.eq(clickOn(f, "LeftButton"), "target", (f:GetName() or "frame") .. ": left-click targets, as the empty page says")
    end
    done()
end)

T.test("entering the world puts the frames on this character's list too", function()
    local DUI, ns, CC, done = login()
    stub.units.player.lastName = "Smith"
    T.eq(DUI.DB.CharKey(), "Hed Smith-R")
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    T.eq(clickOn(ns.frames.player, "LeftButton"), "target")
    T.eq(clickOn(ns.frames.player, "RightButton"), "togglemenu")
    done()
end)

T.test("in a fight the frames catch up with the list once it ends", function()
    local _, ns, _, done = login()
    stub.units.player.lastName = "Smith"
    stub.secure = true
    stub.EnterCombat()
    T.noerror(function() stub.FireEvent("PLAYER_ENTERING_WORLD", false, true) end, "nothing protected written in the fight")
    T.eq(clickOn(ns.frames.player, "LeftButton"), "spell", "not yet")
    stub.LeaveCombat()
    stub.secure = false
    stub.RunTimers()
    T.eq(clickOn(ns.frames.player, "LeftButton"), "target")
    done()
end)

T.test("a stray left-click binding on this character's own list shows on the page and can be removed", function()
    local DUI, ns, CC, done = login()
    stub.units.player.lastName = "Smith"
    CC.Bind("", "LeftButton", 118, "Polymorph")
    stub.RunTimers()
    T.eq(select(2, clickOn(ns.frames.player, "LeftButton")), "Polymorph")
    local list, row = page(ns)
    list.update(row)
    T.eq(row.count, 1)
    T.eq(row.lines[1].click.text.__text, "Left click")
    row.lines[1].delete:Click()
    list.update(row)
    T.eq(row.count, 0)
    T.eq(clickOn(ns.frames.player, "LeftButton"), "target", "left-click targets again")
    done()
end)

T.test("two bindings saved on the same click: the frames settle once, on the later one", function()
    local DUI, ns, CC, done = login()
    stub.units.player.lastName = "Smith"
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, true)
    -- Written by hand, as an old saved file might hold them.
    local c = DUI.DB.Character()
    c.clickCast[1] = { { mods = "", button = "RightButton", spell = 118, name = "Polymorph", byName = true },
                       { mods = "", button = "RightButton", spell = 118, name = "Polymorph", byName = true } }
    CC.Sync()
    T.truthy(CC.InSync(), "in step after one apply, so every later event leaves the frames alone")
    T.eq(clickOn(ns.frames.player, "RightButton"), "spell")
    done()
end)
