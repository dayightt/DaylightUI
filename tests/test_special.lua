local stub = require("stub")

-- The Daylight Special (Special.lua): a ready-made profile that is a whole setup
-- of its own, offered where Immersive was. Players on Immersive keep it.

local NAME = "Daylight Special"
local EVERY = { module = true, actionbars = true, buffs = true, skins = true, bags = true, nameplates = true,
                tooltip = true, procs = true, qol = true, chat = true, infopanel = true, quests = true, auctionhouse = true }

local function login(before, extra)
    local o = { before = function()
        _G.C_Container = _G.C_Container or setmetatable({}, { __index = function() return function() end end })
        if before then before() end
    end }
    for k, v in pairs(EVERY) do o[k] = v end
    for k, v in pairs(extra or {}) do o[k] = v end
    local DUI, UF = stub.Load(o)
    stub.RunTimers()
    return DUI, UF
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do o[k] = copy(x) end
    return o
end

local function each(t, fn, path)
    for k, v in pairs(t) do
        local at = path and (path .. "." .. tostring(k)) or tostring(k)
        if type(v) == "table" then each(v, fn, at) else fn(at, v) end
    end
end

-- The first value of a that isn't the same in b, as "path: a / b", or nil.
local function differs(a, b, path)
    path = path or ""
    if type(a) ~= "table" or type(b) ~= "table" then
        return a ~= b and (path .. ": " .. tostring(a) .. " / " .. tostring(b)) or nil
    end
    for k, v in pairs(a) do
        local d = differs(v, b[k], path .. "." .. tostring(k))
        if d then return d end
    end
end

T.test("Daylight Special: holds nothing personal and needs no other addon", function()
    local DUI = login()
    local P = DUI.Profiles
    local n = 0
    each(P.PRESETS[NAME], function(at, v)
        n = n + 1
        T.falsy(type(v) == "string" and v:find("^lsm:"), at .. " is a shared font or texture")
        -- An icon set from a plugin is saved as "Addon:key".
        T.falsy(type(v) == "string" and v:find("^%u%w+:%w"), at .. " comes from a plugin")
        T.falsy(at:find("%.spot%.") or at:find("Spot%.%d") or at:find("^Bags%.locks") or at:find("^Bags%.pins")
            or at:find("^Buffs%.history") or at:find("^Buffs%.learned") or at:find("^Buffs%.spells")
            or at:find("^Chat%.tabs") or at:find("drawerOrder"), at .. " is one player's own")
    end)
    T.truthy(n > 400, "a whole look (" .. n .. ")")
    T.isnil(P.PRESET_GENERAL[NAME].font, "Daylight UI's own font")
    for mod in pairs(P.PRESETS[NAME]) do
        T.truthy(DUI:GetModule(mod), mod .. " is a part of Daylight UI")
    end
    T.isnil(DUI.DB.GetPath(P.PRESETS[NAME], "ActionBars.bars.main.autoPage"), "bar 1 still follows stances and forms")
end)

T.test("Daylight Special: made now it has talent specs on tooltips, and is never asked about them", function()
    local tip = login().Profiles.ReadyData(NAME).modules.Tooltip
    T.truthy(tip.showSpec ~= false)
    T.isnil(tip.specAsk)
end)

T.test("Daylight Special: built as made, and every frame it places stays on screens of other sizes", function()
    local DUI = login()
    local P = DUI.Profiles
    local whole = P.PRESET_WHOLE[NAME]
    local w0, h0 = UIParent:GetWidth(), UIParent:GetHeight()
    local before = { copy(P.PRESETS[NAME]), copy(P.PRESET_GENERAL[NAME]), copy(whole) }
    UIParent:SetSize(whole.screen[1], whole.screen[2])
    local t = P.ReadyData(NAME)
    for key, at in pairs(whole.positions) do
        T.truthy(t.positions[key], key .. " kept")
        T.near(t.positions[key][1], at[1], 0.5, key)
        T.near(t.positions[key][2], at[2], 0.5, key)
    end
    -- Every setting arrives as written: none dropped as the wrong kind, none moved by an upgrade step.
    local function same(want, got, path)
        for k, v in pairs(want) do
            local at = path .. "." .. tostring(k)
            if type(v) == "table" then same(v, type(got) == "table" and got[k] or {}, at)
            else T.eq(type(got) == "table" and got[k] or got and got[k], v, at) end
        end
    end
    same(P.PRESETS[NAME], t.modules, "modules")
    local general = copy(P.PRESET_GENERAL[NAME])
    same(general, t.general, "general")
    T.eq(t.modules.UnitFrames.player.portraitAt, "free")
    T.eq(t.general.borderPx, 4)
    T.eq(type(t.pendingLayout), "string", "with its own Edit Mode layout")
    for _, size in ipairs({ { 1365.3, 768 }, { 1024, 768 }, { 1600, 900 }, { 2580, 1080 }, { 2560, 1440 } }) do
        UIParent:SetSize(size[1], size[2])
        local s = P.ReadyData(NAME)
        for key, at in pairs(s.positions) do
            T.truthy(math.abs(at[1]) <= size[1] / 2 and math.abs(at[2]) <= size[2] / 2,
                string.format("%s on %dx%d: %.0f, %.0f", key, size[1], size[2], at[1], at[2]))
        end
        -- Your frame and your target's stay level, on either side of the middle.
        local you, target = s.positions["unitframes.player"], s.positions["unitframes.target"]
        T.near(you[1], -target[1], 0.5, "even")
        T.near(you[2], target[2], 0.5, "level")
    end
    UIParent:SetSize(w0, h0)
    T.isnil(differs(before, { P.PRESETS[NAME], P.PRESET_GENERAL[NAME], whole }), "building one never changes the original")
end)

