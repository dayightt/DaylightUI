-- The PvP pages of retail's group finder that aren't rated: Quick Match (the random modes,
-- the brawl, or one battleground to pick) and Training Grounds (the same against computer
-- players). The conquest bar over them, the rows and the honor ring are shared with the
-- Rated page.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style, Tips, W, Motion = DUI.Style, DUI.Tips, DUI.Widgets, DUI.Motion
local Win = DUI.Win
local Parts = Win.Parts
local Retail = DUI.Lfg.Retail
local Data, Queue, Card, Moment, Page = Retail.Data, Retail.Queue, Retail.Card, Retail.Moment, Retail.Dungeons
local Pvp, Press = Retail.Pvp, Retail.Press

local TOP, BUTTON, HINT, BAR = 12, 30, 34, 38
local PART = { 0.08, 0.92, 0.35, 0.65 }   -- a wide strip out of a square icon

-- The conquest bar -----------------------------------------------------------------

local function conquestTip(b)
    local c = b.data
    if not (c and GameTooltip) then return end
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOMRIGHT")
    Tips.Clear()
    Tips.Title(PVP_CONQUEST or L["Conquest"])
    if c.locked then Tips.Text(c.locked, Style.INK.WARN)
    elseif c.idle then Tips.Text(CONQUEST_REQUIRES_PVP_SEASON or L["Conquest comes back with the next season."])
    else Tips.Text((c.full and CONQUEST_PVP_WEEK_CONQUEST_COMPLETE or CONQUEST_PVP_WEEK_NO_CONQUEST) or "") end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

