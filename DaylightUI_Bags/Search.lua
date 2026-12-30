-- Bag search. Terms are joined with & (all) and | (any); ; works as | too, so a
-- custom group can list several words ("ore; bar; stone"). Each term is a name,
-- a keyword or a comparison.
--
--   * a plain word that is a keyword finds those items plus names containing
--     it; any other word searches names (equipment set names too)
--   * "#word" is the keyword only (an unknown keyword matches nothing)
--   * "!term" is everything the term doesn't match
--   * item types come from class and subclass (GetItemInfoInstant, no loading
--     needed); quality and bound state come from the bag
--   * "q>rare", "q>=uncommon", "q<epic", "q=3" compare quality;
--     "ilvl>20", "ilvl<=10", "ilvl20-30" compare item level (gear only)
--   * "boe & !q<rare | potion": & binds tighter than |
--
-- Replaces the game's name search. Each slot's result goes to the button's own
-- SetMatchesSearch so the game's dimming shows.

local _, ns = ...
local L = DaylightUI.L

local Search = {}
ns.Search = Search

-- The game's item classes (also used for the bag's groups, Categories.lua),
-- plus the consumable subclasses that matter here.
Search.CLASS = { consumable = 0, container = 1, weapon = 2, armor = 4, reagent = 5, projectile = 6, tradegoods = 7,
                 recipe = 9, quiver = 11, quest = 12, key = 13, misc = 15 }
Search.FOOD = { [5] = true }                           -- Food & Drink
-- Miscellaneous items with the subclass Reagent: the class reagents a spell
-- uses up (Fish Oil, runes, powders, candles). Only the Ankh is class 5.
Search.MISC_REAGENT = 1
Search.POTION = { [1] = true, [2] = true, [3] = true }  -- potions, elixirs, flasks
Search.QUALITY = { poor = 0, common = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5 }

local C = Search.CLASS
Search.BIND_QUEST = Enum and Enum.ItemBind and Enum.ItemBind.Quest or 4

function Search.ClassReagent(f)
    return f.classID == C.reagent or (f.classID == C.misc and f.subClassID == Search.MISC_REAGENT)
end

-- Keywords: facts -> true when the item matches.
Search.KEYWORDS = {
    gear = function(f) return f.classID == C.weapon or f.classID == C.armor end,
    weapon = function(f) return f.classID == C.weapon end,
    armor = function(f) return f.classID == C.armor end,
    consumable = function(f) return f.classID == C.consumable end,
    food = function(f) return f.classID == C.consumable and Search.FOOD[f.subClassID] == true end,
    potion = function(f) return f.classID == C.consumable and Search.POTION[f.subClassID] == true end,
    reagent = function(f) return Search.ClassReagent(f) or f.classID == C.tradegoods or f.craftingReagent == true end,
    tradegoods = function(f) return f.classID == C.tradegoods end,
    recipe = function(f) return f.classID == C.recipe end,
    key = function(f) return f.classID == C.key end,
    container = function(f) return f.classID == C.container end,
    -- A quest item can be any class (Kravel's Crate is a consumable). Its "Quest
    -- Item" binding never changes, while the slot's quest info can read false.
    quest = function(f) return f.classID == C.quest or f.questItem == true or f.bindType == Search.BIND_QUEST end,
    junk = function(f) return f.quality == 0 end,
    -- BoE / BoU while not yet bound (bind type from GetItemInfo).
    boe = function(f) return f.bindType == 2 and f.bound ~= true end,
    bou = function(f) return f.bindType == 3 and f.bound ~= true end,
    soulbound = function(f) return f.bound == true end,
    set = function(f) return f.inSet == true end,
    locked = function(f) return f.locked == true end,
    -- A quest item no quest still needs (QuestNeed.lua).
    done = function(f) return f.questDone == true end,
    -- Clams, lockboxes, bags of loot: anything the game opens with a right-click.
    open = function(f) return f.openable == true end,
}
local K = Search.KEYWORDS
K.drink, K.armour, K.bag, K.trade, K.bound, K.sets = K.food, K.armor, K.container, K.tradegoods, K.soulbound, K.set
for name, q in pairs(Search.QUALITY) do
    K[name] = function(f) return f.quality == q end
end
do
    local open = string.lower(L["open"])
    if open ~= "open" and not K[open] then K[open] = K.open end
    local done = string.lower(L["done"])
    if done ~= "done" and not K[done] then K[done] = K.done end
end

-- The game's own names for item types and equip slots work as keywords too,
-- in the player's language, the way Baganator's search has them: every item
-- class, these subclasses of trade goods, armor, weapons, recipes and
-- consumables, and each equip slot. A name loses its & and brackets, so
-- "Metal & Stone" is "metal stone". Daylight UI's own keywords win a clash.
Search.SUBCLASSES = {
    [7] = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 16, 18 },
    [4] = { 1, 2, 3, 4, 6, 7, 8, 9, 10, 11 },
    [2] = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20 },
    [9] = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 },
    [0] = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 },
    [15] = { 2, 5 },   -- companion pets, mounts
}
Search.CLASS_COUNT = 20
Search.SLOTS = { "INVTYPE_HEAD", "INVTYPE_NECK", "INVTYPE_SHOULDER", "INVTYPE_BODY", "INVTYPE_CHEST", "INVTYPE_ROBE",
    "INVTYPE_WAIST", "INVTYPE_LEGS", "INVTYPE_FEET", "INVTYPE_WRIST", "INVTYPE_HAND", "INVTYPE_FINGER",
    "INVTYPE_TRINKET", "INVTYPE_WEAPON", "INVTYPE_RANGED", "INVTYPE_CLOAK", "INVTYPE_2HWEAPON", "INVTYPE_BAG",
    "INVTYPE_TABARD", "INVTYPE_WEAPONMAINHAND", "INVTYPE_WEAPONOFFHAND", "INVTYPE_HOLDABLE", "INVTYPE_SHIELD",
    "INVTYPE_AMMO", "INVTYPE_THROWN", "INVTYPE_RANGEDRIGHT", "INVTYPE_QUIVER", "INVTYPE_RELIC",
    "INVTYPE_PROFESSION_TOOL", "INVTYPE_PROFESSION_GEAR" }

