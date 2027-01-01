local stub = require("stub")
local Fake = require("fake_padbars")
local ABW = require("abworld")

-- Daylight UI's own controller bars (PadBars.lua): pictures of the game's
-- controller buttons, which keep the keys and the presses.

local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

local SLOTS = { [181] = { texture = "face1", spellID = 181 }, [197] = { texture = "rt5", spellID = 197 }, [185] = { texture = "lt1", spellID = 185 },
                [192] = { texture = "lt8", spellID = 192 }, [193] = { texture = "rt1", spellID = 193 } }

-- A copy for each test: one that fills a slot must not leave it filled for the next.
local function freshSlots()
    local out = {}
    for slot, v in pairs(SLOTS) do out[slot] = v end
    return out
end

-- Every set's own settings, each set given the same ones.
local function allSets(keys)
    local out = {}
    for _, set in ipairs({ "top", "left", "right", "bottom" }) do
        out[set] = {}
        for k, v in pairs(keys) do out[set][k] = v end
    end
    return out
end

local function setup(opts)
    opts = opts or {}
    local main
    local DUI = stub.Load({ actionbars = true, before = function()
        -- Most tests look at the others dimmed, which is a setting now.
        local ab = opts.ab or { padBars = { sets = allSets({ restAlpha = 45 }) } }
        ABW.newWorld({ ab = ab, slots = opts.slots or freshSlots() })
        DaylightUIDB.general = { padFeatures = opts.features ~= false }
        if opts.motion == false then DaylightUIDB.general.motion = false end
        main = Fake.Install()
        Fake.GamePad()
        controller(opts.pad ~= false)
        -- The game's pictures of the controller's buttons (InputIconTexture.lua).
        _G.InputIconTextureState = { Normal = "normal" }
        _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key)
            if opts.glyphs ~= false then return { normal = "glyph-" .. key } end
        end }
    end })
    stub.RunTimers()
    return DUI, main
end

local function done()
    _G.GamepadMode, _G.InputUtil, _G.GamepadActionBarStyleUtil, _G.GamepadMainActionBarFrame = nil, nil, nil, nil
    _G.InputIconTextureState, _G.InputIconTextureSetUtility, _G.C_GamePad = nil, nil, nil
end

local function PB() return stub.actionbars.PadBars end
local function copy(set, i) return PB().Copy(set, i) end

-- One look at the triggers, then the motion kit's tweens for this long.
local function look() stub.RunOnUpdate(PB().poller, PB().POLL) end
local function run(seconds)
    local d = DaylightUI.Motion.Driver()
    local left = seconds
    while left > 0 and d and d:GetScript("OnUpdate") do
        stub.RunOnUpdate(d, math.min(left, 1 / 120))
        left = left - 1 / 120
    end
end
local function settle() run(2) end

T.test("padbars: a mouse player gets no frames from this", function()
    setup({ pad = false })
    T.falsy(PB().On())
    T.isnil(PB().holder, "nothing is made")
    done()
end)

-- Seen in game: a player's own controller profile isn't a copy of the Gamepad
-- one, and the bars and their switch never showed there.
T.test("padbars: a player's own controller profile gets the bars and the switch too", function()
    local DUI, main = setup({ features = false })
    T.truthy(PB().On())
    T.eq(main.PageUnit.actionBars.leftBar.actionButtons[1]:GetAlpha(), 0)
    local row
    local page = DUI.Options.GetPage("ActionBars.controller")
    T.truthy(page, "Controller > Action Bars is listed")
    for _, group in ipairs(page.groups) do
        for _, item in ipairs(group.items or {}) do if item.key == "padBars.enabled" then row = item end end
    end
    T.truthy(row, "the switch is on a page")
    T.isnil(row.hidden, "and shows")
    done()
end)

-- Every controller setting sits in the Controller section, listed only while
-- the game's controller mode is on.
local CONTROLLER_PAGES = { "ActionBars.controller", "ActionBars.controllerwheels", "ActionBars.controllerhud", "controllerlayout" }
local PAD_KEYS = { padTargetMarks = true, padTriggerHints = true, padClassHints = true, padLootHigh = true,
                   padCorner = true, ["padHud.enabled"] = true }
local function padRow(key)
    return PAD_KEYS[key] or string.find(key, "^padBars%.") ~= nil or string.find(key, "^padBarsFade%.") ~= nil
end

-- The controller bars' fade was one of the Action Bars card's parts on General's
-- Fade page, in every session. Its rows moving to a page a mouse player can't see
-- must not take it out of that card or make a card of its own.
T.test("padbars: General's Fade page keeps the controller bars under Action Bars, logged in with a mouse or a controller", function()
    for _, pad in ipairs({ false, true }) do
        local DUI = setup({ pad = pad })
        local ab, own
        for _, g in ipairs(DUI.Options.GetPage("fade").groups) do
            if g.label == "Action Bars" then ab = g end
            if g.label == "Controller" then own = g end
        end
        T.isnil(own, "no Controller card")
        controller(true)
        local found
        for _, text in pairs((ab.items[1].choices())) do if text == "The game's controller bars" then found = true end end
        T.truthy(found, "listed in the Action Bars card, pad at login " .. tostring(pad))
        done()
    end
end)

T.test("padbars: a mouse player has no Controller section", function()
    local DUI = setup({ pad = false })
    local s = DUI.Options.Section("Controller")
    T.truthy(s == nil or #s.pages == 0, "nothing listed in it")
    for _, id in ipairs(CONTROLLER_PAGES) do T.isnil(DUI.Options.GetPage(id), id .. " can't be opened") end
    done()
end)

T.test("padbars: with the controller, the Controller section holds every controller setting", function()
    local DUI = setup()
    local s = DUI.Options.Section("Controller")
    T.truthy(s, "listed")
    local ids, labels = {}, {}
    for i, p in ipairs(s.pages) do ids[i], labels[i] = p.id, p.label end
    T.eq(table.concat(ids, ","), table.concat(CONTROLLER_PAGES, ","), "its pages, in order")
    T.eq(table.concat(labels, ","), "Action Bars,Wheels,HUD,Layout")
    -- Right after the Cooldown Manager in the rail.
    local order = {}
    for i, sec in ipairs(DUI.Options.Sections()) do order[sec.id] = i end
    T.eq(order.Controller, order.CooldownManager + 1)
    T.truthy(DUI.OptionsTheme.SECTIONS.Controller, "a look of its own")

    local page = DUI.Options.GetPage("ActionBars.controller")
    local cards, keys = {}, {}
    for i, g in ipairs(page.groups) do
        cards[i] = g.label
        T.isnil(g.tab, "no tabs on it")
        for _, item in ipairs(g.items or {}) do if item.key then keys[item.key] = true end end
    end
    T.eq(table.concat(cards, ","), "Daylight UI controller bars,Controller bar sets,The game's controller bars,The game's controller bars fade")
    T.truthy(keys["padBars.enabled"])
    T.truthy(keys.padTargetMarks)
    T.truthy(keys["padBarsFade.mode"], "the fade rows")
    T.truthy(DUI.Options.GetPage("controllerlayout").groups[1].items[1].key == "padLootHigh")

    -- None left in their old places.
    for _, id in ipairs({ "ActionBars.bars", "layout" }) do
        for _, g in ipairs(DUI.Options.GetPage(id).groups) do
            T.truthy(g.label ~= "Controller" and g.tab ~= "Controller", id .. ": no Controller card or tab")
            for _, item in ipairs(g.items or {}) do
                T.falsy(item.key and padRow(item.key), id .. " still has " .. tostring(item.key))
            end
        end
    end
    done()
end)

T.test("padbars: the Controller section comes and goes with the controller mode", function()
    local DUI = setup({ pad = false })
    local P = DUI.OptionsPanel
    P.Show("home")
    local function listed()
        local s = DUI.Options.Section("Controller")
        return s ~= nil and #s.pages > 0
    end
    T.falsy(listed(), "not listed for a mouse player")
    T.falsy(P.GroupButton("controller") and P.GroupButton("controller"):IsShown(), "no rail row")
    controller(true)
    DUI.Fire("PadChanged"); stub.RunTimers()
    T.truthy(listed(), "listed once the controller is on")
    T.truthy(P.GroupButton("controller") and P.GroupButton("controller"):IsShown(), "the rail shows it at once")
    P.Show("ActionBars.controller")
    T.eq(P.Current(), "ActionBars.controller")
    controller(false)
    DUI.Fire("PadChanged"); stub.RunTimers()
    T.falsy(listed(), "unlisted again")
    T.falsy(P.GroupButton("controller"):IsShown(), "the rail drops it at once")
    T.eq(P.Current(), "home", "the window leaves the page that went away")
    done()
end)

T.test("padbars: a profile from before keeps the game's skinned bars after the update", function()
    local DUI, main = setup({ ab = { barsUpgrade = 2 } })
    T.eq(DUI:Get("ActionBars", "padBars.enabled"), false, "pinned off for an existing profile")
    T.falsy(PB().On())
    T.isnil(PB().holder)
    local b = main.PageUnit.actionBars.leftBar.actionButtons[1]
    T.eq(b:GetAlpha(), 1, "the game's button shows")
    T.truthy(stub.actionbars.Skin.IsSkinned(b), "in the look it had")
    done()
end)

T.test("padbars: a new profile starts on Cross at the mock-up's spots", function()
    local DUI = setup()
    T.truthy(PB().On())
    T.truthy(PB().holder:IsShown())
    T.near(copy("top", 1):GetWidth(), 40, 0.01, "no trigger: its set is the held one, at 125%")
    T.near(copy("left", 1):GetWidth(), 32, 0.01, "the others at the game's small size")
    T.near(copy("left", 1):GetAlpha(), 0.45, 0.001, "the others dimmed by the setting")
    T.eq(copy("top", 1):GetAlpha(), 1)
    done()
end)

T.test("padbars: each copy shows its slot's icon, an empty one shows none", function()
    setup()
    T.eq(copy("left", 1).icon:GetTexture(), "lt1")
    T.eq(copy("left", 8).icon:GetTexture(), "lt8")
    T.eq(copy("top", 1).icon:GetTexture(), "face1", "the top set's D-pad holds slots")
    T.eq(copy("right", 1).icon:GetTexture(), "rt1")
    T.falsy(copy("left", 2).icon:IsShown(), "nothing on that slot")
    T.isnil(copy("top", 5):GetAttribute("action"), "the game's own Interact holds no slot")
    done()
end)

T.test("padbars: Interact, Inspect, Back and Jump wear the game's own pictures, and follow them", function()
    local _, main = setup()
    T.eq(copy("top", 5).specialIcon:GetTexture(), "special1")
    T.truthy(copy("top", 5).specialIcon:IsShown())
    -- Seen in game: Jump is a named piece of a sheet, and by file the whole sheet showed.
    T.eq(copy("top", 8).specialIcon:GetAtlas(), "gamepad-ability-icon-jump")
    -- Seen in game: Inspect, Back and Jump are pieces of a sheet, and the whole sheet showed.
    T.deq({ copy("top", 6).specialIcon:GetTexCoord() },
        { main.PageUnit.actionBars.topBar.actionButtons[6].SpecialActionIcon:GetTexCoord() }, "a cell's corners come along")
    T.truthy(select(1, copy("top", 6).specialIcon:GetTexCoord()) == 0.25, "not the whole sheet")
    T.falsy(copy("left", 1).specialIcon:IsShown(), "a slot's button shows its icon only")
    -- Something to loot in front of you: the game swaps Interact's picture, with no event.
    main.PageUnit.actionBars.topBar.actionButtons[5].SpecialActionIcon:SetTexture("loot")
    for _ = 1, 10 do look() end
    T.eq(copy("top", 5).specialIcon:GetTexture(), "loot")
    done()
end)

-- Seen in game: on a plain Frame the look's calls failed (no button methods) and
-- the round buttons drew nothing.
T.test("padbars: every copy is fully dressed in the bars' look, round ones too", function()
    setup()
    T.deq(stub.errors, {}, "nothing errored building them")
    for _, set in ipairs(PB().SETS) do
        for i = 1, 8 do
            T.truthy(stub.actionbars.Skin.IsSkinned(copy(set, i)), set .. i)
        end
    end
    T.truthy(copy("right", 5).icon:IsShown(), "a round button's icon shows")
    done()
end)

T.test("padbars: a slot that changes shows on its copy", function()
    setup()
    stub.slots[186] = { texture = "new", spellID = 186 }
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 186)
    stub.RunTimers()
    T.eq(copy("left", 2).icon:GetTexture(), "new")
    T.truthy(copy("left", 2).icon:IsShown())
    done()
end)

