-- The Player page's Resources tab (retail): one card per resource your class
-- has, each with everything the player's power bar has. The expected rows are
-- read off the power bar's own rows on the Player page, so a power bar setting
-- added later without a twin here fails.
local stub = require("stub")
local RW = require("retailworld")

local function login(class, spec, game)
    local DUI, ns = stub.Load({ game = game or "retail", module = true, before = function()
        stub.units.player = { name = "Daylight", isPlayer = true, class = class, level = 80, health = 1000, maxHealth = 1000,
                              powerType = 0, powerToken = "MANA", mana = 500, maxMana = 1000 }
        if (game or "retail") == "retail" then
            RW.Player({ class = class, spec = spec or 1 })
            RW.Resources()
        end
    end })
    stub.RunTimers()
    return DUI, ns
end

local function keysOf(item, into)
    if item.key then into[item.key] = item end
    for _, also in ipairs(item.alsoKeys or {}) do into[also] = item end
end

-- The power bar's settings, as the Player page's rows name them (less "player.").
local function powerKeys(DUI)
    local page = DUI.Options.GetPage("UnitFrames.player")
    local all, out = {}, {}
    for _, group in ipairs(page.groups) do
        for _, item in ipairs(group.items) do keysOf(item, all) end
    end
    for key in pairs(all) do
        if key == "playerText.power" then
            out[#out + 1] = key
        -- Not the extra texts' formats, nor the resources' own Layer rows.
        elseif key:find("^player%.") and key:lower():find("power", 1, true) and not key:find("^player%.texts%.")
            and not key:find("^player%.parts%.res") then
            out[#out + 1] = key:sub(8)
        end
    end
    table.sort(out)
    return out
end

-- A power bar key's twin on a resource: the longest entry of Res.TWINS it starts with.
local function twinOf(Res, key)
    local best
    for from in pairs(Res.TWINS) do
        if (key == from or key:sub(1, #from + 1) == from .. ".") and (not best or #from > #best) then best = from end
    end
    if not best then return nil end
    return Res.TWINS[best] .. key:sub(#best + 1)
end

local function card(DUI, label)
    local page = DUI.Options.GetPage("UnitFrames.player")
    for _, group in ipairs(page and page.groups or {}) do
        if group.label == label and group.tab == "Resources" then return group, page end
    end
end

T.test("resource options: every power bar row has its twin on every resource, or a stated reason why not", function()
    local missing = {}
    for _, who in ipairs({ { "PALADIN", 3 }, { "ROGUE", 1 }, { "DEATHKNIGHT", 1 }, { "WARLOCK", 3 }, { "MONK", 1 }, { "MAGE", 1 },
                           { "EVOKER", 3 }, { "DEMONHUNTER", 3 }, { "PRIEST", 3 } }) do
        local DUI, ns = login(who[1], who[2])
        local Res, K = ns.Resources, DaylightUI.ResourceKinds
        local power = powerKeys(DUI)
        T.truthy(#power > 40, "the power bar's rows were found: " .. #power)
        for _, kind in ipairs(K.LIST) do
            if K.ForClass(kind, who[1]) then
                local group = card(DUI, kind.label)
                T.truthy(group, who[1] .. ": a card for " .. kind.label)
                local have = {}
                for _, item in ipairs(group and group.items or {}) do keysOf(item, have) end
                for _, key in ipairs(power) do
                    local twin = twinOf(Res, key)
                    if not twin then
                        if not Res.NO_TWIN[key] then missing[#missing + 1] = key .. " has no twin and no reason" end
                    elseif not have["resources." .. kind.id .. "." .. twin] and not Res.Lacks(kind, twin) then
                        missing[#missing + 1] = kind.id .. "." .. twin .. " (the power bar's " .. key .. ")"
                    end
                end
            end
        end
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
    T.eq(#missing, 0, "missing rows: " .. table.concat(missing, ", "))
end)

T.test("resource options: every reason for a missing twin names a real power bar row", function()
    local DUI, ns = login("PALADIN", 3)
    local power = {}
    for _, key in ipairs(powerKeys(DUI)) do power[key] = true end
    for key, why in pairs(ns.Resources.NO_TWIN) do
        T.truthy(power[key], key .. " is no longer a power bar row: drop its reason")
        T.truthy(type(why) == "string" and #why > 10)
    end
end)

T.test("resource options: a card only for the resources your class has, and no page without one", function()
    local DUI = login("MONK", 3)
    T.truthy(card(DUI, "Chi")); T.truthy(card(DUI, "Stagger"))
    T.isnil(card(DUI, "Holy Power"))
    local function classCards(D, K)
        local page, n = D.Options.GetPage("UnitFrames.player"), 0
        for _, group in ipairs(page and page.groups or {}) do
            for _, kind in ipairs(K.LIST) do
                if group.tab == "Resources" and kind.label == group.label and not kind.everyone then n = n + 1 end
            end
        end
        return n
    end
    local ns
    DUI, ns = login("MONK", 3)
    T.eq(classCards(DUI, DaylightUI.ResourceKinds), 2)
    DUI, ns = login("WARRIOR", 1)
    T.eq(classCards(DUI, DaylightUI.ResourceKinds), 0, "a warrior has no class resource to set")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("forever: no Resources tab on the Player page, and the combo points card as before", function()
    local DUI = login("ROGUE", 1, "forever")
    T.isnil(DUI.Options.GetPage("UnitFrames.resources"))
    for _, group in ipairs(DUI.Options.GetPage("UnitFrames.player").groups) do
        T.truthy(group.tab ~= "Resources", "no such tab on Forever")
    end
    local extras = DUI.Options.GetPage("UnitFrames.extras")
    local found
    for _, item in ipairs(extras.groups[1].items) do
        if item.key == "combo.enabled" then found = item end
    end
    T.truthy(found)
    T.falsy(DUI.Options.IsHidden(extras, found))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("resource options: retail has no combo points card on the range page, and no page of its own in the list", function()
    local DUI = login("ROGUE", 1)
    local extras = DUI.Options.GetPage("UnitFrames.extras")
    for _, group in ipairs(extras.groups) do
        for _, item in ipairs(group.items) do
            T.falsy(item.key and item.key:find("^combo%."), "Forever's combo row has no rows on retail")
        end
    end
    local listed
    for _, g in ipairs(DUI.Options.GROUPS) do
        for _, id in ipairs(g.pages or {}) do if id == "UnitFrames.resources" then listed = true end end
    end
    T.falsy(listed, "no page of its own in the options list")
    T.isnil(DUI.Options.GetPage("UnitFrames.resources"))
end)

T.test("resource options: the cards sit on the Player page's Resources tab, right after Bars", function()
    local DUI = login("MONK", 1)
    local tabs, last = {}, nil
    for _, group in ipairs(DUI.Options.GetPage("UnitFrames.player").groups) do
        if group.tab ~= last then tabs[#tabs + 1] = group.tab; last = group.tab end
    end
    local at
    for i, tab in ipairs(tabs) do if tab == "Resources" then T.isnil(at, "one run of cards"); at = i end end
    T.truthy(at, "the tab is there")
    T.eq(tabs[at - 1], "Bars")
    T.truthy(card(DUI, "Stagger"), "the cards are on it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

local function rowOf(DUI, label, key)
    local group, page = card(DUI, label)
    for _, item in ipairs(group.items) do
        if item.key == key then return item, page end
    end
end

T.test("resource options: the personal display is offered only while it is on", function()
    local DUI = login("PALADIN", 3)
    local item = rowOf(DUI, "Holy Power", "resources.holyPower.anchor")
    local values = item.choices()
    T.isnil(values.personal, "the display is off")
    T.truthy(values.player and values.free)
    DUI:Set("UnitFrames", "personal.enabled", true)
    values = item.choices()
    T.truthy(values.personal)
    DUI:Set("UnitFrames", "resources.holyPower.anchor", "personal")
    DUI:Set("UnitFrames", "personal.enabled", false)
    values = item.choices()
    T.truthy(values.personal, "a saved pick still reads in the menu")
    T.truthy(values.personal:find("off", 1, true), "and says the display is off")
end)

T.test("resource options: rows that need the row on its own, or matching width off, wait for it", function()
    local DUI = login("PALADIN", 3)
    local function state(key)
        local item, page = rowOf(DUI, "Holy Power", "resources.holyPower." .. key)
        T.truthy(item, key)
        local get = DUI.Options.Getter(page)
        return (item.hidden and item.hidden(get) == true) and "hidden"
            or (item.disabled and item.disabled(get) == true) and "off" or "on"
    end
    T.eq(state("side"), "on"); T.eq(state("stretch"), "on")
    T.eq(state("width"), "off", "matching the frame's width")
    T.eq(state("align"), "off")
    T.eq(state("ownFade"), "hidden", "its own fade only on its own")
    DUI:Set("UnitFrames", "resources.holyPower.stretch", false)
    T.eq(state("width"), "on"); T.eq(state("align"), "on")
    DUI:Set("UnitFrames", "resources.holyPower.anchor", "free")
    T.eq(state("side"), "hidden"); T.eq(state("x"), "hidden")
    T.eq(state("width"), "on"); T.eq(state("ownFade"), "on")
    T.eq(state("fade.mode"), "off", "until its own fade is on")
    DUI:Set("UnitFrames", "resources.holyPower.ownFade", true)
    T.eq(state("fade.mode"), "on")
    DUI:Set("UnitFrames", "resources.holyPower.enabled", false)
    T.eq(state("height"), "off"); T.eq(state("colorMode"), "off")
end)

T.test("resource options: points get the per-point colors and the full color, a bar gets text", function()
    local DUI = login("MONK", 1)
    T.isnil(rowOf(DUI, "Stagger", "resources.stagger.fullRed"))
    T.isnil(rowOf(DUI, "Stagger", "resources.stagger.gap"))
    T.truthy(rowOf(DUI, "Stagger", "resources.stagger.showText"))
    T.truthy(rowOf(DUI, "Chi", "resources.chi.fullRed"))
    T.truthy(rowOf(DUI, "Chi", "resources.chi.gap"))
    T.isnil(rowOf(DUI, "Chi", "resources.chi.showText"), "the game shows no number on points")
    local colors = rowOf(DUI, "Chi", "resources.chi.colorMode")
    T.eq(colors.order[1], "type", "the resource's own color first")
    T.truthy(colors.values.points)
    T.isnil(rowOf(DUI, "Stagger", "resources.stagger.colorMode").values.points)
    DUI = login("ROGUE", 1)
    T.truthy(rowOf(DUI, "Combo Points", "resources.comboPoints.chargedColor"))
end)

T.test("resource options: runes and essence get the recharge time rows, plain points none, stagger a percent format", function()
    local DUI = login("DEATHKNIGHT", 1)
    for _, key in ipairs({ "showTime", "timeSize", "timeX", "timeY", "media.font" }) do
        T.truthy(rowOf(DUI, "Runes", "resources.runes." .. key), "runes: " .. key)
    end
    local size = rowOf(DUI, "Runes", "resources.runes.timeSize")
    DUI:Set("UnitFrames", "resources.runes.showTime", false)
    T.truthy(DUI.Options.IsDisabled(DUI.Options.GetPage("UnitFrames.player"), size), "waits for the time to be on")
    DUI:Set("UnitFrames", "resources.runes.showTime", true)
    T.falsy(DUI.Options.IsDisabled(DUI.Options.GetPage("UnitFrames.player"), size))
    DUI = login("EVOKER", 1)
    T.truthy(rowOf(DUI, "Essence", "resources.essence.showTime"))
    DUI = login("PALADIN", 3)
    T.isnil(rowOf(DUI, "Holy Power", "resources.holyPower.showTime"), "nothing comes back on a timer")
    DUI = login("MONK", 1)
    T.truthy(rowOf(DUI, "Stagger", "resources.stagger.textFormat").values.percent)
    DUI = login("PRIEST", 3)
    T.isnil(rowOf(DUI, "Extra Mana Bar", "resources.mana.textFormat").values.percent, "only stagger: the others have the game's percent of their own")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("resource options: a resource's own glow is found by the words a player types, and changes that row alone", function()
    local DUI, ns = login("DEATHKNIGHT", 2)
    local style = rowOf(DUI, "Runes", "resources.runes.shell.glowPart")
    local color = rowOf(DUI, "Runes", "resources.runes.shell.glowColor")
    local function finds(query, item)
        for _, hit in ipairs(DUI.Options.Search(query)) do if hit.item == item then return true end end
        return false
    end
    for _, query in ipairs({ "glow", "halo", "border glow", "runes glow", "rune glow", "resource glow", "class resource glow", "Class resources glow" }) do
        T.truthy(finds(query, style), query)
    end
    T.falsy(finds("rune glow color", color), "its color waits for a style of its own")

    DUI:Set("general", "glow", "soft")
    DUI:Set("UnitFrames", "resources.runes.shell.glowPart", "neon")
    stub.RunTimers()
    T.truthy(finds("rune glow color", color))
    local Glow, Style = DUI.ShellGlow, DUI.Style
    local function glowOf(frame)
        local spec = Glow.Of(Style.GetShell(frame))
        return spec and spec.style or "none"
    end
    local rows = ns.Resources.rows
    for i, pip in ipairs(rows.runes.pips) do T.eq(glowOf(pip), "neon", "rune " .. i) end
    T.eq(glowOf(rows.skyriding.pips[1]), "soft", "the other resource follows General")
    T.eq(glowOf(ns.frames.player), "soft", "so does the player frame")
    DUI:Set("UnitFrames", "resources.runes.shell.glowPart", "off")
    stub.RunTimers()
    for i, pip in ipairs(rows.runes.pips) do T.eq(glowOf(pip), "none", "rune " .. i) end
    T.eq(glowOf(ns.frames.player), "soft")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
