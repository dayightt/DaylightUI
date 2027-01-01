-- Daylight UI's own text in the player's language. English text is the key
-- and the fallback: L["Width"] gives "Width" when the language has no line,
-- so a missing line never breaks anything and a half-done language still
-- helps. Nothing is ever stored on a miss (the tests read the table).
--
-- Each language gets a file next to this one (deDE.lua, ...), listed in
-- DaylightUI.toc for its own client only and in DaylightUI_Languages' .toc,
-- that hands its lines over in a function:
--   local _, DUI = ...
--   DUI.AddLanguage("deDE", function(L)
--   L["Width"] = "Breite"
--   end)
-- One English text that needs two words in some language gets a context at the
-- call that differs: L["Text@@meaning"]. The context says what the text means there,
-- never where it shows, so it fits every language and any window. A language that
-- needs it adds a line for that whole key; the others keep showing their L["Text"].
-- Whole sentences with string.format holes, never sentences glued from
-- pieces (word order differs). Saved things stay English: setting keys,
-- dropdown keys, profile names, slash commands and their words.
-- Module files read it as `local L = DaylightUI.L`.
--
-- The language can be picked on the options' Home page. Saved variables
-- arrive only after every core file has run, so the client's language goes
-- on first and the pick replaces it as they load (DUI.UseLanguage, from
-- Core.lua's ADDON_LOADED), before any module file runs. Core files must
-- not keep L's text from while they load: look it up when drawing.

local _, DUI = ...

-- The game's own language. The game's text (spell tooltips, item names)
-- is always in this one, whatever is picked.
DUI.CLIENT_LOCALE = GetLocale and GetLocale() or "enUS"
-- The language of Daylight UI's own text.
DUI.LOCALE = DUI.CLIENT_LOCALE

local function english(L, key)
    local at = type(key) == "string" and key:find("@@", 1, true)
    if at then return L[key:sub(1, at - 1)] end
    return key
end
DUI.L = setmetatable({}, { __index = english })

-- The languages there are, in the menu's order, each named in its own words.
DUI.LANGUAGES = {
    { "enUS", "English" }, { "deDE", "Deutsch" }, { "esES", "Español" }, { "frFR", "Français" },
    { "ptBR", "Português do Brasil" }, { "ruRU", "Русский" }, { "koKR", "한국어" }, { "zhCN", "简体中文" }, { "zhTW", "傳統中文" },
}
-- Clients whose language shares another's file.
DUI.LANGUAGE_FILE = { esMX = "esES", enGB = "enUS" }

-- On only once a player picks one, so a client in that language keeps English
-- on Automatic: drafts no native speaker has checked whole, and Traditional
-- Chinese, which came when players in Taiwan already had Daylight UI in English.
DUI.LANGUAGE_PICKED_ONLY = { zhTW = true, ptBR = true }
-- Of those, the ones Automatic does show to a new install, and to a player who
-- has picked the language once. Installs from before stay in English.
DUI.LANGUAGE_FIRST = { zhTW = true }

local fills = {}
local later = {}

-- A core file that keeps text in a table at load (labels, sample names) builds
-- it in here instead: it runs once the picked language is on, and at once
-- after that (modules load later).
function DUI.WithLanguage(fn)
    if later then later[#later + 1] = fn else fn() end
end

local function fileOf(locale)
    return DUI.LANGUAGE_FILE[locale] or locale
end

-- The client compiles only its own language's file (DaylightUI.toc). The
-- others live in this load-on-demand addon, loaded only for a player who
-- picked a language that isn't the client's.
DUI.LANGUAGES_ADDON = "DaylightUI_Languages"

local function known(locale)
    for _, lang in ipairs(DUI.LANGUAGES) do
        if lang[1] == locale then return true end
    end
    return false
end

-- Loads the other languages' files. Switched off in the AddOns list or not
-- installed, the client says no and the pick falls back like one with no file.
local function loadOthers()
    local A = C_AddOns
    if not (A and type(A.LoadAddOn) == "function") then return end
    A.LoadAddOn(DUI.LANGUAGES_ADDON)
end

function DUI.AddLanguage(locale, fill)
    -- The language addon lists the client's own file too: it is in already.
    if fills[locale] then return end
    fills[locale] = fill
    if locale == fileOf(DUI.LOCALE) and not DUI.LANGUAGE_PICKED_ONLY[locale] then fill(DUI.L) end
end

-- Remembers which of LANGUAGE_FIRST Automatic may show from now on: all of them
-- for a brand new install (fresh), else the one the player has picked.
function DUI.AllowAutomatic(root, fresh)
    for locale in pairs(DUI.LANGUAGE_FIRST) do
        if fresh or root.language == locale then
            if type(root.autoLanguage) ~= "table" then root.autoLanguage = {} end
            root.autoLanguage[locale] = true
        end
    end
end

-- Whether a client in this language gets it on Automatic, or English.
function DUI.ShownOnAutomatic(root, locale)
    local file = fileOf(locale)
    if not DUI.LANGUAGE_PICKED_ONLY[file] then return true end
    return type(root.autoLanguage) == "table" and root.autoLanguage[file] == true
end

-- Puts the picked language on, once, as the saved variables load. nil or
-- "auto" keeps the client's (or English: ShownOnAutomatic); a language with no file here does too. The
-- other languages' lines are let go after, so only one is ever kept.
function DUI.UseLanguage(root)
    if not later then return end
    local pick = root.language
    local want = DUI.CLIENT_LOCALE
    if type(pick) == "string" and pick ~= "enUS" and not fills[fileOf(pick)] and known(fileOf(pick)) then
        loadOthers()
    end
    if type(pick) == "string" and pick ~= "auto" and (pick == "enUS" or fills[fileOf(pick)]) then want = pick end
    -- AddLanguage left these out: they go on now.
    local held = DUI.LANGUAGE_PICKED_ONLY[fileOf(want)] and (want == pick or DUI.ShownOnAutomatic(root, want))
    if fileOf(want) ~= fileOf(DUI.LOCALE) or held then
        local L = DUI.L
        for k in pairs(L) do L[k] = nil end
        setmetatable(L, { __index = english })
        local fill = fills[fileOf(want)]
        if fill then fill(L) end
    end
    DUI.LOCALE = want
    fills = {}
    local waiting = later
    later = nil
    for _, fn in ipairs(waiting or {}) do DUI.SafeCall(fn) end
end
