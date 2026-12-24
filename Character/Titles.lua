-- Retail's titles pane: every title you know with a search box, as the game's
-- own list has them. Only the game's code may change a title, so a click goes
-- through a secure button laid over the row (Win.Caster) running /settitle, as
-- in the menu on your name.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
if not DUI.IS_RETAIL then ns.Titles = false; return end   -- false, not missing: Module.lua lists it
local L = DUI.L
local Style = DUI.Style

local Titles = {}
ns.Titles = Titles

Titles.CAST = "DaylightUICharacterTitleRow"
Titles.PAD = 8
Titles.EVENTS = { "KNOWN_TITLES_UPDATE", "UNIT_NAME_UPDATE" }

-- "No title" first, then the rest by name (GetKnownTitles in PaperDollFrame.lua).
-- filter: only the titles with these letters in them.
function Titles.Read(filter)
    local keys, values, current = ns.Menus.TitleList()
    local out = {}
    filter = type(filter) == "string" and string.lower(strtrim(filter)) or ""
    for _, k in ipairs(keys) do
        local name = k == ns.Menus.NONE and (PLAYER_TITLE_NONE or values[k]) or values[k]
        if filter == "" or string.find(string.lower(name), filter, 1, true) then
            out[#out + 1] = { kind = "row", key = k, text = name }
        end
    end
    table.sort(out, function(a, b)
        if (a.key == ns.Menus.NONE) ~= (b.key == ns.Menus.NONE) then return a.key == ns.Menus.NONE end
        return a.text < b.text
    end)
    return out, current
end

local caster
local function casterOf()
    if caster then return caster end
    caster = DUI.Win.Caster({ name = Titles.CAST,
        above = function() return ns.window end,
        enter = function(row) row:GetScript("OnEnter")(row) end,
        leave = function(row) row:GetScript("OnLeave")(row) end,
        -- The list may have scrolled under the button, so it asks the row again.
        pre = function(row)
            if InCombatLockdown() then return end
            local macro = row.item and ns.Menus.Macro(row.item.key)
            caster.button:SetAttribute("macrotext1", macro)
            caster.button:SetAttribute("type1", macro and "macro" or nil)
        end,
        post = function(_, button) if button == "LeftButton" then DUI.Sound.Play("click") end end })
    return caster
end

local function over(row)
    local macro = row.item and ns.Menus.Macro(row.item.key)
    if macro then casterOf().Over(row, { type1 = "macro", macrotext1 = macro }) end
end

-- On a controller A runs the title's command itself.
function Titles.PadApply(b)
    if type(b) ~= "table" or not Titles.list or b.titleRow ~= true or not b.item then return nil end
    local macro = ns.Menus.Macro(b.item.key)
    return macro and { type = "macro", macrotext = macro } or nil
end

function Titles.Build(page)
    local f = CreateFrame("Frame", nil, page)
    Titles.frame = f
    local P = Titles.PAD
    f.search = DUI.Widgets.Input(f, { search = true, hint = L["Search titles..."], onChange = function() Titles.Refresh(true) end })
    f.search:SetPoint("TOPLEFT", f, "TOPLEFT", P, -P)
    f.search:SetPoint("TOPRIGHT", f, "TOPRIGHT", -P, -P)
    local list = ns.List.Make(f, {
        onRow = function(row) row.titleRow = true end,
        onEnter = over,
        -- Only a fight gets here: the secure button takes every other click.
        onPick = function() ns.Menus.PickTitle(); Titles.Refresh() end,
    })
    Titles.list = list
    f.empty = Style.Text(f, Style.SIZE.body, "LEFT")
    f.empty:SetPoint("TOPLEFT", f.search, "BOTTOMLEFT", 0, -P)
    Style.InkText(f.empty, "LABEL")
    f:SetScript("OnEvent", function(_, event, unit)
        if event ~= "UNIT_NAME_UPDATE" or unit == "player" then Titles.Refresh() end
    end)
    f:SetScript("OnShow", function(self) Titles.seek = true; for _, e in ipairs(Titles.EVENTS) do self:RegisterEvent(e) end end)
    f:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        if caster then caster.Hide() end
    end)
    for _, e in ipairs(Titles.EVENTS) do f:RegisterEvent(e) end
    Titles.seek = true
    return f
end

-- As many rows as fit under the search box.
local function place()
    local f, list, P = Titles.frame, Titles.list, Titles.PAD
    local top = P + DUI.Widgets.INPUT_H + P
    list.visible = math.max(1, math.floor((f:GetHeight() - top - P) / list.row))
    list.frame:ClearAllPoints()
    list.frame:SetPoint("TOPLEFT", f, "TOPLEFT", P, -top)
    list.frame:SetPoint("TOPRIGHT", f, "TOPRIGHT", -P, -top)
    list.frame:SetHeight(list.visible * list.row)
end

-- fresh: another search, so the list starts at its top.
function Titles.Refresh(fresh)
    local f = Titles.frame
    if not (f and f:IsShown()) then return end
    place()
    local items, current = Titles.Read(f.search:GetText())
    if fresh then Titles.list.offset = 0 end
    if Titles.seek then   -- just opened: the one you wear in the middle
        Titles.seek = nil
        for i, item in ipairs(items) do
            if item.key == current then Titles.list.offset = math.max(0, i - math.ceil(Titles.list.visible / 2)) end
        end
    end
    Titles.list.selectedKey = current
    ns.List.Set(Titles.list, items)
    f.empty:SetText(#items == 0 and L["No titles match."] or "")
end

ns.Sidebar.Register("titles", { build = Titles.Build, refresh = Titles.Refresh })
