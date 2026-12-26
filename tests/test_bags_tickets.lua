local stub = require("stub")

-- Clean Up with kept slots (Keep.lua) plans every move itself, so it has to
-- follow the "Clean up toward the end" switch the way the game's sort is told
-- to. The switch is Daylight UI's own setting (sortToEnd): the game's
-- C_Container.GetSortBagsRightToLeft didn't hold what was written in game.

-- Two plain bags of 6, the first three slots kept, the rest scattered.
local function world(toEnd, gameFlag)
    local ns = stub.bags
    local items = { [0] = {}, [1] = {} }
    local function item(id, name) return { itemID = id, hyperlink = "|Hitem:" .. id .. "|h", itemName = name, stackCount = 1, quality = 1 } end
    items[0][1], items[0][2], items[0][3] = item(11, "Hearthstone"), item(12, "Mount"), item(13, "Pick")
    items[0][6] = item(20, "Apple")
    items[1][2] = item(21, "Banana")
    items[1][6] = item(22, "Cherry")
    local slots = {}
    for _, bag in ipairs({ 0, 1 }) do
        for slot = 1, 6 do
            slots[#slots + 1] = { bag = bag, section = "bags", button = { GetID = function() return slot end } }
        end
    end
    local window = { set = { Slots = function() return slots end } }
    local Items = ns.Items
    local infoAt, freeAt = Items.InfoAt, Items.FreeAt
    Items.InfoAt = function(bag, slot) return items[bag] and items[bag][slot] end
    Items.FreeAt = function() return 0, 0 end
    _G.C_Container = _G.C_Container or {}
    local get = C_Container.GetSortBagsRightToLeft
    C_Container.GetSortBagsRightToLeft = gameFlag ~= nil and function() return gameFlag end or nil
    DaylightUI:Set("Bags", "sortToEnd", toEnd == true)
    DaylightUI.DB.Character().keepSlots = { ["0:1"] = 11, ["0:2"] = 12, ["0:3"] = 13 }
    -- Rounds of moves, as Keep's own step makes them, until nothing is left to move.
    for _ = 1, 20 do
        local moves = ns.Keep.Moves(window)
        if #moves == 0 then break end
        for _, m in ipairs(moves) do
            local a, b = m.from, m.to
            items[a.bag][a.slot], items[b.bag][b.slot] = items[b.bag][b.slot], items[a.bag][a.slot]
        end
    end
    Items.InfoAt, Items.FreeAt = infoAt, freeAt
    C_Container.GetSortBagsRightToLeft = get
    DaylightUI.DB.Character().keepSlots = {}
    return items
end

local function name(items, bag, slot) return items[bag][slot] and items[bag][slot].itemName end

T.test("bags: kept-slot Clean Up with the switch off fills right after the kept slots", function()
    stub.Load({ bags = true })
    local items = world(false, true)
    T.eq(name(items, 0, 1), "Hearthstone", "kept slots stay")
    T.eq(name(items, 0, 3), "Pick")
    T.eq(name(items, 0, 4), "Apple", "the rest starts in the first free slot")
    T.eq(name(items, 0, 5), "Banana")
    T.eq(name(items, 0, 6), "Cherry")
    T.isnil(items[1][6], "nothing left at the end of the last bag")
end)

T.test("bags: kept-slot Clean Up packs toward the end with the switch on, whatever the game's flag says", function()
    stub.Load({ bags = true })
    local items = world(true, true)
    T.eq(name(items, 0, 1), "Hearthstone", "kept slots stay")
    T.eq(name(items, 1, 6), "Apple", "the first item in the very last slot")
    T.eq(name(items, 1, 5), "Banana")
    T.isnil(items[0][4], "the front left empty")
end)

T.test("bags: kept-slot Clean Up fills from the front with the switch off, whatever the game's flag says", function()
    stub.Load({ bags = true })
    local items = world(false, false)
    T.eq(name(items, 0, 4), "Apple")
    T.isnil(items[1][6])
end)

-- Ticket (2.4.0): "First click on the radio button, the settings above flash.
-- 2nd click the slider moves and CUTTE is enabled. 3rd click - Clean Up in bags:
-- it doesn't work. 4th I drag my bags window and release -> CUTTE slider turns
-- itself off." The switch read the game's C_Container.GetSortBagsRightToLeft back
-- as its state, and in game that flag didn't hold what was written. Worst case
-- here: the game keeps answering its default whatever is written.
local function cleanupRow()
    for _, group in ipairs(DaylightUI.Options.GetPage("Bags.bags").groups) do
        for _, it in ipairs(group.items or {}) do
            if it.label == "Clean up toward the end" then return it end
        end
    end
end

local function stubbornGame()
    _G.C_Container = _G.C_Container or {}
    local game = { writes = {} }
    C_Container.GetSortBagsRightToLeft = function() return true end
    C_Container.SetSortBagsRightToLeft = function(v) game.writes[#game.writes + 1] = v end
    return game
end

T.test("bags: Clean up toward the end turns on with one click, even when the game's flag doesn't hold", function()
    stub.Load({ bags = true })
    stubbornGame()
    -- Loading without the bag world's fake C_Container errors once; count only what follows.
    local errs = #stub.errors
    local O = DaylightUI.Options
    local page, item = O.GetPage("Bags.bags"), cleanupRow()
    T.truthy(item, "the switch is on the Bags page")
    local row = CreateFrame("Frame", nil, UIParent)
    DaylightUI.Widgets.toggle(row, page, item)
    T.falsy(O.Get(page, item), "off to start")
    row.control:GetScript("OnClick")(row.control)
    T.eq(O.Get(page, item), true, "on after the first click")
    row.control:GetScript("OnClick")(row.control)
    T.eq(O.Get(page, item), false, "a second click turns it off again")
    T.eq(#stub.errors, errs, tostring(stub.errors[errs + 1]))
end)

T.test("bags: Clean up toward the end stays on when the bag window is dragged and the page redraws", function()
    stub.Load({ bags = true })
    stubbornGame()
    -- Loading without the bag world's fake C_Container errors once; count only what follows.
    local errs = #stub.errors
    local O = DaylightUI.Options
    local page, item = O.GetPage("Bags.bags"), cleanupRow()
    T.truthy(O.Set(page, item, true))
    -- A drag's release saves the window's spot, which redraws an open options page.
    DaylightUI:Set("Bags", "position", { left = 100, top = 400 })
    stub.RunTimers()
    T.eq(O.Get(page, item), true, "still on after the page read it again")
    T.eq(#stub.errors, errs, tostring(stub.errors[errs + 1]))
end)

-- Other languages number a format's holes (%1$d) and spell plurals as
-- |4one:many; (seen on a French client). Reading a bag's size line built a
-- broken pattern from that, and every bag size read errored.
T.test("bags: a game format with numbered holes and plurals still reads back", function()
    local Items = stub.bags.Items
    local fr = Items.Pattern("%1$d |4emplacement:emplacements; %2$s")
    T.eq(tonumber(("16 emplacements Sac"):match(fr)), 16, "French bag size line")
    T.eq(tonumber(("1 emplacement Sac"):match(fr)), 1, "singular too")
    local en = Items.Pattern("%d Slot %s")
    T.eq(tonumber(("14 Slot Bag"):match(en)), 14, "English still reads")
    local skill = Items.Pattern("Requiert %2$s (%1$d)")
    T.eq(tonumber(("Requiert Cuisine (110)"):match(skill)), 110, "a numbered skill line")
    T.eq(("50% off (3)"):match(Items.Pattern("50%% off (%d)")), "3", "a literal percent stays literal")
end)

-- The class reagents (Fish Oil, Shiny Fish Scales, Rune of Teleportation,
-- Arcane Powder, candles...) are white Miscellaneous items with the subclass
-- Reagent (item class 15, subclass 1 in the Forever build's item tables); only
-- the Ankh is a class 5 Reagent. They went to Miscellaneous, and a shaman read
-- that as "not a reagent, so it gets sold".
local function facts(id, classID, subClassID, quality)
    return { itemID = id, link = "|Hitem:" .. id .. "|h", classID = classID, subClassID = subClassID,
             quality = quality, count = 1, recent = false }
end

T.test("bags: class reagents land in Reagents, never Junk or Miscellaneous", function()
    stub.Load({ bags = true })
    local Cat = stub.bags.Categories
    T.eq(Cat.Assign(facts(17058, 15, 1, 1), "bags"), "reagent", "Fish Oil")
    T.eq(Cat.Assign(facts(17057, 15, 1, 1), "bags"), "reagent", "Shiny Fish Scales")
    T.eq(Cat.Assign(facts(17031, 15, 1, 1), "bags"), "reagent", "Rune of Teleportation")
    T.eq(Cat.Assign(facts(17030, 5, 0, 1), "bags"), "reagent", "the Ankh stays a reagent")
    T.eq(Cat.Assign(facts(5000, 15, 4, 1), "bags"), "misc", "other Miscellaneous items stay there")
    T.eq(Cat.Assign(facts(5001, 15, 1, 0), "bags"), "junk", "a gray item is still junk")
    local f = facts(17058, 15, 1, 1)
    T.truthy(stub.bags.Search.KEYWORDS.reagent(f), "the search word reagent finds them too")
end)

-- Counts the layouts and fills of the bag windows while `fn` runs.
local function work(ns, fn)
    local lays, fills = {}, 0
    local lay, fill = ns.Layout.Apply, ns.Items.Fill
    ns.Layout.Apply = function(f, ...) lays[#lays + 1] = f.kind; return lay(f, ...) end
    ns.Items.Fill = function(...) fills = fills + 1; return fill(...) end
    fn()
    ns.Layout.Apply, ns.Items.Fill = lay, fill
    return lays, fills
end

-- Every refresh laid out and filled each bag window there is (bags, bank, the
-- saved bank), closed ones too, and then again on their next open.
T.test("bags speed: a plugin's refresh or a trade works on open windows only, the closed ones wait", function()
    stub.Load({ bags = true })
    stub.RunTimers()
    local ns, API = stub.bags, DaylightUI.API
    DaylightUI:Set("Bags", "view", "categories")
    stub.RunTimers()
    local f = ns.window
    T.truthy(#ns.windows > 1, "there are other windows than the bag")
    f:Hide()
    stub.RunTimers()
    local lays, fills = work(ns, function() API.RefreshBags(); stub.RunTimers() end)
    T.eq(#lays, 0, "closed: " .. table.concat(lays, " "))
    T.eq(fills, 0)
    T.truthy(f.stale, "left for the quiet background work, or the next open")
    lays = work(ns, function() f:Show() end)
    T.eq(#lays, 1, "opening lays it out once")
    T.falsy(f.stale)
    lays = work(ns, function() API.RefreshBags(); stub.RunTimers() end)
    T.eq(table.concat(lays, " "), f.kind, "open: sorted at once, and only it")
    f:Hide()
    stub.RunTimers()
    lays = work(ns, function() stub.FireEvent("TRADE_SHOW"); stub.FireEvent("TRADE_CLOSED") end)
    T.eq(#lays, 0, "a trade with the bags closed: " .. table.concat(lays, " "))
end)

T.test("bags speed: a refresh asked for as the bag closes waits for it, and isn't lost if it opens again", function()
    stub.Load({ bags = true })
    stub.RunTimers()
    local ns, API, Motion = stub.bags, DaylightUI.API, DaylightUI.Motion
    DaylightUI:Set("Bags", "view", "categories")
    stub.RunTimers()
    local f = ns.window
    f:Show()
    stub.RunTimers()
    local shown, after = Motion.Shown, C_Timer.After
    local closing = true
    local held = {}
    Motion.Shown = function(w) if w == f and closing then return false end return shown(w) end
    local function ask()
        API.RefreshBags()
        C_Timer.After = function(s, fn) held[#held + 1] = fn end
        stub.RunTimers()
        C_Timer.After = after
    end
    local lays, fills = work(ns, ask)
    T.eq(#lays + fills, 0, "nothing while it fades out")
    T.eq(#held, 1, "looked at again once the fade is over")
    closing = false   -- opened again mid-fade: no OnShow comes
    lays = work(ns, function() held[1]() end)
    T.eq(#lays, 1, "sorted then")
    closing, held = true, {}
    work(ns, ask)
    f:Hide()
    lays, fills = work(ns, function() held[1]() end)
    Motion.Shown = shown
    T.eq(#lays + fills, 0, "closed by then: nothing")
    T.truthy(f.stale, "the next open has it")
end)

-- The fill noted "not new" for an empty slot the game still had a new flag on, so
-- every change of any flag (closing the bags clears some) found it different
-- again: its bag refilled on each opening, and the groups were laid out again.
T.test("bags speed: a new flag left on an empty slot is noted once, not on every opening", function()
    for _, view in ipairs({ "grid", "categories" }) do
        local sizes
        stub.Load({ bags = true, before = function()
            _G.C_Container = _G.C_Container or {}
            sizes = C_Container.GetContainerNumSlots
            C_Container.GetContainerNumSlots = function(b) return b == 0 and 8 or 0 end
        end })
        stub.RunTimers()
        local ns = stub.bags
        DaylightUI:Set("Bags", "view", view)
        stub.RunTimers()
        local was = C_NewItems
        local slot = ns.window.set.Slots()[1]
        local bag, id = slot.bag, slot.button:GetID()
        T.isnil(ns.Items.InfoAt(bag, id), "an empty slot")
        _G.C_NewItems = { IsNewItem = function(b, s) return b == bag and s == id end,
            RemoveNewItem = function() end, ClearAll = function() end }
        local f = ns.window
        f:Show()
        stub.FireEvent("BAG_NEW_ITEMS_UPDATED")
        stub.RunTimers()
        f:Hide()
        stub.RunTimers()
        local lays, fills = work(ns, function()
            for _ = 1, 3 do
                stub.FireEvent("BAG_NEW_ITEMS_UPDATED")
                stub.RunTimers()
                f:Show()
                stub.RunTimers()
                f:Hide()
                stub.RunTimers()
            end
        end)
        _G.C_NewItems = was
        C_Container.GetContainerNumSlots = sizes
        T.eq(fills, 0, view .. ": slots filled again by three openings")
        T.eq(#lays, 0, view .. ": layouts")
    end
end)

-- The game's bag tutorials (BagTutorialUtil.lua), cut to their three steps. A box
-- with no button says to open your bag, and only the game's own "a bag opened"
-- signal moves it on. That signal comes from its bag window's OnShow, which never
-- runs while the window is parked, so the box stayed up for good.
local function bagTutorial(game, o)
    local sizes
    stub.Load({ bags = true, game = game, before = function()
        _G.C_Container = _G.C_Container or {}
        sizes = C_Container.GetContainerNumSlots
        C_Container.GetContainerNumSlots = function(b) return b == 0 and 8 or 0 end
    end })
    stub.RunTimers()
    local ns, box = stub.bags, { flags = {}, active = {}, size = 0 }
    local names = { "EventRegistry", "HelpTip", "C_Container", "C_Item", "GetCVarBitfield", "SetCVarBitfield", "MainMenuBarBackpackButton",
        "TUTORIAL_REAGENT_BAG_STEP_1", "TUTORIAL_REAGENT_BAG_STEP_2", "HOUSING_OPEN_BAGS_TUTORIAL_TEXT", "HOUSING_USE_ITEM_TUTORIAL_TEXT",
        "LE_FRAME_TUTORIAL_EQUIP_REAGENT_BAG", "HOUSING_TUTORIAL_CVAR_BITFIELD", "Enum", "IsAnyBagOpen", "ItemLocation" }
    local was = {}
    for _, n in ipairs(names) do was[n] = _G[n] end
    function box.Restore()
        for _, n in ipairs(names) do _G[n] = was[n] end
        C_Container.GetContainerNumSlots = sizes
    end

    _G.TUTORIAL_REAGENT_BAG_STEP_1, _G.TUTORIAL_REAGENT_BAG_STEP_2 = "Open your bag.", "Equip your new reagent bag!"
    _G.HOUSING_OPEN_BAGS_TUTORIAL_TEXT, _G.HOUSING_USE_ITEM_TUTORIAL_TEXT = "Open for decor.", "Use your decor."
    _G.LE_FRAME_TUTORIAL_EQUIP_REAGENT_BAG, _G.HOUSING_TUTORIAL_CVAR_BITFIELD = 9, "closedInfoFramesAccountWide"
    _G.Enum = setmetatable({ BagIndex = { ReagentBag = 5 }, FrameTutorialAccount = { HousingItemAcquisition = 40 },
        ItemClass = setmetatable({ Housing = 20 }, { __index = was.Enum and was.Enum.ItemClass }), ItemHousingSubclass = { Decor = 0 } }, { __index = was.Enum })
    _G.ItemLocation = was.ItemLocation or { CreateFromBagAndSlot = function(_, bag, slot) return { bagID = bag, slotIndex = slot } end }
    _G.GetCVarBitfield = function(name, bit) return box.flags[name .. bit] == true end
    _G.SetCVarBitfield = function(name, bit, on) box.flags[name .. bit] = on return true end
    _G.MainMenuBarBackpackButton = was.MainMenuBarBackpackButton or CreateFrame("Button")

    box.item = { bag = 0, slot = 3, class = o.class, subclass = o.subclass }
    local function info(bag, slot)
        local i = box.item
        if i and i.bag == bag and i.slot == slot then
            return { itemID = 77, hyperlink = "|Hitem:77|h", itemName = "Bag", stackCount = 1, quality = 1, iconFileID = 1, isLocked = i.locked or false }
        end
    end
    _G.C_Container = setmetatable({
        GetContainerNumSlots = function(b) return b == 0 and 8 or b == 5 and box.size or 0 end,
        GetContainerItemInfo = info,
    }, { __index = was.C_Container })
    _G.C_Item = setmetatable({
        GetItemInfoInstant = function() return 77, "", "", "", 1, o.class, o.subclass end,
        DoesItemExist = function() return false end,
    }, { __index = was.C_Item })
    box.gameOpen = false
    _G.IsAnyBagOpen = function() return box.gameOpen end

    -- HelpTip.lua: Close clears the info, then an acknowledged tip calls back.
    local function close(tip, ack)
        local i = tip.info
        box.active[tip], tip.info = nil, nil
        if ack and i.onAcknowledgeCallback then i.onAcknowledgeCallback(i.callbackArg) end
    end
    local function find(parent, text)
        for tip in pairs(box.active) do if tip.parent == parent and tip.info.text == text then return tip end end
    end
    _G.HelpTip = {
        ButtonStyle = { None = 1, Close = 2 }, Point = { LeftEdgeCenter = 11 }, Alignment = { Center = 2 },
        framePool = { EnumerateActive = function() return next, box.active end },
        Show = function(_, parent, i, region)
            if find(parent, i.text) then return true end
            box.active[{ parent = parent, info = i, relativeRegion = region or parent, GetParent = function() return parent end }] = true
            return true
        end,
        Hide = function(_, parent, text) local tip = find(parent, text) if tip then close(tip) end end,
    }
    function box.Tips() local out = {} for tip in pairs(box.active) do out[#out + 1] = tip end return out end
    function box.X() local tip = box.Tips()[1] T.eq(tip.info.buttonStyle, 2, "it has the X") close(tip, true) end
    function box.Text() local t = box.Tips() T.truthy(#t < 2, "one box at a time") return t[1] and t[1].info.text end
    function box.Bag(open)
        box.gameOpen = open
        ns.OpenClose.Follow()
        stub.RunTimers()
        if not open then stub.FinishFade(ns.window) stub.RunTimers() end
    end
    box.first = { text = _G[o.first], buttonStyle = 1, system = o.system }
    HelpTip:Show(UIParent, box.first, MainMenuBarBackpackButton)
    ns.window:Hide()
    stub.RunTimers()
    return ns, box
end

local REAGENT = { system = "TutorialReagentBag", first = "TUTORIAL_REAGENT_BAG_STEP_1", class = 1, subclass = 11 }

for _, game in ipairs({ "forever", "retail" }) do
    local g = game == "retail" and "retail" or nil

    T.test("bag tutorial (" .. game .. "): opening the bag moves the box to the item, its X ends it for good", function()
        local ns, box = bagTutorial(g, REAGENT)
        box.Bag(true)
        T.eq(box.Text(), "Equip your new reagent bag!", "the second step, not the stuck first one")
        T.eq(box.Tips()[1].relativeRegion, ns.Bags.buttons[0][3], "beside the item")
        box.X()
        T.truthy(box.flags.closedInfoFrames9, "marked done the way the game does")
        box.Bag(false)
        box.Bag(true)
        T.isnil(box.Text(), "gone for good")
        box.Restore()
    end)

    T.test("bag tutorial (" .. game .. "): follows the item, the bag closing, and the bag being put on", function()
        local ns, box = bagTutorial(g, REAGENT)
        box.Bag(true)
        box.Bag(false)
        T.eq(box.Text(), "Open your bag.", "closed again without the X: back to the first step, as in the game")
        box.Bag(true)
        box.item.slot = 5
        stub.FireEvent("BAG_UPDATE_DELAYED") stub.RunTimers()
        T.eq(box.Tips()[1].relativeRegion, ns.Bags.buttons[0][5], "moved to another slot")
        box.item.locked = true
        stub.FireEvent("ITEM_LOCKED", 0, 5) stub.RunTimers()
        T.isnil(box.Text(), "out of the way while the item is on the cursor")
        box.item.locked = false
        stub.FireEvent("ITEM_UNLOCKED", 0, 5) stub.RunTimers()
        T.eq(box.Text(), "Equip your new reagent bag!", "put back down")
        box.item, box.size = nil, 30
        stub.FireEvent("BAG_CONTAINER_UPDATE") stub.RunTimers()
        T.isnil(box.Text(), "put on: done")
        T.truthy(box.flags.closedInfoFrames9)
        box.Bag(false)
        T.isnil(box.Text())
        box.Restore()
    end)
end

T.test("bag tutorial: looted with the bag open, the game's own second step leaves and returns with the bag", function()
    local ns, box = bagTutorial("retail", REAGENT)
    for tip in pairs(box.active) do box.active[tip] = nil end
    box.Bag(true)
    local acked = 0
    HelpTip:Show(UIParent, { text = "Equip your new reagent bag!", buttonStyle = 2, system = "TutorialReagentBag",
        onAcknowledgeCallback = function() acked = acked + 1 box.flags.closedInfoFrames9 = true end }, ns.window)
    stub.FireEvent("BAG_UPDATE_DELAYED") stub.RunTimers()
    T.eq(box.Tips()[1].relativeRegion, ns.Bags.buttons[0][3])
    box.Bag(false)
    T.isnil(box.Text(), "not left hanging over the world")
    box.Bag(true)
    T.eq(box.Text(), "Equip your new reagent bag!")
    box.X()
    T.eq(acked, 1, "its X is the game's own")
    box.Restore()
end)

T.test("bag tutorial: housing decor on retail is built on the same steps", function()
    local ns, box = bagTutorial("retail", { system = "TutorialItemAcquisition", first = "HOUSING_OPEN_BAGS_TUTORIAL_TEXT", class = 20, subclass = 0 })
    box.Bag(true)
    T.eq(box.Text(), "Use your decor.")
    T.eq(box.Tips()[1].relativeRegion, ns.Bags.buttons[0][3])
    box.X()
    T.truthy(box.flags.closedInfoFramesAccountWide40)
    box.Restore()
end)
