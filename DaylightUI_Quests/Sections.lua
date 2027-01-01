-- The lists retail's tracker has and Forever's doesn't: campaign quests, world
-- quests, bonus objectives, and everything else retail lets you track (recipes,
-- collections, the Traveler's Log, endeavors). Read into the same plain shapes as
-- quests and achievements, so the list draws, folds and animates them the same way.
-- On Forever nothing in this file runs.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L
local secret = DUI.IsSecret

local X = {}
ns.Sections = X

X.ON = DUI.IS_RETAIL == true
X.CHECK = 20          -- seconds between looks at a world quest's time left
X.CRITICAL = 15       -- minutes; the game's WORLD_QUESTS_TIME_CRITICAL_MINUTES

local call = ns.Scenario.Call   -- ask the game; missing or failing answers nothing
local function api(t, name) return type(t) == "table" and t[name] or nil end
local function num(v) return type(v) == "number" and not secret(v) and v or nil end
local function str(v) return type(v) == "string" and not secret(v) and v ~= "" and v or nil end
local function list(v) return type(v) == "table" and not secret(v) and v or {} end
local function word(name, fallback) return str(_G[name]) or fallback end
local function ql(name, ...) return call(api(C_QuestLog, name), ...) end

-- ---------------------------------------------------------------------
-- Quests
-- ---------------------------------------------------------------------

function X.IsCampaign(id)
    local kinds = api(Enum, "QuestClassification")
    return kinds ~= nil and call(api(C_QuestInfoSystem, "GetQuestClassification"), id) == kinds.Campaign
end

-- Quests the game keeps out of its quest list: tasks have their own section, a
-- bounty shows only once done, and a session quest that is switched off not at all.
function X.Skips(id)
    local bounty = ql("IsQuestBounty", id) == true
    if ql("IsQuestTask", id) == true and not bounty then return true end
    if bounty and ql("IsComplete", id) ~= true then return true end
    return ql("IsQuestDisabledForSession", id) == true
end

function X.IsWorld(id) return ql("IsWorldQuest", id) == true end
local function watched(id) return ql("GetQuestWatchType", id) ~= nil end

-- Time left on a world quest as short text ("35m", "2h 10m"), and whether it is nearly over.
function X.TimeLeft(id)
    local tag = ql("GetQuestTagInfo", id)
    if type(tag) == "table" and tag.displayExpiration ~= true then return nil end
    local mins = num(call(api(C_TaskQuest, "GetQuestTimeLeftMinutes"), id))
    if not mins or mins <= 0 then return nil end
    local text = DUI.FormatTime(mins * 60)
    if mins >= 60 and mins < 1440 then
        text = math.floor(mins / 60) .. "h" .. (mins % 60 > 0 and " " .. (mins % 60) .. "m" or "")
    end
    return text, mins < (num(WORLD_QUESTS_TIME_CRITICAL_MINUTES) or X.CRITICAL)
end

-- A world quest or bonus objective, or nil when the game has nothing to show for it.
-- tracked: picked by the player, so it shows from anywhere.
local function task(id, world, tracked, focus)
    local inArea, onMap, count, name = call(GetTaskInfo, id)
    if not num(count) or not (tracked or inArea == true) then return nil end
    local index = num(ql("GetLogIndexForQuestID", id))
    local q = { id = id, task = world and "world" or "bonus", logIndex = index, objs = {}, state = "active", watched = tracked or nil,
                title = str(name) or str(call(api(C_TaskQuest, "GetQuestInfoByQuestID"), id)) or str(ql("GetTitleForQuestID", id)) or "?" }
    q.level = DUI.Npc.Data.QuestLevel(id)
    q.diff = DUI.Npc.Data.QuestColor(id, q.level)
    q.inArea, q.onMap = inArea == true, onMap == true
    q.threat = ql("IsThreatQuest", id) == true or nil
    q.focus = focus == id
    if ql("IsComplete", id) == true then
        q.state = "ready"
        q.turnIn = str(index and call(GetQuestLogCompletionText, index)) or word("QUEST_WATCH_QUEST_READY", ns.Data.READY)
    end
    for i = 1, count do
        local text, kind, done, have, need = call(GetQuestObjectiveInfo, id, i, false)
        text = str(text)
        if text then
            local o = { index = i, kind = "text", done = done == true, type = kind }
            if kind == "progressbar" then
                o.kind = "bar"
                o.pct = o.done and 100 or math.floor((num(call(GetQuestProgressBarPercent, id)) or 0) + 0.5)
                o.text = (text:gsub(":?%s*%d+%%%s*$", ""))
            else
                local label, counted = ns.Data.SplitObjective(text)
                o.text = label
                if counted and num(need) and need > 0 then o.kind, o.have, o.need = "count", num(have) or 0, need end
            end
            q.objs[#q.objs + 1] = o
        end
    end
    local link, icon, charges, whenReady
    if index then link, icon, charges, whenReady = call(GetQuestLogSpecialItemInfo, index) end
    if str(link) and (q.state ~= "ready" or whenReady == true) then q.item = { link = link, icon = icon, charges = charges } end
    if world then q.left, q.urgent = X.TimeLeft(id) end
    return q
end

-- World quests: the ones you're standing in, then the ones you track.
function X.World(focus)
    local out, picks = {}, {}
    for _, id in ipairs(list(call(GetTasksTable))) do
        if num(id) and X.IsWorld(id) and not watched(id) then out[#out + 1] = task(id, true, false, focus) end
    end
    for i = 1, num(ql("GetNumWorldQuestWatches")) or 0 do
        local id = num(ql("GetQuestIDForWorldQuestWatchIndex", i))
        local q = id and task(id, true, true, focus)
        if q then picks[#picks + 1] = q end
    end
    table.sort(picks, function(a, b)
        if a.inArea ~= b.inArea then return a.inArea end
        if a.onMap ~= b.onMap then return a.onMap end
        return a.id < b.id
    end)
    for _, q in ipairs(picks) do out[#out + 1] = q end
    return out
end

function X.Bonus(focus)
    local out, label = {}, word("TRACKER_HEADER_BONUS_OBJECTIVES", L["Bonus Objectives"])
    for _, id in ipairs(list(call(GetTasksTable))) do
        if num(id) and not X.IsWorld(id) and not watched(id) then
            local q = task(id, false, false, focus)
            if q then
                out[#out + 1] = q
                if select(5, call(GetTaskInfo, id)) == true then label = word("TRACKER_HEADER_OBJECTIVE", L["Objective"]) end
            end
        end
    end
    return out, label
end

-- ---------------------------------------------------------------------
-- Other things retail tracks
-- ---------------------------------------------------------------------

X.missing = false   -- a material's name hasn't loaded yet

-- Recipes, the Traveler's Log and endeavors are kept between looks and read again
-- after their own events (X.DROPS), as the game's tracker does. A list with
-- something the client couldn't tell yet isn't kept: it's read on every look.
-- Collections aren't kept at all: their lines change with where the player stands,
-- and no event says so.
local kept, whole = {}, true
local function keep(id, read)
    if kept[id] then return kept[id] end
    whole = true
    local out = read()
    if X.listening and whole then kept[id] = out end
    return out
end

local function owned(reagent)
    if num(reagent.itemID) then
        local count = api(ItemUtil, "GetCraftingReagentCount")
        return num(call(count, reagent.itemID)) or num(call(api(C_Item, "GetItemCount"), reagent.itemID, true, false, true, true)) or 0
    end
    local c = num(reagent.currencyID) and call(api(C_CurrencyInfo, "GetCurrencyInfo"), reagent.currencyID)
    return type(c) == "table" and num(c.quantity) or 0
end

local function reagentName(slot, first)
    if slot.reagentType == api(api(Enum, "CraftingReagentType"), "Modifying") then
        return str(api(slot.slotInfo, "slotText"))
    end
    if num(first.itemID) then
        local name = str(call(api(C_Item, "GetItemNameByID"), first.itemID))
        if not name then
            X.missing = true
            call(api(C_Item, "RequestLoadItemDataByID"), first.itemID)
        end
        return name
    end
    local c = num(first.currencyID) and call(api(C_CurrencyInfo, "GetCurrencyInfo"), first.currencyID)
    return type(c) == "table" and str(c.name) or nil
end

local function recipe(id, recraft)
    local s = call(api(C_TradeSkillUI, "GetRecipeSchematic"), id, recraft)
    local name = type(s) == "table" and str(s.name)
    if not name then whole = false; return nil end
    if recraft then name = word("PROFESSIONS_CRAFTING_FORM_RECRAFTING_HEADER", L["Recrafting: %s"]):format(name) end
    local a = { id = (recraft and "r" or "") .. id, track = "recipe", what = id, recraft = recraft or nil, title = name, objs = {} }
    local modifying = api(api(Enum, "CraftingReagentType"), "Modifying")
    for i, slot in ipairs(list(s.reagentSlotSchematics)) do
        local first = list(slot.reagents)[1]
        local text = slot.required == true and type(first) == "table" and reagentName(slot, first)
        if slot.required == true and not text then whole = false end
        if text then
            local have = 0
            for _, r in ipairs(slot.reagents) do have = have + owned(r) end
            local o = { index = i, kind = "count", text = text, have = have, need = num(slot.quantityRequired) or 0 }
            local lo, hi
            for _, v in ipairs(list(slot.variableQuantities)) do
                if num(v.quantity) then lo, hi = math.min(lo or v.quantity, v.quantity), math.max(hi or 0, v.quantity) end
            end
            if hi and hi > lo then o.need, o.range = hi, lo .. "-" .. hi end
            o.done = o.need > 0 and have >= o.need
            -- The special materials lead, as in the game's tracker.
            table.insert(a.objs, slot.reagentType == modifying and 1 or #a.objs + 1, o)
        end
    end
    return a
end

function X.Recipes()
    X.missing = false
    local out = {}
    for _, recraft in ipairs({ true, false }) do
        for _, id in ipairs(list(call(api(C_TradeSkillUI, "GetRecipesTracked"), recraft))) do
            out[#out + 1] = num(id) and recipe(id, recraft) or nil
        end
    end
    return out
end

local function collectable(kind, id)
    local C = C_ContentTracking
    local targets = api(Enum, "ContentTrackingTargetType") or {}
    local target, targetID = call(api(C, "GetCurrentTrackingTarget"), kind, id)
    if not (num(target) and num(targetID)) then return nil end
    local a = { id = kind .. ":" .. id, track = "collect", what = id, kind = kind, target = target, targetID = targetID, objs = {},
                title = str(call(api(C, "GetTitle"), kind, id)) or word("CONTENT_TRACKING_RETRIEVING_INFO", L["Loading..."]) }
    local function line(text) a.objs[#a.objs + 1] = { index = #a.objs + 1, kind = "text", text = text } end
    line(str(call(api(C, "GetObjectiveText"), target, targetID)) or word("CONTENT_TRACKING_RETRIEVING_INFO", L["Loading..."]))
    if target ~= targets.Vendor and target ~= targets.JournalEncounter then return a end
    local results = api(Enum, "ContentTrackingResult") or {}
    local result, map = call(api(C, "GetBestMapForTrackable"), kind, id, true)
    if result == results.DataPending then return a end
    if not num(map) then
        line(word("CONTENT_TRACKING_LOCATION_UNAVAILABLE", L["Location unavailable"]))
        return a
    end
    a.map = map
    local way, open = call(api(C, "IsNavigable"), kind, id)
    if way == results.Failure or (way == results.Success and open ~= true) then
        line(word("CONTENT_TRACKING_ROUTE_UNAVAILABLE", L["Route unavailable"]))
        return a
    end
    local superKind, superID = call(api(C_SuperTrack, "GetSuperTrackedContent"))
    if superKind == kind and superID == id then
        local text = str(call(api(C, "GetWaypointText"), kind, id))
        if text then line(word("OPTIONAL_QUEST_OBJECTIVE_DESCRIPTION", "%s"):format(text)) end
    end
    return a
end

function X.Collections()
    local out, C = {}, C_ContentTracking
    if call(api(ContentTrackingUtil, "IsContentTrackingEnabled")) == false then return out end
    for _, kind in ipairs(list(call(api(C, "GetCollectableSourceTypes")))) do
        for _, id in ipairs(num(kind) and list(call(api(C, "GetTrackedIDs"), kind)) or {}) do
            out[#out + 1] = num(id) and collectable(kind, id) or nil
        end
    end
    return out
end

-- Traveler's Log activities and endeavor tasks have the same shape.
local function chores(track, ids, info, nameKey)
    local out = {}
    if type(ids) ~= "table" then whole = false end
    for _, id in ipairs(list(ids)) do
        local t = num(id) and call(info, id)
        local name = type(t) == "table" and t.completed ~= true and str(t[nameKey])
        if not name and not (type(t) == "table" and t.completed == true) then whole = false end
        if name then
            local a = { id = id, track = track, what = id, title = name, objs = {} }
            for i, r in ipairs(list(t.requirementsList)) do
                local text = r.completed ~= true and str(r.requirementText)
                if r.completed ~= true and not text then whole = false end
                if text then a.objs[#a.objs + 1] = { index = i, kind = "text", text = (text:gsub(" / ", "/")) } end
            end
            out[#out + 1] = a
        end
    end
    return out
end

function X.Activities()
    local P = C_PerksActivities
    return chores("activity", api(call(api(P, "GetTrackedPerksActivities")), "trackedIDs"), api(P, "GetPerksActivityInfo"), "activityName")
end

function X.Endeavors()
    local N = C_NeighborhoodInitiative
    return chores("endeavor", api(call(api(N, "GetTrackedInitiativeTasks")), "trackedIDs"), api(N, "GetInitiativeTaskInfo"), "taskName")
end

-- ---------------------------------------------------------------------
-- The snapshot's sections, top to bottom. first: above the quests.
-- ---------------------------------------------------------------------

function X.Read(campaign, focus)
    local out = {}
    local function add(id, label, key, items, first)
        if #items > 0 then out[#out + 1] = { id = id, label = label, [key] = items, first = first } end
    end
    add("campaign", word("TRACKER_HEADER_CAMPAIGN_QUESTS", L["Campaign"]), "quests", campaign, true)
    local world = X.World(focus)
    X.timed = false
    for _, q in ipairs(world) do if q.left then X.timed = true end end
    add("world", word("TRACKER_HEADER_WORLD_QUESTS", L["World Quests"]), "quests", world)
    local bonus, label = X.Bonus(focus)
    add("bonus", label, "quests", bonus)
    local recipes = keep("recipes", X.Recipes)
    X.recipes = #recipes > 0
    add("recipes", word("PROFESSIONS_TRACKER_HEADER_PROFESSION", L["Professions"]), "tracked", recipes)
    add("collections", word("ADVENTURE_TRACKING_MODULE_HEADER_TEXT", L["Collections"]), "tracked", X.Collections())
    add("activities", word("TRACKER_HEADER_MONTHLY_ACTIVITIES", L["Traveler's Log"]), "tracked", keep("activities", X.Activities))
    add("endeavors", word("TRACKER_HEADER_INITIATIVE_TASKS", L["Endeavors"]), "tracked", keep("endeavors", X.Endeavors))
    return out
end

-- ---------------------------------------------------------------------
-- Clicks
-- ---------------------------------------------------------------------

local VIEW = {
    recipe = function() return word("PROFESSIONS_TRACKING_VIEW_RECIPE", L["View Recipe"]) end,
    activity = function() return word("OBJECTIVES_VIEW_IN_TRAVELERS_LOG", L["Open in the Traveler's Log"]) end,
    endeavor = function() return word("OBJECTIVES_VIEW_IN_ENDEAVORS_TAB", L["Open in Endeavors"]) end,
    collect = function() return word("CONTENT_TRACKING_OPEN_JOURNAL_OPTION", L["Open in the appearances list"]) end,
}

local function modified(name) return type(IsModifiedClick) == "function" and IsModifiedClick(name) == true end
local function known(a)
    return call(api(C_TradeSkillUI, "IsRecipeProfessionLearned"), a.what) == true
end
local function isKind(a, name) return a.kind ~= nil and a.kind == api(api(Enum, "ContentTrackingType"), name) end

local function linkOf(a)
    if a.track == "recipe" then return call(api(C_TradeSkillUI, "GetRecipeLink"), a.what) end
    if a.track == "activity" then return call(api(C_PerksActivities, "GetPerksActivityChatLink"), a.what) end
    if a.track == "endeavor" then return call(api(C_NeighborhoodInitiative, "GetInitiativeTaskChatLink"), a.what) end
end

function X.Untrack(a)
    if a.track == "recipe" then DUI.SafeCall(C_TradeSkillUI.SetRecipeTracked, a.what, false, a.recraft == true)
    elseif a.track == "activity" then DUI.SafeCall(C_PerksActivities.RemoveTrackedPerksActivity, a.what)
    elseif a.track == "endeavor" then DUI.SafeCall(C_NeighborhoodInitiative.RemoveTrackedInitiativeTask, a.what)
    else
        DUI.SafeCall(C_ContentTracking.StopTracking, a.kind, a.what, api(api(Enum, "ContentTrackingStopType"), "Manual") or 2)
    end
end

-- The window a tracked thing belongs to.
function X.View(a)
    if InCombatLockdown() then return DUI.ShowError(ns.Clicks.IN_COMBAT) end
    if a.track == "recipe" then
        if a.recraft then return end
        if known(a) then DUI.SafeCall(C_TradeSkillUI.OpenRecipe, a.what)
        elseif api(Professions, "InspectRecipe") then DUI.SafeCall(Professions.InspectRecipe, a.what) end
    elseif a.track == "activity" then
        if type(EncounterJournal_LoadUI) == "function" then DUI.SafeCall(EncounterJournal_LoadUI) end
        if type(MonthlyActivitiesFrame_OpenFrameToActivity) == "function" then DUI.SafeCall(MonthlyActivitiesFrame_OpenFrameToActivity, a.what) end
    elseif a.track == "endeavor" then
        if api(HousingFramesUtil, "OpenFrameToTaskID") then DUI.SafeCall(HousingFramesUtil.OpenFrameToTaskID, a.what) end
    elseif api(TransmogUtil, "OpenCollectionToItem") then
        DUI.SafeCall(TransmogUtil.OpenCollectionToItem, a.what)
    end
end

-- A collectable's click goes to where it comes from: an achievement, a recipe, or the map.
local function toSource(a)
    local targets = api(Enum, "ContentTrackingTargetType") or {}
    if a.target == targets.Achievement then return DUI.ShowAchievement(a.targetID) end
    if InCombatLockdown() then return DUI.ShowError(ns.Clicks.IN_COMBAT) end
    if a.target == targets.Profession then
        local open = api(ProfessionsUtil, "OpenProfessionFrameToRecipe")
        local shown
        if open then DUI.SafeCall(function() shown = open(a.targetID) end) end
        if not shown then
            DUI.ShowError(word("ADVENTURE_TRACKING_OPEN_PROFESSION_ERROR_TEXT", L["You don't know that profession."]))
        end
    elseif a.map and ns.Clicks.CanTurnMap() and C_Map and C_Map.OpenWorldMap then
        DUI.SafeCall(C_Map.OpenWorldMap, a.map)
    end
end

function X.Click(a, button, f)
    if button == "RightButton" then return X.Menu(a, f) end
    if modified("CHATLINK") then
        local link = linkOf(a)
        if type(link) == "string" and DUI.InsertLink(link) then return end
    end
    if DUI.Sound then DUI.Sound.Play("click") end
    if a.track == "collect" then
        if call(api(ContentTrackingUtil, "IsTrackingModifierDown")) == true then return X.Untrack(a) end
        if isKind(a, "Appearance") and modified("DRESSUP") and type(DressUpVisual) == "function" then
            return DUI.SafeCall(DressUpVisual, a.what)
        end
        return toSource(a)
    end
    if modified(a.track == "recipe" and "RECIPEWATCHTOGGLE" or "QUESTWATCHTOGGLE") then return X.Untrack(a) end
    X.View(a)
end

function X.Menu(a, f)
    local keys, text = {}, { untrack = L["Stop tracking"] }
    local view = VIEW[a.track]
    if a.track == "recipe" then
        if a.recraft or not known(a) then view = nil end
        text.untrack = word("PROFESSIONS_UNTRACK_RECIPE", text.untrack)
    elseif a.track == "collect" and not isKind(a, "Appearance") then
        view = nil
    end
    if view then keys[1], text.view = "view", view() end
    keys[#keys + 1] = "untrack"
    DUI.Widgets.OpenMenu(f, keys, text, nil, function(k)
        if k == "view" then X.View(a) else X.Untrack(a) end
    end)
end

function X.Hints(a)
    if a.track == "recipe" and a.recraft then return { L["Shift-click: stop tracking"], L["Right-click: more"] } end
    local open = a.track == "collect" and L["Click: show where it comes from"] or L["Click: open it"]
    return { open, L["Shift-click: stop tracking"], L["Right-click: more"] }
end

-- A world quest or bonus objective can be grouped up for, and so can some quests.
function X.CanGroup(id)
    return X.ON and call(api(C_LFGList, "CanCreateQuestGroup"), id) == true and type(LFGListUtil_FindQuestGroup) == "function"
end
function X.FindGroup(id)
    if InCombatLockdown() then return DUI.ShowError(ns.Clicks.IN_COMBAT) end
    DUI.Lfg.Retail.FindFor("quest", id)
end

-- ---------------------------------------------------------------------
-- The next campaign quest
-- ---------------------------------------------------------------------

-- Handing in the priority quest leaves the game with none, and it only picks a new
-- one when a quest is accepted. After a campaign quest, the next one already in the
-- tracker becomes the priority, unless something else is being followed by then.
X.NEXT_WAIT = 1       -- seconds after the hand-in, and between looks while busy

-- The quest giver may be about to offer the next one, which the game picks by itself.
-- An open map would redraw its pins from this code, and a fight has no need for it.
local function busy()
    if InCombatLockdown() or UnitExists("questnpc") or UnitExists("npc") then return true end
    return type(WorldMapFrame) == "table" and WorldMapFrame:IsShown() == true
end

-- The same campaign first, then the log's order. A quest taken off the tracker stays off.
function X.NextCampaign(campaign)
    local best, bestSame, bestIndex
    local _, _, indexOf = ns.Data.Headers()
    for id, index in pairs(indexOf) do
        if X.IsCampaign(id) and not X.Skips(id) and ql("IsFailed", id) ~= true and ns.Tracker.Shown(id) then
            local same = campaign ~= nil and num(call(api(C_CampaignInfo, "GetCampaignID"), id)) == campaign
            if not best or (same and not bestSame) or (same == bestSame and index < bestIndex) then
                best, bestSame, bestIndex = id, same, index
            end
        end
    end
    return best
end

local handedIn, looking = nil, false
local function pickNext()
    looking = false
    if busy() then
        looking = true
        C_Timer.After(X.NEXT_WAIT, pickNext)
        return
    end
    if call(api(C_SuperTrack, "IsSuperTrackingAnything")) ~= false then return end
    local id = X.NextCampaign(handedIn)
    if id then DUI.SafeCall(C_SuperTrack.SetSuperTrackedQuestID, id) end
end

function X.HandedIn(id)
    if not num(id) or not X.IsCampaign(id) then return end
    handedIn = num(call(api(C_CampaignInfo, "GetCampaignID"), id))
    if looking then return end
    looking = true
    C_Timer.After(X.NEXT_WAIT, pickNext)
end

-- ---------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------

-- true: something was added or removed, so it fades instead of popping.
X.EVENTS = { TRACKED_RECIPE_UPDATE = true, CONTENT_TRACKING_UPDATE = true, PERKS_ACTIVITIES_TRACKED_UPDATED = true,
    PERKS_ACTIVITIES_TRACKED_LIST_CHANGED = true, INITIATIVE_TASKS_TRACKED_UPDATED = true, INITIATIVE_TASKS_TRACKED_LIST_CHANGED = true,
    NEIGHBORHOOD_INITIATIVE_UPDATED = true, TRACKING_TARGET_INFO_UPDATE = false, TRACKABLE_INFO_UPDATE = false,
    BAG_UPDATE_DELAYED = false, CURRENCY_DISPLAY_UPDATE = false, GET_ITEM_INFO_RECEIVED = false,
    PERKS_ACTIVITY_COMPLETED = true, TRANSMOG_COLLECTION_SOURCE_ADDED = true, HOUSE_DECOR_ADDED_TO_CHEST = true,
    QUEST_ACCEPTED = false, QUEST_TURNED_IN = false, PLAYER_ENTERING_WORLD = false, ZONE_CHANGED_NEW_AREA = false,
    PERKS_ACTIVITIES_UPDATED = false, INITIATIVE_TASK_COMPLETED = false, INITIATIVE_COMPLETED = false }

-- Which kept lists an event makes old. The game's tracker redraws each of its
-- modules on the same ones, plus a new month's activities and a finished endeavor.
X.DROPS = {
    TRACKED_RECIPE_UPDATE = { "recipes" }, BAG_UPDATE_DELAYED = { "recipes" }, CURRENCY_DISPLAY_UPDATE = { "recipes" },
    PERKS_ACTIVITIES_TRACKED_UPDATED = { "activities" }, PERKS_ACTIVITIES_TRACKED_LIST_CHANGED = { "activities" },
    PERKS_ACTIVITY_COMPLETED = { "activities" }, PERKS_ACTIVITIES_UPDATED = { "activities" },
    INITIATIVE_TASKS_TRACKED_UPDATED = { "endeavors" }, INITIATIVE_TASKS_TRACKED_LIST_CHANGED = { "endeavors" },
    NEIGHBORHOOD_INITIATIVE_UPDATED = { "endeavors" }, INITIATIVE_TASK_COMPLETED = { "endeavors" }, INITIATIVE_COMPLETED = { "endeavors" },
    PLAYER_ENTERING_WORLD = { "recipes", "activities", "endeavors" }, ZONE_CHANGED_NEW_AREA = { "recipes", "activities", "endeavors" },
}

local function sound(name)
    local id = api(SOUNDKIT, name)
    if id then PlaySound(id) end
end

local function has(ids, id)
    for _, v in ipairs(list(ids)) do if v == id then return true end end
    return false
end

-- Collected: the game's tracker stops tracking it by itself.
local function collected(name, id)
    local kind, C = api(api(Enum, "ContentTrackingType"), name), C_ContentTracking
    if not (kind and num(id) and has(call(api(C, "GetTrackedIDs"), kind), id)) then return end
    DUI.SafeCall(C.StopTracking, kind, id, api(api(Enum, "ContentTrackingStopType"), "Collected") or 1)
    sound("CONTENT_TRACKING_OBJECTIVE_TRACKING_END")
end

function X.OnEvent(event, a, b)
    for _, id in ipairs(X.DROPS[event] or {}) do kept[id] = nil end
    if event == "BAG_UPDATE_DELAYED" or event == "CURRENCY_DISPLAY_UPDATE" then
        if not X.recipes then return end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        if not X.missing then return end
    elseif event == "TRANSMOG_COLLECTION_SOURCE_ADDED" then
        return collected("Appearance", a)
    elseif event == "HOUSE_DECOR_ADDED_TO_CHEST" then
        return collected("Decor", b)
    elseif event == "PERKS_ACTIVITY_COMPLETED" then
        if has(api(call(api(C_PerksActivities, "GetTrackedPerksActivities")), "trackedIDs"), a) then
            sound("TRADING_POST_UI_COMPLETING_ACTIVITIES")
        end
    elseif event == "QUEST_TURNED_IN" then
        return X.HandedIn(a)
    elseif event == "QUEST_ACCEPTED" then
        -- Walking into a world quest or bonus objective has its own sound.
        if num(a) and ql("IsQuestTask", a) == true and ql("IsQuestBounty", a) ~= true then
            sound(X.IsWorld(a) and "UI_WORLDQUEST_START" or "UI_SCENARIO_STAGE_END")
        end
        return
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        local t = call(api(C_NeighborhoodInitiative, "GetTrackedInitiativeTasks"))
        if #list(api(t, "trackedIDs")) > 0 then call(api(C_NeighborhoodInitiative, "RequestNeighborhoodInitiativeInfo")) end
        return
    end
    if X.EVENTS[event] then ns.Tracker.reasons.fold = true end
    ns.Tracker.Queue(true, true, true)
end

-- World quests lose a minute at a time: a look now and then, only while one shows.
local ticks = 0
function X.Tick()
    if not X.timed then return end
    ticks = ticks + 1
    if ticks < X.CHECK then return end
    ticks = 0
    ns.Tracker.Queue(true, true, true)
end

function X.Enable()
    if not X.ON then return end
    X.listening = true
    for e in pairs(X.EVENTS) do DUI.RegisterEvent(e, function(event, ...) X.OnEvent(event, ...) end) end
end
