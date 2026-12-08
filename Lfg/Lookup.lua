-- Location: where one player is now, asked with a quiet /who and read back from the
-- answer, one question at a time. Answers are kept for this session only, per player.
--
-- The game's Who list (LFGWhoListFrame, WhoList.lua) listens to WHO_LIST_UPDATE always
-- and ends every answer by turning the group finder to its Who tab and showing it. So
-- while the question is out, that event is taken away from the list when it is hidden
-- and listening, and given back once the answer has been read. A list the player has
-- open keeps listening: it shows the answer, which is what it is open for.
--
-- Only ever asked from a click: SendWho is restricted, and whether it works from a
-- timer or an event is unknown, so nothing here asks again on its own.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg
local L = DUI.L

local Lookup = {}
ns.Lookup = Lookup

Lookup.WAIT = 5    -- s to wait for the answer; one that comes later goes to chat as any /who's
Lookup.MAX = 50    -- rows the server sends at most (MAX_WHOS_FROM_SERVER)

local WHO_EVENT = "WHO_LIST_UPDATE"
local secret = DUI.IsSecret

-- Each player's last answer by slot (the key in lower case): { area or nil, time }.
local answers = {}
-- The question out: { key, slot, at = GetTime(), answered }.
local question
-- The game's Who list while its event is taken away.
local hushed
-- Whether the WHO_LIST_UPDATE being handled now is the lookup's own answer.
local mine = false

local function friends() return type(C_FriendList) == "table" and C_FriendList or nil end

local function now()
    if type(GetServerTime) == "function" then return GetServerTime() end
    return time()
end

local function plainString(v)
    if secret(v) or type(v) ~= "string" then return nil end
    return v
end

-- A player's key: ends trimmed, every run of spaces made one, and the link form
-- "Firstname-Surname" read as "Firstname Surname". Nil for a hidden, empty or
-- missing name, so a secret is never a table key.
function Lookup.Key(name)
    name = plainString(name)
    if not name then return nil end
    name = name:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if name == "" then return nil end
    if not name:find(" ", 1, true) then
        local first, last = name:match("^([^%-]+)%-([^%-]+)$")
        if first then return first .. " " .. last end
    end
    return name
end

local function slotOf(name)
    local key = Lookup.Key(name)
    return key and key:lower() or nil, key
end

local function fire(key) DUI.Fire("LfgLookup", key) end

-- The game's Who list, or nil before its addon has loaded.
local function whoList()
    local list = _G.LFGWhoListFrame
    return type(list) == "table" and list or nil
end

-- A Who page the player has open wants /who answers in the list, not in chat: the
-- game's (shown inside its shown window, even parked under Daylight UI's) or Daylight
-- UI's own.
local function whoShows()
    local list = whoList()
    if list and list:IsShown() then
        local parent = list:GetParent()
        if parent and parent:IsShown() then return true end
    end
    local page = ns.Who and ns.Who.page
    return page ~= nil and page:IsVisible()
end

local function hush()
    local list = whoList()
    if list and not list:IsVisible() and list:IsEventRegistered(WHO_EVENT) then
        list:UnregisterEvent(WHO_EVENT)
        hushed = list
    end
end

local function giveBack()
    if hushed then
        hushed:RegisterEvent(WHO_EVENT)
        hushed = nil
    end
end

local function setToUi(on)
    local F = friends()
    if F and F.SetWhoToUi then DUI.SafeCall(F.SetWhoToUi, on) end
end

local function finish(q)
    if question ~= q then return end
    question = nil
    giveBack()
    if not whoShows() then setToUi(false) end
    fire(q.key)
end

-- Gives up once WAIT seconds have passed, measured by the clock rather than trusting
-- the timer alone.
local function wait(q)
    local left = Lookup.WAIT - (GetTime() - q.at)
    C_Timer.After(left > 0 and left or 0, function()
        if question ~= q or q.answered then return end
        if GetTime() - q.at < Lookup.WAIT then return wait(q) end
        finish(q)
    end)
end

-- Whether a /who row names the player: as it comes, or without a "-Realm" after it.
local function names(fullName, slot)
    fullName = plainString(fullName)
    if not fullName then return false end
    local key = Lookup.Key(fullName)
    if key and key:lower() == slot then return true end
    local before = fullName:match("^(.+)%-[^%-]*$")
    key = before and Lookup.Key(before)
    return key ~= nil and key:lower() == slot
