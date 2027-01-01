-- Location: where one player is now, asked with a quiet /who and read back from the
-- answer, one question at a time. Answers are kept for this session only, per player.
--
-- The game's Who list (LFGWhoListFrame, WhoList.lua) listens to WHO_LIST_UPDATE always
-- and ends every answer by turning the group finder to its Who tab and showing it. So
-- while the question is out, that event is taken away from the list when it is hidden
-- and listening, and given back a frame after the answer has been read (never inside
-- the answer's own dispatch: whether the list would then hear that very answer is
-- unknown). A list the player has open keeps listening: it shows the answer, which is
-- what it is open for.
--
-- Any answer while the question is out is its answer, and the player's row is found
-- by name among its rows. When that answer didn't name them (not found, given up, or
-- a /who typed just before the click came first), the lookup's own answer may still
-- come: for LATE seconds the list stays deaf and an answer naming only that player
-- (or no one) is dropped. Any other answer the list couldn't hear is a /who someone
-- typed, and Daylight UI's window shows it on Who as the game's list would.
--
-- On retail the game's Who list is a tab of its Friends window, and that window does the
-- listening, so there it is the one kept deaf while its Who tab isn't in view.
--
-- Only ever asked from a click: SendWho is restricted, and whether it works from a
-- timer or an event is unknown, so nothing here asks again on its own.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg
local L = DUI.L

local Lookup = {}
ns.Lookup = Lookup

Lookup.WAIT = 5    -- s to wait for the answer
Lookup.LATE = 30   -- s a late answer is still kept away from the game's Who list (a guess: how late the server can be is unknown)
Lookup.MAX = 50    -- rows the server sends at most (MAX_WHOS_FROM_SERVER)

local WHO_EVENT = "WHO_LIST_UPDATE"
local secret = DUI.IsSecret

-- Each player's last answer by slot (the key in lower case): { area or nil, time }.
local answers = {}
-- The question out: { key, slot, at = GetTime(), answered }.
local question
-- A question that ended without an answer naming the player: { slot, at }. Its own answer
-- may still come.
local late
-- The game's Who list while its event is taken away.
local hushed
-- Retail's Who page wants the answers (Lookup.Hold).
local held = false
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
-- "Firstname-Surname" read as "Firstname Surname". On retail what follows the dash is a
-- realm: kept, unless it is yours, which the game leaves off in its Who list. Nil for a
-- hidden, empty or missing name, so a secret is never a table key.
function Lookup.Key(name)
    name = plainString(name)
    if not name then return nil end
    name = name:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if name == "" then return nil end
    if DUI.IS_RETAIL then
        local who, realm = name:match("^([^%-]+)%-(.+)$")
        local own = type(GetNormalizedRealmName) == "function" and plainString((GetNormalizedRealmName()))
        return who and own and realm:lower() == own:lower() and who or name
    end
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

-- The game's Who list, and the frame that hears the answers for it, or nil before its
-- addon has loaded.
local function whoList()
    local list, ear = _G[DUI.ForGame("LFGWhoListFrame", "WhoFrame")], _G[DUI.ForGame("LFGWhoListFrame", "FriendsFrame")]
    if type(list) == "table" and type(ear) == "table" then return list, ear end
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
    local page = ns.Who and (ns.Who.page or ns.Who.seek)
    return page ~= nil and page:IsVisible()
end

local function hush()
    local list, ear = whoList()
    if list and not list:IsVisible() and ear:IsEventRegistered(WHO_EVENT) then
        ear:UnregisterEvent(WHO_EVENT)
        hushed = ear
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

-- The game's list hears again once nothing of the lookup's can still come.
local function release()
    if question or late or held then return end
    giveBack()
end

-- Retail's Who page keeps the game's list deaf while it waits for answers of its own.
function Lookup.Hold(on)
    held = on == true
    if held then hush() else release() end
end

-- Measured by the clock, as the wait for the answer is.
local function lateEnds(l)
    local left = Lookup.LATE - (GetTime() - l.at)
    C_Timer.After(left > 0 and left or 0, function()
        if late ~= l then return end
        if GetTime() - l.at < Lookup.LATE then return lateEnds(l) end
        late = nil
        release()
    end)
