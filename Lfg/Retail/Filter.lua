-- The filters of retail's Find a group pages: the game's whole filter menu in one panel,
-- filters of Daylight UI's own (regions, room, Bloodlust, the leader), and the sets you
-- save. The client keeps its own filter and takes it to the server with each search. A
-- click never searches: it hides the groups that don't fit from the list there is.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Parts = DUI.Win.Parts
local Retail = ns.Retail
local Data, Groups, Queue = Retail.Data, Retail.Groups, Retail.Queue
local Sets = ns.Filters
local ask, plain = ns.Data.Ask, ns.Data.Plain
local HOME = LE_PARTY_CATEGORY_HOME or 1

local Filter = { W = 290, SIDE = 14, GAP = 5, PICK = 26, TILE = 27, ART = 25, TOP_RATING = 4000 }
Retail.Filter = Filter

local DIFFICULTY = { "difficultyNormal", "difficultyHeroic", "difficultyMythic", "difficultyMythicPlus" }
local STYLE = { "generalPlaystyle1", "generalPlaystyle2", "generalPlaystyle3", "generalPlaystyle4" }
local ASKS = { "needsTank", "needsHealer", "needsDamage", "needsMyClass", "hasTank", "hasHealer" }

-- The filter ------------------------------------------------------------------------

-- Daylight UI's own, this character's: { regions = { [key] = true }, room, lust, rez,
-- either, mine, timed }. No region picked is all of them.
local OWN = { "room", "lust", "rez", "either", "mine", "timed" }
function Filter.Own()
    local t = Sets.CharTable() or {}
    if type(t.own) ~= "table" then t.own = {} end
    if type(t.own.regions) ~= "table" then t.own.regions = {} end
    return t.own
end

