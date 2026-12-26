local stub = require("stub")
local BW = require("bookworld")
local IW = require("inspectworld")

-- The Portrait Icons page on Forever: a board of every talent tree, each with
-- an icon of its own (SpecBoard.lua), who wears which (UnitSpec.lua, over the
-- core's Specs.lua), and plugins' icon sets on it. Retail's side is
-- test_retail_portraits.

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local ARMS, FURY, PROT = 132292, 132347, 132341

local function errors() return tostring(stub.errors[1]) end
local function withPack() stub.installedAddOns.JiberishIcons = true end
local function get(key) return DaylightUI:Get("UnitFrames", key) end
local function set(key, v) DaylightUI:Set("UnitFrames", key, v); stub.RunTimers() end
local function click(b) b:GetScript("OnClick")(b, "LeftButton"); stub.RunTimers() end
local function shown(list)
    local out = {}
    for _, x in ipairs(list) do if x:IsShown() then out[#out + 1] = x end end
    return out
end
local function byKey(list, key)
    for _, c in ipairs(shown(list)) do if c.key == key then return c end end
end

local function login(before)
    local DUI, ns = stub.Load({ module = true, before = before })
    stub.RunTimers()
    return DUI, ns
end
local function board(before)
    local DUI, ns = login(before)
    DUI.OptionsPanel.Show("UnitFrames.portraits")
    stub.RunTimers()
    return DUI, ns, ns.SpecBoard
end
local function spec(B, id)
    for _, b in ipairs(shown(B.row.board.specs)) do if b.spec == id then return b end end
end
local function cell(B, key) return byKey(B.row.board.cells, key) end
local function classTile(B, token)
    for _, b in ipairs(shown(B.row.board.classes)) do if b.token == token then return b end end
end
local function chip(B, key) return byKey(B.row.board.chips, key) end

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

-- ---------------------------------------------------------------------
-- Whose spec is what
-- ---------------------------------------------------------------------

local function tree(arms, fury, prot)
    local left = { [BW.ARMS] = arms, [BW.FURY] = fury, [BW.PROT] = prot }
    local nodes = BW.WarriorNodes()
    for _, n in ipairs(nodes) do
        n.rank = nil
        if (left[n.group] or 0) > 0 then n.rank, n.max, left[n.group] = left[n.group], left[n.group], 0 end
    end
    return BW.NewTree({ nodes = nodes })
end
local function someone(n) return { name = "P" .. n, class = "WARRIOR", isPlayer = true, level = 60, health = 5, maxHealth = 10, guid = "Player-90" .. n } end

-- You have the most points in Fury, everyone asked about in Protection.
local clock
local function world(opts)
    local setup = IW.world({})
    local DUI, ns = stub.Load({ module = true, tooltip = opts and opts.tooltip, before = function()
        setup()
        stub.units.target = nil
        stub.units.player.class = "WARRIOR"
        BW.trees[BW.CONFIG], BW.trees[IW.CONFIG] = tree(5, 46, 0), tree(3, 0, 40)
        C_Traits.HasValidInspectData = function() return true end
    end })
    clock = 1000
    _G.GetTime = function() return clock end
    stub.RunTimers()
    return DUI, ns
end
local function wait(s) for _ = 1, s do clock = clock + 1; stub.RunTimers() end end
local function target(n)
    stub.units.target = someone(n)
    stub.UnitWatch()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    wait(4)
end
local function iconOf(ns, key) return ns.frames[key].portrait.icon.__texture end
local function asked() return #IW.Calls("NotifyInspect") end

T.test("forever specs: nothing changes and nobody is inspected until spec icons are picked", function()
    local DUI, ns = world()
    set("portraits.icons", "daylight")
    target(1)
    T.eq(iconOf(ns, "player"), DUI.MEDIA .. "class\\warrior.tga")
    T.eq(iconOf(ns, "target"), DUI.MEDIA .. "class\\warrior.tga")
    T.eq(asked(), 0)
    -- Another set of class icons is no spec either.
    set("portraits.icons", "daylightbare")
    set("portraits.classIcons.WARRIOR", "game")
    wait(20)
    T.eq(asked(), 0)
    set("portraits.icons", "gamespec")
    wait(4)
    T.eq(asked(), 1)
    -- And back off.
    set("portraits.icons", "daylight")
    stub.FireEvent("INSPECT_READY", "Player-901")
    target(2)
    wait(20)
    T.eq(asked(), 1, "class icons again: no more asking")
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever specs: your portrait wears the tree with the most points and follows a respec", function()
    local DUI, ns = world()
    set("portraits.icons", "gamespec")
    T.eq(iconOf(ns, "player"), FURY)
    BW.trees[BW.CONFIG] = tree(40, 11, 0)
    wait(3)
    stub.FireEvent("TRAIT_CONFIG_UPDATED", BW.CONFIG)
    wait(1)
    T.eq(iconOf(ns, "player"), ARMS)
    T.eq(DUI.MySpec(), 71)
    -- As many in two trees, or none spent: the class.
    BW.trees[BW.CONFIG] = tree(20, 20, 0)
    wait(3)
    stub.FireEvent("TRAIT_CONFIG_UPDATED", BW.CONFIG)
    wait(1)
    T.eq(iconOf(ns, "player"), select(1, ns.UF.ClassIcon("WARRIOR", "game")))
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever specs: your target shows the class until the answer comes, then the spec", function()
    local DUI, ns = world()
    set("portraits.icons", "gamespec")
    target(1)
    T.eq(iconOf(ns, "target"), select(1, ns.UF.ClassIcon("WARRIOR", "game")))
    stub.FireEvent("INSPECT_READY", "Player-901")
    stub.RunTimers()
    T.eq(iconOf(ns, "target"), PROT)
    T.eq((DUI.ClassIcon("WARRIOR", "Player-901")), PROT, "a meter's row, a chat")
    -- Gone, then back in a fight, when nobody is asked about.
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq((DUI.ClassIcon("WARRIOR", "Player-901")), PROT)
    stub.EnterCombat()
    local before = asked()
    target(1)
    T.eq(iconOf(ns, "target"), PROT, "remembered")
    target(3)
    T.eq(asked(), before)
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever specs: an unknown spec is always the class icon of the same look, and changes when it's known", function()
    for set_, class in pairs({ daylightspec = "class\\", daylightspecbare = "class\\bare\\" }) do
        local DUI, ns = world()
        set("portraits.icons", set_)
        local want = DUI.MEDIA .. class .. "warrior.tga"
        -- No talent points at all, then two trees even.
        for _, t in ipairs({ { 0, 0, 0 }, { 20, 20, 0 } }) do
            BW.trees[BW.CONFIG] = tree(t[1], t[2], t[3])
            wait(3)
            stub.FireEvent("TRAIT_CONFIG_UPDATED", BW.CONFIG)
            wait(1)
            T.eq(iconOf(ns, "player"), want, set_ .. " " .. t[1])
        end
        -- Someone too far away to ask about, then close.
        target(1)
        T.eq(iconOf(ns, "target"), want, set_)
        stub.FireEvent("INSPECT_READY", "Player-901")
        stub.RunTimers()
        T.eq(iconOf(ns, "target"), DUI.MEDIA .. (class == "class\\" and "class\\spec\\" or "class\\spec\\bare\\") .. "warrior-protection.tga")
        T.eq(#stub.errors, 0, errors())
    end
end)

T.test("forever specs: people around you are known before you click, with talents off in tooltips", function()
    for _, tooltip in ipairs({ false, true }) do
        local DUI, ns = world({ tooltip = tooltip or nil })
        if tooltip then DUI:Set("Tooltip", "showSpec", false) end
        set("portraits.icons", "daylightspec")
        stub.units.nameplate1 = someone(1)
        stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
        wait(4)
        T.eq(asked(), 1)
        stub.FireEvent("INSPECT_READY", "Player-901")
        target(1)
        T.eq(iconOf(ns, "target"), DUI.MEDIA .. "class\\spec\\warrior-protection.tga", "at the click")
        T.eq(asked(), 1, "no second look")
        T.eq(#stub.errors, 0, errors())
    end
end)

T.test("forever specs: a click on someone new shows their icon once, already the right one", function()
    local DUI, ns = world()
    set("portraits.icons", "daylightspec")
    wait(3)
    local p = ns.frames.target.portrait
    p.icon.IsObjectLoaded = function() return true end
    local function click_(n)
        stub.units.target = n and someone(n)
        stub.UnitWatch()
        stub.FireEvent("PLAYER_TARGET_CHANGED")
    end
    local spec_, class = DUI.MEDIA .. "class\\spec\\warrior-protection.tga", DUI.MEDIA .. "class\\warrior.tga"
    click_(1)
    T.eq(asked(), 1, "asked at the click itself")
    T.falsy(p.icon:IsShown(), "no class icon that has to change")
    clock = clock + 0.2
    stub.FireEvent("INSPECT_READY", "Player-901")
    T.truthy(p.icon:IsShown())
    T.eq(p.icon.__texture, spec_)
    T.falsy(p.iconWas and p.iconWas:IsShown(), "nothing swapped")
    T.eq(p.icon:GetAlpha(), 1, "ends fully there")
    -- A picture still loading: the fade waits for it, and a new target ends that wait.
    p.icon.IsObjectLoaded = function() return false end
    wait(3)
    click_(6)
    stub.FireEvent("INSPECT_READY", "Player-906")
    T.eq(p.icon:GetAlpha(), 0)
    for _ = 1, 12 do stub.RunTimers() end
    T.eq(p.icon:GetAlpha(), 1, "a picture that never loads shows anyway")
    wait(3)
    click_(7)
    stub.FireEvent("INSPECT_READY", "Player-907")
    click_(1)
    T.eq(p.icon:GetAlpha(), 1)
    p.icon.IsObjectLoaded = function() return true end
    -- Known people are there at once.
    click_(nil)
    click_(1)
    T.truthy(p.icon:IsShown())
    T.eq(p.icon.__texture, spec_)
    -- No answer: the class, soon.
    wait(3)
    click_(2)
    T.falsy(p.icon:IsShown())
    clock = clock + 1
    stub.RunTimers()
    T.falsy(p.icon:IsShown(), "still on its way")
    clock = clock + 0.6
    stub.RunTimers()
    T.truthy(p.icon:IsShown())
    T.eq(p.icon.__texture, class)
    -- Too far to ask, or in a fight: the class at once.
    wait(10)
    _G.CanInspect = function() return false end
    click_(3)
    T.truthy(p.icon:IsShown(), "too far")
    T.eq(p.icon.__texture, class)
    _G.CanInspect = function() return true end
    wait(10)
    stub.EnterCombat()
    click_(4)
    T.truthy(p.icon:IsShown(), "in a fight")
    T.eq(p.icon.__texture, class)
    stub.LeaveCombat()
    -- Class icons never wait.
    wait(10)
    set("portraits.icons", "daylight")
    click_(5)
    T.truthy(p.icon:IsShown())
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever specs: someone whose talents are known is there at once, also right after someone unknown", function()
    local DUI, ns = world()
    set("portraits.icons", "daylightspec")
    target(1)
    stub.FireEvent("INSPECT_READY", "Player-901")
    wait(3)
    local p, faded = ns.frames.target.portrait, 0
    local fade = DUI.Motion.Fade
    DUI.Motion.Fade = function(region, ...)
        if region == p.icon then faded = faded + 1 end
        return fade(region, ...)
    end
    p.icon.IsObjectLoaded = function() return false end
    for _, before in ipairs({ 2, 0 }) do
        stub.units.target = before > 0 and someone(before) or nil
        stub.UnitWatch()
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        if before > 0 then T.falsy(p.icon:IsShown(), "unknown: waits") end
        stub.units.target = someone(1)
        stub.UnitWatch()
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        T.truthy(p.icon:IsShown())
        T.eq(p.icon.__texture, DUI.MEDIA .. "class\\spec\\warrior-protection.tga")
        T.eq(p.icon:GetAlpha(), 1, "no delay after " .. before)
    end
    T.eq(faded, 0)
    -- An old answer still shows at once while it is asked for again.
    clock = clock + DUI.Specs.FRESH + 10
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(p.icon:IsShown())
    T.eq(p.icon:GetAlpha(), 1)
    DUI.Motion.Fade = fade
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever specs: the class icon stays away too when people nearby were just asked about", function()
    for _, same in ipairs({ true, false }) do
        local DUI, ns = world()
        set("portraits.icons", "daylightspec")
        wait(3)
        stub.units.nameplate1 = someone(1)
        stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
        clock = clock + 0.06
        stub.RunTimers()
        T.eq(asked(), 1)
        clock = clock + 0.05
        local n = same and 1 or 2
        stub.units.target = someone(n)
        stub.UnitWatch()
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        local p = ns.frames.target.portrait
        T.falsy(p.icon:IsShown(), tostring(same))
        clock = clock + 0.3
        stub.RunTimers()
        T.eq(asked(), same and 1 or 2, "the same person isn't asked about twice")
        stub.FireEvent("INSPECT_READY", "Player-90" .. n)
        T.truthy(p.icon:IsShown())
        T.eq(p.icon.__texture, DUI.MEDIA .. "class\\spec\\warrior-protection.tga")
        T.falsy(p.iconWas and p.iconWas:IsShown())
        T.eq(#stub.errors, 0, errors())
    end
end)

T.test("forever specs: the spec fades in over the class icon, a new target is simply there", function()
    local DUI, ns = world()
    set("portraits.icons", "daylightspec")
    local function ghost() local g = ns.frames.target.portrait.iconWas; return g and g:IsShown() and g.__texture or nil end
    target(1)
    T.isnil(ghost(), "a new person doesn't fade")
    stub.FireEvent("INSPECT_READY", "Player-901")
    T.eq(iconOf(ns, "target"), DUI.MEDIA .. "class\\spec\\warrior-protection.tga")
    T.eq(ghost(), DUI.MEDIA .. "class\\warrior.tga", "the class icon under it")
    target(2)
    T.isnil(ghost())
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever specs: one spec's own pick is enough to look people up", function()
    local DUI, ns = world()
    set("portraits.icons", "daylight")
    set("portraits.specIcons.73", "gamespec")
    target(1)
    T.eq(asked(), 1)
    stub.FireEvent("INSPECT_READY", "Player-901")
    stub.RunTimers()
    T.eq(iconOf(ns, "target"), PROT)
    T.eq(iconOf(ns, "player"), DUI.MEDIA .. "class\\warrior.tga", "Fury has no pick")
end)

T.test("forever specs: your own talents are read once, not on every draw", function()
    local DUI = world()
    set("portraits.icons", "gamespec")
    DUI.ClassIcon("WARRIOR", "player")
    local reads, Read = 0, DUI.Book.TalentData.Read
    DUI.Book.TalentData.Read = function(...) reads = reads + 1; return Read(...) end
    for _ = 1, 30 do
        clock = clock + 1
        T.eq((DUI.ClassIcon("WARRIOR", UnitGUID("player"))), FURY)
    end
    DUI.Book.TalentData.Read = Read
    T.eq(reads, 0)
end)

T.test("forever specs: a meter's hidden spec icon is never drawn, an unknown spec is the class", function()
    local DUI, ns = world()
    set("portraits.icons", "gamespec")
    local file = DUI.ClassIcon("MAGE", "Player-77", stub.Secret(0))
    T.falsy(issecretvalue(file))
    T.eq(file, select(1, ns.UF.ClassIcon("MAGE", "game")))
end)

T.test("forever specs: hidden names, classes and guids in a battleground give no error", function()
    local DUI = world()
    set("portraits.icons", "gamespec")
    stub.SetRestriction("PvPMatch", true)
    stub.EnterCombat()
    target(1)
    T.isnil((DUI.ClassIcon(stub.Secret("WARRIOR"), "target")))
    T.eq((DUI.ClassIcon("WARRIOR", stub.Secret("Player-901"))), (DUI.ClassIcon("WARRIOR")))
    stub.LeaveCombat()
    stub.SetRestriction("PvPMatch", false)
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- The board
-- ---------------------------------------------------------------------

T.test("forever board: nine classes with their three trees, Combat among them and no Guardian", function()
    local DUI, ns, B = board()
    T.eq(#shown(B.row.board.specs), 27)
    T.eq(#shown(B.row.board.cards), 10, "nine classes and the NPCs")
    T.eq(spec(B, 260).name:GetText(), "Combat")
    T.isnil(spec(B, 104))
    T.isnil(spec(B, 250), "no Death Knights")
    local first = {}
    for _, t in ipairs(CLASSES) do first[#first + 1] = ns.UnitSpec.List(t)[2].name end
    T.eq(table.concat(first, ", "), "Fury, Protection, Marksmanship, Combat, Holy, Enhancement, Fire, Demonology, Feral")
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever board: a spec's pick is its own, the button gives it to the class, a set to all", function()
    local _, _, B = board(withPack)
    click(spec(B, 72))
    click(cell(B, "fabledcore"))
    T.eq(get("portraits.specIcons.72"), "fabledcore")
    T.isnil(get("portraits.classIcons.WARRIOR"))
    T.truthy(cell(B, "fabledcore").on)
    click(B.row.board.every)
    T.eq(get("portraits.classIcons.WARRIOR"), "fabledcore")
    T.isnil(get("portraits.specIcons.72"))
    T.isnil(get("portraits.classIcons.MAGE"))
    T.falsy(chip(B, "daylightspec").on, "not everyone's any more")
    click(byKey(B.row.board.shows, "class"))
    click(chip(B, "fabledrealm"))
    T.eq(get("portraits.icons"), "fabledrealm")
    T.isnil(get("portraits.classIcons.WARRIOR"))
    T.truthy(chip(B, "fabledrealm").on)
    click(byKey(B.row.board.shows, "spec"))
    click(chip(B, "fabledspec"))
    T.eq(spec(B, 72).icon.__texture, "Interface\\AddOns\\JiberishIcons\\Media\\Spec\\fabledspecializations.tga")
end)

T.test("forever board: Class shows each class once and no specs, Spec shows the specs", function()
    local DUI, _, B = board(withPack)
    T.eq(#shown(B.row.board.specs), 27)
    click(byKey(B.row.board.shows, "class"))
    T.eq(get("portraits.icons"), "daylight")
    local b = B.row.board
    for _, s in ipairs(b.specs) do T.falsy(s:IsVisible(), "no spec under Class") end
    T.eq(#shown(b.classes), 10, "nine classes and the NPCs")
    T.truthy(chip(B, "daylight").on)
    click(classTile(B, "MAGE"))
    T.eq(b.title:GetText(), "Mage")
    T.isnil(cell(B, "daylightspec"), "no spec sets for a class")
    T.falsy(b.every:IsShown())
    T.truthy(cell(B, "daylight").on)
    click(cell(B, "fabledcore"))
    T.eq(get("portraits.classIcons.MAGE"), "fabledcore")
    T.eq((DUI.ClassIcon("MAGE")), "Interface\\AddOns\\JiberishIcons\\Media\\Class\\fabledcore.tga")
    T.eq(classTile(B, "MAGE").icon.__texture, (DUI.ClassIcon("MAGE")))
    -- One of Jiberish's spec pictures for the whole class, as before.
    click(cell(B, "spec:63"))
    T.eq(get("portraits.classIcons.MAGE"), "spec:63")
    T.truthy(cell(B, "spec:63").on)
    -- There and back brings the picks back, both ways.
    click(byKey(b.shows, "spec"))
    T.isnil(get("portraits.classIcons.MAGE"))
    T.eq(#shown(b.specs), 27)
    for _, c in ipairs(b.classes) do T.falsy(c:IsVisible(), "no class tiles under Spec") end
    click(spec(B, 72))
    click(cell(B, "gamespec"))
    click(byKey(b.shows, "class"))
    T.eq(get("portraits.classIcons.MAGE"), "spec:63", "the class pick is back")
    T.isnil(get("portraits.specIcons.72"))
    click(byKey(b.shows, "spec"))
    T.eq(get("portraits.specIcons.72"), "gamespec", "and the spec pick")
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever board: no background is a set of its own, right after DaylightUI, for classes and specs", function()
    local _, _, B = board(withPack)
    local b = B.row.board
    T.eq(b.chips[2].key, "daylightspecbare")
    T.eq(b.chips[2].text:GetText(), "DaylightUI no background")
    click(b.chips[2])
    T.eq(get("portraits.icons"), "daylightspecbare")
    click(byKey(b.shows, "class"))
    T.eq(get("portraits.icons"), "daylightbare", "no background stays no background")
    T.eq(b.chips[2].key, "daylightbare")
    T.eq(b.chips[2].text:GetText(), "DaylightUI no background")
    T.truthy(b.chips[2].on)
end)

T.test("forever board: icons without a background have no dark disc behind them", function()
    local _, _, B = board(withPack)
    click(chip(B, "daylightspec"))
    T.truthy(spec(B, 72).ring:IsShown())
    click(chip(B, "daylightspecbare"))
    T.falsy(spec(B, 72).ring:IsShown())
    T.falsy(B.row.board.portrait.ring:IsShown())
    for _, c in ipairs(B.row.board.cells) do
        if c:IsShown() then T.eq(c.ring:IsShown(), c.key ~= "daylightspecbare" and c.key ~= "daylightbare", c.key) end
    end
    click(chip(B, "daylightspec"))
    T.truthy(spec(B, 72).ring:IsShown())
end)

T.test("forever board: a Feral druid picks the panther or the bear", function()
    local DUI, ns, B = board(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "DRUID", health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local art = UF.SPEC_ART
    UF.SPEC_ART = { [102] = "a.tga", [103] = "panther.tga", [105] = "c.tga" }
    DUI.OptionsPanel.Refresh()
    click(spec(B, 103))
    T.isnil(cell(B, "daylightspec:104"), "not offered without its picture")
    UF.SPEC_ART[104] = "bear.tga"
    set("portraits.icons", "daylightspec")
    T.eq(spec(B, 103).icon.__texture, DUI.MEDIA .. "panther.tga")
    T.eq(cell(B, "daylightspec:104").name:GetText(), "Bear")
    T.eq(cell(B, "daylightspec:104").icon.__texture, DUI.MEDIA .. "bear.tga")
    T.truthy(cell(B, "daylightspec").on)
    click(cell(B, "daylightspec:104"))
    T.truthy(cell(B, "daylightspec:104").on)
    T.falsy(cell(B, "daylightspec").on)
    T.eq(spec(B, 103).icon.__texture, DUI.MEDIA .. "bear.tga")
    T.eq((DUI.ClassIcon("DRUID", 103)), DUI.MEDIA .. "bear.tga", "meters, chat, plates")
    T.eq((DUI.ClassIcon("DRUID", 102)), DUI.MEDIA .. "a.tga", "the other trees keep theirs")
    click(cell(B, "daylightspec"))
    T.eq((DUI.ClassIcon("DRUID", 103)), DUI.MEDIA .. "panther.tga")
    click(spec(B, 102))
    T.isnil(cell(B, "daylightspec:104"), "only Feral has the choice")
    UF.SPEC_ART = art
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever board: a class wearing one of Jiberish's spec pictures from before keeps it", function()
    local DUI, ns, B = board(function()
        withPack()
        stub.units.player = { name = "Me", isPlayer = true, class = "WARRIOR", health = 5, maxHealth = 10 }
    end)
    set("portraits.classIcons.WARRIOR", "spec:72")
    local file, l = DUI.ClassIcon("WARRIOR")
    T.eq(file, "Interface\\AddOns\\JiberishIcons\\Media\\Spec\\fabledspecializations.tga")
    T.near(l, 0)
    T.eq(ns.frames.player.portrait.icon.__texture, file)
    click(spec(B, 72))
    T.truthy(cell(B, "fabledspec").on, "lit as the same picture")
end)

T.test("forever board: found by search it stays inside its block, and the page still works after", function()
    local DUI, _, B = board(withPack)
    local P = DUI.OptionsPanel
    local page = B.row
    P.Search("portrait")
    stub.RunTimers()
    local res, row = P.Results(), nil
    for _, r in ipairs(res.shown) do if r.item.label == "Portrait icons" then row = r end end
    T.truthy(row, "among the results")
    T.eq(B.row, row)
    T.truthy(row.board.drawerX + row.board.drawer:GetWidth() <= res:GetWidth() + 0.5, "the drawer inside")
    click(chip(B, "gamespec"))
    T.eq(get("portraits.icons"), "gamespec")
    T.truthy(chip(B, "gamespec").on, "lit in the results")
    P.Search("")
    stub.RunTimers()
    T.eq(B.row, page, "the page's own row again")
    click(chip(B, "daylightspec"))
    T.truthy(chip(B, "daylightspec").on)
    for _, words in ipairs({ "class icons", "icon style", "npc portraits", "jiberish", "spec icons" }) do
        local hit
        for _, x in ipairs(DUI.Options.Search(words)) do if x.item.label == "Portrait icons" then hit = true end end
        T.truthy(hit, words)
    end
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever board: an old-style pack's sets and Jiberish's stand under their addon's name", function()
    local DUI, ns, B = board(withPack)
    stub.addonMeta.JiberishIcons = { Title = "Jiberish" }
    stub.addonMeta.ChibiPortraits = { Title = "|cff00ff00Chibi Portraits|r (DaylightUI Plugin)" }
    oldStyle(ns, "chibi", "Chibi", "ChibiPortraits")
    DUI.OptionsPanel.Refresh()
    click(spec(B, 62))
    local heads = {}
    for _, h in ipairs(shown(B.row.board.heads)) do heads[#heads + 1] = h:GetText() end
    T.eq(table.concat(heads, ", "), "Spec icon, Class icon, Class icon · Jiberish, Class icon · Chibi Portraits")
    click(cell(B, "chibi"))
    T.eq(spec(B, 62).icon.__texture, "Interface\\AddOns\\ChibiPortraits\\mage.png")
end)

T.test("forever board: without Jiberish its sets aren't offered, and a set that is gone keeps the pick", function()
    local _, _, B = board()
    T.isnil(chip(B, "fabled"))
    T.isnil(cell(B, "fabledspec"))
    set("portraits.icons", "Gone:set")
    set("portraits.classIcons.MAGE", "gonetoo")
    T.falsy(chip(B, "daylight").on, "MAGE has a pick")
    set("portraits.classIcons.MAGE", nil)
    T.truthy(chip(B, "daylight").on, "what everyone really shows is lit")
    click(classTile(B, "ROGUE"))
    T.truthy(cell(B, "daylight").on)
    T.eq(get("portraits.icons"), "Gone:set")
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever board: the NPCs card picks a set, also for frames that showed faces", function()
    local DUI, _, B = board()
    local dir = "Interface\\AddOns\\Girls\\"
    set("portraits.npc", false)
    set("target.npcFace", "3d")
    set("focus.portrait", "2d")
    set("focus.npcFace", "icons")
    DUI.API.For("Girls").AddNpcPortraits("girls", { label = "Girls", friendly = dir .. "f.png", foes = dir .. "s.png", size = 256 })
    stub.RunTimers()
    click(B.row.board.cards[10])
    T.falsy(cell(B, "daylight").on, "no set is in use yet")
    T.isnil(cell(B, "2d"), "faces are the frames' own pick")
    click(cell(B, "Girls:girls"))
    T.eq(get("portraits.npc"), true)
    T.eq(get("portraits.npcLook"), "Girls:girls")
    T.eq(cell(B, "Girls:girls").icon.__texture, dir .. "s.png")
    T.isnil(get("target.npcFace"), "an Icon frame shows the set")
    T.eq(get("focus.npcFace"), "icons", "a 2D frame is left alone")
end)

T.test("forever board: it opens and picks in a fight, and Reset page puts everything back", function()
    local DUI, _, B = board(withPack)
    stub.EnterCombat()
    click(spec(B, 72))
    click(cell(B, "fabled"))
    T.eq(get("portraits.specIcons.72"), "fabled")
    stub.LeaveCombat()
    set("portraits.icons", "fabled")
    set("portraits.classIcons.MAGE", "fabledcore")
    set("portraits.npc", false)
    set("portraits.npcLook", "3d")
    T.truthy(DUI.OptionsPanel.ResetButton():IsShown())
    DUI.Options.ResetPage(DUI.Options.GetPage("UnitFrames.portraits"))
    T.eq(get("portraits.icons"), "daylightspec")
    T.isnil(get("portraits.classIcons.MAGE"))
    T.isnil(get("portraits.specIcons.72"))
    T.eq(get("portraits.npc"), true)
    T.eq(get("portraits.npcLook"), "daylight")
    T.eq(#stub.errors, 0, errors())
end)

T.test("forever board: 40 sets of a plugin fit, the chips wrap and nothing overlaps the board", function()
    local DUI, ns, B = board()
    for i = 1, 40 do oldStyle(ns, "many" .. i, "Portraits " .. i, "ManyPortraits") end
    set("portraits.icons", "daylight")
    click(classTile(B, "WARRIOR"))
    local b = B.row.board
    T.eq(#shown(b.chips), 43)
    local width = b.drawerX + b.drawer:GetWidth()
    T.truthy(width > 500)
    for _, c in ipairs(shown(b.chips)) do
        local _, _, _, x = c:GetPoint()
        T.truthy(x + c:GetWidth() <= width + 0.5, c.key .. " inside")
    end
    T.truthy(cell(B, "many40"))
    local _, _, _, _, y = cell(B, "many40"):GetPoint()
    T.truthy(-y + cell(B, "many40"):GetHeight() <= b.drawer:GetHeight() + 0.5, "the last icon is inside the drawer")
    T.truthy(B.row:GetHeight() >= b.drawer:GetHeight(), "and the page is long enough for it")
end)

T.test("forever board: its page is right under Look in the sidebar", function()
    local DUI = login()
    local pages, at = {}, nil
    for _, p in ipairs(DUI.Options.Section("UnitFrames").pages) do pages[#pages + 1] = p.label end
    for i, name in ipairs(pages) do if name == "Portrait Icons" then at = i end end
    T.eq(pages[at - 1], "Look")
end)

-- ---------------------------------------------------------------------
-- me.AddClassIcons: a plugin's set, the promised way
-- ---------------------------------------------------------------------

local function classIcons(name, key, label, icons)
    if not icons then
        icons = {}
        for _, t in ipairs(CLASSES) do icons[t] = "Interface\\AddOns\\" .. name .. "\\" .. t:lower() .. ".png" end
    end
    return DaylightUI.API.For(name).AddClassIcons(key, { label = label, icons = icons })
end
local function mage() stub.units.player = { name = "Funs", isPlayer = true, class = "MAGE", health = 5, maxHealth = 10 } end

T.test("class icon sets: a plugin's set can go on one class, on the frame and everywhere else", function()
    local DUI, ns, B = board(mage)
    stub.addonMeta.Cats = { Title = "Cat Portraits" }
    set("portraits.icons", "daylight")
    T.eq(classIcons("Cats", "cats", "Cats"), true)
    stub.RunTimers()
    T.truthy(chip(B, "Cats:cats"))
    click(classTile(B, "MAGE"))
    click(cell(B, "Cats:cats"))
    T.eq(ns.frames.player.portrait.icon.__texture, "Interface\\AddOns\\Cats\\mage.png")
    T.eq((DUI.ClassIcon("MAGE")), "Interface\\AddOns\\Cats\\mage.png")
    T.eq((DUI.ClassIcon("ROGUE")), DUI.MEDIA .. "class\\rogue.tga")
end)

T.test("class icon sets: one added after login, or again, redraws the frames and the open page", function()
    local DUI, ns, B = board(mage)
    set("portraits.icons", "Cats:cats")
    local icon = ns.frames.player.portrait.icon
    T.eq(icon.__texture, DUI.MEDIA .. "class\\mage.tga", "its plugin isn't here yet")
    classIcons("Cats", "cats", "Cats")
    stub.RunTimers()
    T.eq(icon.__texture, "Interface\\AddOns\\Cats\\mage.png")
    T.truthy(chip(B, "Cats:cats").on)
    classIcons("Cats", "cats", "Better cats", { MAGE = "Interface\\AddOns\\Cats\\new.png" })
    stub.RunTimers()
    T.eq(icon.__texture, "Interface\\AddOns\\Cats\\new.png")
    T.eq((DUI.ClassIcon("ROGUE")), DUI.MEDIA .. "class\\rogue.tga", "a class left out keeps Daylight UI's")
    T.eq(#DUI.APIReport.ClassIcons(), 1, "updated, not added twice")
end)

T.test("class icon sets: a plugin sorts its sets into groups, one heading each", function()
    local DUI, _, B = board()
    stub.addonMeta.Cats = { Title = "Cat Portraits (DaylightUI Plugin)" }
    local icons = { MAGE = "Interface\\AddOns\\Cats\\mage.png" }
    local me = DUI.API.For("Cats")
    me.AddClassIcons("a", { label = "Plain", icons = icons })
    me.AddClassIcons("b", { label = "Snow", icons = icons, group = "Winter" })
    me.AddClassIcons("c", { label = "Beach", icons = icons, group = "Summer" })
    me.AddClassIcons("d", { label = "Ice", icons = icons, group = "Winter" })
    stub.RunTimers()
    click(spec(B, 62))
    local heads = {}
    for _, h in ipairs(shown(B.row.board.heads)) do heads[#heads + 1] = h:GetText() end
    T.eq(table.concat(heads, ", "), "Spec icon, Class icon, Class icon · Cat Portraits, Class icon · Cat Portraits · Winter, Class icon · Cat Portraits · Summer")
    me.AddNpcPortraits("n", { label = "Kittens", friendly = "f.png", foes = "s.png", size = 64, group = "Winter" })
    stub.RunTimers()
    click(B.row.board.cards[10])
    heads = {}
    for _, h in ipairs(shown(B.row.board.heads)) do heads[h:GetText()] = true end
    T.truthy(heads["Cat Portraits · Winter"], "NPC sets too")
end)

T.test("class icon sets: a plugin's spec pictures look your target up, and wait for the answer", function()
    local DUI, ns = world()
    DUI.API.For("Cats").AddClassIcons("cats", { label = "Cats",
        icons = { WARRIOR = "Interface\\AddOns\\Cats\\warrior.png" }, specs = { [73] = "Interface\\AddOns\\Cats\\prot.png" } })
    set("portraits.icons", "spec:Cats:cats")
    wait(3)
    local icon = ns.frames.target.portrait.icon
    icon.IsObjectLoaded = function() return true end
    stub.units.target = someone(1)
    stub.UnitWatch()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(asked(), 1)
    T.falsy(icon:IsShown(), "no class icon that has to change")
    clock = clock + 0.2
    stub.FireEvent("INSPECT_READY", "Player-901")
    T.truthy(icon:IsShown())
    T.eq(icon.__texture, "Interface\\AddOns\\Cats\\prot.png")
    T.eq(iconOf(ns, "player"), "Interface\\AddOns\\Cats\\warrior.png", "Fury has no picture of its own")
    T.eq(#stub.errors, 0, errors())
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
