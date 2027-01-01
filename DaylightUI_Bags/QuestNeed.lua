-- Quest items no quest still needs: a starter whose quest is already done, or a
-- quest item none of the quests in the log asks for. The bag fades these and
-- marks them with a check, the tooltip says so, and the search word "done"
-- finds them. Nothing is ever sold or destroyed for it.
--
-- An item belongs to a quest in the log when any of these says so: the game's list
-- of what abandoning the quest would destroy (GetAbandonQuestItems), the item
-- button the tracker shows for it, its objective lines ("Murloc Fin: 3/8"), or its
-- own text. No single one knows every item: one you're given to use is often
-- missing from the objectives. Anything still in doubt reads as needed.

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
local waiting = {}            -- quests in the log whose data hasn't reached the client yet
local known = {}              -- items already checked against a read made while they were here
local fresh = false           -- the log was read this frame
local settle, said = 0, false -- re-reads left after a new quest; whether anything was called done

-- A new quest's items and text can come a moment after it's accepted.
Need.SETTLE = 2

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

local function addLine(text)
    if type(text) == "string" and not isSecret(text) and text ~= "" then lines[#lines + 1] = string.lower(text) end
end

-- What the quest at a log index needs, apart from the list for abandoning it.
local function readQuest(id, index, objectives)
    for _, o in ipairs(objectives and objectives(id) or {}) do
        if type(o) == "table" then addLine(o.text) end
    end
    if type(GetQuestLogQuestText) == "function" then
        local story, goal = GetQuestLogQuestText(index)
        addLine(story)
        addLine(goal)
    end
    if type(GetQuestLogSpecialItemInfo) == "function" then
        local link = GetQuestLogSpecialItemInfo(index)
        local item = type(link) == "string" and not isSecret(link) and tonumber(string.match(link, "item:(%d+)"))
        if item then owned[item] = true end
    end
end

-- Reads what every quest in the log needs. Asking the game for a quest's items
-- means picking it as the quest to abandon (the game's own steps,
-- QuestMapQuestOptions_AbandonQuest), so the quest picked before is put back:
-- if the game's "Abandon?" box is open, accepting it still abandons the quest
-- the player chose.
function Need.Rebuild()
    wipe(owned)
    wipe(lines)
    wipe(waiting)
    dirty = false
    builtFor = questCount()
    if not fresh then
        fresh = true
        C_Timer.After(0, function() fresh = false end)
    end
    -- Picking quests below may fire QUEST_LOG_UPDATE: it mustn't ask for another read.
    local left = settle
    settle = 0
    local count, getInfo, objectives = QL("GetNumQuestLogEntries"), QL("GetInfo"), QL("GetQuestObjectives")
    if not (count and getInfo) then
        settle = left
        return
    end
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
            readQuest(id, info.questLogIndex or i, objectives)
            -- A hidden quest is the game's own bookkeeping and may never load.
            if not info.isHidden and type(HaveQuestData) == "function" and HaveQuestData(id) == false then
                waiting[id] = true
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
    settle = left
end

-- The log changed: read it again the next time a slot asks.
function Need.Forget()
    dirty, said = true, false
    wipe(known)
end

-- Whether a quest the last read was missing has its data now.
local function arrived()
    for id in pairs(waiting) do
        if HaveQuestData(id) ~= false then return true end
    end
    return false
end

-- Whether the quest log holds a different number of quests than the last read
-- (the log arrives a moment after login, after the bag first filled).
function Need.Stale()
    return dirty or questCount() ~= builtFor
end

-- Whether a quest in the log needs the item, or might.
local function needed(itemID, name)
    if Need.Stale() then Need.Rebuild() end
    if owned[itemID] then return true end
    -- A quest can hand over an item long after it was accepted, with no quest event.
    -- So an item not seen since the last read has the log read once more.
    if not known[itemID] then
        known[itemID] = true
        if not fresh then Need.Rebuild() end
        if owned[itemID] then return true end
    end
    if next(waiting) then return true end
    if type(name) ~= "string" or isSecret(name) or name == "" then return true end
    name = string.lower(name)
    for _, text in ipairs(lines) do
        if string.find(text, name, 1, true) then return true end
    end
    return false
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
        local done, again = QL("IsQuestFlaggedCompleted"), QL("IsRepeatableQuest")
        if not (done and done(starts) == true) then return false end
        if again and again(starts) then return false end
    -- The slot's isQuestItem isn't enough: tokens, idols and marks of honor are in
    -- the game's Quest item class too, and are kept for hand-ins or for their use.
    elseif bindType ~= Need.BIND_QUEST then
        return false
    end
    if needed(itemID, name) then return false end
    said = true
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
    DUI.RegisterEvent("QUEST_ACCEPTED", function()
        Need.Forget()
        settle = Need.SETTLE
    end)
    DUI.RegisterEvent("QUEST_REMOVED", Need.Forget)
    DUI.RegisterEvent("QUEST_TURNED_IN", Need.Forget)
    -- The log reaches the client a moment after login, often after the bag first
    -- filled: when its size no longer matches the last read, every slot fills
    -- again once (the next frame). The same when a quest it was waiting for has
    -- loaded, and a few times after a new quest if something is marked. It fires
    -- often, so it only compares a count otherwise.
    local pending = false
    DUI.RegisterEvent("QUEST_LOG_UPDATE", function()
        if pending or dirty then return end
        if questCount() == builtFor and not arrived() then
            if settle <= 0 or not said then return end
            settle = settle - 1
        end
        dirty, pending = true, true
        C_Timer.After(0, function()
            pending = false
            if ns.FillAll then ns.FillAll() end
        end)
    end)
end
