-- What Find a group's filters keep, and what they remember. The rules are LFG Forever's
-- (its list panel), applied as soon as a filter changes instead of on the next search;
-- only the languages go to the server (C_LFGList.Search's language argument), since a
-- listing carries no language: a change there lights Refresh.
--
-- Every rule lets a listing through when it can't read what it needs (a secret or
-- missing field), except "Only with" classes, which needs to see each class it asks
-- for. Your own listing always passes.
--
-- The filters are kept per character, the saved sets for the whole account.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg
local L = DUI.L

local Filters = {}
ns.Filters = Filters

Filters.ROLES = { "TANK", "HEALER", "DAMAGER" }
Filters.HAS = { "TANK", "HEALER" }
Filters.STYLES = { 1, 2, 3, 4 }   -- Enum.LFGEntryGeneralPlaystyle: Learning, Relaxed, Competitive, Carry Offered
-- The places a group has for each role, by its size. A dungeon or raid listing takes
-- the size of its largest activity; anything else counts as five. Not the server's
-- remaining counts, which are wrong outside dungeons (ten tanks wanted for Upper
-- Blackrock Spire).
Filters.SLOTS = {
    [5] = { TANK = 1, HEALER = 1, DAMAGER = 3 },
    [10] = { TANK = 2, HEALER = 2, DAMAGER = 6 },
    [20] = { TANK = 2, HEALER = 4, DAMAGER = 14 },
    [40] = { TANK = 3, HEALER = 8, DAMAGER = 29 },
}
Filters.SIZED = { [2] = true, [114] = true }   -- Dungeons, Raids
Filters.MAX_LEVEL = 999
Filters.SETS = 20          -- saved sets, at most
Filters.NAME = 20          -- letters in a set's name, at most
Filters.ADD = 100          -- letters added to a whisper, at most

-- The game's class order. Forever's client loads the classic nine
-- (Blizzard_FrameXMLBase/Camelot/Constants.lua); this is that list, for a client
-- that has none.
Filters.CLASSES = { "WARRIOR", "PALADIN", "PRIEST", "SHAMAN", "DRUID", "ROGUE", "MAGE", "WARLOCK", "HUNTER" }
function Filters.Classes()
    if type(CLASS_SORT_ORDER) == "table" and #CLASS_SORT_ORDER > 0 then return CLASS_SORT_ORDER end
    return Filters.CLASSES
end

local secret = DUI.IsSecret
local function plain(v) if secret(v) then return nil end return v end

-- The defaults: nothing narrows. Players' roles, classes and every playstyle start
-- ticked, as LFG Forever's boxes do.
function Filters.Defaults()
    local s = { need = {}, has = {}, without = {}, with = {}, roles = {}, classes = {}, styles = {},
        levels = { min = 0, max = 0 }, languages = {} }
    for _, role in ipairs(Filters.ROLES) do s.roles[role] = true end
    for _, c in ipairs(Filters.Classes()) do s.classes[c] = true end
    for _, id in ipairs(Filters.STYLES) do s.styles[id] = true end
    return s
end

Filters.state = Filters.Defaults()

-- Additions typed into the panel's two whisper boxes. This session only: never saved.
Filters.add = { ask = "", invite = "" }

-- Reading a saved record: only the shapes the defaults have, anything else back to
-- its default. A box the record doesn't name keeps its default.
local function level(v)
    if type(v) ~= "number" or v ~= math.floor(v) or v < 1 or v > Filters.MAX_LEVEL then return 0 end
    return v
end

function Filters.Clean(t)
    local s = Filters.Defaults()
    if type(t) ~= "table" then return s end
    local function bools(key, keys)
        local src = t[key]
        if type(src) ~= "table" then return end
        for _, k in ipairs(keys) do
            if type(src[k]) == "boolean" then s[key][k] = src[k] end
        end
    end
    bools("need", Filters.ROLES)
    bools("has", Filters.HAS)
    bools("roles", Filters.ROLES)
    bools("classes", Filters.Classes())
    bools("styles", Filters.STYLES)
    for _, key in ipairs({ "without", "with" }) do
        if type(t[key]) == "table" then
            for _, c in ipairs(Filters.Classes()) do if t[key][c] == true then s[key][c] = true end end
        end
    end
    if type(t.levels) == "table" then
        local lo, hi = level(t.levels.min), level(t.levels.max)
        -- A low end above the high one comes down to it, as the game's level boxes do
        -- (no high end: nothing to fix).
        if hi > 0 and lo > hi then lo = hi end
        s.levels = { min = lo, max = hi }
    end
    if type(t.languages) == "table" then
        for code, on in pairs(t.languages) do
            if type(code) == "string" and on == true then s.languages[code] = true end
        end
    end
    return s
