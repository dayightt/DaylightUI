local stub = require("stub")
local ABW = require("abworld")

-- Action bars' Bars page: a list of every bar on the left ("Your bars"), each
-- row a switch that shows or hides the bar and a button that picks it, and the
-- picked bar's settings beside it as cards (its name in the accent on top,
-- then Shape, When it shows, Paging), Copy from under the list. Every row the
-- old one-card picker had keeps its key and is still found by a jump or a
-- search, and the switch and the Visible row always say the same thing.

local PAGE = "ActionBars.barlayout"

-- Every key the page had before the list, per bar (its fade's Visible is
-- the bar's Visible row, which also writes fade.mode).
local FADE = { "fade.alpha", "fade.delay", "fade.mouseover", "fade.opacity", "fade.target", "fade.targetEnemy", "visible" }
local PAGING = { "paging.alt", "paging.battle", "paging.bear", "paging.berserker", "paging.cat", "paging.ctrl",
                 "paging.defensive", "paging.harm", "paging.help", "paging.prowl", "paging.shadowform",
                 "paging.shift", "paging.stealth" }
local function join(...)
    local out = {}
    for _, list in ipairs({ ... }) do for _, k in ipairs(list) do out[#out + 1] = k end end
    return out
end
local ACTION = join({ "corner", "height", "icons", "pad", "rows", "size", "vertical" }, FADE, PAGING)
local OLD_KEYS = {
    main = join({ "autoPage", "corner", "height", "icons", "pad", "rows", "size", "vertical", "prowlBar",
                  "paging.alt", "paging.ctrl", "paging.harm", "paging.help", "paging.shift" }, FADE),
    bar2 = ACTION, left = ACTION, right = ACTION, bar5 = ACTION, bar6 = ACTION, bar7 = ACTION, bar8 = ACTION,
    stance = join({ "corner", "icons", "pad", "rows", "size", "vertical" }, FADE),
    pet = join({ "corner", "icons", "pad", "rows", "size", "vertical" }, FADE),
    possess = join({ "pad", "size", "vertical" }, FADE),
    totem = join({ "pad", "sets", "size", "vertical" }, FADE),
}
local TIMER_KEYS = { "totemTimers", "totemTimersElements", "totemTimersFade.alpha", "totemTimersFade.delay",
    "totemTimersFade.mode", "totemTimersFade.mouseover", "totemTimersFade.opacity", "totemTimersFade.target",
    "totemTimersFade.targetEnemy", "totemTimersGap", "totemTimersShowTime", "totemTimersSize", "totemTimersSwipe",
    "totemTimersTimePos", "totemTimersTimeSize" }
local ORDER = { "main", "bar2", "left", "right", "bar5", "bar6", "bar7", "bar8", "stance", "pet", "possess", "totem" }

local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

local function login(opts)
    opts = opts or {}
    local DUI = stub.Load({ actionbars = true, before = function()
        ABW.newWorld(opts)
        if opts.class then stub.units = stub.units or {}; stub.units.player = { class = opts.class } end
        if opts.before then opts.before() end
    end })
    stub.RunTimers()
    return DUI
end

local function test(name, fn)
    T.test(name, function()
        local ok, err = pcall(fn)
        _G.GamepadMode, _G.InputUtil = nil, nil
        if not ok then error(err, 0) end
    end)
end

-- Runs every tween and glide to its end.
local function settle(DUI)
    DUI = DUI or DaylightUI
    stub.RunTimers()
    for _ = 1, 80 do
        local busy = false
        for _, d in ipairs({ DUI.Motion.Driver() or false, DUI.Win.Feel.Driver() or false,
                             DUI.Widgets.FlashDriver() or false }) do
            if d and d:GetScript("OnUpdate") then
                busy = true
                stub.RunOnUpdate(d, 0.05)
            end
        end
        stub.RunTimers()
        if not busy then return end
    end
end

local function P() return DaylightUI.OptionsPanel end
local function page() return DaylightUI.Options.GetPage(PAGE) end
local function get(k) return DaylightUI:Get("ActionBars", k) end
local function open()
    P().Show(PAGE)
    settle()
    return P().PageFrame()
end
local function listCard() return P().PageFrame().cards[1] end
local function listRow(key)
    for _, row in ipairs(listCard().rows) do
        if row.item.choice == key then return row end
    end
end
local function picked() return page().groups[1].Picked() end
local function find(key) return P().PageFrame().Find(key) end
local function cardNamed(label)
    for _, card in ipairs(P().PageFrame().cards) do
        if card.group.label == label then return card end
    end
end
local function clickSwitch(key)
    listRow(key).bar.switch:Click()
    settle()
end
local function clickName(key)
    listRow(key).bar.name:Click()
    settle()
end
local function noBlocked()
    for _, e in ipairs(stub.errors or {}) do T.falsy(string.find(e, "BLOCKED", 1, true), e) end
end

test("options bars: the action bars' pages, in the rail's order and words", function()
    local DUI = login()
    local O = DUI.Options
    local group
    for _, g in ipairs(O.GROUPS) do if g.id == "actionbars" then group = g end end
    T.deq(group.pages, { "ActionBars.barlayout", "ActionBars.bars", "ActionBars.menus", "cdm.layout" })
    T.eq(O.PageLabel("ActionBars.barlayout"), "Bars@@rows of buttons")
    T.eq(O.PageLabel("ActionBars.bars"), "Button look")
    T.eq(O.PageLabel("ActionBars.menus"), "Bag bar and menu")
    T.eq(O.Where("ActionBars.menus"), "Action bars › Bag bar and menu")
    local labels = {}
    for _, g in ipairs(O.GetPage("ActionBars.menus").groups) do
        labels[#labels + 1] = g.label
        T.isnil(g.tab, g.label .. ": no tab, the page is its own")
    end
    T.deq(labels, { "Bag bar and micro menu", "Micro menu look", "Bag bar fade", "Micro menu fade" })
    for _, g in ipairs(O.GetPage("ActionBars.bars").groups) do
        T.falsy(g.tab == "Bag bar and menu", "no Bag bar and menu tab left on Button look")
        for _, it in ipairs(g.items) do
            T.falsy(it.key == "bagBar" or it.key == "microMenu", "the bag bar rows moved: " .. tostring(it.key))
        end
    end
    T.eq(#O.ValidatePage(O.GetPage("ActionBars.menus")), 0)
    T.eq(#O.ValidatePage(page()), 0, table.concat(O.ValidatePage(page()), "\n"))
    -- The bag bar shows while its own page is open, as it did on the old tab.
    DUI:Set("ActionBars", "bagBar", "shown")
    DUI:Set("ActionBars", "bagBarFade.mode", "always")
    P().Show("ActionBars.menus")
    settle()
    T.eq(DUI.Fade.Shown and DUI.Fade.Shown("ActionBars.bagBar") or DUI.Fade.State("ActionBars.bagBar"), 1,
        "the bag bar is up while its page is open")
end)

test("options bars: the list has one row per bar, a switch cell on the left, the name as a button", function()
    login()
    local pf = open()
    local card = pf.cards[1]
    T.eq(card.group.label, "Your bars")
    T.eq(card.group.desc, "Pick a bar to set it up. The switch shows or hides it.")
    local keys = {}
    for _, row in ipairs(card.rows) do
        keys[#keys + 1] = row.item.choice
        T.eq(row:GetHeight(), 30, row.item.choice .. ": 30 px")
        T.eq(row.bar.cell:GetWidth(), 58, "the switch's own 58 px cell")
        T.truthy(row.bar.divider:IsShown(), "a thin line beside it")
    end
    T.deq(keys, ORDER)
    for _, c in ipairs(pf.cards) do
        for _, row in ipairs(c.rows) do
            T.falsy(row.item.label == "Settings for", "no Settings for row left")
        end
    end
    -- The picked bar heads its settings, right above Shape.
    local strip = pf.cards[3]
    T.truthy(strip.group.bare, "the picked bar's name strip")
    T.eq(cardNamed("Shape").group.stack, true, "Shape sits right under it")
    T.eq(strip.rows[1].strip.text:GetText(), "Action Bar 1")
    T.eq(strip.rows[1]:GetHeight(), 38)
end)

test("options bars: the switch and the Visible row say the same, both ways, at once", function()
    local DUI = login()
    DUI:Set("ActionBars", "bars.bar5.visible", "hidden")
    open()
    local row = listRow("bar5")
    T.falsy(row.bar.switch.on, "its switch is off")
    T.eq(row.bar.note:GetText(), "Hidden")
    clickSwitch("bar5")
    T.eq(get("bars.bar5.visible"), "always")
    T.truthy(listRow("bar5").bar.switch.on)
    T.eq(picked(), "bar5", "switching a hidden bar on opens its settings")
    local _, vis = find("bars.bar5.visible")
    T.truthy(vis:IsShown(), "its Visible row is in view")
    T.eq(DUI.Options.Get(page(), vis.item), "never", "Visible reads Always")
    T.eq(listRow("bar5").bar.note:GetText(), "Always")
    -- The other way: Visible to Hidden turns the switch off.
    DUI.Options.Set(page(), vis.item, "hide:hidden")
    settle()
    T.eq(get("bars.bar5.visible"), "hidden")
    T.falsy(listRow("bar5").bar.switch.on, "the switch follows the Visible row")
    T.eq(listRow("bar5").bar.note:GetText(), "Hidden")
    DUI.Options.Set(page(), vis.item, "ooc")
    settle()
    T.truthy(listRow("bar5").bar.switch.on)
    T.eq(listRow("bar5").bar.note:GetText(), "Fade out of combat", "the note is the Visible row's word")
end)

test("options bars: a bar in a fade group says so first, and Visible only shows or hides it", function()
    local DUI = login()
    local F, O = DUI.Fade, DUI.Options
    DUI:Set("ActionBars", "bars.bar2.fade.mode", "combat")
    local id = F.NewGroup("My bars")
    F.JoinGroup(id, "ActionBars:bars.bar2.fade")
    F.SetGroupField(id, "mode", "ooc")
    open()
    clickName("bar2")
    local shown = {}
    for _, row in ipairs(cardNamed("When it shows").rows) do
        if row:IsShown() then shown[#shown + 1] = O.Label(row.item) end
    end
    T.deq(shown, { "Fades with the My bars group. Set its fade on Look › Fade.", "Visible" })
    local _, vis = find("bars.bar2.visible")
    local values, order = vis.item.choices()
    T.deq(order, { "never", "leave", "hide:nocombat", "hide:combat", "hide:hidden" }, "no fade picks: the group's fade wins")
    T.eq(values.never, "Shown")
    T.eq(O.Get(page(), vis.item), "never")
    T.eq(listRow("bar2").bar.note:GetText(), "Shown", "the list says the same")
    -- Hiding and showing it leaves its own fade alone, for when it leaves the group.
    O.Set(page(), vis.item, "hide:hidden")
    settle()
    T.eq(get("bars.bar2.visible"), "hidden")
    T.falsy(listRow("bar2").bar.switch.on)
    O.Set(page(), vis.item, "never")
    settle()
    T.eq(get("bars.bar2.visible"), "always")
    T.eq(get("bars.bar2.fade.mode"), "combat", "its own fade is untouched")
    F.LeaveGroup(id, "ActionBars:bars.bar2.fade")
    P().Refresh()
    settle()
    T.eq(O.Get(page(), vis.item), "combat", "out of the group its own fade is back")
    T.truthy(select(1, vis.item.choices()).ooc, "and so are the fade picks")
    T.eq(listRow("bar2").bar.note:GetText(), "Fade in combat")
    -- A bar with a condition of its own keeps its word.
    F.JoinGroup(id, "ActionBars:bars.stance.fade")
    clickName("stance")
    local _, st = find("bars.stance.visible")
    T.eq(select(1, st.item.choices()).never, "When you have forms")
end)

test("options bars: a fading bar switched off and on still fades; Out of combat comes back", function()
    local DUI = login()
    open()
    DUI:Set("ActionBars", "bars.bar2.fade.mode", "ooc")
    settle()
    clickSwitch("bar2")
    T.eq(get("bars.bar2.visible"), "hidden")
    T.eq(get("bars.bar2.fade.mode"), "ooc", "its fade is left alone")
    clickSwitch("bar2")
    T.eq(get("bars.bar2.visible"), "always")
    T.eq(get("bars.bar2.fade.mode"), "ooc", "it still fades")
    DUI:Set("ActionBars", "bars.right.visible", "nocombat")
    settle()
    clickSwitch("right")
    T.eq(get("bars.right.visible"), "hidden")
    clickSwitch("right")
    T.eq(get("bars.right.visible"), "nocombat", "back to Hidden in combat, as it was")
    DUI:Set("ActionBars", "bars.left.visible", "combat")
    settle()
    clickSwitch("left"); clickSwitch("left")
    T.eq(get("bars.left.visible"), "combat")
end)

test("options bars: the switch in a fight writes at once, the bar changes after it, nothing blocked", function()
    local DUI = login()
    DUI:Set("ActionBars", "bars.bar5.visible", "hidden")
    stub.RunTimers()
    stub.secure = true
    open()
    local h = stub.actionbars.Bars.holders.bar5
    local before = h.__stateDriver and h.__stateDriver.visibility
    stub.EnterCombat()
    clickSwitch("bar5")
    T.eq(get("bars.bar5.visible"), "always", "saved at once")
    T.truthy(listRow("bar5").bar.switch.on, "the switch shows it")
    local _, vis = find("bars.bar5.visible")
    T.eq(DUI.Options.Get(page(), vis.item), "never", "and so does Visible")
    T.eq(h.__stateDriver and h.__stateDriver.visibility, before, "the bar waits for the fight to end")
    stub.LeaveCombat()
    settle()
    T.truthy(h.__stateDriver.visibility:find("show", 1, true), "then it shows")
    noBlocked()
end)

test("options bars: a click on a switch picks nothing, except switching a hidden bar on", function()
    login()
    open()
    T.eq(picked(), "main", "the first bar to begin with")
    clickName("bar2")
    T.eq(picked(), "bar2")
    clickSwitch("left")
    T.eq(get("bars.left.visible"), "hidden")
    T.eq(picked(), "bar2", "turning one off leaves the pick")
    clickSwitch("left")
    T.eq(picked(), "left", "turning a hidden one on opens it")
    clickName("stance")
    T.eq(picked(), "stance")
    local strip = P().PageFrame().cards[3]
    T.eq(strip.rows[1].strip.text:GetText(), "Stance Bar", "the strip names the pick")
    T.falsy(cardNamed("Paging"):IsShown(), "no paging on the stance bar")
    T.falsy(cardNamed("Copy from"):IsShown(), "nor copying")
    clickName("bar6")
    T.truthy(cardNamed("Paging"):IsShown())
    T.truthy(cardNamed("Copy from"):IsShown())
end)

test("options bars: the picked row is filled with the accent, the strip too; an accent change repaints both", function()
    local DUI = login()
    open()
    clickName("bar2")
    local fill = listRow("bar2").bar.fill
    T.truthy(fill:IsShown(), "bar 2's row is filled")
    T.falsy(listRow("main").bar.fill:IsShown(), "bar 1's isn't")
    DUI.Style.Accent = function() return 0.2, 0.4, 0.9 end
    DUI.Style.AccentPair = function() return nil end
    DUI:Set("general", "accent", DUI:Get("general", "accent") == "class" and "daylight" or "class")
    stub.RunTimers()
    settle()
    local v = listRow("bar2").bar.fill.__vertex
    T.near(v[1], 0.2, 0.01); T.near(v[3], 0.9, 0.01)
    T.near(v[4], 0.3, 0.01, "at 30%")
    local s = P().PageFrame().cards[3].rows[1].strip.fill.__vertex
    T.near(s[3], 0.9, 0.01, "the strip in the same color")
    T.eq(listRow("bar2").bar.label:GetTextColor(), 1, "white words on the fill")
end)

test("options bars: a pick glides the fill from row to row, the cards slide in; motion off lands at once", function()
    local DUI = login()
    open()
    clickName("main")
    local fill = listRow("bar2").bar.fill
    listRow("bar2").bar.name:Click()
    stub.RunTimers()
    T.truthy(DUI.Win.Feel.Driver() and DUI.Win.Feel.Driver():GetScript("OnUpdate"), "the cards slide in")
    local shape = cardNamed("Shape")
    T.truthy(shape:GetAlpha() < 1, "from clear")
    T.falsy(listCard():GetAlpha() < 1, "the list stays put")
    settle()
    T.truthy(fill:IsShown())
    T.falsy(DUI.Motion.Driver() and DUI.Motion.Driver():GetScript("OnUpdate"), "nothing left running")
    T.falsy(DUI.Win.Feel.Driver() and DUI.Win.Feel.Driver():GetScript("OnUpdate"), "nothing left running")
    for _, c in ipairs(P().PageFrame().cards) do
        if c:IsShown() then T.eq(c:GetAlpha(), 1, tostring(c.group.label) .. " in full") end
    end
    DUI:Set("general", "motion", false)
    stub.RunTimers()
    listRow("bar5").bar.name:Click()
    T.falsy(DUI.Win.Feel.Driver() and DUI.Win.Feel.Driver():GetScript("OnUpdate"), "motion off: no glide")
    for _, c in ipairs(P().PageFrame().cards) do
        if c:IsShown() then T.eq(c:GetAlpha(), 1, tostring(c.group.label) .. " there at once") end
    end
end)

test("options bars: a jump or a search picks the bar and lights the row", function()
    local DUI = login()
    open()
    clickName("main")
    local lit = P().JumpTo({ "bars.bar5.rows" })
    T.eq(picked(), "bar5")
    T.eq(#lit, 1)
    T.eq(lit[1].item.key, "bars.bar5.rows")
    T.truthy(lit[1]:IsShown())
    T.truthy(listRow("bar5").bar.fill:IsShown(), "its row in the list is filled")
    -- Search finds a bar's row by the bar's name and the row's.
    local hits = DUI.Options.Search("Action Bar 5 rows")
    local found
    for _, h in ipairs(hits) do if h.item.key == "bars.bar5.rows" then found = h end end
    T.truthy(found, "found though another bar is picked")
    T.eq(DUI.Options.Path(found), "Action bars › Bars · Action Bar 5 · Shape")
    clickName("main")
    P().OpenResult(PAGE, { "bars.bar5.rows" })
    T.eq(picked(), "bar5", "opening the result picks the bar")
    -- Each bar by its name: its switch row in the list.
    for _, key in ipairs({ "bar6", "stance", "totem" }) do
        local row
        for _, h in ipairs(DUI.Options.Search(listRow(key).item.label)) do
            if h.item.choice == key then row = h end
        end
        T.truthy(row, key .. ": its switch row is found by its name")
    end
    -- The search's own rows: switching from there works too.
    DUI:Set("ActionBars", "bars.bar7.visible", "hidden")
    P().Search("Action Bar 7")
    settle()
    local res
    for _, r in ipairs(P().Results().shown) do if r.item.choice == "bar7" then res = r end end
    T.truthy(res, "the bar's row in the results")
    res.bar.switch:Click()
    T.eq(get("bars.bar7.visible"), "always")
end)

test("options bars: no row lost: every key the old picker had is on the page and comes into view", function()
    for _, class in ipairs({ "WARRIOR", "DRUID", "SHAMAN" }) do
        login({ class = class })
        local pf = open()
        local seen = 0
        for bar, list in pairs(OLD_KEYS) do
            for _, suffix in ipairs(list) do
                local key = "bars." .. bar .. "." .. suffix
                local card, row = pf.Find(key)
                T.truthy(card and row, class .. ": " .. key .. " is on the page")
                if row then
                    P().JumpTo({ key })
                    T.eq(picked(), bar, class .. ": " .. key .. " picks its bar")
                    local own = row.item.baseHidden
                    local hiddenByOwn = own ~= nil and own(function(k) return get(k) end) == true
                    T.truthy(row:IsShown() or hiddenByOwn, class .. ": " .. key .. " shows")
                    seen = seen + 1
                end
            end
            T.truthy(pf.Find("bars." .. bar .. ".fade.mode"), bar .. ": fade.mode reached through Visible")
        end
        for _, key in ipairs(TIMER_KEYS) do T.truthy(pf.Find(key), class .. ": " .. key) end
        T.eq(seen, 257)
    end
end)

test("options bars: Reset page puts every bar back, keeps the pick; the bag bar is its own page's", function()
    local DUI = login()
    open()
    clickName("bar2")
    DUI:Set("ActionBars", "bars.bar5.size", 140)
    DUI:Set("ActionBars", "bars.bar2.visible", "hidden")
    DUI:Set("ActionBars", "totemTimersGap", 9)
    DUI:Set("ActionBars", "bagBar", "shown")
    DUI.Options.ResetPage(page())
    settle()
    T.eq(get("bars.bar5.size"), stub.actionbars.DEFAULTS.bars.bar5.size)
    T.eq(get("bars.bar2.visible"), stub.actionbars.DEFAULTS.bars.bar2.visible)
    T.eq(get("totemTimersGap"), stub.actionbars.DEFAULTS.totemTimersGap)
    T.truthy(listRow("bar2").bar.switch.on, "the switch follows the reset")
    T.eq(picked(), "bar2", "the pick stays")
    T.eq(get("bagBar"), "shown", "Bars doesn't reset the bag bar")
    DUI.Options.ResetPage(DUI.Options.GetPage("ActionBars.menus"))
    T.eq(get("bagBar"), stub.actionbars.DEFAULTS.bagBar, "its own page does")
end)

local function rect(f)
    local x, y = f.offsetX or 0, f.offsetY or 0
    return x, y, x + f:GetWidth(), y + (f.goalH or f:GetHeight())
end
local function overlaps(a, b)
    local ax1, ay1, ax2, ay2 = rect(a)
    local bx1, by1, bx2, by2 = rect(b)
    return ax1 < bx2 - 0.5 and bx1 < ax2 - 0.5 and ay1 < by2 - 0.5 and by1 < ay2 - 0.5
end

test("options bars: wide, default and 860 x 560 windows: the list first, the strip right over Shape, nothing overlapping", function()
    local DUI = login()
    for _, size in ipairs({ { 1500, 900 }, { 1000, 680 }, { 860, 560 } }) do
        local where = size[1] .. " x " .. size[2]
        P().Show(PAGE)
        P().Resize(size[1], size[2])
        for _, bar in ipairs({ "main", "stance", "bar5" }) do
            clickName(bar)
            local pf = P().PageFrame()
            local shown = {}
            for _, c in ipairs(pf.cards) do if c:IsShown() then shown[#shown + 1] = c end end
            for i = 1, #shown do
                for j = i + 1, #shown do
                    T.falsy(overlaps(shown[i], shown[j]), where .. " " .. bar .. ": " .. tostring(shown[i].group.label)
                        .. " and " .. tostring(shown[j].group.label) .. " overlap")
                end
            end
            T.eq(pf.cards[1].offsetX, 0, where .. ": the list in the first column")
            T.eq(pf.cards[1].offsetY, 0, where .. ": at the top")
            local strip, shape = pf.cards[3], cardNamed("Shape")
            T.eq(strip.offsetX, shape.offsetX, where .. ": the strip over Shape")
            T.near(strip.offsetY + strip:GetHeight() + DUI.Widgets.CARD_GAP, shape.offsetY, 0.5,
                where .. ": right above it")
            local copy = cardNamed("Copy from")
            if copy:IsShown() then T.eq(copy.offsetX, 0, where .. ": Copy from under the list") end
            if size[1] >= 1000 then T.truthy(strip.offsetX > 0, where .. ": the settings beside the list") end
            -- In a row, the name, the note and the arrow keep apart.
            local r = listRow(bar).bar
            local room = pf.cards[1]:GetWidth() - DUI.Widgets.PICK_CELL - 12 - 14 - 10 - 10 - 8
            T.truthy(r.note:GetStringWidth() + r.label:GetStringWidth() < room,
                where .. ": a row's words fit (" .. r.note:GetStringWidth() .. " + " .. r.label:GetStringWidth() .. " in " .. room .. ")")
        end
    end
end)

test("options bars: an existing profile's bars stay exactly as saved; only the page changed", function()
    local saved = { bars = { bar2 = { visible = "nocombat", fade = { mode = "ooc" } }, bar5 = { visible = "always", size = 80 },
                             stance = { visible = "hidden" } }, bagBar = "shown", microMenuFade = { mode = "always" } }
    local DUI = login({ ab = saved })
    local before = {}
    for _, bar in ipairs(ORDER) do
        before[bar] = { get("bars." .. bar .. ".visible"), get("bars." .. bar .. ".fade.mode"), get("bars." .. bar .. ".size") }
    end
    local db = DUI:GetModule("ActionBars").db
    local function dump(t, out, at)
        out = out or {}
        for k, v in pairs(t) do
            if type(v) == "table" then dump(v, out, (at or "") .. tostring(k) .. ".")
            else out[(at or "") .. tostring(k)] = tostring(v) end
        end
        return out
    end
    local snap = dump(db)
    open()
    for _, bar in ipairs(ORDER) do clickName(bar) end
    P().JumpTo({ "bars.bar6.pad" })
    P().Show("ActionBars.bars"); P().Show("ActionBars.menus"); P().Show(PAGE)
    settle()
    T.deq(dump(db), snap, "opening and picking writes nothing")
    for _, bar in ipairs(ORDER) do
        T.deq({ get("bars." .. bar .. ".visible"), get("bars." .. bar .. ".fade.mode"), get("bars." .. bar .. ".size") },
            before[bar], bar)
        T.eq(listRow(bar).bar.switch.on, get("bars." .. bar .. ".visible") ~= "hidden", bar .. "'s switch reads its own")
    end
    T.eq(listRow("bar2").bar.note:GetText(), "Hidden in combat")
end)

test("options bars: the controller stops on the switch and on the pick, A works both", function()
    local DUI = login({ before = function() controller(true) end })
    DUI:Set("ActionBars", "bars.bar6.visible", "hidden")
    open()
    local stops = P().PadRows()
    local row = listRow("bar6")
    local sw, pick
    for _, s in ipairs(stops) do
        if s == row.bar.cell then sw = s end
        if s == row.bar.name then pick = s end
    end
    T.truthy(sw, "the switch is a stop")
    T.truthy(pick, "the pick is a stop")
    pick.OnSmartNavSelect()
    T.truthy(row.bar.name.hover, "it lights as the mouse does")
    pick.OnSmartNavClick()
    settle()
    T.eq(picked(), "bar6")
    sw.OnSmartNavClick()
    settle()
    T.eq(get("bars.bar6.visible"), "always", "A on the switch flips it")
    T.eq(P().Frame().padSelect(sw), "Turn off")
    pick.OnSmartNavDeselect()
end)

test("options bars: Totem timers shows only with Totem Bar picked, under its cards; a jump or search to it picks Totem Bar", function()
    for _, class in ipairs({ "WARRIOR", "SHAMAN" }) do
        local DUI = login({ class = class })
        open()
        clickName("main")
        T.falsy(cardNamed("Totem timers"):IsShown(), class .. ": not under Action Bar 1")
        clickName("totem")
        local timers = cardNamed("Totem timers")
        T.truthy(timers:IsShown(), class .. ": with Totem Bar")
        local when = cardNamed("When it shows")
        local order = {}
        for i, c in ipairs(P().PageFrame().cards) do order[c] = i end
        T.truthy(order[timers] > order[when], class .. ": after the bar's own cards")
        clickName("bar2")
        local lit = P().JumpTo({ "totemTimersGap" })
        T.eq(picked(), "totem", class .. ": a jump picks Totem Bar")
        T.eq(#lit, 1); T.truthy(lit[1]:IsShown())
        clickName("bar2")
        local page, key = DUI.Movers.OptionsOf("actionbars.totemtimers")
        P().OpenResult(page, { key })
        T.eq(picked(), "totem", class .. ": unlock mode's Options picks it")
        clickName("bar2")
        local hit
        for _, h in ipairs(DUI.Options.Search("totem timers")) do if h.item.key == "totemTimersSize" then hit = h end end
        T.truthy(hit, class .. ": found with another bar picked")
        T.eq(DUI.Options.Path(hit), "Action bars › Bars · Totem Bar · Totem timers")
    end
end)

test("options bars: the Paging intro doesn't repeat its title; Copy from's row is Another bar, Pick a bar until one is", function()
    login()
    open()
    clickName("bar2")
    for _, row in ipairs(cardNamed("Paging").rows) do
        if row.item.type == "text" and row:IsShown() then
            T.falsy(row.label:GetText():find("^Paging"), "no Paging: again")
        end
    end
    local copy = cardNamed("Copy from")
    T.eq(copy.rows[1].item.label, "Another bar")
    T.eq(copy.rows[1].control.text:GetText(), "Pick a bar")
end)

-- The wheel in unlock mode gives a bar a size of its own, which no row on this
-- page shows: a copy that left it out drew the two bars at different sizes.
test("options bars: Copy the bar takes the size set in unlock mode along, and the spot stays", function()
    local DUI = login()
    local M = DUI.Movers
    open()
    clickName("right")
    M.SetPieceScale("actionbars.right", 0.9)
    local copy = cardNamed("Copy from")
    DUI.DB.Positions()["actionbars.right"] = { point = "CENTER", relPoint = "CENTER", x = 40, y = -210 }
    copy.rows[1].item.set("left")
    copy.rows[2].item.func()
    stub.RunTimers()
    T.eq(M.PieceScale("actionbars.right"), 1, "Bar 4 is drawn as big as Bar 3")
    T.eq(M.PieceScale("actionbars.left"), 1, "the copied bar keeps its own")
    T.deq(DUI.DB.Positions()["actionbars.right"], { point = "CENTER", relPoint = "CENTER", x = 40, y = -210 }, "it stays where it was")

    M.SetPieceScale("actionbars.left", 1.2)
    copy.rows[1].item.set("left")
    copy.rows[2].item.func()
    T.near(M.PieceScale("actionbars.right"), 1.2, 0.001, "a bigger one is copied too")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
