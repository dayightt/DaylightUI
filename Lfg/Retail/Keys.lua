-- The Mythic+ page of retail's group finder: your rating, this week's affixes, how far the
-- Great Vault is, and your best run in each of the season's dungeons, best first.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style, Tips, W, Motion = DUI.Style, DUI.Tips, DUI.Widgets, DUI.Motion
local Win = DUI.Win
local Parts = Win.Parts
local Retail = DUI.Lfg.Retail
local Data, Card, Moment, Press = Retail.Data, Retail.Card, Retail.Moment, Retail.Press

local Keys = {}
Retail.Keys = Keys

local TOP, HEAD_H, COLS, GAP_X, GAP_Y = 14, 66, 4, 12, 14
local ART_H, NAME_H, AFFIX = 112, 22, 40
local NO_ART = "Interface\\Icons\\achievement_bg_wineos_underxminutes"
local DRIFT = 24   -- seconds the card's picture takes from one side to the other

local function ask(space, name, ...)
    local t = _G[space]
    local fn = type(t) == "table" and t[name]
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e = DUI.SafeReturn(fn, ...)
    if ok then return a, b, c, d, e end
end

local function clock(s)
    if s < 3600 then return DUI.FormatClock(s) end
    return string.format("%d:%02d:%02d", math.floor(s / 3600), math.floor(s / 60) % 60, math.floor(s) % 60)
end
local function rgb(c) return type(c) == "table" and c.r and { c.r, c.g, c.b } or nil end
local function wrap(text, c) return c and Parts.Hex(c) .. text .. "|r" or tostring(text) end

-- What the game knows ------------------------------------------------------------------

-- Your season's best run of a dungeon and whether it ran out of time, or nil.
function Keys.Best(id)
    local intime, over = ask("C_MythicPlus", "GetSeasonBestForMap", id)
    local best = intime or over
    if intime and over and intime.dungeonScore <= over.dungeonScore then best = over end
    return best, best ~= nil and best == over
end