-- Your favorites first, the rest as they were.
function Filter.Favored(list, id)
    local fav, first, rest = Sets.Favorites(), {}, {}
    for _, d in ipairs(list) do
        local to = d[id] and fav[d[id]] and first or rest
        to[#to + 1] = d
    end
    for _, d in ipairs(rest) do first[#first + 1] = d end
    return first
end

-- The dungeons to filter by: { id, name }, your favorites, then this season's.
function Filter.Dungeons()
    local F, out, seen = Enum.LFGListFilter, {}, {}
    local function add(filter)
        for _, id in ipairs(ask("GetAvailableActivityGroups", Data.DUNGEONS, filter) or {}) do
            local name = plain((ask("GetActivityGroupInfo", id)))
            if name and not seen[id] then seen[id] = true; out[#out + 1] = { id = id, name = name } end
        end
    end
    add(bit.bor(F.CurrentSeason, F.PvE))
    add(bit.bor(F.CurrentExpansion, F.NotCurrentSeason, F.PvE))
    if Data.Remix() then add(bit.bor(F.Timerunning, F.PvE)) end
    return Filter.Favored(out, "id")
end

local function none(f, keys)
    for _, k in ipairs(keys) do if f[k] then return false end end
    return true
end
local function all(f, keys)
    for _, k in ipairs(keys) do if not f[k] then return false end end
    return true
end

-- The filter as the client has it. None of a kind picked means all of it, and the panel
-- opens with them all ticked, as the game's own menu does. Once you tick something in it
-- (Filter.held) it shows what you left.
function Filter.Get()
    local f, out = ask("GetAdvancedFilter"), {}
    if type(f) ~= "table" then f = {} end
    for k, v in pairs(f) do out[k] = v end
    out.activities, out.minimumRating = {}, f.minimumRating or 0
    for i, id in ipairs(f.activities or {}) do out.activities[i] = id end
    if Filter.held then return out end
    if #out.activities == 0 then for i, d in ipairs(Filter.Dungeons()) do out.activities[i] = d.id end end
    for _, keys in ipairs({ DIFFICULTY, STYLE }) do if none(out, keys) then for _, k in ipairs(keys) do out[k] = true end end end
    return out
end

function Filter.Save(f)
    ask("SaveAdvancedFilter", f)
    Filter.held = true
    Retail.Find.Filtered()
end

function Filter.Flip(key)
    local f = Filter.Get()
    f[key] = not f[key]
    Filter.Save(f)
end
function Filter.FlipOwn(key, region)
    local own = Filter.Own()
    if region then own = own.regions end
    own[key] = not own[key] or nil
    Retail.Find.Filtered()
end

local function copyOwn(o)
    local out = { regions = {} }
    if type(o) ~= "table" then return out end
    for _, k in ipairs(OWN) do out[k] = o[k] == true or nil end
    for k, on in pairs(type(o.regions) == "table" and o.regions or {}) do if on == true then out.regions[k] = true end end
    return out
end
local function putOwn(o)
    local t = Sets.CharTable()
    if t then t.own = copyOwn(o) end
end

function Filter.Default()
    local f = { activities = {}, minimumRating = 0 }
    for _, k in ipairs(ASKS) do f[k] = false end
    for _, keys in ipairs({ DIFFICULTY, STYLE }) do for _, k in ipairs(keys) do f[k] = true end end
    for i, d in ipairs(Filter.Dungeons()) do f.activities[i] = d.id end
    return f
end

local function has(f, id)
    for _, v in ipairs(f.activities) do if v == id then return true end end
    return false
end

-- The regions you want, or nil when that is all of them.
local function wanted(own)
    local list, n = Filter.Regions(), 0
    for _, e in ipairs(list or {}) do if own.regions[e.key] then n = n + 1 end end
    return n > 0 and n < #list and own.regions or nil
end

-- How many things narrow the list, for the button.
function Filter.Count(f)
    local own = Filter.Own()
    local n = (f.minimumRating > 0 and 1 or 0) + (wanted(own) and 1 or 0)
    for _, k in ipairs(OWN) do if own[k] then n = n + 1 end end
    for _, k in ipairs(ASKS) do if f[k] then n = n + 1 end end
    for _, keys in ipairs({ DIFFICULTY, STYLE }) do if not all(f, keys) and not none(f, keys) then n = n + 1 end end
    if #f.activities == 0 then return n end
    for _, d in ipairs(Filter.Dungeons()) do if not has(f, d.id) then return n + 1 end end
    return n
end

-- Where a leader plays ----------------------------------------------------------------

-- The client only says the realm. In the Americas that gives the part of the world, in
-- Europe the language; a realm not named here belongs to rest.
local PLACES = {
    US = { rest = "NA", order = { "NA", "OCE", "BR", "LAT" },
        OCE = "Aman'Thul,Barthilas,Caelestrasz,Dath'Remar,Dreadmaul,Frostmourne,Gundrak,Jubei'Thos,Khaz'goroth,Nagrand,Saurfang,Thaurissan",
        BR = "Azralon,Gallywix,Goldrinn,Nemesis,Tol Barad",
        LAT = "Drakkari,Quel'Thalas,Ragnaros" },
    EU = { rest = "EN", order = { "EN", "DE", "FR", "ES", "IT", "PT", "RU" }, language = true,
        DE = "Aegwynn,Alexstrasza,Alleria,Aman'Thul,Ambossar,Anetheron,Antonidas,Anub'arak,Area 52,Arthas,Arygos,Azshara,Baelgun,Blackhand,"
            .. "Blackmoore,Blackrock,Blutkessel,Dalvengyr,Das Konsortium,Das Syndikat,Der abyssische Rat,Der Mithrilorden,Der Rat von Dalaran,"
            .. "Destromath,Dethecus,Die Aldor,Die Arguswacht,Die ewige Wacht,Die Nachtwache,Die Silberne Hand,Die Todeskrallen,Dun Morogh,"
            .. "Durotan,Echsenkessel,Eredar,Festung der Stürme,Forscherliga,Frostmourne,Frostwolf,Garrosh,Gilneas,Gorgonnash,Gul'dan,Kargath,"
            .. "Kel'Thuzad,Khaz'goroth,Kil'jaeden,Krag'jin,Kult der Verdammten,Lordaeron,Lothar,Madmortem,Mal'Ganis,Malfurion,Malorne,Malygos,"
            .. "Mannoroth,Mug'thol,Nathrezim,Nazjatar,Nefarian,Nera'thor,Nethersturm,Norgannon,Nozdormu,Onyxia,Perenolde,Proudmoore,Rajaxx,"
            .. "Rexxar,Sen'jin,Shattrath,Taerar,Teldrassil,Terrordar,Theradras,Thrall,Tichondrius,Tirion,Todeswache,Ulduar,Un'Goro,Vek'lor,"
            .. "Wrathbringer,Ysera,Zirkel des Cenarius,Zuluhed",
        FR = "Arak-arahm,Arathi,Archimonde,Chants éternels,Cho'gall,Confrérie du Thorium,Conseil des Ombres,Culte de la Rive noire,Dalaran,"
            .. "Drek'Thar,Eitrigg,Eldre'Thalas,Elune,Garona,Hyjal,Illidan,Kael'thas,Khaz Modan,Kirin Tor,Krasus,La Croisade écarlate,"
            .. "Les Clairvoyants,Les Sentinelles,Marécage de Zangar,Medivh,Naxxramas,Ner'zhul,Rashgarroth,Sargeras,Sinstralis,Suramar,"
            .. "Temple noir,Throk'Feroth,Uldaman,Varimathras,Vol'jin,Ysondre",
        ES = "C'Thun,Colinas Pardas,Dun Modr,Exodar,Los Errantes,Minahonda,Sanguino,Shen'dralar,Tyrande,Uldum,Zul'jin",
        IT = "Nemesis,Pozzo dell'Eternità",
        PT = "Aggra (Português)" },
}
local WORDS = { NA = function() return L["North America"] end, OCE = function() return L["Oceania"] end, BR = function() return L["Brazil"] end,
    LAT = function() return L["Latin America"] end }
local CODES = { EN = "enUS", DE = "deDE", FR = "frFR", ES = "esES", IT = "itIT", PT = "ptPT", RU = "ruRU" }

-- "Kel'Thuzad", "KelThuzad" and "kel thuzad" are one realm. Only plain letters go through
-- string.lower: it can spoil the bytes of others.
local function fold(realm)
    realm = realm:gsub("\226\128\153", ""):gsub("[ '%-%(%)]", ""):gsub("[A-Z]", string.lower)
    return (realm:gsub("\195([\128-\158])", function(c) return "\195" .. string.char(c:byte() + 32) end))
end
local function places() return type(GetCurrentRegionName) == "function" and PLACES[GetCurrentRegionName()] or nil end

-- The regions to pick from: { key, name } each, or nil where there is no choice.
-- list.language: they are languages.
function Filter.Regions()
    local p = places()
    if not p then return nil end
    if not p.list then
        p.list, p.of = { language = p.language }, {}
        for i, key in ipairs(p.order) do
            p.list[i] = { key = key, name = WORDS[key] and WORDS[key]() or Sets.LanguageName(CODES[key]) }
            for realm in string.gmatch(p[key] or "", "[^,]+") do p.of[fold(realm)] = key end
        end
    end
    return p.list
end

-- The region of a group's leader, or nil when the client doesn't say who leads.
function Filter.Region(g)
    local name = g.leaderName
    if not (name and Filter.Regions()) then return nil end
    local p = places()
    local realm = string.match(name, "%-(.+)$") or type(GetNormalizedRealmName) == "function" and plain(GetNormalizedRealmName())
    if not realm then return nil end
    if p.language and realm:find("[\208\209]") then return "RU" end
    return p.of[fold(realm)] or p.rest
end

-- Room for you --------------------------------------------------------------------------

local ROLES = { "TANK", "HEALER", "DAMAGER" }
local NEEDS = { TANK = "needsTank", HEALER = "needsHealer", DAMAGER = "needsDamage" }

-- The places you need: { size, [role] = how many }, or any = the roles you would take
-- one of when you look for a group alone.
local function needed()
    if Data.Grouped() then
        local n = { size = GetNumGroupMembers(HOME) }
        for i = 0, math.min(n.size, 5) - 1 do
            local role = plain(UnitGroupRolesAssigned(i == 0 and "player" or "party" .. i))
            if NEEDS[role] then n[role] = (n[role] or 0) + 1 end
        end
        return n
    end
    local can, on, any = { ask("GetAvailableRoles") }, type(GetLFGRoles) == "function" and { GetLFGRoles() } or {}, {}
    for i, role in ipairs(ROLES) do if can[i] and plain(on[i + 1]) then any[#any + 1] = role end end
    if #any == 0 then any[1] = Groups.MyRole() end
    return { size = 1, any = any }
end

local function room(c)
    local need, left = needed(), 0
    local open = false
    for _, role in ipairs(ROLES) do
        local n = c[role .. "_REMAINING"]
        if n == nil then return true end
        left = left + n
        if n < (need[role] or 0) then return false end
        for _, r in ipairs(need.any or {}) do open = open or r == role and n > 0 end
    end
    return left >= need.size and (open or not need.any or #need.any == 0)
end

local LUST = { "SHAMAN", "MAGE", "HUNTER", "EVOKER" }
local REZ = { "DRUID", "DEATHKNIGHT", "WARLOCK", "PALADIN" }
local function hasOne(c, classes)
    for _, class in ipairs(classes) do if (c[class] or 0) > 0 then return true end end
    return false
end
local function myScore() return plain(C_ChallengeMode.GetOverallDungeonScore()) or 0 end

-- The leader ran this dungeon in time. The key's own level is only in the group's name.
local function timed(g)
    if not g.info.isMythicPlusActivity then return true end
    local run = type(g.leaderDungeonScoreInfo) == "table" and g.leaderDungeonScoreInfo[1]
    return type(run) == "table" and plain(run.finishedSuccess) == true and (plain(run.bestRunLevel) or 0) > 0
end

local function fitsOwn(g)
    local own, c = Filter.Own(), g.counts
    local want = wanted(own)
    local region = want and Filter.Region(g)
    if region and not want[region] then return false end
    if own.room and not room(c) or own.lust and not hasOne(c, LUST) or own.rez and not hasOne(c, REZ) then return false end
    if own.either and c.TANK == 0 and c.HEALER == 0 then return false end
    return not (own.mine and (g.leaderOverallDungeonScore or 0) < myScore() or own.timed and not timed(g))
end

-- The filter a search takes to the server. Room and your rating go along only here: saved,
-- they would still ask for the old spec or rating later.
function Filter.ForSearch()
    local f, own = ask("GetAdvancedFilter"), Filter.Own()
    if type(f) ~= "table" then return f end
    if own.mine then f.minimumRating = math.max(f.minimumRating or 0, myScore()) end
    if own.room then
        local need = needed()
        if need.any and #need.any == 1 then need[need.any[1]] = 1 end
        for role, key in pairs(NEEDS) do if need[role] then f[key] = true end end
    end
    return f
end

-- Does a group on the list fit? (The game's EntryStillSatisfiesFilters, then Daylight
-- UI's own.) What can't be read lets it through.
function Filter.Fits(f, g)
    local c, info = g.counts, g.info
    if not info or c.TANK == nil then return true end
    if f.needsTank and c.TANK ~= 0 or f.needsHealer and c.HEALER ~= 0 or f.needsDamage and c.DAMAGER >= 3 then return false end
    if f.needsMyClass and (c[select(2, UnitClass("player"))] or 0) > 0 then return false end
    if f.hasTank and c.TANK == 0 or f.hasHealer and c.HEALER == 0 then return false end
    if f.minimumRating > (g.leaderOverallDungeonScore or 0) then return false end
    if #f.activities > 0 and not has(f, info.groupFinderActivityGroupID) then return false end
    if not none(f, DIFFICULTY) and (info.isNormalActivity and not f.difficultyNormal or info.isHeroicActivity and not f.difficultyHeroic
        or info.isMythicActivity and not f.difficultyMythic or info.isMythicPlusActivity and not f.difficultyMythicPlus) then return false end
    local style = g.generalPlaystyle
    if not none(f, STYLE) and style and style >= 1 and style <= 4 and not f["generalPlaystyle" .. style] then return false end
    return fitsOwn(g)
end

-- Languages ---------------------------------------------------------------------------

-- { code, name, on, locked } for each language to search in, or nil where there is no
-- choice (the Americas, or only your own).
function Filter.Languages()
    if type(GetCurrentRegionName) == "function" and GetCurrentRegionName() == "US" then return nil end
    local offered, own, on = ask("GetAvailableLanguageSearchFilter"), ask("GetDefaultLanguageSearchFilter") or {}, ask("GetLanguageSearchFilter") or {}
    local out, choice = {}, false
    for i, code in ipairs(offered or {}) do
        out[i] = { code = code, name = Sets.LanguageName(code), on = on[code] == true or own[code] == true, locked = own[code] == true }
        choice = choice or not out[i].locked
    end
    return choice and out or nil
end

local function setLanguage(e)
    local on = ask("GetLanguageSearchFilter") or {}
    on[e.code] = not e.on
    ask("SaveLanguageSearchFilter", on)
    Retail.Find.Filtered()
end

function Filter.HasMenu(view)
    return view ~= nil and view.category == Data.DUNGEONS and Groups.Yes("GameRulesUtil", "IsPlayerAtEffectiveMaxLevel")
end
-- Whether the panel holds anything on this page.
function Filter.Any(view) return Filter.HasMenu(view) or Filter.Languages() ~= nil end

-- Saved sets ------------------------------------------------------------------------------

local BOOK = { key = "keys" }
Filter.BOOK = BOOK
function BOOK.take()
    local f = Filter.Get()
    f.own = copyOwn(Filter.Own())
    return f
end
-- A set saved in another season can name dungeons that are gone.
function BOOK.put(saved)
    local f, open = Filter.Default(), {}
    for _, d in ipairs(Filter.Dungeons()) do open[d.id] = true end
    for k, v in pairs(f) do if type(saved[k]) == type(v) and k ~= "activities" then f[k] = saved[k] end end
    local picked = {}
    for _, id in ipairs(type(saved.activities) == "table" and saved.activities or {}) do if open[id] then picked[#picked + 1] = id end end
    if #picked > 0 then f.activities = picked end
    putOwn(saved.own)
    Filter.Save(f)
end

-- The game's own reset searches again at once; the languages stay.
function Filter.Reset()
    putOwn(nil)
    Filter.Save(Filter.Default())
    Retail.Find.Search()
end

local function same(a, b)
    if type(b.activities) ~= "table" or #a.activities ~= #b.activities then return false end
    for _, id in ipairs(b.activities) do if not has(a, id) then return false end end
    if a.minimumRating ~= b.minimumRating then return false end
    for _, keys in ipairs({ ASKS, DIFFICULTY, STYLE }) do for _, k in ipairs(keys) do if (a[k] == true) ~= (b[k] == true) then return false end end end
    local x, y = Filter.Own(), copyOwn(b.own)
    for _, k in ipairs(OWN) do if (x[k] == true) ~= (y[k] == true) then return false end end
    for _, e in ipairs(Filter.Regions() or {}) do if (x.regions[e.key] == true) ~= (y.regions[e.key] == true) then return false end end
    return true
end

-- The panel ----------------------------------------------------------------------------------

-- Out of the rating box: another click in the panel ends the typing.
function Filter.Leave() if Filter.rating then Filter.rating:ClearFocus() end end

local function makeCheck(parent)
    local b = CreateFrame("Button", nil, parent)
    b.tick = W.Tick(b)
    b.tick:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.text = Style.Text(b, Style.SIZE.body, "LEFT")
    b.text:SetPoint("LEFT", b.tick, "RIGHT", 8, 0)
    b.text:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.text:SetWordWrap(false)
    b:SetMotionScriptsWhileDisabled(true)
    b:SetScript("OnClick", function() DUI.Sound.Play("toggle"); Filter.Leave(); b.act() end)
    b:SetScript("OnEnter", function() Style.InkText(b.text, b:IsEnabled() and "pop" or "OFF") end)
    b:SetScript("OnLeave", function() b.Rest() end)
    function b.Rest() Style.InkText(b.text, b:IsEnabled() and (b.tick.on and "VALUE" or "TEXT") or "OFF") end
    return b
end
local function fillCheck(b, e)
    b:SetShown(e ~= nil)
    if not e then return end
    b.tick.SetOn(e.on, b.of ~= e.name)
    b.of, b.act = e.name, e.act
    b.text:SetText(e.name)
    b:SetEnabled(e.act ~= nil)
    if not b:IsMouseOver() then b.Rest() end
end
local function makePair(parent)
    local p = CreateFrame("Frame", nil, parent)
    for i = 1, 2 do
        p[i] = makeCheck(p)
        p[i]:SetHeight(24)
        p[i]:SetWidth((Filter.W - 2 * Filter.SIDE) / 2 - 4)
        p[i]:SetPoint("LEFT", p, "LEFT", (i - 1) * (Filter.W - 2 * Filter.SIDE) / 2, 0)
    end
    return p
end
-- Ticks, two to a row.
local function checks(body, list)
    for i = 1, #list, 2 do
        local p = body:Piece("pair", makePair, 24, i == 1 and 4 or 1, "pair:" .. list[i].name)
        fillCheck(p[1], list[i])
        fillCheck(p[2], list[i + 1])
    end
end

local function makeSets(parent)
    local p = CreateFrame("Frame", nil, parent)
    p.buttons = {}
    return p
end
local function setButton(p, i)
    local b = p.buttons[i]
    if b then return b end
    b = W.Button(p, "", 24)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(_, button) Filter.Leave(); b.act(button) end)
    b:HookScript("OnEnter", function()
        if not (b.set and GameTooltip) then return end
        GameTooltip:SetOwner(b, "ANCHOR_TOP")
        Tips.Clear()
        Tips.Title((b.set:gsub("|", "||")))
        Tips.Hint(L["Right-click: delete this set"])
        Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end)
    p.buttons[i] = b
    return b
end

local function drawSets(body, f, refill)
    local list, wide = Sets.Sets(BOOK), Filter.W - 2 * Filter.SIDE
    local p = body:Piece("sets", makeSets, 24, 8, "sets")
    local x, y, n = 0, 0, 0
    local function put(text, lit, set, act)
        n = n + 1
        local b = setButton(p, n)
        b.set, b.act = set, act
        b.text:SetText(text)
        local w = b.text:GetStringWidth()
        w = math.min(wide, math.ceil(type(w) == "number" and w or 60) + 20)
        if x > 0 and x + w > wide then x, y = 0, y + 30 end
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", p, "TOPLEFT", x, -y)
        b.SetActive(lit)
        b:Show()
        x = x + w + 8
    end
    for _, e in ipairs(list) do
        put((e.name:gsub("|", "||")), same(f, e.filters), e.name, function(button)
            if button ~= "RightButton" then return Sets.ApplySet(e.name, BOOK) end
            W.OpenMenu(p.buttons[1], { "delete" }, { delete = DELETE or L["Delete"] }, nil, function()
                Sets.DeleteSet(e.name, BOOK)
                refill()
            end, 120, { atCursor = true, confirm = { delete = true } })
        end)
    end
    put(L["+ Save"], false, nil, function() ns.Panel.AskName("", nil, BOOK, refill) end)
    for i = n + 1, #p.buttons do p.buttons[i]:Hide() end
    body:Grow(p, y + 24)
end

-- Buttons side by side, lit while they filter: { key, name, on, act, tip }.
local function tipOn(b, title, text, hint)
    if not GameTooltip then return end
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    Tips.Clear()
    Tips.Title(title)
    if text then Tips.Text(text) end
    if hint then Tips.Hint(hint) end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end
local function tipOff(b) if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end

local function makePicks(parent)
    local p = CreateFrame("Frame", nil, parent)
    p.picks = {}
    return p
end
local function place(p, b, i, cols, w, h)
    b:SetSize(w, h)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) % cols * (w + Filter.GAP), -math.floor((i - 1) / cols) * (h + Filter.GAP))
end
local function wide(cols) return (Filter.W - 2 * Filter.SIDE - (cols - 1) * Filter.GAP) / cols end
local function pickRow(body, list, cols, gap)
    local rows = math.ceil(#list / cols)
    local p = body:Piece("picks", makePicks, rows * (Filter.PICK + Filter.GAP) - Filter.GAP, gap or Filter.GAP, "picks:" .. list[1].key)
    for i, e in ipairs(list) do
        local b = p.picks[i]
        if not b then
            b = W.Button(p, "", Filter.PICK)
            b.text:SetWordWrap(false)
            b:SetScript("OnClick", function() Filter.Leave(); b.act() end)
            b:HookScript("OnEnter", function() if b.tip then tipOn(b, b.tip[1], b.tip[2]) end end)
            b:HookScript("OnLeave", function() tipOff(b) end)
            p.picks[i] = b
        end
        place(p, b, i, cols, wide(cols), Filter.PICK)
        b.key, b.act, b.tip = e.key, e.act, e.tip
        b.text:SetText(e.name)
        b.SetActive(e.on == true)
        W.ButtonInk(b, e.on and Style.INK.VALUE or Style.INK.LABEL)
        b:Show()
    end
    for i = #list + 1, #p.picks do p.picks[i]:Hide() end
end

-- A dungeon's name as far as it fits: all of it, else its longest whole words. A small
-- word ("of") never starts or ends what is left.
local function nameIn(fs, name, room)
    local function fits(text)
        fs:SetText(text)
        local w = fs:GetStringWidth()
        return type(w) ~= "number" or w <= room
    end
    if fits(name) then return end
    local words, best = {}, nil
    for word in string.gmatch(name, "%S+") do words[#words + 1] = word end
    for i = 1, #words do
        for j = i, #words do
            local part = table.concat(words, " ", i, j)
            if not words[i]:find("^%l") and not words[j]:find("^%l") and (not best or #part > #best) and fits(part) then best = part end
        end
    end
    fs:SetText(best or name)
end

local function makeArt(parent)
    local p = CreateFrame("Frame", nil, parent)
    p.pics = {}
    return p
end
local function pic(p, i)
    local b = p.pics[i]
    if b then return b end
    b = W.Button(p, "", Filter.TILE)
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetSize(Filter.ART, Filter.ART)
    b.art:SetPoint("LEFT", b, "LEFT", 1, 0)
    b.star = W.Icon(b, "ui-star.png", 12)
    b.star:SetDrawLayer("OVERLAY", 7)
    b.star:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.best = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.best:SetPoint("RIGHT", b, "RIGHT", -7, 0)
    b.text:ClearAllPoints()
    b.text:SetPoint("LEFT", b.art, "RIGHT", 7, 0)
    b.text:SetWordWrap(false)
    b.text:SetJustifyH("LEFT")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(_, button)
        Filter.Leave()
        if button == "RightButton" then
            Sets.SetFavorite(b.id, not Sets.Favorites()[b.id])
            tipOff(b)
            return p.refill()
        end
        b.act()
    end)
    b:HookScript("OnEnter", function()
        W.EaseAlpha(b.art, 1)
        tipOn(b, b.name, b.level and string.format(L["Your best key: +%d"], b.level),
            Sets.Favorites()[b.id] and L["Right-click: no longer a favorite"] or L["Right-click: favorite, first in every list"])
    end)
    b:HookScript("OnLeave", function()
        W.EaseAlpha(b.art, b.on and 1 or 0.45)
        tipOff(b)
    end)
    p.pics[i] = b
    return b
end

local function drawDungeons(body, f, refill)
    local list = Filter.Dungeons()
    if #list == 0 then return end
    local on = 0
    for _, d in ipairs(list) do if has(f, d.id) then on = on + 1 end end
    local every = on == #list
    local function flip()
        Filter.Leave()
        f.activities = {}
        if not every then for i, d in ipairs(list) do f.activities[i] = d.id end end
        Filter.Save(f)
    end
    body:Section((DUNGEONS or L["Dungeons"]) .. "  " .. on .. " / " .. #list,
        { value = L["your best key"], action = { text = every and L["None@@clear all"] or ALL or L["All"], onClick = flip } })
    local w = wide(2)
    local p = body:Piece("art", makeArt, math.ceil(#list / 2) * (Filter.TILE + Filter.GAP) - Filter.GAP, 7, "art")
    p.refill = refill
    for i, d in ipairs(list) do
        local b = pic(p, i)
        place(p, b, i, 2, w, Filter.TILE)
        b.id, b.name, b.on, b.level = d.id, d.name, has(f, d.id), Retail.Find.BestKey(d.id)
        b.star:SetShown(Sets.Favorites()[d.id] == true)
        W.TintAccent(b.star)
        Retail.Picture(b.art, d.id)
        b.art:SetDesaturated(not b.on)
        if not b:IsMouseOver() then W.EaseAlpha(b.art, b.on and 1 or 0.45) end
        b.best:SetText(b.level and "+" .. b.level or "")
        Style.InkText(b.best, b.on and "pop" or "OFF")
        nameIn(b.text, d.name, w - Filter.ART - 8 - 7 - (b.level and 28 or 0))
        b.SetActive(b.on)
        W.ButtonInk(b, b.on and Style.INK.VALUE or Style.INK.OFF)
        b.act = function()
            local keep = {}
            for _, o in ipairs(list) do if (o.id == d.id) ~= has(f, o.id) then keep[#keep + 1] = o.id end end
            f.activities = keep
            Filter.Save(f)
        end
        b:Show()
    end
    for i = #list + 1, #p.pics do p.pics[i]:Hide() end
end

local function makeRating(parent)
    local p = CreateFrame("Frame", nil, parent)
    local function set(v)
        local f = Filter.Get()
        f.minimumRating = v
        Filter.Save(f)
    end
    p.slider = W.Slider(p, { min = 0, max = Filter.TOP_RATING, step = 50, free = true, width = Filter.W - 2 * Filter.SIDE,
        get = function() return Filter.Get().minimumRating end, set = set,
        preview = function() return true end })   -- the list waits for the knob to be let go
    p.slider:SetPoint("LEFT", p, "LEFT", 0, 0)
    Filter.rating = p.slider.box
    return p
end

-- Two menus of ticks: the difficulties and the playstyles.
local function makeMenus(parent)
    local p = CreateFrame("Frame", nil, parent)
    p.menus = {}
    for i = 1, 2 do
        local b = W.MenuButton(p, "", Filter.PICK)
        b.text:SetPoint("RIGHT", b.chevron, "LEFT", -4, 0)
        b.text:SetWordWrap(false)
        b:SetScript("OnClick", function()
            Filter.Leave()
            local words = {}
            for j, key in ipairs(b.keys) do words[key] = b.words[j] end
            W.OpenMenu(b, b.keys, words, nil, Filter.Flip, b:GetWidth(), { keepOpen = true, checked = function(key) return Filter.Get()[key] == true end })
        end)
        p.menus[i] = b
    end
    return p
end
local function fillMenu(p, i, f, keys, words, any, some)
    local b, on = p.menus[i], {}
    b.keys, b.words = keys, words
    for j, key in ipairs(keys) do if f[key] then on[#on + 1] = words[j] end end
    b.SetLabel((#on == 0 or #on == #keys) and any or #on == 1 and on[1] or string.format(some, #on))
    place(p, b, i, 2, wide(2), Filter.PICK)
end

local function classMark()
    local file, l, r, t, b = Style.ClassIcon(select(2, UnitClass("player")), "player")
    if not file then return (UnitClass("player")) or "" end
    return string.format("|T%s:16:16:0:0:128:128:%d:%d:%d:%d|t", file, (l or 0) * 128, (r or 1) * 128, (t or 0) * 128, (b or 1) * 128)
end

local function drawMenu(body, f, refill)
    local own = Filter.Own()
    local function game(key, name, title, text) return { key = key, name = name, on = f[key] == true, act = function() Filter.Flip(key) end, tip = title and { title, text } } end
    local function ours(key, name, title, text) return { key = key, name = name, on = own[key] == true, act = function() Filter.FlipOwn(key) end, tip = title and { title, text } } end
    local tankMark, healMark, hitMark = W.RoleText("TANK", 14), W.RoleText("HEALER", 14), W.RoleText("DAMAGER", 14)
    drawSets(body, f, refill)

    local regions = Filter.Regions()
    if regions then
        body:Section(regions.language and L["Realm language"] or L["Region"])
        local list = {}
        for i, e in ipairs(regions) do
            list[i] = { key = e.key, name = e.key, on = own.regions[e.key] == true, act = function() Filter.FlipOwn(e.key, true) end,
                tip = { e.name, L["Groups whose leader plays on a realm there."] } }
        end
        pickRow(body, list, 4, 7)
    end

    drawDungeons(body, f, refill)

    body:Section(GROUP or L["Group"])
    pickRow(body, {
        ours("room", Data.Grouped() and L["Room for us"] or L["Room for me"], L["Room"], L["A free place for your role, or for everyone in your party."]),
        game("needsMyClass", string.format(L["No other %s"], classMark()), string.format(L["No %s yet"], (UnitClass("player")))) }, 2, 7)
    pickRow(body, {
        ours("lust", L["Bloodlust"], L["Bloodlust"], L["Someone who can cast Bloodlust or a spell like it: a shaman, mage, hunter or evoker."]),
        ours("rez", L["Battle rez"], L["Battle rez"], L["Someone who can bring back the dead in a fight: a druid, death knight, warlock or paladin."]) }, 2)
    local tank, healer, damage = ask("GetAvailableRoles")
    local list = {}
    if tank then list[1] = game("needsTank", string.format(L["Needs %s"], tankMark)) end
    if healer then list[#list + 1] = game("needsHealer", string.format(L["Needs %s"], healMark)) end
    if damage then list[#list + 1] = game("needsDamage", string.format(L["Needs %s"], hitMark)) end
    if #list > 0 then pickRow(body, list, #list) end
    pickRow(body, { game("hasTank", string.format(L["Has %s"], tankMark)), game("hasHealer", string.format(L["Has %s"], healMark)),
        ours("either", string.format(L["%s or %s"], tankMark, healMark)) }, 3)

    body:Section(LEADER or L["Leader"], { value = L["rating at least"] })
    local p = body:Piece("rating", makeRating, 22, 7, "rating")
    p.slider.Refresh()
    pickRow(body, {
        ours("mine", L["My rating +"], L["Rated like you or better"], string.format(L["Your rating: %d"], myScore())),
        ours("timed", L["Timed it"], L["Timed this dungeon"], L["The leader finished this dungeon in time this season, at any key level."]) }, 2)

    p = body:Piece("menus", makeMenus, Filter.PICK, 12, "menus")
    fillMenu(p, 1, f, DIFFICULTY, { PLAYER_DIFFICULTY1 or L["Normal"], PLAYER_DIFFICULTY2 or L["Heroic"], PLAYER_DIFFICULTY6 or L["Mythic"],
        PLAYER_DIFFICULTY_MYTHIC_PLUS or L["Mythic+"] }, L["Any difficulty"], L["%d difficulties"])
    local styles = {}
    for i in ipairs(STYLE) do styles[i] = ns.Data.PlaystyleWord(i) end
    fillMenu(p, 2, f, STYLE, styles, L["Any playstyle"], L["%d playstyles"])
end

local function drawLanguages(panel, body, list, refill)
    local on = {}
    for _, e in ipairs(list) do if e.on then on[#on + 1] = e.name end end
    local label = LANGUAGES_LABEL or L["Languages"]
    body:Section(panel.spoken and label or label .. "  " .. table.concat(on, ", "), {
        action = { text = panel.spoken and L["Less"] or L["Change"], onClick = function() panel.spoken = not panel.spoken; refill() end } })
    if not panel.spoken then return end
    local rows = {}
    for i, e in ipairs(list) do rows[i] = { name = e.name, on = e.on, act = not e.locked and function() setLanguage(e) end or nil } end
    checks(body, rows)
end

-- The panel at the page's right. Returns it: Fill(view).
function Filter.New(page)
    local panel = CreateFrame("Frame", nil, page)
    local inset = DUI.Win.RAIL_INSET
    panel:SetWidth(Filter.W)
    panel:SetPoint("TOPRIGHT", page, "TOPRIGHT", -inset, 0)
    panel:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -inset, inset)
    panel.shade = panel:CreateTexture(nil, "BACKGROUND")
    panel.shade:SetTexture(Parts.WHITE)
    panel.shade:SetAllPoints(panel)
    DUI.Palette.Paint(panel.shade, "SetVertexColor", DUI.Win.RAIL_SHADE, DUI.Win.RAIL_SHADE[4] or 1)
    panel.rule = Parts.Rule(panel, true)
    panel.rule:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    panel.rule:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
    panel.title = Style.Text(panel, Style.SIZE.head, "LEFT")
    panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", Filter.SIDE, -13)
    panel.title:SetText(FILTERS or L["Filters"])
    Style.InkText(panel.title, "VALUE")
    panel.reset = W.Link(panel)
    panel.reset.SetLabel(RESET or L["Reset"])
    panel.reset:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -Filter.SIDE, -11)
    panel.reset:SetScript("OnClick", function() Filter.Leave(); Filter.Reset() end)
    panel.holder = CreateFrame("Frame", nil, panel)
    panel.holder:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -40)
    panel.holder:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
    panel.body = Parts.Stack(panel.holder, { top = 0, bottom = 10, side = Filter.SIDE })
    panel.body.wide = Filter.W - 2 * Filter.SIDE
    panel:EnableMouse(true)

    function panel.Fill(view)
        local body = panel.body
        -- Drawing again would take the keyboard away from the rating being typed.
        for _, p in ipairs(body.pieces) do if p.slider and p.slider.box:HasFocus() then return end end
        local at, menu = body:Scrolled(), Filter.HasMenu(view)
        local languages = Filter.Languages()
        panel.reset:SetShown(menu)
        body:Begin()
        if menu then drawMenu(body, Filter.Get(), function() panel.Fill(view) end) end
        if languages then drawLanguages(panel, body, languages, function() panel.Fill(view) end) end
        body:End()
        body:ScrollTo(at)
    end
    panel:Hide()
    return panel
end
