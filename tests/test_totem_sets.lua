local stub = require("stub")
local ABW = require("abworld")

-- A shaman's totem sets, each its own row with its own call button
-- (TotemSets.lua), on the fake game's totem sets (stub.MultiCast).

local ALL_CALLS = { 66842, 66843, 66844, 36936 }

local function login(opts)
    opts = opts or {}
    return stub.Load({ actionbars = true, before = function()
        ABW.newWorld({ class = opts.class or "SHAMAN", totemSlots = 4, ab = opts.ab })
        stub.MultiCast({ barIndex = opts.barIndex, spells = opts.spells })
        stub.knownSpells = {}
        for _, id in ipairs(opts.known or ALL_CALLS) do stub.knownSpells[id] = true end
    end })
end
local function Sets() return stub.actionbars.TotemSets end
local function on() DaylightUI:Set("ActionBars", "bars.totem.sets", true) end
local function noBlocked()
    for _, e in ipairs(stub.errors) do T.falsy(string.find(e, "BLOCKED", 1, true), e) end
end
-- Row r's totem in column c (earth, fire, water, air across).
local function totem(r, c) return _G["DaylightUIBarTotemButton" .. ((r - 1) * 4 + c)] end
local function call(r) return _G["DaylightUITotemSetCall" .. r] end
local function shown(f) return f ~= nil and f:IsVisible() end

T.test("totem sets: three rows at once, each on its own set's slots", function()
    login()
    on()
    local ORDER = { 2, 1, 3, 4 }        -- earth, fire, water, air (SHAMAN_TOTEM_PRIORITIES)
    for r = 1, 3 do
        T.truthy(shown(call(r)), "row " .. r .. "'s call button")
        T.eq(call(r):GetAttribute("type"), "spell")
        for c = 1, 4 do
            local b = totem(r, c)
            T.truthy(shown(b), "row " .. r .. " column " .. c)
            -- Slot = the game's button ID ((set - 1) * 4 + totem slot) on page 12.
            T.eq(b:GetAttribute("action"), 11 * 12 + (r - 1) * 4 + ORDER[c], "row " .. r .. " column " .. c .. "'s slot")
        end
    end
    T.truthy(shown(_G.DaylightUITotemSetRecall), "Totemic Recall at the end of row 1")
    -- Set 1 on top, columns lined up.
    local _, _, _, x1, y1 = totem(1, 2):GetPoint(1)
    local _, _, _, x2, y2 = totem(2, 2):GetPoint(1)
    local _, _, _, x3, y3 = totem(3, 2):GetPoint(1)
    T.eq(x1, x2); T.eq(x2, x3)
    T.truthy(y1 > y2 and y2 > y3, "set 1 on top, then 2, then 3")
    local _, _, _, cx = call(1):GetPoint(1)
    T.truthy(cx < x1, "the call button first in its row")
    local _, _, _, rx, ry = _G.DaylightUITotemSetRecall:GetPoint(1)
    local _, _, _, ax = totem(1, 4):GetPoint(1)
    T.truthy(rx > ax, "recall after the air totem"); T.eq(ry, y1, "on row 1")
    -- The game's own bar is parked, under the same unlock handle.
    T.eq(MultiCastActionBarFrame:GetParent(), DaylightUIParkedBars)
    local h = stub.actionbars.Bars.holders.totem
    T.truthy(h:GetHeight() > 2.5 * h:GetWidth() / 6, "the holder fits three rows")
    T.truthy(DaylightUI.Movers.Get("actionbars.totembar").active(), "one handle for all of it")
    noBlocked()
end)

