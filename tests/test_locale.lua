-- Translations: the shared table DUI.L (English text is the key and the
-- fallback), the language files in Locales/, and the pseudo-language sweep
-- that finds English drawn without going through L or Options.Text.
local stub = require("stub")
local K = require("locale_keys")

local ALL = { module = true, actionbars = true, buffs = true, bags = true, nameplates = true, tooltip = true, procs = true,
              qol = true, auctionhouse = true, chat = true, infopanel = true, skins = true, quests = true }

local function withLocale(locale, fn)
    local before = _G.GetLocale
    _G.GetLocale = function() return locale end
    local ok, err = pcall(fn)
    _G.GetLocale = before
    if not ok then error(err, 0) end
end

T.test("L falls back to the English text and stores nothing on a miss", function()
    local DUI = stub.Load{ login = false }
    T.eq(DUI.L["no such text"], "no such text")
    T.eq(rawget(DUI.L, "no such text"), nil, "nothing written on a miss")
    T.eq(DUI.LOCALE, "enUS", "no client locale in the fake game: English")
    T.eq(DaylightUI.L, DUI.L, "modules read it as DaylightUI.L")
end)

T.test("the client's locale is read before Core.lua", function()
    withLocale("deDE", function()
        local DUI = stub.Load{ login = false }
        T.eq(DUI.LOCALE, "deDE")
    end)
end)

-- The dungeons the client's map table doesn't list yet carry a name of their own,
-- which the world map's pin tooltips show in English on every client. What a
-- player sees is the pin's title on its zone map.
T.test("the map pins' own dungeon names show in the client's language", function()
    local titles = {}
    withLocale("esES", function()
        stub.Load{ login = false, skins = true }
        local P = stub.skins.MapPins
        _G.C_Map = _G.C_Map or {}
        C_Map.GetMapInfo = function() return { mapType = P.ZONE } end
        for _, e in ipairs(P.ENTRANCES) do
            if not e[2] then
                for _, pin in ipairs(P.For(e[3])) do
                    for _, line in ipairs(pin.lines) do titles[line[1]] = true end
                end
            end
        end
    end)
    local es = K.LoadLanguage(K.LanguageFiles().esES, "esES")
    for _, english in ipairs({ "Alcaz Prison", "Blackmaw Hold", "Shaper's Terrace", "Krol'dok Stronghold", "Drowned City" }) do
        T.truthy(es[english] and es[english] ~= "" and es[english] ~= english, english .. " is translated")
        T.truthy(titles[es[english]], english .. " shows its Spanish name on the map")
    end
end)

-- The language picked on Appearance, saved account-wide, is put on as the saved
-- settings load: before any module file runs, so their text reads it too.
T.test("a picked language shows on Daylight UI's text, the client keeps its own", function()
    local de = K.LoadLanguage(K.LanguageFiles().deDE, "deDE")
    local DUI = stub.Load{ login = false, before = function() DaylightUIDB = { language = "deDE" } end }
    T.eq(DUI.LOCALE, "deDE", "the picked language")
    T.eq(DUI.CLIENT_LOCALE, "enUS", "the game's own language stays")
    T.eq(DUI.L["Width"], de["Width"], "German text on an English client")

    withLocale("deDE", function()
        DUI = stub.Load{ login = false, before = function() DaylightUIDB = { language = "enUS" } end }
    end)
    T.eq(DUI.LOCALE, "enUS")
    T.eq(DUI.CLIENT_LOCALE, "deDE")
    T.eq(DUI.L["Width"], "Width", "English on a German client")
    T.eq(next(DUI.L), nil, "none of the client's lines left behind")

    withLocale("deDE", function()
        DUI = stub.Load{ login = false, before = function() DaylightUIDB = { language = "auto" } end }
    end)
    T.eq(DUI.L["Width"], de["Width"], "Automatic is the client's language")
    withLocale("esMX", function()
        DUI = stub.Load{ login = false }
    end)
    T.truthy(next(DUI.L) ~= nil, "Mexican Spanish players get the Spanish lines")
    DUI = stub.Load{ login = false, before = function() DaylightUIDB = { language = "xxXX" } end }
    T.eq(DUI.LOCALE, "enUS", "a language that isn't there falls back to the client's")
end)