T.test("padbars: a press still lands on the game's own button: no binding, no secure frame of ours", function()
    setup()
    T.isnil(next(stub.overrides or {}), "no override binding")
    for _, set in ipairs(PB().SETS) do
        for i = 1, 8 do
            local f = copy(set, i)
            T.falsy(f.__template, "no secure template")
            T.falsy(stub.ProtectedTree(f), "not protected: free to move in a fight")
            T.falsy(f:IsMouseClickEnabled(), "takes no clicks")
        end
    end
    done()
end)

T.test("padbars: the game's bars are see-through, never hidden, moved or resized", function()
    local _, main = setup()
    local bar = main.PageUnit.actionBars.leftBar
    local b = bar.actionButtons[3]
    local w, pt = b:GetWidth(), { b:GetPoint(1) }
    T.eq(bar:GetAlpha(), 0); T.eq(b:GetAlpha(), 0)
    T.truthy(bar:IsShown()); T.truthy(b:IsShown())
    T.eq(main.PageUnit.actionBars.stanceBar:GetAlpha(), 0, "the stance bar laid over a set too")
    T.eq(main:GetAlpha(), 1, "the rest of the game's controller HUD shows")
    Fake.Hold(main, true)       -- the game shows the held bar's buttons again
    T.eq(b:GetAlpha(), 0, "put back the moment the game sets it")
    T.eq(b:GetWidth(), 40, "the game's own grow is left alone")
    Fake.Hold(main)
    T.eq(b:GetWidth(), w)
    local now = { b:GetPoint(1) }
    T.eq(now[4], pt[4]); T.eq(now[5], pt[5])
    done()
end)

T.test("padbars: after targeting the game's buttons are still see-through", function()
    local _, main = setup()
    Fake.Target(main, true)
    T.eq(main.PageUnit.actionBars.rightBar:GetAlpha(), 0)
    Fake.Target(main, false)
    T.eq(main.PageUnit.actionBars.rightBar:GetAlpha(), 0, "the game's restore to 1 doesn't bring it back")
    done()
end)

T.test("padbars: the held set is lit on the very frame the trigger goes down", function()
    local _, main = setup()
    Fake.Hold(main, true)
    look()
    T.eq(PB().Held(), "left")
    for i = 1, 8 do T.eq(copy("left", i):GetAlpha(), 1, "button " .. i .. " is at full alpha at once") end
    done()
end)

T.test("padbars: holding LT blooms its set: all eight spring open together, a soft flash and ripple, the rest dim and pull in", function()
    local _, main = setup()
    Fake.Hold(main, true)
    look()
    run(0.05)
    T.truthy(copy("left", 1):GetWidth() > 32, "the first button is on its way")
    T.near(copy("left", 4):GetWidth(), copy("left", 1):GetWidth(), 0.01, "the last moves with the first: no sweep across the set")
    T.truthy(select(4, copy("left", 1).flash:GetVertexColor()) <= 0.3, "the flash stays soft")
    T.truthy(PB().ripple:GetAlpha() <= 0.12, "so does the ripple")
    T.truthy(copy("left", 1).flash:IsShown(), "the flash")
    T.truthy(PB().ripple:IsShown(), "the ripple")
    T.truthy(copy("top", 1):GetAlpha() < 1 and copy("top", 1):GetAlpha() > 0.45, "the set let go eases down")
    run(0.1)
    T.truthy(copy("left", 1):GetWidth() >= 40, "sprung past or at its size")
    T.truthy(copy("left", 1).flash:IsShown(), "the flash cools for 0.4 s")
    settle()
    for i = 1, 8 do
        T.near(copy("left", i):GetWidth(), i >= 5 and 38 or 40, 0.01)
        T.near(copy("top", i):GetWidth(), i >= 5 and 30 or 32, 0.01)
        T.near(copy("top", i):GetAlpha(), 0.45, 0.001)
        T.falsy(copy("left", i).flash:IsShown())
    end
    T.falsy(PB().ripple:IsShown())
    local n = 0
    local d = DaylightUI.Motion.Driver()
    while d:GetScript("OnUpdate") and n < 5000 do stub.RunOnUpdate(d, 1 / 60); n = n + 1 end
    T.falsy(d:GetScript("OnUpdate"), "nothing runs once settled (" .. n .. " more frames)")
    done()
end)

T.test("padbars: letting go springs back with no flash and no ripple", function()
    local _, main = setup()
    Fake.Hold(main, true); look(); settle()
    Fake.Hold(main); look()
    run(0.03)
    T.falsy(copy("top", 1).flash:IsShown())
    T.falsy(PB().ripple:IsShown())
    settle()
    T.near(copy("top", 1):GetWidth(), 40, 0.01)
    T.near(copy("left", 1):GetWidth(), 32, 0.01)
    done()
end)

T.test("padbars: fast trigger changes never leave the wrong set lit", function()
    local _, main = setup()
    Fake.Hold(main, true); look(); run(0.02)
    Fake.Hold(main, true, true); look(); run(0.02)
    Fake.Hold(main, nil, true); look()
    T.eq(PB().Held(), "right")
    T.eq(copy("right", 1):GetAlpha(), 1)
    settle()
    for _, set in ipairs({ "top", "left", "bottom" }) do
        T.near(copy(set, 4):GetWidth(), 32, 0.01, set)
        T.near(copy(set, 4):GetAlpha(), 0.45, 0.001, set)
    end
    T.near(copy("right", 4):GetWidth(), 40, 0.01)
    done()
end)

T.test("padbars: motion off snaps", function()
    local _, main = setup({ motion = false })
    Fake.Hold(main, true)
    look()
    T.near(copy("left", 8):GetWidth(), 38, 0.01)
    T.near(copy("top", 8):GetAlpha(), 0.45, 0.001)
    T.falsy(copy("left", 1).flash:IsShown())
    T.falsy(PB().ripple:IsShown())
    done()
end)

T.test("padbars: the button prompts show on the held set only", function()
    local _, main = setup()
    T.truthy(copy("top", 5).glyph:IsShown())
    T.falsy(copy("left", 5).glyph:IsShown())
    Fake.Hold(main, true); look()
    T.truthy(copy("left", 5).glyph:IsShown())
    T.falsy(copy("top", 5).glyph:IsShown())
    T.truthy(string.find(copy("left", 5).glyph:GetText(), "glyph-PAD3", 1, true), "the game's picture for that button")
    done()
end)

T.test("padbars: a controller the game has no pictures for shows none, never a key's name in words", function()
    setup({ glyphs = false })
    T.falsy(copy("top", 5).glyph:IsShown())
    done()
end)

-- Seen in game: the sets sat far apart and the held one read as huge next to the
-- game's own. The numbers are the game's (ActionBarStyles.lua, ActionBarTemplates.xml).
-- A set's middle from the screen's middle, from its one anchor.
local function spot(f)
    local point, rel, relPoint, x, y = f:GetPoint(1)
    T.eq(rel, UIParent)
    T.eq(point, relPoint)
    if point == "BOTTOM" then y = y + f:GetHeight() / 2 - UIParent:GetHeight() / 2 end
    return x, y
end

-- Seen in game: the others at 45% could not be seen, an empty slot least of all.
T.test("padbars: the sets not held are as clear as the held one, like the game's", function()
    setup({ ab = {} })
    T.eq(copy("left", 1):GetAlpha(), 1)
    T.eq(copy("bottom", 8):GetAlpha(), 1)
    done()
end)

-- Seen in game: Back and Inspect sat small inside their round buttons. The game
-- draws them wider than the button.
T.test("padbars: a round button's own picture is as big against the button as the game draws it", function()
    setup()
    local function grow(i)
        local f = copy("top", i)
        local _, _, _, x = f.specialIcon:GetPoint(1)
        return -x * 2 / f.icon:GetWidth()
    end
    T.near(grow(5), 0, 0.001, "Interact fills the button")
    T.near(grow(6), 6 / 30, 0.02, "Inspect a little wider")
    T.near(grow(7), 12 / 30, 0.02, "Back wider still")
    done()
end)