T.test("Daylight Special: it shows specs without a background, with Jiberish installed or not", function()
    for _, pack in ipairs({ false, true }) do
        local DUI, UF = login()
        stub.installedAddOns.JiberishIcons = pack or nil
        local p = DUI.Profiles.ReadyData(NAME).modules.UnitFrames.portraits
        UF = UF.UF or UF
        T.eq(p.icons, "daylightspecbare")
        T.eq(p.npcLook, "daylightbare")
        for _, token in ipairs(UF.ICON_CLASSES) do
            for _, s in ipairs(DUI:GetModule("UnitFrames").ns.UnitSpec.List(token)) do
                local file = UF.ClassIcon(token, UF.StyleFor(token, s.id, p.icons, p.classIcons, p.specIcons))
                T.truthy(file:find("class\\spec\\bare\\", 1, true), token .. " " .. s.name .. ": " .. file)
            end
            local file = UF.ClassIcon(token, UF.StyleFor(token, nil, p.icons, p.classIcons, p.specIcons))
            T.truthy(file:find("class\\bare\\", 1, true), token .. ", spec not known: " .. file)
        end
        stub.installedAddOns.JiberishIcons = nil
    end
end)

T.test("icon picks: one of Jiberish's without the addon is Daylight UI's, borderless in the borderless set", function()
    local DUI, UF = login()
    UF = UF.UF or UF
    local picks = { MAGE = "spec:63" }
    T.eq((UF.ClassIcon("MAGE", "daylightbare", picks)), DUI.MEDIA .. "class\\bare\\mage.tga")
    T.eq((UF.ClassIcon("MAGE", "daylight", picks)), DUI.MEDIA .. "class\\mage.tga")
    T.eq((UF.ClassIcon("MAGE", "fabled", picks)), DUI.MEDIA .. "class\\mage.tga")
    T.eq((UF.ClassIcon("MAGE", "daylightbare", { MAGE = "daylight" })), DUI.MEDIA .. "class\\mage.tga")
end)

T.test("Immersive: a player on it from the last release keeps every setting, its Reset, and its own profile in Make it mine", function()
    -- Saved by 2.8.6: the ready-made profile with a few changes of the player's.
    local saved, key
    do
        local DUI = login()
        key = DUI.DB.CharKey()
        saved = DUI.Profiles.ReadyData("Immersive Preset")
        saved.general.borderPx = 7
        saved.modules.UnitFrames.player.width = 333
        saved.positions["unitframes.player"] = { -300, -200 }
    end
    local want = copy(saved)
    local DUI = login(function()
        _G.DaylightUIDB = { version = 99, welcome = 99, installerSeen = 99, profileData = { ["Immersive Preset"] = copy(saved) },
                            characters = { [key] = { profile = "Immersive Preset", install = "installed" } } }
    end)
    local P, I, O = DUI.Profiles, DUI.Installer, DUI.Options
    T.eq(DUI.DB.ActiveName(), "Immersive Preset", "still on it")
    T.isnil(differs({ want.general.borderPx, want.positions, want.modules.UnitFrames, want.modules.ActionBars },
        { DUI.DB.General().borderPx, DUI.DB.Positions(), DUI.DB.Active().modules.UnitFrames, DUI.DB.Active().modules.ActionBars }),
        "nothing about it changed")
    T.isnil(DaylightUIDB.profileData[NAME], "and no new profile made")
    T.eq(I.RoleShape("Immersive Preset"), "Immersive Preset", "its card still draws it")

    local page = O.GetPage("profiles")
    local function button(name, text)
        for _, g in ipairs(page.groups) do
            for _, item in ipairs(g.items) do if item.label == name and item.text == text then return item end end
        end
    end
    T.falsy(O.IsHidden(page, button("Immersive Preset", "Reset")), "Reset is still there")
    T.truthy(O.IsHidden(page, button("Immersive Preset", "Add")))
    button("Immersive Preset", "Reset").func()
    T.eq(DaylightUIDB.profileData["Immersive Preset"].general.fadeOpenWorldOnly, true, "and puts Immersive back, not the Special")
    T.isnil(DaylightUIDB.profileData["Immersive Preset"].positions["unitframes.player"])

    I.Show()
    I.Start("tour")
    local there = false
    for _, name in ipairs(I.RoleChoices()) do there = there or name == "Immersive Preset" end
    T.truthy(there, "Make it mine still lists the profile they're on")
    T.truthy(I.SaveAs() ~= "Immersive Preset", "and saves beside it, as before")
end)