end

function Filters.Copy(s)
    return Filters.Clean(s)
end

-- Saved per character, as the player last left them.
local function charTable()
    local char = DUI.DB.Character()
    if type(char) ~= "table" then return nil end
    if type(char.lfg) ~= "table" then char.lfg = {} end
    return char.lfg
end
Filters.CharTable = charTable

function Filters.Load()
    local t = charTable()
    Filters.state = Filters.Clean(t and t.filters)
    Filters.loaded = true
end

-- Favorite activities (a star in the activity menu), this character's: id -> true.
-- Stars only on dungeons and raids, as LFG Forever's.
Filters.STARRED = { [2] = true, [114] = true }

function Filters.Favorites()
    local t = charTable()
    if not t then return {} end
    if type(t.favorites) ~= "table" then t.favorites = {} end
    return t.favorites
end

function Filters.SetFavorite(id, on)
    if type(id) ~= "number" then return end
    Filters.Favorites()[id] = on and true or nil
end

-- What Find a group searched last, this character's: { category, activities } in tick
-- order. Whole numbers of at least 1, each once.
function Filters.Selection()
    local t = charTable()
    local s = t and t.search
    if type(s) ~= "table" then return nil end
    local cat = s.category
    if type(cat) ~= "number" or cat < 1 or cat ~= math.floor(cat) then return nil end
    local acts, seen = {}, {}
    for _, id in ipairs(type(s.activities) == "table" and s.activities or {}) do
        if type(id) == "number" and id >= 1 and id == math.floor(id) and not seen[id] then
            seen[id] = true
            acts[#acts + 1] = id
        end
    end
    return cat, acts
end

function Filters.SaveSelection(cat, acts)
    local t = charTable()
    if not t then return end
    t.search = cat and { category = cat, activities = { unpack(acts or {}) } } or nil
end

function Filters.Save()
    local t = charTable()
    if t then t.filters = Filters.Copy(Filters.state) end
end

-- Languages (server side). The game lists what can be searched
-- (C_LFGList.GetAvailableLanguageSearchFilter, a list of locale codes) and which of
-- them are always searched (GetDefaultLanguageSearchFilter, a set): those are
-- always ticked. Read at every use: nothing says the list is there at login.

function Filters.Offered()
    local out, seen = {}, {}
    local list = ns.Data.Ask("GetAvailableLanguageSearchFilter")
    if type(list) ~= "table" then return out end
    for _, code in ipairs(list) do
        code = plain(code)
        if type(code) == "string" and not seen[code] then seen[code] = true; out[#out + 1] = code end
    end
    return out
end

function Filters.Locked(offered)
    local locked = {}
    local defaults = ns.Data.Ask("GetDefaultLanguageSearchFilter")
    if type(defaults) ~= "table" then return locked end
    for _, code in ipairs(offered or Filters.Offered()) do
        if plain(defaults[code]) then locked[code] = true end
    end
    return locked
end

-- A language's name: the game's own word for it, else its English name (some clients
-- have no LFG_LIST_LANGUAGE_* word), else the code. The two Chinese and the two
-- Spanish share one LFG_LIST_LANGUAGE word, so those take the game's words that tell
-- them apart.
Filters.LANGUAGES = {
    DEDE = { "LFG_LIST_LANGUAGE_DEDE", L["German"] },
    ENUS = { "LFG_LIST_LANGUAGE_ENUS", L["English"] },
    ESES = { "ESES", L["Spanish (EU)"] },
    ESMX = { "ESMX", L["Spanish (Latin American)"] },
    FRFR = { "LFG_LIST_LANGUAGE_FRFR", L["French"] },
    ITIT = { "LFG_LIST_LANGUAGE_ITIT", L["Italian"] },
    KOKR = { "LFG_LIST_LANGUAGE_KOKR", L["Korean"] },
    PTBR = { "LFG_LIST_LANGUAGE_PTBR", L["Portuguese"] },
    RURU = { "LFG_LIST_LANGUAGE_RURU", L["Russian"] },
    ZHCN = { "LOCALE_DISPLAY_NAME_ZHCN", L["Chinese (Simplified)"] },
    ZHTW = { "LOCALE_DISPLAY_NAME_ZHTW", L["Chinese (Traditional)"] },
}

function Filters.LanguageName(code)
    if type(code) ~= "string" then return code end
    local up = string.upper(code)
    local known = Filters.LANGUAGES[up]
    local name = _G[known and known[1] or ("LFG_LIST_LANGUAGE_" .. up)]
    if type(name) == "string" and name ~= "" then return name end
    return known and known[2] or code
end

function Filters.LanguageOn(code, locked)
    return (locked or Filters.Locked())[code] == true or Filters.state.languages[code] == true
end

-- C_LFGList.Search's language argument: nil while nothing past the locked ones is
-- ticked (the server then answers in your own language, the search Daylight UI always
-- sent), else every ticked language and the locked ones.
function Filters.LanguageArg(state)
    state = state or Filters.state
    local offered = Filters.Offered()
    local locked = Filters.Locked(offered)
    local out, more = {}, false
    for _, code in ipairs(offered) do
        if locked[code] then out[code] = true
        elseif state.languages[code] == true then out[code] = true; more = true end
    end
    return more and out or nil
end

-- What counts as narrowing

local function anyTrue(t, keys)
    for _, k in ipairs(keys) do if t[k] == true then return true end end
    return false
end

local function allTrue(t, keys)
    for _, k in ipairs(keys) do if t[k] ~= true then return false end end
    return true
end

-- "Without" and "Only with": no class or every class picked narrows nothing.
function Filters.Picked(set)
    local list = {}
    for _, c in ipairs(Filters.Classes()) do if set[c] == true then list[#list + 1] = c end end
    if #list == 0 or #list == #Filters.Classes() then return {} end
    return list
end

-- The ticked playstyles narrow only when some but not all are ticked.
local function stylesNarrow(s)
    local n = 0
    for _, id in ipairs(Filters.STYLES) do if s.styles[id] then n = n + 1 end end
    return n > 0 and n < #Filters.STYLES
end

-- Each filter that narrows now, one entry each, in the panel's order.
function Filters.On(s)
    s = s or Filters.state
    local on = {}
    if anyTrue(s.need, Filters.ROLES) then on[#on + 1] = "need" end
    if anyTrue(s.has, Filters.HAS) then on[#on + 1] = "has" end
    if #Filters.Picked(s.without) > 0 then on[#on + 1] = "without" end
    if #Filters.Picked(s.with) > 0 then on[#on + 1] = "with" end
    if anyTrue(s.roles, Filters.ROLES) and not allTrue(s.roles, Filters.ROLES) then on[#on + 1] = "roles" end
    if s.levels.min > 0 or s.levels.max > 0 then on[#on + 1] = "levels" end
    if anyTrue(s.classes, Filters.Classes()) and not allTrue(s.classes, Filters.Classes()) then on[#on + 1] = "classes" end
    if stylesNarrow(s) then on[#on + 1] = "styles" end
    if Filters.LanguageArg(s) then on[#on + 1] = "languages" end
    return on
end

function Filters.Count(s) return #Filters.On(s) end

-- The rules

-- A group's places by role, or nil when none of its activities can be read.
function Filters.Slots(r)
    local described, size = false, 0
    for _, id in ipairs(r.acts or {}) do
        local a = ns.Data.Activity(plain(id))
        if a then
            described = true
            local n = plain(a.maxNumPlayers)
            if Filters.SIZED[plain(a.categoryID)] and type(n) == "number" and n > size then size = n end
        end
    end
    if not described then return nil end
    return Filters.SLOTS[size] or Filters.SLOTS[5]
end

local function groupRoles(r, s)
    if not (anyTrue(s.need, Filters.ROLES) or anyTrue(s.has, Filters.HAS)) then return true end
    local counts = r.counts
    if secret(counts) or type(counts) ~= "table" then return true end   -- never index a secret table
    local slots, read = nil, false
    for _, role in ipairs(Filters.ROLES) do
        local have = plain(counts[role])
        if type(have) == "number" then
            if s.need[role] then
                if not read then slots, read = Filters.Slots(r), true end
                if slots and have >= slots[role] then return false end
            end
            if s.has[role] and have < 1 then return false end
        end
    end
    return true
end

local function groupClasses(r, s)
    local without, with = Filters.Picked(s.without), Filters.Picked(s.with)
    if #without == 0 and #with == 0 then return true end
    local found = {}
    for _, m in ipairs(r.members or {}) do
        local c = plain(m.class)
        if type(c) == "string" then
            if s.without[c] and #without > 0 then return false end
            found[c] = true
        end
    end
    for _, c in ipairs(with) do if not found[c] then return false end end
    return true
end

-- Every role ticked (the default) narrows nothing, so a player whose roles read as
-- none is kept: the defaults hide no one.
local function soloRoles(r, s)
    if not anyTrue(s.roles, Filters.ROLES) or allTrue(s.roles, Filters.ROLES) then return true end
    local roles = r.roles
    if type(roles) ~= "table" then return true end
    for _, role in ipairs(Filters.ROLES) do
        if s.roles[role] and roles[ns.Data.ROLE_KEY[role]] == true then return true end
    end
    return false
end

local function soloClass(r, s)
    if not anyTrue(s.classes, Filters.Classes()) or allTrue(s.classes, Filters.Classes()) then return true end
    local c = plain(r.leader and r.leader.class)
    if type(c) ~= "string" then return true end
    return s.classes[c] == true
end

local function soloLevel(r, s)
    local lo, hi = s.levels.min, s.levels.max
    if lo <= 0 and hi <= 0 then return true end
    local lv = plain(r.leader and r.leader.level)
    if type(lv) ~= "number" then return true end
    if lo > 0 and lv < lo then return false end
    if hi > 0 and lv > hi then return false end
    return true
end

local function style(r, s)
    if not stylesNarrow(s) then return true end
    local id = plain(r.styleID)
    if type(id) ~= "number" or not ns.Data.PlaystyleWord(id) then return true end
    return s.styles[id] == true
end

-- Does a listing pass every filter?
function Filters.Keep(r, s)
    s = s or Filters.state
    if r.mine then return true end
    if not style(r, s) then return false end
    if r.solo then return soloRoles(r, s) and soloClass(r, s) and soloLevel(r, s) end
    return groupRoles(r, s) and groupClasses(r, s)
end

-- Changing them

-- A filter changed: saved, and the list narrows at once (no new search).
function Filters.Changed()
    Filters.Save()
    if ns.Browse and ns.Browse.page then ns.Browse.Render(nil, true) end
    if ns.Panel then ns.Panel.Paint() end
end

-- The level boxes: empty is 0. fix (Enter, or the box let go): a low end above the
-- high one is lowered to it; while typing it isn't, or "2" on the way to "20" would be
-- rewritten.
function Filters.SetLevels(lo, hi, fix)
    lo, hi = level(tonumber(lo)), level(tonumber(hi))
    if fix ~= false and lo > 0 and hi > 0 and lo > hi then lo = hi end
    Filters.state.levels = { min = lo, max = hi }
    Filters.Changed()
end

-- Languages decide what the server sends, so a change lights Refresh. Never a search
-- from the menu's click: the game doesn't count it as the player's press.
local function languagesMoved(before)
    local a, b = Filters.LanguageArg(before), Filters.LanguageArg()
    local function key(t)
        if not t then return "" end
        local out = {}
        for code in pairs(t) do out[#out + 1] = code end
        table.sort(out)
        return table.concat(out, ",")
    end
    return key(a) ~= key(b)
end
Filters.LanguagesMoved = languagesMoved

function Filters.SetLanguage(code, on)
    local before = Filters.Copy(Filters.state)
    if Filters.Locked()[code] then return end
    Filters.state.languages[code] = on == true or nil
    Filters.Changed()
    if languagesMoved(before) and ns.Browse then ns.Browse.LanguagesChanged() end
end

function Filters.SetAllLanguages(on)
    local before = Filters.Copy(Filters.state)
    local locked = Filters.Locked()
    Filters.state.languages = {}
    if on then for _, code in ipairs(Filters.Offered()) do if not locked[code] then Filters.state.languages[code] = true end end end
    Filters.Changed()
    if languagesMoved(before) and ns.Browse then ns.Browse.LanguagesChanged() end
end

-- Puts a whole set of filters in place (a saved set, Reset). Never searches: when
-- the languages differ from the last search, Refresh lights instead.
function Filters.Apply(s)
    local before = Filters.Copy(Filters.state)
    Filters.state = Filters.Clean(s)
    Filters.Changed()
    if languagesMoved(before) and ns.Browse then ns.Browse.LanguagesChanged() end
end

-- Reset: every filter back to nothing narrowing, and the whisper additions emptied.
-- The category and ticked activities stay.
function Filters.Reset()
    Filters.add = { ask = "", invite = "" }
    Filters.Apply(Filters.Defaults())
end

-- Whisper additions

-- message plus the added text: the message's trailing spaces dropped, then ". "
-- between a message ending in a letter or digit and a text starting with one (or
-- any letter past ASCII), else " ", then the text trimmed. Nothing to add, or a
-- message of only spaces, leaves the message as it is. Added after the tokens are
-- filled, so a % in it stays as typed.
function Filters.Join(message, text)
    local add = type(text) == "string" and string.match(text, "^%s*(.-)%s*$") or ""
    if add == "" or type(message) ~= "string" then return message end
    local trimmed = string.match(message, "^(.-)%s*$")
    if trimmed == "" then return message end
    local sep = (string.find(trimmed, "[A-Za-z0-9]$") and string.find(add, "^[A-Za-z0-9\128-\255]")) and ". " or " "
    return trimmed .. sep .. add
end

function Filters.SetAdd(kind, text)
    if kind ~= "ask" and kind ~= "invite" then return end
    Filters.add[kind] = type(text) == "string" and text or ""
end

-- Saved sets (account)

-- book: where they are kept and what a set is. Retail's keep the client's own filter, so
-- they have a book of their own: { key, take() (the filters now), put(filters), applied }.
Filters.BOOK = { key = "sets" }
function Filters.BOOK.take() return Filters.Copy(Filters.state) end
function Filters.BOOK.put(filters) Filters.Apply(filters) end

local function sets(book)
    local root, key = DUI.DB.Root(), (book or Filters.BOOK).key
    if type(root.lfg) ~= "table" then root.lfg = {} end
    if type(root.lfg[key]) ~= "table" then root.lfg[key] = {} end
    return root.lfg[key]
end

local function applied(book, name)
    if book then book.applied = name else Filters.applied = name end
end

-- The sets as saved, read with care: names unique (the first wins), non-empty.
function Filters.Sets(book)
    local out, seen = {}, {}
    for _, e in ipairs(sets(book)) do
        local name = type(e) == "table" and type(e.name) == "string" and e.name or nil
        if name and name ~= "" and not seen[name] and type(e.filters) == "table" then
            seen[name] = true
            out[#out + 1] = { name = name, filters = e.filters }
        end
    end
    return out
end

local function letters(s)
    local n = 0
    for _ in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do n = n + 1 end
    return n
end

-- Why a name can't be saved: "empty", "long", "full", or nil when it can. A name in
-- use overwrites that set.
function Filters.NameProblem(name, book)
    name = type(name) == "string" and string.match(name, "^%s*(.-)%s*$") or ""
    if name == "" then return "empty" end
    if letters(name) > Filters.NAME then return "long" end
    local list = Filters.Sets(book)
    for _, e in ipairs(list) do if e.name == name then return nil end end
    if #list >= Filters.SETS then return "full" end
    return nil
end

function Filters.Exists(name, book)
    for _, e in ipairs(Filters.Sets(book)) do if e.name == name then return true end end
    return false
end

-- Saves the filters as they are now under name (overwriting one of that name, which
-- moves to the end). Returns "saved", "overwritten", or nil and the problem.
function Filters.SaveSet(name, book)
    name = type(name) == "string" and string.match(name, "^%s*(.-)%s*$") or ""
    local problem = Filters.NameProblem(name, book)
    if problem then return nil, problem end
    local list = sets(book)
    local was = false
    for i = #list, 1, -1 do
        local e = list[i]
        if type(e) == "table" and e.name == name then table.remove(list, i); was = true end
    end
    list[#list + 1] = { name = name, filters = (book or Filters.BOOK).take() }
    applied(book, name)
    return was and "overwritten" or "saved"
end

function Filters.ApplySet(name, book)
    for _, e in ipairs(Filters.Sets(book)) do
        if e.name == name then
            local put = (book or Filters.BOOK).put
            put(e.filters)
            applied(book, name)
            return true
        end
    end
    return false
end

function Filters.DeleteSet(name, book)
    local list = sets(book)
    local gone = false
    for i = #list, 1, -1 do
        if type(list[i]) == "table" and list[i].name == name then table.remove(list, i); gone = true end
    end
    if (book or Filters).applied == name then applied(book, nil) end
    return gone
end

-- The words a problem shows.
function Filters.ProblemText(problem)
    if problem == "empty" then return L["Type a name for the set."] end
    if problem == "long" then return string.format(L["Use at most %d letters."], Filters.NAME) end
    if problem == "full" then return string.format(L["You can keep %d sets. Delete one to save a new one."], Filters.SETS) end
    return nil
end