T.test("padbars: the sets sit and size as the game's own do", function()
    local _, main = setup()
    -- With no game bars to measure: a 202 tall group, its bottom edge 70 up.
    local gx, gy = 0, 70 + 101 - UIParent:GetHeight() / 2
    local function at(set, i)
        local f = copy(set, i)
        local _, rel, _, x, y = f:GetPoint(1)
        local sx, sy = spot(rel)
        return x + sx - gx, y + sy - gy, f:GetWidth()
    end
    local x, y, w = at("top", 1)
    T.near(x, -119, 0.01); T.near(y, 58, 0.01); T.near(w, 40, 0.01, "the held D-pad button")
    x, y, w = at("top", 2)
    T.near(x, -75, 0.01); T.near(y, 58 + 23, 0.01)
    x, y, w = at("top", 7)
    T.near(x, 108, 0.01); T.near(y, 58, 0.01); T.near(w, 38, 0.01, "the held face button")
    x, y, w = at("left", 1)
    T.near(x, -195 - 92, 0.01); T.near(y, 0, 0.01); T.near(w, 32, 0.01, "a resting D-pad button")
    x, y, w = at("right", 6)
    T.near(x, 195 + 55, 0.01); T.near(y, 18, 0.01); T.near(w, 30, 0.01, "a resting face button")
    x, y = at("bottom", 4)
    T.near(x, -58, 0.01); T.near(y, -58 - 17, 0.01)
    -- A set never moved starts where the game's own set is.
    main.__center = { UIParent:GetWidth() / 2 + 100, 400 }
    stub.actionbars.PadBars.Refresh()
    gx, gy = 100, 400 - UIParent:GetHeight() / 2
    x, y = at("top", 1)
    T.near(x, -119, 0.01); T.near(y, 58, 0.01)
    x, y = at("right", 6)
    T.near(x, 195 + 55, 0.01); T.near(y, 18, 0.01)
    done()
end)

T.test("padbars: each set has its own unlock handle and moves alone", function()
    local DUI = setup()
    local h = PB().holder
    T.isnil(DUI.Movers.Get("actionbars.padBars"), "no handle for the group")
    for _, set in ipairs(PB().SETS) do
        local e = DUI.Movers.Get(PB().MOVERS[set])
        T.truthy(e, set .. " has its own handle")
        T.eq(e.frame, PB().Set(set))
        T.near(e.frame:GetWidth(), 208, 0.01); T.near(e.frame:GetHeight(), 68, 0.01)
    end
    -- Moving one set leaves the others, and its buttons come along.
    local lx, ly = spot(PB().Set("left"))
    DUI.Movers.MoveTo(PB().MOVERS.top, 300, 200)
    local x, y = spot(PB().Set("top"))
    T.near(x, 300, 0.5); T.near(y, 200, 0.5)
    T.eq(copy("top", 1):GetParent(), PB().Set("top"))
    local lx2, ly2 = spot(PB().Set("left"))
    T.near(lx2, lx, 0.01); T.near(ly2, ly, 0.01)
    done()
end)

-- Seen in game: with a target the game's targeting bar showed in the game's spot
-- beside Daylight UI's top set, which went on showing the set it had replaced.
T.test("padbars: a bar that takes the top set's place shows on Daylight UI's top set, never beside it", function()
    local _, main = setup()
    local bars = main.PageUnit.actionBars
    for _, name in ipairs(Fake.OVERRIDES) do
        T.eq(bars[name]:GetAlpha(), 0, name .. " is see-through before it ever shows")
        T.eq(bars[name].actionButtons[6]:GetAlpha(), 0, name .. "'s buttons too")
    end
    stub.units.targettarget = stub.units.targettarget or { name = "Mob" }
    Fake.Override(main, "hostileTargetingBar", true, Fake.Hostile)
    look()
    T.eq(PB().BarOf("top"), bars.hostileTargetingBar)
    T.eq(bars.hostileTargetingBar.actionButtons[1]:GetAlpha(), 0, "the game's dimming of a switched-off button doesn't bring it back")
    T.isnil(copy("top", 1):GetAttribute("action"), "the D-pad's slots are gone with the set")
    T.falsy(copy("top", 1).icon:IsShown())
    T.near(copy("top", 1):GetAlpha(), 0.3, 0.001, "a button the game switched off is dimmed")
    T.eq(copy("top", 6).specialIcon:GetTexture(), "Interface\\TargetingFrame\\UI-RaidTargetingIcons", "the raid mark")
    T.eq(select(1, copy("top", 6).specialIcon:GetTexCoord()), 0.75, "its cell, not the sheet")
    T.eq(copy("top", 7).specialIcon.__portraitUnit, "targettarget", "a unit's portrait is drawn from the unit, not copied by file")
    T.eq(copy("top", 7).specialOver:GetAtlas(), "gamepad-targeting-overlay", "with the game's ring")
    T.truthy(copy("top", 7).specialOver:IsShown())
    T.eq(copy("top", 8).specialIcon:GetAtlas(), "gamepad-targeting-last-hostile")
    T.eq(copy("top", 7):GetAlpha(), 1)
    Fake.Override(main, "hostileTargetingBar", false)
    look()
    T.eq(PB().BarOf("top"), bars.topBar)
    T.eq(copy("top", 1).icon:GetTexture(), "face1", "the set is back")
    T.eq(copy("top", 1):GetAlpha(), 1)
    T.falsy(copy("top", 7).specialOver:IsShown())
    T.eq(copy("top", 8).specialIcon:GetAtlas(), "gamepad-ability-icon-jump")
    done()
end)

T.test("padbars: switching off hands every game bar back at the alpha the game wanted", function()
    local DUI, main = setup()
    local bars = main.PageUnit.actionBars
    Fake.Override(main, "hostileTargetingBar", true, Fake.Hostile)
    look()
    DUI:Set("ActionBars", "padBars.enabled", false); stub.RunTimers()
    T.eq(bars.hostileTargetingBar:GetAlpha(), 1)
    T.near(bars.hostileTargetingBar.actionButtons[1]:GetAlpha(), 0.3, 0.001, "the game's own dimmed button, not full")
    T.eq(bars.hostileTargetingBar.actionButtons[7]:GetAlpha(), 1)
    done()
end)

T.test("padbars: its own trigger pictures under the sets, lit under the held one; the game's make way", function()
    local _, main = setup()
    T.truthy(string.find(PB().Hint("left"):GetText(), "glyph-PADLTRIGGER", 1, true))
    T.truthy(string.find(PB().Hint("right"):GetText(), "glyph-PADRTRIGGER", 1, true))
    local both = PB().Hint("bottom"):GetText()
    T.truthy(string.find(both, "glyph-PADLTRIGGER", 1, true) and string.find(both, " + ", 1, true)
        and string.find(both, "glyph-PADRTRIGGER", 1, true), both)
    T.truthy(PB().Hint("left"):GetAlpha() < 1)
    Fake.Hold(main, true); look()
    T.eq(PB().Hint("left"):GetAlpha(), 1, "lit under the held set")
    for _, k in ipairs(stub.actionbars.PadSkin.HINTS) do T.eq(main.PageUnit[k]:GetAlpha(), 0, k) end
    done()
end)

T.test("padbars: its own targeting markers beside the top set, lit while the shoulder button is down; the game's make way", function()
    local DUI, main = setup()
    main.PageUnit.LeftShoulderIcon:SetAtlas("gamepad-targeting-friendly")
    DUI.Fire("PadChanged"); stub.RunTimers()
    local m = PB().Mark("left")
    T.eq(m.icon:GetAtlas(), "gamepad-targeting-friendly", "the game's picture for what it targets")
    T.truthy(string.find(m.glyph:GetText(), "glyph-PADLSHOULDER", 1, true))
    for _, k in ipairs(stub.actionbars.PadSkin.MARKS) do T.eq(main.PageUnit[k]:GetAlpha(), 0, k) end
    look()
    T.near(m:GetAlpha(), 0.7, 0.001)
    stub.keysDown.PADLSHOULDER = true; look()
    T.eq(m:GetAlpha(), 1)
    stub.keysDown.PADLSHOULDER = nil
    DUI:Set("ActionBars", "padBars.enabled", false); stub.RunTimers()
    T.eq(main.PageUnit.LeftShoulderIcon:GetAlpha(), 1, "switched off: the game's markers are back")
    done()
end)

T.test("padbars: a press shades the copy", function()
    local _, main = setup()
    local parts = stub.actionbars.Skin.GetParts(copy("left", 1))
    Fake.Hold(main, true); look()
    Fake.Press(main, "leftBar", 1, true); look()
    T.truthy(parts.keyDown, "down")
    T.falsy(stub.actionbars.Skin.GetParts(copy("right", 1)).keyDown, "only in the held set")
    Fake.Press(main, "leftBar", 1, false); look()
    T.falsy(parts.keyDown, "up")
    -- A window has the D-pad: the press moves through it, the bars don't show one.
    local m = _G.GamepadMode.FrameControlsManager
    m.isUIFocused = true
    Fake.Press(main, "leftBar", 1, true); look()
    T.falsy(parts.keyDown, "a window's press")
    Fake.Press(main, "leftBar", 1, false); look()
    -- Pressed while the window had it, still held after it went: not shown.
    Fake.Press(main, "leftBar", 1, true); look()
    m.isUIFocused = false; look()
    T.falsy(parts.keyDown, "the window's press, held on")
    Fake.Press(main, "leftBar", 1, false); look()
    Fake.Press(main, "leftBar", 1, true); look()
    T.truthy(parts.keyDown, "a new press shows again")
    Fake.Press(main, "leftBar", 1, false); look()
    done()
end)

T.test("padbars: a press that closes one of the game's wheels shows on no picture until it's let go", function()
    local _, main = setup()
    local parts = stub.actionbars.Skin.GetParts(copy("left", 1))
    Fake.Hold(main, true); look()
    for _, name in ipairs(PB().WHEELS) do
        -- The wheel is up: a press goes to it, and it closes on the press.
        local wheel = CreateFrame("Frame", name, UIParent)
        wheel:Show(); look()
        Fake.Press(main, "leftBar", 1, true); look()
        T.falsy(parts.keyDown, name .. ": the press went to the wheel")
        wheel:Hide(); look()
        T.falsy(parts.keyDown, name .. ": closed by it, the button still held")
        Fake.Press(main, "leftBar", 1, false); look()
        Fake.Press(main, "leftBar", 1, true); look()
        T.truthy(parts.keyDown, name .. ": the next press shows")
        Fake.Press(main, "leftBar", 1, false); look()
        _G[name] = nil
    end
    T.deq(stub.errors, {})
    done()
end)

T.test("padbars: a page change shows on the pictures at once, with the same set held", function()
    local _, main = setup()
    local unit = main.PageUnit
    unit.PageTracker = unit.PageTracker or {}
    unit.PageTracker.currentPage = 1
    Fake.Hold(main, true); look()
    local f = copy("left", 1)
    local b = unit.actionBars.leftBar.actionButtons[1]
    local first = f:GetAttribute("action")
    T.eq(first, b:GetID(), "the game button's slot")
    -- LB + RB with the D-pad: the game's buttons take the next page's slots.
    local pageSlots = {}
    for _, name in ipairs({ "topBar", "leftBar", "rightBar", "bottomBar" }) do
        for i, gb in ipairs(unit.actionBars[name].actionButtons) do
            local id = gb:GetID()
            pageSlots[gb] = id
            if id > 0 then gb:SetID(id + 100) end
        end
    end
    unit.PageTracker.currentPage = 2
    look()
    T.eq(f:GetAttribute("action"), first + 100, "the next page's slot, the held set unchanged")
    T.eq(copy("right", 1):GetAttribute("action"), unit.actionBars.rightBar.actionButtons[1]:GetID(), "every set's")
    -- And back.
    for gb, id in pairs(pageSlots) do gb:SetID(id) end
    unit.PageTracker.currentPage = 1
    look()
    T.eq(f:GetAttribute("action"), first, "back on the first page")
    T.deq(stub.errors, {})
    done()
end)

