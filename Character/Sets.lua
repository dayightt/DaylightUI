-- The equipment sets panel. It opens beside the character window, lists the
-- picked set's gear and shows it on the model. The two menus on top pick a set
-- and make or change one. The game does the saving and swapping through its
-- equipment set API.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
local L = DUI.L
local Style = DUI.Style

local Sets = {}
ns.Sets = Sets

Sets.NAME = "DaylightUICharacterSets"
Sets.W = 300
Sets.GAP = 6            -- between the character window and the panel
Sets.ROW_TOP = 6        -- the menus under the header
Sets.ROW_H = 26
Sets.EDIT_W = 84
Sets.MENU_W = 240
Sets.SEP = "  ·  "
Sets.NO_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
Sets.ICON_SLOTS = { 5, 1, 16 }   -- a new set takes its icon from the chest, else the head or weapon
-- What the game's GetItemIDs says for a slot of a set in place of an item.
Sets.EMPTY, Sets.IGNORED = 0, 1
Sets.NEW_LEAVES = { 4, 19 }   -- the shirt and the tabard
Sets.STEP = 0.15        -- seconds between two items moved to or from the bank
Sets.SETTLE = 0.5       -- after the last one, so a double click never sends them back

local function api() return type(C_EquipmentSet) == "table" and C_EquipmentSet or nil end

local function refuse(text)
    if text and UIErrorsFrame and UIErrorsFrame.AddExternalErrorMessage then
        UIErrorsFrame:AddExternalErrorMessage(text)
    end
end

-- ---------------------------------------------------------------------
-- Reading sets
-- ---------------------------------------------------------------------

local function bankType() return Enum and Enum.BankType and Enum.BankType.Character end

-- Standing at a banker that opens your character's bank.
function Sets.AtBank()
    local B = C_Bank
    return Sets.banking == true and bankType() ~= nil and type(B) == "table" and type(B.CanViewBank) == "function"
        and B.CanViewBank(bankType()) == true
end

