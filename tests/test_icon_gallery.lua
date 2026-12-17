local stub = require("stub")

-- The portrait icon gallery (Unit Frames > Look > Portrait icons): every set
-- of class icons and NPC portraits in one window, mixed class by class.

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local function login(before)
    local DUI, ns = stub.Load({ module = true, before = before })
    local G = ns.IconGallery
    -- The page on this view.
    function G.Open(view)
        DUI.OptionsPanel.Show("UnitFrames.portraits")
        G.Show(view)
    end
    return DUI, ns, G
end
local function withPack() stub.installedAddOns.JiberishIcons = true end
local function get(key) return DaylightUI:Get("UnitFrames", key) end
local function click(b) b:GetScript("OnClick")(b, "LeftButton") end
local function shown(list)
    local out = {}
    for _, x in ipairs(list) do if x:IsShown() then out[#out + 1] = x end end
    return out
end
local function byKey(list, key)
    for _, c in ipairs(shown(list)) do if c.key == key then return c end end
end
local function card(G, key) return byKey(G.cards, key) end
local function cell(G, key) return byKey(G.cells, key) end
local function iconOf(c, token)
    for _, b in ipairs(c.icons) do if b.token == token then return b end end
end

-- A pack the way today's icon plugins add one: straight into the lists.
local function oldStyle(ns, key, label, folder)
    local UF = ns.UF
    UF.ICON_STYLES[key] = label
    UF.ICON_BUILT_IN[key] = true
    UF.ICON_STYLE_ORDER[#UF.ICON_STYLE_ORDER + 1] = key
    local original = UF.ClassIcon
    UF.ClassIcon = function(token, style, picks)
        local pick = type(picks) == "table" and picks[token]
        if type(pick) == "string" and pick ~= "" then style = pick end
        if style == key then return "Interface\\AddOns\\" .. folder .. "\\" .. token:lower() .. ".png", 0, 1, 0, 1 end
        return original(token, style, picks)
    end
end

local function classIcons(name, key, label, icons)
    if not icons then
        icons = {}
        for _, t in ipairs(CLASSES) do icons[t] = "Interface\\AddOns\\" .. name .. "\\" .. t:lower() .. ".png" end
    end
    return DaylightUI.API.For(name).AddClassIcons(key, { label = label, icons = icons })
end

T.test("icon gallery: 40 icon sets stay inside the page, which grows to hold them", function()
    local DUI, ns, G = login(withPack)
    G.Open("all")
    local before = G.row:GetHeight()
    for i = 1, 40 do oldStyle(ns, "p" .. i, "Pack " .. i, "BigPack") end
    DUI.OptionsPanel.Refresh()
    T.eq(#G.tiles, 11, "all, nine classes and the NPCs")
    T.eq(#shown(G.cards), #ns.UF.ICON_STYLE_ORDER)
    T.truthy(G.row:GetHeight() > before + 1000, "the page scrolls")
    local last = 0
    for _, c in ipairs(shown(G.cards)) do
        local _, _, _, x, y = c:GetPoint(1)
        T.truthy(x + c:GetWidth() <= DUI.OptionsPanel.ContentWidth() + 0.5, "no card past the edge")
        last = math.max(last, c:GetHeight() - y)
    end
    T.truthy(last <= G.body:GetHeight(), "the last one is inside")
end)

-- Search shows the row too, among other pages' cards in columns, and the
-- page keeps a row of its own.
T.test("icon gallery: found by search it has the whole width to itself, and the page still works after", function()
    local DUI, _, G = login(withPack)
    local P, W = DUI.OptionsPanel, DUI.Widgets
    G.Open("all")
    local page = G.row
    P.Search("portrait")
    local res, row = P.Results(), nil
    for _, r in ipairs(res.shown) do if r.item.label == "Portrait icons" then row = r end end
    T.truthy(row, "among the results")
    local mine = row:GetParent()
    local _, _, _, _, top = mine:GetPoint(1)
    T.near(mine:GetWidth(), res:GetWidth(), 1, "its block spans the columns")
    for _, b in ipairs(res.blocks) do
        if b:IsShown() and b ~= mine then
            local _, _, _, _, y = b:GetPoint(1)
            T.truthy(y - b:GetHeight() >= top or y <= top - mine:GetHeight(), "no other block beside or under it")
        end
    end
    local function inside(list, what)
        for _, f in ipairs(shown(list)) do
            local _, _, _, x = f:GetPoint(1)
            T.truthy(x + f:GetWidth() <= res:GetWidth() - W.PAD + 0.5, what .. " inside the block")
        end
    end
    inside(G.tiles, "a tile")
    inside(G.cards, "a set")
    -- It answers there.
    click(card(G, "fabled"))
    stub.RunTimers()
    T.eq(get("portraits.icons"), "fabled")
    T.truthy(card(G, "fabled").on, "lit in the results")
    -- Typing in its own box never hides it: that would take the keyboard away.
    local hidden = 0
    row:HookScript("OnHide", function() hidden = hidden + 1 end)
    G.search:SetText("pixels")
    T.eq(#shown(G.cards), 2, "narrowed in the results")
    T.eq(hidden, 0, "shown all along")
    P.Search("")
    T.eq(G.row, page, "the page's own row again")
    T.truthy(page:IsVisible())
    T.eq(string.lower(G.search:GetText()), G.query, "its box says what it is narrowed to")
    G.search:SetText("")
    click(card(G, "daylight"))
    stub.RunTimers()
    T.truthy(card(G, "daylight").on, "lit on the page")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("icon gallery: sets sort under the addon their pictures come from", function()
    local _, ns, G = login(withPack)
    stub.addonMeta.JiberishIcons = { Title = "Jiberish" }
    stub.addonMeta.ChibiPortraits = { Title = "|cff00ff00Chibi Portraits|r (DaylightUI Plugin)" }
    oldStyle(ns, "chibi", "Chibi", "ChibiPortraits")
    G.Open("all")
    local heads = {}
    for _, s in ipairs(shown(G.heads)) do heads[s:GetText()] = true end
    T.truthy(heads["Daylight UI"])
    T.truthy(heads["Chibi Portraits"], "its title, without its colors or the plugin tag")
    T.eq(#shown(G.chips.buttons), 4, "All, Daylight UI, Jiberish, Chibi")
    for _, b in ipairs(G.chips.buttons) do if b.text:GetText() == "Chibi Portraits" then click(b) end end
    T.eq(#shown(G.cards), 1)
    T.truthy(card(G, "chibi"))
end)

T.test("icon gallery: one class's pick leaves the others, and each set lights what is worn of it", function()
    local _, _, G = login(withPack)
    G.Open("MAGE")
    click(cell(G, "fabled"))
    G.Open("ROGUE")
    click(cell(G, "fabledcore"))
    T.eq(get("portraits.classIcons.MAGE"), "fabled")
    T.eq(get("portraits.classIcons.ROGUE"), "fabledcore")
    T.eq(get("portraits.classIcons.PRIEST"), nil)
    T.eq(get("portraits.icons"), "daylight", "the rest stay")
    G.Open("all")
    T.truthy(iconOf(card(G, "fabled"), "MAGE").on, "the worn one is lit")
    T.falsy(iconOf(card(G, "daylight"), "MAGE").on)
    T.truthy(iconOf(card(G, "daylight"), "PRIEST").on)
    T.falsy(card(G, "daylight").on, "not the whole set any more")
end)

T.test("icon gallery: a click anywhere on a set's box gives it to all nine, over mixed picks", function()
    local _, _, G = login(withPack)
    G.Open("MAGE")
    click(cell(G, "fabled"))
    G.Open("all")
    local c = card(G, "fabledrealm")
    for _, b in ipairs(c.icons) do T.falsy(b:IsMouseEnabled(), "the icons let the click through") end
    T.truthy(c:IsMouseEnabled())
    click(c)
    T.eq(get("portraits.icons"), "fabledrealm")
    for _, t in ipairs(CLASSES) do T.eq(get("portraits.classIcons." .. t), nil, t) end
    T.truthy(card(G, "fabledrealm").on, "the whole box lights")
    T.eq(card(G, "fabledrealm").use:GetText(), "In use")
    T.falsy(card(G, "daylight").on)
end)

T.test("icon gallery: a class's own page has its specs and Same as all", function()
    local _, _, G = login(withPack)
    G.Open("WARRIOR")
    T.eq(#shown(G.cards), 0)
    T.truthy(cell(G, "").on, "no pick yet")
    click(cell(G, "spec:72"))
    T.eq(get("portraits.classIcons.WARRIOR"), "spec:72")
    T.truthy(cell(G, "spec:72").on)
    T.isnil(cell(G, "spec:62"), "no mage specs")
    click(cell(G, ""))
    T.eq(get("portraits.classIcons.WARRIOR"), nil)
end)

T.test("icon gallery: without Jiberish, other packs still mix and its sets aren't offered", function()
    local _, ns, G = login()
    oldStyle(ns, "chibi", "Chibi", "ChibiPortraits")
    G.Open("all")
    T.eq(#shown(G.cards), 4, "Daylight UI, Classic, Daylight UI no background, Chibi")
    G.Show("MAGE")
    click(cell(G, "chibi"))
    T.eq(get("portraits.classIcons.MAGE"), "chibi")
    T.isnil(cell(G, "fabled")); T.isnil(cell(G, "spec:62"))
    T.truthy(cell(G, "chibi").on)
end)

T.test("icon gallery: search narrows the sets, and says when nothing matches", function()
    local _, _, G = login(withPack)
    G.Open("all")
    G.search:SetText("pixels")
    T.eq(#shown(G.cards), 2)
    G.search:SetText("zzz")
    T.eq(#shown(G.cards), 0)
    T.truthy(G.empty:IsShown())
    G.search:SetText("")
    T.falsy(G.empty:IsShown())
end)

T.test("icon gallery: the NPCs tile picks Daylight UI's icons or a plugin's set, and no faces", function()
    local DUI, _, G = login()
    local dir = "Interface\\AddOns\\Girls\\"
    G.Open("npc")
    T.truthy(card(G, "daylight").on, "Daylight UI's icons are on")
    T.isnil(card(G, "2d"), "faces are the frames' own pick")
    T.isnil(card(G, "3d"))
    -- A plugin's set arriving while it's open joins it.
    DUI.API.For("Girls").AddNpcPortraits("girls", { label = "Girls", friendly = dir .. "f.png", foes = dir .. "s.png", size = 256 })
    stub.RunTimers()
    click(card(G, "Girls:girls"))
    T.eq(get("portraits.npcLook"), "Girls:girls")
    T.eq(card(G, "Girls:girls").icons[1].icon.__texture, dir .. "f.png", "friendly first")
    T.eq(card(G, "Girls:girls").icons[2].icon.__texture, dir .. "s.png")
end)

T.test("icon gallery: a player whose Icon frames show NPC faces gets icons by picking a set", function()
    local DUI, _, G = login()
    DUI:Set("UnitFrames", "portraits.npc", false)
    DUI:Set("UnitFrames", "target.npcFace", "3d")
    DUI:Set("UnitFrames", "focus.portrait", "2d")
    DUI:Set("UnitFrames", "focus.npcFace", "icons")
    G.Open("npc")
    T.falsy(card(G, "daylight").on, "no set is in use yet")
    click(card(G, "daylight"))
    T.eq(get("portraits.npc"), true)
    T.truthy(card(G, "daylight").on)
    T.isnil(get("target.npcFace"), "an Icon frame shows the set")
    T.eq(get("focus.npcFace"), "icons", "a 2D frame is left alone")
end)

T.test("icon gallery: opens and picks in a fight", function()
    local _, _, G = login(withPack)
    stub.EnterCombat()
    G.Open("all")
    click(card(G, "fabled"))
    T.eq(get("portraits.icons"), "fabled")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("icon gallery: a set whose addon is gone lights nothing and keeps the pick", function()
    local DUI, _, G = login()
    DUI:Set("UnitFrames", "portraits.icons", "Gone:set")
    DUI:Set("UnitFrames", "portraits.classIcons.MAGE", "gonetoo")
    G.Open("all")
    for _, c in ipairs(shown(G.cards)) do
        T.falsy(c.on)
        for _, b in ipairs(c.icons) do T.falsy(b.on) end
    end
    T.eq(get("portraits.icons"), "Gone:set")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("icon gallery: a setting changed elsewhere shows while it's open", function()
    local DUI, _, G = login(withPack)
    G.Open("all")
    DUI:Set("UnitFrames", "portraits.icons", "fabled")
    stub.RunTimers()
    T.truthy(card(G, "fabled").on)
end)

T.test("icon gallery: its page is under Look in the sidebar, the tiles pick the view, and search finds it", function()
    local DUI, _, G = login()
    local pages = {}
    for _, p in ipairs(DUI.Options.Section("UnitFrames").pages) do pages[#pages + 1] = p.label end
    local at
    for i, name in ipairs(pages) do if name == "Portrait Icons" then at = i end end
    T.eq(pages[at - 1], "Look", "its own page in the sidebar, under Look")
    G.Open("all")
    for i, view in ipairs({ "all", "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID", "npc" }) do
        click(G.tiles[i])
        T.eq(G.view, view)
    end
    for _, words in ipairs({ "class icons", "icon style", "npc portraits", "jiberish" }) do
        local hit
        for _, x in ipairs(DUI.Options.Search(words)) do if x.item.label == "Portrait icons" then hit = true end end
        T.truthy(hit, words)
    end
end)

T.test("icon gallery: Reset page puts all the portrait icons back", function()
    local DUI = login(withPack)
    DUI:Set("UnitFrames", "portraits.icons", "fabled")
    DUI:Set("UnitFrames", "portraits.classIcons.MAGE", "fabledcore")
    DUI:Set("UnitFrames", "portraits.npc", false)
    DUI:Set("UnitFrames", "portraits.npcLook", "3d")
    DUI.OptionsPanel.Show("UnitFrames.portraits")
    T.truthy(DUI.OptionsPanel.ResetButton():IsShown(), "the button is there")
    DUI.Options.ResetPage(DUI.Options.GetPage("UnitFrames.portraits"))
    T.eq(get("portraits.icons"), "daylight")
    T.eq(get("portraits.classIcons.MAGE"), nil)
    T.eq(get("portraits.npc"), true)
    T.eq(get("portraits.npcLook"), "daylight")
end)

-- ---------------------------------------------------------------------
-- me.AddClassIcons: a plugin's set, the promised way
-- ---------------------------------------------------------------------

local function mage() stub.units.player = { name = "Funs", isPlayer = true, class = "MAGE", health = 5, maxHealth = 10 } end

T.test("class icon sets: a plugin's set joins the gallery under its own name and can be mixed", function()
    local DUI, ns, G = login(mage)
    stub.addonMeta.Cats = { Title = "Cat Portraits" }
    T.eq(classIcons("Cats", "cats", "Cats"), true)
    G.Open("all")
    T.truthy(card(G, "Cats:cats"))
    local head
    for _, s in ipairs(shown(G.heads)) do if s:GetText() == "Cat Portraits" then head = true end end
    T.truthy(head, "under the plugin's title")
    G.Show("MAGE")
    click(cell(G, "Cats:cats"))
    stub.RunTimers()
    T.eq(ns.frames.player.portrait.icon.__texture, "Interface\\AddOns\\Cats\\mage.png", "on the frame")
    T.eq((DUI.ClassIcon("MAGE")), "Interface\\AddOns\\Cats\\mage.png", "and everywhere else")
    T.eq((DUI.ClassIcon("ROGUE")), DUI.MEDIA .. "class\\rogue.tga")
end)

T.test("class icon sets: one added after login, or again, redraws the frames and the open gallery", function()
    local DUI, ns, G = login(mage)
    DUI:Set("UnitFrames", "portraits.icons", "Cats:cats")
    stub.RunTimers()
    local icon = ns.frames.player.portrait.icon
    T.eq(icon.__texture, DUI.MEDIA .. "class\\mage.tga", "its plugin isn't here yet")
    G.Open("all")
    classIcons("Cats", "cats", "Cats")
    stub.RunTimers()
    T.eq(icon.__texture, "Interface\\AddOns\\Cats\\mage.png")
    T.truthy(card(G, "Cats:cats").on)
    classIcons("Cats", "cats", "Better cats", { MAGE = "Interface\\AddOns\\Cats\\new.png" })
    stub.RunTimers()
    T.eq(icon.__texture, "Interface\\AddOns\\Cats\\new.png")
    T.eq((DUI.ClassIcon("ROGUE")), DUI.MEDIA .. "class\\rogue.tga", "a class left out keeps Daylight UI's")
    T.eq(#DUI.APIReport.ClassIcons(), 1, "updated, not added twice")
end)

T.test("class icon sets: a plugin sorts its sets into groups, one heading each and one filter chip", function()
    local DUI, _, G = login()
    stub.addonMeta.Cats = { Title = "Cat Portraits (DaylightUI Plugin)" }
    local icons = { MAGE = "Interface\\AddOns\\Cats\\mage.png" }
    local me = DUI.API.For("Cats")
    me.AddClassIcons("a", { label = "Plain", icons = icons })
    me.AddClassIcons("b", { label = "Snow", icons = icons, group = "Winter" })
    me.AddClassIcons("c", { label = "Beach", icons = icons, group = "Summer" })
    me.AddClassIcons("d", { label = "Ice", icons = icons, group = "Winter" })
    G.Open("all")
    local heads, chips = {}, {}
    for _, s in ipairs(shown(G.heads)) do heads[#heads + 1] = s:GetText() end
    T.eq(table.concat(heads, ", "), "Daylight UI, Cat Portraits, Cat Portraits · Winter, Cat Portraits · Summer")
    for _, b in ipairs(shown(G.chips.buttons)) do chips[#chips + 1] = b.text:GetText() end
    T.eq(table.concat(chips, ", "), "All, Daylight UI, Cat Portraits")
    click(G.chips.buttons[3])
    T.eq(#shown(G.cards), 4, "the chip shows every group")
    me.AddNpcPortraits("n", { label = "Kittens", friendly = "f.png", foes = "s.png", size = 64, group = "Winter" })
    G.Open("npc")
    heads = {}
    for _, s in ipairs(shown(G.heads)) do heads[s:GetText()] = true end
    T.truthy(heads["Cat Portraits · Winter"], "NPC sets too")
end)

T.test("class icon sets: an icon on a sheet gives its own corners, and a bad set is refused", function()
    local DUI = login()
    T.eq(classIcons("Cats", "sheet", "Sheet", { MAGE = { "Interface\\AddOns\\Cats\\all.png", 0.25, 0.5, 0, 0.25 } }), true)
    DUI:Set("UnitFrames", "portraits.icons", "Cats:sheet")
    local file, l, r, t, b = DUI.ClassIcon("MAGE")
    T.eq(file, "Interface\\AddOns\\Cats\\all.png")
    T.near(l, 0.25); T.near(r, 0.5); T.near(t, 0); T.near(b, 0.25)
    local me = DUI.API.For("Cats")
    T.eq(me.AddClassIcons("x", { label = "X" }), false, "no icons")
    T.eq(me.AddClassIcons("x", { icons = { MAGE = "a.png" } }), false, "no label")
    T.eq(me.AddClassIcons("x", { label = "X", icons = { MAGE = true } }), false, "no usable icon")
    T.eq(#DUI.APIReport.ClassIcons(), 1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
