-- Mouse handling on the list. On a quest: clicking its icon makes it the priority
-- (the minimap arrow points to it, clicking again clears it), click opens the map
-- to it (out of combat), shift-click stops tracking or links it into an open chat
-- box (each click's action is configurable, Clicks.Binding), right-click opens the
-- menu (Quest details opens the card in Details.lua), and hovering shows a tooltip
-- beside the list. Section headers and zone names fold. Achievements open their
-- window. Only safe game functions are called (C_Map.OpenWorldMap, never the
-- quest map's own Lua, which taints the map).

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L

local Clicks = {}
ns.Clicks = Clicks

Clicks.MAP_IN_COMBAT = L["Can't open the map in combat."]
Clicks.IN_COMBAT = L["Can't do that in combat."]
Clicks.LINK_NO_CHAT = L["Open a chat box first to link it."]
-- Tooltip hints, one click per line.
Clicks.HINTS = { L["Click the icon: make it your priority"], L["Click: show on map"], L["Shift-click: stop tracking"],
                 L["Right-click: more"] }
-- The quest journal's rows (Journal.lua) have their own clicks.
Clicks.JOURNAL_HINTS = { L["Click: open it"], L["Shift-click: track or stop tracking"], L["Right-click: more"] }
-- What a click can do (clicks.click/shift/ctrl/alt on the Tracker page) and its
-- wording in a hint.
Clicks.ACTIONS = { "map", "details", "priority", "fold", "untrack", "link", "none" }
Clicks.ACTION_WORDS = { map = L["show on map"], details = L["quest details"], priority = L["make it your priority"],
                        fold = L["fold it"], untrack = L["stop tracking"],
                        link = L["link in chat"] }
Clicks.BUTTONS = { "click", "shift", "ctrl", "alt" }
Clicks.BUTTON_HINT = { click = L["Click: %s"], shift = L["Shift-click: %s"], ctrl = L["Ctrl-click: %s"], alt = L["Alt-click: %s"] }
Clicks.DEFAULT = { click = "map", shift = "untrack", ctrl = "priority", alt = "fold" }
Clicks.ACH_HINTS = { L["Click: open achievements"], L["Shift-click: stop tracking"] }
Clicks.TIP_GAP = 44        -- keeps the tooltip clear of the item column (34 + 10)
Clicks.ICON_HIT = 18       -- the icon area of a quest row, up to where the title starts
Clicks.MENU_TEXT = { map = L["Show on map"], details = L["Quest details"], share = L["Share@@quest"],
                     untrack = L["Stop tracking"], abandon = L["Abandon"],
                     priority = L["Make it your priority"], fold = L["Fold this quest"],
                     turnin = L["Show hand-in on map"], link = L["Link in chat"], wowhead = L["Wowhead link"],
                     group = L["Find a group@@action"] }
-- Same link Questie's own Forever menu uses.
Clicks.WOWHEAD = DUI.IS_RETAIL and "https://www.wowhead.com/quest=" or "https://www.wowhead.com/forever/quest="

local function refuse(text)
    DUI.ShowError(text)
end

function Clicks.Attach(f)
    if f.clicksAttached then return end
    f.clicksAttached = true
    f:SetScript("OnClick", function(self, button) DUI.SafeCall(Clicks.OnClick, self, button) end)
    f:SetScript("OnEnter", function(self) DUI.SafeCall(Clicks.OnEnter, self) end)
    f:SetScript("OnLeave", function(self) DUI.SafeCall(Clicks.OnLeave, self) end)
    if f.kind == "zone" then
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) DUI.SafeCall(ns.Tracker.ZoneDragStart, self) end)
        f:SetScript("OnDragStop", function() DUI.SafeCall(ns.Tracker.ZoneDragStop) end)
    end
end

-- Whether Daylight UI may open the map or turn it. Not in the game's controller
-- mode: the map redoes its controller buttons whenever it turns, and once that
-- ran from addon code the game refuses its own buttons until a reload.
function Clicks.CanTurnMap()
    return not DUI.Pad.On()