-- The season's dungeons, best first: { id, name, icon, art, level, score, time, late,
-- total, color, fast }. total: your rating there. fast: the quickest run, the one the
-- game's tooltip shows.
function Keys.Maps()
    local out = {}
    for _, id in ipairs(ask("C_ChallengeMode", "GetMapTable") or {}) do
        local name, _, _, icon, art = ask("C_ChallengeMode", "GetMapUIInfo", id)
        local m = { id = id, name = name or "", icon = icon ~= 0 and icon or NO_ART, art = art ~= 0 and art or nil, level = 0, score = 0 }
        local best, late = Keys.Best(id)
        if best then m.level, m.score, m.time, m.late = best.level, best.dungeonScore or 0, best.durationSec, late end
        local runs, total = ask("C_MythicPlus", "GetSeasonBestAffixScoreInfoForMap", id)
        if best and total then m.total, m.color = total, rgb(ask("C_ChallengeMode", "GetSpecificDungeonOverallScoreRarityColor", total)) end
        for _, run in ipairs(runs or {}) do
            if not m.fast or run.durationSec < m.fast.time then m.fast = { level = run.level, time = run.durationSec, late = run.overTime == true } end
        end
        out[#out + 1] = m
    end
    table.sort(out, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        -- The game's order: the same score goes from Z to A.
        if type(strcmputf8i) == "function" then return strcmputf8i(a.name, b.name) > 0 end
        return a.name > b.name
    end)
    return out
end

function Keys.Affixes()
    local out = {}
    for _, a in ipairs(ask("C_MythicPlus", "GetCurrentAffixes") or {}) do
        local name, text, icon = ask("C_ChallengeMode", "GetAffixInfo", a.id)
        if name then out[#out + 1] = { name = name, text = text, icon = icon, season = a.seasonID } end
    end
    return out
end

local function score()
    local n = ask("C_ChallengeMode", "GetOverallDungeonScore") or 0
    return n, rgb(ask("C_ChallengeMode", "GetDungeonScoreRarityColor", n))
end

-- The vault's dungeon row: { state, have, need, done, all, last }. state: collect
-- (rewards wait), complete (a choice earned), incomplete, or none for someone who never
-- had a key.
function Keys.Vault(rating)
    local kind = Enum.WeeklyRewardChestThresholdType and Enum.WeeklyRewardChestThresholdType.Activities
    local list = ask("C_WeeklyRewards", "GetActivities", kind) or {}
    table.sort(list, function(a, b) return a.index < b.index end)
    local v = { done = 0, all = #list }
    for i, a in ipairs(list) do if a.progress >= a.threshold then v.done = i end end
    local next = list[v.done + 1] or list[#list]
    if next then v.have, v.need = math.min(next.progress, next.threshold), next.threshold end
    v.last = list[v.done]
    if ask("C_WeeklyRewards", "HasAvailableRewards") then v.state = "collect"
    elseif v.done > 0 then v.state = "complete"
    elseif ask("C_MythicPlus", "GetOwnedKeystoneLevel") or rating > 0 then v.state = "incomplete"
    else v.state = "none" end
    return v
end

-- The lowest run that still counts for the last choice and how many there are of it:
-- level -1 for Heroic, 0 for Mythic without a key.
local function lowest(count)
    local heroic, mythic, plus = ask("C_WeeklyRewards", "GetNumCompletedDungeonRuns")
    heroic, mythic, plus = heroic or 0, mythic or 0, plus or 0
    if count > plus and heroic + mythic > 0 then
        if count > plus + mythic and heroic > 0 then return -1, count - plus - mythic end
        return 0, count - plus
    end
    local runs, level, n = ask("C_MythicPlus", "GetRunHistory") or {}, nil, 0
    table.sort(runs, function(a, b) return a.level > b.level end)
    for i = math.min(count, #runs), 1, -1 do
        level = level or runs[i].level
        if runs[i].level ~= level then break end
        n = n + 1
    end
    return level, n
end

local function improve(v)
    local level, n = lowest(v.last.threshold)
    if not level then return nil end
    if level == -1 then return string.format(GREAT_VAULT_REWARDS_HEROIC_IMPROVE or L["Finish %d dungeons on Mythic to improve your reward."], n) end
    return string.format(GREAT_VAULT_REWARDS_MYTHIC_IMPROVE or L["Finish %d dungeons at Mythic level %d or higher to improve your reward."], n, level == 0 and 2 or level + 1)
end

-- Tooltips ---------------------------------------------------------------------------------

local function tip(owner, fn, side)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, side or "ANCHOR_RIGHT")
    Tips.Clear()
    fn()
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
end
local function untip(owner) if GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end end

local function vaultTip(v)
    Tips.Title(GREAT_VAULT_REWARDS or L["Great Vault"])
    if v.state == "collect" then Tips.Text(GREAT_VAULT_REWARDS_WAITING or L["Rewards are waiting for you."], Style.INK.GOOD) end
    if v.done == 0 then Tips.Text(GREAT_VAULT_REWARDS_MYTHIC_INCOMPLETE or L["Finish a dungeon this week for a choice."])
    elseif v.done < v.all then
        local text = v.done == 1 and GREAT_VAULT_REWARDS_MYTHIC_COMPLETED_FIRST or GREAT_VAULT_REWARDS_MYTHIC_COMPLETED_SECOND
        Tips.Text(string.format(text or L["%d more dungeons for the next choice."], v.need - v.have))
    else
        Tips.Text(GREAT_VAULT_REWARDS_MYTHIC_COMPLETED_THIRD or L["Every choice of this week is yours."])
        local better = improve(v)
        if better then
            Tips.Text(GREAT_VAULT_IMPROVE_REWARD or L["Improve your reward"], Style.INK.GOOD)
            Tips.Text(better)
        end
    end
    Tips.Text(WEEKLY_REWARDS_CLICK_TO_PREVIEW_INSTRUCTIONS or L["Click to look at the Great Vault."], Style.INK.LABEL)
end

local function runWords(r) return r.late and string.format(DUNGEON_SCORE_OVERTIME_TIME or L["%s (over time)"], clock(r.time)) or clock(r.time) end
-- The quickest run, when it is another one than the tile's.
local function other(m) return m.fast and (m.fast.level ~= m.level or m.fast.time ~= m.time) and m.fast or nil end

local function mapTip(m)
    Tips.Title(m.name)
    if m.level == 0 then return Tips.Text(L["Not done this season"], Style.INK.LABEL) end
    if m.total then Tips.Line(L["Rating"], wrap(m.total, m.color)) end
    local r = m.fast or m
    Tips.Text(LFG_LIST_BEST_RUN or L["Best run"], Style.INK.LABEL)
    Tips.Line(L["Level"], "+" .. r.level)
    Tips.Line(L["Time"], wrap(runWords(r), r.late and Style.INK.DAMAGE or Style.INK.GOOD))
end

-- The top of the page ------------------------------------------------------------------------

local function label(parent, text)
    local fs = Style.Text(parent, Style.SIZE.body, "LEFT")
    Style.InkText(fs, "LABEL")
    if text then fs:SetText(text) end
    return fs
end

local function makeRating(head)
    local b = CreateFrame("Button", nil, head)
    b:SetPoint("TOPLEFT", head, "TOPLEFT", 4, 0)
    b:SetSize(110, HEAD_H)
    b.label = label(b, DUNGEON_SCORE or L["Mythic+ rating"])
    b.label:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.value = Style.Text(b, 38, "LEFT")
    b.value:SetPoint("TOPLEFT", b.label, "BOTTOMLEFT", 0, -4)
    b:SetScript("OnEnter", function(self)
        tip(self, function()
            Tips.Title(DUNGEON_SCORE or L["Mythic+ rating"])
            Tips.Text(DUNGEON_SCORE_DESC or L["Shift-click to link your rating."])
        end)
    end)
    b:SetScript("OnLeave", untip)
    b:SetScript("OnClick", function()
        if not (type(IsModifiedClick) == "function" and IsModifiedClick("CHATLINK")) then return end
        DUI.Pad.Share(GetDungeonScoreLink((score()), UnitName("player")), b)
    end)
    return b
end

local function makeAffix(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(AFFIX, AFFIX)
    b:EnableMouse(true)
    b.ring = W.Ring(b, AFFIX + 6)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b)
    local mask = b:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(b.icon)
    b.icon:AddMaskTexture(mask)
    b:SetScript("OnEnter", function(self) tip(self, function() Tips.Title(self.affix.name); Tips.Text(self.affix.text) end) end)
    b:SetScript("OnLeave", untip)
    return b
end

-- The Great Vault is a game window that hands out items, so only the game's own chest may
-- open it: the chest lies unseen over ours and takes the click. Until the game's page is
-- loaded a press loads it.
local function chest()
    local f = _G.ChallengesFrame
    local c = type(f) == "table" and f.WeeklyInfo and f.WeeklyInfo.Child and f.WeeklyInfo.Child.WeeklyChest
    return type(c) == "table" and c or nil
end

local home
local function lend(vault)
    local c = chest()
    if not c then return false end
    if not home then
        home = { parent = c:GetParent(), points = {} }
        for i = 1, c:GetNumPoints() do home.points[i] = { c:GetPoint(i) } end
        home.w, home.h = c:GetSize()
        c:HookScript("OnEnter", function() if home.over then home.over:GetScript("OnEnter")(home.over) end end)
        c:HookScript("OnLeave", function() if home.over then home.over:GetScript("OnLeave")(home.over) end end)
    end
    home.over = vault
    c:SetParent(vault)
    c:ClearAllPoints()
    c:SetAllPoints(vault)
    c:SetFrameLevel(vault:GetFrameLevel() + 5)
    c:SetAlpha(0)
    c:Show()
    return true
end
function Keys.GiveBack()
    local c = home and home.over and chest()
    if not c then return end
    home.over = nil
    c:SetParent(home.parent)
    c:ClearAllPoints()
    c:SetSize(home.w, home.h)
    for _, p in ipairs(home.points) do c:SetPoint(unpack(p)) end
    c:SetAlpha(1)
end

local function makeVault(head)
    local b = CreateFrame("Button", nil, head)
    b:SetHeight(HEAD_H)
    b.hi = b:CreateTexture(nil, "BACKGROUND")
    b.hi:SetTexture(Parts.WHITE)
    DUI.Palette.Paint(b.hi, "SetVertexColor", Parts.HI, Parts.HI[4] or 1)
    b.hi:SetPoint("TOPLEFT", b, "TOPLEFT", -8, 6)
    b.hi:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 8, -2)
    b.hi:Hide()
    b.label = label(b, L["Great Vault"])
    b.label:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -4)
    b.count = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.count:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, -4)
    b.bar = W.Bar(b, 7)
    b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -24)
    b.bar:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, -24)
    b.note = Style.Text(b, Style.SIZE.small, "LEFT")
    b.note:SetPoint("TOPLEFT", b.bar, "BOTTOMLEFT", 0, -7)
    b.note:SetPoint("TOPRIGHT", b.bar, "BOTTOMRIGHT", 0, -7)
    -- Waiting rewards glow, and hold still under the mouse.
    function b.Glow() W.GlowAround(b.bar, b.data ~= nil and b.data.state == "collect" and not b.over) end
    b:SetScript("OnEnter", function(self) self.over = true; self.Glow(); Parts.Light(self.hi, true); if self.data then tip(self, function() vaultTip(self.data) end, "ANCHOR_BOTTOMLEFT") end end)
    b:SetScript("OnLeave", function(self) self.over = nil; self.Glow(); Parts.Light(self.hi, false); untip(self) end)
    b:SetScript("OnHide", function(self) self.over = nil end)
    Press.On(b, function() return not chest() and { clicks = { Press.KEYS }, once = true, post = function() Retail.ShowPage("keys", true) end } or nil end)
    return b