-- A game name as a keyword: lower case, no & | ! ~ or brackets, single spaces.
function Search.CleanWord(name)
    local s = string.lower(name)
    s = string.gsub(s, "[()&|~!;]", " ")
    s = string.gsub(s, "%s+", " ")
    return (string.gsub(s, "^ ?(.-) ?$", "%1"))
end

local gameWords
local function addGameWord(name, test)
    if type(name) ~= "string" or name == "" then return end
    local word = Search.CleanWord(name)
    if word == "" or K[word] then return end
    local old = gameWords[word]
    gameWords[word] = old and function(f) return old(f) or test(f) end or test
end

-- The test for one of the game's type or slot names, or nil. Read from the
-- client the first time a search asks.
function Search.GameWord(word)
    if not gameWords then
        gameWords = {}
        local I = C_Item
        if type(I) == "table" and type(I.GetItemClassInfo) == "function" then
            for classID = 0, Search.CLASS_COUNT - 1 do
                addGameWord(I.GetItemClassInfo(classID), function(f) return f.classID == classID end)
            end
        end
        if type(I) == "table" and type(I.GetItemSubClassInfo) == "function" then
            for classID, subs in pairs(Search.SUBCLASSES) do
                for _, sub in ipairs(subs) do
                    addGameWord(I.GetItemSubClassInfo(classID, sub), function(f)
                        -- Cloth armor leaves out cloaks, which are all cloth.
                        if classID == C.armor and sub == 1 and f.equipLoc == "INVTYPE_CLOAK" then return false end
                        return f.classID == classID and f.subClassID == sub
                    end)
                end
            end
        end
        for _, slot in ipairs(Search.SLOTS) do
            addGameWord(_G[slot], function(f) return f.equipLoc == slot end)
        end
    end
    return gameWords[word]
end

-- A word with its spaces and hyphens taken out. Both are single bytes that never
-- occur inside a longer UTF-8 letter, so every language's letters stay whole.
local function squash(word) return (string.gsub(word, "[ %-]", "")) end

local shortWords
local function addShortWord(short, test)
    local old = shortWords[short]
    shortWords[short] = old and function(f) return old(f) or test(f) end or test
end