T.test("Immersive: someone who never had it isn't offered it on the Profiles page, the Special is", function()
    local DUI = login()
    local O = DUI.Options
    local page = O.GetPage("profiles")
    local seen = {}
    for _, g in ipairs(page.groups) do
        for _, item in ipairs(g.items) do
            if item.type == "button" and not O.IsHidden(page, item) then seen[item.label] = item end
        end
    end
    T.isnil(seen["Immersive Preset"])
    T.truthy(seen[NAME])
    seen[NAME].func()
    T.truthy(DUI.DB.Saved(NAME), "made")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("Daylight Special: its card in the setup guide draws its own places, and goes back for another layout", function()
    local DUI = login()
    local S = DUI.InstallerScreen
    local f = S.New(UIParent, 440)
    f.Set({ role = NAME, fight = true }, true)
    for _, key in ipairs({ "barLeft", "barRight", "faceYou", "faceTarget", "xpLow", "meter", "you", "target", "party" }) do
        T.truthy(f.pieces[key]:IsShown(), key)
    end
    T.falsy(f.pieces.row1:IsShown()); T.falsy(f.pieces.you.portrait:IsShown())
    f.Set({ role = "Healer" }, true)
    T.falsy(f.pieces.barLeft:IsShown()); T.falsy(f.pieces.meter:IsShown())
    T.truthy(f.pieces.row1:IsShown()); T.truthy(f.pieces.you.portrait:IsShown())
    local _, _, _, x = f.pieces.you:GetPoint(1)
    T.near(x, 26 * f.u, 0.01, "your frame is back in its place")
end)

T.test("Daylight Special: a new player is never asked about the new portrait look, at their first login or later", function()
    local DUI = login()
    DUI.Installer.Install(NAME)
    local db = DaylightUIDB
    -- The next login: no longer a brand new save.
    local ns
    DUI, ns = login(function() _G.DaylightUIDB = db end)
    stub.RunTimers()
    T.eq(DUI.DB.ActiveName(), NAME)
    T.eq(DUI:Get("UnitFrames", "party.portraitLook"), "classic", "its party portraits are the classic ones")
    T.falsy(ns.Socket.ShouldAsk(), "they picked this look: nothing to ask")
end)

T.test("Daylight Special: the pet bar sits over bar 1 and the pet frame under yours, clear of what's around them", function()
    for _, game in ipairs({ "forever", "retail" }) do
        local extra = { game = game == "retail" and "retail" or nil, class = "HUNTER" }
        local DUI = login(nil, extra)
        local whole = DUI.Profiles.PRESET_WHOLE[NAME]
        UIParent:SetSize(whole.screen[1], whole.screen[2])
        DUI.Installer.Install(NAME)
        local db = DaylightUIDB
        DUI = login(function() _G.DaylightUIDB = db end, extra)
        T.eq(DUI.DB.ActiveName(), NAME)
        local M = DUI.Movers
        local function box(key)
            local f = M.Get(key).frame
            local at = DUI.DB.Positions()[key]
            T.truthy(at, game .. ": " .. key .. " has a spot")
            local k = M.Scale(key)
            local w, h = f:GetWidth() * k / 2, f:GetHeight() * k / 2
            return { l = at[1] - w, r = at[1] + w, b = at[2] - h, t = at[2] + h }
        end
        local petBar, pet = box("actionbars.pet"), box("unitframes.pet")
        local main, you = box("actionbars.main"), box("unitframes.player")
        local function clear(a, b, what)
            T.truthy(a.r <= b.l or b.r <= a.l or a.t <= b.b or b.t <= a.b, string.format(
                "%s: %s (%.0f..%.0f, %.0f..%.0f / %.0f..%.0f, %.0f..%.0f)", game, what, a.l, a.r, a.b, a.t, b.l, b.r, b.b, b.t))
        end
        T.truthy(petBar.b >= main.t, game .. ": over bar 1 " .. petBar.b .. " " .. main.t)
        T.truthy(pet.t <= you.b, game .. ": under your frame " .. pet.t .. " " .. you.b)
        T.near(pet.l, you.l, 1, game .. ": its left end level with yours")
        for _, k in ipairs({ "showName", "showPower", "slant" }) do
            T.eq(DUI:Get("UnitFrames", "pet." .. k), false, game .. ": pet " .. k)
        end
        clear(petBar, pet, "pet bar and pet frame")
        for _, key in ipairs({ "unitframes.targettarget", "unitframes.playerPortrait", "unitframes.targetPortrait" }) do
            clear(petBar, box(key), "pet bar and " .. key)
            clear(pet, box(key), "pet frame and " .. key)
        end
    end
end)
