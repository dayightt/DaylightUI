-- Retail's spec portraits: a portrait set to Icon can show the player's spec
-- (UnitSpec.lua finds it), and the Portrait Icons page is a board of every
-- spec, each with an icon of its own (SpecBoard.lua).
local stub = require("stub")
local RW = require("retailworld")

local GAME = { 71, 132355, 72, 132347, 73, 132341 }
local function errors() return tostring(stub.errors[1]) end
local function get(key) return DaylightUI:Get("UnitFrames", key) end
local function set(key, v) DaylightUI:Set("UnitFrames", key, v); stub.RunTimers() end
local function click(b) b:GetScript("OnClick")(b, "LeftButton"); stub.RunTimers() end
local function shown(list)
    local out = {}
    for _, x in ipairs(list) do if x:IsShown() then out[#out + 1] = x end end
    return out
end

-- What the game's tooltip says about a unit: tips[unit] = its lines.
local tips, reads
local function login(opts)
    opts = opts or {}
    tips, reads = {}, 0
    local DUI, ns = stub.Load({ game = "retail", module = true, before = function()
        RW.Player({ class = opts.class or "WARRIOR", spec = opts.spec or 1 })
        C_SpecializationInfo.GetInspectSpecialization = function() return 0 end
        -- The class's name as the client writes it, not its token.
        local class = _G.UnitClass
        _G.UnitClass = function(u)
            local name, token, id = class(u)
            if type(token) == "string" and not issecretvalue(token) then name = token:sub(1, 1) .. token:sub(2):lower() end
            return name, token, id
        end
        local had = _G.C_TooltipInfo
        _G.C_TooltipInfo = { GetUnit = function(u)
            reads = reads + 1
            if not tips[u] then return nil end
            local out = { lines = {} }
            for i, t in ipairs(tips[u]) do out.lines[i] = { leftText = t } end
            return out
        end }
        stub.onReset[#stub.onReset + 1] = function() _G.UnitClass, _G.C_TooltipInfo = class, had end
        if opts.before then opts.before() end
    end })
    stub.RunTimers()
    return DUI, ns
end

local function target(u, lines, wait)
    u.isPlayer, u.health, u.maxHealth = true, 5, 10
    stub.units.target, tips.target = u, lines
    stub.UnitWatch()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    if not wait then stub.RunTimers() end
end
local function iconOf(ns, key) return ns.frames[key].portrait.icon.__texture end

-- Saved data of someone who picked a set of class icons.
local function classIcons(icons)
    local sv = require("release_check").Copy(require("release_data_retail").saved)
    for _, p in pairs(sv.profileData) do
        p.modules = p.modules or {}
        p.modules.UnitFrames = { groupFrames = 34, portraits = { icons = icons or "daylight" } }
    end
    return sv
end

T.test("spec portraits: nothing changes until spec icons are picked, and nobody's spec is looked up", function()
    local DUI, ns = login({ before = function() DaylightUIDB = classIcons() end })
    target({ name = "Jaina", class = "MAGE", guid = "Player-1-A" }, { "Jaina", "Level 90 Human", "Frost Mage" })
    T.eq(iconOf(ns, "player"), DUI.MEDIA .. "class\\warrior.tga")
    T.eq(iconOf(ns, "target"), DUI.MEDIA .. "class\\mage.tga")
    T.eq(reads, 0, "no tooltip read")
    T.eq(#stub.errors, 0, errors())
end)

T.test("spec portraits: your portrait wears your spec's icon and follows a spec change", function()
    local _, ns = login()
    set("portraits.icons", "gamespec")
    T.eq(iconOf(ns, "player"), GAME[2])
    RW.SetSpec(2)
    T.eq(iconOf(ns, "player"), GAME[4])
    -- Mid-fight too: nothing here is protected.
    stub.EnterCombat()
    RW.SetSpec(3)
    T.eq(iconOf(ns, "player"), GAME[6])
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, errors())
end)

T.test("spec portraits: a character with no spec yet shows the class", function()
    local DUI, ns = login({ spec = 5 })
    set("portraits.icons", "daylight")
    set("portraits.specIcons.71", "gamespec")
    T.eq(iconOf(ns, "player"), DUI.MEDIA .. "class\\warrior.tga")
end)

T.test("spec portraits: another player's spec comes from the game's tooltip line", function()
    local DUI, ns = login()
    set("portraits.icons", "gamespec")
    target({ name = "Jaina", class = "MAGE", guid = "Player-1-A" }, { "Jaina", "Fire Mage Fanclub", "Level 90 Human", "Frost Mage" })
    T.eq(iconOf(ns, "target"), 135846, "a guild with a spec in its name isn't the spec")
    -- Remembered: the same player costs no second look.
    local before = reads
    for _ = 1, 20 do stub.FireEvent("UNIT_PORTRAIT_UPDATE", "target") end
    T.eq(reads, before)
    -- They change spec.
    tips.target = { "Jaina", "Level 90 Human", "Arcane Mage" }
    stub.FireEvent("PLAYER_SPECIALIZATION_CHANGED", "target")
    stub.RunTimers()
    T.eq(iconOf(ns, "target"), 135932)
    -- An NPC and a player the tooltip says nothing about.
    target({ name = "Thrall", class = "SHAMAN", guid = "Player-1-B" }, { "Thrall", "Level 90 Orc" })
    T.eq(iconOf(ns, "target"), DUI.MEDIA .. "class\\shaman.tga")
    T.eq(#stub.errors, 0, errors())
end)

T.test("spec portraits: a spec not known yet is looked for again, then left alone", function()
    local _, ns = login()
    set("portraits.icons", "gamespec")
    target({ name = "Jaina", class = "MAGE", guid = "Player-1-A" }, { "Jaina", "Level 90 Human" }, true)
    T.eq(iconOf(ns, "target"), DaylightUI.MEDIA .. "class\\mage.tga", "the class until then")
    tips.target[3] = "Frost Mage"   -- the server's answer lands
    stub.Advance(3)
    stub.RunTimers()
    T.eq(iconOf(ns, "target"), 135846)
    target({ name = "Thrall", class = "SHAMAN", guid = "Player-1-B" }, { "Thrall" })
    for _ = 1, 40 do stub.Advance(3); stub.RunTimers() end
    local before = reads
    for _ = 1, 10 do stub.Advance(3); stub.RunTimers() end
    T.eq(reads, before, "no endless asking")
end)

T.test("spec portraits: an unknown spec is always the class icon of the same look, and changes when it's known", function()
    for set_, dir in pairs({ daylightspec = "", daylightspecbare = "bare\\" }) do
        -- Too low for a spec, then out in the world with one.
        local DUI, ns = login({ spec = 5 })
        set("portraits.icons", set_)
        T.eq(iconOf(ns, "player"), DUI.MEDIA .. "class\\" .. dir .. "warrior.tga", set_)
        RW.SetSpec(1)
        T.eq(iconOf(ns, "player"), DUI.MEDIA .. "class\\spec\\" .. dir .. "warrior-arms.tga", set_)
        -- Someone the game says nothing about yet.
        target({ name = "Jaina", class = "MAGE", guid = "Player-1-A" }, { "Jaina", "Level 90 Human" }, true)
        T.eq(iconOf(ns, "target"), DUI.MEDIA .. "class\\" .. dir .. "mage.tga", set_)
        tips.target[3] = "Frost Mage"
        stub.Advance(3)
        stub.RunTimers()
        T.eq(iconOf(ns, "target"), DUI.MEDIA .. "class\\spec\\" .. dir .. "mage-frost.tga", set_)
        -- A spec Daylight UI has no picture of.
        ns.UF.SPEC_ART[64] = nil
        T.eq((DUI.ClassIcon("MAGE", 64)), DUI.MEDIA .. "class\\" .. dir .. "mage.tga", set_)
        T.eq((DUI.ClassIcon("MAGE", 9999)), DUI.MEDIA .. "class\\" .. dir .. "mage.tga", set_)
        T.eq(#stub.errors, 0, errors())
    end
end)

T.test("spec portraits: a hidden name, class or guid shows what it did before, with no error", function()
    local _, ns = login()
    set("portraits.icons", "gamespec")
    target({ name = "Jaina", class = "MAGE", guid = "Player-1-A" }, { "Jaina", "Level 90 Human", "Frost Mage" })
    stub.SetRestriction("PvPMatch", true)
    stub.EnterCombat()
    target({ name = "Thrall", class = "SHAMAN", guid = "Player-1-B", enemy = true, reaction = 2 }, { "Thrall", "Level 90 Orc", "Elemental Shaman" })
    stub.FireEvent("UNIT_PORTRAIT_UPDATE", "target")
    stub.FireEvent("PLAYER_SPECIALIZATION_CHANGED", "target")
    stub.RunTimers()
    stub.LeaveCombat()
    stub.SetRestriction("PvPMatch", false)
    T.eq(#stub.errors, 0, errors())
    T.truthy(ns.frames.target.portrait:IsShown())
end)

T.test("spec portraits: one spec's pick leaves the others", function()
    local DUI, ns = login()
    set("portraits.icons", "daylight")
    set("portraits.specIcons.72", "gamespec")
    T.eq(iconOf(ns, "player"), DUI.MEDIA .. "class\\warrior.tga", "Arms keeps the class icon")
    RW.SetSpec(2)
    T.eq(iconOf(ns, "player"), GAME[4], "Fury has its own")
    -- A pick for the class is under the spec's own.
    set("portraits.classIcons.WARRIOR", "daylightbare")
    T.eq(iconOf(ns, "player"), GAME[4])
    RW.SetSpec(1)
    T.eq(iconOf(ns, "player"), DUI.MEDIA .. "class\\bare\\warrior.tga")
end)

T.test("spec portraits: Jiberish's spec art for all forty, and the class's own when the pack goes", function()
    local DUI, ns = login({ class = "DEMONHUNTER", spec = 3, before = function() stub.installedAddOns.JiberishIcons = true end })
    set("portraits.icons", "fabledspec")
    local icon = ns.frames.player.portrait.icon
    T.eq(icon.__texture, "Interface\\AddOns\\JiberishIcons\\Media\\Spec\\fabledspecializations.tga")
    T.near((icon:GetTexCoord()), 7 / 8, 0.001, "Devourer, the sheet's fortieth")
    stub.installedAddOns.JiberishIcons = nil
    stub.FireEvent("UNIT_PORTRAIT_UPDATE", "player")
    T.eq(icon.__texture, DUI.MEDIA .. "class\\demonhunter.tga")
end)

T.test("spec portraits: every spec has Daylight UI's own art, with and without its circle", function()
    local DUI, ns = login()
    local n = 0
    for _, token in ipairs(ns.UF.ICON_CLASSES) do
        for _, s in ipairs(ns.UnitSpec.List(token)) do
            n = n + 1
            for style, dir in pairs({ daylightspec = "class\\spec\\", daylightspecbare = "class\\spec\\bare\\" }) do
                local file = ns.UF.ClassIcon(token, style .. ":" .. s.id)
                T.truthy(file:find(DUI.MEDIA .. dir .. token:lower() .. "-", 1, true), file)
                local f = io.open("Media/" .. file:sub(#DUI.MEDIA + 1):gsub("\\", "/"), "rb")
                T.truthy(f, file .. " is there")
                f:close()
            end
        end
    end
    T.eq(n, 40)
    ns.UF.SPEC_ART[72] = nil
    set("portraits.icons", "daylightspec")
    RW.SetSpec(2)
    T.eq(iconOf(ns, "player"), DUI.MEDIA .. "class\\warrior.tga", "a spec with no art shows its class")
end)

T.test("spec portraits: an icon plugin's wrap around the class icons still draws", function()
    local _, ns = login()
    local UF = ns.UF
    UF.ICON_STYLES.cats = "Cats"
    local original = UF.ClassIcon
    UF.ClassIcon = function(token, style, picks)
        local pick = type(picks) == "table" and picks[token]
        if type(pick) == "string" and pick ~= "" then style = pick end
        if style == "cats" then return "cat.png", 0, 1, 0, 1 end
        return original(token, style, picks)
    end
    set("portraits.icons", "gamespec")
    T.eq(iconOf(ns, "player"), GAME[2], "the spec gets past it")
    set("portraits.specIcons.71", "cats")
    T.eq(iconOf(ns, "player"), "cat.png", "and one spec can wear it")
end)

T.test("spec portraits: test mode's players show a spec too", function()
    local DUI, ns = login()
    set("portraits.icons", "gamespec")
    DUI.SetTestMode(true)
    stub.RunTimers()
    T.eq(iconOf(ns, "player"), GAME[2], "yours")
    T.eq(iconOf(ns, "target"), GAME[2], "a sample warrior")
    DUI.SetTestMode(false)
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

local function board(opts)
    local DUI, ns = login(opts)
    DUI.OptionsPanel.Show("UnitFrames.portraits")
    stub.RunTimers()
    return DUI, ns, ns.SpecBoard
end
local function spec(B, id)
    for _, b in ipairs(shown(B.row.board.specs)) do if b.spec == id then return b end end
end
local function byKey(list, key)
    for _, b in ipairs(shown(list)) do if b.key == key then return b end end
end

T.test("spec board: the board shows all 40 specs by class, yours picked", function()
    local _, _, B = board({ class = "MAGE", spec = 3 })
    T.eq(#shown(B.row.board.specs), 40)
    T.eq(#shown(B.row.board.cards), 14, "thirteen classes and the NPCs")
    T.truthy(spec(B, 64).on, "your own spec")
    T.eq(spec(B, 1480).name:GetText(), "Devourer")
    T.rgb({ spec(B, 1480).name:GetTextColor() }, DaylightUI.Style.SpecColor(1480))
    T.eq(#stub.errors, 0, errors())
end)

T.test("spec board: a click opens a spec, its set changes that spec alone", function()
    local DUI, ns, B = board()
    click(spec(B, 72))
    T.eq(B.row.board.title:GetText(), "Fury")
    click(byKey(B.row.board.cells, "gamespec"))
    T.eq(get("portraits.specIcons.72"), "gamespec")
    T.eq(spec(B, 72).icon.__texture, GAME[4])
    T.eq(spec(B, 71).icon.__texture, DUI.MEDIA .. "class\\spec\\warrior-arms.tga")
    T.truthy(byKey(B.row.board.cells, "gamespec").on)
    -- Back to what everyone wears: nothing left saved.
    click(byKey(B.row.board.cells, "daylightspec"))
    T.isnil(get("portraits.specIcons.72"))
    T.eq(get("portraits.icons"), "daylightspec")
    T.eq(iconOf(ns, "player"), DUI.MEDIA .. "class\\spec\\warrior-arms.tga")
end)

T.test("spec board: the button gives every spec of the class what this one wears", function()
    local _, _, B = board()
    click(spec(B, 73))
    click(byKey(B.row.board.cells, "gamespec"))
    click(spec(B, 72))
    click(byKey(B.row.board.cells, "daylightbare"))
    click(spec(B, 73))
    click(B.row.board.every)
    T.eq(get("portraits.classIcons.WARRIOR"), "gamespec")
    T.isnil(get("portraits.specIcons.72"))
    T.isnil(get("portraits.specIcons.73"))
    T.eq(spec(B, 72).icon.__texture, GAME[4])
    T.isnil(get("portraits.classIcons.MAGE"), "the mage keeps theirs")
end)

T.test("spec board: class or spec is one choice, whose icons is another", function()
    local _, _, B = board({ before = function() stub.installedAddOns.JiberishIcons = true end })
    local b = B.row.board
    local function keys(list) local o = {}; for _, x in ipairs(shown(list)) do o[#o + 1] = x.key end; return table.concat(o, " ") end
    T.eq(keys(b.shows), "class spec")
    T.truthy(byKey(b.shows, "spec").on, "where a new player starts")
    click(byKey(b.shows, "class"))
    T.eq(get("portraits.icons"), "daylight")
    T.eq(#shown(b.classes), 14, "a tile per class and the NPCs")
    for _, s in ipairs(b.specs) do T.falsy(s:IsVisible()) end
    T.isnil(byKey(b.chips, "gamespec"), "no spec icons among the class sets")
    click(byKey(b.chips, "fabledrealm"))
    click(byKey(b.shows, "spec"))
    T.eq(get("portraits.icons"), "daylightspec", "the spec set they had")
    T.eq(keys(b.chips), "daylightspec daylightspecbare gamespec fabledspec", "only sets that draw specs")
    T.truthy(byKey(b.chips, "daylightspec").on)
    -- Back gives the class set they had. Clicking the one that's on changes nothing.
    click(byKey(b.shows, "class"))
    T.eq(get("portraits.icons"), "fabledrealm")
    set("portraits.specIcons.72", "daylight")
    click(byKey(b.shows, "class"))
    T.eq(get("portraits.specIcons.72"), "daylight")
    set("portraits.specIcons.72", nil)
end)

T.test("spec board: someone on class icons goes to the spec icons of the same look", function()
    for was, want in pairs({ daylight = "daylightspec", daylightbare = "daylightspecbare", game = "gamespec", fabledcore = "fabledspec" }) do
        local _, _, B = board({ before = function()
            stub.installedAddOns.JiberishIcons = true
            DaylightUIDB = classIcons(was)
        end })
        T.eq(get("portraits.icons"), was)
        click(byKey(B.row.board.shows, "spec"))
        T.eq(get("portraits.icons"), want)
    end
end)

T.test("spec board: a set for everyone goes over every pick", function()
    local _, _, B = board()
    set("portraits.specIcons.72", "daylightbare")
    set("portraits.classIcons.MAGE", "game")
    T.falsy(byKey(B.row.board.chips, "daylightspec").on, "not everyone wears it now")
    click(byKey(B.row.board.chips, "gamespec"))
    T.eq(get("portraits.icons"), "gamespec")
    T.isnil(get("portraits.specIcons.72"))
    T.isnil(get("portraits.classIcons.MAGE"))
    T.truthy(byKey(B.row.board.chips, "gamespec").on)
end)

T.test("spec board: the NPCs card picks Daylight UI's icons or a plugin's", function()
    local DUI, _, B = board()
    DUI.API.For("Girls").AddNpcPortraits("girls", { label = "Girls", friendly = "f.png", foes = "s.png", size = 256 })
    stub.RunTimers()
    click(B.row.board.cards[14])
    T.falsy(B.row.board.every:IsShown(), "no class to give it to")
    click(byKey(B.row.board.cells, "Girls:girls"))
    T.eq(get("portraits.npcLook"), "Girls:girls")
end)

T.test("spec board: a plugin's class icons can go on one spec", function()
    local DUI, ns, B = board()
    DUI.API.For("Cats").AddClassIcons("cats", { label = "Cats", icons = { WARRIOR = "Interface\\AddOns\\Cats\\w.png" } })
    stub.RunTimers()
    click(spec(B, 71))
    click(byKey(B.row.board.cells, "Cats:cats"))
    T.eq(iconOf(ns, "player"), "Interface\\AddOns\\Cats\\w.png")
    T.eq(spec(B, 72).icon.__texture, DUI.MEDIA .. "class\\spec\\warrior-fury.tga")
end)

T.test("spec board: 40 plugin sets stay inside the page, which grows to hold them", function()
    local DUI, _, B = board()
    local before = B.row:GetHeight()
    local me = DUI.API.For("Cats")
    for i = 1, 40 do me.AddClassIcons("c" .. i, { label = "Cats " .. i, icons = { WARRIOR = "w.png" } }) end
    stub.RunTimers()
    local w = DUI.OptionsPanel.ContentWidth()
    T.truthy(B.row:GetHeight() > before)
    local board = B.row.board
    T.truthy(board.drawerX + board.drawer:GetWidth() <= w + 0.5, "the drawer inside")
    for _, list in ipairs({ board.cells, board.chips }) do
        local room = list == board.cells and board.drawer:GetWidth() or w
        for _, b in ipairs(shown(list)) do
            local _, _, _, x = b:GetPoint(1)
            T.truthy(x + b:GetWidth() <= room + 0.5)
        end
    end
end)

T.test("spec board: Reset page and search work, and it opens and picks in a fight", function()
    local DUI, _, B = board()
    stub.EnterCombat()
    click(spec(B, 72))
    click(byKey(B.row.board.cells, "gamespec"))
    T.eq(get("portraits.specIcons.72"), "gamespec")
    stub.LeaveCombat()
    T.truthy(DUI.OptionsPanel.ResetButton():IsShown())
    DUI.Options.ResetPage(DUI.Options.GetPage("UnitFrames.portraits"))
    T.isnil(get("portraits.specIcons.72"))
    for _, words in ipairs({ "spec icon", "class icons", "npc portraits" }) do
        local hit
        for _, x in ipairs(DUI.Options.Search(words)) do if x.item.label == "Portrait icons" then hit = true end end
        T.truthy(hit, words)
    end
    DUI.OptionsPanel.Search("portrait")
    stub.RunTimers()
    T.eq(#shown(B.row.board.specs), 40, "found by search it works the same")
    T.eq(#stub.errors, 0, errors())
end)

-- ---------------------------------------------------------------------
-- Everywhere else a class icon shows
-- ---------------------------------------------------------------------

local PW = require("panelworld")
local function everywhere(load, before)
    tips, reads = {}, 0
    local opts = { game = "retail", module = true, before = function()
        if load.infopanel then
            local guid = _G.UnitGUID
            PW.world()
            stub.onReset[#stub.onReset + 1] = function() _G.UnitGUID = guid end
        end
        RW.Player({ class = "WARRIOR", spec = 1 })
        local had = _G.C_TooltipInfo
        _G.C_TooltipInfo = { GetUnit = function(u)
            reads = reads + 1
            local out = { lines = {} }
            for i, t in ipairs(tips[u] or {}) do out.lines[i] = { leftText = t } end
            return out
        end }
        stub.onReset[#stub.onReset + 1] = function() _G.C_TooltipInfo = had end
        if before then before() end
    end }
    for k, v in pairs(load) do opts[k] = v end
    local DUI, ns = stub.Load(opts)
    stub.RunTimers()
    if load.infopanel then
        DUI:Set("InfoPanel", "meter.enabled", true)
        stub.RunTimers()
        PW.settle()
    end
    return DUI, ns
end

T.test("spec icons: a class icon asked for with a spec, a unit or a guid", function()
    local DUI = everywhere({})
    stub.units.party1 = { name = "Jaina", class = "MAGE", guid = "Player-1-A", isPlayer = true, party = true }
    tips.party1 = { "Jaina", "Level 90 Human", "Frost MAGE" }
    set("portraits.icons", "daylight")
    reads = 0
    T.eq((DUI.ClassIcon("MAGE", "party1")), DUI.MEDIA .. "class\\mage.tga", "class icons picked: no spec")
    T.eq(reads, 0, "and nobody looked up")
    set("portraits.icons", "gamespec")
    T.eq((DUI.ClassIcon("MAGE", 62)), 135932)
    T.eq((DUI.ClassIcon("MAGE", "party1")), 135846)
    T.eq((DUI.ClassIcon("MAGE", "Player-1-A")), 135846)
    T.eq((DUI.ClassIcon("WARRIOR", UnitGUID("player"))), GAME[2])
    T.eq((DUI.ClassIcon("MAGE", 71)), DUI.MEDIA .. "class\\mage.tga", "another class's spec isn't theirs")
    T.eq((DUI.ClassIcon("MAGE")), DUI.MEDIA .. "class\\mage.tga")
    T.eq((DUI.ClassIcon("MAGE", stub.Secret("party1"))), DUI.MEDIA .. "class\\mage.tga")
    T.eq(DUI.SpecByName("MAGE", "Frost"), 64)
    T.isnil(DUI.SpecByName("MAGE", "Arms"))
    -- Gone out of reach: what was seen of them.
    stub.units.party1 = nil
    T.eq((DUI.ClassIcon("MAGE", "Player-1-A")), 135846)
    T.eq(#stub.errors, 0, errors())
end)

T.test("spec icons: a meter shows everyone's spec, in a fight too", function()
    local DUI = everywhere({ infopanel = true })
    local M = stub.infopanel.Meter
    stub.meter.sources = {
        { name = "Kaladin", classFilename = "WARRIOR", specIconID = GAME[4], totalAmount = 30, isLocalPlayer = false, sourceGUID = "Player-9" },
        { name = "Me", classFilename = "WARRIOR", specIconID = GAME[2], totalAmount = 20, isLocalPlayer = true, sourceGUID = UnitGUID("player") },
        { name = "Wolf", classFilename = "", specIconID = 0, totalAmount = 10, isLocalPlayer = false } }
    local function icon(i) return M.rows[i].icon.__texture end
    set("portraits.icons", "daylight")
    M.Draw()
    T.eq(icon(1), DUI.MEDIA .. "class\\warrior.tga", "class icons: as before")
    set("portraits.icons", "gamespec")
    stub.EnterCombat()
    M.Draw()
    T.truthy(issecretvalue(icon(1)), "the game's own icon, drawn without a look at it")
    T.eq(icon(2), GAME[2], "yours is known")
    T.falsy(M.rows[3].icon:IsShown(), "a mob has none")
    stub.LeaveCombat()
    -- Back to class icons: nothing of the spec stays.
    set("portraits.icons", "daylight")
    M.Draw()
    T.eq(icon(1), DUI.MEDIA .. "class\\warrior.tga")
    T.eq(#stub.errors, 0, errors())
end)

T.test("spec icons: a meter's row follows your change of spec", function()
    local DUI = everywhere({ infopanel = true })
    set("portraits.icons", "gamespec")
    local M = stub.infopanel.Meter
    local guid = UnitGUID("player")
    stub.meter.sources = { { name = "Me", classFilename = "WARRIOR", totalAmount = 20, isLocalPlayer = true, sourceGUID = guid } }
    M.Draw()
    T.eq(M.rows[1].icon.__texture, GAME[2])
    local had = C_SpecializationInfo.GetSpecialization
    C_SpecializationInfo.GetSpecialization = function() return 2 end
    stub.FireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    M.Draw()
    C_SpecializationInfo.GetSpecialization = had
    T.eq(M.rows[1].icon.__texture, GAME[4])
end)

T.test("spec icons: test mode's meter shows specs, not one class icon for all", function()
    local DUI = everywhere({ infopanel = true })
    set("portraits.icons", "gamespec")
    DUI.SetTestMode(true)
    stub.RunTimers()
    local M = stub.infopanel.Meter
    M.Draw()
    T.eq(M.rows[1].icon.__texture, GAME[2])
    DUI.SetTestMode(false)
end)

T.test("spec icons: a friendly player's name plate wears their spec, cut round", function()
    local np
    local DUI = everywhere({ nameplates = true }, function()
        _G.C_NamePlate = { GetNamePlateForUnit = function(unit)
            if not stub.units[unit] then return nil end
            if np then return np end
            np = CreateFrame("Frame", "NamePlate2", UIParent)
            np.UnitFrame = CreateFrame("Button", nil, np)
            np.UnitFrame.castBar = CreateFrame("StatusBar", nil, np.UnitFrame)
            np.UnitFrame.name = np.UnitFrame:CreateFontString(nil, "OVERLAY")
            function np:CanChangeHitTestPoints() return true end
            function np:SetAllHitTestPoints() end
            function np:SetHitTestPoints() end
            function np:ClearAllHitTestPoints() end
            function np:SetStackingBoundsFrame() end
            return np
        end }
    end)
    DUI:Set("Nameplates", "friendly.classIcon", "before")
    stub.units.nameplate2 = { name = "Jaina", class = "MAGE", guid = "Player-1-A", isPlayer = true, reaction = 5, friendly = true, health = 5, maxHealth = 10 }
    tips.nameplate2 = { "Jaina", "Level 90 Human", "Frost MAGE" }
    set("portraits.icons", "gamespec")
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate2")
    stub.RunTimers()
    local p = stub.nameplates.Manager.byUnit.nameplate2
    T.eq(p.classIcon.icon.__texture, 135846)
    T.eq(p.classIcon.icon:GetNumMaskTextures(), 1)
    tips.nameplate2[3] = "Fire MAGE"
    stub.FireEvent("PLAYER_SPECIALIZATION_CHANGED", "nameplate2")
    stub.RunTimers()
    T.eq(p.classIcon.icon.__texture, 135810, "and follows a change")
    set("portraits.icons", "daylight")
    stub.RunTimers()
    T.eq(p.classIcon.icon.__texture, DUI.MEDIA .. "class\\mage.tga", "class icons picked again")
    T.eq(p.classIcon.icon:GetNumMaskTextures(), 0, "which are round by themselves")
    T.eq(#stub.errors, 0, errors())
end)

T.test("spec icons: a group finder listing knows its leader's and members' specs", function()
    local DUI = everywhere({})
    local people = { { name = "Jaina", classFilename = "MAGE", specName = "Frost", assignedRole = "DAMAGER", level = 90, isLeader = true },
                     { name = "Thrall", classFilename = "SHAMAN", specName = nil, assignedRole = "HEALER", level = 90 } }
    local had = _G.C_LFGList
    _G.C_LFGList = setmetatable({
        GetSearchResultInfo = function() return { numMembers = 2, activityIDs = { 1 }, leaderName = "Jaina" } end,
        GetSearchResultPlayerInfo = function(_, i) return people[i] end,
        GetSearchResultMemberCounts = function() return {} end,
    }, { __index = had })
    stub.onReset[#stub.onReset + 1] = function() _G.C_LFGList = had end
    local r = stub.lfg.Data.Result(7)
    T.eq(r.leader.spec, 64)
    T.isnil(r.members[2].spec)
    set("portraits.icons", "gamespec")
    T.eq((DUI.ClassIcon(r.leader.class, r.leader.spec)), 135846)
end)

T.test("spec icons: a hidden class or spec name gives no icon or the class's, never an error", function()
    local DUI = everywhere({})
    set("portraits.icons", "gamespec")
    local hidden = stub.Secret("MAGE")
    -- The game's type() names what is inside a secret, and a secret can't key a table.
    local realType, List, asked = _G.type, DUI:GetModule("UnitFrames").ns.UnitSpec.List, false
    _G.type = function(v)
        if realType(v) == "table" and rawget(v, "__secret") == true
            and not debug.getinfo(2, "S").source:find("stub.lua", 1, true) then return realType(rawget(v, "__value")) end
        return realType(v)
    end
    DUI:GetModule("UnitFrames").ns.UnitSpec.List = function(token) asked = asked or issecretvalue(token); return List(token) end
    stub.onReset[#stub.onReset + 1] = function() _G.type = realType end
    T.isnil(DUI.SpecByName("MAGE", stub.Secret("Frost")))
    T.isnil(DUI.SpecByName(hidden, "Frost"))
    T.isnil(DUI.SpecByName(nil, "Frost"))
    T.isnil((DUI.ClassIcon(hidden, 64)))
    T.eq((DUI.ClassIcon("MAGE", nil)), DUI.MEDIA .. "class\\mage.tga", "a friend who is offline")
    T.eq((DUI.ClassIcon("MAGE", stub.Secret(64))), DUI.MEDIA .. "class\\mage.tga")
    _G.type = realType
    T.falsy(asked, "a hidden class never looked up")
    T.eq(#stub.errors, 0, errors())
end)
