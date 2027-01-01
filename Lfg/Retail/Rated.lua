-- The Rated page of retail's group finder: the five brackets with your rating and tier,
-- and beside them the picked one's week and season, what it pays and the season's reward.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style, Tips = DUI.Style, DUI.Tips
local Parts = DUI.Win.Parts
local Retail = DUI.Lfg.Retail
local Data, Queue, Card, Moment, Page = Retail.Data, Retail.Queue, Retail.Card, Retail.Moment, Retail.Dungeons
local Pvp, Press = Retail.Pvp, Retail.Press

local TOP, TEAM, ART = 4, 10, 40

-- Rows -------------------------------------------------------------------------------

local function makeBracket(b)
    Page.MAKE.random(b)
    b.state:SetPoint("BOTTOMRIGHT", b, "RIGHT", -8, 1)
    Style.SetTextSize(b.state, Style.SIZE.head)
    b.tier = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.tier:SetPoint("TOPRIGHT", b, "RIGHT", -8, -3)
    b.sub:SetPoint("RIGHT", b.tier, "LEFT", -10, 0)
end

local function ink(fs, m, role)
    if m.tier and m.tier.color and not (m.dim or m.faint) then fs:SetTextColor(unpack(m.tier.color)) else Style.InkText(fs, role) end
end

local function fillBracket(b, m)
    Pvp.Picture(b, m)
    local quiet = m.dim or m.team
    if m.team then b.icon:SetAlpha(0.5) end
    b.name:SetText(m.name)
    Style.InkText(b.name, quiet and "OFF" or "VALUE")
    b.sub:SetText(m.sub)
    Style.InkText(b.sub, quiet and "OFF" or "LABEL")
    b.state:SetText(tostring(m.rating))
    if quiet or m.rating == 0 then Style.InkText(b.state, "OFF") else ink(b.state, m, "VALUE") end
    b.tier:SetText(m.under)
    Style.InkText(b.tier, quiet and "OFF" or "LABEL")
    if m.bonus and m.bonus.icon then
        b.affix:SetTexture(m.bonus.icon)
        Style.CropIcon(b.affix)
    end
    b.affix:SetShown(m.bonus ~= nil and m.bonus.icon ~= nil)
    b.affix:ClearAllPoints()
    b.affix:SetPoint("RIGHT", b.tier, "LEFT", -8, 8)
end

local function tierText(m)
    if not (m.tier and m.tier.name) then return nil end
    if m.rank and not Pvp.SpecRank(m) then return m.tier.name .. "  ·  #" .. m.rank end
    return m.tier.name
end

-- The game's hover card for a bracket, all of it.
local function rowTip(b, m)
    if not (m.id and GameTooltip) then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    Tips.Clear()
    Tips.Title(m.name)
    if m.tier then Tips.Line(tierText(m) or "", tostring(m.rating)) end
    local rank = Pvp.SpecRank(m)
    if rank then Tips.Text(rank) end
    for _, at in ipairs({ { L["This week"], m.week }, { L["This season"], m.season } }) do
        local s = at[2]
        Tips.Text(at[1], Style.INK.LABEL)
        Tips.Line(L["Best rating"], tostring(s.best))
        Tips.Line(m.rounds and L["Rounds won"] or L["Games won"], tostring(s.won))
        Tips.Line(m.rounds and L["Rounds played"] or L["Games played"], tostring(s.played))
        if s.spec and s.spec.name then Tips.Line(L["Most played"], s.spec.name .. " (" .. s.spec.n .. ")") end
    end
    if m.words then Tips.Text(m.words) end
    Tips.Text(L["Shift-click to link your rating."], Style.INK.LABEL)
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end

-- The card ------------------------------------------------------------------------------

