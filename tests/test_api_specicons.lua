local stub = require("stub")
local RW = require("retailworld")

-- A picture per spec in a plugin's class icons (DaylightUI.API 1.33, the specs
-- of me.AddClassIcons): what the frames and every other class icon draw, and
-- how such a set stands on the Portrait Icons page. In both games.

local DIR = "Interface\\AddOns\\Cats\\"
local function errors() return tostring(stub.errors[1]) end
local function get(key) return DaylightUI:Get("UnitFrames", key) end
local function set(key, v) DaylightUI:Set("UnitFrames", key, v); stub.RunTimers() end
local function click(b) b:GetScript("OnClick")(b, "LeftButton"); stub.RunTimers() end
local function byKey(list, key)
    for _, x in ipairs(list) do if x:IsShown() and x.key == key then return x end end
end

local function load(game)
    local DUI, ns = stub.Load({ game = game, module = true, before = function()
        if game == "retail" then RW.Player({ class = "WARRIOR", spec = 1 }) end
        stub.addonMeta.Cats = { Title = "Cat Portraits (DaylightUI Plugin)" }
    end })
    stub.RunTimers()
    return DUI, ns, DUI.API.For("Cats")
end
local function add(me, key, icons, specs, group)
    local ok = me.AddClassIcons(key, { label = "Cats", icons = icons, specs = specs, group = group })
    stub.RunTimers()
    return ok
end
local function page(DUI, ns)
    DUI.OptionsPanel.Show("UnitFrames.portraits")
    stub.RunTimers()
    return ns.SpecBoard