end

local CHOICE = { L["%d more |4dungeon:dungeons; for your first choice."], L["%d more |4dungeon:dungeons; for a second choice."], L["%d more |4dungeon:dungeons; for a third choice."] }

-- tight: no room for more than the numbers.
local function fillVault(b, v, tight)
    b.data = v
    b.count:SetText(v.need and string.format(tight and L["%d of %d"] or L["%d of %d dungeons"], v.have, v.need) or "")
    Style.InkText(b.count, v.done == v.all and "GOOD" or "pop")
    W.BarAccent(b.bar)
    b.bar:SetValue(v.need and v.have / v.need or 0)
    local text = v.done < v.all and string.format(CHOICE[v.done + 1] or L["%d more |4dungeon:dungeons; for the next choice."], v.need - v.have) or L["Every choice is yours. Better runs make them better."]
    if v.state == "collect" then text = MYTHIC_PLUS_COLLECT_GREAT_VAULT or L["Rewards are waiting in the Great Vault."] end
    b.note:SetText(text)
    Style.InkText(b.note, v.state == "collect" and "GOOD" or "LABEL")
    b.Glow()
end

-- The dungeons ---------------------------------------------------------------------------------

local function flat(parent, layer, sub, out)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(Parts.WHITE)
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", -out, out)
    t:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", out, -out)
    return t
