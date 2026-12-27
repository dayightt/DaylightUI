-- What retail's own quest tracker reads, for the tests of Daylight UI's: a dungeon,
-- a Mythic+ key, a delve or any scenario, world quests and bonus objectives, and
-- the other things retail tracks. SW.world(spec) is stub.Load's "before", on top of
-- questworld. Tests change SW.state and fire the client's events.
--   scenario = { name, type, stage, stages, title, desc, criteria = {...}, weighted,
--                spells, widgets = { { type, info } }, id, flags }
--   key = { level, affixes, limit, elapsed, deaths, lost, charged }
--   tasks = { [id] = { name, world, inArea, onMap, minutes, objs, watched, complete } }
local stub = require("stub")
local QW = require("questworld")

local SW = {}
local function S() return SW.state end
local function record(kind, value) table.insert(QW.state.calls, { kind = kind, value = value }) end

SW.TYPES = { CHALLENGE_MODE = 1, PROVING_GROUNDS = 2, USE_DUNGEON_DISPLAY = 3, WARFRONT = 4 }
SW.WIDGET = { StatusBar = 2, ScenarioHeaderTimer = 20, ScenarioHeaderDelves = 29 }
local NAMES = { "C_ScenarioInfo", "C_Scenario", "C_ChallengeMode", "C_UIWidgetManager", "C_TaskQuest", "C_TradeSkillUI", "C_PerksActivities",
    "C_NeighborhoodInitiative", "C_QuestInfoSystem", "C_DelvesUI", "C_MawBuffs", "C_LFGList", "GetWorldElapsedTimers", "GetWorldElapsedTime",
    "GetTasksTable", "GetTaskInfo", "GetQuestObjectiveInfo", "ScenarioTimerFrame", "GetInstanceInfo", "IsInInstance", "LFGListUtil_FindQuestGroup",
    "LFGListUtil_FindScenarioGroup", "GetServerTime" }