T.test("totem sets: each call button casts its own Call", function()
    login()
    on()
    local cast = {}
    stub.CastSpell = function(spell) cast[#cast + 1] = tonumber(spell) end
    for r = 1, 3 do stub.SecureClick(call(r), "LeftButton", false) end
    stub.SecureClick(_G.DaylightUITotemSetRecall, "LeftButton", false)
    stub.CastSpell = nil
    T.deq(cast, { 66842, 66843, 66844, 36936 })
end)

T.test("totem sets: a pick from the list changes only that row's slot", function()
    login()
    on()
    -- Row 2's fire totem (column 2, totem slot 1): right-click opens the fire list.
    stub.SecureClick(totem(2, 2), "RightButton", false)
    local fly = _G.DaylightUITotemPick1
    T.truthy(shown(fly), "the fire totems' list opens")
    T.eq(fly:GetAttribute("action"), 132 + 4 + 1)
    T.falsy(shown(_G.DaylightUITotemPick2), "only that element's list")
    -- Its first choice is no totem, then the fire totems.
    stub.SecureClick(_G.DaylightUITotemPick1Button3, "LeftButton", false)
    T.deq(stub.multiCast.set, { [137] = 8190 }, "row 2's fire slot alone")
    T.falsy(shown(fly), "the list closes after a pick")
    stub.SecureClick(totem(3, 2), "RightButton", false)
    stub.SecureClick(_G.DaylightUITotemPick1Button1, "LeftButton", false)
    T.eq(stub.multiCast.set[141], 0, "no totem empties row 3's fire slot")
    T.eq(stub.multiCast.set[137], 8190, "row 2 kept its pick")
    -- Right-click again closes the list without a pick.
    stub.SecureClick(totem(1, 1), "RightButton", false)
    T.truthy(shown(_G.DaylightUITotemPick2))
    stub.SecureClick(totem(1, 1), "RightButton", false)
    T.falsy(shown(_G.DaylightUITotemPick2))
    -- A left click still casts the slot (its action, not the list).
    T.eq(totem(1, 1):GetAttribute("type2"), "")
    noBlocked()
end)

T.test("totem sets: the list opens and picks in a fight, nothing blocked", function()
    login()
    on()
    stub.EnterCombat()
    stub.SecureClick(totem(3, 3), "RightButton", false)
    T.truthy(shown(_G.DaylightUITotemPick3), "the water list opens in a fight")
    stub.SecureClick(_G.DaylightUITotemPick3Button2, "LeftButton", false)
    T.eq(stub.multiCast.set[132 + 8 + 3], 5394)
    T.falsy(shown(_G.DaylightUITotemPick3))
    stub.LeaveCombat()
    noBlocked()
end)

T.test("totem sets: the fake game refuses SetMultiCastSpell from addon code", function()
    login()
    T.errors(function() SetMultiCastSpell(133, 8071) end, "ADDON_ACTION_BLOCKED")
end)

T.test("totem sets: a Call learned in a fight gets its row after the fight", function()
    login({ known = { 66842 } })
    on()
    T.truthy(shown(call(1)))
    T.falsy(shown(call(2)), "Ancestors not known: no row")
    stub.EnterCombat()
    stub.knownSpells[66843] = true
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    T.falsy(shown(call(2)), "nothing protected moves in a fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(shown(call(2)), "laid out once the fight ends")
    T.truthy(shown(totem(2, 1)))
    noBlocked()
end)

T.test("totem sets: switched off, the game's totem bar exactly as before", function()
    login()
    local h = stub.actionbars.Bars.holders.totem
    T.eq(MultiCastActionBarFrame:GetParent(), h)
    T.isnil(_G.DaylightUIBarTotemButton1, "nothing made while off")
    T.isnil(_G.DaylightUITotemSetCall1)
    on()
    T.eq(MultiCastActionBarFrame:GetParent(), DaylightUIParkedBars)
    DaylightUI:Set("ActionBars", "bars.totem.sets", false)
    T.eq(MultiCastActionBarFrame:GetParent(), h, "back in the holder")
    T.falsy(shown(call(1))); T.falsy(shown(totem(1, 1)))
    local p, rel = MultiCastActionBarFrame:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, h)
    noBlocked()
end)

T.test("totem sets: not a shaman, nothing is made", function()
    login({ class = "WARRIOR", ab = { bars = { totem = { sets = true } } } })
    on()
    T.isnil(_G.DaylightUIBarTotemButton1)
    T.isnil(_G.DaylightUITotemSetCall1)
    T.isnil(_G.DaylightUITotemPick1)
    T.eq(MultiCastActionBarFrame:GetParent(), UIParent)
end)

T.test("totem sets: a shaman knowing no Call keeps the game's bar, nothing new made", function()
    login({ known = {} })
    on()
    T.isnil(_G.DaylightUIBarTotemButton1)
    T.eq(MultiCastActionBarFrame:GetParent(), stub.actionbars.Bars.holders.totem, "the game's slots as before")
end)

T.test("totem sets: an element with no totem known hides in every row", function()
    login({ spells = { [1] = { 3599 }, [2] = { 8071 }, [3] = { 5394 } } })
    on()
    for r = 1, 3 do
        T.truthy(shown(totem(r, 3)), "water shows")
        T.falsy(shown(totem(r, 4)), "no air totem known: row " .. r .. "'s air slot hides")
    end
    local _, _, _, rx = _G.DaylightUITotemSetRecall:GetPoint(1)
    local _, _, _, wx = totem(1, 3):GetPoint(1)
    local _, _, _, fx = totem(1, 2):GetPoint(1)
    T.near(rx - wx, wx - fx, nil, "recall takes air's place, no gap")
end)

T.test("totem sets: a totem page that would land on a Daylight UI bar is refused", function()
    -- Page 13 is Action Bar 6's: showing it would cast bar 6's spells.
    login({ barIndex = 13 })
    on()
    T.isnil(_G.DaylightUIBarTotemButton1, "nothing made on a page of a bar")
    T.eq(MultiCastActionBarFrame:GetParent(), stub.actionbars.Bars.holders.totem, "the game's bar stays")
end)

T.test("totem sets: the option sits with the totem bar's rows", function()
    local DUI = login()
    local page = DUI.Options.GetPage("ActionBars.barlayout")
    local found
    for _, g in ipairs(page.groups) do
        for _, it in ipairs(g.items) do
            if it.key == "bars.totem.sets" then found = it end
        end
    end
    T.truthy(found, "a row for it")
    T.eq(found.label, "Show every totem set")
    T.eq(stub.actionbars.DEFAULTS.bars.totem.sets, false)
    T.eq(#DUI.Options.ValidatePage(page), 0)
end)