end

local function makeTile(page)
    local b = CreateFrame("Button", nil, page.main)
    b.view = CreateFrame("Frame", nil, b)
    b.view:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.view:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    b.edge = flat(b.view, "BACKGROUND", 0, 0)
    DUI.Palette.Paint(b.edge, "SetVertexColor", Style.BORDER, 1)
    b.icon = flat(b.view, "BORDER", 0, -1)
    b.shade = flat(b.view, "ARTWORK", 0, -1)
    Style.Gradient(b.shade, "VERTICAL", 0, 0, 0, 0.85, 0, 0, 0, 0)
    b.hi = flat(b.view, "ARTWORK", 1, -1)
    DUI.Palette.Paint(b.hi, "SetVertexColor", Parts.HI, Parts.HI[4] or 1)
    b.hi:Hide()
    b.level = Style.Text(b.view, 24, "LEFT")
    b.level:SetPoint("BOTTOMLEFT", b.view, "BOTTOMLEFT", 9, 7)
    b.time = Style.Text(b.view, Style.SIZE.body, "RIGHT")
    b.time:SetPoint("BOTTOMRIGHT", b.view, "BOTTOMRIGHT", -9, 9)
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("TOPLEFT", b.view, "BOTTOMLEFT", 0, -5)
    b.name:SetPoint("TOPRIGHT", b.view, "BOTTOMRIGHT", 0, -5)
    b.name:SetWordWrap(false)
    b.trace = W.Trace(b, -4, 1, "OVERLAY", true)
    b:SetScript("OnEnter", function(self) Parts.Light(self.hi, true); tip(self, function() mapTip(self.data) end) end)
    b:SetScript("OnLeave", function(self) Parts.Light(self.hi, false); untip(self) end)
    b:SetScript("OnClick", function(self)
        page.mine = self.data.id
        page.Refill()
    end)
    return b
