-- World map pins: dungeon and raid entrances, flight masters (yours, or both
-- factions'), boats and zeppelins. Icons by Wawis (Media/mappin-*.png); the
-- flight boot is white and tinted by faction.
--
-- Entrances and flight masters come from the game's own tables (MapPinsData.lua,
-- built by tools/make_mapdata.py) in world coordinates, which
-- C_Map.GetMapPosFromWorldPos turns into map positions once per map. Boats and
-- zeppelins are a hand-made list of Forever's docks (Pins.TRAVEL), also in world
-- coordinates. Only zone maps get pins. Pins that land on the same spot
-- (Blackrock Mountain, a zeppelin tower) merge into one that lists them all.
--
-- Like the map reveal, everything is an addon frame over the map canvas at the
-- game's dungeon entrance level. The map's id, canvas and level table are only
-- read. Pins keep their on-screen size as the map zooms.
--
-- Ctrl-click on a pin puts the game's map waypoint on the pin's own spot (the
-- map's own ctrl-click puts it under the cursor, a little off the pin) and
-- tracks it once the map closes. Pins only take clicks while Ctrl is held out
-- of a fight, so every other click still reaches the map, and in a fight the
-- map's own ctrl-click places it as before.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L

local Pins = {}
ns.MapPins = Pins

Pins.SIZE = 24 -- on screen, before the map's own scale
Pins.HOVER = 1.25           -- grows under the mouse
Pins.MERGE = 0.015 -- pins closer than this (fraction of the map) merge
Pins.LEVEL = 2100 -- PIN_FRAME_LEVEL_DUNGEON_ENTRANCE, if its table can't be read
Pins.ZONE = 3               -- Enum.UIMapType.Zone

Pins.COLORS = {
    alliance = { 0.44, 0.63, 0.91 },
    horde = { 0.88, 0.42, 0.35 },
    both = { 0.91, 0.76, 0.48 },
}
DUI.Palette.Roles("map.pin", Pins.COLORS)   -- a theme can replace them (Palette.lua)

-- Boats and zeppelins: { kind, continent, world x, world y, destination area,
-- fallback name }. Each dock is a stop on one of Forever's transport paths
-- (TaxiPathNode, build 1.60.1.70334, path id in the trailing comment). The
-- destination name comes from the game (AreaTable, C_Map.GetAreaInfo).
Pins.TRAVEL = {
    { "boat", 0, -3905, -586, 513, "Theramore Isle" },          -- 292 Menethil Harbor
    { "boat", 1, -4016, -4741, 150, "Menethil Harbor" },        -- 292 Theramore
    { "boat", 0, -3709, -575, 271, "Southshore" },              -- 11167 Menethil Harbor
    { "boat", 0, -3709, -575, 442, "Auberdine" },
    { "boat", 0, -1103, -555, 150, "Menethil Harbor" },         -- 11167 Southshore
    { "boat", 0, -1103, -555, 442, "Auberdine" },
    { "boat", 1, 6406, 823, 271, "Southshore" },                -- 11167 Auberdine
    { "boat", 1, 6406, 823, 150, "Menethil Harbor" },
    { "boat", 1, 6594, 760, 702, "Rut'theran Village" },        -- 293 Auberdine
    { "boat", 1, 8532, 1024, 442, "Auberdine" },                -- 293 Rut'theran Village
    { "boat", 1, 6548, 942, 17203, "Stormwind Harbor" },        -- 11616 Auberdine
    { "boat", 0, -8654, 1344, 442, "Auberdine" },               -- 11616 Stormwind Harbor
    { "boat", 0, -14278, 583, 392, "Ratchet" },                 -- 241 Booty Bay
    { "boat", 1, -1006, -3842, 35, "Booty Bay" },               -- 241 Ratchet
    { "boat", 1, -4197, 3287, 1108, "The Forgotten Coast" },    -- 303 Feathermoon
    { "boat", 1, -4348, 2444, 1116, "Feathermoon Stronghold" }, -- 303 the coast
    { "boat", 1, -6933, -4951, 16727, "Powderfuse Port" },      -- 11391 Steamwheedle Port
    { "boat", 0, -8232, -5801, 977, "Steamwheedle Port" },      -- 11391 Powderfuse Port
    { "zeppelin", 1, 1318, -4658, 1497, "Undercity" },          -- 302 Orgrimmar
    { "zeppelin", 0, 2062, 293, 1637, "Orgrimmar" },            -- 302 Undercity
    { "zeppelin", 1, 1361, -4631, 117, "Grom'gol Base Camp" },  -- 285 Orgrimmar
    { "zeppelin", 0, -12464, 232, 1637, "Orgrimmar" },          -- 285 Grom'gol
    { "zeppelin", 0, 2063, 235, 117, "Grom'gol Base Camp" },    -- 301 Undercity
    { "zeppelin", 0, -12407, 212, 1497, "Undercity" },          -- 301 Grom'gol
    { "zeppelin", 0, 545, 424, 16638, "Valanaar" },             -- 11398 Dalaran
    { "zeppelin", 2991, 1848, 569, 279, "Dalaran" },            -- 11398 Valanaar
    { "zeppelin", 1, -802, 367, 16638, "Valanaar" },            -- 11457 Skywatcher Plateau
    { "zeppelin", 2991, 1953, 1019, 17045, "Skywatcher Plateau" }, -- 11457 Valanaar
}

-- Forever's new dungeons. The game's Map table has no corpse point for them and
-- C_EncounterJournal.GetDungeonEntrancesForMap returns nothing, so their entrances
-- come from the Forever guides: { kind, instance map id, zone map, x, y, players,
-- name }. If the game's data gains one later, that wins and it can be dropped
-- here. Manor Mistmantle's entrance isn't known yet. Dungeons the client's Map
-- table doesn't list yet have false for the instance map id and show their name.
-- Dalaran sits on a zone border, so it has a pin on both maps.
Pins.ENTRANCES = {
    { "dungeon", 2998, 1437, 0.534, 0.653, 5, "Excavation Site: Wetlands" },
    { "dungeon", 2999, 1420, 0.633, 0.675, 5, "Ruins of Lordaeron" },
    { "dungeon", 3065, 1455, 0.435, 0.520, 5, "The Hall of Thanes" },
    { "dungeon", 2959, 1421, 0.696, 0.461, 5, "City of Dalaran" },
    { "dungeon", 2959, 1416, 0.085, 0.593, 5, "City of Dalaran" },
    { "dungeon", false, 1445, 0.753, 0.141, 5, "Alcaz Prison" },
    { "dungeon", false, 1447, 0.386, 0.332, 5, "Blackmaw Hold" },
    { "dungeon", false, 1449, 0.481, 0.061, 5, "Shaper's Terrace" },
    { "dungeon", false, 2548, 0.375, 0.373, 5, "Krol'dok Stronghold" },
    { "dungeon", false, 1434, 0.213, 0.278, 5, "Drowned City" },
}

local cfg, frame, drawnFor, drawnW, drawnScale
local pool, used = {}, 0
local spots = {} -- [mapID] = pins on that map (cached, the data never changes)

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end

local function map()
    local f = _G.WorldMapFrame
    local sc = type(f) == "table" and f.ScrollContainer
    local child = type(sc) == "table" and sc.Child
    if type(child) ~= "table" then return nil end
    return f, child
end

local function level(f)
    local m = f.pinFrameLevelsManager
    local d = type(m) == "table" and type(m.definitions) == "table" and m.definitions.PIN_FRAME_LEVEL_DUNGEON_ENTRANCE
    return type(d) == "table" and type(d.startLevel) == "number" and d.startLevel or Pins.LEVEL
end

local function want(key) return cfg ~= nil and cfg[key] ~= false end
-- Pin size on screen and opacity, from the settings.
function Pins.Size() return Pins.SIZE * (cfg and tonumber(cfg.mapPinScale) or 1) end
function Pins.Alpha() return cfg and tonumber(cfg.mapPinAlpha) or 1 end

function Pins.On() return want("mapDungeons") or want("mapFlights") or want("mapTravel") end

-- A world point's position on this map, or nil if it's off the map.
function Pins.Spot(continent, wx, wy, mapID)
    local vec = type(CreateVector2D) == "function" and CreateVector2D(wx, wy)
    if not vec then return nil end
    local _, pos = call(C_Map and C_Map.GetMapPosFromWorldPos, continent, vec, mapID)
    if type(pos) ~= "table" or type(pos.GetXY) ~= "function" then return nil end
    local x, y = pos:GetXY()
    if type(x) ~= "number" or type(y) ~= "number" or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x, y
end

local function areaName(id)
    local name = call(C_Map and C_Map.GetAreaInfo, id)
    return type(name) == "string" and name ~= "" and name or nil
end

-- One tooltip line for a pin: title and what it is.
local function instanceLine(e)
    local name = e[2] and call(GetRealZoneText, e[2])
    if type(name) ~= "string" or name == "" then name = L[e[7]] end
    if e[1] == "raid" then return name, string.format(L["Raid, %d players"], e[6]), "raid", e[2] end
    return name, L["Dungeon"], "dungeon", e[2]
end

-- Adds a pin, or merges it into a nearby one of the same family.
-- kindOf: "raid" or "dungeon" for an instance's line, which gets its level range;
-- instance: its map id, how that range is found whatever the zone's name.
local function add(list, family, kind, x, y, title, sub, kindOf, instance)
    for _, p in ipairs(list) do
        if p.family == family and math.abs(p.x - x) < Pins.MERGE and math.abs(p.y - y) < Pins.MERGE then
            p.lines[#p.lines + 1] = { title, sub, kindOf, instance }
            if kind == "raid" then p.kind = "raid" end
            return
        end
    end
    list[#list + 1] = { family = family, kind = kind, x = x, y = y, lines = { { title, sub, kindOf, instance } } }
end

-- All pins on a zone map, computed once.
function Pins.For(mapID)
    if spots[mapID] then return spots[mapID] end
    local list = {}
    local info = call(C_Map and C_Map.GetMapInfo, mapID)
    if type(info) == "table" and info.mapType == Pins.ZONE then
        local data = ns.MapPinsData or {}
        local known = {}
        for _, e in ipairs(data.instances or {}) do
            known[e[2]] = true
            local x, y = Pins.Spot(e[3], e[4], e[5], mapID)
            if x then add(list, "instance", e[1], x, y, instanceLine(e)) end
        end
        for _, e in ipairs(Pins.ENTRANCES) do
            if e[3] == mapID and not known[e[2]] then add(list, "instance", e[1], e[4], e[5], instanceLine(e)) end
        end
        for _, e in ipairs(data.flights or {}) do
            local x, y = Pins.Spot(e[2], e[3], e[4], mapID)
            if x then
                list[#list + 1] = { family = "flight", kind = "flight", side = e[5], x = x, y = y,
                    lines = { { L[e[6]], L["Flight master"] } } }
            end
        end
        for _, e in ipairs(Pins.TRAVEL) do
            local x, y = Pins.Spot(e[2], e[3], e[4], mapID)
            if x then
                local to = areaName(e[5]) or L[e[6]]
                local title = e[1] == "boat" and string.format(L["Boat to %s"], to) or string.format(L["Zeppelin to %s"], to)
                add(list, "travel", e[1], x, y, title, nil)
            end
        end
    end
    spots[mapID] = list
    return list
end

-- side: 1 Alliance, 2 Horde, 3 both. Whether you can use that flight master
-- (always, with mapFlightsAll on).
function Pins.Usable(side)
    if side == 3 or (cfg and cfg.mapFlightsAll == true) then return true end
    local mine = call(UnitFactionGroup, "player")
    if mine == "Alliance" then return side == 1 end
    if mine == "Horde" then return side == 2 end
    return true
end

function Pins.Shows(p)
    if p.family == "instance" then return want("mapDungeons") end
    if p.family == "travel" then return want("mapTravel") end
    return want("mapFlights") and Pins.Usable(p.side)
end

-- Only the flight boot is tinted by faction; other pins keep their colors.
local WHITE = { 1, 1, 1 }
function Pins.Color(p)
    if p.kind == "flight" then
        return Pins.COLORS[p.side == 1 and "alliance" or p.side == 2 and "horde" or "both"]
    end
    return WHITE
end

local function grow(b, on)
    local from = b.at or 1
    local to = on and Pins.HOVER or 1
    DUI.Motion.Tween(b, from, to, DUI.Motion.FAST, function(v)
        b.at = v
        b.icon:SetSize(Pins.Size() * v, Pins.Size() * v)
    end)
end

local function onEnter(b)
    grow(b, true)
    local p = b.pin
    if not p then return end
    GameTooltip:Hide()
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    local Tips = DUI.Tips
    Tips.Clear()
    for i, line in ipairs(p.lines) do
        if i > 1 then Tips.Gap() end
        Tips.Title(line[1])
        -- An instance's level range, colored for your level, read now so a level up shows.
        local range = line[3] and ns.MapLevels and ns.MapLevels.InstanceText(line[1], nil, line[3] == "raid", line[4]) or ""
        if line[2] then Tips.Sub(line[2] .. range) end
    end
    Tips.Hint(L["Ctrl-click: set a waypoint"])
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local function onLeave(b)
    grow(b, false)
    GameTooltip:Hide()
end

-- Whether a pin takes a click now: Ctrl held, out of a fight.
function Pins.Clickable()
    return type(IsControlKeyDown) == "function" and IsControlKeyDown() == true and not InCombatLockdown()
end

local clickable = false
local function setClicks(on)
    clickable = on
    for i = 1, #pool do
        if pool[i].SetMouseClickEnabled then pool[i]:SetMouseClickEnabled(on) end
    end
end

-- The waypoint's map and spot: this map if the game takes a waypoint on it,
-- else the nearest map above it that does, the spot carried over through world
-- coordinates. nil if none does.
function Pins.WaypointSpot(mapID, x, y)
    for _ = 1, 8 do
        if type(mapID) ~= "number" then return nil end
        if call(C_Map and C_Map.CanSetUserWaypointOnMap, mapID) ~= false then return mapID, x, y end
        local info = call(C_Map.GetMapInfo, mapID)
        local parent = type(info) == "table" and info.parentMapID
        local vec = type(CreateVector2D) == "function" and CreateVector2D(x, y)
        if type(parent) ~= "number" or parent == 0 or not vec then return nil end
        local cont, world = call(C_Map.GetWorldPosFromMapPos, mapID, vec)
        if type(cont) ~= "number" or type(world) ~= "table" then return nil end
        local _, pos = call(C_Map.GetMapPosFromWorldPos, cont, world, parent)
        if type(pos) ~= "table" or type(pos.GetXY) ~= "function" then return nil end
        x, y = pos:GetXY()
        if type(x) ~= "number" or type(y) ~= "number" or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
        mapID = parent
    end
end

-- Puts the map waypoint on a pin. Setting it with the map open places the game's
-- own waypoint pin at once; tracking it waits for the map to close, because the
-- client announces tracking changes inside the call, and the map's quest pins
-- refreshed from here would be tainted (blocked in a fight).
local trackOnClose = false
function Pins.SetWaypoint(p)
    local point = _G.UiMapPoint
    local mapID, x, y = Pins.WaypointSpot(drawnFor, p.x, p.y)
    if not mapID or type(point) ~= "table" or type(point.CreateFromCoordinates) ~= "function"
        or type(C_Map.SetUserWaypoint) ~= "function" then
        local red = _G.RED_FONT_COLOR
        if _G.UIErrorsFrame and _G.MAP_PIN_INVALID_MAP and red then
            UIErrorsFrame:AddMessage(MAP_PIN_INVALID_MAP, red:GetRGBA())
        end
        return
    end
    DUI.SafeCall(C_Map.SetUserWaypoint, point.CreateFromCoordinates(mapID, x, y))
    DUI.Sound.Kit("UI_MAP_WAYPOINT_CONTROL_CLICK")
    trackOnClose = true
end

function Pins.TrackWaypoint()
    if not trackOnClose then return end
    trackOnClose = false
    local ST = _G.C_SuperTrack
    if ST and type(ST.SetSuperTrackedUserWaypoint) == "function" and call(C_Map.HasUserWaypoint) == true then
        DUI.SafeCall(ST.SetSuperTrackedUserWaypoint, true)
    end
end

local function onMouseUp(b, mouse)
    if mouse ~= "LeftButton" or not b.pin or not Pins.Clickable() then return end
    Pins.SetWaypoint(b.pin)
end

local function button()
    used = used + 1
    local b = pool[used]
    if not b then
        b = CreateFrame("Frame", nil, frame)
        b:SetSize(Pins.SIZE, Pins.SIZE)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("CENTER")
        b.icon:SetSize(Pins.SIZE, Pins.SIZE)
        b.fade = {} -- tween key for its fade (the grow uses the button)
        b:EnableMouse(true)
        -- Hover only, so clicks still reach the map (zoom, pick a zone), except
        -- a ctrl-click (Pins.Clickable).
        if b.SetMouseClickEnabled then b:SetMouseClickEnabled(clickable) end
        b:SetScript("OnEnter", onEnter)
        b:SetScript("OnLeave", onLeave)
        b:SetScript("OnMouseUp", onMouseUp)
        pool[used] = b
    end
    return b
end

-- Scales and places every shown pin, also after a zoom or canvas resize. The
-- canvas grows as the map zooms, so pins shrink by the same factor.
function Pins.Place()
    local _, child = map()
    if not child then return end
    local w, h = child:GetWidth(), child:GetHeight()
    drawnW, drawnScale = w, child:GetScale()
    local s = drawnScale and drawnScale > 0 and 1 / drawnScale or 1
    for i = 1, used do
        local b = pool[i]
        b:SetScale(s)
        b:ClearAllPoints()
        b:SetPoint("CENTER", frame, "TOPLEFT", b.pin.x * w / s, -b.pin.y * h / s)
    end
end

function Pins.Draw()
    if not frame then return end
    for i = 1, used do pool[i]:Hide(); pool[i].pin = nil end
    used = 0
    local f = map()
    drawnFor = f and f.mapID or nil
    -- OpenMap's stitched map draws its own entrances, flight paths and boats.
    if not Pins.On() or type(drawnFor) ~= "number" or DUI.OpenMap.Stitched() then return end
    frame:SetFrameLevel(level(f))
    for _, p in ipairs(Pins.For(drawnFor)) do
        if Pins.Shows(p) then
            local b = button()
            b.pin = p
            b.icon:SetTexture(DUI.MEDIA .. "mappin-" .. p.kind .. ".png")
            local c = Pins.Color(p)
            DUI.Palette.Paint(b.icon, "SetVertexColor", c, 1)
            b.at = 1
            b:SetSize(Pins.Size(), Pins.Size())
            b.icon:SetSize(Pins.Size(), Pins.Size())
            b:Show()
            b:SetAlpha(0)
            DUI.Motion.Tween(b.fade, 0, Pins.Alpha(), DUI.Motion.FAST, function(v) b:SetAlpha(v) end)
        end
    end
    Pins.Place()
end

local function build()
    local f, child = map()
    if not f then return false end
    frame = CreateFrame("Frame", nil, child)
    frame:SetAllPoints(child)
    frame:EnableMouse(false)
    Pins.frame = frame
    -- Drawn from the map's own OnShow, which runs after the game's: a script
    -- on this frame, inside the map, would run inside the game's opening of it
    -- and taint the quest pins it places next (blocked in a fight).
    f:HookScript("OnShow", function() if frame:IsVisible() then Pins.Draw() end end)
    DUI.On("OpenMapStitched", function() if frame:IsVisible() then Pins.Draw() end end)
    -- Redraw on a new map, which the game's map canvases announce (the flight
    -- map too, hence the id check).
    Pins.MapSet = function()
        if frame:IsVisible() and f.mapID ~= drawnFor then Pins.Draw() end
    end
    local reg = _G.EventRegistry
    if reg and reg.RegisterCallback then reg:RegisterCallback("MapCanvas.MapSet", Pins.MapSet, Pins) end
    -- A zoom or canvas resize has no callback, so its scale and width are
    -- watched while the map is shown.
    -- Ctrl is watched the same way, for the pins' clicks.
    frame:SetScript("OnUpdate", function()
        if child:GetWidth() ~= drawnW or child:GetScale() ~= drawnScale then Pins.Place() end
        if Pins.Clickable() ~= clickable then setClicks(not clickable) end
    end)
    -- A waypoint set from a pin is tracked once the map has closed.
    f:HookScript("OnHide", function()
        setClicks(false)
        C_Timer.After(0, Pins.TrackWaypoint)
    end)
    return true
end

-- Waits for the map like a skin, but in no pack, so it works whether or not
-- the map is skinned.
ns.Engine.Register({ key = "worldmap.pins", apply = function()
    if frame then return end
    if not build() then return false end
    -- All off: hidden, so the per-frame map check costs nothing.
    frame:SetShown(Pins.On())
    Pins.Draw()
end })

-- The game's own quest area on the map (QuestBlobPinTemplate, a Blob frame) is
-- drawn at its own fill and outline alpha whatever the map's alpha is, so it
-- stayed at full strength while the map faded as you moved. It follows the
-- map's alpha here, through the pin's own fill and outline alpha.
Pins.BLOB_FILL, Pins.BLOB_BORDER = 128, 192   -- the pin's own (QuestBlobPinMixin:OnLoad)
local blobAlpha = setmetatable({}, { __mode = "k" })
function Pins.BlobFollow(b)
    -- Nothing of the game's fades in a fight: the outline keeps the game's strength then.
    if InCombatLockdown() then return end
    local f = _G.WorldMapFrame
    local a = type(f) == "table" and f.GetEffectiveAlpha and f:GetEffectiveAlpha()
    -- With a secret alpha above it the client answers nothing: drawn as the game does.
    if DUI.IsSecret(a) or type(a) ~= "number" then a = 1 end
    a = math.floor(math.max(0, math.min(1, a)) * 100 + 0.5) / 100
    if blobAlpha[b] == a then return end
    blobAlpha[b] = a
    b:SetFillAlpha(math.floor(Pins.BLOB_FILL * a + 0.5))
    b:SetBorderAlpha(math.floor(Pins.BLOB_BORDER * a + 0.5))
end

local blobsHooked = setmetatable({}, { __mode = "k" })
ns.Engine.Register({ key = "worldmap.questblob", apply = function()
    local f = _G.WorldMapFrame
    if type(f) ~= "table" or type(f.EnumeratePinsByTemplate) ~= "function" then return false end
    local found = false
    for b in f:EnumeratePinsByTemplate("QuestBlobPinTemplate") do
        found = true
        if not blobsHooked[b] and type(b.SetFillAlpha) == "function" and b.HookScript then
            blobsHooked[b] = true
            -- The pin runs its own OnUpdate while the map is shown.
            b:HookScript("OnUpdate", Pins.BlobFollow)
            Pins.BlobFollow(b)
        end
    end
    if not found then return false end
end })

function Pins.Start(c)
    cfg = c
    if frame then
        frame:SetShown(Pins.On())
        Pins.Draw()
    end
end