end

local function stayLate(slot)
    late = { slot = slot, at = GetTime() }
    lateEnds(late)
end

local function finish(q)
    if question ~= q then return end
    question = nil
    if not q.answered then stayLate(q.slot) end
    release()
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
    if DUI.IS_RETAIL then return false end   -- the same name on another realm is someone else
    local before = fullName:match("^(.+)%-[^%-]*$")
    key = before and Lookup.Key(before)
    return key ~= nil and key:lower() == slot
end

-- The rows of the answer in the client's list, as many as can be read.
local function eachRow(fn)
    local F = friends()
    if not (F and F.GetNumWhoResults and F.GetWhoInfo) then return end
    local ok, count = DUI.SafeReturn(F.GetNumWhoResults)
    if not ok or secret(count) or type(count) ~= "number" then return end
    for i = 1, math.min(count, Lookup.MAX) do
        local got, info = DUI.SafeReturn(F.GetWhoInfo, i)
        if fn(got and type(info) == "table" and info or nil) then return end
    end
end

-- Whether the answer names the player, and their zone (nil when empty or hidden).
local function read(slot)
    local found, area = false, nil
    eachRow(function(info)
        if not (info and names(info.fullName, slot)) then return false end
        found = true
        local zone = plainString(info.area)
        if zone and zone ~= "" then area = zone end
        return true
    end)
    return found, area
end

-- Whether the answer names no one but the player: what a late answer to them looks like.
local function onlyThem(slot)
    local only = true
    eachRow(function(info)
        if info and names(info.fullName, slot) then return false end
        only = false
        return true
    end)
    return only
end

-- A /who someone typed while the game's list couldn't hear: shown where the game's
-- list would have shown it, a frame later (the Who page reads it in this dispatch).
local function showTyped()
    C_Timer.After(0, function()
        local W = DUI.IS_RETAIL and ns.Retail or ns.Window
        if W and type(W.ShowWho) == "function" then DUI.SafeCall(W.ShowWho) end
    end)
end

-- Registered before the window's and the Who page's handlers (this file loads first),
-- so they can ask Lookup.Mine() about the same answer.
local function onWho()
    mine = false
    local q = question
    if q and not q.answered then
        mine = true
        q.answered = true
        late = nil
        local found, area = read(q.slot)
        answers[q.slot] = { area = area, time = now() }
        if not found then stayLate(q.slot) end
        fire(q.key)
        C_Timer.After(0, function() finish(q) end)
        return
    end
    if late and onlyThem(late.slot) then
        mine = true
        late = nil
        C_Timer.After(0, release)
        return
    end
    if hushed and not held then showTyped() end
end
DUI.RegisterEvent(WHO_EVENT, onWho)

-- During a WHO_LIST_UPDATE: true when it is the lookup's own answer, which no page
-- shows and which never turns or opens the window.
function Lookup.Mine() return mine end

function Lookup.Busy() return question ~= nil end

-- The Who page sent its own /who: the next answer is the page's, so a late answer is
-- no longer waited for and the game's list hears again (unless a question is out).
function Lookup.WhoSent()
    if not late then return end
    late = nil
    release()
end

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
    late = nil
    hush()
    -- Answers to the list, not chat lines, as the game's Who page asks while it shows.
    setToUi(true)
    local origin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social
    -- The quoted full name finds the player; the n- and x- name tags don't (found in the client).
    -- A realm isn't something to search by: the answer's rows tell who is from where.
    local asked = DUI.IS_RETAIL and key:match("^[^%-]+") or key
    if not DUI.SafeCall(F.SendWho, '"' .. asked .. '"', origin) then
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
    local title = L["Location@@player"]
    local state, _, at = Lookup.State(name)
    if state == "searching" then return title, SEARCHING or L["Searching..."] end
    if state and type(at) == "number" then
        local minutes = math.max(1, math.floor((now() - at) / 60))
        return title, string.format(L["Looked up %s ago. Click to look again."], string.format(L["%d min"], minutes))
    end
    return title, L["Look up where this player is now, with /who."]
end