T.test("padbars: switching the bars off gives the game's bars back exactly, and on again takes them", function()
    local DUI, main = setup()
    local bar = main.PageUnit.actionBars.leftBar
    DUI:Set("ActionBars", "padBars.enabled", false)
    stub.RunTimers()
    T.falsy(PB().holder:IsShown())
    T.eq(bar:GetAlpha(), 1); T.eq(bar.actionButtons[1]:GetAlpha(), 1)
    T.falsy(PB().poller:GetScript("OnUpdate"), "no look at the triggers while off")
    Fake.Hold(main, true)
    T.eq(bar.actionButtons[1]:GetAlpha(), 1, "the game's own alpha is left alone while off")
    Fake.Hold(main)
    DUI:Set("ActionBars", "padBars.enabled", true)
    stub.RunTimers()
    T.truthy(PB().holder:IsShown())
    T.eq(bar.actionButtons[1]:GetAlpha(), 0)
    done()
end)

T.test("padbars: in a fight the copies still move and nothing is blocked", function()
    local _, main = setup()
    stub.EnterCombat()
    Fake.Hold(main, true); look(); settle()
    T.near(copy("left", 1):GetWidth(), 40, 0.01)
    for _, e in ipairs(stub.errors) do T.falsy(string.find(e, "BLOCKED", 1, true), e) end
    done()
end)

-- Each set's own settings (padBars.sets.<set>.*).

local function xy(set, i)
    local _, _, _, x, y = copy(set, i):GetPoint(1)
    return x, y
end
local function setOpt(DUI, set, key, v)
    DUI:Set("ActionBars", "padBars.sets." .. set .. "." .. key, v)
    stub.RunTimers()
end
local function fontSize(fs) return select(2, fs:GetFont()) end
local function glyphPoint(f)
    local point, rel, relPoint, x, y = f.glyph:GetPoint(1)
    T.eq(point, "CENTER"); T.eq(rel, f)
    return relPoint, x, y
end

T.test("padbars: a profile with nothing saved looks as it always did", function()
    local DUI = setup({ ab = {} })
    for _, key in ipairs(PB().SET_KEYS) do
        for _, set in ipairs(PB().SETS) do
            T.truthy(stub.actionbars.DEFAULTS.padBars.sets[set][key] ~= nil, set .. "." .. key .. " has a default")
        end
    end
    for _, old in ipairs({ "heldSize", "restSize", "restAlpha", "glyphs", "glyphSize" }) do
        T.isnil(stub.actionbars.DEFAULTS.padBars[old], "no global " .. old)
    end
    T.near(copy("top", 1):GetWidth(), 40, 0.01); T.near(copy("top", 5):GetWidth(), 38, 0.01)
    T.near(copy("left", 1):GetWidth(), 32, 0.01); T.near(copy("left", 5):GetWidth(), 30, 0.01)
    for _, set in ipairs(PB().SETS) do
        T.truthy(PB().Set(set):IsShown(), set .. " shows")
        T.eq(PB().Set(set):GetAlpha(), 1)
        for i = 1, 8 do T.eq(copy(set, i):GetAlpha(), 1, set .. i) end
        T.truthy(DUI.Movers.InUse(PB().MOVERS[set]), set .. "'s handle")
    end
    local x, y = xy("top", 1); T.near(x, -119, 0.01); T.near(y, 0, 0.01)
    x, y = xy("top", 6); T.near(x, 70, 0.01); T.near(y, 23, 0.01)
    x, y = xy("left", 6); T.near(x, 55, 0.01); T.near(y, 18, 0.01)
    x, y = xy("bottom", 4); T.near(x, -58, 0.01); T.near(y, -17, 0.01)
    local corner, gx, gy = glyphPoint(copy("top", 5))
    T.eq(corner, "BOTTOMRIGHT"); T.eq(gx, -1); T.eq(gy, 2)
    T.truthy(copy("top", 5).glyph:IsShown()); T.falsy(copy("left", 5).glyph:IsShown())
    T.truthy(PB().Hint("left"):IsShown())
    T.near(fontSize(PB().Hint("left")), fontSize(copy("top", 5).glyph), 0.01, "hint and picture both 14")
    T.truthy(PB().Mark("left"):IsShown())
    T.near(PB().Mark("left"):GetWidth(), 28, 0.01)
    done()
end)

T.test("padbars: a set's size, rest size, rest opacity and spacing change only that set", function()
    local DUI, main = setup()
    setOpt(DUI, "left", "restSize", 80)
    setOpt(DUI, "left", "restAlpha", 30)
    setOpt(DUI, "left", "spacing", 150)
    setOpt(DUI, "left", "heldSize", 150)
    settle()
    T.near(copy("left", 1):GetWidth(), 32 * 0.8, 0.01)
    T.near(copy("left", 5):GetWidth(), 30 * 0.8, 0.01)
    T.near(copy("left", 1):GetAlpha(), 0.3, 0.001)
    local x, y = xy("left", 2)
    T.near(x, -58 * 0.8 * 1.5, 0.01); T.near(y, 17 * 0.8 * 1.5, 0.01, "spacing spreads the spots")
    for _, set in ipairs({ "right", "bottom" }) do
        T.near(copy(set, 1):GetWidth(), 32, 0.01, set .. " untouched")
        T.near(copy(set, 1):GetAlpha(), 0.45, 0.001, set)
        x, y = xy(set, 2)
        T.near(x, -58, 0.01); T.near(y, 17, 0.01)
    end
    T.near(copy("top", 1):GetWidth(), 40, 0.01, "the held top set untouched")
    Fake.Hold(main, true); look(); settle()
    T.near(copy("left", 1):GetWidth(), 40 * 1.2, 0.01, "held at 150%")
    T.near(copy("left", 5):GetWidth(), 38 * 1.2, 0.01)
    x, y = xy("left", 1)
    T.near(x, -119 * 1.2 * 1.5, 0.01); T.near(y, 0, 0.01)
    T.eq(copy("left", 1):GetAlpha(), 1)
    T.near(copy("top", 1):GetWidth(), 32, 0.01, "top at its own rest size")
    T.near(copy("top", 1):GetAlpha(), 0.45, 0.001)
    done()
end)

T.test("padbars: the Row shape puts a set's eight in one line, the others stay a cross", function()
    local DUI, main = setup()
    setOpt(DUI, "bottom", "shape", "row")
    settle()
    -- 4 at 32 and 4 at 30, 5 apart: 283 wide.
    local want = { [1] = -125.5, [4] = -14.5, [5] = 21.5, [8] = 126.5 }
    for i, wx in pairs(want) do
        local x, y = xy("bottom", i)
        T.near(x, wx, 0.01, "button " .. i)
        T.near(y, 0, 0.01, "one line")
    end
    local last = -math.huge
    for i = 1, 8 do
        local x = xy("bottom", i)
        T.truthy(x > last, "1 to 8 left to right"); last = x
    end
    local x, y = xy("right", 6)
    T.near(x, 55, 0.01); T.near(y, 18, 0.01, "the right set is still a cross")
    -- Held, larger, with spacing: 4 at 40 and 4 at 38, 6 apart, times the spacing.
    setOpt(DUI, "bottom", "spacing", 200)
    Fake.Hold(main, true, true); look(); settle()
    local gap = 12
    local total = 4 * 40 + 4 * 38 + 7 * gap
    x, y = xy("bottom", 1)
    T.near(x, -total / 2 + 20, 0.01); T.near(y, 0, 0.01)
    x = xy("bottom", 8)
    T.near(x, total / 2 - 19, 0.01)
    done()
end)

T.test("padbars: a set's button prompts: when, how big and which corner, on that set only", function()
    local DUI, main = setup()
    setOpt(DUI, "right", "glyphs", "all")
    setOpt(DUI, "right", "glyphSize", 20)
    setOpt(DUI, "right", "glyphCorner", "TOPLEFT")
    settle()
    T.truthy(copy("right", 5).glyph:IsShown(), "all: shown though not held")
    T.falsy(copy("left", 5).glyph:IsShown(), "left still only when held")
    local corner, gx, gy = glyphPoint(copy("right", 5))
    T.eq(corner, "TOPLEFT"); T.eq(gx, 1); T.eq(gy, -2, "mirrored from the bottom right")
    T.near(fontSize(copy("right", 5).glyph) / fontSize(copy("top", 5).glyph), 20 / 14, 0.01)
    corner = glyphPoint(copy("top", 5))
    T.eq(corner, "BOTTOMRIGHT", "top keeps its corner")
    setOpt(DUI, "top", "glyphs", "none")
    T.falsy(copy("top", 5).glyph:IsShown(), "none, though held")
    Fake.Hold(main, true); look()
    T.truthy(copy("right", 5).glyph:IsShown())
    T.truthy(copy("left", 5).glyph:IsShown())
    setOpt(DUI, "left", "glyphCorner", "BOTTOMLEFT")
    corner, gx, gy = glyphPoint(copy("left", 5))
    T.eq(corner, "BOTTOMLEFT"); T.eq(gx, 1); T.eq(gy, 2)
    done()
end)

T.test("padbars: a set's trigger label on or off and its size; the top set's markers on or off and their size", function()
    local DUI = setup()
    setOpt(DUI, "left", "hint", false)
    setOpt(DUI, "right", "hintSize", 20)
    T.falsy(PB().Hint("left"):IsShown())
    T.truthy(PB().Hint("right"):IsShown()); T.truthy(PB().Hint("bottom"):IsShown())
    T.near(fontSize(PB().Hint("right")) / fontSize(PB().Hint("bottom")), 20 / 14, 0.01)
    setOpt(DUI, "left", "marks", false)
    T.truthy(PB().Mark("left"):IsShown(), "only the top set's own setting counts")
    setOpt(DUI, "top", "markSize", 40)
    T.near(PB().Mark("left"):GetWidth(), 40, 0.01); T.near(PB().Mark("right"):GetHeight(), 40, 0.01)
    setOpt(DUI, "top", "marks", false)
    T.falsy(PB().Mark("left"):IsShown()); T.falsy(PB().Mark("right"):IsShown())
    done()
end)

