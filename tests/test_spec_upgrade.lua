local stub = require("stub")
local Check = require("release_check")
local RW = require("retailworld")

-- What happens to a player from the last release when spec icons become the
-- start for new profiles. Forever: they keep their icons and are asked once.
-- Retail: Daylight UI's class icons turn into its spec icons, once, and a
-- player on another addon's icons, 2D or 3D keeps those and is asked once.
-- Someone with no portraits at all isn't asked in either game.

local DATA = { forever = require("release_data"), retail = require("release_data_retail") }
local GAME = { retail = "retail" }

local function get(key) return DaylightUI:Get("UnitFrames", key) end
local function errors() return tostring(stub.errors[1]) end

-- Logs in on saved data from the last release. change(uf) = what the player
-- had picked in it, uf the unit frames' saved table.
local function login(game, change, sv, noPack)
    sv = sv or Check.Copy(DATA[game].saved)
    if change then
        for _, p in pairs(sv.profileData) do
            p.modules = p.modules or {}
            p.modules.UnitFrames = p.modules.UnitFrames or {}
            change(p.modules.UnitFrames)
        end
    end
    local DUI, ns = stub.Load({ module = true, game = GAME[game], before = function()
        stub.installedAddOns.JiberishIcons = not noPack and true or nil
        if game == "retail" then RW.Player({ class = "WARRIOR", spec = 1 }) else stub.units.player = { name = "Me", isPlayer = true, class = "WARRIOR", health = 5, maxHealth = 10 } end
        if sv ~= "new" then _G.DaylightUIDB = Check.Copy(sv) end
    end })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)   -- every login has one
    stub.RunTimers()
    return DUI, ns
end
local function saveAndQuit()
    stub.FireEvent("PLAYER_LOGOUT")
    return Check.Copy(_G.DaylightUIDB)
end
local function asked(DUI)
    local q = DUI.Widgets.Asking()
    return q ~= nil and q.key == "specIcons"
