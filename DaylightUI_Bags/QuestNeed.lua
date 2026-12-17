-- Quest items no quest still needs: a starter whose quest is already done, or a
-- quest item none of the quests in the log asks for. The bag fades these and
-- marks them with a check, the tooltip says so, and the search word "done"
-- finds them. Nothing is ever sold or destroyed for it.
--
-- What a quest needs comes from two places. The game's own list of the items a
-- quest owns (what abandoning it would destroy, GetAbandonQuestItems), and the
-- quest's objective lines, which name the items to collect ("Murloc Fin: 3/8").
-- An item either of them names is still needed.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L
local isSecret = DUI.IsSecret

local Need = {}
ns.QuestNeed = Need

Need.BIND_QUEST = Enum and Enum.ItemBind and Enum.ItemBind.Quest or 4
Need.TIP_ICON = "|T" .. DUI.MEDIA .. "ui-check.png:12:12|t "

-- Items handed in for reputation over and over. The hand-ins are repeatable and
-- rarely in the log, so no quest there asking for one doesn't make it a leftover.
Need.KEEP = {
    [12840] = true,    -- Minion's Scourgestone
    [12841] = true,    -- Invader's Scourgestone
    [12843] = true,    -- Corruptor's Scourgestone
}

local owned, lines = {}, {}
local dirty, builtFor = true, nil

local function QL(name)
    local api = C_QuestLog
    local fn = type(api) == "table" and api[name]
    return type(fn) == "function" and fn or nil
end

-- How many quests the log holds, plain, or nil while unknown.
local function questCount()
    local count = QL("GetNumQuestLogEntries")
    if not count then return nil end
    local _, quests = count()
    return type(quests) == "number" and not isSecret(quests) and quests or nil
end

-- Reads what every quest in the log needs. Asking the game for a quest's items
-- means picking it as the quest to abandon (the game's own steps,
-- QuestMapQuestOptions_AbandonQuest), so the quest picked before is put back:
-- if the game's "Abandon?" box is open, accepting it still abandons the quest
-- the player chose.
function Need.Rebuild()
    wipe(owned)
    wipe(lines)
    dirty = false
    builtFor = questCount()
    local count, getInfo, objectives = QL("GetNumQuestLogEntries"), QL("GetInfo"), QL("GetQuestObjectives")
    if not (count and getInfo) then return end
    local select, setAbandon, items = QL("SetSelectedQuest"), QL("SetAbandonQuest"), QL("GetAbandonQuestItems")
    local getSelected, getAbandon = QL("GetSelectedQuest"), QL("GetAbandonQuest")
    local canAsk = select and setAbandon and items and getSelected and true or false
    local selected = canAsk and getSelected() or nil
    local abandoning = canAsk and getAbandon and getAbandon() or nil
    local entries = count()
    for i = 1, type(entries) == "number" and entries or 0 do
        local info = getInfo(i)
        local id = type(info) == "table" and not info.isHeader and info.questID or nil
        if type(id) == "number" and not isSecret(id) and id > 0 then
            for _, o in ipairs(objectives and objectives(id) or {}) do
                if type(o) == "table" and type(o.text) == "string" and o.text ~= "" then lines[#lines + 1] = o.text end
            end
            if canAsk then
                select(id)
                setAbandon()
                for _, item in ipairs(items() or {}) do
                    if type(item) == "number" then owned[item] = true end
                end
            end
        end
    end
    if canAsk then
        if type(abandoning) == "number" and abandoning > 0 then
            select(abandoning)
            setAbandon()
        end
        if type(selected) == "number" then select(selected) end
    end
end

-- The log changed: read it again the next time a slot asks.
function Need.Forget() dirty = true end

-- Whether the quest log holds a different number of quests than the last read
-- (the log arrives a moment after login, after the bag first filled).
function Need.Stale()
    return dirty or questCount() ~= builtFor
end

-- True when the item in a slot is a quest item no quest still needs. quest is
-- the slot's GetContainerItemQuestInfo, bindType the item's bind type, name its
-- name. Anything not yet known reads as needed.
function Need.Done(itemID, name, quest, bindType)
    if DUI:Get("Bags", "questDone") == false then return false end
    if type(itemID) ~= "number" or isSecret(itemID) then return false end
    if Need.KEEP[itemID] then return false end
    local q = type(quest) == "table" and quest or nil
    local starts = q and q.questID
    if type(starts) == "number" and not isSecret(starts) then
        if q.isActive == true then return false end
        local done = QL("IsQuestFlaggedCompleted")
        return done ~= nil and done(starts) == true
    end
    if not ((q and q.isQuestItem == true) or bindType == Need.BIND_QUEST) then return false end
    if Need.Stale() then Need.Rebuild() end
    if owned[itemID] then return false end
    if type(name) ~= "string" or name == "" or isSecret(name) then return false end
    for _, text in ipairs(lines) do
        if string.find(text, name, 1, true) then return false end
    end
    return true
end

-- The same answer for a slot.
function Need.At(bag, slot, info, quest)
    if not info or ns.Saved.Is(bag) then return false end
    if type(quest) ~= "table" and C_Container.GetContainerItemQuestInfo then
        quest = C_Container.GetContainerItemQuestInfo(bag, slot)
    end
    local name, bindType = info.itemName, nil
    local item = info.hyperlink or info.itemID
    if item and C_Item and C_Item.GetItemInfo then
        local n, _, _, _, _, _, _, _, _, _, _, _, _, b = C_Item.GetItemInfo(item)
        name, bindType = name or n, b
    end
    if not name and type(info.hyperlink) == "string" then name = string.match(info.hyperlink, "%[(.-)%]") end
    return Need.Done(info.itemID, name, quest, bindType)
end

-- The tooltip line, for any item tooltip whose owner is a bag slot.
function Need.OnTip(tip, data)
    if tip ~= GameTooltip or type(data) ~= "table" then return end
    local owner = tip.GetOwner and tip:GetOwner()
    if not (type(owner) == "table" and owner.dluiQuestDone) then return end
    if type(data.id) ~= "number" or isSecret(data.id) or owner.dluiQuestDone ~= data.id then return end
    local c = DUI.Style.INK.GOOD
    -- No Show here: this runs as one of the item's post-calls, and the game
    -- shows the tooltip after all of them (see Saved.OnTip).
    tip:AddLine(Need.TIP_ICON .. L["No quest you have needs this."], c[1], c[2], c[3])
end

local hooked = false
function Need.Register()
    if not hooked then
        hooked = DUI.Tips.OnFill("Item", function(tip, data) DUI.SafeCall(Need.OnTip, tip, data) end)
    end
    for _, event in ipairs({ "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }) do
        DUI.RegisterEvent(event, Need.Forget)
    end
    -- The log reaches the client a moment after login, often after the bag first
    -- filled: when its size no longer matches the last read, every slot fills
    -- again once (the next frame). It fires often, so it only compares a count.
    local pending = false
    DUI.RegisterEvent("QUEST_LOG_UPDATE", function()
        if pending or dirty or questCount() == builtFor then return end
        dirty, pending = true, true
        C_Timer.After(0, function()
            pending = false
            if ns.FillAll then ns.FillAll() end
        end)
    end)
end