end
local function show(B, key) click(byKey(B.row.board.shows, key)) end
local function heads(B)
    local out = {}
    for _, h in ipairs(B.row.board.heads) do if h:IsShown() then out[#out + 1] = h:GetText() end end
    return table.concat(out, ", ")
end

for _, game in ipairs({ "forever", "retail" }) do
    local G = game == "retail" and "retail" or nil

    T.test("spec icons api: a plugin's picture per spec is drawn, " .. game, function()
        local DUI, _, me = load(G)
        T.eq(add(me, "cats", { MAGE = DIR .. "mage.png", ROGUE = DIR .. "rogue.png" },
            { [62] = DIR .. "arcane.png", [63] = { DIR .. "sheet.png", 0.25, 0.5, 0, 0.25 } }), true)
        set("portraits.icons", "spec:Cats:cats")
        T.eq((DUI.ClassIcon("MAGE", 62)), DIR .. "arcane.png")
        local file, l, r, t, b, square = DUI.ClassIcon("MAGE", 63)
        T.eq(file, DIR .. "sheet.png")
        T.near(l, 0.25); T.near(r, 0.5); T.near(t, 0); T.near(b, 0.25)
        T.falsy(square, "a plugin's picture is drawn as it is")
        T.eq((DUI.ClassIcon("MAGE", 64)), DIR .. "mage.png", "a spec left out: the set's class icon")
        T.eq((DUI.ClassIcon("MAGE")), DIR .. "mage.png", "spec not known")
        T.eq((DUI.ClassIcon("WARRIOR", 71)), DUI.MEDIA .. "class\\spec\\warrior-arms.tga", "nothing of the plugin's: Daylight UI's")
        T.eq((DUI.ClassIcon("WARRIOR")), DUI.MEDIA .. "class\\warrior.tga")
        T.eq((DUI.ClassIcon("ROGUE", 62)), DIR .. "rogue.png", "another class's spec counts as not known")
        T.eq(#stub.errors, 0, errors())
    end)

    T.test("spec icons api: with the plugin off, Daylight UI's spec icons show until it's back, " .. game, function()
        local DUI, ns, me = load(G)
        set("portraits.icons", "spec:Cats:cats")
        T.eq((DUI.ClassIcon("MAGE", 62)), DUI.MEDIA .. "class\\spec\\mage-arcane.tga")
        T.eq((DUI.ClassIcon("MAGE")), DUI.MEDIA .. "class\\mage.tga")
        local B = page(DUI, ns)
        T.eq(byKey(B.row.board.shows, "spec").on, true, "still showing specs")
        T.eq(byKey(B.row.board.chips, "daylightspec").on, true)
        add(me, "cats", nil, { [62] = DIR .. "arcane.png" })
        T.eq((DUI.ClassIcon("MAGE", 62)), DIR .. "arcane.png")
        T.eq(byKey(B.row.board.chips, "spec:Cats:cats").on, true, "the open page follows")
        T.eq(#stub.errors, 0, errors())
    end)

    T.test("spec icons api: on the page under Spec, whole, for one spec, or for a class, " .. game, function()
        local DUI, ns, me = load(G)
        set("portraits.icons", "daylight")
        add(me, "cats", { MAGE = DIR .. "mage.png" }, { [62] = DIR .. "arcane.png", [63] = DIR .. "fire.png" }, "Winter")
        add(me, "plain", { MAGE = DIR .. "plain.png" })
        local B = page(DUI, ns)
        T.truthy(byKey(B.row.board.chips, "Cats:cats"))
        T.eq(byKey(B.row.board.chips, "spec:Cats:cats"), nil, "not among the class sets")
        click(byKey(B.row.board.chips, "Cats:cats"))
        show(B, "spec")
        T.eq(get("portraits.icons"), "spec:Cats:cats", "the switch keeps the look")
        T.eq(byKey(B.row.board.chips, "spec:Cats:cats").text:GetText(), "Cats")
        T.eq(byKey(B.row.board.chips, "spec:Cats:plain"), nil, "a set with no spec pictures stays out")
        show(B, "class")
        T.eq(get("portraits.icons"), "Cats:cats")
        show(B, "spec")
        click(byKey(B.row.board.chips, "daylightspec"))
        B.Pick("MAGE", 62)
        stub.RunTimers()
        T.truthy(heads(B):find("Spec icon, Spec icon · Cat Portraits · Winter, Class icon", 1, true), heads(B))
        click(byKey(B.row.board.cells, "spec:Cats:cats"))
        T.eq(get("portraits.specIcons.62"), "spec:Cats:cats")
        T.eq((DUI.ClassIcon("MAGE", 62)), DIR .. "arcane.png")
        T.eq((DUI.ClassIcon("MAGE", 63)), DUI.MEDIA .. "class\\spec\\mage-fire.tga", "that one spec only")
        click(B.row.board.every)
        T.eq((DUI.ClassIcon("MAGE", 63)), DIR .. "fire.png", "every mage spec")
        T.eq(#stub.errors, 0, errors())
    end)

    T.test("spec icons api: a set of spec pictures alone stays out of the class sets, " .. game, function()
        local DUI, ns, me = load(G)
        T.eq(add(me, "only", nil, { [62] = DIR .. "arcane.png" }), true)
        set("portraits.icons", "spec:Cats:only")
        local B = page(DUI, ns)
        show(B, "class")
        T.eq(get("portraits.icons"), "daylight")
        T.eq(byKey(B.row.board.chips, "Cats:only"), nil)
        T.eq(#stub.errors, 0, errors())
    end)

    T.test("spec icons api: a key ending in a number, and sets that are refused, " .. game, function()
        local DUI, _, me = load(G)
        add(me, "2", nil, { [62] = DIR .. "two.png" })
        add(me, "cats:71", nil, { [62] = DIR .. "odd.png" })
        set("portraits.icons", "spec:Cats:2")
        T.eq((DUI.ClassIcon("MAGE", 62)), DIR .. "two.png")
        set("portraits.icons", "spec:Cats:cats:71")
        T.eq((DUI.ClassIcon("MAGE", 62)), DIR .. "odd.png")
        T.eq(add(me, "x", nil, { [62] = true, Arcane = DIR .. "a.png" }), false, "no usable picture")
        T.eq(add(me, "x", {}, {}), false)
        T.eq(#DUI.APIReport.ClassIcons(), 2)
        -- Called again without them, the spec pictures are gone.
        add(me, "2", { MAGE = DIR .. "mage.png" })
        set("portraits.icons", "spec:Cats:2")
        T.eq((DUI.ClassIcon("MAGE", 62)), DIR .. "mage.png")
        T.eq(#stub.errors, 0, errors())
    end)
end

T.test("spec icons api: your own frame wears the plugin's picture and follows a spec change, retail", function()
    local _, ns, me = load("retail")
    add(me, "cats", nil, { [71] = DIR .. "arms.png", [72] = DIR .. "fury.png" })
    set("player.portrait", "class")
    set("portraits.icons", "spec:Cats:cats")
    local icon = ns.frames.player.portrait.icon
    T.eq(icon.__texture, DIR .. "arms.png")
    RW.SetSpec(2)
    T.eq(icon.__texture, DIR .. "fury.png")
    T.eq(#stub.errors, 0, errors())
end)

T.test("spec icons api: on Forever a picture for Guardian is Feral's second one, the bear", function()
    local DUI, ns, me = load()
    add(me, "cats", nil, { [103] = DIR .. "cat.png", [104] = DIR .. "bear.png" })
    set("portraits.icons", "spec:Cats:cats")
    T.eq((DUI.ClassIcon("DRUID", 103)), DIR .. "cat.png")
    local B = page(DUI, ns)
    B.Pick("DRUID", 103)
    stub.RunTimers()
    local bear = byKey(B.row.board.cells, "spec:Cats:cats:104")
    T.eq(bear.name:GetText(), "Bear")
    click(bear)
    T.eq((DUI.ClassIcon("DRUID", 103)), DIR .. "bear.png")
    T.eq(bear.on, true)
    T.eq(#stub.errors, 0, errors())
end)