end
local function shownSpecs()
    local names = {}
    for _, b in ipairs(DaylightUIAsk.preview.specs) do if b:IsShown() then names[#names + 1] = b.name:GetText() end end
    return names
end
local function waitForAsk(DUI)
    stub.Dismiss()
    if DaylightUIInstaller then DaylightUIInstaller:Hide() end   -- the setup guide
    for _ = 1, 4 do stub.RunTimers() end
    return asked(DUI)
end

for _, game in ipairs({ "forever", "retail" }) do
    T.test("spec icons for new players, " .. game .. ": a brand new profile starts with them, nobody is asked", function()
        local DUI = login(game, nil, "new")
        T.eq(get("portraits.icons"), "daylightspec")
        T.falsy(waitForAsk(DUI))
        T.eq((DUI.ClassIcon("WARRIOR", 71)), DUI.MEDIA .. "class\\spec\\warrior-arms.tga")
        T.eq((DUI.ClassIcon("WARRIOR")), DUI.MEDIA .. "class\\warrior.tga", "an unknown spec is the class")
        T.eq(#stub.errors, 0, errors())
    end)
end

-- ---------------------------------------------------------------------
-- Forever
-- ---------------------------------------------------------------------

T.test("spec icons upgrade, forever: a player keeps every icon, and No changes nothing", function()
    for _, was in ipairs({ "untouched", "daylightbare", "game", "fabled" }) do
        local DUI = login("forever", function(uf)
            if was ~= "untouched" then uf.portraits = { icons = was, classIcons = { MAGE = "fabledcore" } } end
        end)
        local icons = was == "untouched" and "daylight" or was
        T.eq(get("portraits.icons"), icons, was)
        T.truthy(waitForAsk(DUI), was .. ": asked")
        local before = Check.Values(DUI)
        DUI.Widgets.Answer(false)
        stub.RunTimers()
        T.deq(Check.Values(DUI), before, was .. ": No")
        -- Not asked again, and still the same next time.
        DUI = login("forever", nil, saveAndQuit())
        T.falsy(waitForAsk(DUI), was .. ": once")
        T.eq(get("portraits.icons"), icons, was .. ": next login")
        T.eq(#stub.errors, 0, errors())
    end
end)

T.test("spec icons upgrade, forever: Escape changes nothing either", function()
    local DUI = login("forever")
    T.truthy(waitForAsk(DUI))
    DUI.Widgets.CloseAsk()
    stub.RunTimers()
    T.eq(get("portraits.icons"), "daylight")
    DUI = login("forever", nil, saveAndQuit())
    T.falsy(waitForAsk(DUI))
    T.eq(get("portraits.icons"), "daylight")
end)

T.test("spec icons upgrade, forever: Yes turns them on, borderless for borderless, and a class pick goes", function()
    for was, want in pairs({ daylight = "daylightspec", daylightbare = "daylightspecbare", fabled = "daylightspec" }) do
        local DUI = login("forever", function(uf) uf.portraits = { icons = was, classIcons = { WARRIOR = "fabledcore" } } end)
        T.truthy(waitForAsk(DUI))
        local dir = was == "daylightbare" and "class\\spec\\bare\\" or "class\\spec\\"
        T.eq(DaylightUIAsk.preview.specs[1].icon.__texture, DUI.MEDIA .. dir .. "warrior-arms.tga", "shows what Yes gives")
        DUI.Widgets.Answer(true)
        stub.RunTimers()
        T.eq(get("portraits.icons"), want, was)
        T.isnil(get("portraits.classIcons.WARRIOR"))
        DUI = login("forever", nil, saveAndQuit())
        T.eq(get("portraits.icons"), want, was .. ": next login")
        T.falsy(waitForAsk(DUI))
        T.eq(#stub.errors, 0, errors())
    end
end)

T.test("spec icons upgrade, forever: another addon's cutout icons with borderless NPCs get the borderless ones", function()
    for npc, want in pairs({ daylightbare = "daylightspecbare", ["ChibiPortraits:chibi"] = "daylightspec" }) do
        local DUI = login("forever", function(uf)
            uf.portraits = { icons = "ChibiPortraits:cutout", npcLook = npc, classIcons = { WARRIOR = "spec:72" } }
        end)
        T.truthy(waitForAsk(DUI))
        local dir = want == "daylightspecbare" and "class\\spec\\bare\\" or "class\\spec\\"
        local b = DaylightUIAsk.preview.specs[1]
        T.eq(b.icon.__texture, DUI.MEDIA .. dir .. "warrior-arms.tga")
        T.eq(b.ring:IsShown(), want == "daylightspec", "no disc behind the borderless one")
        DUI.Widgets.Answer(true)
        stub.RunTimers()
        T.eq(get("portraits.icons"), want)
    end
end)

T.test("spec icons upgrade, forever: Yes with 3D portraits shows icons on players, NPCs keep their face", function()
    local DUI = login("forever", function(uf)
        uf.player, uf.target = uf.player or {}, uf.target or {}
        uf.player.portrait, uf.target.portrait = "3d", "3d"
    end)
    T.truthy(waitForAsk(DUI))
    T.eq(get("target.portrait"), "3d")
    DUI.Widgets.Answer(true)
    stub.RunTimers()
    T.eq(get("player.portrait"), "class")
    T.eq(get("target.portrait"), "class")
    T.eq(get("target.npcFace"), "3d")
    T.eq(get("targettarget.portrait"), "none", "one without a portrait stays without")
end)

T.test("spec icons upgrade, forever: the question waits for the setup guide and What's new to close", function()
    local DUI = login("forever")
    T.truthy(DUI.InstallerUI.IsShown())
    for _ = 1, 5 do stub.RunTimers() end
    T.falsy(asked(DUI))
    T.truthy(waitForAsk(DUI))
    -- Your own class's trees in the box.
    T.eq(table.concat(shownSpecs(), " "), "Arms Fury Protection")
end)

for _, game in ipairs({ "forever", "retail" }) do
    T.test("spec icons upgrade, " .. game .. ": not asked inside a dungeon or battleground, but once out", function()
        local DUI = login(game, function(uf) uf.portraits = { icons = "game" } end)
        waitForAsk(DUI)
        DUI.Widgets.CloseAsk()
        DUI.DB.Root().specIconsAsked = nil
        local was, inside = _G.IsInInstance, true
        _G.IsInInstance = function() return inside, inside and "pvp" or "none" end
        stub.FireEvent("PLAYER_ENTERING_WORLD")
        DUI:GetModule("UnitFrames").ns.SpecBoard.Ask()
        waitForAsk(DUI)
        T.falsy(asked(DUI), "inside")
        inside = false
        stub.FireEvent("PLAYER_ENTERING_WORLD")
        waitForAsk(DUI)
        T.truthy(asked(DUI), "out again")
        _G.IsInInstance = was
        T.eq(#stub.errors, 0, errors())
    end)
end

T.test("spec icons upgrade, forever: not in a fight, and not once icons were picked on the page", function()
    local DUI = login("forever")
    stub.EnterCombat()
    T.falsy(waitForAsk(DUI))
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(asked(DUI), "after the fight")
    local ns
    DUI, ns = login("forever")
    ns.SpecBoard.UseAll("daylightbare")
    T.falsy(waitForAsk(DUI))
    DUI = login("forever", nil, saveAndQuit())
    T.falsy(waitForAsk(DUI))
    T.eq(get("portraits.icons"), "daylightbare")
end)

-- ---------------------------------------------------------------------
-- Retail
-- ---------------------------------------------------------------------

local function retail(change) return login("retail", change) end

T.test("spec icons upgrade, retail: Daylight UI's icons become its spec icons, nobody is asked", function()
    local DUI = retail()
    T.eq(get("portraits.icons"), "daylightspec", "untouched")
    T.falsy(waitForAsk(DUI))
    T.eq((DUI.ClassIcon("EVOKER", 1473)), DUI.MEDIA .. "class\\spec\\evoker-augmentation.tga")
    DUI = retail(function(uf) uf.portraits = { icons = "daylightbare" } end)
    T.eq(get("portraits.icons"), "daylightspecbare")
    T.eq((DUI.ClassIcon("DRUID", 104)), DUI.MEDIA .. "class\\spec\\bare\\druid-guardian.tga")
    T.falsy(waitForAsk(DUI))
    -- A class on the borderless ones keeps its spec without the circle too.
    retail(function(uf) uf.portraits = { classIcons = { ROGUE = "daylightbare" } } end)
    T.eq(get("portraits.icons"), "daylightspec")
    T.eq(get("portraits.classIcons.ROGUE"), "daylightspecbare")
    T.eq(#stub.errors, 0, errors())
end)

T.test("spec icons upgrade, retail: Jiberish, Classic, a plugin's, 2D and 3D stay as they were and are asked", function()
    for _, icons in ipairs({ "fabled", "fabledcore", "game", "Cats:cats" }) do
        local DUI = retail(function(uf) uf.portraits = { icons = icons } end)
        T.eq(get("portraits.icons"), icons)
        T.truthy(waitForAsk(DUI), icons)
        T.truthy(DUI.Widgets.Asking().text:find("spec icons", 1, true), "asks about spec icons")
        T.eq(#shownSpecs(), 3)
        DUI.Widgets.Answer(false)
        stub.RunTimers()
        DUI = login("retail", nil, saveAndQuit())
        T.falsy(waitForAsk(DUI), icons .. ": once")
        T.eq(get("portraits.icons"), icons)
    end
    -- One class on Jiberish's: nothing moves by itself, not the other classes either.
    local DUI = retail(function(uf) uf.portraits = { classIcons = { MAGE = "fabled" } } end)
    T.eq(get("portraits.icons"), "daylight")
    T.eq(get("portraits.classIcons.MAGE"), "fabled")
    T.truthy(waitForAsk(DUI))
    DUI.Widgets.Answer(true)
    stub.RunTimers()
    T.eq(get("portraits.icons"), "daylightspec")
    T.isnil(get("portraits.classIcons.MAGE"))
    for _, face in ipairs({ "2d", "3d" }) do
        for _, id in ipairs({ "player", "target", "party" }) do
            local DUI = retail(function(uf) uf[id] = uf[id] or {}; uf[id].portrait = face end)
            T.eq(get("portraits.icons"), "daylight", id .. " " .. face)
            T.eq(get(id .. ".portrait"), face)
            T.eq((DUI.ClassIcon("WARRIOR", 71)), DUI.MEDIA .. "class\\warrior.tga", "meters and chat too")
            T.truthy(waitForAsk(DUI), id .. " " .. face)
        end
    end
end)

T.test("spec icons upgrade: no portraits means no question, until one is turned on", function()
    for _, game in ipairs({ "forever", "retail" }) do
        local DUI = login(game, function(uf)
            for _, id in ipairs({ "player", "target", "focus", "party", "arena", "boss", "targettarget", "pet" }) do
                uf[id] = uf[id] or {}
                uf[id].portrait = "none"
            end
        end)
        T.eq(get("portraits.icons"), "daylight", game)
        T.falsy(waitForAsk(DUI), game)
        DaylightUI:Set("UnitFrames", "target.portrait", "3d")
        DUI = login(game, nil, saveAndQuit())
        T.truthy(waitForAsk(DUI), game .. ": a portrait now")
    end
end)

-- The Daylight Special came with Jiberish's picture on nine classes.
T.test("spec icons upgrade: a Daylight Special player from before gets the borderless ones, with Jiberish only when asked", function()
    local function special(uf)
        uf.portraits = { icons = "daylightbare", npcLook = "daylightbare", classIcons = { WARRIOR = "spec:72", MAGE = "spec:63" } }
    end
    -- Without Jiberish they were looking at Daylight UI's own.
    local DUI = login("retail", special, nil, true)
    T.eq(get("portraits.icons"), "daylightspecbare")
    T.isnil(get("portraits.classIcons.WARRIOR"))
    T.eq((DUI.ClassIcon("WARRIOR", 71)), DUI.MEDIA .. "class\\spec\\bare\\warrior-arms.tga")
    T.falsy(waitForAsk(DUI))
    for _, game in ipairs({ "forever", "retail" }) do
        DUI = login(game, special)
        T.eq(get("portraits.icons"), "daylightbare", game)
        T.eq(get("portraits.classIcons.WARRIOR"), "spec:72", game)
        T.truthy(waitForAsk(DUI), game)
        DUI.Widgets.Answer(true)
        stub.RunTimers()
        T.eq((DUI.ClassIcon("WARRIOR", 71)), DUI.MEDIA .. "class\\spec\\bare\\warrior-arms.tga", game)
        T.eq((DUI.ClassIcon("WARRIOR")), DUI.MEDIA .. "class\\bare\\warrior.tga", game .. ": spec not known")
    end
    T.eq(#stub.errors, 0, errors())
end)

T.test("spec icons upgrade, retail: a player who switches back stays back", function()
    local DUI, ns = retail()
    ns.SpecBoard.UseAll("daylight")
    stub.RunTimers()
    DUI = login("retail", nil, saveAndQuit())
    T.eq(get("portraits.icons"), "daylight")
    T.falsy(waitForAsk(DUI))
end)

-- ---------------------------------------------------------------------
-- One game's profile in the other
-- ---------------------------------------------------------------------

T.test("spec icons upgrade: a profile that kept its class icons keeps them in the other game", function()
    local DUI = login("forever")
    waitForAsk(DUI)
    DUI.Widgets.Answer(false)
    local kept = saveAndQuit()
    DUI = login("retail", nil, kept)
    T.eq(get("portraits.icons"), "daylight")
    -- And one still from the last release takes the way of the game it is in.
    DUI = login("retail", nil, Check.Copy(DATA.forever.saved))
    T.eq(get("portraits.icons"), "daylightspec")
    T.falsy(waitForAsk(DUI))
    DUI = login("forever", nil, Check.Copy(DATA.retail.saved))
    T.eq(get("portraits.icons"), "daylight")
    T.truthy(waitForAsk(DUI))
end)