end

local function fillTile(b, m, picked, h)
    local done, same = m.level > 0, b.data and b.data.id == m.id
    b.data = m
    b.view:SetHeight(h)
    b.icon:SetTexture(m.icon)
    b.icon:SetTexCoord(0.06, 0.94, 0.2, 0.8)
    b.icon:SetDesaturated(not done)
    b.icon:SetAlpha(done and 1 or 0.45)
    b.level:SetText(done and "+" .. m.level or "")
    if m.color then b.level:SetTextColor(unpack(m.color)) else Style.InkText(b.level, "VALUE") end
    b.time:SetText(done and clock(m.time) or "")
    Style.InkText(b.time, m.late and "DAMAGE" or "GOOD")
    b.name:SetText(m.name)
    Style.InkText(b.name, done and "VALUE" or "OFF")
    -- The line is as long as the tile was when it was drawn.
    local w = b:GetWidth()
    if same and b.drawn == w then b.trace.To(picked) else b.trace.Snap(picked and 1 or 0) end
    b.drawn = w
end

-- The page ---------------------------------------------------------------------------------------

local function drift(page)
    local art, key = page.card.art, "lfg:keys:drift"
    Motion.Tween(key, 0, 0, 0)
    if not (Motion.On() and page:IsVisible()) then return end
    local out = true
    local function leg()
        Motion.Clock(key, DRIFT, function(_, p)
            local at = (out and p or 1 - p)
            at = at * at * (3 - 2 * at) * 0.08
            art:SetTexCoord(at, at + 0.92, 0.17, 0.83)
        end, function()
            out = not out
            if page:IsVisible() then DUI.Soon(function() if page:IsVisible() then leg() end end) end
        end)
    end
    leg()
end

local fill
local function build(page)
    function page.Refill() if page:IsVisible() then fill(page) end end
    page.card = Card.New(page, { onGo = function() end })
    page.card.go:Hide()
    page.main = CreateFrame("Frame", nil, page)
    page.main:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, -TOP)
    page.main:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -Card.W - Win.RAIL_INSET - Parts.EDGE, 12)
    page.table = { view = page.main }
    local head = CreateFrame("Frame", nil, page.main)
    head:SetPoint("TOPLEFT", page.main, "TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", page.main, "TOPRIGHT", 0, 0)
    head:SetHeight(HEAD_H)
    page.head = head
    page.rating = makeRating(head)
    page.week = label(head, CHALLENGE_MODE_THIS_WEEK or L["This week"])
    page.affixes = {}
    page.vault = makeVault(head)
    page.words = Style.Text(head, Style.SIZE.small, "LEFT")
    page.words:SetSpacing(2)
    Style.InkText(page.words, "TEXT")
    page.title = Style.Text(page.main, Parts.HEAD, "LEFT")
    page.title:SetText(Style.Upper(MYTHIC_PLUS_SEASON_BEST or L["Season best"]))
    page.season = Style.Text(page.main, Style.SIZE.small, "RIGHT")
    Style.InkText(page.season, "LABEL")
    page.season:SetPoint("BOTTOMRIGHT", page.title, "BOTTOMLEFT", 0, 0)
    page.rule = Parts.Rule(page.main)
    page.tiles = {}
    Moment.New(page, page.Refill)
    page:HookScript("OnShow", function()
        ask("C_MythicPlus", "RequestCurrentAffixes")
        ask("C_MythicPlus", "RequestMapInfo")
        drift(page)
    end)
    page:HookScript("OnHide", function() Motion.Tween("lfg:keys:drift", 0, 0, 0); Keys.GiveBack() end)
    page:HookScript("OnSizeChanged", page.Refill)