-- The character bank's containers, none away from a banker.
function Sets.BankTabs()
    local out = {}
    if not Sets.AtBank() or type(C_Bank.FetchPurchasedBankTabData) ~= "function" then return out end
    for _, tab in ipairs(C_Bank.FetchPurchasedBankTabData(bankType()) or {}) do
        if type(tab.ID) == "number" then out[#out + 1] = tab.ID end
    end
    return out
end

function Sets.Status(worn, lost)
    if worn then return L["Wearing it"] end
    if (lost or 0) == 1 then return L["1 item is missing"] end
    if (lost or 0) > 1 then return string.format(L["%d items are missing"], lost) end
    return L["Ready@@set"]
end

function Sets.Ids()
    local C = api()
    return C and type(C.GetEquipmentSetIDs) == "function" and C.GetEquipmentSetIDs() or {}
end

local slots
local function slotKeys()
    if slots then return slots end
    slots = ns.Gear.Keys()
    return slots
end

-- The item's own spot for the game's modified clicks (Ctrl tries on its own look),
-- as the game's bag and gear buttons pass it. nil for the bank or a missing item.
function Sets.Location(e)
    local IL = _G.ItemLocation
    if type(IL) ~= "table" then return nil end
    if e.where == "worn" and e.wornIn and type(IL.CreateFromEquipmentSlot) == "function" then
        return IL:CreateFromEquipmentSlot(e.wornIn)
    end
    if e.where == "bags" and e.bag and e.bagSlot and type(IL.CreateFromBagAndSlot) == "function" then
        return IL:CreateFromBagAndSlot(e.bag, e.bagSlot)
    end
end

local function scan(into, bag)
    local Ct = C_Container
    for bagSlot = 1, Ct.GetContainerNumSlots(bag) or 0 do
        local id = Ct.GetContainerItemID(bag, bagSlot)
        if type(id) == "number" then
            local list = into[id] or {}
            into[id] = list
            list[#list + 1] = { bag, bagSlot }
        end
    end
end

-- Where your gear is right now, gathered once per read: every worn slot's item
-- and every bag slot (at a banker, bank slot) holding each item id. A set's items are found in it by id.
-- C_EquipmentSet.GetItemLocations is never called: on some sets it crashed the
-- client outright ("stack overwrite detected"), and the game's own equipment
-- manager never calls it either.
local function gearNow(ids, name)
    local now = { name = name, wants = ids, worn = {}, bags = {}, bank = {}, taken = {} }
    for _, key in ipairs(slotKeys()) do
        local slot = ns.Gear.SlotId(key)
        local id = slot and type(GetInventoryItemID) == "function" and GetInventoryItemID("player", slot)
        if type(id) == "number" and id > Sets.IGNORED then now.worn[slot] = id end
    end
    local Ct = C_Container
    if type(Ct) == "table" and type(Ct.GetContainerNumSlots) == "function" and type(Ct.GetContainerItemID) == "function" then
        for bag = 0, NUM_BAG_SLOTS or 4 do scan(now.bags, bag) end
        for _, tab in ipairs(Sets.BankTabs()) do scan(now.bank, tab) end
    end
    return now
end

-- The game's word on whether the item in a slot belongs to this set. Two items
-- "of the Bear" and "of the Monkey" share an item id, so the id can't tell.
local function inSet(name, bag, bagSlot)
    local ask = C_Container.GetContainerItemEquipmentSetInfo
    if type(ask) ~= "function" or not name then return false end
    local yes, names = ask(bag, bagSlot)
    return yes == true and type(names) == "string" and (", " .. names .. ", "):find(", " .. name .. ", ", 1, true) ~= nil
end

-- The next free slot of these holding the item, the set's own one first.
local function take(now, list)
    local best
    for _, at in ipairs(list or {}) do
        if not now.taken[at[1] .. ":" .. at[2]] then
            if inSet(now.name, at[1], at[2]) then best = at; break end
            best = best or at
        end
    end
    if not best then return nil end
    now.taken[best[1] .. ":" .. best[2]] = true
    local link = type(C_Container.GetContainerItemLink) == "function" and C_Container.GetContainerItemLink(best[1], best[2]) or nil
    return best, link
end

-- In the bank: the game's own count with the bank, less the one without it.
local function inBank(itemID)
    local count = C_Item and C_Item.GetItemCount
    if type(count) ~= "function" then return false end
    return (count(itemID, true) or 0) > (count(itemID) or 0)
end

-- Where a set's item is right now, and its link when it's on you or in a bag.
-- Its own slot first, then another worn slot (a ring on the other finger) that
-- isn't already wearing its own set item, then a bag; each worn slot and bag
-- slot counts for one item only, so a pair of the same ring finds both.
local function locate(now, slot, itemID)
    if now.worn[slot] == itemID and not now.taken[slot] then
        now.taken[slot] = true
        return "worn", GetInventoryItemLink("player", slot), slot
    end
    for _, key in ipairs(slotKeys()) do
        local other = ns.Gear.SlotId(key)
        if other and now.worn[other] == itemID and now.wants[other] ~= itemID and not now.taken[other] then
            now.taken[other] = true
            return "worn", GetInventoryItemLink("player", other), other
        end
    end
    local at, link = take(now, now.bags[itemID])
    if at then return "bags", link, nil, at[1], at[2] end
    at, link = take(now, now.bank[itemID])
    if at then return "bank", link, nil, at[1], at[2] end
    if inBank(itemID) then return "bank" end
    return "missing"
end

local function itemOf(key, slot, itemID, now)
    local e = { key = key, slot = slot, itemID = itemID, label = ns.Gear.LABEL[key] or key }
    e.where, e.link, e.wornIn, e.bag, e.bagSlot = locate(now, slot, itemID)
    -- Putting the set on changes this slot: its item is in a bag, the bank
    -- or another slot (a ring on the other finger).
    e.swaps = e.where == "bags" or e.where == "bank" or (e.where == "worn" and e.wornIn ~= nil and e.wornIn ~= slot)
    if C_Item and type(C_Item.GetItemInfo) == "function" then
        local ok, name, link, quality, _, _, _, _, _, _, icon = pcall(C_Item.GetItemInfo, e.link or itemID)
        if ok then
            e.name, e.quality, e.icon = name, quality, icon
            e.link = e.link or link
        end
    end
    if not e.icon and C_Item and type(C_Item.GetItemIconByID) == "function" then e.icon = C_Item.GetItemIconByID(itemID) end
    return e
end

-- A set as plain data: its name, whether it's on, and its slots in the
-- character window's order. set.items holds only the slots with an item;
-- set.slots holds every slot, the empty ones (kind "empty") and the ones the
-- set leaves alone (kind "left") too.
function Sets.Read(id)
    local C = api()
    if not (C and id) then return nil end
    local name, icon, _, worn, _, _, _, lost = C.GetEquipmentSetInfo(id)
    if not name then return nil end
    local set = { id = id, name = name, icon = icon, worn = worn == true, lost = lost or 0, items = {}, slots = {} }
    local ids = type(C.GetItemIDs) == "function" and C.GetItemIDs(id) or {}
    local ignored = type(C.GetIgnoredSlots) == "function" and C.GetIgnoredSlots(id) or {}
    local now = gearNow(ids, name)
    for _, key in ipairs(slotKeys()) do
        local slot = ns.Gear.SlotId(key)
        local itemID = slot and ids[slot]
        local e
        -- An item id of 0 is an empty slot and 1 one the set ignores.
        if slot and (ignored[slot] or itemID == Sets.IGNORED) then
            e = { key = key, slot = slot, label = ns.Gear.LABEL[key] or key, kind = "left" }
        elseif type(itemID) == "number" and itemID > Sets.IGNORED then
            e = itemOf(key, slot, itemID, now)
            e.kind = "item"
            set.items[#set.items + 1] = e
        elseif itemID == Sets.EMPTY then
            e = { key = key, slot = slot, label = ns.Gear.LABEL[key] or key, kind = "empty" }
        end
        set.slots[#set.slots + 1] = e
    end
    return set
end

-- The slots the picked set leaves alone, as the panel shows them. The game
-- only takes a change to them with a save, so a change is held here until
-- the game says the sets changed.
function Sets.Marks(id)
    if Sets.marksFor ~= id or not Sets.held then
        local C = api()
        Sets.marks, Sets.marksFor, Sets.held, Sets.unsaved = {}, id, false, false
        local ignored = C and id and type(C.GetIgnoredSlots) == "function" and C.GetIgnoredSlots(id) or nil
        for slot, on in pairs(ignored or {}) do
            if on then Sets.marks[slot] = true end
        end
    end
    return Sets.marks
end

-- A name no set has yet: "Set 1", "Set 2"...
function Sets.FreeName()
    local taken = {}
    for _, id in ipairs(Sets.Ids()) do taken[(C_EquipmentSet.GetEquipmentSetInfo(id)) or ""] = true end
    local n = 1
    while taken[string.format(L["Set %d"], n)] do n = n + 1 end
    return string.format(L["Set %d"], n)
end

-- ---------------------------------------------------------------------
-- Changing sets
-- ---------------------------------------------------------------------

-- The game won't swap most gear in combat, so a set picked in a fight is put
-- on when it ends. A later pick replaces the waiting one.
function Sets.Equip(id)
    if InCombatLockdown() then
        DUI.AfterCombat(function() Sets.Equip(id) end, "characterSet")
        return
    end
    if type(EquipmentManager_EquipSet) == "function" then EquipmentManager_EquipSet(id) end
end

-- A save takes the slots marked as ignored at that moment, so mark the ones
-- this set leaves alone (none for a new set) or a save would fill them in.
local function keepIgnored(id)
    local C = api()
    if type(C.ClearIgnoredSlotsForSave) ~= "function" then return end
    C.ClearIgnoredSlotsForSave()
    for slot, on in pairs(id and Sets.Marks(id) or {}) do
        if on then C.IgnoreSlotForSave(slot) end
    end
    -- Retail's own new set starts without the shirt and the tabard.
    if DUI.IS_RETAIL and not id then
        for _, slot in ipairs(Sets.NEW_LEAVES) do C.IgnoreSlotForSave(slot) end
    end
end

-- Saving reads the gear you have on at that moment, so it waits for a fight
-- to end like a swap does. The set keeps its icon.
function Sets.Save(id)
    local C = api()
    local name, icon = C.GetEquipmentSetInfo(id)
    if not name then return end
    if InCombatLockdown() then
        DUI.AfterCombat(function() Sets.Save(id) end, "characterSetSave")
        return
    end
    keepIgnored(id)
    C.SaveEquipmentSet(id, icon)
    if Sets.marksFor == id then Sets.unsaved = false end
    Sets.Refresh()
end

-- Leave a slot out of a set, or put it back. A set you're wearing is saved
-- at once, since that changes nothing else in it. Saving any other set would
-- put the gear you have on into it, so there the change waits for Save.
function Sets.Leave(id, slot, out)
    local C = api()
    local name, _, _, worn = C.GetEquipmentSetInfo(id)
    if not name then return end
    Sets.Marks(id)[slot] = out and true or nil
    Sets.held, Sets.unsaved = true, true
    if worn and not InCombatLockdown() then Sets.Save(id) else Sets.Refresh() end
end

-- Onto the cursor, to drop on an action bar.
function Sets.PickUp(id)
    local C = api()
    if id and type(C.PickupEquipmentSet) == "function" and C.GetEquipmentSetInfo(id) then C.PickupEquipmentSet(id) end
end

function Sets.AskSave(id)
    local name = api().GetEquipmentSetInfo(id)
    if not name then return end
    DUI.Widgets.Ask({ key = "characterSetSave", text = string.format(L["Save what you're wearing as %s?"], name),
        yes = SAVE or L["Save"], no = CANCEL or L["Cancel"], onYes = function() Sets.Save(id) end })
end

local function newIcon()
    for _, slot in ipairs(Sets.ICON_SLOTS) do
        local icon = GetInventoryItemTexture("player", slot)
        if icon then return icon end
    end
    return Sets.NO_ICON
end

function Sets.Create(name)
    local C = api()
    if InCombatLockdown() then
        DUI.AfterCombat(function() Sets.Create(name) end, "characterSetNew")
        return
    end
    if type(C.GetEquipmentSetID) == "function" and C.GetEquipmentSetID(name) then
        -- Retail's own window offers to save over the set with that name.
        if DUI.IS_RETAIL then return Sets.AskSave(C.GetEquipmentSetID(name)) end
        return refuse(EQUIPMENT_SETS_CANT_RENAME or L["A set already has that name."])
    end
    if type(C.GetNumEquipmentSets) == "function" and C.GetNumEquipmentSets() >= (MAX_EQUIPMENT_SETS_PER_PLAYER or 10) then
        return refuse(EQUIPMENT_SETS_TOO_MANY or L["You can't have more sets."])
    end
    keepIgnored(nil)
    Sets.wanted = name   -- shown as soon as the game has made it
    C.CreateEquipmentSet(name, newIcon())
end

function Sets.New()
    DUI.Widgets.Prompt(L["Name the new set:"], Sets.FreeName(), Sets.Create)
end

function Sets.Rename(id)
    local C = api()
    local name, icon = C.GetEquipmentSetInfo(id)
    if not name then return end
    DUI.Widgets.Prompt(string.format(L["Rename %s:"], name), name, function(text)
        -- Another set's name would overwrite that set. The game refuses it too.
        local other = type(C.GetEquipmentSetID) == "function" and C.GetEquipmentSetID(text)
        if other and other ~= id then return refuse(EQUIPMENT_SETS_CANT_RENAME or L["A set already has that name."]) end
        C.ModifyEquipmentSet(id, text, icon)
    end)
end

function Sets.Delete(id)
    if api().GetEquipmentSetInfo(id) then C_EquipmentSet.DeleteEquipmentSet(id) end
end

-- The set's icon (on the game's bars and macros): any of the game's icons,
-- the set's own items first.
function Sets.PickIcon(id)
    local set = Sets.Read(id)
    if not set then return end
    local first = {}
    for _, e in ipairs(set.items) do first[#first + 1] = e.icon end
    DUI.Widgets.PickIcon({ title = string.format(L["An icon for %s"], set.name), first = first, current = set.icon,
        onPick = function(icon)
            if C_EquipmentSet.GetEquipmentSetInfo(id) then C_EquipmentSet.ModifyEquipmentSet(id, set.name, icon) end
        end })
end

-- ---------------------------------------------------------------------
-- To and from the bank
-- ---------------------------------------------------------------------

-- What the bank button does for this set now: "withdraw" while any of it is in
-- the bank, else "deposit", and the items to move. Worn pieces and slots left
-- out of the set stay where they are.
function Sets.BankPlan(set)
    local marks = Sets.Marks(set.id)
    local out, back = {}, {}
    for _, e in ipairs(set.items) do
        if e.bag and not marks[e.slot] then
            local list = e.where == "bank" and out or back
            list[#list + 1] = { bag = e.bag, slot = e.bagSlot, id = e.itemID }
        end
    end
    if #out > 0 then return "withdraw", out end
    return "deposit", back
end

-- Why nothing can move right now, or nil. An item moves the way a right-click
-- moves it, and in a trade that hands it to the other player.
local function bankBlocked()
    if InCombatLockdown() then return L["Not during a fight."] end
    if Sets.trading then return L["Close the trade first."] end
end

-- With an enchant or poison on the cursor, a right-click would use it on the item.
local function aiming() return type(SpellIsTargeting) == "function" and SpellIsTargeting() == true end

local function roomIn(containers)
    local n = 0
    for _, bag in ipairs(containers) do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if (family or 0) == 0 then n = n + (free or 0) end
    end
    return n
end

local function wontFit(way, n)
    if way == "withdraw" then
        return n == 1 and L["1 item didn't fit in your bags."] or string.format(L["%d items didn't fit in your bags."], n)
    end
    return n == 1 and L["1 item didn't fit in the bank."] or string.format(L["%d items didn't fit in the bank."], n)
end

-- Moves the set's items one at a time. way is what the button said when it was
-- clicked: if that changed since, nothing moves.
function Sets.MoveBank(id, way)
    local set = not Sets.moving and Sets.AtBank() and not bankBlocked() and not aiming() and Sets.Read(id)
    if not set then return end
    local now, list = Sets.BankPlan(set)
    if now ~= way or #list == 0 then return Sets.Refresh() end
    local to = Sets.BankTabs()
    if way == "withdraw" then
        to = {}
        for bag = 0, NUM_BAG_SLOTS or 4 do to[#to + 1] = bag end
    end
    local fits = math.min(#list, roomIn(to))
    local i = 0
    Sets.moving = true
    local function finish()
        C_Timer.After(Sets.SETTLE, function()
            Sets.moving = false
            Sets.Refresh()
        end)
    end
    local function step()
        -- Looked at again before every item: the visit can end at any time.
        if not Sets.AtBank() or bankBlocked() or aiming() then return finish() end
        i = i + 1
        if i > fits then
            if #list > fits then DUI.ShowError(wontFit(way, #list - fits)) end
            return finish()
        end
        local item = list[i]
        local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
        if info and info.itemID == item.id and not info.isLocked then
            DUI.SafeCall(C_Container.UseContainerItem, item.bag, item.slot, nil, way == "deposit" and bankType() or nil)
        end
        C_Timer.After(Sets.STEP, step)
    end
    step()
    Sets.Refresh()
end

-- The footer's bank button for this set, or nil away from a banker.
function Sets.BankButton(set)
    if not (set and Sets.AtBank()) then return nil end
    local way, list = Sets.BankPlan(set)
    local out = way == "withdraw"
    return { text = out and L["Withdraw"] or L["Deposit@@items"], key = #list > 0 and tostring(#list) or nil,
        off = Sets.moving or #list == 0 or bankBlocked() ~= nil,
        onClick = function() Sets.MoveBank(set.id, way) end,
        tip = function()
            local Tips = DUI.Tips
            Tips.Title(out and L["Withdraw"] or L["Deposit@@items"])
            local why = bankBlocked() or (#list == 0 and L["None of this set is in your bags or the bank."])
            Tips.Text(why or (out and L["Takes this set's items out of the bank."])
                or L["Puts this set's items from your bags into the bank. What you're wearing stays on."])
        end }
end

local function visit(on)
    return function() Sets.banking = on; Sets.Refresh() end
end
DUI.RegisterEvent("BANKFRAME_OPENED", visit(true))
DUI.RegisterEvent("BANKFRAME_CLOSED", visit(false))
-- The game doesn't always say the bank closed, but a loading screen ends every visit.
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", visit(false))
DUI.RegisterEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind)
    local kinds = Enum and Enum.PlayerInteractionType
    if type(kinds) == "table" and kind ~= nil and (kind == kinds.Banker or kind == kinds.CharacterBanker) then visit(false)() end
end)
DUI.RegisterEvent("TRADE_SHOW", function() Sets.trading = true; Sets.Refresh() end)
DUI.RegisterEvent("TRADE_CLOSED", function() Sets.trading = false; Sets.Refresh() end)

-- ---------------------------------------------------------------------
-- The two menus
-- ---------------------------------------------------------------------

function Sets.PickMenu(owner)
    local keys, values = {}, {}
    local combat = InCombatLockdown()
    for _, id in ipairs(Sets.Ids()) do
        local name, _, _, worn, _, _, _, lost = C_EquipmentSet.GetEquipmentSetInfo(id)
        if name then
            local k = tostring(id)
            keys[#keys + 1] = k
            values[k] = name .. Sets.SEP .. (combat and not worn and L["After combat"] or Sets.Status(worn, lost))
        end
    end
    if #keys == 0 then return end
    DUI.Widgets.OpenMenu(owner, keys, values, Sets.picked and tostring(Sets.picked) or nil,
        function(k) Sets.Pick(tonumber(k)) end, Sets.MENU_W)
end

function Sets.EditMenu(owner)
    local id = Sets.picked
    local keys, values = { "new" }, { new = L["New set from what I'm wearing"] }
    if id and api().GetEquipmentSetInfo(id) then
        for _, k in ipairs({ "save", "rename", "icon", "bar", "delete" }) do keys[#keys + 1] = k end
        values.save = L["Save what I'm wearing to it"]
        values.rename = L["Rename..."]
        values.icon = L["Change its icon"]
        values.bar = L["Pick it up for an action bar"]
        values.delete = DELETE or L["Delete"]
    end
    DUI.Widgets.OpenMenu(owner, keys, values, nil, function(k)
        if k == "new" then Sets.New()
        elseif k == "save" then Sets.AskSave(id)
        elseif k == "rename" then Sets.Rename(id)
        elseif k == "icon" then Sets.PickIcon(id)
        elseif k == "bar" then Sets.PickUp(id)
        elseif k == "delete" then Sets.Delete(id) end
    end, Sets.MENU_W, { confirm = { delete = true } })
end

-- ---------------------------------------------------------------------
-- The panel
-- ---------------------------------------------------------------------

DUI.WithLanguage(function()
    Sets.WHERE = {
        bags = { L["Bags"], Style.INK.LABEL },
        bank = { L["Bank"], Style.INK.WARN },
        missing = { L["Missing"], Style.INK.BAD },
    }
end)

local function itemTip(b)
    local e = b.lineSpec and b.lineSpec.item
    if not e or type(GameTooltip) ~= "table" then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if e.link and type(GameTooltip.SetHyperlink) == "function" then GameTooltip:SetHyperlink(e.link)
    elseif type(GameTooltip.SetItemByID) == "function" then GameTooltip:SetItemByID(e.itemID) end
    GameTooltip:Show()
end

-- The picked set, else the one you're wearing, else the first.
function Sets.Current()
    local ids = Sets.Ids()
    local C = api()
    if Sets.wanted and C and type(C.GetEquipmentSetID) == "function" then
        local made = C.GetEquipmentSetID(Sets.wanted)
        if made then Sets.picked, Sets.wanted = made, nil end
    end
    local first, worn
    for _, id in ipairs(ids) do
        if id == Sets.picked then return id end
        first = first or id
        if not worn and select(4, C.GetEquipmentSetInfo(id)) then worn = id end
    end
    Sets.picked = worn or first
    return Sets.picked
end

function Sets.Pick(id)
    if Sets.picked == id then return end
    Sets.picked = id
    Sets.Refresh(true)
end

-- The model wears the picked set while the panel is open, and your own gear
-- again once the set is on or the panel closes.
function Sets.Preview(set)
    local Model = ns.Model
    if not (Model and Model.TryOn) then return end
    local key
    if set and not set.worn then
        key = tostring(set.id)
        for _, e in ipairs(set.items) do key = key .. ":" .. e.itemID end
    end
    -- The character page's slots that the set would change light up.
    local swap = {}
    if set and not set.worn then
        local marks = Sets.Marks(set.id)
        for _, e in ipairs(set.items) do
            if e.swaps and not marks[e.slot] then swap[e.slot] = true end
        end
    end
    ns.Slots.Swap(swap)
    if key == Sets.previewed then return end
    if Sets.previewed then Model.Redress() end
    Sets.previewed = key
    if key then
        for _, e in ipairs(set.items) do Model.TryOn(e.link or ("item:" .. e.itemID)) end
    end
end

local function statusText(set)
    local Hex = DUI.Win.Parts.Hex
    if Sets.unsaved and Sets.marksFor == set.id then return Hex(Style.INK.WARN) .. L["Not saved yet"] .. "|r" end
    if InCombatLockdown() and not set.worn then return L["After combat"] end
    local c = (set.worn and Style.INK.GOOD) or (set.lost > 0 and Style.INK.BAD) or Style.INK.LABEL
    return Hex(c) .. Sets.Status(set.worn, set.lost) .. "|r"
end

-- lift: the picked set changed, so its lines lift in.
function Sets.Refresh(lift)
    local f = Sets.panel
    if not (f and f:IsShown()) then return end
    local set = Sets.Read(Sets.Current())
    local Parts = DUI.Win.Parts
    f.pick.SetLabel(set and set.name or L["No sets yet"])
    f.pick:SetWidth(Sets.W - 2 * DUI.Win.EDGE - Sets.EDIT_W - Parts.GAP)
    f.pick.SetOff(set == nil)
    local s = f.stack
    local at = s:Scrolled()
    s:Begin()
    if not set then
        s:Text(L["No sets yet."], { color = Style.INK.LABEL })
        s:Text(L["Save the gear you're wearing as a set, then put the whole outfit on with one click."])
    else
        local marks = Sets.Marks(set.id)
        s:Section(L["Gear"], { value = statusText(set) })
        s:Text(L["Click a slot to leave it out of the set. Click it again to put it back."],
            { size = Style.SIZE.small, color = Style.INK.LABEL })
        for _, e in ipairs(set.slots) do
            local out = marks[e.slot] == true
            local toggle = function() Sets.Leave(set.id, e.slot, not out) end
            if out then
                s:Line({ id = e.key, text = e.label, color = Style.INK.OFF, value = L["Left out"],
                    valueColor = Style.INK.OFF, onClick = toggle })
            elseif e.kind == "item" then
                local where = Sets.WHERE[e.where]
                s:Line({ id = e.key, item = e, icon = e.icon, text = e.name or e.label, sub = e.label,
                    color = e.quality and { Parts.QualityColor(e.quality) } or nil,
                    value = where and where[1] or nil, valueColor = where and where[2] or nil,
                    tooltip = itemTip, link = function() return e.link end, location = function() return Sets.Location(e) end,
                    onClick = toggle })
            elseif e.kind == "left" then
                -- Put back but not saved yet: the save fills it with what you wear.
                s:Line({ id = e.key, text = e.label, color = Style.INK.LABEL, value = L["Yours on save"],
                    valueColor = Style.INK.WARN, onClick = toggle })
            else
                s:Line({ id = e.key, text = e.label, color = Style.INK.LABEL, value = EMPTY or L["Empty"],
                    valueColor = Style.INK.LABEL, onClick = toggle })
            end
        end
        if #set.slots == 0 then s:Text(L["Nothing in this set yet."], { color = Style.INK.LABEL }) end
    end
    local pieces = s:End()
    if lift then DUI.Win.Feel.Stagger(pieces, 0) else s:ScrollTo(at) end
    local combat = InCombatLockdown()
    -- A change that still needs a save makes Save the main button.
    local unsaved = set ~= nil and Sets.unsaved == true and Sets.marksFor == set.id
    f.foot:Set({
        { text = combat and L["Equip after combat"] or (EQUIPSET_EQUIP or L["Equip"]), primary = not unsaved,
          off = not set or set.worn, onClick = function() Sets.Equip(set.id) end },
        { text = SAVE or L["Save"], primary = unsaved, off = not set, onClick = function() Sets.AskSave(set.id) end },
        Sets.BankButton(set),
    })
    Sets.Preview(set)
end

Sets.EVENTS = { "EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED",
    "GET_ITEM_INFO_RECEIVED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "BANK_TABS_CHANGED", "PLAYERBANKSLOTS_CHANGED" }

function Sets.Build()
    if Sets.panel then return Sets.panel end
    local win, Win, W = ns.window, DUI.Win, DUI.Widgets
    local f = CreateFrame("Frame", Sets.NAME, win)
    Sets.panel = f
    f:SetSize(Sets.W, ns.Window.H)
    f:EnableMouse(true)
    f:Hide()
    Style.Shell(f, { window = "Character" })
    Win.Header(f, { compact = true, onClose = Sets.Close })
    f.title:SetText(L["Equipment sets"])
    local E = Win.EDGE
    local top = Win.COMPACT + Sets.ROW_TOP
    f.edit = W.MenuButton(f, EDIT or L["Edit"], Sets.ROW_H)
    f.edit:SetWidth(Sets.EDIT_W)
    f.edit:SetPoint("TOPRIGHT", f, "TOPRIGHT", -E, -top)
    f.edit:SetScript("OnClick", function(self) Sets.EditMenu(self) end)
    f.pick = W.MenuButton(f, "", Sets.ROW_H)
    f.pick:SetPoint("TOPLEFT", f, "TOPLEFT", E, -top)
    f.pick.text:SetPoint("RIGHT", f.pick.chevron, "LEFT", -6, 0)
    f.pick.text:SetWordWrap(false)
    f.pick:SetScript("OnClick", function(self) Sets.PickMenu(self) end)
    f.stack = Win.Parts.Stack(f, { top = top + Sets.ROW_H + 10, bottom = 58 })
    f.foot = Win.Parts.Footer(f, { equal = true })
    f.pick:RegisterForDrag("LeftButton")
    f.pick:SetScript("OnDragStart", function() W.HideTooltip(); Sets.PickUp(Sets.picked) end)
    -- Nothing else says the set can be dragged out as an action bar button.
    f.pick:HookScript("OnEnter", function(self)
        local name = Sets.picked and api().GetEquipmentSetInfo(Sets.picked)
        if name then W.Tooltip(self, name, L["Click to pick another set. Drag onto an action bar for a button that puts this set on."]) end
    end)
    f.pick:HookScript("OnLeave", function() W.HideTooltip() end)
    f.pick:HookScript("OnClick", function() W.HideTooltip() end)
    local soon = DUI.Soon(function() Sets.Refresh() end)
    f:SetScript("OnEvent", function(_, event)
        -- The game has the saved set now, so its own list of left-out slots counts again.
        if event == "EQUIPMENT_SETS_CHANGED" and not Sets.unsaved then Sets.held = false end
        soon()
    end)
    f:SetScript("OnShow", function(self)
        for _, e in ipairs(Sets.EVENTS) do pcall(self.RegisterEvent, self, e) end
    end)
    f:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        Sets.held, Sets.unsaved = false, false
        Sets.Preview(nil)
    end)
    return f
end

-- To the right of the character window, or to its left when the screen ends there.
function Sets.Place()
    local f, win = Sets.panel, ns.window
    f:ClearAllPoints()
    local right, scale = win:GetRight(), win:GetEffectiveScale()
    local screen = (UIParent:GetRight() or 0) * (UIParent:GetEffectiveScale() or 1)
    if type(right) == "number" and type(scale) == "number" and screen > 0
        and (right + Sets.GAP + Sets.W) * scale > screen then
        f:SetPoint("TOPRIGHT", win, "TOPLEFT", -Sets.GAP, 0)
    else
        f:SetPoint("TOPLEFT", win, "TOPRIGHT", Sets.GAP, 0)
    end
end

function Sets.IsOpen()
    return Sets.panel ~= nil and DUI.Win.Feel.IsOpen(Sets.panel)
end

function Sets.Open()
    if not ns.window or Sets.IsOpen() then return end
    local f = Sets.Build()
    Sets.Place()
    DUI.Sound.Play("open")
    DUI.Win.Feel.Open(f)
    Sets.Refresh(true)
end

function Sets.Close()
    if not Sets.IsOpen() then return end
    DUI.Widgets.CloseMenu()
    DUI.Widgets.CloseIcons()
    DUI.Win.Shut(Sets.panel)
end

function Sets.Toggle()
    if Sets.IsOpen() then Sets.Close() else Sets.Open() end
end

-- The character window closed or left the Character page: gone at once, so
-- it never comes back by itself with the window.
function Sets.Hide()
    local f = Sets.panel
    if not (f and f:IsShown()) then return end
    DUI.Widgets.CloseIcons()
    DUI.Win.Feel.Settle(f)
    f:Hide()
end

DUI.On("CharacterWindowClosed", function() Sets.Hide() end)
