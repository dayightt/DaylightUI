-- The one place that reads Questie's internals (when the player has Questie on).
-- Most of it isn't public API, so every read goes through a pcall with a type
-- check at each step, and any failure (a renamed module, a changed field) returns
-- nil so the caller falls back to its own way. Read-only, except for one hook on
-- Questie's functions (Bridge.WatchHover) and the highlight on its map icons
-- (Bridge.FocusIcons).
--
-- What it reads from Questie's source:
-- - QuestieLoader:ImportModule(name) returns the module, or an empty table for an
--   unknown name (Modules/Libs/QuestieLoader.lua:165).
-- - QuestieTooltips.lookupByKey["m_<npcId>"] (or "o_<objectId>") = { [k] = {
--   questId, starterId, ... } }: quests it starts and the player can take, filled by Questie's
--   available-quest pass (RegisterQuestStartTooltip, Tooltips/Tooltip.lua:78).
--   An entry with `objective` is a quest target, not a start.
-- - Questie.API.GetAvailableQuestsForNpc(id) / GetAvailableQuestsForObject(id) = the
--   same quests as a sorted list of ids, nil until Questie is ready. Newer versions
--   have these and keep the registry above to themselves.
-- - Questie.API.GetQuestObjectiveIconForUnit(guid) = an icon file path for the
--   first unfinished objective (Public/GetQuestObjectiveIconForUnit.lua,
--   Modules/QuestieNameplate.lua:315; Questie.icons in Questie.lua:230).

local _, ns = ...
local isSecret = DaylightUI.IsSecret

local Bridge = {
    -- Icon file name (Questie.icons) -> objective kind. Questie's nameplates show its
    -- object kind as loot (QuestieNameplate.lua:329).
    KIND = { slay = "kill", loot = "loot", object = "use", interact = "use", event = "explore" },
}
ns.Bridge = Bridge

-- A call into Questie that fails is kept for /dui bug, so a Questie update
-- that breaks this bridge can be seen in a report.
local function safe(fn, ...)
    local ok, a = pcall(fn, ...)
    if not ok then DaylightUI.NoteError(a); return nil end
    return a
end

local function api()
    local Q = _G.Questie
    return type(Q) == "table" and type(Q.API) == "table" and Q.API or nil
end

local function module(name)
    local L = _G.QuestieLoader
    if type(L) ~= "table" or type(L.ImportModule) ~= "function" then return nil end
    local m = L:ImportModule(name)
    return type(m) == "table" and m or nil
end

function Bridge.Loaded()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if type(loaded) ~= "function" or loaded("Questie") ~= true then return false end
    return type(_G.Questie) == "table"
end