end

local function newSeason()
    local now, seen = ask("C_MythicPlus", "GetCurrentSeason"), tonumber(ask("C_CVar", "GetCVar", "newMythicPlusSeason") or "")
    if not (now and seen and seen < now) then return nil end
    local text = { MYTHIC_PLUS_SEASON_DESC1 or L["Dungeon rewards have a higher item level."], MYTHIC_PLUS_SEASON_DESC2 or L["Enemies in Mythic dungeons are stronger."] }
    for _, a in ipairs(Keys.Affixes()) do
        if a.season == now then
            text[3] = (a.icon and "|T" .. a.icon .. ":18:18|t  " or "") .. string.format(MYTHIC_PLUS_SEASON_DESC3 or L["New seasonal affix: %s"], a.name)
            break
        end
    end
    return { title = NEW_SEASON_YAY or L["A new season!"], text = table.concat(text, "\n\n"), art = 460867, cover = true, close = function()
        ask("C_CVar", "SetCVar", "newMythicPlusSeason", tostring(now))
    end }
end

local function seasonName()
    local n = ask("C_MythicPlus", "GetCurrentUIDisplaySeason")
    if not n then return CHALLENGES or L["Mythic+"] end
    return string.format(MYTHIC_DUNGEON_SEASON or "%s %d", _G["EXPANSION_NAME" .. GetExpansionLevel()] or "", n)
end

