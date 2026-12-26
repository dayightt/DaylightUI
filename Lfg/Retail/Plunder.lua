-- The Plunderstorm page of retail's group finder, on the rail only while the event runs:
-- the four ways to play, the plunder you have, its store and the one button here that
-- leaves the queue as well as joining it.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style, Tips, W = DUI.Style, DUI.Tips, DUI.Widgets
local Parts = DUI.Win.Parts
local Retail = DUI.Lfg.Retail
local Data, Queue, Card, Page = Retail.Data, Retail.Queue, Retail.Card, Retail.Dungeons
local Pvp, Press = Retail.Pvp, Retail.Press

local Plunder = {}
Retail.Plunder = Plunder

local TOP, NEAR_CAP = 6, 0.66   -- the game warns from two thirds of the cap on
local BACKDROP = "plunderstorm-pvpqueue-background"
local ALERT = "|TInterface\\DialogFrame\\UI-Dialog-Icon-AlertNew:12:12|t "

local function ask(space, name, ...)
    local t = _G[space]
    local fn = type(t) == "table" and t[name]
    if type(fn) ~= "function" then return nil end
    local ok, a = DUI.SafeReturn(fn, ...)
    if ok then return a end
end

-- The modes -------------------------------------------------------------------------

-- entry: the game's number for it (Enum.PartyPlaylistEntry). size: the most players.
local MODES = {
    { id = "training", entry = 3, on = "PlunderstormTraining", name = function() return FRONT_END_LOBBY_PRACTICE or L["Practice"] end,
        sub = L["To learn the game, for a group of any size"] },
    { id = "solo", entry = 0, on = "PlunderstormSolo", size = 1, name = function() return FRONT_END_LOBBY_SOLOS or L["Solos"] end, sub = L["On your own"] },
    { id = "duo", entry = 1, on = "PlunderstormDuo", size = 2, name = function() return FRONT_END_LOBBY_DUOS or L["Duos"] end, sub = L["Teams of two"] },
    { id = "trio", entry = 2, on = "PlunderstormTrio", size = 3, name = function() return FRONT_END_LOBBY_TRIOS or L["Trios"] end, sub = L["Teams of three"] },
}

local function leads()
    local lead = ask("C_WoWLabsMatchmaking", "IsPartyLeader")
    if type(lead) == "boolean" then return lead end
    return not UnitInParty("player") or UnitIsGroupLeader("player") == true
end
local function size() return ask("C_WoWLabsMatchmaking", "GetPartySize") or GetNumGroupMembers() end

function Plunder.Modes()
    local out, open, bits = {}, ask("C_GameRules", "GetCurrentEventRealmQueues") or 0, Enum.EventRealmQueues or {}
    local lead, n = leads(), size()
    for _, m in ipairs(MODES) do
        local bit = bits[m.on]
        local runs = bit ~= nil and _G.bit.band(open, bit) == bit
        -- Trios is the one mode that isn't shown at all while it is off.
        if runs or m.id ~= "trio" then
            local why = not runs and L["Not open right now."] or not lead and ERR_NOT_LEADER or m.size and n > m.size and L["Your group is too big for this."] or nil
            out[#out + 1] = { id = m.id, entry = m.entry, name = m.name(), sub = why or m.sub, why = why, open = why == nil, dim = why ~= nil,
                atlas = "plunderstorm-glues-queueselector-" .. m.id }
        end
    end
    return out
end

-- The one picked, else the one you're queued for, else the one your party had. When it can't be played any more the pick
-- moves to the first that can.
local function choose(page)
    local want = page.mine or Plunder.Queued() and ask("C_LobbyMatchmakerInfo", "GetCurrQueuePlaylistEntry") or ask("C_WoWLabsMatchmaking", "GetPartyPlaylistEntry")
    local first, at
    for _, m in ipairs(page.list) do
        if m.open then
            if m.entry == want then page.mine = want return m end
            first = first or m
        elseif m.entry == want then at = m end
    end
    if first then page.mine = first.entry end
    return first or at or page.list[1]
end

-- The queue ---------------------------------------------------------------------------

function Plunder.Queued() return ask("C_LobbyMatchmakerInfo", "IsInQueue") == true end

-- { name, waited, phase } or nil while you aren't queued.
function Plunder.Queue()
    if not Plunder.Queued() then return nil end
    local S, state = Enum.PlunderstormQueueState or {}, ask("C_LobbyMatchmakerInfo", "GetCurrQueueState")
    local out, entry = {}, ask("C_LobbyMatchmakerInfo", "GetCurrQueuePlaylistEntry")
    for _, m in ipairs(MODES) do if m.entry == entry then out.entry, out.name = entry, m.name() end end
    if state == S.Proposed then out.phase = "proposal"
    elseif state == S.Suspended then out.phase = "suspended"
    else
        local since = ask("C_LobbyMatchmakerInfo", "GetQueueStartTime")
        out.waited = type(since) == "number" and since > 0 and math.max(0, GetTime() - since) or nil
    end
    return out