-- The test for a game name typed without its spaces and hyphens, or with others
-- ("mainhand" and "main-hand" for Main Hand), or nil. Asked only when a word is
-- nothing else, and only names with a space or hyphen are in it, so no word that
-- means something by itself changes, nor does a half-typed "cloth-".
function Search.ShortWord(word)
    if not shortWords then
        shortWords = {}
        Search.GameWord(word)
        for name, test in pairs(gameWords) do
            local short = squash(name)
            if short ~= name then addShortWord(short, test) end
        end
        -- "Held In Off-hand" is a name of its own, but players call both an offhand.
        addShortWord("offhand", function(f)
            return f.equipLoc == "INVTYPE_HOLDABLE" or f.equipLoc == "INVTYPE_WEAPONOFFHAND"
        end)
    end
    return shortWords[squash(word)]
end

-- Every game word starting with text, in order: Baganator matches a keyword
-- by its start, so its #metal is Metal & Stone.
function Search.GameWordsStarting(text)
    Search.GameWord(text)
    local out = {}
    for word in pairs(gameWords or {}) do
        if string.sub(word, 1, #text) == text then out[#out + 1] = word end
    end
    table.sort(out)
    return out
end

-- The search box's tooltip (Search.Tip, below the word list it reads from).
Search.TIP_WIDTH = 380

local function trim(s) return (string.gsub(s or "", "^%s*(.-)%s*$", "%1")) end

local function qualityOf(word)
    local n = tonumber(word)
    if n then return n end
    return Search.QUALITY[word]
end

local function compare(v, op, n)
    if type(v) ~= "number" then return false end
    if op == ">" then return v > n elseif op == ">=" then return v >= n
    elseif op == "<" then return v < n elseif op == "<=" then return v <= n end
    return v == n
end

local NEVER = function() return false end

-- Fields a comparison can read: q>rare, ilvl>=20.
Search.FIELDS = { q = "quality", quality = "quality", ilvl = "itemLevel", level = "itemLevel" }

-- Search words in the player's language. A translation gives the same words in
-- the same order, one word each; "a/b" lets either spelling work (poción/pocion).
-- The English list is written twice so the translation key stays a plain string.
-- English keyword -> the player's first spelling, for the tooltip (itself if none).
Search.WORD = setmetatable({}, { __index = function(_, k) return k end })
do
    local english, i = {}, 0
    for w in string.gmatch("gear weapon armor consumable food drink potion reagent tradegoods recipe key container bag quest junk soulbound set locked poor common uncommon rare epic legendary quality level", "%S+") do english[#english + 1] = w end
    for spellings in string.gmatch(L["gear weapon armor consumable food drink potion reagent tradegoods recipe key container bag quest junk soulbound set locked poor common uncommon rare epic legendary quality level"], "%S+") do
        i = i + 1
        local en = english[i]
        if not en then break end
        Search.WORD[en] = string.match(string.lower(spellings), "[^/]+")
        for w in string.gmatch(string.lower(spellings), "[^/]+") do
            if w ~= en then
                if K[en] and not K[w] then K[w] = K[en] end
                if Search.QUALITY[en] and not Search.QUALITY[w] then Search.QUALITY[w] = Search.QUALITY[en] end
                if Search.FIELDS[en] and not Search.FIELDS[w] then Search.FIELDS[w] = Search.FIELDS[en] end
            end
        end
    end
end

-- Fills the search box's tooltip. One row per thing you can type, as "Label: what
-- fits" with the label in the label color, a blank line between the groups, and
-- the keywords in the player's own language (the words the box accepts, from the
-- list above, so the help can't drift from what works). boe, bou, q, ilvl and
-- the operators are the same in every language. Meaning never rests on color
-- alone: every row has its label in words.
function Search.Tip(tip)
    local DUI = DaylightUI
    local Tips, W = DUI.Tips, Search.WORD
    local function list(...) return table.concat({ ... }, ", ") end
    local hex = DUI.Win.Parts.Hex(Tips.LABEL)
    local function row(label, value) Tips.Text(hex .. label .. ":|r " .. value) end
    Tips.Clear()
    Tips.Title(SEARCH or L["Search"])
    Tips.Sub(L["Type a name or a keyword. You can combine several."])
    -- Not the game's TYPE: in Russian it is the verb "to type".
    row(L["Type"], list(W.gear, W.weapon, W.armor, W.consumable, W.food, W.drink, W.potion, W.reagent,
        W.tradegoods, W.recipe, W.key, W.container, W.quest, W.junk, L["open"]))
    row(L["Kind or slot"], L["the game's own name for it, like herb, cloth, trinket or shield"])
    row(L["Binding"], string.format(L["boe (binds on equip), bou (binds on use), %s"], W.soulbound))
    row(L["Equipment set"], string.format(L["%s, or the set's name"], W.set))
    -- Not the game's LOCKED: in Russian it means shut, as a chest is.
    row(L["Locked"], W.locked)
    row(L["Quest items no quest needs"], L["done"])
    row(QUALITY or L["Quality"], list(W.poor, W.common, W.uncommon, W.rare, W.epic, W.legendary))
    row(L["Compare"], list("q>" .. W.rare, "q>=" .. W.uncommon, "q<" .. W.epic))
    row(L["Item level@@one item"], "ilvl>20, ilvl<=10, ilvl20-30")
    Tips.Gap()
    row(L["Combine terms"], L["& means all, | means any, ! means not"])
    row(L["Example"], string.format("boe & q>%s, %s | %s, %s & !%s", W.common, W.food, W.potion, W.gear, W.set))
    Tips.Gap()
    Tips.Text(L["Any other word searches names. Start with # to match the keyword only."])
    Tips.Text(L["; works like |, so one search can list several words: ore; bar; stone"])
    Tips.Flush(tip)
    if tip.SetMinimumWidth then tip:SetMinimumWidth(Search.TIP_WIDTH) end
end

-- Turns one term (lowercase, trimmed, non-empty) into a test on item facts.
local function term(text, short)
    -- ilvl20-30: inclusive range.
    local field, lo, hi = string.match(text, "^(%a+)%s*(%d+)%s*%-%s*(%d+)$")
    if field and Search.FIELDS[field] == "itemLevel" then
        lo, hi = tonumber(lo), tonumber(hi)
        return function(f)
            local v = f.itemLevel
            return type(v) == "number" and v >= lo and v <= hi
        end
    end
    local op, word
    field, op, word = string.match(text, "^(%a+)%s*([<>=]=?)%s*(%w+)$")
    local key = field and Search.FIELDS[field]
    if key then
        local n = (key == "quality") and qualityOf(word) or tonumber(word)
        if not n then return NEVER end
        return function(f) return compare(f[key], op, n) end
    end
    local keywordOnly = string.sub(text, 1, 1) == "#"
    if keywordOnly then text = string.sub(text, 2) end
    local keyword = K[text] or Search.GameWord(text) or (short and Search.ShortWord(text)) or nil
    if keywordOnly then return keyword or NEVER end
    return function(f)
        if keyword and keyword(f) then return true end
        if type(f.name) == "string" and string.find(string.lower(f.name), text, 1, true) then return true end
        return type(f.setNames) == "string" and string.find(string.lower(f.setNames), text, 1, true) ~= nil
    end
end

-- "!term" negates; "!!" cancels out.
local function negated(text, short)
    local no = false
    while string.sub(text, 1, 1) == "!" do
        no = not no
        text = trim(string.sub(text, 2))
    end
    if text == "" then return nil end
    local test = term(text, short)
    if not no then return test end
    return function(f) return not test(f) end
end

local function split(text, sep)
    local out = {}
    for part in string.gmatch(text .. sep, "(.-)%" .. sep) do out[#out + 1] = trim(part) end
    return out
end

-- The whole search as a test on item facts (nil = no search). & binds tighter
-- than |, so "a & b | c" is (a and b) or c. Empty pieces ("a &", a lone "!")
-- are dropped while typing. short: take game names without their spaces and
-- hyphens too. Only the search box asks for it: in a saved group it would move
-- items into a group whose search never found them before.
function Search.Parse(text, short)
    local whole = string.lower(trim(text))
    if whole == "" then return nil end
    whole = string.gsub(whole, ";", "|")
    local any = {}
    for _, part in ipairs(split(whole, "|")) do
        local all = {}
        for _, piece in ipairs(split(part, "&")) do
            local test = piece ~= "" and negated(piece, short)
            if test then all[#all + 1] = test end
        end
        if #all == 1 then any[#any + 1] = all[1]
        elseif #all > 1 then
            any[#any + 1] = function(f)
                for i = 1, #all do if not all[i](f) then return false end end
                return true
            end
        end
    end
    if #any == 0 then return nil end
    if #any == 1 then return any[1] end
    return function(f)
        for i = 1, #any do if any[i](f) then return true end end
        return false
    end
end

-- Baganator's searches (Syndicator's language) turned into this one, for its
-- category import. Its operators are the same (& | !, ~ also means not, same
-- order), "#word" is a keyword, and a bare number or range is an item level.
-- Each English keyword maps to one here, or to false when there's nothing like
-- it: those terms are left out and named back to the player.
Search.SYNDICATOR = {
    gear = "gear", equipment = "gear", weapon = "weapon", armor = "armor", armour = "armor",
    consumable = "consumable", food = "food", drink = "drink", potion = "potion",
    reagent = "reagent", ["crafting reagent"] = "reagent", ["trade goods"] = "tradegoods", tradegoods = "tradegoods",
    tradeskill = "tradegoods", recipe = "recipe", key = "key", keyring = "key", container = "container", bag = "container",
    quest = "quest", ["quest item"] = "quest", junk = "junk", trash = "junk",
    boe = "boe", bou = "bou", soulbound = "soulbound", bound = "soulbound", set = "set", ["equipment set"] = "set",
    poor = "poor", common = "common", uncommon = "uncommon", rare = "rare", epic = "epic", legendary = "legendary",
    boa = false, warbound = false, artifact = false, heirloom = false, toy = false,
    socket = false, cosmetic = false, reputation = false, manuscript = false, use = false, open = "open",
    ["tradeable loot"] = false,
    classic = false, vanilla = false, bc = false, tbc = false, ["burning crusade"] = false, wrath = false, wotlk = false,
    cata = false, cataclysm = false, mop = false, pandaria = false, wod = false, draenor = false, legion = false,
    bfa = false, shadowlands = false, dragonflight = false, ["war within"] = false, ["the war within"] = false,
}

-- Baganator's words for one of the game's item types, found here by the
-- game's own word for it: { class, subclass }.
Search.SYNDICATOR_GAME = { mount = { 15, 5 }, pet = { 15, 2 }, ["battle pet"] = { 15, 2 } }

local function gameTypeWord(word)
    local t = Search.SYNDICATOR_GAME[word]
    local I = C_Item
    if not (t and type(I) == "table" and type(I.GetItemSubClassInfo) == "function") then return nil end
    local name = I.GetItemSubClassInfo(t[1], t[2])
    local clean = type(name) == "string" and Search.CleanWord(name)
    if clean and clean ~= "" and Search.GameWord(clean) then return clean end
end

-- One Syndicator term (lowercase, trimmed) as a list of ours, any of which
-- will do, or nil.
local function fromSyndicatorTerm(text)
    local no = ""
    while true do
        local first = string.sub(text, 1, 1)
        if first ~= "!" and first ~= "~" then break end
        no = no == "" and "!" or ""
        text = trim(string.sub(text, 2))
    end
    if text == "" then return nil end
    if string.match(text, "^%d+$") then return { no .. "ilvl=" .. text } end
    local op, n = string.match(text, "^([<>]=?)%s*(%d+)$")
    if op then return { no .. "ilvl" .. op .. n } end
    local lo, hi = string.match(text, "^(%d+)%s*%-%s*(%d+)$")
    if lo then return { no .. "ilvl" .. lo .. "-" .. hi } end
    local keywordOnly = string.sub(text, 1, 1) == "#"
    local hash = keywordOnly and "#" or ""
    local word = keywordOnly and trim(string.sub(text, 2)) or text
    local mapped = Search.SYNDICATOR[word]
    if mapped then return { no .. hash .. mapped } end
    if mapped == false then return nil end
    local typeWord = gameTypeWord(word)
    if typeWord then return { no .. hash .. typeWord } end
    -- The game's own type and slot names are keywords in both searches.
    local clean = Search.CleanWord(word)
    if not K[clean] and Search.GameWord(clean) then return { no .. hash .. clean } end
    -- A keyword's start stands for every game word it starts. "Not" one of
    -- several would need them all at once, so that one stays out.
    if keywordOnly and no == "" and clean ~= "" then
        local starts = Search.GameWordsStarting(clean)
        if #starts > 0 then
            for i, w in ipairs(starts) do starts[i] = "#" .. w end
            return starts
        end
    end
    -- Only keywords from the tables above: a word that is a keyword here but not
    -- one of Baganator's (locked) would mean something else.
    if keywordOnly or K[word] then return nil end
    return { no .. word }
end

-- Splits text on sep where it isn't inside brackets.
local function splitOutside(text, sep)
    local out, depth, start = {}, 0, 1
    for i = 1, #text do
        local ch = string.sub(text, i, i)
        if ch == "(" then depth = depth + 1
        elseif ch == ")" then depth = depth - 1
        elseif ch == sep and depth == 0 then
            out[#out + 1] = trim(string.sub(text, start, i - 1))
            start = i + 1
        end
    end
    out[#out + 1] = trim(string.sub(text, start))
    return out
end

-- Most a bracketed search may grow into once its brackets are multiplied out.
Search.SYNDICATOR_SPREAD = 128

-- An & part with brackets in it ("!gear & (#leather | #cloth)") as plain & parts
-- joined by |, by multiplying the brackets out. nil when they nest or it grows
-- past Search.SYNDICATOR_SPREAD.
local function spread(part)
    local parts = { {} }
    for _, piece in ipairs(splitOutside(part, "&")) do
        local inner = string.match(piece, "^%((.*)%)$")
        if inner and string.find(inner, "[()]") then return nil end
        if not inner and string.find(piece, "[()]") then return nil end
        local options = inner and splitOutside(inner, "|") or { piece }
        local grown = {}
        for _, done in ipairs(parts) do
            for _, option in ipairs(options) do
                local row = {}
                for i = 1, #done do row[i] = done[i] end
                for _, term in ipairs(split(option, "&")) do row[#row + 1] = term end
                grown[#grown + 1] = row
            end
        end
        if #grown > Search.SYNDICATOR_SPREAD then return nil end
        parts = grown
    end
    local out = {}
    for i, pieces in ipairs(parts) do out[i] = table.concat(pieces, "&") end
    return out
end

-- The whole search, plus the parts left out. nil search = nothing left of it.
-- A term with no match here drops its whole & part: leaving out just the term
-- would let in more than the search meant to. Dropping a | part only lets in less.
function Search.FromSyndicator(text)
    local whole = string.lower(trim(text))
    local dropped = {}
    if whole == "" then return nil, dropped end
    -- Brackets around the whole search change nothing.
    local inner = string.match(whole, "^%((.*)%)$")
    if inner and not string.find(inner, "[()]") then whole = trim(inner) end
    if string.find(whole, ";") then
        dropped[1] = whole
        return nil, dropped
    end
    -- Brackets elsewhere are multiplied out into plain parts.
    local parts = {}
    for _, part in ipairs(splitOutside(whole, "|")) do
        if not string.find(part, "[()]") then
            parts[#parts + 1] = part
        else
            local spreadOut = spread(part)
            if spreadOut then
                for _, p in ipairs(spreadOut) do parts[#parts + 1] = p end
            else
                dropped[#dropped + 1] = part
            end
        end
    end
    local any, seen = {}, {}
    for _, part in ipairs(parts) do
        -- Each row is one & part here; a term standing for several words
        -- multiplies the rows.
        local rows, pieces, whole = { {} }, {}, true
        for _, piece in ipairs(split(part, "&")) do
            if piece ~= "" then
                pieces[#pieces + 1] = piece
                local ours = fromSyndicatorTerm(piece)
                if not ours then
                    whole = false
                else
                    local grown = {}
                    for _, row in ipairs(rows) do
                        for _, term in ipairs(ours) do
                            local r = {}
                            for i = 1, #row do r[i] = row[i] end
                            r[#r + 1] = term
                            grown[#grown + 1] = r
                        end
                    end
                    rows = grown
                end
            end
        end
        if not whole then
            dropped[#dropped + 1] = table.concat(pieces, " & ")
        else
            for _, row in ipairs(rows) do
                local ours = table.concat(row, " & ")
                if #row > 0 and not seen[ours] then
                    -- Two of Baganator's words can come to the same one here.
                    seen[ours] = true
                    any[#any + 1] = ours
                end
            end
        end
    end
    if #any == 0 then return nil, dropped end
    return table.concat(any, " | "), dropped
end

-- What the game says about an item itself (not its slot): read once per link
-- and kept, since a categories layout asks for every slot each time the bags
-- change. Only answers from a loaded item are kept; one still loading is read
-- again next time. Dropped whole past ITEM_FACTS_MAX links.
Search.ITEM_FACTS_MAX = 4000
local itemFacts, itemFactsN = {}, 0
local scratchFacts = {}

-- Kept by item id, then link: the link alone would do in game, but both cost no string.
local function itemFactsOf(info)
    local id1, key = info.itemID or false, info.hyperlink or info.itemID
    local byLink = itemFacts[id1]
    local c = key ~= nil and byLink and byLink[key]
    if c then return c end
    c = scratchFacts
    wipe(c)
    local id = info.itemID or info.hyperlink
    if id and C_Item and C_Item.GetItemInfoInstant then
        local ok, _, _, _, equipLoc, _, classID, subClassID = pcall(C_Item.GetItemInfoInstant, id)
        if ok then c.instant, c.classID, c.subClassID, c.equipLoc = true, classID, subClassID, equipLoc end
    end
    local loaded = false
    if C_Item and C_Item.GetItemInfo and (info.hyperlink or info.itemID) then
        local ok, name, _, _, _, _, _, _, maxStack, _, _, _, _, _, bindType, _, _, reagent = pcall(C_Item.GetItemInfo, info.hyperlink or info.itemID)
        if ok then
            c.info, c.name, c.reagent = true, name, reagent == true
            if type(maxStack) == "number" then c.maxStack = maxStack end
            if type(bindType) == "number" then c.bindType = bindType end
            loaded = name ~= nil and c.maxStack ~= nil
        end
    end
    if loaded and key ~= nil then
        if itemFactsN >= Search.ITEM_FACTS_MAX then wipe(itemFacts); itemFactsN = 0 end
        local keep = {}
        for k, v in pairs(c) do keep[k] = v end
        byLink = byLink or {}
        itemFacts[id1] = byLink
        byLink[key] = keep
        itemFactsN = itemFactsN + 1
        return keep
    end
    return c
end

-- Facts about the item in a slot, for matching. Cat.Facts adds to the same
-- table for groups, so item info is read once for both. quest is the slot's
-- quest info if the caller already has it. into: a table to fill again instead
-- of a new one (a layout keeps one per slot).
function Search.Facts(bag, slot, info, quest, into)
    local f = into or {}
    if into then wipe(into) end
    f.quality, f.name, f.bound, f.link = info.quality, info.itemName, info.isBound == true, info.hyperlink
    f.openable, f.itemID, f.bag = info.hasLoot == true, info.itemID, bag
    f.locked = ns.Categories ~= nil and ns.Categories.IsLocked(info.itemID)
    local c = itemFactsOf(info)
    if c.instant then f.classID, f.subClassID, f.equipLoc = c.classID, c.subClassID, c.equipLoc end
    if not f.name and info.hyperlink then f.name = string.match(info.hyperlink, "%[(.-)%]") end
    if c.info then
        f.name = f.name or c.name
        f.craftingReagent = c.reagent
        f.maxStack, f.bindType = c.maxStack, c.bindType
    end
    if c.classID == C.weapon or c.classID == C.armor then f.itemLevel = ns.Items.Level(bag, slot, info) end
    if C_Container.GetContainerItemEquipmentSetInfo then
        local ok, yes, names = pcall(C_Container.GetContainerItemEquipmentSetInfo, bag, slot)
        f.inSet = ok and yes == true
        if f.inSet and type(names) == "string" then f.setNames = names end
    end
    if type(quest) ~= "table" then
        local qok, q = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
        quest = qok and q or nil
    end
    if type(quest) == "table" then f.questItem = quest.isQuestItem == true or quest.questID ~= nil end
    -- Another character's saved bags are never judged by this character's quests.
    f.questDone = not ns.Saved.Is(bag) and ns.QuestNeed.Done(info.itemID, f.name, quest, f.bindType)
    return f
end

-- Whether a slot's item stands out under a window's search (match from
-- Search.Parse, nil = no search). Everything matches with no search, and empty
-- slots never dim since they're only an outline.
function Search.Matches(bag, slot, info, match, quest)
    if not match or not info then return true end
    return match(Search.Facts(bag, slot, info, quest)) == true
end