end

-- mapID: a specific map (the turn-in's), otherwise the quest's. The quest's pin
-- isn't pinged: asked from an addon, the game builds its ping pin tainted and
-- keeps it, and later map refreshes that reach it are blocked in a fight.
function Clicks.OpenMap(questID, mapID)
    if InCombatLockdown() then refuse(Clicks.MAP_IN_COMBAT); return end
    if not Clicks.CanTurnMap() or not (C_Map and C_Map.OpenWorldMap) then return end
    mapID = mapID or (type(GetQuestUiMapID) == "function" and GetQuestUiMapID(questID, true))
    DUI.SafeCall(C_Map.OpenWorldMap, (type(mapID) == "number" and mapID > 0) and mapID or nil)
end

-- Every start and stop of tracking a quest goes through here (fn is the game's
-- call). The game sends QUEST_WATCH_LIST_CHANGED inside that call, so an open
-- world map would rebuild its quest pins and controller buttons as part of the
-- addon's click: pins blocked in a fight, and Back and interact refused until a
-- reload. The map sits out this one event and catches up at its next refresh.
local WATCH_EVENT = "QUEST_WATCH_LIST_CHANGED"
function Clicks.Watch(fn, questID)
    if type(fn) ~= "function" then return end
    local waiting = {}
    for _, name in ipairs({ "WorldMapFrame", "QuestMapFrame" }) do
        local frame = _G[name]
        if type(frame) == "table" and frame:IsEventRegistered(WATCH_EVENT) then
            frame:UnregisterEvent(WATCH_EVENT)
            waiting[#waiting + 1] = frame
        end
    end
    DUI.SafeCall(fn, questID)
    for _, frame in ipairs(waiting) do frame:RegisterEvent(WATCH_EVENT) end
end

-- Whether the mouse is in the icon area of the row (the row is a single button).
function Clicks.OnIcon(f)
    if type(f.IsMouseOver) ~= "function" then return false end
    local w, h = f:GetWidth() or 0, f:GetHeight() or 0
    return f:IsMouseOver(2, math.max(0, h - Clicks.ICON_HIT), -4, -math.max(0, w - Clicks.ICON_HIT)) == true
end

-- The game's priority quest: its icon in the gradient, the minimap arrow on it.
function Clicks.Focus(q)
    local ST = C_SuperTrack
    if not (ST and ST.SetSuperTrackedQuestID) then return end
    local on = ST.GetSuperTrackedQuestID and ST.GetSuperTrackedQuestID() == q.id
    if DUI.Sound then DUI.Sound.Play("click") end   -- same click as the journal's Focus
    if on and ns.Route then ns.Route.LetGo(q.id) end
    DUI.SafeCall(ST.SetSuperTrackedQuestID, on and 0 or q.id)
end

-- Inserts the quest's link into an open chat box (DUI.InsertLink, which never
-- hands the box the keyboard from Daylight UI's code). Returns true if it went
-- in. Never opens a box: ChatFrame_OpenChat from addon code writes the box's
-- fields tainted. Both the tracker and the journal link through here; callers
-- check IsModifiedClick("CHATLINK") themselves.
function Clicks.LinkQuest(questID)
    local l = type(GetQuestLink) == "function" and GetQuestLink(questID)
    if type(l) ~= "string" then return false end
    return DUI.InsertLink(l)
end
local link = Clicks.LinkQuest

-- What the player set a click to do ("click", "shift", "ctrl", "alt").
function Clicks.Binding(button)
    local v = DUI:Get("Quests", "clicks." .. button)
    if v == "none" or Clicks.ACTION_WORDS[v] then return v end
    return Clicks.DEFAULT[button] or "none"
end

local function held()
    if IsShiftKeyDown and IsShiftKeyDown() then return "shift" end
    if IsControlKeyDown and IsControlKeyDown() then return "ctrl" end
    if IsAltKeyDown and IsAltKeyDown() then return "alt" end
    return "click"
end

-- Tooltip hints built from the bindings: the icon, each click that does
-- something, and the menu.
function Clicks.Hints()
    local out = { L["Click the icon: make it your priority"] }
    for _, b in ipairs(Clicks.BUTTONS) do
        local a = Clicks.Binding(b)
        if a == "map" and not Clicks.CanTurnMap() then a = "details" end
        if a ~= "none" then out[#out + 1] = Clicks.BUTTON_HINT[b]:format(Clicks.ACTION_WORDS[a]) end
    end
    out[#out + 1] = L["Right-click: more"]
    return out
end

-- A pop-up from the client's list opens its quest in the talk window (the game's
-- AutoQuestPopupBlockMixin:OnMouseUp) and leaves the list. Left button only.
Clicks.POPUP_HINT = { OFFER = L["Click: view the quest"], COMPLETE = L["Click: complete the quest"] }
function Clicks.Popup(q, button)
    if button == "RightButton" then return end
    local open = q.popup == "COMPLETE" and ShowQuestComplete or ShowQuestOffer
    if type(open) == "function" then DUI.SafeCall(open, q.id) end
    if type(RemoveAutoQuestPopUp) == "function" then RemoveAutoQuestPopUp(q.id) end
    ns.Tracker.Queue(true)
end

function Clicks.Quest(q, button, f)
    if q.popup then return Clicks.Popup(q, button) end
    if button == "RightButton" then return Clicks.Menu(q, f) end
    -- Chat box open: a click links first.
    if IsModifiedClick and IsModifiedClick("CHATLINK") and link(q.id) then return end
    local which = held()
    if which == "click" and Clicks.OnIcon(f) then return Clicks.Focus(q) end
    local action = Clicks.Binding(which)
    if which == "click" and action == "map" and q.auto then
        if type(ShowQuestComplete) == "function" then ShowQuestComplete(q.id) end
        return
    end
    if action ~= "none" then Clicks.Do(action, q) end
end

function Clicks.Achievement(a, button, f)
    if a.track then return ns.Sections.Click(a, button, f) end
    if IsShiftKeyDown and IsShiftKeyDown() then
        local kinds, stop = Enum and Enum.ContentTrackingType, Enum and Enum.ContentTrackingStopType
        if C_ContentTracking and C_ContentTracking.StopTracking and kinds then
            C_ContentTracking.StopTracking(kinds.Achievement, a.id, stop and stop.Manual or 0)
        end
        return
    end
    DUI.ShowAchievement(a.id)
end

function Clicks.OnClick(f, button)
    local b = f.block
    if not b then return end
    if b.kind == "zone" and ns.Tracker.ZoneDropped() then return end
    if b.kind == "header" and b.id == "quests" and button == "RightButton" then return Clicks.ZoneMenu(f) end
    if b.kind == "zone" and IsShiftKeyDown and IsShiftKeyDown() then ns.Tracker.FoldZoneQuests(b.label)
    elseif b.kind == "header" or b.kind == "zone" then ns.Tracker.ToggleFold(b.id)
    elseif b.kind == "ach" then Clicks.Achievement(b.ach, button, f)
    elseif b.scen then ns.Scenario.OnClick(f, button)
    elseif b.kind == "quest" then Clicks.Quest(b.quest, button, f) end
end

-- Right-click the Quests header: an order for the zones. Dragging a zone name
-- sets one too; the last row hands the zones back to the quest order setting.
Clicks.ZONE_MENU_KEYS = { "zonesAZ", "zonesLevel", "zonesLog" }
Clicks.ZONE_MENU = { zonesAZ = L["Sort zones A to Z"], zonesLevel = L["Sort zones by level"],
                     zonesLog = L["Zones in the usual order"] }
function Clicks.ZoneMenu(f)
    local W = DUI.Widgets
    if not (W and W.OpenMenu) then return end
    local current = not ns.Tracker.ZoneOrder() and "zonesLog" or nil
    W.OpenMenu(f, Clicks.ZONE_MENU_KEYS, Clicks.ZONE_MENU, current,
        function(k) DUI.SafeCall(ns.Tracker.SortZonesBy, k) end)
end

-- The menu, Questie's entries in its own wording and order. Flat (the menu has
-- no submenus), each row only when it applies.
function Clicks.MenuKeys(q)
    if q.task then
        -- A bonus objective is only where you stand: no map to open, nothing to untrack.
        local keys = { "priority", "fold", Clicks.CanTurnMap() and "map" or nil }
        if q.task == "bonus" and not q.threat then keys = { "fold" } end
        if ns.Sections.CanGroup(q.id) then keys[#keys + 1] = "group" end
        keys[#keys + 1] = "wowhead"
        if q.watched then keys[#keys + 1] = "untrack" end
        return keys
    end
    local keys = { "priority", "fold", Clicks.CanTurnMap() and "map" or nil }
    if Clicks.CanTurnMap() and q.state == "ready" and #ns.Spots.TurnIn(q.id) > 0 then keys[#keys + 1] = "turnin" end
    keys[#keys + 1] = "details"
    if ns.Journal.CanShare(q) then keys[#keys + 1] = "share" end
    if ns.Sections.CanGroup(q.id) then keys[#keys + 1] = "group" end
    keys[#keys + 1] = "wowhead"
    keys[#keys + 1] = "untrack"
    if ns.Journal.CanAbandon(q) then keys[#keys + 1] = "abandon" end
    return keys
end

local function priority(q)
    local ST = C_SuperTrack
    return ST and ST.GetSuperTrackedQuestID and ST.GetSuperTrackedQuestID() == q.id
end

-- Row labels for this quest. The toggles say what a click does right now.
function Clicks.MenuText(q)
    local t = {}
    for k, v in pairs(Clicks.MENU_TEXT) do t[k] = v end
    if priority(q) then t.priority = L["Stop being your priority"] end
    if ns.Tracker.Folds()["q" .. q.id] then t.fold = L["Unfold"] end
    return t
end

-- Rows other addons add (DaylightUI.API's AddQuestMenu), before Stop tracking and
-- Abandon so those two stay at the bottom.
function Clicks.PluginRows(q, keys, text)
    local R = DUI.APIReport
    if type(R) ~= "table" or not R.QuestMenu then return end
    local tail = {}
    while keys[#keys] == "untrack" or keys[#keys] == "abandon" do
        table.insert(tail, 1, table.remove(keys))
    end
    R.QuestMenu(q, keys, text)
    for _, k in ipairs(tail) do keys[#keys + 1] = k end
end

function Clicks.Do(k, q)
    local R = DUI.APIReport
    if type(k) == "string" and k:sub(1, 7) == "plugin:" then
        if type(R) == "table" and R.QuestMenuClick then R.QuestMenuClick(k, q) end
        return
    end
    if not q.task and (k == "map" or k == "turnin") and not Clicks.CanTurnMap() then k = "details" end
    if q.task and (k == "map" or k == "details") then
        -- The game opens a map for world quests and threats only.
        if q.task == "world" or q.threat then
            local zone = C_TaskQuest and C_TaskQuest.GetQuestZoneID and C_TaskQuest.GetQuestZoneID(q.id)
            Clicks.OpenMap(q.id, zone)
        end
    elseif q.task and k == "untrack" then
        if q.watched then Clicks.Watch(C_QuestLog.RemoveWorldQuestWatch, q.id) end
    elseif k == "group" then ns.Sections.FindGroup(q.id)
    elseif k == "map" then ns.Journal.OpenTo(q.id)
    elseif k == "details" then ns.Details.Toggle(q)
    elseif k == "priority" then Clicks.Focus(q)
    elseif k == "fold" then ns.Tracker.ToggleFold("q" .. q.id)
    elseif k == "turnin" then
        -- The turn-in's map; the ping lands on the quest there.
        local spot = ns.Spots.TurnIn(q.id)[1]
        ns.Journal.OpenTo(q.id, spot and spot.map)
    elseif k == "link" then
        if not link(q.id) then refuse(Clicks.LINK_NO_CHAT) end
    elseif k == "wowhead" then
        DUI.Widgets.Prompt(L["Wowhead link (Ctrl+C copies it):"], Clicks.WOWHEAD .. q.id)
    elseif k == "share" then
        ns.Journal.Share(q)
    elseif k == "untrack" then
        if C_QuestLog then Clicks.Watch(C_QuestLog.RemoveQuestWatch, q.id) end
    elseif k == "abandon" then
        -- A custom yes/no box. The game's QuestMapQuestOptions_AbandonQuest is quest
        -- map Lua, and called tainted its popup broke, the controller UI too.
        ns.Journal.AbandonPopup(q)
    end
end

function Clicks.Menu(q, f)
    local W = DUI.Widgets
    if not (W and W.OpenMenu) then return end
    local keys, text = Clicks.MenuKeys(q), Clicks.MenuText(q)
    Clicks.PluginRows(q, keys, text)
    W.OpenMenu(f, keys, text, nil, function(k) DUI.SafeCall(Clicks.Do, k, q) end)
end

-- An objective's count as a color: red, amber, green once done.
local function objColor(o)
    local Tips = DUI.Tips
    if o.kind == "count" then return Tips.Progress(o.have, o.need) end
    if o.kind == "bar" then return Tips.Progress(o.pct, 100) end
    if o.done then return Tips.GOOD end
end

-- One objective and its count in a tooltip. The game's tooltip never wraps the left
-- side of a two-sided line, so a long objective was cut short ("Marca de honor de la
-- Cuenc..."): there the count goes first on one line that wraps, as the game writes it.
-- The Rich card wraps a row's label by itself, so it keeps the two sides, and with them
-- the count's progress color; written count first it would read the line as a quest
-- objective and draw it as one.
function Clicks.Objective(text, count, color)
    local Tips = DUI.Tips
    if DUI.API.TooltipStyle() == "rich" then
        Tips.Line(text, count, color)
    elseif count ~= "" and color then
        Tips.Text(DUI.Win.Parts.Hex(color) .. count .. "|r " .. text)
    else
        Tips.Text((count ~= "" and (count .. " ") or "") .. text)
    end
end

-- Same look as every DUI.Tips tooltip, with the clicks in the accent.
-- hints: the clicks for the row it belongs to (the tracker's by default).
-- With rowTipKind "details" it also carries the quest's story and every reward,
-- read the same way as the Quest details card.
function Clicks.QuestTip(q, hints)
    local GT, Tips = GameTooltip, DUI.Tips
    local look = ns.Tracker.Look()
    -- What a world quest or bonus objective pays is why you'd do it: always shown.
    local full = q.task ~= nil or DUI:Get("Quests", "rowTipKind") == "details"
    Tips.Clear()
    local party = IsInGroup and IsInGroup() and GT.SetQuestPartyProgress
            and pcall(GT.SetQuestPartyProgress, GT, q.id, false, false)
    if not party then
        Tips.Title(q.title, ns.Look.TitleColor(look, q))
        -- The level in its difficulty color, like the log, and the zone on its own line.
        -- Its tag (dungeon, PvP, elite, raid) after the level, in the tag's color, as in the tracker.
        local tag = DUI:Get("Quests", "questTags") ~= false and ns.Look.TagText(look, q.tag) or nil
        local level = ns.Look.Level(q)
        Tips.Sub(tag and L["Level %s · %s"]:format(level, tag) or L["Level %s"]:format(level))
        if q.zone and q.zone ~= "" then Tips.Sub(q.zone) end
        if q.left then Tips.Sub(L["%s left"]:format(q.left)) end
    end
    local story = full and not q.task and ns.Details.Text(q)
    if story then Tips.Text(story) end
    if not party then
        if #q.objs > 0 then Tips.Gap() end
        for _, o in ipairs(q.objs) do
            local right = o.kind == "count" and (o.have .. "/" .. o.need) or (o.kind == "bar" and (o.pct .. "%")) or ""
            Clicks.Objective(o.text, right, objColor(o))
        end
    end
    if full then
        local rewards = ns.Details.Rewards(q.id)
        if #rewards > 0 then
            Tips.Gap()
            Tips.Sub(L["Rewards"])
            for _, line in ipairs(rewards) do Tips.Text(line, Tips.VALUE) end
        end
    elseif not party then
        local ok, money = pcall(GetQuestLogRewardMoney, q.id)
        if ok and type(money) == "number" and money > 0 then
            Tips.Gap()
            -- Under its heading: beside it the value sat far off at the edge, and a long
            -- reward had no room.
            Tips.Sub(L["Rewards"])
            Tips.Text(DUI.MoneyString(money), Tips.MONEY)
        end
    end
    Tips.Gap()
    for _, h in ipairs(hints or Clicks.Hints()) do Tips.Hint(h) end
    Tips.Flush(GT)
end

function Clicks.AchievementTip(a)
    local Tips = DUI.Tips
    Tips.Clear()
    Tips.Title(a.title)
    for _, o in ipairs(a.objs) do
        if o.kind == "count" then Clicks.Objective(o.text, o.have .. "/" .. (o.range or o.need), objColor(o)) else Tips.Sub(o.text) end
    end
    Tips.Gap()
    for _, h in ipairs(a.track and ns.Sections.Hints(a) or Clicks.ACH_HINTS) do Tips.Hint(h) end
    Tips.Flush(GameTooltip)
end

-- Under the mouse the icon lights up or the title lifts, depending on which part
-- the mouse is over. Follows the mouse while it's on the row.
function Clicks.Part(f)
    local b = f.block
    return (b and b.kind == "quest" and Clicks.OnIcon(f)) and "icon" or "row"
end

local function follow(self)
    local part = Clicks.Part(self)
    if part ~= self.hoverPart then
        self.hoverPart = part
        ns.Rows.Hover(self, part)
    end
end

function Clicks.OnEnter(f)
    if f.block and f.block.scen then return ns.Scenario.OnEnter(f) end
    if f.kind == "header" or f.kind == "zone" then
        ns.Rows.Hover(f, true)
    else
        f.hoverPart = nil
        follow(f)
        f:SetScript("OnUpdate", follow)
    end
    local b = f.block
    if b and (b.kind == "quest" or b.kind == "ach") then ns.Tracker.HoverDim(f) end
    if not (b and GameTooltip) or b.kind == "header" or b.kind == "zone" then return end
    if not DUI:Get("Quests", "rowTips") then return end
    GameTooltip:SetOwner(f, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPRIGHT", f, "TOPLEFT", -Clicks.TIP_GAP, 0)
    if b.kind == "quest" and b.quest.popup then
        DUI.Tips.Clear()
        DUI.Tips.Title(b.quest.title, ns.Look.TitleColor(ns.Tracker.Look(), b.quest))
        DUI.Tips.Hint(Clicks.POPUP_HINT[b.quest.popup])
        DUI.Tips.Flush(GameTooltip)
    elseif b.kind == "quest" then
        Clicks.QuestTip(b.quest)
    else
        Clicks.AchievementTip(b.ach)
    end
    GameTooltip:Show()
end

function Clicks.OnLeave(f)
    local d = ns.Tracker.zoneDrag
    if d and d.frame == f then return end   -- a dragged zone stays lit until it's dropped
    if f.kind == "quest" or f.kind == "ach" then f:SetScript("OnUpdate", nil) end
    f.hoverPart = nil
    ns.Rows.Hover(f, false)
    if f.kind == "quest" or f.kind == "ach" then ns.Tracker.HoverDim(nil) end
    if GameTooltip then GameTooltip:Hide() end
end
