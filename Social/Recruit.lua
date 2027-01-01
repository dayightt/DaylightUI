-- Social window, Recruit page (retail's Recruit A Friend): the recruits as friends rows
-- with their activity rewards at the right end, the next reward over them, the reward
-- lists behind chips, and the link to recruit with behind the "+".
--
-- Claiming, the link and removing a recruit are calls the game takes only from a real
-- click, so each runs right in one. The older rewards are claimed one a click for the
-- same reason, where the game's own button goes on by itself.

local _, DUI = ...
DUI.Social = DUI.Social or {}
local ns = DUI.Social
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Recruit = {}
ns.Recruit = Recruit

Recruit.EDGE = 16
Recruit.CHIPS_Y = 13
Recruit.TOP = 44
Recruit.ROW, Recruit.REWARD_ROW = 42, 46
Recruit.ICON, Recruit.BUTTON = 28, 22
Recruit.ACTIVITY = 22
Recruit.ACTIVITIES = 3
Recruit.view = 0     -- 0: the recruits; n: the n-th reward version, the newest first

local STATE = { WAITING = 0, READY = 1, CLAIMED = 2 }      -- Enum.RafRecruitActivityState
local SUB = { TRIAL = 0, ACTIVE = 1, INACTIVE = 2 }        -- Enum.RafRecruitSubStatus
local GAME_TIME = 4                                        -- Enum.RafRewardType.GameTime

local function W() return DUI.Widgets end
local function Data() return ns.Data end
local function RAF() return type(C_RecruitAFriend) == "table" and C_RecruitAFriend or nil end
local function ink(role, text) return Win.Parts.Hex(Style.INK[role]) .. text .. "|r" end

function Recruit.Info()
    local R = RAF()
    local info = R and R.GetRAFInfo()
    if type(info) ~= "table" or type(info.versions) ~= "table" or #info.versions == 0 then return nil end
    return info
end

-- { maxRecruits, maxRecruitMonths, maxRecruitmentUses, daysInCycle }, zeros until known.
function Recruit.Limits()
    local R = RAF()
    local s = R and R.GetRAFSystemInfo()
    s = type(s) == "table" and s or {}
    return { recruits = s.maxRecruits or 0, months = s.maxRecruitMonths or 0, uses = s.maxRecruitmentUses or 0, days = s.daysInCycle or 0 }
end

-- A claim or link the game didn't take: say so, and where it can be done instead.
local function took(ok)
    if ok then return true end
    DUI.Print(L["The game didn't take that. The arrows beside the close button open its own window."])
    return false
end

-- The recruits, sorted as the game does: online first, newest program, then by name.
-- One whose friend info hasn't come yet goes by their BattleTag.
function Recruit.List(info)
    local out, seen = {}, {}
    for _, r in ipairs(info.recruits or {}) do out[#out + 1] = { raf = r, id = r.wowAccountGUID } end
    table.sort(out, function(a, b) return tostring(a.id) < tostring(b.id) end)
    for _, r in ipairs(out) do
        local raf = r.raf
        local account = C_BattleNet.GetAccountInfoByID(raf.bnetAccountID, raf.wowAccountGUID)
        local g = type(account) == "table" and account.gameAccountInfo
        if g and not g.isWowMobile then r.friend = Data().FriendOf(account) end
        local tag = type(raf.battleTag) == "string" and raf.battleTag:match("^[^#]+") or ""
        r.name = r.friend and r.friend.account or tag
        r.plain = tag
        if r.name == "" then r.name = RAF_PENDING_RECRUIT or L["Pending recruit"] end
        r.online = r.friend ~= nil and r.friend.status ~= "off"
        seen[raf.bnetAccountID] = (seen[raf.bnetAccountID] or 0) + 1
        r.nth = seen[raf.bnetAccountID]
    end
    for _, r in ipairs(out) do
        if seen[r.raf.bnetAccountID] > 1 and not (r.friend and r.friend.char) then
            r.name = string.format(RAF_RECRUIT_NAME_MULTIPLE or "%s (%d)", r.name, r.nth)
        end
    end
    table.sort(out, function(a, b)
        if a.online ~= b.online then return a.online end
        local va, vb = a.raf.versionRecruited or 0, b.raf.versionRecruited or 0
        if va ~= vb then return va > vb end
        if a.plain ~= b.plain then return a.plain < b.plain end
        return tostring(a.id) < tostring(b.id)
    end)
    return out
end

local function statusOf(r)
    local sub = r.raf.subStatus
    if r.online then
        if sub == SUB.ACTIVE then return RAF_ACTIVE_RECRUIT or L["Active@@recruit"], Style.INK.GOOD end
        if sub == SUB.TRIAL then return RAF_TRIAL_RECRUIT or L["Trial"], Style.INK.WARN end
        return RAF_INACTIVE_RECRUIT or L["Inactive@@recruit"], Style.INK.LABEL
    end
    if sub == SUB.INACTIVE or not r.friend then return RAF_INACTIVE_RECRUIT or L["Inactive@@recruit"], Style.INK.OFF end
    return ns.Friends.Sub(r.friend), Style.INK.OFF
end

local function monthsLine(r)
    local most = Recruit.Limits().months
    return string.format(RAF_RECRUIT_TOOLTIP_MONTH_COUNT or L["%d of %d months earned"], math.max(most - (r.raf.monthsRemaining or 0), 0), most)
end

-- A recruit's activities: three rewards for playing together

local function questName(a) return C_QuestLog.GetTitleForQuestID(a.rewardQuestID) end

function Recruit.ClaimActivity(r, a)
    if a.state ~= STATE.READY then return end
    if took(RAF().ClaimActivityReward(a.activityID, r.raf.acceptanceID)) then
        PlaySound(SOUNDKIT.RAF_RECRUIT_REWARD_CLAIM)
        Recruit.claimed[r.raf.acceptanceID .. ":" .. a.activityID] = true
        Recruit.Render(true)
    end
end

local function stateOf(r, a)
    return Recruit.claimed[tostring(r.raf.acceptanceID) .. ":" .. a.activityID] and STATE.CLAIMED or a.state
end

function Recruit.ActivityTip(owner, r, a)
    local tip = GameTooltip
    local T = DUI.Tips
    local state = stateOf(r, a)
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    T.Clear()
    local name = questName(a)
    if not name then
        -- The quest's name is on its way: asked again when it lands (QUEST_DATA_LOAD_RESULT).
        C_QuestLog.RequestLoadQuestByID(a.rewardQuestID)
        T.Title(RETRIEVING_DATA or L["Loading..."])
        T.Flush(tip)
        tip:Show()
        return
    end
    T.Title(name)
    T.Text(string.format(RAF_RECRUIT_ACTIVITY_DESCRIPTION or L["Play with %s to earn this reward."], r.name))
    for _, line in ipairs(RAF().GetRecruitActivityRequirementsText(a.activityID, r.raf.acceptanceID) or {}) do T.Text(line, Style.INK.VALUE) end
    T.Gap()
    T.Text(state == STATE.WAITING and (QUEST_REWARDS or L["Rewards"]) or YOU_EARNED_LABEL or L["You earned:"], Style.INK.LABEL)
    T.Flush(tip)
    if GameTooltip_AddQuestRewardsToTooltip then
        GameTooltip_AddQuestRewardsToTooltip(tip, a.rewardQuestID, TOOLTIP_QUEST_REWARDS_STYLE_NONE)
    end
    if state == STATE.READY then
        T.Clear()
        T.Hint(L["Click to claim"])
        T.Flush(tip)
    elseif state == STATE.CLAIMED then
        T.Clear()
        T.Text(L["Claimed"], Style.INK.GOOD)
        T.Flush(tip)
    end
    tip:Show()
end

-- One recruit's hover, menu and side card

function Recruit.Tip(owner, r)
    local T = DUI.Tips
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    T.Clear()
    T.Title(r.name)
    T.Text(string.format(RAF_RECRUIT_TOOLTIP_DESC or L["You earn rewards for up to %d months of game time they buy."], Recruit.Limits().months))
    T.Gap()
    T.Text(monthsLine(r), Style.INK.VALUE)
    T.Gap()
    T.Hint(L["Click: pick to whisper or invite"])
    T.Hint(L["Right-click: more"])
    T.Flush(GameTooltip)
    GameTooltip:Show()
end

-- It can't be undone, so as in the game the word has to be typed first.
function Recruit.AskRemove(r, wrong)
    local word = REMOVE_RECRUIT_CONFIRM_STRING or L["REMOVE"]
    local text = string.format(L["Remove %s from your recruits? This can't be undone."], r.name) .. "\n\n"
        .. ink(wrong and "BAD" or "LABEL", string.format(L["Type %s to confirm."], word))
    W().Ask({ key = "rafRemove", text = text, yes = REMOVE or L["Remove"], no = CANCEL or L["Cancel"], input = { initial = "" },
        onYes = function(typed)
            if string.upper(typed or "") ~= string.upper(word) then return Recruit.AskRemove(r, true) end
            took(RAF().RemoveRAFRecruit(r.raf.wowAccountGUID) ~= false)
        end })
end

function Recruit.Menu(owner, r)
    local keys, values = {}, {}
    local function add(k, v) keys[#keys + 1] = k; values[k] = v end
    local f = r.friend
    if f then
        add("whisper", WHISPER or L["Whisper"])
        if ns.Friends.CanInvite(f) then add("invite", ns.Friends.InviteWord(f)) end
        if Data().CanSummon(f) then add("summon", Data().SummonWord()) end
    end
    add("remove", RAF_REMOVE_RECRUIT or L["Remove recruit"])
    W().OpenMenu(owner, keys, values, nil, function(k)
        if k == "whisper" then Data().WhisperFriend(f)
        elseif k == "invite" then ns.Friends.Invite(owner, f)
        elseif k == "summon" then Data().Summon(f)
        else Recruit.AskRemove(r) end
    end, nil, { atCursor = true, whisper = f and { whisper = Data().FriendWho(f) } or nil })
end

local function picked()
    for _, r in ipairs(Recruit.list or {}) do if r.id == Recruit.picked then return r end end
end

function Recruit.Spec(r)
    local f = r.friend
    local buttons, rows = {}, {}
    local text, color = statusOf(r)
    rows[1] = { value = text, color = color }
    if Recruit.Limits().months > 0 then rows[2] = { label = L["Months"], value = monthsLine(r) } end
    local gifts = {}
    for i, a in ipairs(r.raf.activities or {}) do
        local state = stateOf(r, a)
        gifts[i] = ink(state == STATE.READY and "GOOD" or state == STATE.CLAIMED and "OFF" or "VALUE", questName(a) or RETRIEVING_DATA or L["Loading..."])
        if state == STATE.READY and not buttons[1] then
            buttons[1] = { text = CLAIM_REWARD or L["Claim reward"], primary = true, onClick = function() Recruit.ClaimActivity(r, a) end }
        end
    end
    if #gifts > 0 then rows[#rows + 1] = { label = L["Rewards for playing together"], value = table.concat(gifts, "\n"), lines = #gifts * 2, spacing = 4 } end
    if f then
        if Data().CanSummon(f) then
            buttons[#buttons + 1] = { text = Data().SummonWord(), off = not Data().SummonReady(f), onClick = function() Data().Summon(f) end }
        end
        if ns.Friends.CanInvite(f) then
            buttons[#buttons + 1] = { text = ns.Friends.InviteWord(f), primary = #buttons == 0, more = (Data().Invitable(f)) > 1,
                onClick = function(b) ns.Friends.Invite(b, f) end }
        end
        buttons[#buttons + 1] = { text = WHISPER or L["Whisper"], whisper = Data().FriendWho(f), onClick = function() Data().WhisperFriend(f) end }
    end
    local c
    if f and f.char and r.online then c = { Style.ClassTextColor(f.class) } end
    return { icon = f and f.class and DUI.ClassIcon and { DUI.ClassIcon(f.class, f.guid) } or nil, initial = r.plain ~= "" and r.plain or nil,
        title = f and f.char or r.name, sub = f and f.char and f.account or r.raf.battleTag, color = c or (r.online and Style.INK.VALUE or Style.INK.OFF),
        rows = rows, buttons = buttons }
end

function Recruit.PaintDetail()
    local page = Recruit.page
    local r = Recruit.view == 0 and picked() or nil
    if not r then Recruit.picked = nil end
    return page.detail:Set(r and Recruit.Spec(r) or nil)
end

-- Rewards

-- Name and quality color. nil while the item is loading: its data is asked for.
function Recruit.RewardName(w)
    local name
    if w.petInfo then name = w.petInfo.speciesName
    elseif w.mountInfo then name = C_MountJournal.GetMountInfoByID(w.mountInfo.mountID)
    elseif w.titleInfo then
        local title = TitleUtil.GetNameFromTitleMaskID(w.titleInfo.titleMaskID)
        name = title and string.format(RAF_REWARD_TITLE or L["Title: %s"], title)
    elseif w.appearanceInfo or w.appearanceSetInfo or w.illusionInfo then
        name = C_Item.GetItemNameByID(w.itemID)
        if not name then C_Item.RequestLoadItemDataByID(w.itemID) end
    else name = RAF_BENEFIT4 or L["Game time"] end
    if name and (w.repeatableClaimCount or 1) > 1 then name = string.format(RAF_REWARD_NAME_MULTIPLE or "%s x%d", name, w.repeatableClaimCount) end
    return name
end

local function rewardMonths(w)
    if w.repeatable then return string.format(RAF_REPEATABLE_MONTHS or L["Every %d months"], w.monthCost) end
    return string.format(RAF_MONTHS or L["%d months"], w.monthsRequired + w.monthCost)
end

-- How the next one is doing, in the game's words.
local function nextLine(w)
    if w.canClaim then return RAF_YOU_HAVE_EARNED or L["You have earned:"] end
    if w.monthCost > 1 then
        return string.format(RAF_NEXT_REWARD_AFTER or L["Next reward: %d of %d months"], w.monthCost - w.availableInMonths, w.monthCost)
    end
    return w.monthsRequired == 0 and (RAF_FIRST_REWARD or L["First reward:"]) or RAF_NEXT_REWARD or L["Next reward:"]
end

function Recruit.Claim(w)
    if not w.canClaim then return end
    -- Game time has its own question, the game's.
    if w.rewardType == GAME_TIME then
        if WowTokenRedemptionFrame_ShowDialog then WowTokenRedemptionFrame_ShowDialog("RAF_GAME_TIME_REDEEM_CONFIRMATION_SUB", w.rafVersion)
        else took(false) end
        return
    end
    if took(RAF().ClaimNextReward(w.rafVersion)) then
        PlaySound(SOUNDKIT.RAF_RECRUIT_REWARD_CLAIM)
        if Recruit.nextRow then Win.Parts.Shine(Recruit.nextRow) end
    end
end

-- Ctrl-click: how it looks on you, as each kind is tried on.
local function dressUp(w)
    if w.petInfo then
        if w.petInfo.displayID > 0 then DressUpBattlePet(w.petInfo.creatureID, w.petInfo.displayID, w.petInfo.speciesID) end
    elseif w.mountInfo then if w.mountInfo.mountID > 0 then DressUpMount(w.mountInfo.mountID) end
    elseif w.appearanceInfo then DressUpVisual(w.appearanceInfo.appearanceID)
    elseif w.appearanceSetInfo then DressUpTransmogSet(w.appearanceSetInfo.appearanceIDs)
    elseif w.illusionInfo then
        local slot, source = TransmogUtil.GetBestWeaponInfoForIllusionDressup()
        DressUpVisual(source, slot, w.illusionInfo.spellItemEnchantmentID)
    end
end

local function rewardClick(w)
    if IsModifiedClick("DRESSUP") then return dressUp(w) end
    if IsModifiedClick("CHATLINK") and (w.itemID or 0) > 0 then
        local _, link = C_Item.GetItemInfo(w.itemID)
        if link then DUI.InsertLink(link) end
    end
end

-- The rows

local function light(b)
    b.hi = b:CreateTexture(nil, "BACKGROUND")
    b.hi:SetTexture(Win.Parts.WHITE)
    DUI.Palette.Paint(b.hi, "SetVertexColor", Win.Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.shine = b:CreateTexture(nil, "OVERLAY", nil, 7)
    b.shine:SetTexture(Win.Parts.WHITE)
    b.shine:SetBlendMode("ADD")
    b.shine:Hide()
end

local function texts(b, left, right)
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("TOPLEFT", b, "TOPLEFT", left, -7)
    b.name:SetPoint("RIGHT", right, "LEFT", -10, 0)
    b.name:SetWordWrap(false)
    b.sub = Style.Text(b, Style.SIZE.small, "LEFT")
    b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
    b.sub:SetPoint("RIGHT", right, "LEFT", -10, 0)
    b.sub:SetWordWrap(false)
    Style.InkText(b.sub, "LABEL")
end

local function hideTip(self)
    if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end

local function makeReward(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    light(b)
    Win.Parts.ItemIcon(b, Recruit.ICON)
    b.edge:SetPoint("LEFT", b, "LEFT", 8, 0)
    DUI.Palette.Paint(b.edge, "SetVertexColor", Style.BORDER)
    b.go = W().Button(b, "", Recruit.BUTTON)
    b.go:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.go:SetMotionScriptsWhileDisabled(true)
    b.state = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.state:SetPoint("RIGHT", b, "RIGHT", -10, 0)
    b.rightEnd = CreateFrame("Frame", nil, b)   -- where the words stop: the button or the state
    b.rightEnd:SetSize(1, 1)
    texts(b, 8 + Recruit.ICON + 2 + 10, b.rightEnd)
    local tip = Win.Parts.ItemTip(function(self)
        local w = self.reward
        if not w or (w.itemID or 0) <= 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(w.itemID)
        GameTooltip:Show()
        return (select(2, C_Item.GetItemInfo(w.itemID)))
    end)
    b:SetScript("OnEnter", function(self)
        Win.Parts.Light(self.hi, true)
        tip(self)
    end)
    b:SetScript("OnLeave", function(self) Win.Parts.Light(self.hi, false); hideTip(self) end)
    b:SetScript("OnClick", function(self) if self.reward then rewardClick(self.reward) end end)
    return b
end

-- go: { text, off, tip, onClick }, or state: a word at the right end.
local function rewardRow(s, w, sub, go, state, color)
    local b = s:Piece("reward", makeReward, Recruit.REWARD_ROW, 2)
    b.reward = w
    b.icon:SetTexture(w.iconID)
    local far = not (w.claimed or w.canClaim or w.canAfford)
    b.icon:SetDesaturated(far)
    b.icon:SetAlpha(far and 0.6 or 1)
    b.name:SetText(Recruit.RewardName(w) or RETRIEVING_DATA or L["Loading..."])
    Style.InkText(b.name, w.claimed and "OFF" or "VALUE")
    b.sub:SetText(sub or "")
    b.go:SetShown(go ~= nil)
    b.state:SetText(state or "")
    DUI.Palette.Paint(b.state, "SetTextColor", color or Style.INK.LABEL, 1)
    b.rightEnd:ClearAllPoints()
    b.rightEnd:SetPoint("RIGHT", go and b.go or b.state, "LEFT", 0, 0)
    if go then
        b.go.text:SetText(go.text)
        b.go.FitWidth(64)
        b.go.SetOff(go.off)
        b.go:SetScript("OnClick", go.onClick)
    end
    Win.Parts.Light(b.hi, b:IsMouseOver() == true, true)
    return b
end

local function makeRecruit(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    light(b)
    b.pick = b:CreateTexture(nil, "BORDER")
    b.pick:SetTexture(Win.Parts.WHITE)
    b.pick:SetAllPoints(b)
    b.pick:Hide()
    b.pickEdge = b:CreateTexture(nil, "BORDER", nil, 1)
    b.pickEdge:SetTexture(Win.Parts.WHITE)
    b.pickEdge:SetWidth(Win.Parts.PICK_EDGE)
    b.pickEdge:SetPoint("TOPLEFT", b.pick, "TOPLEFT", 0, 0)
    b.pickEdge:SetPoint("BOTTOMLEFT", b.pick, "BOTTOMLEFT", 0, 0)
    b.pickEdge:Hide()
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetTexture(DUI.MEDIA .. "shape-circle.png")
    b.dot:SetSize(DUI.Lfg.Rows.DOT, DUI.Lfg.Rows.DOT)
    b.dot:SetPoint("LEFT", b, "LEFT", 10, 0)
    b.gifts = {}
    local right
    for i = Recruit.ACTIVITIES, 1, -1 do
        local g = W().IconButton(b, "ui-star.png", nil, function(self)
            if self.activity then Recruit.ClaimActivity(b.recruit, self.activity) end
        end, Recruit.ACTIVITY)
        if right then g:SetPoint("RIGHT", right, "LEFT", -4, 0) else g:SetPoint("RIGHT", b, "RIGHT", -8, 0) end
        g:HookScript("OnEnter", function(self)
            Win.Parts.Light(b.hi, true)
            if self.activity then Recruit.ActivityTip(self, b.recruit, self.activity) end
        end)
        g:HookScript("OnLeave", function(self) Win.Parts.Light(b.hi, b:IsMouseOver() == true); hideTip(self) end)
        b.gifts[i], right = g, g
    end
    texts(b, 10 + DUI.Lfg.Rows.DOT + 7, right)
    b:SetScript("OnEnter", function(self) Win.Parts.Light(self.hi, true); Recruit.Tip(self, self.recruit) end)
    b:SetScript("OnLeave", function(self) Win.Parts.Light(self.hi, false); hideTip(self) end)
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then return Recruit.Menu(self, self.recruit) end
        Recruit.picked = Recruit.picked ~= self.recruit.id and self.recruit.id or nil
        for _, o in ipairs(Recruit.rows) do DUI.Lfg.Rows.Pick(o, o.recruit.id == Recruit.picked) end
        Recruit.PaintDetail()
    end)
    return b
end

local function recruitRow(s, r)
    local b = s:Piece("recruit", makeRecruit, Recruit.ROW, 2)
    b.recruit = r
    local text = r.name
    if r.friend and r.friend.char then
        text = text .. "  " .. (r.online and DUI.Lfg.Rows.Named(r.friend.char, r.friend.class) or r.friend.char)
    end
    b.name:SetText(text)
    Style.InkText(b.name, r.online and "VALUE" or "OFF")
    local word, color = statusOf(r)
    b.sub:SetText(word)
    DUI.Palette.Paint(b.sub, "SetTextColor", color, 1)
    DUI.Palette.Paint(b.dot, "SetVertexColor", ns.Window.StatusColor(r.friend and r.friend.status or "off"), 1)
    for i, g in ipairs(b.gifts) do
        local a = (r.raf.activities or {})[i]
        g.activity = a
        g:SetShown(a ~= nil)
        if a then
            local state = stateOf(r, a)
            g.SetIcon(state == STATE.CLAIMED and "ui-check.png" or "ui-star.png")
            g.SetLit(state == STATE.READY)
            g:SetAlpha(state == STATE.READY and 1 or 0.55)
        end
    end
    b.spec = { id = "recruit:" .. tostring(r.id) }
    DUI.Lfg.Rows.Pick(b, r.id == Recruit.picked, true)
    Win.Parts.Light(b.hi, b:IsMouseOver() == true, true)
    Recruit.rows[#Recruit.rows + 1] = b
end

-- The page

local function claimWord(v)
    local n = v.numAffordableRewards or 0
    return n > 1 and string.format(RAF_CLAIM_MULTIPLE_REWARDS or L["Claim rewards (%d)"], n) or CLAIM_REWARD or L["Claim reward"]
end

local function claimButton(info, v, w)
    return { text = info.claimInProgress and (BLIZZARD_STORE_PROCESSING or L["Working..."]) or claimWord(v), off = info.claimInProgress == true,
        onClick = function() Recruit.Claim(w) end }
end

local function layRecruits(s, info)
    local v = info.versions[1]
    local w = v.nextReward
    local months = (v.numRecruits or 0) == 0 and (v.monthCount.lifetimeMonths or 0) == 0 and (RAF_FIRST_MONTH or L["Recruit a friend to earn your first reward."])
        or string.format(RAF_MONTHS_EARNED or L["%d months earned"], v.monthCount.lifetimeMonths)
    ns.Friends.Head(s, "raf:next", L["Next reward"], "", nil)
    if w then
        Recruit.nextRow = rewardRow(s, w, nextLine(w) .. "  ·  " .. months, w.canClaim and claimButton(info, v, w)
            or { text = RAF_VIEW_ALL_REWARDS or L["View all rewards"], onClick = function() Recruit.Show(1) end })
    end
    Recruit.list = Recruit.List(info)
    local most = Recruit.Limits().recruits
    ns.Friends.Head(s, "raf:recruits", RAF_RECRUITED_FRIENDS or L["Recruited friends"],
        most > 0 and string.format(L["%d / %d"], #Recruit.list, most) or tostring(#Recruit.list), nil)
    for _, r in ipairs(Recruit.list) do recruitRow(s, r) end
end

local function layRewards(s, info, v)
    ns.Friends.Head(s, "raf:rewards", Recruit.Word(Recruit.view), "", nil)
    local w = v.nextReward
    if w and w.canClaim then Recruit.nextRow = rewardRow(s, w, nextLine(w), claimButton(info, v, w)) end
    for _, x in ipairs(v.rewards or {}) do
        rewardRow(s, x, rewardMonths(x), nil, x.claimed and L["Claimed"] or x.canClaim and L["Ready@@reward"] or nil,
            x.claimed and Style.INK.OFF or Style.INK.GOOD)
    end
end

function Recruit.Word(i)
    if i == 0 then return L["Recruits"] end
    if i == 1 then return L["Rewards"] end
    local info = Recruit.Info()
    return info and #info.versions > 2 and string.format(L["Older rewards %d"], i - 1) or L["Older rewards"]
end

-- What a reward list is, on its chip's hover, in the game's words.
local function chipTip(i)
    local v = (Recruit.Info() or { versions = {} }).versions[i]
    if not v then return nil end
    if i == 1 then return RAF_LATEST_REWARDS_HELP_TEXT end
    return RAF_LEGACY_REWARDS_HELP_TEXT and string.format(RAF_LEGACY_REWARDS_HELP_TEXT, v.numRecruits or 0, v.numAffordableRewards or 0)
end

local function layChips(page, info)
    local x = Recruit.EDGE
    local n = info and #info.versions or 0
    for i = 0, math.max(n, #page.chips) do
        local b = page.chips[i]
        if not b then
            b = W().Chip(page, "")
            b:SetScript("OnClick", function() Recruit.Show(i) end)
            b:HookScript("OnEnter", function(self) if chipTip(i) then W().Tooltip(self, Recruit.Word(i), chipTip(i)) end end)
            b:HookScript("OnLeave", function() W().HideTooltip() end)
            page.chips[i] = b
        end
        b:SetShown(info ~= nil and i <= n)
        b.text:SetText(Recruit.Word(i))
        b.FitWidth()
        b.SetOn(i == Recruit.view)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", page, "TOPLEFT", x, -Recruit.CHIPS_Y)
        x = x + b:GetWidth() + W().CHIP_GAP
    end
end

function Recruit.Show(i)
    Recruit.view = i
    Recruit.Render()
end

function Recruit.Render(keep)
    local page = Recruit.page
    if not (page and page:IsShown()) then return end
    local off = Data().FriendsOff()
    local info = not off and Recruit.Info() or nil
    if info and Recruit.view > #info.versions then Recruit.view = 0 end
    layChips(page, info)
    local s = page.stack
    local at = keep and s:Scrolled()
    s:Begin()
    Recruit.rows, Recruit.list, Recruit.nextRow = {}, {}, nil
    if info then
        if Recruit.view == 0 then layRecruits(s, info) else layRewards(s, info, info.versions[Recruit.view]) end
    end
    page.pieces = s:End()
    if at then s:ScrollTo(at) end
    page.note:SetShown(not info or (Recruit.view == 0 and #Recruit.list == 0))
    page.note:SetText(off and string.format(SOCIAL_TAB_UNAVAILABLE or L["%s is unavailable."], SOCIAL_UI_RECRUIT_A_FRIEND_TAB_NAME or L["Recruit"])
        or not info and L["Asking Battle.net..."] or RAF_NO_RECRUITS_DESC or L["No recruits yet."])
    page.add:SetShown(RAF() ~= nil and RAF().IsRecruitingEnabled() == true)
    page.add.SetOff(off)
    Recruit.PaintDetail()
end

function Recruit.Fit(page, p)
    local room = ns.Detail.SPAN * p
    page.add:ClearAllPoints()
    page.add:SetPoint("TOPRIGHT", page, "TOPRIGHT", -(Recruit.EDGE + room), -10)
    page.stack.scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -page.stack.side - room, ns.Detail.REST)
end

-- The link

local function trial()
    return (IsTrialAccount and IsTrialAccount() == true) or (IsVeteranTrialAccount and IsVeteranTrialAccount() == true)
end

-- The link's box: what recruiting is, whose realm and faction they start on, the link
-- selected to copy (addon code can't fill the clipboard), and how long it lasts.
function Recruit.AskLink()
    local info = Recruit.Info()
    if not info then return end
    local most = Recruit.Limits()
    local r = info.recruitmentInfo
    local full = most.recruits > 0 and #(info.recruits or {}) >= most.recruits
    local lines = { string.format(RAF_RECRUITMENT_DESC or L["Send this link to up to %d friends. You get a new one every %d days."], r and r.totalUses or most.uses, most.days) }
    local faction, realm = r and r.sourceFaction, r and r.sourceRealm
    if not r then faction, realm = select(2, UnitFactionGroup("player")), GetRealmName() end
    if faction and faction ~= "" then
        lines[#lines + 1] = ink("LABEL", string.format(RAF_RECRUITS_FACTION_AND_REALM or L["They start as %s on %s."], faction, realm or ""))
    end
    local usable = not full and not trial()
    if full then lines[#lines + 1] = ink("BAD", string.format(RAF_FULL_RECRUITS or L["You have %d of %d recruits."], most.recruits, most.recruits))
    elseif trial() then lines[#lines + 1] = ink("BAD", RAF_TRIAL_ACCOUNT_ERROR or L["Trial accounts can't recruit."])
    elseif r then
        local d = date("*t", r.expireTime)
        local left = (r.remainingUses or 0) > 0
        usable = left
        lines[#lines + 1] = string.format(left and (RAF_ACTIVE_LINK_EXPIRE_DATE or L["Works until %s."]) or RAF_EXPENDED_LINK_EXPIRE_DATE or L["Used up. A new link on %s."],
            FormatShortDate(d.day, d.month, d.year))
        lines[#lines + 1] = ink(left and "LABEL" or "BAD", string.format(RAF_LINK_REMAINING_USES or L["%d of %d uses."], r.totalUses - r.remainingUses, r.totalUses))
    else lines[#lines + 1] = ink("LABEL", string.format(RAF_NO_ACTIVE_LINK or L["No link yet. One lasts %d days."], most.days)) end
    local spec = { key = "raflink", title = RAF_RECRUITMENT or L["Recruit a friend"], text = table.concat(lines, "\n\n"), yes = CLOSE or L["Close"], no = false }
    if r and usable then
        spec.text = spec.text .. "\n\n" .. L["Press Ctrl+C to copy the link."]
        spec.input = { initial = r.recruitmentURL, locked = true }
    elseif usable then
        spec.yes, spec.no = RAF_GENERATE_LINK or L["Make a link"], CANCEL or L["Cancel"]
        -- The new link comes with RAF_INFO_UPDATED, which opens this again with it.
        spec.onYes = function() Recruit.waiting = took(RAF().GenerateRecruitmentLink()) or nil end
    end
    W().Ask(spec)
end

function Recruit.Build(page)
    Recruit.page = page
    Recruit.claimed = {}
    Recruit.rows, Recruit.list = {}, {}
    page.chips = {}
    page.add = W().IconButton(page, "ui-plus.png", function()
        return RAF_RECRUITMENT or L["Recruit a friend"], Data().FriendsOff() and (RECRUITING_FRIENDS_DISABLED or L["Recruiting is turned off."]) or nil
    end, function()
        RAF().RequestUpdatedRecruitmentInfo()
        Recruit.AskLink()
    end, W().INPUT_H)
    page.add:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Recruit.EDGE, -10)
    page.stack = Win.Parts.Stack(page, { top = Recruit.TOP, bottom = ns.Detail.REST })
    page.note = Style.Text(page, Style.SIZE.body, "CENTER")
    page.note:SetPoint("LEFT", page, "LEFT", 40, -20)
    page.note:SetPoint("RIGHT", page, "RIGHT", -40, -20)
    Style.InkText(page.note, "LABEL")
    page.note:Hide()
    page.detail = ns.Detail.New(page, { refill = function() Recruit.Render(true) end,
        side = function(open) ns.Window.SetSide("recruit", open) end, fit = function(p) Recruit.Fit(page, p) end })
    for _, e in ipairs({ "RAF_SYSTEM_INFO_UPDATED", "RAF_RECRUITING_ENABLED_STATUS", "BN_FRIEND_INFO_CHANGED", "GROUP_ROSTER_UPDATE",
        "ITEM_DATA_LOAD_RESULT", "QUEST_DATA_LOAD_RESULT", "BN_DISCONNECTED", "BN_CONNECTED", "SPELL_UPDATE_COOLDOWN" }) do
        DUI.RegisterEvent(e, function()
            if page:IsVisible() then ns.Window.Refresh("recruit") end
        end)
    end
    DUI.RegisterEvent("RAF_INFO_UPDATED", function(_, info)
        Recruit.claimed = {}
        ns.Window.Refresh("recruit")
        local asking = W().Asking()
        local link = type(info) == "table" and info.recruitmentInfo
        if (Recruit.waiting and link) or (asking and asking.key == "raflink") then
            Recruit.waiting = nil
            Recruit.AskLink()
        end
    end)
    DUI.RegisterEvent("RAF_REWARD_CLAIM_FAILED", function() ns.Window.Refresh("recruit") end)
end

function Recruit.Fill() Recruit.Render() end

function Recruit.Pieces(page)
    local out = { page.chips[0], page.add }
    for i, p in ipairs(page.pieces or {}) do
        if i > 12 then break end
        out[#out + 1] = p
    end
    return out
end