T.test("padbars: a set shown only while held is gone at rest, at full the frame its trigger goes down, and eases out", function()
    local DUI, main = setup()
    setOpt(DUI, "left", "visible", "held")
    settle()
    T.falsy(PB().Set("left"):IsShown(), "nothing of it draws at rest")
    T.truthy(PB().Set("right"):IsShown())
    T.truthy(DUI.Movers.InUse(PB().MOVERS.left), "it still has a handle")
    Fake.Hold(main, true); look()
    T.truthy(PB().Set("left"):IsShown())
    T.eq(PB().Set("left"):GetAlpha(), 1, "at once")
    T.eq(copy("left", 1):GetAlpha(), 1)
    settle()
    Fake.Hold(main); look()
    run(0.05)
    local a = PB().Set("left"):GetAlpha()
    T.truthy(a > 0 and a < 1, "easing out: " .. a)
    settle()
    T.falsy(PB().Set("left"):IsShown())
    -- The top set shown only while held: no trigger is its hold.
    setOpt(DUI, "top", "visible", "held")
    settle()
    T.truthy(PB().Set("top"):IsShown())
    T.truthy(PB().Mark("left"):IsVisible(), "its markers with it")
    Fake.Hold(main, nil, true); look(); settle()
    T.falsy(PB().Set("top"):IsShown())
    T.falsy(PB().Mark("left"):IsVisible(), "its markers go with it")
    done()
end)

T.test("padbars: a Hidden set never shows, held or not, and has no handle", function()
    local DUI, main = setup()
    setOpt(DUI, "right", "visible", "hidden")
    settle()
    T.falsy(PB().Set("right"):IsShown())
    T.falsy(PB().Hint("right"):IsVisible(), "no trigger label")
    T.falsy(DUI.Movers.InUse(PB().MOVERS.right), "no handle")
    T.truthy(DUI.Movers.InUse(PB().MOVERS.left))
    Fake.Hold(main, nil, true); look()
    T.eq(PB().Held(), "right", "the game's set still takes the presses")
    run(0.05)
    T.falsy(PB().Set("right"):IsShown(), "still hidden while held")
    T.falsy(copy("right", 1).flash:IsVisible(), "no flash")
    T.falsy(PB().ripple:IsShown(), "no ripple")
    settle()
    T.falsy(PB().Set("right"):IsShown())
    setOpt(DUI, "right", "visible", "always")
    T.truthy(DUI.Movers.InUse(PB().MOVERS.right), "its handle back")
    settle()
    T.truthy(PB().Set("right"):IsShown())
    T.eq(PB().Set("right"):GetAlpha(), 1)
    -- In unlock mode the handle goes as the setting changes, and comes back.
    DUI.Movers.Unlock()
    local h = DUI.Movers.Handle(PB().MOVERS.right)
    T.truthy(h and h:IsShown(), "its handle while unlocked")
    setOpt(DUI, "right", "visible", "hidden")
    T.falsy(DUI.Movers.InUse(PB().MOVERS.right))
    T.falsy(h:IsShown(), "gone at once")
    setOpt(DUI, "right", "visible", "held")
    T.truthy(h:IsShown(), "back for a set shown while held")
    DUI.Movers.Lock()
    done()
end)

T.test("padbars: a set that leaves empty slots out hides only the empty copies", function()
    local DUI, main = setup()
    -- Left 2 has nothing on it; left 1 holds a spell.
    T.eq(copy("left", 2):GetAlpha(), 0.45, "shown by default")
    setOpt(DUI, "left", "empty", false)
    setOpt(DUI, "top", "empty", false)
    settle()
    T.eq(copy("left", 2):GetAlpha(), 0, "the empty one is not drawn")
    T.near(copy("left", 1):GetAlpha(), 0.45, 0.001, "a filled one is")
    T.eq(copy("bottom", 2):GetAlpha(), 0.45, "another set keeps its empty slots")
    for i = 5, 8 do T.eq(copy("top", i):GetAlpha(), 1, "the top set's own button " .. i) end
    T.eq(copy("top", 1):GetAlpha(), 1, "top's D-pad holds a slot")
    T.eq(copy("top", 2):GetAlpha(), 0, "an empty top D-pad slot")
    Fake.Hold(main, true); look(); settle()
    T.eq(copy("left", 2):GetAlpha(), 0, "held: still not drawn")
    T.eq(copy("left", 1):GetAlpha(), 1)
    -- A spell put on the slot shows it.
    stub.slots[186] = { texture = "new", spellID = 186 }
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 186)
    stub.RunTimers(); settle()
    T.eq(copy("left", 2):GetAlpha(), 1)
    -- A bar in the top set's place: every one of its buttons counts as filled.
    Fake.Hold(main); look(); settle()
    stub.units.targettarget = stub.units.targettarget or { name = "Mob" }
    Fake.Override(main, "hostileTargetingBar", true, Fake.Hostile)
    look(); settle()
    T.near(copy("top", 2):GetAlpha(), 0.3, 0.001, "the targeting bar's switched-off button, dimmed, not gone")
    done()
end)