function Pvp.MakeBar(page)
    local b = CreateFrame("Frame", nil, page)
    b:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -14)
    b:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Parts.EDGE - Card.W - Win.RAIL_INSET, -14)
    b:SetHeight(28)
    b:EnableMouse(true)
    b.label = Style.Text(b, Style.SIZE.body, "LEFT")
    b.label:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    Style.InkText(b.label, "LABEL")
    b.value = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.value:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    b.bar = W.Bar(b, 7)
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    b:SetScript("OnEnter", conquestTip)
    b:SetScript("OnLeave", function(self) if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    page.conquest = b
end

-- Returns the room the bar takes: none while there is no cap to fill.
function Pvp.FillBar(page)
    local b, c = page.conquest, Pvp.Conquest()
    b.data = c
    b:SetShown(c ~= nil)
    if not c then return 0 end
    local off = c.locked ~= nil or c.idle
    b.label:SetText(c.weekly and L["Conquest this week"] or L["Conquest this season"])
    b.value:SetText(c.locked or c.idle and L["No season yet"] or DUI.Thousands(c.have) .. " / " .. DUI.Thousands(c.most))
    Style.InkText(b.value, off and "OFF" or c.full and "GOOD" or "pop")
    Style.SetBarValue(b.bar, off and 0 or c.have / c.most)
    W.BarAccent(b.bar)
    b.bar:SetAlpha(off and 0.6 or 1)
    return BAR
end

-- Rows -----------------------------------------------------------------------------------

local function picture(b, d)
    if d.atlas then b.icon:SetAtlas(d.atlas)
    else b.icon:SetTexture(d.icon); Style.CropIcon(b.icon) end
    b.icon:SetDesaturated(d.dim == true)
    b.icon:SetAlpha(d.dim and 0.5 or 1)
    DUI.Palette.Paint(b.edge, "SetVertexColor", Style.BAND, 1)
end
Pvp.Picture = picture

local function fillMode(b, d)
    picture(b, d)
    b.name:SetText(d.name)
    Style.InkText(b.name, d.dim and "OFF" or "VALUE")
    b.sub:SetText(d.sub or "")
    Style.InkText(b.sub, d.dim and "OFF" or "LABEL")
    b.state:SetText(d.on and L["Picked"] or d.state or "")
    Style.InkText(b.state, d.on and "pop" or d.ink or "LABEL")
    local mark = d.bonus and d.bonus.icon
    b.affix:SetShown(mark ~= nil)
    if mark then b.affix:SetTexture(mark); Style.CropIcon(b.affix) end
    b.state:ClearAllPoints()
    b.state:SetPoint("RIGHT", b, "RIGHT", mark and -32 or -8, 0)
end

local function rowTip(b, d)
    if not (d.tip and GameTooltip) then return end
    if d.seen and d.special then Pvp.Seen(d) end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    Tips.Clear()
    d.tip(GameTooltip)
    if d.seen and not d.special then Tips.Text(BRAWL_TUTORIAL or "", { Style.Pop() }) end
    if d.bonus then Tips.Text(d.bonus.title, Style.INK.GOOD) end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

function Pvp.Rows(page, spec)
    page.table = Parts.Table(page, {
        head = {}, top = spec.top - W.COLUMN_H, right = Card.W + Win.RAIL_INSET, bottom = HINT, rowHeight = { head = Page.ROWS.head, mode = Page.ROWS.random, note = Page.ROWS.note },
        make = { head = Page.MAKE.head, mode = spec.make or Page.MAKE.random, note = Page.MAKE.note },
        fill = { head = Page.FILL.head, mode = spec.fill or fillMode, note = Page.FILL.note },
        onClick = function(b, d) if d.id then spec.click(d, b) end end, onEnter = spec.tip or rowTip,
        onLeave = function(b) if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end,
    })
    page.table.head:Hide()
    page.hint = Style.Text(page, Style.SIZE.small, "LEFT")
    page.hint:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", Parts.EDGE, 12)
    page.hint:SetText(L["To leave a PvP queue, right-click the eye at your minimap."])
    Style.InkText(page.hint, "LABEL")
end

-- The rows under a heading, the picked one lit. room: how far down the page they start.
function Pvp.Draw(page, title, list, room, pick, keep)
    local rows, at = { { kind = "head", text = title } }, nil
    for _, m in ipairs(list) do
        m.kind = "mode"
        rows[#rows + 1] = m
        if m == pick then at = #rows end
    end
    if #list == 0 then rows[2] = { kind = "note", text = L["Nothing here yet."] } end
    local t = page.table
    if t.opts.top ~= room - W.COLUMN_H then
        t.opts.top = room - W.COLUMN_H
        t:Place(t.right, t.bottom)
    end
    t:SetRows(rows, keep)
    t:Pick(at)
end

local function find(list, id) for _, m in ipairs(list) do if m.id == id then return m end end end
Pvp.Find = find

-- The honor ring ----------------------------------------------------------------------------

Pvp.RING = 48
local PRIZE = 26

local function honorTip(b)
    local h = b.data
    if not (h and GameTooltip) then return end
    GameTooltip:SetOwner(b, "ANCHOR_LEFT")
    Tips.Clear()
    Tips.Title(LIFETIME_HONOR or L["Honor"])
    Tips.Text(LIFETIME_HONOR_DESC or "")
    Tips.Line(L["This level"], DUI.Thousands(h.have) .. " / " .. DUI.Thousands(h.most))
    if h.reward then
        Tips.Line(string.format(L["At level %d"], h.next), h.reward.name)
        if h.reward.text then Tips.Text(h.reward.text) end
    end
    Tips.Text(L["Right-click to show honor on the experience bar."], Style.INK.LABEL)
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

-- The game's own tick, here in Daylight UI's menu: honor in place of experience on its bar.
local function honorMenu(b)
    W.OpenMenu(b, { "bar" }, { bar = SHOW_FACTION_ON_MAINSCREEN or L["Show on the experience bar"] }, IsWatchingHonorAsXP() and "bar" or nil, function()
        local on = not IsWatchingHonorAsXP()
        SetWatchingHonorAsXP(on)
        if on then C_Reputation.SetWatchedFactionByIndex(0) end
        if StatusTrackingBarManager then DUI.AfterCombat(function() StatusTrackingBarManager:UpdateBarsShown() end, "lfg:honorbar") end
    end)
end

function Pvp.MakeRing(over)
    local b = CreateFrame("Button", nil, over)
    b:SetAllPoints(over)
    b:RegisterForClicks("RightButtonUp")
    b.ring = W.Ring(b, Pvp.RING)
    b.ring:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.num = Style.Text(b.ring.top, Style.SIZE.body, "CENTER")
    b.num:SetPoint("CENTER", b.ring, "CENTER", 0, 0)
    Style.InkText(b.num, "VALUE")
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("BOTTOMLEFT", b.ring, "RIGHT", 8, 1)
    Style.InkText(b.name, "VALUE")
    b.next = Style.Text(b, Style.SIZE.small, "LEFT")
    b.next:SetPoint("TOPLEFT", b.ring, "RIGHT", 8, -3)
    Style.InkText(b.next, "LABEL")
    -- What the next reward is, lit once it is one level away.
    b.prize = b:CreateTexture(nil, "ARTWORK")
    b.prize:SetSize(PRIZE, PRIZE)
    b.prize:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.next:SetPoint("RIGHT", b.prize, "LEFT", -6, 0)
    b.next:SetWordWrap(false)
    b:SetScript("OnEnter", honorTip)
    b:SetScript("OnLeave", function(self) if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    b:SetScript("OnClick", honorMenu)
    return b
end

function Pvp.FillRing(b)
    local h = Pvp.Honor()
    b.data = h
    b:SetShown(h ~= nil)
    if not h then return end
    b.num:SetText(tostring(h.level))
    b.name:SetText(string.format(L["Honor level %d"], h.level))
    b.next:SetText(h.next and string.format(L["Next reward at %d"], h.next) or "")
    local prize = h.reward and h.reward.icon
    b.prize:SetShown(prize ~= nil)
    if prize then
        local soon = h.next == h.level + 1
        b.prize:SetTexture(prize)
        Style.CropIcon(b.prize)
        b.prize:SetDesaturated(not soon)
        b.prize:SetAlpha(soon and 1 or 0.6)
    end
    local to = h.most > 0 and h.have / h.most or 0
    -- A new level starts over: it doesn't run backwards.
    local from = b.level == h.level and b.ring.at or to
    b.level = h.level
    Motion.Tween(b.ring, from, to, from == to and 0 or Motion.SLOW, b.ring.Set)
    if from == to then b.ring.Set(to) end
end

-- The card --------------------------------------------------------------------------------------

local SMALL = { size = Style.SIZE.small, color = Style.INK.LABEL, gap = 8 }
Pvp.SMALL = SMALL
function Pvp.CardTop(card, m, none, sub)
    card.Cover(m and m.icon or Pvp.UNKNOWN, m and m.name or none, sub, PART)
end
function Pvp.CardPays(card, m)
    if m.rewards then card.Pay(m.rewards) end
    local x = m.bonus
    if not x then return end
    card.body:Section(x.title)
    if x.reward then card.Reward(x.reward) end
    if x.text then card.body:Text(x.text, SMALL) end
end

-- What the button does. clicks: the game's buttons that join the pick, for the modes the
-- client only takes from its own code.
function Pvp.Way(page)
    if page.off ~= nil then return nil end
    if page.gameList then return Press.GameWindow() end
    if not page.clicks then return nil end
    return { clicks = page.clicks(page.pick), post = function() DUI.Soon(page.Refill)() end }
end

-- The button's words, and why it is off. clicks as above.
function Pvp.Foot(page, roles, why, clicks)
    local text, note = page.rated and (BATTLEFIELD_JOIN or L["Join battle"]) or Pvp.JoinText(), nil
    page.clicks, page.gameList = clicks, false
    if why == nil and clicks then
        if InCombatLockdown() then why = L["You can join once the fight is over."]
        elseif not Press.Loaded() then
            text, note = L["Get PvP ready"], L["The game loads its PvP page first. Then you can join."]
        elseif not clicks(page.pick) then
            page.gameList = true
            text = L["Open the game's list"]
            note = page.pick.single and HonorFrame.type == "specific" and L["This one is further down the game's list. Pick it there, then you can join from here."]
                or page.pick.single and L["Pick its specific battlegrounds there once. After that you can join from here."]
                or L["Pick its random battlegrounds there once. After that you can join from here."]
        end
    end
    page.off = why
    page.card.Foot(roles, nil, text, why, note)
    Press.Again(page.card.go)
end

-- Quick Match and Training Grounds --------------------------------------------------------------------

local KINDS = {
    quick = { views = { "modes", "pick" }, names = { modes = L["Modes"], pick = L["Pick a battleground"] },
        heads = { modes = L["Modes"], pick = L["Battlegrounds"] }, lists = { modes = Pvp.Modes, pick = Pvp.Grounds }, off = Pvp.QuickOff,
        none = L["Pick a battleground"], press = true },
    training = { views = { "modes", "pick" }, names = { modes = L["Random"], pick = L["Pick one"] },
        heads = { modes = L["Training Grounds against computer players"], pick = L["Training Grounds against computer players"] },
        lists = { modes = Pvp.TrainingModes, pick = Pvp.TrainingGrounds }, off = Pvp.TrainingOff, none = L["Pick a battleground"] },
}

-- What the game was asked for by the adventure guide or a battlemaster, until the page fills.
local want

local function choose(page)
    local id = page.mine[page.view]
    local m = id and find(page.list, id)
    -- One that closed stays picked: the button says why it is off.
    if m then return m end
    if page.view == "pick" then return nil end
    for _, e in ipairs(page.list) do if e.open then return e end end
end

local function go(page)
    local m = page.pick
    if page.off ~= nil or not (m and m.join) then return end
    m.join()
end

local fill
local function build(page, id)
    page.kind, page.queue, page.view, page.mine = KINDS[id], true, "modes", {}
    function page.Refill() if page:IsVisible() then fill(page) end end
    page.card = Card.New(page, { roles = { set = Pvp.SetRole }, onGo = function() go(page) end, over = Pvp.RING })
    page.ring = Pvp.MakeRing(page.card.over)
    if page.kind.press then Press.On(page.card.go, function() return Pvp.Way(page) end) end
    Pvp.MakeBar(page)
    page.views = {}
    local left
    for _, view in ipairs(page.kind.views) do
        local b = W.Button(page, page.kind.names[view], BUTTON)
        b:SetMotionScriptsWhileDisabled(true)
        b.FitWidth(68)
        if left then b:SetPoint("LEFT", left, "RIGHT", 8, 0) end
        b:SetScript("OnClick", function() page.view = view; page.Refill() end)
        page.views[view], left = b, b
    end
    page.views.modes:HookScript("OnEnter", function(self)
        if page.level then W.Tooltip(self, UNAVAILABLE or L["Locked@@not available"], string.format(FEATURE_BECOMES_AVAILABLE_AT_LEVEL or L["Unlocks at level %d"], page.level)) end
    end)
    page.views.modes:HookScript("OnLeave", function() W.HideTooltip() end)
    Pvp.Rows(page, { top = TOP + BUTTON + 4, click = function(d)
        Pvp.Seen(d)
        -- A battleground picked again lets go of it, as in the game's training list.
        page.mine[page.view] = (page.view ~= "pick" or id == "quick" or page.mine.pick ~= d.id) and d.id or nil
        page.Refill()
    end })
    Moment.New(page, page.Refill)
    page:HookScript("OnShow", function() Pvp.Ask(); Page.Ask() end)
end

function fill(page)
    local kind = page.kind
    if want and kind == KINDS.quick then
        page.view, page.mine[want.view], want = want.view, want.id, nil
    end
    page.level = kind == KINDS.quick and Pvp.RandomLevel() or nil
    if page.level then page.view = "pick" end
    page.views.modes.SetOff(page.level ~= nil)
    for view, b in pairs(page.views) do b.SetActive(view == page.view) end

    local down = Pvp.FillBar(page)
    page.views.modes:ClearAllPoints()
    page.views.modes:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -TOP - down)
    page.list = kind.lists[page.view]()
    page.pick = choose(page)
    if page.pick then page.pick.on = page.view == "pick" end
    local same = page.drawn == page.view
    page.drawn = page.view
    Pvp.Draw(page, kind.heads[page.view], page.list, TOP + BUTTON + 4 + down, page.pick, same)

    local card, m = page.card, page.pick
    local key = page.view .. ":" .. tostring(m and m.id)
    local scroll = card.key == key and card.body:Scrolled() or 0
    card.key = key
    card.body:Begin()
    Pvp.CardTop(card, m, kind.none, page.view == "pick" and m and m.sub or nil)
    if m then
        Pvp.CardPays(card, m)
        local text = page.view == "pick" and (m.short or m.words) or m.brawl and m.info and m.info.longDescription or m.words
        if text and text ~= m.sub then card.body:Text(text, SMALL) end
    end
    card.body:End()
    Pvp.FillRing(page.ring)
    local short = m and m.rewards and m.rewards.short
    Pvp.Foot(page, Pvp.Roles(kind == KINDS.quick and short or nil), kind.off(m), kind.press and m and not m.join and Press.Quick or nil)
    if scroll > 0 then card.body:ScrollTo(scroll) end
    page.hint:SetShown(#Pvp.Queues() > 0)
    Queue.Watch()
end

for id in pairs(KINDS) do
    Retail.Pages[id] = { build = function(page) build(page, id) end, fill = fill, queue = true,
        pieces = function(page) return { page.conquest, page.views.modes, page.views.pick, page.table.view, page.card } end }
end

-- A role that pays extra and that you can take: worth a look from any page.
Retail.Pages.quick.badge = function()
    for _, m in ipairs(Pvp.Modes()) do
        local short = m.open and m.bonus and m.bonus.reward and m.rewards.short
        if short then
            local roles, icons = Pvp.Roles(), ""
            for _, role in ipairs(Queue.ROLES) do if short[role] and roles[role].can then icons = icons .. W.RoleText(role, 12) end end
            if icons ~= "" then return { text = icons .. " " .. L["bonus"], ink = "MONEY" } end
        end
    end
end

-- What the game says -------------------------------------------------------------------------------------

local MINE = { quick = true, rated = true, training = true }
local changed = Win.Soon(function() return Retail.frame end, function()
    if MINE[Data.Kind(Retail.page or "")] then Retail.Refill() else Retail.Header() end
    for id in pairs(MINE) do Retail.Badge(id) end
end)
Pvp.Changed = changed
for _, event in ipairs({ "PVPQUEUE_ANYWHERE_SHOW", "PVPQUEUE_ANYWHERE_UPDATE_AVAILABLE", "PVP_RATED_STATS_UPDATE", "PVP_REWARDS_UPDATE", "PVP_ROLE_UPDATE",
    "PVP_BRAWL_INFO_UPDATED", "PVP_WORLDSTATE_UPDATE", "PVP_TYPES_ENABLED", "UPDATE_BATTLEFIELD_STATUS", "TRAINING_GROUNDS_ENABLED_STATUS_UPDATED",
    "ARENA_SEASON_WORLD_STATE", "HONOR_XP_UPDATE", "HONOR_LEVEL_UPDATE", "WEEKLY_REWARDS_UPDATE", "WEEKLY_REWARDS_ITEM_CHANGED", "CURRENCY_DISPLAY_UPDATE",
    "LFG_LIST_SEARCH_RESULT_UPDATED", "SPELL_DATA_LOAD_RESULT", "PLAYER_LEVEL_UP", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    DUI.RegisterEvent(event, changed)
end
local function again(name)
    return function() if Retail.frame and Retail.frame:IsVisible() and type(_G[name]) == "function" then _G[name]() end end
end
DUI.RegisterEvent("GROUP_ROSTER_UPDATE", again("RequestPVPRewards"))
for _, event in ipairs({ "PVP_REWARDS_UPDATE", "PVP_WORLDSTATE_UPDATE" }) do
    local fetch = again("RequestRandomBattlegroundInstanceInfo")
    DUI.RegisterEvent(event, function() if Retail.page == "quick" then fetch() end end)
end
DUI.RegisterEvent("ITEM_DATA_LOAD_RESULT", function(_, id) if Pvp.Awaits(id) then changed() end end)
DUI.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", again("RequestRatedInfo"))

local function asked(view, id)
    if not Retail.Ours() then return end
    want = { view = view, id = id }
    changed()
end
DUI.RegisterEvent("AJ_PVP_ACTION", function(_, id) if type(id) == "number" then asked("pick", id) end end)
DUI.RegisterEvent("BATTLEFIELDS_SHOW", function(_, arena, id) if not arena and type(id) == "number" then asked("pick", id) end end)
DUI.RegisterEvent("AJ_PVP_SPECIAL_BG_ACTION", function() asked("modes", "event") end)
DUI.RegisterEvent("AJ_PVP_SKIRMISH_ACTION", function() asked("modes", "skirmish") end)
DUI.RegisterEvent("AJ_PVP_RBG_ACTION", function() asked("modes", "random") end)
-- A battleground's link in chat picks it in the game's list, which comes with its PvP page.
local hooked
local function links()
    if hooked or type(HonorFrameSpecificList_FindAndSelectBattleground) ~= "function" then return end
    hooked = true
    hooksecurefunc("HonorFrameSpecificList_FindAndSelectBattleground", function(id) if type(id) == "number" then asked("pick", id) end end)
end
links()
DUI.RegisterEvent("ADDON_LOADED", function(_, name) if name == "Blizzard_PVPUI" then links() end end)
