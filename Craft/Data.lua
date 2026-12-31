-- Reads what the profession window shows from C_TradeSkillUI: the open profession,
-- the professions that have a crafting window (the tabs), and learned recipes by
-- category. Forever hides unlearned recipes (Camelot
-- Professions.GetDefaultShowUnlearned is false), so this does too. The trade skill's
-- own filters are left alone; chips and search filter in Lua, so the game's window
-- still shows what it always did when handed back.
--
-- The recipe calls only refuse secrets from tainted code ("AllowedWhenUntainted") and
-- none of their returns are marked secret, but numbers are still checked with
-- issecretvalue before comparing.

local _, DUI = ...
DUI.Craft = DUI.Craft or {}
local ns = DUI.Craft
local L = DUI.L

local Data = {}
ns.Data = Data

-- Enum.TradeskillRelativeDifficulty values (the enum may be missing).
Data.OPTIMAL, Data.MEDIUM, Data.EASY, Data.TRIVIAL = 0, 1, 2, 3

local secret = DUI.IsSecret
local function num(v) return type(v) == "number" and not secret(v) and v or nil end
local function str(v) return type(v) == "string" and not secret(v) and v or nil end

local function TS() return type(C_TradeSkillUI) == "table" and C_TradeSkillUI or nil end

-- Guarded call to C_TradeSkillUI[name]; undocumented calls may not exist.
local function call(name, ...)
    local ts = TS()
    local fn = ts and ts[name]
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c, d
end

-- The trade skill list is being re-read (a switch), so it's half old, half new.
-- TRADE_SKILL_LIST_UPDATE follows when done; ProfessionsMixin:OnEvent waits for it
-- the same way.
function Data.Changing() return call("IsDataSourceChanging") == true end

-- The open profession: { id, name, skill, max, bonus }, nil when none is open.
-- id and name come from the base skill line (what the tabs use). skill, max and bonus
-- are what the game's window shows (Professions.GetProfessionInfo: child line first,
-- else the base), for the player's own and for a linked profession alike.
function Data.Profession()
    local p = call("GetBaseProfessionInfo")
    if type(p) ~= "table" then return nil end
    local id = num(p.professionID)
    if not id or id == 0 then return nil end
    local c = call("GetChildProfessionInfo")
    local shown = (type(c) == "table" and (num(c.professionID) or 0) ~= 0) and c or p
    return { id = id, name = str(p.professionName) or "", skill = num(shown.skillLevel) or 0,
             max = num(shown.maxSkillLevel) or 0, bonus = num(shown.skillModifier) or 0 }
end

-- Viewing someone else's recipes: a link, or one guild member's (like
-- Professions.IsViewingExternalCraftingList, minus the whole-guild list, which only
-- the game's window handles). Returns the owner's name, or true if unknown; nil for
-- the player's own, an NPC's, and the guild list.
function Data.Viewing()
    if call("IsTradeSkillGuild") == true then return nil end
    local linked, owner = call("IsTradeSkillLinked")
    if linked == true then return str(owner) or true end
    if call("IsTradeSkillGuildMember") == true then return true end
    return nil
end

function Data.Icon(id) return (call("GetTradeSkillTexture", id)) end

-- Professions with a crafting window, in the game's tab order (GetProfessions: two
-- primaries, which can be unlearned, then secondaries). Same rule as Forever's own
-- tabs (Camelot ProfessionsMixin:RefreshRightTab): gathering professions like
-- Herbalism and Skinning fail CanTradeSkillShowCraftingUI.
function Data.Tabs()
    local out = {}
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then return out end
    local list = { GetProfessions() }
    for i = 1, 7 do
        local idx = list[i]
        if idx then
            local name, icon, rank, maxRank, _, offset, skillLine = GetProfessionInfo(idx)
            local spellID
            if type(offset) == "number" and C_SpellBook and type(C_SpellBook.GetSpellBookItemInfo) == "function" then
                local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
                local item = C_SpellBook.GetSpellBookItemInfo(offset + 1, bank)
                spellID = type(item) == "table" and num(item.spellID) or nil
            end
            if spellID and call("CanTradeSkillShowCraftingUI", spellID) == true and num(skillLine) then
                out[#out + 1] = { skillLine = skillLine, name = str(name) or "", icon = icon, spellID = spellID,
                                  rank = num(rank) or 0, max = num(maxRank) or 0, primary = i <= 2 }
            end
        end
    end
    return Data.Ordered(out)