T.test("padbars: copying one set's settings onto another copies every one of them and nothing else", function()
    local DUI = setup()
    local vals = { visible = "held", heldSize = 150, restSize = 70, restAlpha = 20, spacing = 120, shape = "row", empty = false,
                   glyphs = "all", glyphSize = 18, glyphCorner = "TOPLEFT", hint = false, hintSize = 18, marks = false,
                   markSize = 36 }
    local n = 0
    for _ in pairs(vals) do n = n + 1 end
    T.eq(n, #PB().SET_KEYS, "every key")
    for k, v in pairs(vals) do setOpt(DUI, "left", k, v) end
    setOpt(DUI, "right", "restSize", 60)
    local before = {}
    for _, key in ipairs(PB().SET_KEYS) do before[key] = PB().Opt("right", key) end
    local places = 0
    local real = PB().Place
    PB().Place = function(...) places = places + 1; return real(...) end
    PB().CopySet("left", "bottom")
    stub.RunTimers()
    PB().Place = real
    T.truthy(places <= 1, "one move for the whole copy, not one a key: " .. places)
    for _, key in ipairs(PB().SET_KEYS) do
        T.eq(PB().Opt("bottom", key), vals[key], key)
        T.eq(PB().Opt("right", key), before[key], "right untouched: " .. key)
        T.eq(PB().Opt("left", key), vals[key], "left untouched: " .. key)
    end
    T.eq(DUI:Get("ActionBars", "padBars.flash"), true, "the shared settings untouched")
    settle()
    T.falsy(PB().Set("bottom"):IsShown(), "and it applies: held only")
    done()
end)

T.test("padbars: changing a set's setting mid-bloom ends at the new size, no error", function()
    local DUI, main = setup()
    Fake.Hold(main, true); look()
    run(0.04)
    T.truthy(copy("left", 1):GetWidth() > 32 and copy("left", 1):GetWidth() < 44, "mid-bloom")
    setOpt(DUI, "left", "heldSize", 175)
    setOpt(DUI, "left", "shape", "row")
    run(0.03)
    setOpt(DUI, "left", "heldSize", 100)
    settle()
    T.deq(stub.errors, {})
    T.near(copy("left", 1):GetWidth(), 32, 0.01, "40 at 100/125")
    T.near(copy("left", 5):GetWidth(), 38 * 0.8, 0.01)
    local _, y = xy("left", 2)
    T.near(y, 0, 0.01, "in its row")
    done()
end)

T.test("padbars: with motion off every set setting snaps", function()
    local DUI, main = setup({ motion = false })
    setOpt(DUI, "left", "restSize", 50)
    T.near(copy("left", 1):GetWidth(), 16, 0.01)
    setOpt(DUI, "left", "visible", "held")
    T.falsy(PB().Set("left"):IsShown())
    Fake.Hold(main, true); look()
    T.eq(PB().Set("left"):GetAlpha(), 1)
    Fake.Hold(main); look()
    T.falsy(PB().Set("left"):IsShown(), "gone at once")
    setOpt(DUI, "right", "empty", false)
    T.eq(copy("right", 2):GetAlpha(), 0)
    setOpt(DUI, "right", "shape", "row")
    local _, y = xy("right", 2)
    T.near(y, 0, 0.01)
    done()
end)

-- Bar backgrounds are the mouse bars' setting. With them on, a bar's background
-- wears the border glow in place of its buttons, but controller bars have none.
T.test("padbars: round buttons glow like the square ones, with bar backgrounds on too", function()
    for _, back in ipairs({ false, true }) do
        local DUI = setup({ ab = { look = { back = back } } })
        DUI:Set("general", "glow", "soft")
        stub.RunTimers()
        local skin = stub.actionbars.Skin
        for _, set in ipairs({ "top", "left", "right", "bottom" }) do
            for i = 1, 8 do
                local what = set .. " " .. i .. ", bar backgrounds " .. tostring(back)
                local parts = skin.GetParts(copy(set, i))
                if i < PB().ROUND_FROM then
                    T.truthy(DUI.ShellGlow.Of(parts.back), what .. ": the square's glow")
                else
                    T.eq(parts.shape, "circle", what)
                    T.truthy(parts.glowSpec, what .. ": the round one's glow")
                    T.truthy(parts.shapeShadow:IsShown(), what)
                end
            end
        end
        done()
    end
end)

T.test("padbars: a controller bar setting leaves the other bars' buttons alone", function()
    local DUI = setup()
    local skin, n = stub.actionbars.Skin, 0
    local real = skin.Apply
    skin.Apply = function(...) n = n + 1; return real(...) end
    setOpt(DUI, "left", "restSize", 60)
    stub.RunTimers()
    T.eq(n, 0, "nothing dressed again for a set's size")
    DUI:Set("ActionBars", "look.border", 2)
    stub.RunTimers()
    T.truthy(n >= 32, "the button look reaches the controller bars: " .. n)
    skin.Apply = real
    done()
end)

-- A tooltip that keeps what it was told to show, as the game's does.
local function withTip(fn)
    local keep, keepAnchor, keepCVar = _G.GameTooltip, _G.GameTooltip_SetDefaultAnchor, _G.GetCVar
    local tip = CreateFrame("GameTooltip", nil, UIParent)
    tip:Hide()
    local function own(_, owner, anchor) tip.owner, tip.anchor, tip.shows = owner, anchor, nil; tip:Hide() end
    tip.SetOwner = own
    tip.GetOwner = function() return tip.owner end
    tip.SetAction = function(_, slot)
        if not HasAction(slot) then return false end
        tip.shows = "action:" .. slot
        tip:Show()
        return true
    end
    tip.SetSpellByID = function(_, id) tip.shows = "spell:" .. id; tip:Show() end
    _G.GameTooltip = tip
    _G.GameTooltip_SetDefaultAnchor = function(_, owner) own(nil, owner, "default") end
    local uber = "1"
    _G.GetCVar = function(k) if k == "UberTooltips" then return uber end return keepCVar and keepCVar(k) end
    local ok, err = pcall(fn, tip, function(v) uber = v end)
    _G.GameTooltip, _G.GameTooltip_SetDefaultAnchor, _G.GetCVar = keep, keepAnchor, keepCVar
    if not ok then error(err, 0) end
end

T.test("padbars: hovering a button shows its spell's tooltip, and clicks still go to the game", function()
    setup()
    withTip(function(tip, uber)
        local f = copy("left", 1)
        T.truthy(f:IsMouseMotionEnabled(), "the mouse is noticed")
        T.falsy(f:IsMouseClickEnabled(), "a click goes through to the game's button")
        local slot = f:GetAttribute("action")
        stub.MouseEnter(f)
        T.eq(tip.shows, "action:" .. slot)
        T.eq(tip.anchor, "default")
        T.eq(tip.owner, f)
        -- The game's tooltip asks its owner again while it's up (a cooldown running down).
        tip.shows = nil
        f:UpdateTooltip()
        T.eq(tip.shows, "action:" .. slot, "kept up to date")
        stub.MouseLeave(f)
        T.falsy(tip:IsShown(), "gone with the mouse")
        uber("0")
        stub.MouseEnter(f)
        T.eq(tip.anchor, "ANCHOR_RIGHT", "the game's short tooltips setting")
        stub.MouseLeave(f)
        T.deq(stub.errors, {})
    end)
    done()
end)

-- Mouse clicks and drags (PadClicks.lua). fn(world): what the game's buttons got.
local function withMouse(fn)
    local old = { _G.SLASH_CLICK1, nil, _G.PickupAction, _G.PlaceAction, _G.GetCursorInfo, _G.Settings }
    local w = { clicks = {}, picked = {}, placed = {} }
    _G.PickupAction = function(slot)
        T.truthy((stub.inSecure or 0) > 0, "the pick-up runs secure")
        w.picked[#w.picked + 1] = slot
    end
    _G.Settings = { GetValue = function(k) return k == "lockActionBars" and w.locked == true end }
    local ok, err = pcall(fn, w)
    _G.SLASH_CLICK1, _G.SlashCmdList.CLICK, _G.PickupAction, _G.PlaceAction, _G.GetCursorInfo, _G.Settings = unpack(old, 1, 6)
    if not ok then error(err, 0) end
end
-- The fake game doesn't work out where a frame lands, so each set is told.
local CENTERS = { top = { 960, 200 }, left = { 760, 140 }, right = { 1160, 140 }, bottom = { 960, 80 } }
local function mouseSetup(w)
    local DUI, main = setup()
    -- Loading the addon starts a new list of slash commands and an empty mouse.
    if w then
        _G.GetCursorInfo = function() return w.cursor end
        _G.PlaceAction = function(slot) w.placed[#w.placed + 1] = slot end
    end
    _G.SLASH_CLICK1 = "/click"
    _G.SlashCmdList.CLICK = function(msg)
        T.truthy((stub.inSecure or 0) > 0, "the click runs secure")
        if w then w.clicks[#w.clicks + 1] = msg end
    end
    for set, at in pairs(CENTERS) do PB().Set(set).__center = at end
    PB().Refresh()
    return DUI, main
end
local function clicker(set, i) return stub.actionbars.PadClicks.Button(set, i) end

T.test("padbars: a mouse click on a button presses the game's button it stands for, in a fight too", function()
    withMouse(function(w)
        local _, main = mouseSetup(w)
        stub.SecureClick(clicker("left", 3), "LeftButton")
        T.deq(w.clicks, { "PadFakeLeftButton3 LeftButton 1", "PadFakeLeftButton3 LeftButton 0" })
        w.clicks = {}
        stub.EnterCombat()
        stub.SecureClick(clicker("right", 6), "RightButton")
        T.deq(w.clicks, { "PadFakeRightButton6 RightButton 1", "PadFakeRightButton6 RightButton 0" })
        -- Another bar takes the top set's place mid-fight: the click goes to it.
        w.clicks = {}
        Fake.Override(main, "hostileTargetingBar", true)
        stub.SecureClick(clicker("top", 7))
        T.deq(w.clicks, { "PadFakeHostileButton7 LeftButton 1", "PadFakeHostileButton7 LeftButton 0" })
        T.deq(stub.errors, {})
        done()
    end)
end)

T.test("padbars: turning the Tight layout on lays the click spots again once the sets have glided there", function()
    withMouse(function()
        local DUI = mouseSetup()
        stub.RunTimers()
        local later, saved = {}, C_Timer.After
        C_Timer.After = function(d, fn)
            if d == PB().GLIDE then later[#later + 1] = fn end
            return saved(d, fn)
        end
        DUI:Set("ActionBars", "padBars.tight", true)
        C_Timer.After = saved
        T.truthy(#later > 0, "a refresh waits for the glide")
        -- The sets arrive at their new spots.
        local moved = { top = { 960, 120 }, left = { 860, 120 }, right = { 1060, 120 }, bottom = { 960, 60 } }
        for set, at in pairs(moved) do PB().Set(set).__center = at end
        stub.RunTimers()
        for set, at in pairs(moved) do
            local k = PB().Set(set):GetEffectiveScale() / UIParent:GetEffectiveScale()
            local gx, gy = PB().Goal(set, 1, "top")
            local _, _, _, x, y = clicker(set, 1):GetPoint(1)
            T.near(x, (at[1] + gx) * k, 0.01, set); T.near(y, (at[2] + gy) * k, 0.01, set)
        end
        T.deq(stub.errors, {})
        done()
    end)
end)

T.test("padbars: the click spots lie where the pictures rest, and follow a set that is moved", function()
    withMouse(function()
        local DUI = mouseSetup()
        local function check(set, i, on)
            local k = PB().Set(set):GetEffectiveScale() / UIParent:GetEffectiveScale()
            local cx, cy = PB().Set(set):GetCenter()
            local gx, gy, size = PB().Goal(set, i)
            local point, rel, relPoint, x, y = clicker(set, i):GetPoint(1)
            T.eq(point, "CENTER"); T.eq(rel, UIParent); T.eq(relPoint, "BOTTOMLEFT")
            T.near(x, (cx + gx) * k, 0.01, on); T.near(y, (cy + gy) * k, 0.01, on)
            T.near(clicker(set, i):GetWidth(), size * k, 0.01, on)
        end
        check("top", 2, "top"); check("left", 5, "left")
        local before = select(4, clicker("left", 5):GetPoint(1))
        PB().Set("left").__center = { 300, 500 }
        DUI.Movers.Apply(PB().MOVERS.left)
        stub.RunTimers()
        T.truthy(select(4, clicker("left", 5):GetPoint(1)) ~= before, "it moved")
        check("left", 5, "after the move")
        done()
    end)
end)

T.test("padbars: spells drag on and off the controller bars, and locked bars need the pick-up key", function()
    withMouse(function(w)
        local DUI = mouseSetup(w)
        local b = clicker("left", 1)
        b:GetScript("OnReceiveDrag")(b)
        T.deq(w.picked, { 185 }, "dropped on its slot")
        b:GetScript("OnDragStart")(b, "LeftButton")
        T.deq(w.picked, { 185, 185 }, "picked up from its slot")
        w.locked, w.picked = true, {}
        stub.FireEvent("CVAR_UPDATE", "lockActionBars", "1")
        stub.RunTimers()
        b:GetScript("OnDragStart")(b, "LeftButton")
        T.deq(w.picked, {}, "locked")
        b:GetScript("OnReceiveDrag")(b)
        T.deq(w.picked, { 185 }, "a drop still lands on locked bars")
        -- A click with a spell on the mouse puts it down, it doesn't cast.
        w.cursor = "spell"
        stub.SecureClick(b)
        T.deq(w.clicks, {}); T.deq(w.placed, { 185 })
        w.cursor = nil
        stub.SecureClick(b)
        T.eq(#w.clicks, 2, "and the next click casts again")
        done()
    end)
end)

T.test("padbars: a set that doesn't show takes no clicks, nor do the bars switched off", function()
    withMouse(function()
        local DUI = mouseSetup()
        T.truthy(clicker("right", 1):IsVisible())
        DUI:Set("ActionBars", "padBars.sets.right.visible", "hidden")
        stub.RunTimers()
        T.falsy(clicker("right", 1):IsVisible())
        T.truthy(clicker("left", 1):IsVisible())
        DUI:Set("ActionBars", "padBars.enabled", false)
        stub.RunTimers()
        T.falsy(clicker("left", 1):IsVisible())
        done()
    end)
end)

T.test("padbars: the mouse over a click spot lights its picture, shows its tooltip and shades it while down", function()
    withMouse(function()
        mouseSetup()
        withTip(function(tip)
            local b, f = clicker("left", 1), copy("left", 1)
            stub.MouseEnter(b)
            T.eq(tip.shows, "action:185"); T.eq(tip.owner, f)
            b:GetScript("OnMouseDown")(b, "LeftButton")
            look()
            T.eq(stub.actionbars.Skin.GetParts(f).keyDown, true)
            b:GetScript("OnMouseUp")(b, "LeftButton")
            T.eq(stub.actionbars.Skin.GetParts(f).keyDown, false)
            stub.MouseLeave(b)
            T.falsy(tip:IsShown())
        end)
        done()
    end)
end)

T.test("padbars: in a fight the hovered button's tooltip follows its slot as the bars change under the mouse", function()
    setup()
    withTip(function(tip)
        stub.EnterCombat()
        local f = copy("left", 1)
        local b = f.game
        local first, other = f:GetAttribute("action"), copy("right", 1):GetAttribute("action")
        stub.MouseEnter(f)
        T.eq(tip.shows, "action:" .. first)
        -- An empty page, then one with a spell: the tooltip goes and comes back.
        local real = b.GetID
        b.GetID = function() return 0 end
        PB().Sync()
        T.falsy(tip:IsShown(), "nothing on the button, no tooltip")
        b.GetID = function() return other end
        PB().Sync()
        T.eq(tip.shows, "action:" .. other, "the spell that took its place")
        -- The same button, its slot emptied and then filled.
        local has = _G.HasAction
        _G.HasAction = function(slot) if slot == other then return false end return has(slot) end
        f:UpdateTooltip()
        T.falsy(tip:IsShown(), "its spell taken off")
        _G.HasAction = has
        PB().Sync()
        T.eq(tip.shows, "action:" .. other, "and put back")
        b.GetID = real
        stub.MouseLeave(f)
        tip.shows = nil
        PB().Sync()
        T.isnil(tip.shows, "no tooltip once the mouse has left")
        stub.LeaveCombat()
        T.deq(stub.errors, {})
    end)
    done()
end)

T.test("padbars: a flyout with one spell shows that spell, as the game's button does", function()
    setup()
    withTip(function(tip)
        local f = copy("left", 1)
        f.game.isFlyoutAction, f.game.spellID = true, 1234
        stub.MouseEnter(f)
        T.eq(tip.shows, "spell:1234")
        stub.MouseLeave(f)
        f.game.isFlyoutAction, f.game.spellID = nil, nil
    end)
    done()
end)

T.test("padbars: the game's unseen buttons show no tooltip over empty space, and do again once they're back", function()
    local DUI = setup()
    withTip(function(tip)
        local b = copy("left", 1).game
        stub.MouseEnter(b)
        T.eq(tip:GetAlpha(), 0, "hidden")
        stub.MouseLeave(b)
        T.eq(tip:GetAlpha(), 1, "the next tooltip is seen")
        DUI:Set("ActionBars", "padBars.enabled", false)
        stub.RunTimers()
        stub.MouseEnter(b)
        T.eq(tip:GetAlpha(), 1, "the game's own bars keep theirs")
        stub.MouseLeave(b)
    end)
    done()
end)

T.test("padbars: Button tooltips set to Never holds for the controller bars too", function()
    local DUI = setup()
    DUI:Set("ActionBars", "look.tooltips", "never")
    stub.RunTimers()
    withTip(function(tip)
        local f = copy("left", 5)
        stub.MouseEnter(f)
        T.eq(tip:GetAlpha(), 0)
        stub.MouseLeave(f)
        T.eq(tip:GetAlpha(), 1)
    end)
    done()
end)

-- Tight layout (padBars.tight): the left, top and right sets in one row, the
-- bottom set under the top one, one switch instead of moving each set by hand.
local function setMiddle(set)
    -- Each set's middle from the group's middle, with no game bars to go by:
    -- a 202 tall group, its bottom edge 70 up.
    local x, y = spot(PB().Set(set))
    return x, y - (70 + 101 - UIParent:GetHeight() / 2)
end

T.test("padbars: Tight layout is off by default and the sets sit as the game's", function()
    local DUI = setup()
    T.falsy(DUI:Get("ActionBars", "padBars.tight"))
    T.falsy(PB().Tight())
    local x, y = setMiddle("left")
    T.near(x, -195, 0.01); T.near(y, 0, 0.01)
    x, y = setMiddle("top")
    T.near(x, 0, 0.01); T.near(y, 58, 0.01)
    T.isnil(PB().TightBox())
    done()
end)

T.test("padbars: Tight layout puts LT, top and RT in one row and LT+RT under the top set, each clear of the next held", function()
    local DUI, main = setup()
    DUI:Set("ActionBars", "padBars.tight", true)
    stub.RunTimers()
    -- A set held (125%) reaches 139 to the side and 43 up and down, at rest 108 and 33.
    -- Only one set is held at a time, so two neighbors are a held one and one at rest apart.
    local x, y = setMiddle("bottom")
    T.near(x, 0, 0.01); T.near(y, -101 + 43, 0.01, "the group's bottom edge stays the game's")
    local tx, ty = setMiddle("top")
    T.near(tx, 0, 0.01); -- Held, a row set's button prompts hang 5 under it (14 / 2 - 2).
    T.near(ty, -58 + 33 + 43 + 5 + 6, 0.01, "the row clears the bottom set and its own prompts by the gap")
    local lx, ly = setMiddle("left")
    local rx, ry = setMiddle("right")
    T.near(ly, ty, 0.01); T.near(ry, ty, 0.01, "one row")
    T.near(lx, -(139 + 108 + 6), 0.01); T.near(rx, 139 + 108 + 6, 0.01)
    -- Held, every set's buttons stay off its neighbors'.
    for _, hold in ipairs({ { true, false }, { false, true }, { true, true }, { false, false } }) do
        Fake.Hold(main, hold[1], hold[2]); look(); settle()
        local boxes = {}
        for _, set in ipairs(PB().SETS) do
            local sx, sy = setMiddle(set)
            local l, r, b, t = math.huge, -math.huge, math.huge, -math.huge
            for i = 1, 8 do
                local f = copy(set, i)
                local _, _, _, fx, fy = f:GetPoint(1)
                local h = f:GetWidth() / 2
                l, r = math.min(l, sx + fx - h), math.max(r, sx + fx + h)
                b, t = math.min(b, sy + fy - h), math.max(t, sy + fy + h)
            end
            boxes[set] = { l, r, b, t }
        end
        for i, a in ipairs(PB().SETS) do
            for j = i + 1, #PB().SETS do
                local p, q = boxes[a], boxes[PB().SETS[j]]
                local apart = p[2] <= q[1] or q[2] <= p[1] or p[4] <= q[3] or q[4] <= p[3]
                T.truthy(apart, a .. " and " .. PB().SETS[j] .. " overlap")
            end
        end
    end
    -- Both triggers' label goes under its set, clear of the top set over it.
    local _, rel, _, _, hy = PB().Hint("bottom"):GetPoint(1)
    T.eq(rel, PB().Set("bottom"))
    T.truthy(hy < -43, "under the bottom set")
    local _, _, _, _, ly2 = PB().Hint("left"):GetPoint(1)
    T.near(ly2, PB().HINT.y, 0.01, "the others stay over theirs")
    -- Off again: back where the game's are.
    DUI:Set("ActionBars", "padBars.tight", false)
    stub.RunTimers()
    lx, ly = setMiddle("left")
    T.near(lx, -195, 0.01); T.near(ly, 0, 0.01)
    local _, _, _, _, hy2 = PB().Hint("bottom"):GetPoint(1)
    T.near(hy2, PB().HINT.y, 0.01)
    done()
end)

T.test("padbars: in the Tight layout a set's own size and spacing move its neighbors, a Hidden set takes no room", function()
    local DUI = setup()
    DUI:Set("ActionBars", "padBars.tight", true)
    stub.RunTimers()
    local before = setMiddle("left")
    setOpt(DUI, "top", "heldSize", 200)
    -- Held at 200%: the D-pad's far button at -119 * 1.6 = -190.4, 64 across.
    local lx = setMiddle("left")
    T.near(lx, -(190.4 + 32 + 108 + 6), 0.01)
    T.truthy(lx < before, "moved out")
    setOpt(DUI, "top", "heldSize", 125)
    setOpt(DUI, "left", "shape", "row")
    lx = setMiddle("left")
    -- A held row: 4 at 40 and 4 at 38 with 7 gaps of 6, 354 across, next to the top set at rest.
    T.near(lx, -(108 + 177 + 6), 0.01)
    setOpt(DUI, "bottom", "visible", "hidden")
    local _, ty = setMiddle("top")
    -- Only the class buttons' row is left under it (half of one, the game's size).
    local half = PB().ClassSize() / 2
    T.near(half, 22.5, 0.01, "measured from the game's button")
    T.near(ty, -101 + half + 43 + 5 + 6, 0.01, "only the class buttons under the row")
    done()
end)

T.test("padbars: a set moved by hand stays put in the Tight layout, Reset brings it in", function()
    local DUI = setup()
    DUI.Movers.MoveTo(PB().MOVERS.left, -500, 100)
    DUI:Set("ActionBars", "padBars.tight", true)
    stub.RunTimers()
    local x, y = spot(PB().Set("left"))
    T.near(x, -500, 0.5); T.near(y, 100, 0.5)
    DUI.Movers.Reset(PB().MOVERS.left)
    local lx = setMiddle("left")
    T.near(lx, -(139 + 108 + 6), 0.01)
    done()
end)

T.test("padbars: what starts above the controller bars clears the Tight layout's box instead of the game's", function()
    local DUI, main = setup()
    local w = UIParent:GetWidth()
    function main:GetLeft() return w / 2 - 328 end
    function main:GetRight() return w / 2 + 328 end
    function main:GetBottom() return 70 end
    function main:GetTop() return 272 end
    main:Show()
    local game = DUI.Movers.PadBars()
    T.truthy(game, "the game's box")
    T.near(game.t - game.b, 202, 0.01)
    DUI:Set("ActionBars", "padBars.tight", true)
    stub.RunTimers()
    local box = DUI.Movers.PadBars()
    local l, r, b, t = PB().TightBox()
    local mx, my = (game.l + game.r) / 2, (game.b + game.t) / 2
    T.near(box.l, mx + l, 0.01); T.near(box.r, mx + r, 0.01)
    T.near(box.b, game.b, 0.01, "same bottom edge")
    -- The row's top: 29 + 43, where the game's top set reaches 101.
    T.near(t, 29 + 43, 0.01)
    T.near(box.t, my + t, 0.01)
    T.truthy(box.t < game.t, "lower than the game's bars, so what sits above starts lower")
    -- The bars off, the game's box again.
    DUI:Set("ActionBars", "padBars.enabled", false)
    stub.RunTimers()
    local back = DUI.Movers.PadBars()
    T.near(back.t, game.t, 0.01)
    done()
end)


T.test("padbars: Bars height and sideways move the whole group (sets, class buttons, the lift's box); by default nothing moves", function()
    local DUI, main = setup()
    local w = UIParent:GetWidth()
    function main:GetLeft() return w / 2 - 328 end
    function main:GetRight() return w / 2 + 328 end
    function main:GetBottom() return 70 end
    function main:GetTop() return 272 end
    main:Show()
    T.deq({ PB().Shift() }, { 0, 0 }, "where the game puts its bars by default: an update moves no one's screen")
    local unit = _G.GamepadMainActionBarFrame.PageUnit
    local lb, lh = unit.LeftClassAction, unit.LeftInputPrompt
    local lp = { lb:GetPoint(1) }
    T.deq({ lp[4], lp[5] }, { 30, -4 }, "the class buttons where the game has them")
    local tx, ty = setMiddle("top")
    DUI:Set("ActionBars", "padBars.groupY", -24)
    stub.RunTimers()
    local _, ly0 = setMiddle("top")
    T.near(ly0, ty - 24, 0.01, "24 px lower")
    ty = ly0
    lp = { lb:GetPoint(1) }
    T.near(lp[5], -4 - 24, 0.01, "the class button lower too")
    local hint = { lh:GetPoint(1) }
    T.eq(hint[2], lb, "its hint still hangs off it"); T.near(hint[5], -6, 0.01, "not moved twice")
    local box = DUI.Movers.PadBars()
    T.near(box.b, 70 - UIParent:GetHeight() / 2 - 24, 0.01, "what starts above the bars starts lower too")
    -- Moved further: everything follows.
    DUI.Movers.MoveTo(PB().MOVERS.left, -500, 100)     -- a set placed by hand stays
    DUI:Set("ActionBars", "padBars.groupY", -60)
    DUI:Set("ActionBars", "padBars.groupX", 20)
    stub.RunTimers()
    local x, y = setMiddle("top")
    T.near(x, tx + 20, 0.01); T.near(y, ty - 36, 0.01)
    lp = { lb:GetPoint(1) }
    T.near(lp[4], 30 + 20, 0.01); T.near(lp[5], -4 - 60, 0.01)
    T.near(DUI.Movers.PadBars().b, 70 - UIParent:GetHeight() / 2 - 60, 0.01)
    local lx, ly = spot(PB().Set("left"))
    T.near(lx, -500, 0.5); T.near(ly, 100, 0.5)
    -- Back to the game's spot: the class buttons are the game's again.
    DUI:Set("ActionBars", "padBars.groupY", 0)
    DUI:Set("ActionBars", "padBars.groupX", 0)
    stub.RunTimers()
    lp = { lb:GetPoint(1) }
    T.deq({ lp[4], lp[5] }, { 30, -4 })
    T.isnil(PB().TightBox())
    T.near(DUI.Movers.PadBars().b, 70 - UIParent:GetHeight() / 2, 0.01)
    done()
end)

-- A frame's first point is the one it had (frames compared as themselves).
local function samePoint(f, was, msg)
    local now = { f:GetPoint(1) }
    for i = 1, 5 do T.eq(now[i], was[i], msg) end
end

T.test("padbars: in the Tight layout the class buttons sit beside both triggers' set with their hints under them, and go back", function()
    local DUI = setup()
    local unit = _G.GamepadMainActionBarFrame.PageUnit
    local lb, rb = unit.LeftClassAction, unit.RightClassAction
    local lh, rh = unit.LeftInputPrompt, unit.RightInputPrompt
    -- Where a piece is: its middle's offset from the screen's middle.
    local function at(f)
        local point, rel, relPoint, x, y = f:GetPoint(1)
        if rel ~= UIParent then              -- a hint, hung under its button
            local bx, by = at(rel)
            return bx + x, by + y
        end
        T.eq(point, "CENTER")
        if relPoint == "BOTTOM" then y = y - UIParent:GetHeight() / 2 end
        return x, y
    end
    local function points(f) return { f:GetPoint(1) } end
    local lp0, hp0 = points(lb), points(lh)
    DUI:Set("ActionBars", "padBars.tight", true)
    stub.RunTimers()
    local bx, by = spot(PB().Set("bottom"))
    local w = 139                       -- both triggers' set held reaches 139 to the side
    local off = w + 6 + PB().ClassSize() / 2
    local x, y = at(lb)
    T.near(x, bx - off, 0.01); T.near(y, by, 0.01)
    x, y = at(rb)
    T.near(x, bx + off, 0.01); T.near(y, by, 0.01)
    x, y = at(lh)
    T.near(x, bx - off, 0.01); T.near(y, by - 30, 0.01, "LB+LT under its button")
    x, y = at(rh)
    T.near(x, bx + off, 0.01); T.near(y, by - 30, 0.01)
    -- Clear of the row above and of the left trigger's set.
    local _, lsy = spot(PB().Set("left"))
    T.truthy(by + PB().ClassSize() / 2 < lsy - 43, "under the row")
    -- In the lift's box too.
    local l, r, b = PB().TightBox()
    T.truthy(l <= -(off + PB().ClassSize() / 2) + 0.01 and r >= off + PB().ClassSize() / 2 - 0.01)
    -- A bigger set pushes them out.
    setOpt(DUI, "bottom", "heldSize", 200)
    stub.RunTimers()
    bx = spot(PB().Set("bottom"))
    x = at(rb)
    T.near(x, bx + 190.4 + 32 + 6 + PB().ClassSize() / 2, 0.01, "out with the set")
    -- Off puts them back exactly.
    DUI:Set("ActionBars", "padBars.tight", false)
    stub.RunTimers()
    samePoint(lb, lp0, "the button back on the game's points")
    samePoint(lh, hp0, "its hint too")
    T.eq(lb:GetNumPoints(), 1)
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)

T.test("padbars: in a fight the class buttons wait for its end, and the bars off puts them back", function()
    local DUI = setup()
    local unit = _G.GamepadMainActionBarFrame.PageUnit
    local lb = unit.LeftClassAction
    local p0 = { lb:GetPoint(1) }
    stub.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    DUI:Set("ActionBars", "padBars.tight", true)
    stub.RunTimers()
    samePoint(lb, p0, "not moved in a fight")
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    stub.RunTimers()
    local _, rel = lb:GetPoint(1)
    T.eq(rel, UIParent, "moved once the fight ended")
    DUI:Set("ActionBars", "padBars.enabled", false)
    stub.RunTimers()
    samePoint(lb, p0, "back with Daylight UI's bars off")
    done()
end)

T.test("padbars: in the Tight layout the row keeps clear of its button prompts only while they show and hang down", function()
    local DUI = setup()
    DUI:Set("ActionBars", "padBars.tight", true)
    stub.RunTimers()
    local _, ty = setMiddle("top")
    T.near(ty, -58 + 33 + 43 + 5 + 6, 0.01, "the prompts under the held row")
    for _, set in ipairs({ "top", "left", "right" }) do setOpt(DUI, set, "glyphs", "none") end
    stub.RunTimers()
    _, ty = setMiddle("top")
    T.near(ty, -58 + 33 + 43 + 6, 0.01, "no prompts, no room for them")
    for _, set in ipairs({ "top", "left", "right" }) do
        setOpt(DUI, set, "glyphs", "all"); setOpt(DUI, set, "glyphCorner", "TOPRIGHT")
    end
    stub.RunTimers()
    _, ty = setMiddle("top")
    T.near(ty, -58 + 33 + 43 + 6, 0.01, "prompts on top hang away from the bottom set")
    setOpt(DUI, "top", "glyphSize", 24)
    setOpt(DUI, "top", "glyphCorner", "BOTTOMLEFT")
    stub.RunTimers()
    _, ty = setMiddle("top")
    T.near(ty, -58 + 33 + 43 + 10 + 6, 0.01, "bigger prompts under the row, shown always")
    done()
end)

T.test("padbars: turning the Tight layout on or off glides the shown sets to their new spots", function()
    local DUI = setup()
    local M = DaylightUI.Motion
    local glides, real = {}, M.Glide
    M.Glide = function(f, dx, dy, dur) glides[#glides + 1] = { f = f, dx = dx, dy = dy }; return real(f, dx, dy, dur) end
    local before = {}
    for _, set in ipairs(PB().SETS) do before[set] = { PB().Set(set):GetPoint(1) } end
    DUI:Set("ActionBars", "padBars.tight", true)
    stub.RunTimers()
    M.Glide = real
    T.truthy(#glides > 0, "it glided")
    for _, g in ipairs(glides) do
        local set
        for _, s in ipairs(PB().SETS) do if PB().Set(s) == g.f then set = s end end
        T.truthy(set, "a set glided")
        local _, _, _, x, y = g.f:GetPoint(1)
        T.near(x + g.dx, before[set][4], 0.01, set .. " starts where it stood")
        T.near(y + g.dy, before[set][5], 0.01)
    end
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)

-- Button shapes (padShape): one shape for every button on the controller bars,
-- or Mixed, the game's round face buttons and square D-pad sides.
local function shapes()
    local skin, out = stub.actionbars.Skin, {}
    for _, set in ipairs(PB().SETS) do
        for i = 1, 8 do out[#out + 1] = skin.GetParts(copy(set, i)).shape or "square" end
    end
    return out
end

T.test("padbars: Button shapes is Mixed by default: round face buttons, square D-pad sides", function()
    local DUI = setup()
    T.eq(DUI:Get("ActionBars", "padShape"), "mixed")
    local s = shapes()
    for n, shape in ipairs(s) do
        local i = (n - 1) % 8 + 1
        T.eq(shape, i >= PB().ROUND_FROM and "circle" or "square", "button " .. n)
    end
    done()
end)

T.test("padbars: Button shapes gives every button on the bars one shape, live, and Mixed brings the game's back", function()
    local DUI = setup()
    for _, pick in ipairs({ "square", "circle", "diamond", "hexagon", "octagon", "shield" }) do
        DUI:Set("ActionBars", "padShape", pick)
        stub.RunTimers()
        for n, shape in ipairs(shapes()) do T.eq(shape, pick, pick .. " button " .. n) end
    end
    DUI:Set("ActionBars", "padShape", "mixed")
    stub.RunTimers()
    local s = shapes()
    T.eq(s[1], "square"); T.eq(s[5], "circle")
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)

T.test("padbars: with one shape for all, the face buttons take the D-pad's size and spacing; Mixed keeps the game's", function()
    local DUI = setup()
    local function half(set, on)
        local as = on and set or (set == "top" and "left" or "top")
        local out = {}
        for i = 1, 8 do out[i] = { PB().Goal(set, i, as) } end
        return out
    end
    local mixed = half("top", false)
    T.truthy(mixed[5][3] < mixed[1][3], "Mixed: face buttons smaller, like the game's")
    DUI:Set("ActionBars", "padShape", "hexagon")
    stub.RunTimers()
    for _, on in ipairs({ false, true }) do
        local g = half("top", on)
        for i = 5, 8 do
            local m = PB().MIRROR[i]
            T.near(g[i][3], g[m][3], 0.01, "size of " .. i)
            T.near(g[i][1], -g[m][1], 0.01, "side spot of " .. i)
            T.near(g[i][2], g[m][2], 0.01, "height of " .. i)
        end
    end
    -- The copies on screen are laid out again for it.
    local f = copy("top", 5)
    T.near(f:GetWidth(), copy("top", 1):GetWidth(), 0.5, "the face copy grows to the D-pad's size")
    DUI:Set("ActionBars", "padShape", "mixed")
    stub.RunTimers()
    T.truthy(copy("top", 5):GetWidth() < copy("top", 1):GetWidth() - 1, "Mixed brings the game's size back")
    T.deq(stub.errors, {})
    done()
end)

T.test("padbars: Mixed follows the shape picked for all bars; Button shapes leaves the other bars alone", function()
    local DUI = setup({ ab = { look = { shape = "hexagon" } } })
    for _, shape in ipairs(shapes()) do T.eq(shape, "hexagon", "Mixed takes the bars' shape") end
    DUI:Set("ActionBars", "padShape", "diamond")
    stub.RunTimers()
    T.eq(stub.actionbars.Skin.LookFor(nil).shape, "hexagon", "the other bars keep theirs")
    T.eq(DUI:Get("ActionBars", "look.shape"), "hexagon")
    done()
end)

T.test("padbars: one shape for all widens a Row set, and the Tight layout makes room for it", function()
    local DUI = setup()
    DUI:Set("ActionBars", "padBars.tight", true)
    setOpt(DUI, "left", "shape", "row")
    stub.RunTimers()
    -- Held: 4 at 40 and 4 at 38 with 7 gaps of 6, 354 across.
    T.near(setMiddle("left"), -(108 + 177 + 6), 0.01)
    DUI:Set("ActionBars", "padShape", "square")
    stub.RunTimers()
    -- All at 40: 362 across.
    T.near(setMiddle("left"), -(108 + 181 + 6), 0.01)
    T.deq(stub.errors, {})
    done()
end)