-- The row at the top: the rating, the affixes and the vault, or for someone who never had
-- a key how to get one. Returns its height.
local function fillHead(page, maps)
    local rating, color = score()
    local v = Keys.Vault(rating)
    local new = v.state == "none"
    page.state = v.state
    page.rating:SetShown(not new)
    page.rating.value:SetText(tostring(rating))
    if color then page.rating.value:SetTextColor(unpack(color)) else Style.InkText(page.rating.value, "VALUE") end

    local fresh = new and (not maps[1] or maps[1].level == 0)
    local affixes = fresh and {} or Keys.Affixes()
    local tight = page.main:GetWidth() < 600
    local step = AFFIX + (tight and 7 or 12)
    local left = new and 4 or math.max(tight and 84 or 110, math.ceil(page.rating.label:GetStringWidth() or 0)) + (tight and 16 or 26)
    page.week:ClearAllPoints()
    page.week:SetPoint("TOPLEFT", page.head, "TOPLEFT", left, 0)
    page.week:SetShown(#affixes > 0)
    for i = 1, math.max(#affixes, #page.affixes) do
        local b = page.affixes[i]
        if affixes[i] and not b then b = makeAffix(page.head); page.affixes[i] = b end
        if affixes[i] then
            b.affix = affixes[i]
            b.icon:SetTexture(affixes[i].icon)
            b:SetPoint("TOPLEFT", page.head, "TOPLEFT", left + (i - 1) * step, -22)
        end
        b:SetShown(affixes[i] ~= nil)
    end
    if #affixes > 0 then left = left + #affixes * step + (tight and 10 or 16) end

    page.vault:SetShown(not new)
    page.words:SetShown(new)
    if new then
        Keys.GiveBack()
        page.words:ClearAllPoints()
        page.words:SetPoint("TOPLEFT", page.head, "TOPLEFT", left, 0)
        page.words:SetWidth(math.max(200, page.main:GetWidth() - left - 8))
        page.words:SetText(MYTHIC_PLUS_MISSING_KEYSTONE_MESSAGE or L["Finish a Mythic dungeon to get your first keystone."])
        return math.max(#affixes > 0 and HEAD_H or 0, math.ceil(page.words:GetStringHeight() or 0))
    end
    page.vault:ClearAllPoints()
    page.vault:SetPoint("TOPLEFT", page.head, "TOPLEFT", left, 0)
    page.vault:SetPoint("RIGHT", page.head, "RIGHT", -8, 0)
    fillVault(page.vault, v, tight)
    lend(page.vault)
    Press.Again(page.vault)
    return HEAD_H
end

local function fillCard(page, m)
    local card = page.card
    card.Cover(m and (m.art or m.icon) or nil, m and m.name or L["Mythic+"], nil, { 0, 0.92, 0.17, 0.83 })
    card.body:Begin()
    if m then
        card.body:Section(LFG_LIST_BEST_RUN or L["Best run"])
        if m.level == 0 then card.body:Text(L["Not done this season"], { size = Style.SIZE.small, color = Style.INK.LABEL, gap = 8 })
        else
            card.Line(L["Level"], "+" .. m.level)
            card.Line(L["Time"], runWords(m), m.late and "DAMAGE" or "GOOD")
            if m.total then card.Line(L["Rating"], wrap(m.total, m.color)) end
            local r = other(m)
            if r then
                card.body:Section(L["Fastest run"])
                card.Line(L["Level"], "+" .. r.level)
                card.Line(L["Time"], runWords(r), r.late and "DAMAGE" or "GOOD")
            end
        end
    end
    card.body:End()
    card.holder:ClearAllPoints()
    card.holder:SetPoint("TOPLEFT", card.art, "BOTTOMLEFT", 0, 0)
    card.holder:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 0, Card.FOOT)
    card.body.bar.Update()
end

function fill(page)
    local maps = Keys.Maps()
    page.maps = maps
    local pick
    for _, m in ipairs(maps) do if m.id == page.mine then pick = m end end
    pick = pick or maps[1]
    page.pick = pick
    if Moment.Fill(page, newSeason(), 0) then Keys.GiveBack()
    else
        local top = fillHead(page, maps) + 14
        page.head:SetHeight(top - 14)
        page.title:ClearAllPoints()
        page.title:SetPoint("TOPLEFT", page.main, "TOPLEFT", 0, -top)
        Style.InkText(page.title, "pop")
        page.season:ClearAllPoints()
        page.season:SetPoint("TOPRIGHT", page.main, "TOPRIGHT", 0, -top)
        page.season:SetText(#maps > 0 and seasonName() or L["No dungeons yet."])
        page.rule:ClearAllPoints()
        page.rule:SetPoint("TOPLEFT", page.main, "TOPLEFT", 0, -top - 18)
        page.rule:SetPoint("TOPRIGHT", page.main, "TOPRIGHT", 0, -top - 18)
        top = top + 32
        -- The picked tile's line stands 4 out, so the row keeps that much from both sides.
        local w = (page.main:GetWidth() - 8 - (COLS - 1) * GAP_X) / COLS
        local rows = math.max(1, math.ceil(#maps / COLS))
        local room = (page.main:GetHeight() - top - 4) / rows - NAME_H - GAP_Y
        local h = math.max(40, math.min(ART_H, math.floor(room)))
        for i = 1, math.max(#maps, #page.tiles) do
            local b = page.tiles[i]
            if maps[i] and not b then b = makeTile(page); page.tiles[i] = b end
            if maps[i] then
                b:SetSize(math.max(1, w), h + NAME_H)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", page.main, "TOPLEFT", 4 + ((i - 1) % COLS) * (w + GAP_X), -top - math.floor((i - 1) / COLS) * (h + NAME_H + GAP_Y))
                fillTile(b, maps[i], maps[i] == pick, h)
            end
            b:SetShown(maps[i] ~= nil)
        end
    end
    fillCard(page, pick)
end

Retail.Pages.keys = {
    build = build,
    fill = function(page) fill(page) end,
    pieces = function(page) return { page.main, page.card } end,
    badge = function()
        local n, color = score()
        return n > 0 and { text = tostring(n), color = color, ink = "LABEL" } or nil
    end,
}

local again = Win.Soon(function() return Retail.frame end, function()
    if Retail.page == "keys" then Retail.Refill() end
    Retail.Badge("keys")
end)
for _, event in ipairs({ "CHALLENGE_MODE_MAPS_UPDATE", "CHALLENGE_MODE_MEMBER_INFO_UPDATED", "CHALLENGE_MODE_COMPLETED", "BAG_UPDATE_DELAYED",
    "WEEKLY_REWARDS_UPDATE", "MYTHIC_PLUS_CURRENT_AFFIX_UPDATE" }) do
    DUI.RegisterEvent(event, again)
end