end

-- Reads the answer in the client's list: whether it is the lookup's (empty, or every
-- row is the player), and their zone. A /who typed in chat meanwhile answers with
-- other names, and is left to the game.
local function read(slot)
    local F = friends()
    if not (F and F.GetNumWhoResults and F.GetWhoInfo) then return false end
    local ok, count = DUI.SafeReturn(F.GetNumWhoResults)
    if not ok or secret(count) or type(count) ~= "number" then return false end
    local area
    for i = 1, math.min(count, Lookup.MAX) do
        local got, info = DUI.SafeReturn(F.GetWhoInfo, i)
        if not (got and type(info) == "table" and names(info.fullName, slot)) then return false end
        if area == nil then
            local zone = plainString(info.area)
            if zone and zone ~= "" then area = zone end
        end
    end
    return true, area
end

-- Registered before the window's and the Who page's handlers (this file loads first),
-- so they can ask Lookup.Mine() about the same answer.
DUI.RegisterEvent(WHO_EVENT, function()
    mine = false
    local q = question
    if q and not q.answered then
        local ours, area = read(q.slot)
        if ours then
            mine = true
            q.answered = true
            answers[q.slot] = { area = area, time = now() }
            fire(q.key)
            -- The event goes back a frame later: given back inside this dispatch, the
            -- game's list might still hear this very answer.
            C_Timer.After(0, function() finish(q) end)
            return
        end
    end
    -- Someone else's answer (a /who typed in chat) while the game's list can't hear:
    -- give it back at once so the game shows it, and take it away again next frame
    -- while the question is still waiting.
    if hushed then
        giveBack()
        if q and not q.answered then
            C_Timer.After(0, function()
                if question == q and not q.answered then hush() end
            end)
        end
    end
end)

-- During a WHO_LIST_UPDATE: true when it is the lookup's own answer, which no page
-- shows and which never turns or opens the window.
function Lookup.Mine() return mine end

function Lookup.Busy() return question ~= nil end

-- The game's /who does nothing while its rules switch the Who list off.
local function whoOff()
    local rules = Enum and Enum.GameRule
    local rule = type(rules) == "table" and rules.IngameWhoListDisabled or nil
    if rule == nil or not (type(C_GameRules) == "table" and C_GameRules.IsGameRuleActive) then return false end
    local ok, on = DUI.SafeReturn(C_GameRules.IsGameRuleActive, rule)
    return ok and on == true
end

function Lookup.Off() return whoOff() end

-- Asks where a player is. True when the question went out; false for a hidden or
-- empty name, while another is out, or while the game switches the Who list off.
function Lookup.Ask(name)
    local slot, key = slotOf(name)
    if not slot or question or whoOff() then return false end
    local F = friends()
    if not (F and F.SendWho and F.SetWhoToUi) then return false end
    local q = { key = key, slot = slot, at = GetTime() }
    question = q
    hush()
    -- Answers to the list, not chat lines, as the game's Who page asks while it shows.
    setToUi(true)
    local origin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social
    -- The quoted full name finds the player; the name tags don't (LFG Forever's test).
    if not DUI.SafeCall(F.SendWho, '"' .. key .. '"', origin) then
        finish(q)
        return false
    end
    wait(q)
    fire(key)
    return true
end

-- "searching" | "found", zone, time | "notfound", nil, time | nil (never answered).
function Lookup.State(name)
    local slot = slotOf(name)
    if not slot then return nil end
    if question and question.slot == slot and not question.answered then return "searching" end
    local a = answers[slot]
    if not a then return nil end
    if a.area then return "found", a.area, a.time end
    return "notfound", nil, a.time
end

-- Location's tooltip: its title and one line.
function Lookup.Tip(name)
    local title = L["Location"]
    local state, _, at = Lookup.State(name)
    if state == "searching" then return title, SEARCHING or L["Searching..."] end
    if state and type(at) == "number" then
        local minutes = math.max(1, math.floor((now() - at) / 60))
        return title, string.format(L["Looked up %s ago. Click to look again."], string.format(L["%d min"], minutes))
    end
    return title, L["Look up where this player is now, with /who."]
end