end

-- Why the button is off, in the game's order: only the leader queues, and Plunderstorm
-- goes with no other queue.
function Plunder.Off(m)
    if UnitInParty("player") and not UnitIsGroupLeader("player") then return ERR_NOT_LEADER end
    if Plunder.Queued() then return nil end
    -- The game's name for it is backwards: false says that something else is queued.
    local eye = _G.QueueStatusFrame
    if type(eye) == "table" and type(eye.HasNonPlunderstormQueue) == "function" and eye:HasNonPlunderstormQueue() == false then
        return PLUNDERSTORM_QUEUE_TOOLTIP_ERROR or L["You're in another queue."]
    end
    return not (m and m.open) and (m and m.why or "") or nil
end

local function go(page)
    if page.off ~= nil then return end
    if Plunder.Queued() then C_LobbyMatchmakerInfo.AbandonQueue()
    elseif page.pick then C_LobbyMatchmakerInfo.EnterQueue(page.pick.entry) end
    page.Refill()
end

Queue.Waits[#Queue.Waits + 1] = function() local q = Plunder.Queue(); return q ~= nil and q.waited ~= nil end
Retail.Status[#Retail.Status + 1] = function()
    local q = Plunder.Queue()
    if not q then return nil end
    local name = WOW_LABS_PLUNDERSTORM_CATEGORY or L["Plunderstorm"]
    if q.name then name = name .. ", " .. q.name end
    if q.phase then return name .. "  ·  " .. Queue.PHASE[q.phase]() end
    return string.format(L["Queued for %s"], name) .. (q.waited and "  ·  " .. DUI.FormatClock(q.waited) or "")
end

-- Plunder and its store ------------------------------------------------------------------

local function store() return Constants and Constants.AccountStoreConsts and Constants.AccountStoreConsts.PlunderstormStoreFrontID end

-- { name, have, most, icon, full, near } or nil until the client knows it.
function Plunder.Coins()
    local id = store() and ask("C_AccountStore", "GetCurrencyIDForStore", store())
    local info = id and ask("C_AccountStore", "GetCurrencyInfo", id)
    if type(info) ~= "table" then return nil end
    local have, most = info.amount or 0, info.maxQuantity
    return { name = info.name, have = have, most = most, icon = info.icon, full = most ~= nil and have >= most, near = most ~= nil and have >= most * NEAR_CAP }
end

function Plunder.StoreOpen()
    local open = Enum.AccountStoreState and Enum.AccountStoreState.Available
    return open ~= nil and store() ~= nil and ask("C_AccountStore", "GetStoreFrontState", store()) == open
end

local function coinTip()
    local c = Plunder.Coins()
    if not c then return end
    Tips.Title(c.name)
    if c.full then Tips.Text(ALERT .. string.format(ACCOUNT_STORE_CURRENCY_MAX_TOOLTIP_FORMAT or L["Max %s reached"], c.name), Style.INK.BAD)
    elseif c.near then Tips.Text(ALERT .. string.format(ACCOUNT_STORE_CURRENCY_APPROACHING_MAX_TOOLTIP_FORMAT or L["Close to the most %s you can have"], c.name), Style.INK.WARN) end
    Tips.Text(c.most and DUI.Thousands(c.have) .. " / " .. DUI.Thousands(c.most) or DUI.Thousands(c.have))
end

local function storeOff()
    if not Plunder.StoreOpen() then return ACCOUNT_STORE_UNAVAILABLE or L["The store is closed right now."] end
    if InCombatLockdown() then return L["You can open the store once the fight is over."] end
end

local function makeStore(parent)
    local holder = CreateFrame("Frame", nil, parent)
    local b = W.Button(holder, "", 28)
    b:SetAllPoints(holder)
    b:SetMotionScriptsWhileDisabled(true)
    b:HookScript("OnEnter", function(self) if holder.why then W.Tooltip(self, PLUNDERSTORM_PLUNDER_STORE_TITLE or L["Plunderstore"], holder.why) end end)
    b:HookScript("OnLeave", function() W.HideTooltip() end)
    Press.On(b, function() return holder.why == nil and Press.Store(function() Retail.Refill() end) or nil end)
    holder.go = b
    return holder
end

-- The page -----------------------------------------------------------------------------------

local function rowTip(b, d)
    if not (d.why and GameTooltip) then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    Tips.Clear()
    Tips.Title(d.name)
    Tips.Text(d.why, Style.INK.WARN)
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

local fill
local function build(page)
    function page.Refill() if page:IsVisible() then fill(page) end end
    page.card = Card.New(page, { onGo = function() go(page) end })
    Pvp.Rows(page, { top = TOP, tip = rowTip, click = function(d)
        if not d.open then return end
        page.mine = d.entry
        page.Refill()
    end })
    page.hint:Hide()
    -- The rules of the game, under the modes.
    page.under = CreateFrame("Frame", nil, page)
    page.under:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -Card.W - DUI.Win.RAIL_INSET, 0)
    page.basics = Parts.Stack(page.under, { top = 0, bottom = 12 })
end

function fill(page)
    page.list = Plunder.Modes()
    page.pick = choose(page)
    local q = Plunder.Queue()
    for _, m in ipairs(page.list) do
        if m == page.pick and m.open then m.atlas = m.atlas .. "-selected" end
        if q and q.entry == m.entry then
            m.state, m.ink = q.phase and Queue.PHASE[q.phase]() or QUEUED_STATUS_QUEUED or L["Queued"], q.phase and "WARN" or "GOOD"
        end
    end
    Pvp.Draw(page, L["Modes"], page.list, TOP, page.pick, true)

    page.under:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -TOP - Page.ROWS.head - #page.list * Page.ROWS.random - 16)
    local at = page.basics:Scrolled()
    page.basics:Begin()
    page.basics:Section(WOWLABS_GAME_BASICS_TITLE or L["Plunderstorm basics"])
    page.basics:Text(WOWLABS_GAME_BASICS_BODY or "", { color = Style.INK.TEXT, gap = 10 })
    page.basics:End()
    if at > 0 then page.basics:ScrollTo(at) end

    local card, m, c = page.card, page.pick, Plunder.Coins()
    card.Cover({ atlas = BACKDROP }, m and m.name or "", WOW_LABS_PLUNDERSTORM_CATEGORY or L["Plunderstorm"])
    card.body:Begin()
    local name = WOW_LABS_PLUNDER_HEADER or L["Plunder"]
    card.body:Section(name)
    card.body:Text(WOW_LABS_PLUNDER_LFG_DESC or "", { size = Style.SIZE.small, color = Style.INK.LABEL, gap = 8 })
    card.Line(c and c.name or name, c and (c.near and ALERT or "") .. DUI.Thousands(c.have) .. (c.icon and " |T" .. c.icon .. ":14:14|t" or "") or "-",
        c and (c.full and "BAD" or c.near and "WARN" or "pop") or "OFF", c and coinTip or nil)
    local s = card.body:Piece("store", makeStore, 28, 8)
    s.why = storeOff()
    s.go.SetOff(s.why ~= nil)
    s.go.text:SetText(s.why == nil and not Press.Loaded() and L["Get the store ready"] or PLUNDERSTORM_PLUNDER_STORE_TITLE or L["Plunderstore"])
    page.store = s
    card.body:End()

    page.off = Plunder.Off(m)
    card.Foot(nil, nil, q and (WOW_LABS_LEAVE_QUEUE or LEAVE_QUEUE) or WOW_LABS_JOIN_QUEUE or L["Join the queue"], page.off)
    Press.Again(s.go)
    Queue.Watch()
end

-- The game marks the event as new until its page was opened, once per account.
local seen = false
function Plunder.Marked() return (tonumber(_G.PLUNDERSTORM_QUEUE_FROM_MAINLINE_TUTORIAL_STATE) or 0) < 3 end
function Plunder.New() return not seen and Plunder.Marked() end

Retail.Pages.plunder = {
    build = build, queue = true,
    fill = function(page)
        if not seen then seen = true; Retail.Badge("plunder") end
        fill(page)
    end,
    pieces = function(page) return { page.table.view, page.under, page.card } end,
    badge = function()
        local q = Plunder.Queue()
        if q and q.phase then return { text = Queue.PHASE[q.phase](), ink = "WARN" } end
        if q then return q.waited and { text = DUI.FormatClock(q.waited), ink = "GOOD" } or nil end
        return Plunder.New() and { text = NEW or L["New"], ink = "pop", quiet = true } or nil
    end,
}

for _, event in ipairs({ "LOBBY_MATCHMAKER_QUEUE_STATUS_UPDATE", "LOBBY_MATCHMAKER_QUEUE_ABANDONED", "LOBBY_MATCHMAKER_QUEUE_POPPED", "LOBBY_MATCHMAKER_QUEUE_EXPIRED",
    "GROUP_FORMED", "ACCOUNT_STORE_CURRENCY_AVAILABLE_UPDATED", "STORE_FRONT_STATE_UPDATED", "UPDATE_BATTLEFIELD_STATUS", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    DUI.RegisterEvent(event, Page.Changed)
end
if type(EventRegistry) == "table" and type(EventRegistry.RegisterCallback) == "function" then
    EventRegistry:RegisterCallback("QueueStatusUpdate.QueuesUpdated", Page.Changed, Plunder)
end