function SW.world(spec)
    local quests = QW.world(spec.quests and { quests = spec.quests, achievements = spec.achievements, zone = spec.zone } or { quests = {} })
    return function()
        quests()
        SW.state = spec
        local old = {}
        for _, n in ipairs(NAMES) do old[n] = _G[n] end
        stub.onReset = stub.onReset or {}
        stub.onReset[#stub.onReset + 1] = function()
            for _, n in ipairs(NAMES) do _G[n] = old[n] end
            for k in pairs(SW.TYPES) do _G["LE_SCENARIO_TYPE_" .. k] = nil end
            _G.SCENARIO_FLAG_SUPRESS_STAGE_TEXT = nil
        end
        for k, v in pairs(SW.TYPES) do _G["LE_SCENARIO_TYPE_" .. k] = v end
        _G.SCENARIO_FLAG_SUPRESS_STAGE_TEXT = 8
        Enum.WorldElapsedTimerTypes = { None = 0, ChallengeMode = 1, ProvingGround = 2 }
        Enum.UIWidgetVisualizationType = SW.WIDGET
        Enum.QuestClassification = { Important = 0, Campaign = 2, Normal = 7 }
        Enum.CraftingReagentType = { Modifying = 0, Basic = 1 }
        Enum.ContentTrackingType = { Appearance = 0, Mount = 1, Achievement = 2, Decor = 3 }
        Enum.ContentTrackingStopType = { Invalidated = 0, Collected = 1, Manual = 2 }
        Enum.ContentTrackingTargetType = { JournalEncounter = 0, Vendor = 1, Achievement = 2, Profession = 3 }
        Enum.ContentTrackingResult = { Success = 0, DataPending = 1, Failure = 2 }
        local function sc() return S().scenario end
        local function criteria(c)
            return c and { description = c.text, criteriaType = 0, completed = c.done == true, quantity = c.have or 0, totalQuantity = c.need or 0,
                flags = 0, assetID = 0, criteriaID = c.id or 0, duration = c.duration or 0, elapsed = c.elapsed or 0, failed = c.failed == true,
                isWeightedProgress = c.weighted == true, isFormatted = c.formatted == true, quantityString = c.raw and (c.raw .. "%") or "" }
        end
        _G.C_ScenarioInfo = {
            GetScenarioInfo = function()
                local c = sc()
                if not c then return end
                return { name = c.name, currentStage = c.stage or 1, numStages = c.stages or 1, flags = c.flags or 0, isComplete = false,
                    xp = c.xp or 0, money = c.money or 0, type = c.type or 0, area = "", uiTextureKit = 0, scenarioID = c.id or 1 }
            end,
            GetScenarioStepInfo = function(step)
                local c = sc()
                if step and c then c = (c.bonus or {})[step] end
                if not c then return end
                return { title = c.title or "", description = c.desc or "", numCriteria = #(c.criteria or {}), stepFailed = c.failed == true,
                    isBonusStep = step ~= nil, isForCurrentStepOnly = false, shouldShowBonusObjective = step ~= nil, spells = c.spells or {},
                    weightedProgress = c.weighted, rewardQuestID = 0, widgetSetID = c.widgets and 900 or nil, stepID = 1 }
            end,
            GetCriteriaInfo = function(i) return sc() and criteria((sc().criteria or {})[i]) end,
            GetCriteriaInfoByStep = function(step, i) return criteria(sc().bonus[step].criteria[i]) end,
            GetDisplayInfo = function() return { startSoundKitID = 777 } end,
            -- spec.pull[unit] = the forces that enemy is worth, in the same raw numbers as the total.
            GetUnitCriteriaProgressValues = function(unit)
                local v = (S().pull or {})[unit]
                if v then return v, 1, "1%" end
            end,
            IsTieredEntranceScenario = function() return sc() ~= nil and sc().powers ~= nil end,
            GetTieredEntranceActiveSpells = function() return sc() and sc().powers end,
        }
        _G.C_Scenario = {
            IsInScenario = function() return sc() ~= nil end,
            ShouldShowCriteria = function() return true end,
            GetBonusSteps = function()
                local out = {}
                for i in ipairs(sc() and sc().bonus or {}) do out[i] = i end
                return out
            end,
            GetSupersededObjectives = function() return {} end,
            GetBonusStepRewardQuestID = function() return 0 end,
            GetProvingGroundsInfo = function() local p = S().proving; if p then return p.medal, p.wave, p.waves, p.limit end return 0, 0, 0, 0 end,
        }
        _G.C_ChallengeMode = {
            GetActiveChallengeMapID = function() return S().key and 500 or nil end,
            GetMapUIInfo = function() return "Windrunner Spire", 500, S().key and S().key.limit or 0 end,
            GetActiveKeystoneInfo = function() local k = S().key or {}; return k.level or 0, k.affixes or {}, k.charged ~= false end,
            GetDeathCount = function() local k = S().key or {}; return k.deaths or 0, k.lost or 0 end,
            GetAffixInfo = function(id) return "Affix " .. id, "It hurts.", 1000 + id end,
        }
        -- Moves with the key's clock, whose deaths add time nobody lived through.
        _G.GetServerTime = function()
            local k = S().key or {}
            local gone = type(k.elapsed) == "number" and k.elapsed or 0
            return S().serverTime or 1766700000 + gone - (k.lost or 0)
        end
        _G.GetWorldElapsedTimers = function() if S().key or S().proving then return 1 end end
        _G.GetWorldElapsedTime = function()
            if S().key then return 1, S().key.elapsed or 0, 1 end
            if S().proving then return 1, S().proving.elapsed or 0, 2 end
            return 0, 0, 0
        end
        _G.GetInstanceInfo = function() return S().instance or "Eastern Kingdoms", S().instance and "party" or "none", 0, "", 5, 0, false, S().instance and 1 or 0 end
        _G.IsInInstance = function() return S().instance ~= nil, S().instance and "party" or "none" end
        local function widget(id) return ((sc() and sc().widgets) or S().zoneWidgets or {})[id] end
        local function info(id) local w = widget(id); return w and w.info end
        _G.C_UIWidgetManager = {
            GetAllWidgetsBySetID = function(set)
                local out = {}
                local all = set == 900 and sc() and sc().widgets or set == 7 and S().zoneWidgets or {}
                for i, w in ipairs(all) do out[i] = { widgetID = i, widgetType = SW.WIDGET[w.type] } end
                return out
            end,
            GetObjectiveTrackerWidgetSetID = function() return 7 end,
            GetScenarioHeaderDelvesWidgetVisualizationInfo = info,
            GetScenarioHeaderTimerWidgetVisualizationInfo = info,
            GetStatusBarWidgetVisualizationInfo = info,
        }
        _G.C_DelvesUI = { HasActiveTale = function() return false end }
        _G.C_MawBuffs = { HasAnyMawBuffs = function() return false end }
        _G.C_LFGList = { CanCreateScenarioGroup = function() return S().canGroup == true end, CanCreateQuestGroup = function() return S().canGroup == true end }
        _G.LFGListUtil_FindQuestGroup = function(id) record("findGroup", id) end
        _G.LFGListUtil_FindScenarioGroup = function(id) record("findScenario", id) end
        -- Tasks: a world quest or bonus objective is a quest of its own, in no watch list
        -- until a world quest is tracked.
        local tasks = function() return S().tasks or {} end
        _G.GetTasksTable = function()
            local out = {}
            for id, t in pairs(tasks()) do if t.inArea then out[#out + 1] = id end end
            table.sort(out)
            return out
        end
        _G.GetTaskInfo = function(id) local t = tasks()[id]; if t then return t.inArea == true, t.onMap == true, #(t.objs or {}), t.name, t.objective == true end end
        _G.GetQuestObjectiveInfo = function(id, i)
            local o = tasks()[id] and tasks()[id].objs[i]
            if o then return o.text, o.type or "monster", o.done == true, o.have or 0, o.need or 0 end
        end
        local QL = C_QuestLog
        QL.IsWorldQuest = function(id) return tasks()[id] ~= nil and tasks()[id].world == true end
        QL.IsQuestTask = function(id) return tasks()[id] ~= nil end
        QL.IsQuestBounty = function() return false end
        QL.IsQuestDisabledForSession = function() return false end
        QL.IsThreatQuest = function() return false end
        QL.GetQuestWatchType = function(id) if tasks()[id] then return tasks()[id].watched and 1 or nil end return 0 end
        local function worldWatches()
            local out = {}
            for id, t in pairs(tasks()) do if t.watched then out[#out + 1] = id end end
            table.sort(out)
            return out
        end
        QL.GetNumWorldQuestWatches = function() return #worldWatches() end
        QL.GetQuestIDForWorldQuestWatchIndex = function(i) return worldWatches()[i] end
        QL.RemoveWorldQuestWatch = function(id) record("unwatchWorld", id); tasks()[id].watched = nil; return true end
        _G.C_TaskQuest = {
            GetQuestTimeLeftMinutes = function(id) return tasks()[id] and tasks()[id].minutes end,
            GetQuestZoneID = function() return 84 end,
            GetQuestInfoByQuestID = function(id) return tasks()[id] and tasks()[id].name end,
        }
        _G.C_QuestInfoSystem = {
            GetQuestClassification = function(id) return (S().campaign or {})[id] and 2 or 7 end,
            GetQuestRewardCurrencies = function() return {} end,
        }
        _G.C_TradeSkillUI = {
            GetRecipesTracked = function(recraft) return (recraft and S().recrafts or not recraft and S().recipes) or {} end,
            GetRecipeSchematic = function(id)
                return { recipeID = id, name = "Recipe " .. id, reagentSlotSchematics = {
                    { reagents = { { itemID = 11 }, { itemID = 12 } }, reagentType = 1, variableQuantities = {}, quantityRequired = 8, required = true },
                    { reagents = { { itemID = 13 } }, reagentType = 0, variableQuantities = {}, quantityRequired = 1, required = true, slotInfo = { slotText = "Spark" } },
                    { reagents = { { itemID = 14 } }, reagentType = 2, variableQuantities = {}, quantityRequired = 1, required = false } } }
            end,
            IsRecipeProfessionLearned = function() return true end,
            OpenRecipe = function(id) record("recipe", id) end,
            SetRecipeTracked = function(id) record("untrackRecipe", id) end,
        }
        -- Put back after, or the next test file finds every item named "Item 1".
        local count, name = C_Item.GetItemCount, C_Item.GetItemNameByID
        stub.onReset = stub.onReset or {}
        table.insert(stub.onReset, function() C_Item.GetItemCount, C_Item.GetItemNameByID = count, name end)
        C_Item.GetItemCount = function(id) return (S().bags or {})[id] or 0 end
        C_Item.GetItemNameByID = function(id) return "Item " .. id end
        _G.C_PerksActivities = {
            GetTrackedPerksActivities = function() return { trackedIDs = S().activities or {} } end,
            GetPerksActivityInfo = function(id)
                return { ID = id, activityName = "Activity " .. id, completed = false,
                    requirementsList = { { requirementText = "Win 2 / 5 battles", completed = false }, { requirementText = "Login", completed = true } } }
            end,
            RemoveTrackedPerksActivity = function(id) record("untrackActivity", id) end,
        }
        _G.C_NeighborhoodInitiative = {
            GetTrackedInitiativeTasks = function() return { trackedIDs = S().endeavors or {} } end,
            GetInitiativeTaskInfo = function(id) return { ID = id, taskName = "Endeavor " .. id, completed = false, requirementsList = {} } end,
            RequestNeighborhoodInitiativeInfo = function() record("initiative", true) end,
        }
        local C = C_ContentTracking
        local achievements = C.GetTrackedIDs
        C.GetTrackedIDs = function(kind)
            if kind == 2 then return achievements(kind) end
            return kind == 0 and S().appearances or {}
        end
        C.GetCollectableSourceTypes = function() return { 0, 1, 3 } end
        C.GetCurrentTrackingTarget = function(_, id) return 1, id + 1 end
        C.GetTitle = function(_, id) return "Look " .. id end
        C.GetObjectiveText = function() return "Sold by Vendor" end
        C.GetBestMapForTrackable = function() return 0, 84 end
        C.IsNavigable = function() return 0, true end
        C.StopTracking = function(kind, id) record("stop" .. kind, id) end
        _G.ScenarioTimerFrame = CreateFrame("Frame", "ScenarioTimerFrame")
        ScenarioTimerFrame:RegisterEvent("CHALLENGE_MODE_START")
        ScenarioTimerFrame:SetScript("OnEvent", function(f) f:Show() end)
        ScenarioTimerFrame:Hide()
        function GameTooltip:SetSpellByID(id) self.spell = id end
        if spec.also then spec.also() end
    end
end

SW.KEY = { level = 12, affixes = { 9, 10, 147 }, limit = 1980, elapsed = 858, deaths = 3, lost = 45 }
function SW.dungeon(key)
    return { name = "Windrunner Spire", type = key and SW.TYPES.CHALLENGE_MODE or SW.TYPES.USE_DUNGEON_DISPLAY, title = "Defeat the bosses",
        desc = "Clear the spire.", criteria = {
            { text = "Emberdawn", have = 1, need = 1, done = true }, { text = "Derelict Duo", have = 1, need = 1, done = true },
            { text = "Commander Kroluk", need = 1 }, { text = "The Restless Heart", need = 1 },
            key and { text = "Enemy Forces", weighted = true, have = 68, need = 340, raw = 232 } or nil } }
end
function SW.delve()
    return { name = "Collegiate Calamity", stage = 2, stages = 3, title = "The Lecture Hall", desc = "Save them.", powers = { 501, 502 },
        criteria = { { text = "Students rescued", have = 3, need = 6 } },
        widgets = { { type = "ScenarioHeaderDelves", info = { shownState = 1, headerText = "Collegiate Calamity", tierText = "8",
            currencies = { { iconFileID = 5, text = "3", tooltip = "Lives left" } }, spells = {} } } } }
end

return SW
