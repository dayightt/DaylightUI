-- The Reputation page: factions under their group
-- names, each with its standing (in its pair's light end) and a thin bar
-- in that standing's gradient pair; the picked faction's pane, with the
-- game's three switches. Folding a group is the game's own fold.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
local L = DUI.L

local Reputation = {}
ns.Reputation = Reputation

Reputation.GREY = DUI.Style.INK.LABEL   -- a standing with no color of its own
Reputation.LAST = 8                         -- Exalted

function Reputation.StandingName(reaction)
    if type(GetText) == "function" then
        local ok, s = pcall(GetText, "FACTION_STANDING_LABEL" .. tostring(reaction), UnitSex and UnitSex("player") or 2)
        if ok and type(s) == "string" then return s end
    end
    return _G["FACTION_STANDING_LABEL" .. tostring(reaction)] or ""
end

local function plainColor(reaction)
    local c = type(FACTION_BAR_COLORS) == "table" and FACTION_BAR_COLORS[reaction]
    if c then return { c.r, c.g, c.b } end
    return Reputation.GREY
end

-- Retail: a friendship and a renown faction have their own standing and bar,
-- and a finished standard one is a full bar, as the game's own page draws them.
-- Returns the fields that differ, or nil for a plain faction.
function Reputation.RetailStanding(d)
    local id = d.factionID
    if type(id) ~= "number" then return nil end
    local G, M, C = C_GossipInfo, C_MajorFactions, C_Reputation
    local friend = type(G) == "table" and type(G.GetFriendshipReputation) == "function" and G.GetFriendshipReputation(id)
    if type(friend) == "table" and (friend.friendshipFactionID or 0) > 0 then
        local s = { standing = friend.reaction, reaction = 5 }   -- the game colors every friendship as Friendly
        if friend.nextThreshold == nil then s.full = true
        else s.min, s.max, s.value = friend.reactionThreshold or 0, friend.nextThreshold, friend.standing or 0 end
        return s
    end
    if type(C.IsMajorFaction) == "function" and C.IsMajorFaction(id) and type(M) == "table" then
        local m = type(M.GetMajorFactionData) == "function" and M.GetMajorFactionData(id) or nil
        local blue = type(BLUE_FONT_COLOR) == "table" and { BLUE_FONT_COLOR.r, BLUE_FONT_COLOR.g, BLUE_FONT_COLOR.b } or nil
        local s = { standing = string.format(RENOWN_LEVEL_LABEL or L["Renown %d"], m and m.renownLevel or 0), rgb = blue }
        if type(M.HasMaximumRenown) == "function" and M.HasMaximumRenown(id) then s.full = true
        elseif m then s.min, s.max, s.value = 0, m.renownLevelThreshold or 0, m.renownReputationEarned or 0
        else s.min, s.max, s.value = 0, 0, 0 end
        return s
    end
    if d.reaction == (MAX_REPUTATION_REACTION or Reputation.LAST) then return { full = true } end
end

-- Past the last rank a faction may go on to earn caches (paragon): its bar is the
-- way to the next one, full while a reward waits for you.
function Reputation.Paragon(d)
    local C, id = C_Reputation, d.factionID
    if type(id) ~= "number" or type(C.IsFactionParagonForCurrentPlayer) ~= "function" then return nil end
    if not C.IsFactionParagonForCurrentPlayer(id) then return nil end
    local value, threshold, _, pending, low = C.GetFactionParagonInfo(id)
    if low or type(value) ~= "number" or type(threshold) ~= "number" or threshold <= 0 then return nil end
    return { min = 0, max = threshold, value = value % threshold, full = pending == true, ready = pending == true }
end

function Reputation.Read()
    local C, out = C_Reputation, {}
    if type(C) ~= "table" or type(C.GetNumFactions) ~= "function" then return out end
    for i = 1, C.GetNumFactions() do
        local d = C.GetFactionDataByIndex(i)
        if d then
            out[#out + 1] = { index = i, id = d.factionID, name = d.name or "", header = d.isHeader == true,
                child = d.isChild == true, collapsed = d.isCollapsed == true, reaction = d.reaction or 4,
                min = d.currentReactionThreshold or 0, max = d.nextReactionThreshold or 0, value = d.currentStanding or 0,
                atWar = d.atWarWith == true, canWar = d.canToggleAtWar == true, canInactive = d.canSetInactive == true,
                watched = d.isWatched == true, desc = d.description }
            if DUI.IS_RETAIL then Reputation.ReadRetail(out[#out], d) end
        end
    end
    return out
end

-- What only retail's factions have, put on the entry f.
function Reputation.ReadRetail(f, d)
    f.headerRep = f.header and d.isHeaderWithRep == true
    if f.header and not f.headerRep then return end
    for k, v in pairs(Reputation.RetailStanding(d) or {}) do f[k] = v end
    local cache = Reputation.Paragon(d)
    if cache then
        f.standing = f.standing or Reputation.StandingName(f.reaction)
        for k, v in pairs(cache) do f[k] = v end
    end
    local C = C_Reputation
    f.warband = type(C.IsAccountWideReputation) == "function" and C.IsAccountWideReputation(d.factionID) == true
    f.bonus = d.hasBonusRepGain == true
    if f.header then f.canWar = false end   -- the game never lets a header go to war
end

function Reputation.Bar(f)
    local key, rgb = "REP_" .. f.reaction, plainColor(f.reaction)
    if f.rgb then key, rgb = nil, f.rgb end   -- a color of its own (renown)
    local span = f.max - f.min
    if f.full or span <= 0 then return { value = 1, max = 1, key = key, rgb = rgb } end
    return { value = f.value - f.min, max = span, key = key, rgb = rgb }
end

-- The row's hover text: "3,600 / 12,000", or nil with no span.
function Reputation.BarText(f)
    local span = f.max - f.min
    if f.full or span <= 0 then return nil end
    return string.format("%s / %s", ns.List.Number(f.value - f.min), ns.List.Number(span))
end

function Reputation.Items(factions)
    local items = {}
    for _, f in ipairs(factions) do
        if f.header and not f.headerRep then
            items[#items + 1] = { kind = "head", key = "h" .. f.index, text = f.name, folded = f.collapsed,
                                  indent = f.child and 1 or 0, data = f }
        else
            items[#items + 1] = { kind = "row", key = "f" .. tostring(f.id or f.index), text = f.name,
                right = f.ready and L["Reward ready"] or f.standing or Reputation.StandingName(f.reaction),
                rightColor = f.ready and DUI.Style.INK.GOOD or f.rgb or ns.List.Light("REP_" .. f.reaction) or plainColor(f.reaction),
                bar = Reputation.Bar(f), barText = Reputation.BarText(f), indent = f.child and 1 or 0, data = f }
        end
    end
    return items
end

function Reputation.Progress(f)
    if f.ready then return L["Reward ready"] end
    if f.full then return nil end
    if f.standing then return Reputation.BarText(f) end   -- its next rank has no name to give
    if f.reaction >= Reputation.LAST or f.max <= f.value then return nil end
    return string.format(L["%s more to %s"], ns.List.Number(f.max - f.value), Reputation.StandingName(f.reaction + 1))
end

local function picked(page)
    for _, item in ipairs(page.list.items) do
        if item.kind == "row" and item.key == page.list.selectedKey then return item.data end
    end
end

function Reputation.ShowPane(page)
    local P, f = page.pane, picked(page)
    P:SetShown(f ~= nil)
    if not f then return end
    DUI.Motion.Swap(P.title, f.name)   -- another pick's name lifts through the last one's
    DUI.Motion.Swap(P.sub, f.standing or Reputation.StandingName(f.reaction))
    local c = f.rgb or ns.List.Light("REP_" .. f.reaction) or plainColor(f.reaction)
    DUI.Palette.Paint(P.sub, "SetTextColor", c, 1)
    local b = Reputation.Bar(f)
    P.bar:SetMinMaxValues(0, b.max)
    -- The same faction gaining: the fill glides; another one picked: at once.
    DUI.Style.SetBarValue(P.bar, b.value, P.faction ~= f)
    ns.List.PaintBar(P.bar, b.key, b.rgb)
    P.barText:SetText(Reputation.Progress(f) or "")
    P.body:SetText(f.desc or "")
    local C = C_Reputation
    local active = type(C.IsFactionActive) ~= "function" or C.IsFactionActive(f.index)
    ns.List.SetToggle(P.toggles[1], f.watched, true, f.id or f.index)
    ns.List.SetToggle(P.toggles[2], f.atWar, f.canWar, f.id or f.index)
    ns.List.SetToggle(P.toggles[3], not active, f.canInactive, f.id or f.index)
    P.faction = f
    if DUI.IS_RETAIL then Reputation.ShowRenown(P, f) end
end

-- Retail's extras: the tag of a warband-wide faction, the mark of one you earn
-- more with, the fold arrow of a header that is a faction too, each kind's own
-- hover, View Renown, and the game's sort and older-reputations filter.

Reputation.CAST = "DaylightUIReputationRenown"
Reputation.FOLD = 18
Reputation.FILTER_H, Reputation.FILTER_GAP, Reputation.FILTER_W = 24, 8, 150

local function onRow(r)
    local W = DUI.Widgets
    ns.List.AddTag(r, "ui-star.png", DUI.Style.INK.GOOD)
    r.fold = W.IconButton(r, "ui-chevron.png", L["Fold or unfold"], function()
        if r.item then Reputation.Fold(r.item.data) end
    end, Reputation.FOLD)
    r.fold:SetPoint("LEFT", r, "LEFT", 4, 0)
    r.fold:Hide()
end

local function onDraw(r, item)
    local f = item.kind == "row" and item.data or {}
    local folds = f.headerRep == true
    r.fold:SetShown(folds)
    if folds then
        r.fold.icon:SetRotation(f.collapsed and math.pi / 2 or 0)
        r.text:SetPoint("TOPLEFT", r, "TOPLEFT", Reputation.FOLD + 8, -ns.List.PAD)
    end
    ns.List.LayTag(r, f.warband and (REPUTATION_SORT_TYPE_ACCOUNT or L["Warband"]) or nil, f.bonus)
end

function Reputation.Fold(f)
    if f.collapsed then C_Reputation.ExpandFactionHeader(f.index) else C_Reputation.CollapseFactionHeader(f.index) end
    ns.Window.Refresh()
end

local function warbandLine(Tips, f)
    if f.warband then Tips.Sub(REPUTATION_TOOLTIP_ACCOUNT_WIDE_LABEL or L["Shared by your warband"]) end
end

-- A friendship's rank, words and progress (ShowFriendshipReputationTooltip).
local function friendTip(f, friend)
    local Tips = DUI.Tips
    local ranks = C_GossipInfo.GetFriendshipReputationRanks(friend.friendshipFactionID)
    local name = friend.name or f.name
    if type(ranks) == "table" and (ranks.maxLevel or 0) > 0 then
        name = string.format("%s (%d / %d)", name, ranks.currentLevel, ranks.maxLevel)
    end
    GameTooltip:SetText(name, 1, 1, 1)
    warbandLine(Tips, f)
    if type(friend.text) == "string" and friend.text ~= "" then Tips.Text(friend.text) end
    local text = Reputation.BarText(f)
    Tips.Text(text and string.format("%s (%s)", f.standing, text) or f.standing or "")
end

function Reputation.Tip(r)
    local item = r.item
    local f = item and item.kind == "row" and item.data
    if not f or type(GameTooltip) ~= "table" then return end
    local id, Tips = f.id, DUI.Tips
    -- The cache's reward comes with an item, which only this tooltip of the game's shows.
    if C_Reputation.IsFactionParagonForCurrentPlayer(id) and ReputationUtil and EmbeddedItemTooltip then
        EmbeddedItemTooltip:SetOwner(r, "ANCHOR_RIGHT")
        DUI.SafeCall(ReputationUtil.AddParagonRewardsToTooltip, EmbeddedItemTooltip, id)
        EmbeddedItemTooltip:Show()
        r.cacheTip = true
        return
    end
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    Tips.Clear()
    local friend = C_GossipInfo.GetFriendshipReputation(id)
    if type(friend) == "table" and (friend.friendshipFactionID or 0) > 0 then
        friendTip(f, friend)
    elseif C_Reputation.IsMajorFaction(id) and RenownRewardUtil then
        -- The rewards load as they are asked for: drawn again once they are in.
        DUI.SafeCall(RenownRewardUtil.AddMajorFactionToTooltip, GameTooltip, id, function()
            if GameTooltip:IsOwned(r) and r.item == item then Reputation.Tip(r) end
        end)
    else
        GameTooltip:SetText(f.name, 1, 1, 1)
        warbandLine(Tips, f)
        if f.desc and f.desc ~= "" then Tips.Text(f.desc) end
    end
    if f.bonus then
        Tips.Text(BONUS_REPUTATION_TITLE or L["Bonus reputation"])
        if BONUS_REPUTATION_TOOLTIP then Tips.Sub(BONUS_REPUTATION_TOOLTIP) end
    end
    Tips.Flush(GameTooltip)
    GameTooltip:Show()
    r.repTip = true
end

function Reputation.HideTip(r)
    if r.cacheTip then
        r.cacheTip = nil
        if EmbeddedItemTooltip_Hide then EmbeddedItemTooltip_Hide(EmbeddedItemTooltip) else EmbeddedItemTooltip:Hide() end
    end
    if r.repTip then
        r.repTip = nil
        if GameTooltip:IsOwned(r) then GameTooltip:Hide() end
    end
end

-- View Renown opens the game's journal at the faction. Loading that game window
-- from an addon would taint it, so until it's loaded the click goes to the game's
-- own micro button through a secure button, and only then to the faction.
local caster
local function openJourney()
    local f = ns.window and ns.window.pages.reputation and ns.window.pages.reputation.pane.faction
    if not (f and EncounterJournal and type(OpenEncounterJournalToJourney) == "function") then return end
    OpenEncounterJournalToJourney(f.id)
end

local function overRenown(b)
    if b.off or EncounterJournal or InCombatLockdown() or not EJMicroButton then return end
    caster = caster or DUI.Win.Caster({ name = Reputation.CAST,
        above = function() return ns.window end,
        enter = function(row) row:GetScript("OnEnter")(row) end,
        leave = function(row) row:GetScript("OnLeave")(row) end,
        post = function(_, button)
            if button ~= "LeftButton" then return end
            openJourney()
            caster.Hide()
        end })
    caster.Over(b, { type1 = "click", clickbutton1 = EJMicroButton })
end

local function buildRetail(page)
    local P, W = page.pane, DUI.Widgets
    local b = P.button
    b.text:SetText(VIEW_RENOWN_BUTTON_LABEL or L["View Renown"])
    b:SetMotionScriptsWhileDisabled(true)   -- a locked faction says on hover how it opens
    b:HookScript("OnEnter", function(self)
        overRenown(self)
        if not (self.off and self.why and self.why ~= "") then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        DUI.Tips.Clear()
        DUI.Tips.Text(self.why)
        DUI.Tips.Flush(GameTooltip)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    b:SetScript("OnClick", function()
        if InCombatLockdown() then return ns.Menus.PickTitle() end   -- says "Not in combat" where the game says it
        openJourney()
    end)
    page:HookScript("OnHide", function() if caster then caster.Hide() end end)
    page.filter = W.MenuButton(page, "", Reputation.FILTER_H)
    page.filter:SetScript("OnClick", Reputation.Filter)
end

function Reputation.ShowRenown(P, f)
    local major = C_Reputation.IsMajorFaction(f.id)
    P.button:SetShown(major)
    if caster and not major then caster.Hide() end
    if not major then return end
    local m = C_MajorFactions.GetMajorFactionData(f.id)
    P.button.why = m and m.unlockDescription or nil
    P.button.SetOff(not (m and m.isUnlocked))
end

local function sorts()
    local T = Enum.ReputationSortType
    return { { "s" .. T.None, REPUTATION_SORT_TYPE_SHOW_ALL or L["All"], T.None },
             { "s" .. T.Account, REPUTATION_SORT_TYPE_ACCOUNT or L["Warband"], T.Account },
             { "s" .. T.Character, DUI.UnitName("player"), T.Character } }
end

function Reputation.FilterLabel(page)
    local now = C_Reputation.GetReputationSortType()
    for _, s in ipairs(sorts()) do
        if s[3] == now then page.filter.SetLabel(s[2], Reputation.FILTER_W) end
    end
end

function Reputation.Filter(owner)
    local C = C_Reputation
    local keys, values, sortOf = {}, {}, {}
    for _, s in ipairs(sorts()) do
        keys[#keys + 1] = s[1]
        values[s[1]], sortOf[s[1]] = s[2], s[3]
    end
    -- Only a player who owns the current expansion has older ones to hide.
    if GetExpansionLevel() == GetServerExpansionLevel() and GetExpansionLevel() ~= LE_EXPANSION_CLASSIC then
        keys[#keys + 1] = "legacy"
        values.legacy = REPUTATION_CHECKBOX_SHOW_LEGACY_REPUTATIONS or L["Show older reputations"]
    end
    DUI.Widgets.OpenMenu(owner, keys, values, nil, function(k)
        if k == "legacy" then C.SetLegacyReputationsShown(not C.AreLegacyReputationsShown())
        else C.SetReputationSortType(sortOf[k]) end
        ns.Window.Refresh()
    end, nil, { checked = function(k)
        if k == "legacy" then return C.AreLegacyReputationsShown() end
        return sortOf[k] == C.GetReputationSortType()
    end })
end

function Reputation.Build(page)
    page.list = ns.List.Make(page, {
        row = ns.List.BAR_ROW,
        onRow = DUI.IS_RETAIL and onRow or nil,
        onDraw = DUI.IS_RETAIL and onDraw or nil,
        onEnter = DUI.IS_RETAIL and Reputation.Tip or nil,
        onLeave = DUI.IS_RETAIL and Reputation.HideTip or nil,
        onPick = function() Reputation.ShowPane(page) end,
        onFold = function(item)
            local C = C_Reputation
            if item.data.collapsed then C.ExpandFactionHeader(item.data.index) else C.CollapseFactionHeader(item.data.index) end
            ns.Window.Refresh()
        end,
    })
    page.pane = ns.List.Pane(page)
    local P = page.pane
    ns.List.AddToggle(P, L["Inactive"], function()
        local f = P.faction
        if f then C_Reputation.SetFactionActive(f.index, not C_Reputation.IsFactionActive(f.index)) end
        ns.Window.Refresh()
    end, function() return _G.REPUTATION_MOVE_TO_INACTIVE end)
    ns.List.AddToggle(P, L["At war"], function()
        if P.faction then C_Reputation.ToggleFactionAtWar(P.faction.index) end
        ns.Window.Refresh()
    end, function() return _G.REPUTATION_AT_WAR_DESCRIPTION end)
    ns.List.AddToggle(P, L["Show on the experience bar"], function(t)
        if P.faction then C_Reputation.SetWatchedFactionByIndex(t.on and 0 or P.faction.index) end
        ns.Window.Refresh()
    end, function() return _G.REPUTATION_SHOW_AS_XP end)
    -- Built bottom up; read top down: watch, at war, inactive.
    P.toggles = { P.toggles[3], P.toggles[2], P.toggles[1] }
    if DUI.IS_RETAIL then buildRetail(page) end
end

function Reputation.Place(page)
    local E, W = ns.List.EDGE, ns.Window.Width()
    local paneW = ns.List.PANE_W
    local down = 0
    if page.filter then
        page.filter:ClearAllPoints()
        page.filter:SetPoint("TOPLEFT", page, "TOPLEFT", E, -ns.List.TOP)
        down = Reputation.FILTER_H + Reputation.FILTER_GAP
    end
    ns.List.Place(page.list, E, W - 3 * E - paneW, down)
    ns.List.PlacePane(page.pane, W - E - paneW, paneW)
end

function Reputation.Refresh(page)
    local items = Reputation.Items(Reputation.Read())
    local L = page.list
    local found = false
    for _, item in ipairs(items) do if item.key == L.selectedKey then found = true end end
    if not found then
        L.selectedKey = nil
        for _, item in ipairs(items) do
            if item.kind == "row" then L.selectedKey = item.key; break end
        end
    end
    ns.List.Set(L, items)
    if page.filter then Reputation.FilterLabel(page) end
    Reputation.ShowPane(page)
end

Reputation.events = DUI.IS_RETAIL
    and { "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "MAJOR_FACTION_UNLOCKED", "QUEST_LOG_UPDATE" }
    or { "UPDATE_FACTION" }
Reputation.Available = function() return type(C_Reputation) == "table" and type(C_Reputation.GetNumFactions) == "function" end

ns.Window.Register("reputation", Reputation)