local function record(card, m, title, s)
    card.body:Section(title)
    card.Line(L["Best rating"], tostring(s.best))
    card.Line(m.rounds and L["Rounds won"] or L["Games won"], string.format(L["%d of %d"], s.won, s.played))
    if s.spec and s.spec.name then card.Line(L["Most played"], s.spec.name, "pop", function()
        Tips.Title(s.spec.name)
        Tips.Line(m.rounds and L["Rounds played"] or L["Games played"], tostring(s.spec.n))
    end) end
end

local function tierTip(tier, next)
    return function()
        local match, weekly = Pvp.TierGear(tier)
        Tips.Title(next and string.format(TOOLTIP_PVP_NEXT_RANK or L["Next: %s"], tier.name) or tier.name)
        if next and tier.text then Tips.Text(tier.text) end
        if (next and match or weekly or 0) > 0 then
            Tips.Text(string.format(next and PVP_GEAR_REWARD_BY_NEXT_RANK or PVP_GEAR_REWARD_BY_RANK or L["Weekly chest: item level %d"], weekly))
        end
    end
end

-- Your best tier of the season over all brackets, and the one after it.
local function best(card, off)
    local mine, after = C_PvP.GetSeasonBestInfo()
    local tier, next = Pvp.Tier(mine), not off and Pvp.Tier(after) or nil
    if not (tier and tier.name) then return end
    card.body:Section(off and (PVP_LAST_SEASON_HIGH or L["Last season"]) or PVP_SEASON_HIGH or L["Best rank"])
    local b = card.Line(tier.name, "", "VALUE", tierTip(tier))
    if off then Style.InkText(b.label, "OFF") elseif tier.color then b.label:SetTextColor(unpack(tier.color)) end
    if next and next.name then card.Line(L["Next rank"], next.name, "LABEL", tierTip(next, true)) end
end

local function reward(card)
    local s = Pvp.SeasonReward()
    if not s then return end
    card.body:Section(PVP_SEASON_REWARD or L["Season reward"])
    if s.item then
        local b = card.Reward(s.item)
        b.icon:SetDesaturated(not s.done)
    end
    if s.done then card.body:Text(GOAL_COMPLETED or L["Done"], { size = Style.SIZE.small, color = Style.INK.GOOD, gap = 6 })
    elseif s.text then
        card.body:Text(s.text, Pvp.SMALL)
        if (s.need or 0) > 0 then card.Line(L["Progress"], DUI.Thousands(s.have or 0) .. " / " .. DUI.Thousands(s.need), "pop") end
    end
end

-- The page ---------------------------------------------------------------------------------

local function click(page, m, b)
    if type(IsModifiedClick) == "function" and IsModifiedClick("CHATLINK") then
        return DUI.Pad.Share(GetPvpRatingLink(UnitName("player")), b)
    end
    page.mine = m.id
    page.Refill()
end

local fill
local function build(page)
    page.queue, page.rated = true, true
    function page.Refill() if page:IsVisible() then fill(page) end end
    page.card = Card.New(page, { roles = { set = Pvp.SetRole }, onGo = function() end, over = Pvp.RING })
    page.ring = Pvp.MakeRing(page.card.over)
    page.card.tier = page.card:CreateTexture(nil, "OVERLAY")
    page.card.tier:SetSize(ART, ART)
    page.card.tier:SetPoint("BOTTOMRIGHT", page.card.art, "BOTTOMRIGHT", -Card.SIDE, 8)
    Press.On(page.card.go, function() return Pvp.Way(page) end)
    Pvp.MakeBar(page)
    Pvp.Rows(page, { top = TOP, make = makeBracket, fill = fillBracket, tip = rowTip, click = function(m, b) click(page, m, b) end })
    Moment.New(page, page.Refill)
    page:HookScript("OnShow", function() Pvp.Ask(); Page.Ask() end)
end

