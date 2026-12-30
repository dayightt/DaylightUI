-- Retail's equipment sets, laid out as the game's equipment manager: Equip and
-- Save on top, every set a row with its spec and where it stands, "New set" last,
-- and a menu on each row. What a set is and does is Sets.lua's; this is its face.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
if not DUI.IS_RETAIL then ns.SetList = false; return end   -- false, not missing: Module.lua lists it
local L = DUI.L
local Style = DUI.Style
local Sets = ns.Sets

local SetList = {}
ns.SetList = SetList

SetList.PAD = 8
SetList.BUTTON_H = 26
SetList.GAP = 8
SetList.ROW_H = 40
SetList.GEAR = 20            -- the menu button at a row's right end
SetList.MAX_SPECS = 5
SetList.NEW_ICON = "Interface\\PaperDollInfoFrame\\Character-Plus"

-- The game's order: the sets that belong to a spec first.
function Sets.Sorted()
    local mine, rest = {}, {}
    for _, id in ipairs(Sets.Ids()) do
        local list = Sets.Spec(id) and mine or rest
        list[#list + 1] = id
    end
    for _, id in ipairs(rest) do mine[#mine + 1] = id end
    return mine
end

-- Your specs in order: { index, name, color }.
function Sets.Specs()
    local C, out = C_SpecializationInfo, {}
    if type(C) ~= "table" or type(C.GetSpecializationInfo) ~= "function" then return out end
    for i = 1, SetList.MAX_SPECS do
        local id, name = C.GetSpecializationInfo(i)
        if not id or id == 0 or type(name) ~= "string" then break end
        out[i] = { index = i, name = name, color = Style.SpecColor(id) }
    end
    return out
end

-- The spec a set belongs to, as its number, or nil.
function Sets.Spec(id)
    local ask = C_EquipmentSet and C_EquipmentSet.GetEquipmentSetAssignedSpec
    return type(ask) == "function" and ask(id) or nil
end

-- Picking the spec a set already has takes it away again, as in the game's menu.
function Sets.SetSpec(id, index)
    if not C_EquipmentSet.GetEquipmentSetInfo(id) then return end
    if Sets.Spec(id) == index then C_EquipmentSet.UnassignEquipmentSetSpec(id)
    else C_EquipmentSet.AssignSpecToEquipmentSet(id, index) end
    SetList.Refresh()
end

-- Where a set stands, in words and a color.
function SetList.State(id)
    local _, _, _, worn, _, _, _, lost = C_EquipmentSet.GetEquipmentSetInfo(id)
    if Sets.unsaved and Sets.marksFor == id then return L["Not saved yet"], Style.INK.WARN end
    if worn then return L["Wearing it"], Style.INK.GOOD end
    if (lost or 0) > 0 then return string.format(L["%d missing"], lost), Style.INK.BAD end
    if Sets.AtBank() then
        local set = Sets.Read(id)
        for _, e in ipairs(set and set.items or {}) do
            if e.where == "bank" then return L["In the bank"], Style.INK.WARN end
        end
    end
    return L["Ready@@set"], Style.INK.LABEL
end

function SetList.Menu(owner, id)
    if not C_EquipmentSet.GetEquipmentSetInfo(id) then return end
    local keys = { "rename", "icon", "bar" }
    local values = { rename = L["Rename..."], icon = L["Change its icon"], bar = L["Pick it up for an action bar"],
                     spec = EQUIPMENT_SET_ASSIGN_TO_SPEC or L["Belongs to"], delete = DELETE or L["Delete"] }
    local bank = Sets.BankButton(Sets.Read(id))
    if bank and not bank.off then
        keys[#keys + 1] = "bank"
        values.bank = bank.text
    end
    local specs = Sets.Specs()
    local inks = {}
    if #specs > 0 then keys[#keys + 1] = "spec" end
    for _, s in ipairs(specs) do
        local k = "spec" .. s.index
        keys[#keys + 1] = k
        values[k] = s.name
        inks[k] = s.color
    end
    keys[#keys + 1] = "delete"
    DUI.Widgets.OpenMenu(owner, keys, values, nil, function(k)
        if k == "rename" then Sets.Rename(id)
        elseif k == "icon" then Sets.PickIcon(id)
        elseif k == "bar" then Sets.PickUp(id)
        elseif k == "bank" then bank.onClick()
        elseif k == "delete" then Sets.Delete(id)
        else
            local index = tonumber(string.match(k, "^spec(%d+)$"))
            if index then Sets.SetSpec(id, index) end
        end
    end, Sets.MENU_W, { confirm = { delete = true }, titles = { spec = true }, inks = inks,
        checked = function(k) return Sets.Spec(id) ~= nil and k == "spec" .. Sets.Spec(id) end })
end

local function setTip(b)
    local id = b.setID
    if not id or type(GameTooltip) ~= "table" or type(GameTooltip.SetEquipmentSet) ~= "function" then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetEquipmentSet(id)
    GameTooltip:Show()
end

-- What a set's row has over a plain line: its menu button, a double click that
-- puts the set on, and a drag onto an action bar.
local function dress(b)
    if b.gear then return end
    b.gear = DUI.Widgets.IconButton(b, "ui-options.png", L["Change this set"], function(self)
        SetList.Menu(self, b.setID)
    end, SetList.GEAR)
    b.gear:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self) if self.setID then Sets.PickUp(self.setID) end end)
    b:SetScript("OnDoubleClick", function(self, button)
        if self.setID and button ~= "RightButton" then Sets.Equip(self.setID); SetList.Refresh() end
    end)
end

local function row(s, id, picked)
    local name, icon = C_EquipmentSet.GetEquipmentSetInfo(id)
    if not name then return end
    local text, color = SetList.State(id)
    local spec = Sets.Specs()[Sets.Spec(id) or 0]
    local _, _, _, _, _, _, _, lost = C_EquipmentSet.GetEquipmentSetInfo(id)
    local b = s:Line({ id = "set" .. id, icon = icon or Sets.NO_ICON, text = name, sub = spec and spec.name or nil,
        subColor = spec and spec.color or { Style.Pop() }, color = (lost or 0) > 0 and Style.INK.BAD or Style.INK.TEXT, value = text, valueColor = color,
        h = SetList.ROW_H, picked = picked, tooltip = setTip,
        onClick = function() Sets.Pick(id) end, onRightClick = function(self) SetList.Menu(self, id) end })
    dress(b)
    b.setID = id
    b.gear:Show()
    b.value:ClearAllPoints()
    b.value:SetPoint("RIGHT", b.gear, "LEFT", -4, 0)
end

local function newRow(s)
    local b = s:Line({ id = "new", icon = SetList.NEW_ICON, text = PAPERDOLL_NEWEQUIPMENTSET or L["New set"], color = Style.INK.GOOD,
        h = SetList.ROW_H, onClick = Sets.New })
    dress(b)
    b.setID = nil
    b.gear:Hide()
end

function SetList.Build(page)
    local f = CreateFrame("Frame", nil, page)
    SetList.frame = f
    local W, P = DUI.Widgets, SetList.PAD
    f.equip = W.Button(f, EQUIPSET_EQUIP or L["Equip"], SetList.BUTTON_H)
    f.save = W.Button(f, SAVE or L["Save"], SetList.BUTTON_H)
    local w = (ns.CharacterPage.STATS_W - 2 * P - SetList.GAP) / 2
    f.equip:SetWidth(w)
    f.save:SetWidth(w)
    f.equip:SetPoint("TOPLEFT", f, "TOPLEFT", P, -P)
    f.save:SetPoint("LEFT", f.equip, "RIGHT", SetList.GAP, 0)
    f.equip:SetScript("OnClick", function() if Sets.picked then Sets.Equip(Sets.picked) end end)
    f.save:SetScript("OnClick", function() if Sets.picked then Sets.AskSave(Sets.picked) end end)
    f.stack = DUI.Win.Parts.Stack(f, { top = P + SetList.BUTTON_H + SetList.GAP, bottom = P, side = P })
    local soon = DUI.Soon(function() SetList.Refresh() end)
    f:SetScript("OnEvent", function(_, event)
        -- The game has the saved set now, so its own list of left-out slots counts again.
        if event == "EQUIPMENT_SETS_CHANGED" and not Sets.unsaved then Sets.held = false end
        soon()
    end)
    local function listen()
        for _, e in ipairs(Sets.EVENTS) do DUI.SafeCall(f.RegisterEvent, f, e) end
    end
    f:SetScript("OnShow", listen)
    f:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        DUI.Widgets.CloseMenu()
        DUI.Widgets.CloseIcons()
        Sets.held, Sets.unsaved = false, false
        Sets.Preview(nil)
        ns.Slots.LeaveOut(nil)
    end)
    listen()
    return f
end

function SetList.Refresh(lift)
    local f = SetList.frame
    if not (f and f:IsShown()) then return end
    local id = Sets.Current()
    local set = id and Sets.Read(id)
    local s = f.stack
    local at = s:Scrolled()
    s:Begin()
    for _, each in ipairs(Sets.Sorted()) do row(s, each, each == id) end
    if #Sets.Ids() < (MAX_EQUIPMENT_SETS_PER_PLAYER or 10) then newRow(s) end
    s:Gap()
    if set then
        s:Text(L["Click a slot's name to leave it out of the set. Click it again to put it back."],
            { size = Style.SIZE.small, color = Style.INK.LABEL })
    else
        s:Text(L["Save the gear you're wearing as a set, then put the whole outfit on with one click."],
            { color = Style.INK.LABEL })
    end
    s:End()
    if not lift then s:ScrollTo(at) end
    local unsaved = set ~= nil and Sets.unsaved == true and Sets.marksFor == id
    f.equip.text:SetText(InCombatLockdown() and L["Equip after combat"] or EQUIPSET_EQUIP or L["Equip"])
    f.equip.SetOff(not set or set.worn)
    f.save.SetOff(not set)
    DUI.Win.Parts.Tone(f.equip, not unsaved and "main" or nil)
    DUI.Win.Parts.Tone(f.save, unsaved and "main" or nil)
    Sets.Preview(set)
    ns.Slots.LeaveOut(set and Sets.Marks(id) or nil, function(slot, out) Sets.Leave(id, slot, out) end)
end

-- Sets.lua asks its own panel to redraw or open; here that is this pane.
Sets.Refresh = SetList.Refresh
function Sets.Toggle() ns.Sidebar.Show("sets") end

ns.Sidebar.Register("sets", { build = SetList.Build, refresh = SetList.Refresh })