-- Each language file is about a megabyte of Lua. The client compiles only its
-- own language's (DaylightUI.toc), the rest wait in DaylightUI_Languages,
-- loaded only for a player who picked another language.
local function localeFilesCompiled(locale, saved)
    local seen, real = {}, _G.loadfile
    _G.loadfile = function(path, ...)
        if type(path) == "string" and path:find("Locales/") then seen[#seen + 1] = path:match("[^/]+$") end
        return real(path, ...)
    end
    stub.ForgetCompiled()
    local DUI
    local ok, err = pcall(withLocale, locale, function()
        DUI = stub.Load{ login = false, before = function() DaylightUIDB = saved end }
    end)
    _G.loadfile = real
    stub.ForgetCompiled()
    if not ok then error(err, 0) end
    table.sort(seen)
    return table.concat(seen, " "), DUI
end

T.test("only the client's own language file is compiled", function()
    T.eq((localeFilesCompiled("enUS")), "Locales.lua", "English: no language file")
    T.eq((localeFilesCompiled("deDE")), "Locales.lua deDE.lua")
    T.eq((localeFilesCompiled("esMX")), "Locales.lua esES.lua", "Mexican Spanish reads the Spanish file")
    T.eq((localeFilesCompiled("zhTW", { language = "auto" })), "Locales.lua zhTW.lua")
    T.eq((localeFilesCompiled("ptBR")), "Locales.lua ptBR.lua", "Brazilian Portuguese reads its own file")
    local files, DUI = localeFilesCompiled("deDE", { language = "deDE" })
    T.eq(files, "Locales.lua deDE.lua", "picking the client's own language loads nothing more")
    T.falsy(C_AddOns.IsAddOnLoaded("DaylightUI_Languages"))
    T.eq(DUI.LOCALE, "deDE")
end)

-- A player who picked a language other than the game's keeps seeing it after
-- a reload: the other languages come from DaylightUI_Languages.
T.test("a picked language other than the client's loads the language addon", function()
    local de = K.LoadLanguage(K.LanguageFiles().deDE, "deDE")
    local fr = K.LoadLanguage(K.LanguageFiles().frFR, "frFR")
    local files, DUI = localeFilesCompiled("enUS", { language = "deDE" })
    T.eq(DUI.LOCALE, "deDE")
    T.eq(DUI.L["Width"], de["Width"], "German on an English client")
    T.truthy(C_AddOns.IsAddOnLoaded("DaylightUI_Languages"), "the language addon loaded")
    T.truthy(files:find("deDE.lua", 1, true), "its files are the core's own")

    withLocale("frFR", function()
        DUI = stub.Load{ login = false, before = function() DaylightUIDB = { language = "deDE" } end }
    end)
    T.eq(DUI.L["Width"], de["Width"], "German on a French client")
    T.eq(DUI.L["Lifetime"], de["Lifetime"] or "Lifetime", "no French line left behind")

    -- esMX is the Spanish file's: picked on an English client it loads it.
    DUI = stub.Load{ login = false, before = function() DaylightUIDB = { language = "esMX" } end }
    T.eq(DUI.LOCALE, "esMX")
    T.truthy(next(DUI.L) ~= nil, "Spanish lines on")

    -- Nothing extra for Automatic, English or a language there's no file for.
    for _, pick in ipairs({ "auto", "enUS", "xxXX" }) do
        withLocale("frFR", function()
            DUI = stub.Load{ login = false, before = function() DaylightUIDB = { language = pick } end }
        end)
        T.falsy(C_AddOns.IsAddOnLoaded("DaylightUI_Languages"), pick .. ": the language addon stays unloaded")
    end
    T.eq(DUI.L["Width"], fr["Width"], "an unknown pick keeps the client's language")
end)

-- Switched off in the AddOns list, the language addon can't load: the picked
-- language falls back to the client's, the way a pick with no file does.
T.test("with the language addon switched off, a pick keeps the client's language", function()
    local fr = K.LoadLanguage(K.LanguageFiles().frFR, "frFR")
    local DUI
    withLocale("frFR", function()
        DUI = stub.Load{ login = false, before = function()
            DaylightUIDB = { language = "deDE" }
            C_AddOns.DisableAddOn("DaylightUI_Languages")
        end }
    end)
    T.eq(DUI.LOCALE, "frFR")
    T.eq(DUI.L["Width"], fr["Width"], "French, the client's")
    DUI = stub.Load{ login = false, before = function()
        DaylightUIDB = { language = "zhTW" }
        C_AddOns.DisableAddOn("DaylightUI_Languages", UnitGUID("player"))
    end }
    T.eq(DUI.LOCALE, "enUS")
    T.eq(DUI.L["Width"], "Width", "English, the client's")
end)

T.test("the language row on Appearance saves account-wide and asks for a reload", function()
    local DUI = stub.Load{ module = true }
    local O = DUI.Options
    local page, row
    for _, p in O.Pages() do
        for _, g in ipairs(p.groups or {}) do
            for _, it in ipairs(g.items or {}) do
                if it.label == "Daylight UI's language" then page, row = p, it end
            end
        end
    end
    T.truthy(row, "a Language row")
    T.eq(page.id, "appearance")
    T.eq(O.Get(page, row), "auto", "Automatic until picked")
    local values = row.choices()
    T.eq(values.deDE, "Deutsch", "each language in its own words")
    T.eq(values.zhCN, "简体中文")
    T.eq(values.zhTW, "傳統中文")
    stub.Dismiss()
    O.Set(page, row, "frFR")
    T.eq(DaylightUIDB.language, "frFR", "saved for the account, not the profile")
    T.truthy(stub.Asked(), "a reload is asked")
    T.eq(DUI.LOCALE, "enUS", "nothing changes until the reload")
    T.eq(row.fetch("koKR"), DUI.Style.ALPHABET_FONTS.korean, "a name in another alphabet drawn in a font that has it")
    T.eq(row.fetch("zhTW"), DUI.Style.ALPHABET_FONTS.traditionalchinese)
end)

-- Players in Taiwan had Daylight UI in English before it had Traditional Chinese:
-- on Automatic they keep English until they have picked Chinese once.
T.test("Traditional Chinese on Automatic waits for an earlier install to pick it", function()
    local tw = K.LoadLanguage(K.LanguageFiles().zhTW, "zhTW")
    local DUI
    local function login(client, saved)
        withLocale(client, function()
            DUI = stub.Load{ login = false, before = function() DaylightUIDB = saved end }
        end)
        return DaylightUIDB
    end
    -- Saved by an earlier version, with and without a DB version, or set back to Automatic.
    for name, old in pairs({
        plain = { version = 5, lastVersion = "3.0.5", profiles = { Default = {} } },
        early = { profiles = { Default = {} } },
        auto = { version = 5, lastVersion = "3.0.5", language = "auto", profiles = { Default = {} } },
    }) do
        local was = old.language
        for _ = 1, 2 do
            login("zhTW", old)
            T.eq(DaylightUIDB.language, was, name .. ": nothing picked for them")
            T.eq(DUI.L["Width"], "Width", name .. ": still English")
            T.eq(next(DUI.L), nil, "no lines put on")
            T.eq((DUI.Options.LanguageChoices()).auto, "Automatic (English)")
        end
    end
    -- Another language picked and dropped again isn't Chinese picked.
    local saved = login("zhTW", { version = 5, language = "enUS", profiles = { Default = {} } })
    saved.language = nil
    login("zhTW", saved)
    T.eq(DUI.L["Width"], "Width", "English picked, then Automatic: English")
    -- Picked, and then Automatic again.
    saved.language = "zhTW"
    login("zhTW", saved)
    T.eq(DUI.L["Width"], tw["Width"], "picked on a Taiwan client")
    T.eq(DUI.LOCALE, "zhTW")
    saved.language = nil
    login("zhTW", saved)
    T.eq(DUI.L["Width"], tw["Width"], "Automatic follows the game from then on")
    T.eq(DUI.LOCALE, "zhTW")
    T.truthy((DUI.Options.LanguageChoices()).auto:find("傳統中文", 1, true), "and the menu says so")
    login("enUS", saved)
    T.eq(DUI.L["Width"], "Width", "in an English game it's English")
    login("enUS", { language = "zhTW" })
    T.eq(DUI.L["Width"], tw["Width"], "picked in an English game")
end)

T.test("picking Traditional Chinese counts at once, before the reload", function()
    local tw = K.LoadLanguage(K.LanguageFiles().zhTW, "zhTW")
    local DUI
    local saved = { version = 5, profiles = { Default = {} } }
    withLocale("zhTW", function()
        DUI = stub.Load{ module = true, before = function() DaylightUIDB = saved end }
    end)
    local O = DUI.Options
    local page, row
    for _, p in O.Pages() do
        for _, g in ipairs(p.groups or {}) do
            for _, it in ipairs(g.items or {}) do
                if it.label == "Daylight UI's language" then page, row = p, it end
            end
        end
    end
    O.Set(page, row, "deDE")
    O.Set(page, row, "auto")
    T.eq(row.choices().auto, "Automatic (English)", "German isn't Chinese")
    O.Set(page, row, "zhTW")
    O.Set(page, row, "auto")
    T.eq(row.choices().auto, "Automatic (傳統中文)")
    withLocale("zhTW", function()
        DUI = stub.Load{ login = false, before = function() DaylightUIDB = saved end }
    end)
    T.isnil(DaylightUIDB.language)
    T.eq(DUI.L["Width"], tw["Width"])
end)

-- A first install follows the game from the start.
T.test("a brand new install on a Taiwan client is in Traditional Chinese on Automatic", function()
    local tw = K.LoadLanguage(K.LanguageFiles().zhTW, "zhTW")
    local DUI
    for _, first in ipairs({ "zhTW", "enUS", "deDE", "ptBR" }) do
        withLocale(first, function()
            DUI = stub.Load{ login = false, before = function() DaylightUIDB = nil end }
        end)
        T.isnil(DaylightUIDB.language, first .. ": on Automatic")
        if first == "zhTW" then T.eq(DUI.L["Width"], tw["Width"], "Chinese from the first login") end
        if first == "ptBR" then T.eq(DUI.L["Width"], "Width", "Brazilian Portuguese still waits for a pick") end
        -- The next login, with what the first one saved.
        local saved = DaylightUIDB
        withLocale("zhTW", function()
            DUI = stub.Load{ login = false, before = function() DaylightUIDB = saved end }
        end)
        T.eq(DUI.L["Width"], tw["Width"], first .. ": Chinese in a Taiwan game after")
    end
end)

-- Brazilian Portuguese is a draft too: a Brazilian client on Automatic
-- keeps English until the player picks it on Home.
T.test("Brazilian Portuguese shows only once it's picked", function()
    local br = K.LoadLanguage(K.LanguageFiles().ptBR, "ptBR")
    local DUI
    for _, pick in ipairs({ "none", "auto" }) do
        withLocale("ptBR", function()
            DUI = stub.Load{ login = false, before = function() DaylightUIDB = { language = pick ~= "none" and pick or nil } end }
        end)
        T.eq(DUI.L["Width"], "Width", pick .. ": English")
        T.eq(next(DUI.L), nil, "no lines put on")
        T.eq((DUI.Options.LanguageChoices()).auto, "Automatic (English)")
    end
    withLocale("ptBR", function()
        DUI = stub.Load{ login = false, before = function() DaylightUIDB = { language = "ptBR" } end }
    end)
    T.eq(DUI.L["Width"], br["Width"], "picked on a Brazilian client")
    T.eq(DUI.LOCALE, "ptBR")
    DUI = stub.Load{ login = false, before = function() DaylightUIDB = { language = "ptBR" } end }
    T.eq(DUI.L["Width"], br["Width"], "and on an English one")
end)

T.test("every language file loads alone, and only for its own language", function()
    for locale, path in pairs(K.LanguageFiles()) do
        local lines, err = K.LoadLanguage(path, locale)
        T.truthy(lines, path .. ": " .. tostring(err))
        T.truthy(next(lines) ~= nil, path .. " has lines")
        local other = K.LoadLanguage(path, locale, locale == "enUS" and "deDE" or "enUS")
        T.eq(next(other), nil, path .. " stores nothing on another client")
    end
end)

-- Every key in a language file must still be shown text. Every translation
-- keeps the key's % holes (a wrong hole errors in string.format in game)
-- and its color and texture codes.
T.test("language files: keys exist, translations keep the holes and codes", function()
    local files = K.LanguageFiles()
    if next(files) == nil then return end
    local DUI = stub.Load(ALL)
    local keys = K.Walk(DUI, K.Scan())
    local bad = {}
    for locale, path in pairs(files) do
        for key, text in pairs(K.LoadLanguage(path, locale) or {}) do
            if not keys[key] then
                bad[#bad + 1] = path .. ": no longer shown: " .. key
            elseif type(text) ~= "string" or text == "" then
                bad[#bad + 1] = path .. ": empty: " .. key
            elseif K.Holes(text) ~= K.Holes(key) then
                bad[#bad + 1] = path .. ": holes differ: " .. key
            elseif K.Codes(text) ~= K.Codes(key) then
                bad[#bad + 1] = path .. ": color codes differ: " .. key
            end
        end
    end
    T.eq(table.concat(bad, "\n"), "")
end)

-- Opens a page and, on a page with tabs, each tab in turn (a tab's cards are
-- only made the first time it shows), calling fn(where) at each.
local function everyTab(DUI, id, fn)
    local P = DUI.OptionsPanel
    P.Show(id)
    local pf = P.PageFrame()
    if not (pf and pf.tabs) then return fn and fn("page " .. id) end
    for _, tab in ipairs(pf.tabs) do
        P.SetTab(tab)
        if fn then fn("page " .. id .. " (" .. tab .. ")") end
    end
end

-- Each language's real lines drawn on every options page, the setup guide
-- and test mode without errors. A translation is only ever text, but this
-- is where one used as more than text would show up.
T.test("every language draws the options, the setup guide and test mode", function()
    for locale, path in pairs(K.LanguageFiles()) do
        local lines = K.LoadLanguage(path, locale)
        local DUI = stub.Load{ module = true, actionbars = true, buffs = true, bags = true, nameplates = true,
            tooltip = true, procs = true, qol = true, auctionhouse = true, chat = true, infopanel = true, skins = true, quests = true,
            locale = function(L) for k, v in pairs(lines) do L[k] = v end end }
        T.eq(DUI.L["Width"], lines["Width"] or "Width", locale .. " is in")
        for id in DUI.Options.Pages() do everyTab(DUI, id) end
        DUI.OptionsPanel.Search("sha")
        local I = DUI.Installer
        I.Show()
        I.Start("tour")
        for _, s in ipairs(I.Steps()) do I.Go(s.id) end
        DUI.SetTestMode(true)
        stub.RunTimers()
        DUI.SetTestMode(false)
    end
end)

T.test("the key scan joins split literals and reads escapes", function()
    local lits = K.Literals('x = L["a " .. "b"]\ny = L[\'it\\\'s\'] z = L[name] w = L["%d of %d"]')
    T.eq(#lits, 3)
    T.eq(lits[1].text, "a b"); T.eq(lits[2].text, "it's"); T.eq(lits[2].line, 2); T.eq(lits[3].text, "%d of %d")
    T.eq(K.Holes("%d of %s, %.1f%%"), "%d %s %.1f %%")
    T.eq(K.Holes("at 100% it turns, 5% of a level"), "", "a plain percent sign is no hole")
end)

T.test("the key set holds the options' and the guide's own text", function()
    local DUI = stub.Load(ALL)
    local keys = K.Walk(DUI, K.Scan())
    T.truthy(keys["Appearance"], "a core page")
    T.truthy(keys["Snap to grid"], "an item label")
    T.truthy(keys["Thin"], "a dropdown value")
    T.truthy(keys["What's included"], "a guide page")
    T.truthy(keys["Reset page"], "an L literal")
    T.truthy(keys["Shows a sample of just this frame while you edit it, and every change "
        .. "as you make it. Stays on across pages until you switch it off; combat ends it."], "a split literal")
    T.truthy(keys["Drop it on a line"], "a tooltip design hint lead")
    T.truthy(keys[" move the picked piece."], "the tooltip design keys hint")
    T.truthy(keys["Robe of the Evening Star"], "the tooltip sample item name")
    T.truthy(keys["Daylight UI's own card, laid out in rows."], "a tooltip looks sample line")
    T.truthy(keys["Cast, cost and range"], "a tooltip layout piece label")
    -- The pair previews' names and lines are drawn through L too, so the key
    -- set must hold them.
    T.truthy(keys["Borders light up, with a soft light around them."], "a border glow look's line")
    T.truthy(keys["Icons only"], "a spell cost look's name")
    T.truthy(keys["No reminders."], "a missing buffs look's line")
    T.truthy(keys["The border runs around both."], "a portrait look's line from the module's own Sample.lua")
    T.truthy(keys["Blackmaw Hold"], "a map pin fallback dungeon name")
    T.truthy(keys["Powderfuse Port"], "a map pin fallback travel destination name")
end)

T.test("search finds a setting by its shown text and by its English", function()
    local DUI = stub.Load{ module = true, locale = function(L) L["Snap to grid"] = "Am Raster einrasten" end }
    local O = DUI.Options
    local function found(q)
        for _, hit in ipairs(O.Search(q)) do
            if hit.item.key == "gridSnap" then return true end
        end
    end
    T.truthy(found("raster"), "the shown text")
    T.truthy(found("snap to"), "the English")
end)

-- ---------------------------------------------------------------------
-- The pseudo sweep: every string looked up through L comes back «wrapped».
-- Text drawn on an options page or a guide page with two letters in a row
-- outside the wraps was drawn without L or Options.Text.
-- ---------------------------------------------------------------------

local function pseudo(L)
    setmetatable(L, { __index = function(_, k) return "«" .. tostring(k) .. "»" end })
end

-- Texts that are right in English everywhere, with the reason.
local ALLOW = {
    ["DaylightUI"] = "the name",
    ["Daylight 123"] = "the font sample on the guide's font cards",
    ["Discord"] = "the name, beside the version",
    ["vtest"] = "the version (the fake game's DUI.VERSION)",
    ["Tester"] = "the fake player's name on the guide's sample frames",
    ["Torol Sadeas"] = "a sample target's name (names aren't translated)",
    ["Navani"] = "the unit frames' sample focus (names aren't translated)",
    ["Dalinar"] = "the PvP frames' sample flag carrier (names aren't translated)",
    ["Vivenna"] = "the PvP frames' second sample flag carrier (names aren't translated)",
    ["Syl"] = "the unit frames' sample pet (names aren't translated)",
    ["Kaladin"] = "a sample party/raid member (names aren't translated)",
    ["Jasnah"] = "a sample friendly player in the welcome's class icons preview (names aren't translated)",
    ["Lift"] = "a sample party member (names aren't translated)",
    ["Bridge Four"] = "the nameplate preview's sample guild (names aren't translated)",
    ["Band of Accuria"] = "the loot roll sample's item (the game's own name in game, its English one in the tests)",
    ["Robe of Volatile Power"] = "the loot roll sample's other item (as above)",
    ["Bram"] = "a loot roll sample player (names aren't translated)",
    ["Kaelith"] = "a loot roll sample player (names aren't translated)",
    ["Mira"] = "a loot roll sample player (names aren't translated)",
    ["Tomas"] = "a loot roll sample player (names aren't translated)",
    ["Sera"] = "a loot roll sample player (names aren't translated)",
    ["Ilyra"] = "a loot roll sample player (names aren't translated)",
    ["Doran"] = "a loot roll sample player (names aren't translated)",
}

local function leftover(text)
    local s = text
    -- Innermost pair first. Found by whole characters, not a byte class: «
    -- and » share their first byte with · and other marks a text may hold.
    repeat
        local before = s
        local open, from = nil, 1
        while true do
            local at = s:find("«", from, true)
            if not at then break end
            open, from = at, at + 1
        end
        local close = open and s:find("»", open, true)
        if close then s = s:sub(1, open - 1) .. s:sub(close + #"»") end
    until s == before
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
    if not s:find("%a%a") or ALLOW[s] then return nil end
    for allowed in pairs(ALLOW) do
        -- A name too wide for its frame loses letters off its end.
        if #s >= 3 and allowed:sub(1, #s) == s then return nil end
    end
    for allowed in pairs(ALLOW) do
        s = s:gsub(allowed:gsub("%p", "%%%0"), "")
    end
    if s:find("%a%a") then return s end
end

local function walk(frame, where, bad, seen)
    seen = seen or {}
    if seen[frame] then return end
    seen[frame] = true
    for _, child in ipairs(stub.Children(frame)) do
        if child.__type == "FontString" then
            local text = child:GetText()
            -- child.english: text that stays English on purpose (the patch notes).
            if type(text) == "string" and child:IsVisible() and not child.english then
                local rest = leftover(text)
                if rest then bad[#bad + 1] = where .. ": " .. text end
            end
        elseif child.IsVisible and child:IsVisible() then
            walk(child, where, bad, seen)
        end
    end
end

T.test("pseudo sweep: every options page outside NOT_YET draws only translated text", function()
    local DUI = stub.Load{ module = true, actionbars = true, buffs = true, bags = true, nameplates = true,
        tooltip = true, procs = true, qol = true, auctionhouse = true, chat = true, infopanel = true, skins = true, quests = true, locale = pseudo }
    local bad = {}
    for id, page in DUI.Options.Pages() do
        if not K.NOT_YET[page.scope] then
            everyTab(DUI, id, function(where) walk(DUI.OptionsPanel.Frame(), where, bad) end)
        end
    end
    DUI.OptionsPanel.Search("sha")
    walk(DUI.OptionsPanel.Frame(), "search", bad)
    T.eq(table.concat(bad, "\n"), "")
end)

-- A picked language goes on after the core's files ran: any of the core's
-- text read while loading (a table of labels made at file load) would stay in
-- the client's language. A pseudo language picked this way finds them.
T.test("a picked language reaches text the core reads while loading", function()
    -- A German client: text kept from load time is German, and the pseudo
    -- language can't turn it back.
    local DUI
    withLocale("deDE", function()
        DUI = stub.Load{ module = true, actionbars = true, buffs = true, bags = true, nameplates = true,
            tooltip = true, procs = true, qol = true, auctionhouse = true, chat = true, infopanel = true, skins = true, quests = true,
            before = function() DaylightUIDB = { language = "xxXX" } end,
            locale = function(_, D) D.AddLanguage("xxXX", pseudo) end }
    end)
    T.eq(DUI.LOCALE, "xxXX")
    local bad = {}
    for id, page in DUI.Options.Pages() do
        if not K.NOT_YET[page.scope] then
            everyTab(DUI, id, function(where) walk(DUI.OptionsPanel.Frame(), where, bad) end)
        end
    end
    DUI.OptionsPanel.Search("sha")
    walk(DUI.OptionsPanel.Frame(), "search", bad)
    local I = DUI.Installer
    I.Show()
    walk(DUI.InstallerUI.Frame(), "guide welcome", bad)
    I.Start("tour")
    for _, s in ipairs(I.Steps()) do
        I.Go(s.id)
        walk(DUI.InstallerUI.Frame(), "guide " .. s.id, bad)
    end
    T.eq(table.concat(bad, "\n"), "")
end)

T.test("pseudo sweep: every setup guide page draws only translated text", function()
    local DUI = stub.Load{ module = true, actionbars = true, buffs = true, bags = true, nameplates = true,
        tooltip = true, procs = true, qol = true, auctionhouse = true, chat = true, infopanel = true, skins = true, quests = true, locale = pseudo }
    local I = DUI.Installer
    local bad = {}
    I.Show()
    walk(DUI.InstallerUI.Frame(), "guide welcome", bad)
    I.Start("tour")
    for _, s in ipairs(I.Steps()) do
        I.Go(s.id)
        walk(DUI.InstallerUI.Frame(), "guide " .. s.id, bad)
    end
    T.eq(table.concat(bad, "\n"), "")
end)

-- The addon's frames in the world with test mode's samples up: the info
-- panel (meter, data texts, threat meter), the flight timer, the quest
-- tracker, the chat's copy window, the AFK screen and the zone title.
local WORLD_ALLOW = {
    "Kaladin", "Shallan", "Jasnah", "Adolin", "Lift", "Navani", "Dalinar", "Szeth", "Renarin", "Teft", "Rock",
    "Sigzil", "Lopen", "Moash", "Venli", "Rlain", "Taravangian", "Hoid", "Wit", "Syl",   -- sample players
    "fps", "ms",                                                                          -- units
    "Human",                                     -- the game's own word, UnitRace's localized name (the AFK card)
}

T.test("pseudo sweep: our frames in the world draw only translated text", function()
    local DUI = stub.Load{ module = true, actionbars = true, buffs = true, bags = true, nameplates = true,
        tooltip = true, procs = true, qol = true, auctionhouse = true, chat = true, infopanel = true, skins = true, quests = true, locale = pseudo }
    local before = {}
    for _, name in ipairs(WORLD_ALLOW) do before[name] = ALLOW[name]; ALLOW[name] = ALLOW[name] or "world sample" end
    DUI.SetTestMode(true)
    stub.RunTimers()
    local M = stub.infopanel.Meter
    M.Draw()
    if M.strip then M.UpdateStrip(); M.strip:Show() end   -- its buttons show on hover
    stub.chatModule.Copy.Show(ChatFrame1)
    stub.qol.Afk.Preview()
    stub.qol.ZoneTitle.Preview()
    stub.qol.Campfire.Preview()
    stub.qol.Campfire.Rested()
    local bad, wrapped = {}, {}
    local function count(frame)
        for _, child in ipairs(stub.Children(frame)) do
            if child.__type == "FontString" then
                local text = child:GetText()
                if child:IsVisible() and type(text) == "string" and text:find("«", 1, true) then
                    wrapped[#wrapped + 1] = text
                end
            elseif child.IsVisible and child:IsVisible() then
                count(child)
            end
        end
    end
    for _, name in ipairs({ "DaylightUIInfoPanel", "DaylightUIDamageMeter", "DaylightUIThreatMeter",
                            "DaylightUIFlightTimer", "DaylightUIQuestTracker", "DaylightUIChatCopy",
                            "DaylightUIChatPanel", "DaylightUIAfkScreen", "DaylightUIZoneTitle", "DaylightUICampfire" }) do
        local f = _G[name]
        if f then walk(f, name, bad); count(f) end
    end
    for _, name in ipairs(WORLD_ALLOW) do ALLOW[name] = before[name] end
    T.eq(table.concat(bad, "\n"), "")
    -- The sweep really saw the samples (the meter's mode, the AFK card...).
    T.truthy(#wrapped >= 5, "translated texts seen: " .. table.concat(wrapped, " | "))
end)

T.test("pseudo sweep: test mode (bars, buffs)", function()
    local DUI = stub.Load{ actionbars = true, buffs = true, bags = true, locale = pseudo }
    local bad = {}
    DUI.SetTestMode(true)
    walk(UIParent, "test mode", bad)
    DUI.SetTestMode(false)
    T.eq(table.concat(bad, "\n"), "")
end)

-- The spellbook and talents window (Book/), both pages. Spell, talent, school
-- and tree names come from the game (already in the player's language).
T.test("pseudo sweep: the spellbook and talents window", function()
    local BW = require("bookworld")
    local DUI = stub.Load{ locale = pseudo, before = function()
        BW.world()()
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = true } } } } }
    end }
    local B = DUI.Book.Window
    -- Every string the fake game hands over, plus its upper case for section titles.
    local added, seen = {}, {}
    local function allow(t)
        if seen[t] then return end
        seen[t] = true
        for _, v in pairs(t) do
            if type(v) == "string" then
                for _, w in ipairs({ v, v:upper() }) do
                    if not ALLOW[w] then ALLOW[w] = "the game's text"; added[#added + 1] = w end
                end
            elseif type(v) == "table" then allow(v) end
        end
    end
    allow(BW.book); allow(BW.tree)
    local bad = {}
    BW.Open(BW.SPELLBOOK)
    DUI.Win.Followers.Tick()
    stub.RunTimers()
    walk(B.frame, "spellbook", bad)
    B.Show("talents")
    stub.RunTimers()
    walk(B.frame, "talents", bad)
    for _, w in ipairs(added) do ALLOW[w] = nil end
    T.eq(table.concat(bad, "\n"), "")
end)

-- The profession window (Craft/): a profession, a recipe, a slot picked,
-- crafting under way. Profession, recipe, item and slot names come from
-- the game.
T.test("pseudo sweep: the profession window", function()
    local PW = require("craftworld")
    local DUI = stub.Load{ locale = pseudo, before = PW.world({}) }
    local C = DUI.Craft.Window
    local added = {}
    local function allow(w)
        for _, v in ipairs({ w, w:upper() }) do
            if not ALLOW[v] then ALLOW[v] = "the game's text"; added[#added + 1] = v end
        end
    end
    for _, p in ipairs(PW.state.profs) do
        allow(p.name)
        for _, r in ipairs(p.recipes) do allow(r.name) end
        for _, s in ipairs(p.slots or {}) do allow(s) end
    end
    for _, n in pairs(PW.ITEMS) do allow(n) end
    for _, c in pairs(PW.CATEGORIES) do allow(c.name) end
    allow("Cooking Fire")
    local bad = {}
    PW.Open(197)
    stub.RunTimers()
    DUI.Win.Followers.Tick()
    T.truthy(DUI.Win.IsOpen(C.frame), "the profession window opened")
    walk(C.frame, "professions", bad)
    DUI.Craft.List.PickSlot(2)
    walk(C.frame, "professions, a slot", bad)
    DUI.Craft.Make.Create()
    walk(C.frame, "professions, making", bad)
    PW.Cast()
    stub.RunTimers()
    for _, w in ipairs(added) do ALLOW[w] = nil end
    T.eq(table.concat(bad, "\n"), "")
end)

-- The group finder window (Lfg/): Find a group with a group opened, List
-- yourself, Who. Activity, category, people, guild, zone, race and class
-- names and the notes come from the game.
T.test("pseudo sweep: the group finder window", function()
    local LW = require("lfgworld")
    local DUI = stub.Load{ locale = pseudo, before = LW.world({}) }
    local G = DUI.Lfg.Window
    local added = {}
    local function allow(w)
        if type(w) ~= "string" or w == "" then return end
        for _, v in ipairs({ w, w:upper() }) do
            if not ALLOW[v] then ALLOW[v] = "the game's text"; added[#added + 1] = v end
        end
    end
    for _, a in pairs(LW.ACTIVITIES) do allow(a.fullName) end
    for _, c in pairs(LW.CATEGORIES) do allow(c.name) end
    for _, g in pairs(LW.GROUPS) do allow(g[1]) end
    for _, r in ipairs(LW.Sample()) do
        allow(r.comment)
        for _, m in ipairs(r.members) do allow(m.name); allow(m.areaName) end
    end
    for _, w in ipairs(LW.WHO) do
        for _, k in ipairs({ "fullName", "fullGuildName", "raceStr", "classStr", "area" }) do allow(w[k]) end
    end
    for i = 1, 4 do allow(_G["GROUP_FINDER_GENERAL_PLAYSTYLE" .. i]) end   -- the game's playstyle words
    -- The note box's hint is the game's own words, set as its page sets them.
    for _, k in ipairs({ "DESCRIPTION_OF_YOUR_GROUP", "DESCRIPTION_OF_YOUR_GROUP_MANDATORY", "LFG_AUTHENTICATOR_DESCRIPTION_BOX" }) do allow(_G[k]) end
    -- A member's level and class (the game's class word).
    for _, r in ipairs(LW.Sample()) do
        for _, m in ipairs(r.members) do
            local what = m.level .. " " .. DUI.Lfg.Rows.ClassWord(m.classFilename)
            allow(what)
            if m.areaName then allow(what .. "  ·  " .. m.areaName) end
        end
    end
    -- The card's header: the leader's class word, with how long ago it was listed.
    for _, r in ipairs(LW.Sample()) do
        local lead = r.members[1]
        if lead then allow(DUI.Lfg.Rows.ClassWord(lead.classFilename)) end
    end
    local bad = {}
    LW.Toggle(1)
    stub.RunTimers()
    DUI.Win.Followers.Tick()
    T.truthy(DUI.Win.IsOpen(G.frame), "the group finder opened")
    stub.Key(G.ShowTab, "find", true)
    stub.RunTimers()
    DUI.Lfg.Browse.Toggle(17)
    walk(G.frame, "group finder, find", bad)
    stub.Key(G.ShowTab, "list", true)
    walk(G.frame, "group finder, list", bad)
    stub.Key(G.ShowTab, "who", true)
    stub.RunTimers()
    walk(G.frame, "group finder, who", bad)
    for _, w in ipairs(added) do ALLOW[w] = nil end
    T.eq(table.concat(bad, "\n"), "")
end)

-- The social window (Social/): Friends, Recent allies, Requests, Raid.
-- Friends' and allies' names, their characters, zones, races, games and
-- notes, the raid's names and saved raids come from the game.
T.test("pseudo sweep: the social window", function()
    local SW = require("socialworld")
    local DUI = stub.Load{ locale = pseudo, before = SW.world({ raid = SW.Roster() }) }
    local G = DUI.Social.Window
    local added = {}
    local function allow(w)
        if type(w) ~= "string" or w == "" then return end
        for _, v in ipairs({ w, w:upper() }) do
            if not ALLOW[v] then ALLOW[v] = "the game's text"; added[#added + 1] = v end
        end
    end
    for _, f in ipairs(SW.Friends()) do
        allow(f.accountName)
        local g = f.gameAccountInfo
        allow(g.characterName); allow(g.areaName); allow(g.raceName); allow(g.richPresence)
        if g.characterName then allow(f.accountName .. "  " .. g.characterName) end
        allow(f.note); allow(f.customMessage)
    end
    for _, a in ipairs(SW.Allies()) do allow(a.characterData.name) end
    allow("Bramblefoot#2231"); allow("Nyx#9810")
    for _, m in ipairs(SW.Roster()) do allow(m[1]); allow(m[1]:match("^(%S+)")) end
    allow("Molten Core"); allow("Onyxia's Lair"); allow("40 Player")
    local bad = {}
    SW.Toggle()
    stub.RunTimers()
    DUI.Win.Followers.Tick()
    T.truthy(DUI.Win.IsOpen(G.frame), "the social window opened")
    walk(G.frame, "social, friends", bad)
    for _, id in ipairs({ "allies", "requests", "raid" }) do
        stub.Key(G.ShowTab, id, true)
        stub.RunTimers()
        walk(G.frame, "social, " .. id, bad)
    end
    for _, w in ipairs(added) do ALLOW[w] = nil end
    T.eq(table.concat(bad, "\n"), "")
end)

-- The mailbox window (Mail/): the Inbox with a letter open, Send, Ledger.
-- Senders, subjects and letters' words come from the game.
T.test("pseudo sweep: the mailbox window", function()
    local MW = require("mailworld")
    local LETTERS = { { sender = "Brannoc Ironhide", subject = "Ore money", money = 15000, body = "For the ore." },
                      { sender = "Thaxton Ashby", subject = "Hello" } }
    local DUI = stub.Load{ locale = pseudo, before = MW.world({ letters = LETTERS }) }
    local M = DUI.Mail.Window
    local added = {}
    local function allow(w)
        if type(w) ~= "string" or w == "" then return end
        for _, v in ipairs({ w, w:upper() }) do
            if not ALLOW[v] then ALLOW[v] = "the game's text"; added[#added + 1] = v end
        end
    end
    for _, l in ipairs(LETTERS) do allow(l.sender); allow(l.subject); allow(l.body) end
    local bad = {}
    MW.Open()
    stub.RunTimers()
    DUI.Win.Followers.Tick()
    T.truthy(DUI.Win.IsOpen(M.frame), "the mailbox window opened")
    walk(M.frame, "mailbox, inbox", bad)
    DUI.Mail.Inbox.Pick(1)
    stub.RunTimers()
    walk(M.frame, "mailbox, a letter", bad)
    for _, id in ipairs({ "send", "ledger" }) do
        M.ShowTab(id)
        stub.RunTimers()
        walk(M.frame, "mailbox, " .. id, bad)
    end
    for _, w in ipairs(added) do ALLOW[w] = nil end
    T.eq(table.concat(bad, "\n"), "")
end)

-- The Legacy window (Legacy/): Progress, Challenges, Legacy trees. Reward,
-- category, challenge, step and talent names come from the game.
T.test("pseudo sweep: the Legacy window", function()
    local LGW = require("legacyworld")
    local DUI = stub.Load{ locale = pseudo, before = LGW.world({}) }
    local G = DUI.Legacy.Window
    local added = {}
    local function allow(w)
        if type(w) ~= "string" or w == "" then return end
        for _, v in ipairs({ w, w:upper() }) do
            if not ALLOW[v] then ALLOW[v] = "the game's text"; added[#added + 1] = v end
        end
    end
    for _, lv in ipairs(LGW.Levels()) do for _, r in ipairs(lv.rewards) do allow(r.name) end end
    for _, c in ipairs(LGW.Categories()) do allow(c.name) end
    for _, a in ipairs(LGW.Achievements()) do
        allow(a.name); allow(a.desc)
        for _, st in ipairs(a.steps or {}) do allow(st.text) end
    end
    allow("Toy"); allow("Pet"); allow("Tabard"); allow("Mount")
    for _, t in pairs(LGW.Trees()) do
        for _, n in ipairs(t.nodes) do for _, e in ipairs(n.choices or { n.id * 10 }) do allow("Perk " .. e) end end
    end
    local bad = {}
    LGW.Toggle()
    stub.RunTimers()
    DUI.Win.Followers.Tick()
    T.truthy(DUI.Win.IsOpen(G.frame), "the Legacy window opened")
    walk(G.frame, "legacy, progress", bad)
    for _, id in ipairs({ "challenges", "trees" }) do
        stub.Key(G.ShowTab, id)
        stub.RunTimers()
        walk(G.frame, "legacy, " .. id, bad)
    end
    for _, w in ipairs(added) do ALLOW[w] = nil end
    T.eq(table.concat(bad, "\n"), "")
end)

-- The inspect window (Inspect/), both pages, empty and filled. Their name,
-- guild, item, enchant and talent names come from the game.
T.test("pseudo sweep: the inspect window", function()
    local CW, IW, BW = require("charworld"), require("inspectworld"), require("bookworld")
    local gear = { target = {
        [1] = CW.item("Lionheart Helm", { quality = 4, level = 65, enchantId = 2583, enchant = "+10 Defense" }),
        [16] = CW.item("Ashkandi", { quality = 4, level = 77 }),
    } }
    local DUI = stub.Load{ locale = pseudo, before = IW.world({ gear = gear, itemLevel = { target = 63.4 }, late = true }) }
    local I = DUI.Inspect.Window
    local added, seen = {}, {}
    local function allow(t)
        if seen[t] then return end
        seen[t] = true
        for _, v in pairs(t) do
            if type(v) == "string" then
                for _, w in ipairs({ v, v:upper() }) do
                    if not ALLOW[w] then ALLOW[w] = "the game's text"; added[#added + 1] = w end
                end
            elseif type(v) == "table" then allow(v) end
        end
    end
    allow(BW.trees[IW.CONFIG]); allow(gear)
    allow({ "Garrick", "Garrick Stone", "+10 Defense" })
    local bad = {}
    IW.Inspect("target")
    stub.RunTimers()
    DUI.Win.Followers.Tick()
    T.truthy(DUI.Win.IsOpen(I.frame), "the inspect window opened")
    walk(I.frame, "inspect, no gear yet", bad)
    IW.Arrive("target")
    stub.RunTimers()
    walk(I.frame, "inspect gear", bad)
    I.Show("talents")
    stub.RunTimers()
    walk(I.frame, "inspect talents", bad)
    for _, w in ipairs(added) do ALLOW[w] = nil end
    T.eq(table.concat(bad, "\n"), "")
end)