-- One quest's icons grow and the other quests' fade, eased, on the world map and
-- minimap (while a quest name or one of its icons is hovered). id nil restores
-- them all. Only the frame's alpha and size are touched: Questie's own fades are
-- on the texture, and its frame alpha is only used for a party member's
-- objective at 0.5 (QuestieFrame.lua's draw), which is `base` here.
-- An icon grows by SetSize (its textures fill the frame), never by scale: each
-- one is placed by a CENTER offset in its own scaled units, from the minimap's
-- middle or (Questie 12.21's HereBeDragons) from one layer spanning the world
-- map, whose zoom sets every icon's scale and divides the offset by it. A scale
-- of ours pushed the icon away from its spot and undid the zoom's size, so it
-- shrank and jumped as the mouse or the zoom moved.
-- A grown icon keeps the mouse area it had at rest (hit rect insets): grown
-- under a still mouse, it took the mouse from the icon or the bare map it was
-- over (where Questie hovers a patrol path), that hover ended, all shrank back,
-- and the hover began again, a few times a second.
-- Each one is tracked in `lit` with its state so it's restored when left.
local lit = {}
local LIT_KEY = {}

local function keepReach(icon, s)
    local w, h = icon:GetSize()
    if type(w) ~= "number" or type(h) ~= "number" or s <= 0 then return end
    local k = 1 - 1 / s
    icon:SetHitRectInsets(w * k / 2, w * k / 2, h * k / 2, h * k / 2)
end

-- Questie resized the icon itself meanwhile (a map change, its icon size
-- setting): that size is the icon's resting size now, so a later restore doesn't
-- put back the old one.
local function rebase(icon, e)
    local w, h = icon:GetSize()
    if type(w) ~= "number" or type(h) ~= "number" then return end
    if math.abs(w - e.setW) > 0.01 or math.abs(h - e.setH) > 0.01 then
        e.w, e.h, e.setW, e.setH = w, h, w, h
        e.s, e.fromS = 1, 1
        icon:SetHitRectInsets(0, 0, 0, 0)
    end
end

-- Questie reused this frame for something else; its draw already reset alpha and
-- size, so only the mouse area is left to undo.
local function recycled(icon, e)
    if icon.data == e.data then return false end
    icon:SetHitRectInsets(0, 0, 0, 0)
    lit[icon] = nil
    return true
end

local function litStep(t)
    for icon, e in pairs(lit) do
        if not recycled(icon, e) then
            rebase(icon, e)
            if t >= 1 then
                e.a, e.s = e.toA, e.toS
            else
                e.a, e.s = e.fromA + (e.toA - e.fromA) * t, e.fromS + (e.toS - e.fromS) * t
            end
            icon:SetAlpha(e.a)
            if e.fromS ~= e.toS then     -- fading icons keep their size
                e.setW, e.setH = e.w * e.s, e.h * e.s
                icon:SetSize(e.setW, e.setH)
                keepReach(icon, e.s)
            end
        end
    end
end

local function litDone()
    for icon, e in pairs(lit) do
        if e.toA == e.base and e.toS == 1 then lit[icon] = nil end
    end
end

function Bridge.FocusIcons(id, dim, grow)
    if not id and next(lit) == nil then return end
    safe(function()
        for icon, e in pairs(lit) do
            if not recycled(icon, e) then
                rebase(icon, e)
                e.fromA, e.fromS, e.toA, e.toS = e.a, e.s, e.base, 1
            end
        end
        local map = id and Bridge.Loaded() and module("QuestieMap")
        local byQuest = map and map.questIdFrames
        for quest, names in pairs(type(byQuest) == "table" and byQuest or {}) do
            for _, name in pairs(type(names) == "table" and names or {}) do
                local icon = _G[name]
                if type(icon) == "table" and icon:IsVisible() then
                    local e = lit[icon]
                    local w, h = icon:GetSize()
                    if not e and type(w) == "number" and type(h) == "number" then
                        local data = icon.data
                        local o = type(data) == "table" and data.ObjectiveData
                        local base = type(o) == "table" and o.IsPartyObjective and 0.5 or 1
                        e = { base = base, a = base, s = 1, fromA = base, fromS = 1, data = data,
                            w = w, h = h, setW = w, setH = h }
                        lit[icon] = e
                    end
                    if e then
                        e.toA = quest == id and e.base or e.base * dim
                        e.toS = quest == id and grow or 1
                    end
                end
            end
        end
        local M = DaylightUI.Motion
        M.Tween(LIT_KEY, 0, 1, M.FAST, litStep, litDone)
    end)
end

-- Calls fn(questID) while one of Questie's icons is hovered on either map, and
-- fn(nil) when it's left; fn nil stops. Questie's own white flash over the
-- quest's other icons stays off meanwhile. Both come from one hook:
-- QuestieWaypoints.SetHighlighted(data, on) runs on every icon's enter and leave
-- and is looked up at call time (Tooltips/MapIconTooltip.lua:117), since each
-- icon's OnEnter is stored per frame from before this addon loads. The flash
-- right after it only runs while `data.touchedPins` is empty, and its reset on
-- leave clears what's set here.
function Bridge.WatchHover(fn)
    Bridge.onHover = fn
    if Bridge.hooked or not (fn and Bridge.Loaded()) then return end
    local m = module("QuestieWaypoints")
    if not (m and type(m.SetHighlighted) == "function") then return end
    Bridge.hooked = true
    hooksecurefunc(m, "SetHighlighted", function(data, on)
        if not Bridge.onHover or type(data) ~= "table" then return end
        if on then data.touchedPins = data.touchedPins or {} end
        safe(Bridge.onHover, on and type(data.Id) == "number" and data.Id or nil)
    end)
end

-- Quests an NPC (or an object, `object` true) starts that Questie says the player
-- can take: { questID, ... } (a sorted copy), or nil without Questie.
function Bridge.NpcQuests(id, object)
    if type(id) ~= "number" or not Bridge.Loaded() then return nil end
    return safe(function()
        local a = api()
        local ask = a and a[object and "GetAvailableQuestsForObject" or "GetAvailableQuestsForNpc"]
        local ids = type(ask) == "function" and ask(id) or nil
        if type(ids) == "table" then return ids end
        local m = module("QuestieTooltips")
        local byKey = m and m.lookupByKey
        if type(byKey) ~= "table" then return nil end
        local out, seen = {}, {}
        local entries = byKey[(object and "o_" or "m_") .. id]
        for _, e in pairs(type(entries) == "table" and entries or {}) do
            local id = type(e) == "table" and e.starterId ~= nil and e.questId
            if type(id) == "number" and not seen[id] then
                seen[id] = true
                out[#out + 1] = id
            end
        end
        table.sort(out)
        return out
    end)
end

-- What Questie would show on this unit's nameplate, as an objective kind.
function Bridge.PlateKind(guid)
    if type(guid) ~= "string" or isSecret(guid) then return nil end
    local a = Bridge.Loaded() and api()
    if not a or a.isReady ~= true or type(a.GetQuestObjectiveIconForUnit) ~= "function" then return nil end
    return safe(function()
        local path = a.GetQuestObjectiveIconForUnit(guid)
        if type(path) ~= "string" then return nil end
        local file = string.match(string.lower(path), "([%w_]+)%.%w+$")
        return file and Bridge.KIND[file] or nil
    end)
end