local function held(season)
    if season == "before" then return { title = L["The next season hasn't started"], text = ARENA_MASTER_NO_SEASON_TEXT, cover = true } end
    if season == "closed" then return { title = L["Rated PvP is closed"], text = ARENA_RATED_QUEUES_DISABLED, cover = true } end
    if not Pvp.NewSeason() then return nil end
    local text = { Pvp.SeasonTitle() }
    for i = 1, 2 do
        local more = _G["SL_PVP_SEASON_DESCRIPTION" .. i]
        if type(more) == "string" and more ~= "" then text[#text + 1] = more end
    end
    local pay = Pvp.SeasonReward()
    if pay and pay.item and pay.item.name then text[#text + 1] = (PVP_SEASON_REWARD or L["Season reward"]) .. ": " .. pay.item.name end
    return { title = NEW_SEASON_YAY or L["A new season!"], text = #text > 0 and table.concat(text, "\n\n") or L["New rewards, fresh ratings."],
        art = 460867, close = Pvp.SeasonSeen, cover = true }
end

local function choose(page)
    local m = page.mine and Pvp.Find(page.list, page.mine)
    if m and not m.dim then return m end
    for _, e in ipairs(page.list) do if not e.dim then return e end end
end

function fill(page)
    local season = Pvp.Season()
    local down = Pvp.FillBar(page)
    page.list = Pvp.Brackets()
    for _, m in ipairs(page.list) do
        -- Ten players is what keeps most people out of it, so its row says so.
        m.team = m.size == TEAM and not m.dim and (GetNumGroupMembers() or 0) ~= TEAM
        m.under = m.dim and L["Closed"] or m.team and string.format(L["You need %d players"], TEAM)
            or m.season.played == 0 and L["Not played yet"] or tierText(m) or ""
        m.bonus = Pvp.Bonus(m.rewards, false)
    end
    page.pick = choose(page)
    Pvp.Draw(page, L["Brackets@@arena"], page.list, TOP + down + (down > 0 and 8 or 0), page.pick, true)
    local h = held(season)
    local covered = Moment.Fill(page, h, 0)

    local card, m = page.card, page.pick
    local scroll = card.key == (m and m.id) and card.body:Scrolled() or 0
    card.key = m and m.id
    card.body:Begin()
    Pvp.CardTop(card, m, L["Rated PvP"], m and tierText(m) or nil)
    card.tier:SetShown(m ~= nil and m.tier ~= nil and m.tier.icon ~= nil)
    if m and m.tier then
        card.tier:SetTexture(m.tier.icon)
        card.tier:SetAlpha(season == "off" and 0.25 or 1)
    end
    if m then
        local rank = Pvp.SpecRank(m)
        if rank then card.body:Text(rank, Pvp.SMALL) end
        record(card, m, L["This week"], m.week)
        record(card, m, L["This season"], m.season)
        Pvp.CardPays(card, m)
    end
    if season ~= "before" then
        reward(card)
        best(card, season == "off")
    end
    if m and m.words then card.body:Text(m.words, Pvp.SMALL) end
    card.body:End()
    Pvp.FillRing(page.ring)
    Pvp.Foot(page, Pvp.Roles(m and m.rewards and m.rewards.short), Pvp.RatedOff(m), m and Press.Rated or nil)
    if scroll > 0 then card.body:ScrollTo(scroll) end
    page.hint:SetShown(not covered and #Pvp.Queues() > 0)
    Queue.Watch()
end

-- The season's reward follows its quest log entry, which changes for many other things.
DUI.RegisterEvent("QUEST_LOG_UPDATE", function() if Retail.page == "rated" then Pvp.Changed() end end)

-- Your best rating now, in its tier's color.
local function badge()
    local top
    for _, m in ipairs(Pvp.Brackets()) do if m.rating > (top and top.rating or 0) then top = m end end
    return top and { text = tostring(top.rating), color = top.tier and top.tier.color, ink = "LABEL" } or nil
end

Retail.Pages.rated = { build = build, fill = fill, queue = true, badge = badge,
    pieces = function(page) return { page.conquest, page.table.view, page.card } end }