end

-- The player's own order of professions (tabs dragged in this window), kept per
-- character as a list of skill lines.
function Data.SetOrder(ids)
    local char = DUI.DB and DUI.DB.Character and DUI.DB.Character()
    if not char then return end
    local copy = {}
    for i, id in ipairs(ids) do copy[i] = id end
    char.craftOrder = copy
end

-- Sorts a list of professions (each with .skillLine) by the saved order, in place.
-- Saved ones fill the spots saved ones held, in the saved order; any other (one
-- learned since, or one without a window) keeps its spot. The data text's list
-- uses this too.
function Data.Ordered(list)
    local char = DUI.DB and DUI.DB.Character and DUI.DB.Character()
    local saved = char and char.craftOrder
    if type(saved) ~= "table" then return list end
    local rank = {}
    for i, id in ipairs(saved) do rank[id] = i end
    local spots, picked = {}, {}
    for i, p in ipairs(list) do
        if p.skillLine and rank[p.skillLine] then
            spots[#spots + 1] = i
            picked[#picked + 1] = p
        end
    end
    table.sort(picked, function(a, b) return rank[a.skillLine] < rank[b.skillLine] end)
    for k, i in ipairs(spots) do list[i] = picked[k] end
    return list
end

-- Primary professions (the ones that can be unlearned), with or without a crafting
-- window. Gathering ones have no tab but can still be dropped.
function Data.Primaries()
    local out = {}
    if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then return out end
    local one, two = GetProfessions()
    for _, idx in ipairs({ one or false, two or false }) do
        if idx then
            local name, _, _, _, _, _, skillLine = GetProfessionInfo(idx)
            if num(skillLine) then out[#out + 1] = { name = str(name) or "", skillLine = skillLine } end
        end
    end
    return out
end

-- Difficulty color: the game's orange, yellow and green; trivial is a warm dim
-- instead of the game's gray.
function Data.Color(difficulty)
    local INK = DUI.Style.INK
    local function game(c, fallback)
        if type(c) == "table" and type(c.GetRGB) == "function" then return { c:GetRGB() } end
        return fallback
    end
    if difficulty == Data.OPTIMAL then return game(_G.DIFFICULT_DIFFICULTY_COLOR, INK.BAD) end
    if difficulty == Data.MEDIUM then return game(_G.FAIR_DIFFICULTY_COLOR, INK.WARN) end
    if difficulty == Data.EASY then return game(_G.EASY_DIFFICULTY_COLOR, INK.GOOD) end
    return INK.OFF
end

-- Recipe name color in the list: its skill-up color, or with rarity on, the quality
-- of what it makes. Enchants make no item, so they stay white like on the recipe page,
-- and so do uncached items until their info arrives.
function Data.NameColor(recipe, rarity)
    if recipe.disabled then return DUI.Style.INK.OFF end   -- can't be made: the game's lock
    if not rarity then return Data.Color(recipe.difficulty) end
    local q = Data.OutputQuality(recipe.id)
    if type(q) == "number" then return { DUI.Win.Parts.QualityColor(q) } end
    return DUI.Style.INK.TITLE
end

-- Difficulty label (the recipe's top line).
-- n: skill points an orange recipe gives (numSkillUps; the game shows more than one).
function Data.SkillWords(difficulty, n)
    if difficulty == Data.OPTIMAL then
        if type(n) == "number" and n > 1 then return string.format(L["Always %d skill points"], n) end
        return L["Always a skill point"]
    end
    if difficulty == Data.MEDIUM then return L["Usually a skill point"] end
    if difficulty == Data.EASY then return L["Sometimes a skill point"] end
    return L["No skill points"]
end

-- Skill-up range: the levels a recipe turns yellow, green and gray at, from the game's
-- data in SkillUps.lua (the client itself only tells the color right now). nil when
-- the recipe isn't listed.
function Data.Range(id)
    local v = ns.SkillUps and ns.SkillUps[id]
    if type(v) ~= "number" then return nil end
    local yellow, gray = math.floor(v / 1000), v % 1000
    return { yellow = yellow, green = math.floor((yellow + gray) / 2), gray = gray }
end

-- The color a range gives at a skill level.
function Data.ColorAt(range, skill)
    if skill < range.yellow then return Data.OPTIMAL end
    if skill < range.green then return Data.MEDIUM end
    if skill < range.gray then return Data.EASY end
    return Data.TRIVIAL
end

-- The skill the colors are measured from: the profession's level plus any bonus
-- (a racial one), as the shown skill.
function Data.Skill(prof)
    if type(prof) ~= "table" then return nil end
    return (prof.skill or 0) + (prof.bonus or 0)
end

-- The range of a recipe, only while it agrees with the color the client gives it: a
-- range the game moved since the data was read would otherwise show wrong numbers.
function Data.RangeFor(recipe, skill)
    local range = type(recipe) == "table" and Data.Range(recipe.id)
    if not (range and type(skill) == "number") then return nil end
    if Data.ColorAt(range, skill) ~= recipe.difficulty then return nil end
    return range
end

-- Chance (0 to 1) that one craft gives a skill point: always on orange, never on
-- gray, and in between the classic rule, (gray - skill) / (gray - yellow), so 100%
-- at yellow falling to 50% at green. nil when it can't be told honestly.
function Data.Chance(recipe, skill)
    if type(recipe) ~= "table" then return nil end
    if recipe.difficulty == Data.OPTIMAL then return 1 end
    if recipe.difficulty == Data.TRIVIAL then return 0 end
    local range = Data.RangeFor(recipe, skill)
    if not range then return nil end
    if range.gray <= range.yellow then return skill < range.yellow and 1 or 0 end
    return math.max(0, math.min(1, (range.gray - skill) / (range.gray - range.yellow)))
end

-- "72%", or nil.
function Data.ChanceText(chance)
    if type(chance) ~= "number" then return nil end
    return string.format("%d%%", math.floor(chance * 100 + 0.5))
end

-- Materials. A recipe's schematic never changes, so it's read once per recipe.

Data.schematics = {}

-- Set when a read meets an item the client hasn't loaded yet (a material's name, a
-- made item's quality, level or link). GET_ITEM_INFO_RECEIVED fires for every item
-- anywhere, so the list only reads again for an item in Data.waits (Data.Arrived).
Data.unloaded = false
Data.waits = {}   -- itemID -> true: items the last read met unloaded
Data.tries = {}   -- itemID -> how many times its arrival read the list again
Data.ITEM_TRIES = 3

function Data.Unloaded(itemID)
    Data.unloaded = true
    if type(itemID) == "number" and not DUI.IsSecret(itemID) then Data.waits[itemID] = true end
end

-- A whole read starts over: it notes again whatever it still finds unloaded.
function Data.ForgetWaits()
    Data.unloaded = false
    wipe(Data.waits)
end

-- GET_ITEM_INFO_RECEIVED: whether the list should be read again for this item.
-- Only an item the last read waited for, only when it really loaded, and only a
-- few times per item: an item the server never sends (or sends without a name)
-- would otherwise read the whole list again every time it answers, and asking
-- for its name again makes it answer again.
-- A big list asks for many items at once and the game can turn some down. Such an
-- item is asked for again a little later, and still waited for: it may load for
-- another reason, like the mouse on it.
Data.ASK_AGAIN = 2   -- seconds
local asked, asking = {}, {}   -- itemID -> times asked again; -> true while one is due
local function askAgain(itemID)
    local load = C_Item and C_Item.RequestLoadItemDataByID
    if type(load) ~= "function" or asking[itemID] or (asked[itemID] or 0) >= Data.ITEM_TRIES then return end
    asking[itemID], asked[itemID] = true, (asked[itemID] or 0) + 1
    C_Timer.After(Data.ASK_AGAIN, function()
        asking[itemID] = nil
        if Data.waits[itemID] then load(itemID) end
    end)
end

function Data.Arrived(itemID, success)
    if type(itemID) ~= "number" or DUI.IsSecret(itemID) or not Data.waits[itemID] then return false end
    if success == false then
        askAgain(itemID)
        return false
    end
    Data.waits[itemID] = nil
    local n = (Data.tries[itemID] or 0) + 1
    Data.tries[itemID] = n
    return n <= Data.ITEM_TRIES
end

local function schematic(id)
    local s = Data.schematics[id]
    if s == nil then
        s = call("GetRecipeSchematic", id, false)
        s = type(s) == "table" and s or false
        Data.schematics[id] = s
    end
    return s or nil
end

-- The cached schematic, for other parts that only read it.
function Data.Schematic(id) return schematic(id) end

-- During one read of the list each item is counted once: most recipes share a
-- few materials (cloth, thread), and counting the bags for each of them on every
-- craft was most of a read. Outside a read (the tracker, the recipe side) every
-- count is read fresh.
local counted, countedAt
local function have(itemID)
    if counted and countedAt ~= GetTime() then counted = nil end   -- a read that broke off
    local n = counted and counted[itemID]
    if n then return n end
    n = 0
    if C_Item and type(C_Item.GetItemCount) == "function" then n = num(C_Item.GetItemCount(itemID)) or 0 end
    if counted then counted[itemID] = n end
    return n
end

local countsTable = {}
local function beginCounts() counted, countedAt = wipe(countsTable), GetTime() end
local function endCounts() counted = nil end

-- { { itemID, name, icon, quality, need, have } } in the game's slot order. Slots the
-- crafting form hides (optional reagents) are skipped.
function Data.Materials(id)
    local s = schematic(id)
    local out = {}
    if not (s and type(s.reagentSlotSchematics) == "table") then return out end
    for _, slot in ipairs(s.reagentSlotSchematics) do
        local first = type(slot.reagents) == "table" and slot.reagents[1]
        local itemID = type(first) == "table" and num(first.itemID)
        if itemID and slot.hiddenInCraftingForm ~= true and slot.required ~= false then
            local name = C_Item and C_Item.GetItemNameByID and str(C_Item.GetItemNameByID(itemID))
            if not name then Data.Unloaded(itemID) end
            out[#out + 1] = { itemID = itemID, name = name, need = num(slot.quantityRequired) or 1, have = have(itemID),
                icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID) or nil,
                quality = C_Item and C_Item.GetItemQualityByID and num(C_Item.GetItemQualityByID(itemID)) or nil }
        end
    end
    return out
end

-- Short materials text ("2 Linen Cloth, 1 Coarse Thread"). Uncached names are left
-- out until they load.
function Data.MaterialsLine(mats)
    local bits = {}
    for _, m in ipairs(mats) do
        if m.name then bits[#bits + 1] = string.format(L["%d %s"], m.need, m.name) end
    end
    return table.concat(bits, ", ")
end

-- The item a recipe makes (nil for an enchant).
function Data.OutputItem(id)
    local s = schematic(id)
    return s and num(s.outputItemID) or nil
end

-- The link of the item a recipe makes, the one the game's own result icon hands to
-- a Shift or Ctrl click: what its tooltip compares with your gear. An enchant makes
-- no item, so nil.
function Data.ResultLink(recipe)
    if type(recipe) ~= "table" or recipe.enchant then return nil end
    local out = call("GetRecipeOutputItemData", recipe.id)
    local link = type(out) == "table" and str(out.hyperlink) or str(recipe.link)
    if link and string.find(link, "|Hitem:", 1, true) then return link end
    return nil
end

-- The made item's level (GetItemInfo's fourth answer), for the search's level
-- range; nil for an enchant or an item not loaded yet.
function Data.OutputLevel(id)
    local item = Data.OutputItem(id)
    if not (item and C_Item and type(C_Item.GetItemInfo) == "function") then return nil end
    local _, _, _, level = C_Item.GetItemInfo(item)
    level = num(level)
    if not level then Data.Unloaded(item) end
    return level
end

-- How many one craft makes, on average (some make 1 to 3).
function Data.Yield(id)
    local s = schematic(id)
    local lo, hi = s and num(s.quantityMin), s and num(s.quantityMax)
    if not lo or lo < 1 then return 1 end
    if not hi or hi < lo then hi = lo end
    return (lo + hi) / 2
end

-- Quality of the crafted item (its name color on the recipe page).
function Data.OutputQuality(id)
    local s = schematic(id)
    local item = s and num(s.outputItemID)
    if item and C_Item and type(C_Item.GetItemQualityByID) == "function" then
        local q = num(C_Item.GetItemQualityByID(item))
        if not q then Data.Unloaded(item) end
        return q
    end
    return nil
end

-- Recipes

-- Favorites come first, under their own heading, as in the game's list. Like the
-- tracked list, they're the game's own (C_TradeSkillUI.SetRecipeFavorite, used by its
-- list's right-click menu though missing from its API docs).
Data.FAVORITES = { id = "favorites", name = PROFESSIONS_CATEGORY_FAVORITE or L["Favorites"], order = -1 }

function Data.CanFavorite()
    local ts = TS()
    return ts ~= nil and type(ts.SetRecipeFavorite) == "function" and Data.Viewing() == nil and call("IsNPCCrafting") ~= true
end

function Data.SetFavorite(id, on) call("SetRecipeFavorite", id, on and true or false) end

-- The game's rule for tracking (Professions.CanTrackRecipe): your own list, and a
-- recipe that uses materials.
function Data.CanTrack(recipe)
    if type(recipe) ~= "table" or Data.Viewing() ~= nil or call("IsNPCCrafting") == true then return false end
    local ts = TS()
    if not (ts and type(ts.SetRecipeTracked) == "function") then return false end
    if call("HasNoReagentCost", recipe.id) == true then return false end
    return true
end

local function recipeIDs()
    local ids = call("GetAllRecipeIDs")
    if type(ids) ~= "table" then ids = call("GetFilteredRecipeIDs") end
    return type(ids) == "table" and ids or {}
end

local function category(id, cache)
    if cache[id] ~= nil then return cache[id] end
    local c = call("GetCategoryInfo", id)
    local out = false
    if type(c) == "table" then out = { id = id, name = str(c.name) or "", order = num(c.uiOrder) or 0 } end
    cache[id] = out
    return out
end

-- Chat link for a recipe, the same way the game's list does it. Enchants make no item,
-- so their recipe info has no hyperlink; use C_TradeSkillUI.GetRecipeLink, else the
-- crafted item's link.
function Data.RecipeLink(recipe)
    if type(recipe) ~= "table" then return nil end
    return str(call("GetRecipeLink", recipe.id)) or recipe.link
end

-- A recipe's cooldown as the game's own recipe page reads it: seconds left (nil when
-- ready), whether it resets at midnight, and its charges (max 0 = none).
function Data.Cooldown(id)
    local left, isDay, charges, max = call("GetRecipeCooldown", id)
    left, charges, max = num(left), num(charges), num(max)
    if left and left <= 0 then left = nil end
    return left, isDay == true, charges, max
end

-- Whether a recipe has to wait: on cooldown with no charge left to spend.
function Data.Waiting(id)
    local left, _, charges, max = Data.Cooldown(id)
    if max and max > 0 and charges and charges > 0 then return false end
    return left ~= nil
end

-- Whether a recipe can be made now as far as materials go. A recipe that costs none
-- (a rogue's poisons with the Reagent Economy perk) still lists them, so the bag count
-- says no; the game's own crafting page lets it through (ValidateCraftRequirements).
function Data.CanMake(recipe)
    return type(recipe) == "table" and (recipe.count > 0 or recipe.free == true)
end

-- Whether something the recipe requires (an anvil, a fire) is missing right now.
-- Read on each call: walking away from the fire changes it with no list event.
function Data.MissingRequirement(id)
    local list = call("GetRecipeRequirements", id)
    if type(list) ~= "table" then return false end
    for _, req in ipairs(list) do
        if type(req) == "table" and req.met == false then return true end
    end
    return false
end

-- Why a recipe can't be made now, in the game's words and its order
-- (ValidateCraftRequirements), or nil when it can. A disabled recipe shows its own
-- reason elsewhere, so its answer is an empty string.
function Data.WhyNot(recipe)
    if type(recipe) ~= "table" then return "" end
    if recipe.disabled then return "" end
    if Data.Waiting(recipe.id) then return PROFESSIONS_RECIPE_COOLDOWN or L["On cooldown"] end
    if Data.MissingRequirement(recipe.id) then return PROFESSIONS_MISSING_REQUIREMENT or L["Missing requirement"] end
    if not Data.CanMake(recipe) then return PROFESSIONS_INSUFFICIENT_REAGENTS or L["Missing materials"] end
    return nil
end

-- Bags changed: only what you have of each material and how many of each recipe you
-- can make move with them, so those are read again in place. Returns whether any did.
function Data.Recount(data)
    local moved = false
    beginCounts()
    for id, r in pairs(type(data) == "table" and data.byID or {}) do
        local count = num(call("GetCraftableCount", id)) or 0
        if count ~= r.count then r.count, moved = count, true end
        for _, m in ipairs(r.mats) do
            local n = have(m.itemID)
            if n ~= m.have then m.have, moved = n, true end
        end
    end
    endCounts()
    return moved
end

-- The open profession as it is now, when a list read earlier still holds the same
-- recipes: the same profession, the same number of recipes, your own both times,
-- and not read half way through a switch. Else nil.
local function sameRecipes(data)
    local was = type(data) == "table" and data.shape
    if not was or was.partial or was.viewing or Data.Changing() or Data.Viewing() ~= nil then return nil end
    local now = Data.Profession()
    return now and now.id == was.id and #recipeIDs() == was.n and now or nil
end

-- Whether that list also still reads the same: at the same skill (a skill point
-- recolors recipes). Then the game's list event after a craft only moved counts
-- (Data.Recount).
function Data.Same(data)
    local now = sameRecipes(data)
    local was = now and data.shape
    return was ~= nil and now.skill == was.skill and now.bonus == was.bonus and now.max == was.max
end

-- What your skill decides about a recipe: how likely it is to teach you, and
-- whether you can make it at all.
local function bySkill(recipe, r)
    recipe.difficulty = num(r.relativeDifficulty) or Data.TRIVIAL
    recipe.skillUps = num(r.numSkillUps) or 0
    recipe.canSkillUp = r.canSkillUp ~= false
    recipe.disabled, recipe.disabledWhy = r.disabled == true, str(r.disabledReason)
end

-- A skill point: the same recipes, so only what the skill decides is read again, in
-- place, and only for the ones you know. False when more than that changed; then
-- the whole list has to be read. A recipe just learned has an event of its own.
function Data.Reskill(data)
    local now = sameRecipes(data)
    if not now then return false end
    for id, recipe in pairs(data.byID) do
        local r = call("GetRecipeInfo", id)
        if type(r) ~= "table" or r.learned ~= true then return false end
        bySkill(recipe, r)
    end
    local was = data.shape
    was.skill, was.bonus, was.max = now.skill, now.bonus, now.max
    data.prof = now
    return true
end

-- Everything the list needs: { prof, sections = { { id, name, order, recipes } }, byID }.
-- Sections in the game's category order, recipes in the game's list order.
function Data.Read()
    local data = { prof = Data.Profession(), sections = {}, byID = {} }
    if not data.prof then return data end
    local inLine = TS() and type(TS().IsRecipeInSkillLine) == "function"
    local cats, bySection = {}, {}
    local ids = recipeIDs()
    local p = data.prof
    -- Kept apart from data.prof, which the header writes a new skill into.
    data.shape = { id = p.id, skill = p.skill, bonus = p.bonus, max = p.max, n = #ids, partial = Data.Changing(),
        viewing = Data.Viewing() ~= nil }
    beginCounts()
    for _, id in ipairs(ids) do
        local r = num(id) and call("GetRecipeInfo", id)
        if type(r) == "table" and r.learned == true and r.isDummyRecipe ~= true
            and (not inLine or call("IsRecipeInSkillLine", id, data.prof.id) ~= false) then
            local mats = Data.Materials(id)
            local recipe = { id = id, name = str(r.name) or "", icon = r.icon, link = str(r.hyperlink), favorite = r.favorite == true,
                enchant = r.isEnchantingRecipe == true,
                -- The recipe's own word first, then the profession's (ValidateControls).
                verb = str(r.abilityVerb) or str(r.alternateVerb), allVerb = str(r.abilityAllVerb),
                count = num(call("GetCraftableCount", id)) or 0, mats = mats, sub = Data.MaterialsLine(mats),
                free = call("HasNoReagentCost", id) == true }
            bySkill(recipe, r)
            local cat = num(r.categoryID) and category(r.categoryID, cats) or nil
            if recipe.favorite then cat = Data.FAVORITES end
            local key = cat and cat.id or 0
            local section = bySection[key]
            if not section then
                section = { id = key, name = cat and cat.name ~= "" and cat.name or (OTHER or L["Other"]), order = cat and cat.order or 1e6, recipes = {} }
                bySection[key] = section
                data.sections[#data.sections + 1] = section
            end
            section.recipes[#section.recipes + 1] = recipe
            data.byID[id] = recipe
        end
    end
    endCounts()
    table.sort(data.sections, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.name < b.name
    end)
    return data
end

-- Slot filter (Blacksmithing, Tailoring...). Uses the game's own filter, so the slots
-- match the profession (Camelot Professions.InitSlotsFilter). One slot at a time, like
-- Professions.SetInventorySlotFilter; the list keeps what the game's filtered list holds.

-- Slots this profession can filter by: { { index, name } }, or {} for none.
function Data.Slots()
    local out = {}
    local n = num(call("GetAllFilterableInventorySlotsCount")) or 0
    for i = 1, n do
        local name = str(call("GetFilterableInventorySlotName", i))
        if name then out[#out + 1] = { index = i, name = name } end
    end
    return out
end

-- Keep only slot index (nil = all slots).
function Data.SetSlot(index)
    call("ClearInventorySlotFilter")
    if index then call("SetInventorySlotFilter", index, true, true) end
end

-- Recipe ids currently in the game's filtered list, as a set.
function Data.Filtered()
    local ids = call("GetFilteredRecipeIDs")
    local set = {}
    for _, id in ipairs(type(ids) == "table" and ids or {}) do set[id] = true end
    return set
end

-- Can it still give a skill point (the "Skill-ups" chip)?
function Data.SkillsUp(recipe)
    return recipe.canSkillUp and recipe.difficulty ~= Data.TRIVIAL
end
