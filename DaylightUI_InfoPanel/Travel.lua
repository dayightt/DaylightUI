-- The travel menu: retail's Hearthstone text opens a list of everything this
-- character can travel with right now, each with its time left. What a character
-- can't use isn't listed. The ids are in TravelData.lua.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L
local INK = DUI.Style.INK

local Travel = {}
ns.Travel = Travel

Travel.WIDTH = 300
Travel.ROW = 30
Travel.ROWS = 18         -- before the list scrolls
Travel.SIDE = 58         -- room for "Ready" or a time
Travel.GCD = 2           -- a shorter cooldown is the global one
Travel.ASK_DELAY = 8     -- after login, behind the setup guide and the other questions
Travel.HOUSE_ICON = "Interface\\Icons\\INV_Misc_Key_14"

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = DUI.SafeReturn(fn, ...)
    if ok then return a, b, c end
end
local function api(space, name)
    local t = _G[space]
    return type(t) == "table" and t[name] or nil
end
local function plain(v)
    if type(v) == "nil" or issecretvalue(v) then return nil end
    return v
end

-- ---------------------------------------------------------------------
-- What this character has
-- ---------------------------------------------------------------------

local function knows(spell)
    return plain(call(api("C_SpellBook", "IsSpellKnown"), spell)) == true
end

-- "toy", "item", or nil when the character doesn't have it or can't use it.
local function owned(id)
    if call(_G.PlayerHasToy, id) == true then
        return call(api("C_ToyBox", "IsToyUsable"), id) ~= false and "toy" or nil
    end
    local n = plain(call(api("C_Item", "GetItemCount"), id))
    if type(n) == "number" and n > 0 and call(api("C_PlayerInfo", "CanUseItem"), id) ~= false then return "item" end
end

local waiting = {}     -- items whose name the client is still loading
local requested = {}   -- asked for once a session: one the game can't load would ask forever
local function itemRow(id, kind, name)
    if not name then
        name = call(api("C_Item", "GetItemNameByID"), id)
        if type(name) ~= "string" or name == "" then
            waiting[id] = true
            if not requested[id] then
                requested[id] = true
                call(api("C_Item", "RequestLoadItemDataByID"), id)
            end
            name = "..."
        end
    end
    return { id = id, kind = kind, name = name, icon = call(api("C_Item", "GetItemIconByID"), id) }
end

local function spellRow(id, name)
    name = name or call(api("C_Spell", "GetSpellName"), id)
    return { id = id, kind = "spell", name = type(name) == "string" and name or "...",
             icon = call(api("C_Spell", "GetSpellTexture"), id) }
end

-- The known spells of the game's own spell groups, each once.
local function flyouts(ids, seen, nameOf)
    local out = {}
    for _, flyout in ipairs(ids) do
        local _, _, slots = call(_G.GetFlyoutInfo, flyout)
        for i = 1, type(slots) == "number" and slots or 0 do
            local spell, _, known = call(_G.GetFlyoutSlotInfo, flyout, i)
            if known == true and type(spell) == "number" and not seen[spell] then
                seen[spell] = true
                out[#out + 1] = spellRow(spell, nameOf and nameOf(spell))
            end
        end
    end
    return out
end

local function placeOf(spell)
    local map = ns.TravelData.PLACES[spell]
    local name = map and call(_G.GetRealZoneText, map)
    if type(name) == "string" and name ~= "" then return name end
end

-- The player's houses come by event after they are asked for.
local houses, asked = {}, false
local function askHouses()
    if asked or type(api("C_Housing", "GetPlayerOwnedHouses")) ~= "function" then return end
    asked = true
    DUI.SafeCall(C_Housing.GetPlayerOwnedHouses)
end

local function houseRows(out)
    if call(api("C_HousingNeighborhood", "CanReturnAfterVisitingHouse")) == true then
        out[#out + 1] = { kind = "return", id = "return", name = L["Leave the house"], icon = Travel.HOUSE_ICON }
        return
    end
    for _, h in ipairs(houses) do
        local guid, hood, plot = plain(h.houseGUID), plain(h.neighborhoodGUID), plain(h.plotID)
        if guid and hood and plot then
            local where = plain(h.neighborhoodName)
            out[#out + 1] = { kind = "house", id = guid, hood = hood, plot = plot, icon = Travel.HOUSE_ICON,
                name = #houses > 1 and type(where) == "string" and where ~= "" and where or L["Your house"] }
        end
    end
end

-- The sections with something in them: { { title, rows }, ... }.
function Travel.Read()
    local data, seen, out = ns.TravelData, {}, {}
    waiting = {}
    local function section(title, rows)
        if #rows > 0 then out[#out + 1] = { title = title, rows = rows } end
    end
    local function entry(e, rows)
        if e.item then
            local kind = owned(e.item)
            if kind then rows[#rows + 1] = itemRow(e.item, kind) end
        elseif not seen[e.spell] and knows(e.spell) and not (e.unless and knows(e.unless)) then
            seen[e.spell] = true
            rows[#rows + 1] = spellRow(e.spell)
        end
    end
    local home = {}
    local stone = ns.DataTexts.HearthItem()
    if stone then
        -- Every hearthstone goes to the same place, so one row stands for them all.
        home[1] = itemRow(stone, call(_G.PlayerHasToy, stone) == true and "toy" or "item", L["Hearthstone"])
    end
    houseRows(home)
    for _, e in ipairs(data.HOME) do entry(e, home) end
    section(L["Home@@hearthstone"], home)

    local teleports = flyouts(data.TELEPORTS, seen)
    for _, e in ipairs(data.SPELLS) do entry(e, teleports) end
    section(L["Teleports"], teleports)
    section(L["Portals"], flyouts(data.PORTALS, seen))
    section(L["Dungeons"], flyouts(data.DUNGEONS, seen, placeOf))

    local items = {}
    for _, list in ipairs({ data.TOYS, data.ITEMS }) do
        for _, id in ipairs(list) do entry({ item = id }, items) end
    end
    section(L["Items"], items)
    return out
end

-- ---------------------------------------------------------------------
-- Cooldowns
-- ---------------------------------------------------------------------

-- Seconds left (0 = ready), or nil when the game keeps it secret (in a fight).
function Travel.Left(row)
    local start, dur
    if row.kind == "return" then return 0 end
    if row.kind == "house" or row.kind == "spell" then
        local info
        if row.kind == "house" then info = call(api("C_Housing", "GetVisitCooldownInfo"))
        else info = call(api("C_Spell", "GetSpellCooldown"), row.id) end
        if type(info) ~= "table" then return 0 end
        start, dur = info.startTime, info.duration
    else
        start, dur = call(api("C_Item", "GetItemCooldown"), row.id)
    end
    if issecretvalue(start) or issecretvalue(dur) then return nil end
    if type(start) ~= "number" or type(dur) ~= "number" or start <= 0 or dur <= Travel.GCD then return 0 end
    return math.max(0, start + dur - GetTime())
end

function Travel.Time(sec)
    if sec < 3600 then return ns.DataTexts.Duration(sec) end
    local m = math.ceil(sec / 60)
    return string.format(L["%dh %dm"], math.floor(m / 60), m % 60)
end

-- A cloak or ring only works while worn: the first click puts it on.
local function unworn(row)
    return row.kind == "item" and call(api("C_Item", "IsEquippableItem"), row.id) == true
        and call(api("C_Item", "IsEquippedItem"), row.id) ~= true
end

-- The right side of a row: text, color, dimmed.
function Travel.Side(row)
    local left = Travel.Left(row)
    if left == nil then return "-", INK.LABEL, true end
    if left > 0 then return Travel.Time(left), INK.WARN, true end
    if unworn(row) then return L["Equip"], INK.LABEL end
    return L["Ready"], INK.GOOD
end

-- ---------------------------------------------------------------------
-- The menu
-- ---------------------------------------------------------------------

-- The secure action a click on the row runs.
function Travel.Attributes(row)
    if row.kind == "spell" then return { type1 = "spell", spell1 = row.id } end
    if row.kind == "toy" then return { type1 = "toy", toy1 = row.id } end
    if row.kind == "item" then return { type1 = "item", item1 = "item:" .. row.id } end
    if row.kind == "return" then return { type1 = "returnhome" } end
    return { type1 = "teleporthome", ["house-neighborhood-guid"] = row.hood, ["house-guid"] = row.id,
             ["house-plot-id"] = row.plot }
end

local owner
local function isOpen() return owner ~= nil and DUI.Widgets.menuOwner == owner end

function Travel.Open(slot)
    askHouses()
    owner = slot
    local keys, values, titles, icons, hints, rows = {}, {}, {}, {}, {}, {}
    local function add(key, text)
        keys[#keys + 1] = key
        values[key] = text
    end
    if InCombatLockdown() then
        add("fight", L["You can travel after the fight"])
        hints.fight = true
    end
    for s, section in ipairs(Travel.Read()) do
        add("title" .. s, section.title)
        titles["title" .. s] = true
        for _, row in ipairs(section.rows) do
            local key = row.kind .. ":" .. row.id
            add(key, row.name)
            icons[key], rows[key] = row.icon, row
        end
    end
    if not next(rows) then
        add("none", L["Nothing to travel with yet."])
        hints.none = true
    end
    DUI.Widgets.OpenMenu(slot, keys, values, nil, function() end, Travel.WIDTH, {
        titles = titles, hints = hints, icons = icons, rule = true, cast = true,
        rowH = Travel.ROW, rows = Travel.ROWS, sideW = Travel.SIDE,
        secure = function(key) return rows[key] and Travel.Attributes(rows[key]) end,
        side = function(key) if rows[key] then return Travel.Side(rows[key]) end end,
    })
end

local function redraw()
    if isOpen() then Travel.Open(owner) end
end

-- The text is under the mouse: a click may follow, so get names and houses coming.
function Travel.Ready()
    askHouses()
    Travel.Read()
end

-- ---------------------------------------------------------------------
-- Asked once: players whose click used the hearthstone before the menu came
-- ---------------------------------------------------------------------

function Travel.Ask()
    local mod = ns.module
    if not (mod and mod.enabled) or DUI:Get("InfoPanel", "data.hearthClick") ~= "ask" then return end
    if DUI.InstallerUI and DUI.InstallerUI.IsShown() then return end
    if DUI.Tour and DUI.Tour.AskShown and DUI.Tour.AskShown() then
        C_Timer.After(Travel.ASK_DELAY, Travel.Ask)
        return
    end
    if InCombatLockdown() then return DUI.AfterCombat(Travel.Ask, "travel ask") end
    DUI.Widgets.Ask({ key = "travelMenu", title = L["Travel menu"],
        text = L["New: clicking the Hearthstone text can open a list of every way you can travel, with cooldowns. Turn it on? If not, a click keeps using your hearthstone right away."],
        yes = L["Turn it on"], no = L["Not now"],
        onYes = function() DUI:Set("InfoPanel", "data.hearthClick", "menu") end,
        onNo = function() DUI:Set("InfoPanel", "data.hearthClick", "use") end })
end

if DUI.IS_RETAIL then
    DUI.RegisterEvent("PLAYER_HOUSE_LIST_UPDATED", function(_, list)
        houses = type(list) == "table" and list or {}
        redraw()
    end)
    DUI.RegisterEvent("ITEM_DATA_LOAD_RESULT", function(_, id)
        if not waiting[id] then return end
        waiting[id] = nil
        redraw()
    end)
    DUI.RegisterEvent("PLAYER_REGEN_DISABLED", redraw)
    DUI.RegisterEvent("PLAYER_REGEN_ENABLED", redraw)
    DUI.RegisterEvent("PLAYER_LOGIN", function() C_Timer.After(Travel.ASK_DELAY, Travel.Ask) end)
end
