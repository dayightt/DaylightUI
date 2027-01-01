-- Social window, Quick Join page (retail): groups with friends, guild or community
-- members in them that are queued or listed. Rows are the Requests page's: who is in the
-- group, what it is queued for, and Join on the line.
--
-- As in the game's list (QuickJoin.lua), nothing moves under the mouse while the page is
-- open: a new group goes last, and a group, member or queue that is gone stays in its
-- place, grayed, until the page opens again.
--
-- A premade group is signed up for with Daylight UI's own role question. The game's sign
-- up box opens through its shared pop-up code, which addon code must never run.

local _, DUI = ...
DUI.Social = DUI.Social or {}
local ns = DUI.Social
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local QuickJoin = {}
ns.QuickJoin = QuickJoin

QuickJoin.TOP = 12
QuickJoin.ROW = 44        -- one line of names over one of queues, as a request
QuickJoin.BUTTON = 22
QuickJoin.PAD, QuickJoin.LINE = 8, 3
QuickJoin.QUEUES = 6      -- the most a row lists, the last then "+3"
QuickJoin.ROLES = { "TANK", "HEALER", "DAMAGER" }
QuickJoin.ROLE_BUTTON, QuickJoin.ROLE_ICON = 24, 16

QuickJoin.list = {}       -- the groups on the page, in order

local function W() return DUI.Widgets end
local function SQ() return type(C_SocialQueue) == "table" and C_SocialQueue or nil end
local function plain(v) if not issecretvalue(v) then return v end end
local function ink(role, text) return Win.Parts.Hex(Style.INK[role]) .. text .. "|r" end

-- How many groups there are now, for the tab.
function QuickJoin.Count()
    local Q = SQ()
    local all = Q and Q.GetAllGroups()
    return type(all) == "table" and #all or 0
end

-- The groups

-- New data laid into the old order: what is still there keeps its place, what is gone is
-- marked, and something new takes a gone one's place before going last.
local function refill(old, new, key)
    local byKey, order = {}, {}
    for _, v in ipairs(new) do byKey[v[key]] = v; order[#order + 1] = v[key] end
    local holes = {}
    for i, v in ipairs(old) do
        local now = byKey[v[key]]
        if now then
            now.name = v.name
            old[i], byKey[v[key]] = now, nil
        else
            v.gone = true
            holes[#holes + 1] = i
        end
    end
    for _, k in ipairs(order) do
        local v = byKey[k]
        if v then
            local at = table.remove(holes, 1) or #old + 1
            old[at], byKey[k] = v, nil
        end
    end
end

local function queueName(q)
    local ok, name = DUI.SafeReturn(SocialQueueUtil_GetQueueName, q.queueData)
    name = ok and plain(name) or nil
    if type(name) ~= "string" or name == "" then return nil end
    return (name:gsub("%s*\n%s*", ", "))
end

local function update(g)
    local Q = SQ()
    refill(g.members, Q.GetGroupMembers(g.guid) or {}, "guid")
    refill(g.queues, Q.GetGroupQueues(g.guid) or {}, "clientID")
    -- The name of a queue is kept: the game forgets a group that is gone.
    for _, q in ipairs(g.queues) do
        if not q.gone then q.name = queueName(q) or q.name end
    end
    local canJoin, queues = Q.GetGroupInfo(g.guid)
    g.canJoin = canJoin == true and (queues or 0) > 0
    g.knowsLeader = SocialQueueUtil_HasRelationshipWithLeader(g.guid) == true
end

local function group(guid)
    for _, g in ipairs(QuickJoin.list) do if g.guid == guid then return g end end
end

local function add(guid)
    local g = { guid = guid, members = {}, queues = {} }
    QuickJoin.list[#QuickJoin.list + 1] = g
    update(g)
    SocialQueueUtil_SortGroupMembers(g.members)
    return g
end

-- Read again from the start, as the page opens.
function QuickJoin.Read()
    QuickJoin.list = {}
    local Q = SQ()
    if not Q then return end
    for _, guid in ipairs(Q.GetAllGroups() or {}) do add(guid) end
end

-- One group changed.
function QuickJoin.Changed(guid)
    local g = group(guid)
    if g then return update(g) end
    local canJoin, queues = SQ().GetGroupInfo(guid)
    if canJoin and (queues or 0) > 0 then add(guid) end
end

-- The premade listing a group can be joined through, if any.
function QuickJoin.Premade(g)
    for _, q in ipairs(g.queues) do
        if not q.gone and q.queueData and q.queueData.queueType == "lfglist" then return q end
    end
end

-- Words

-- A member's name in their class color, or grayed.
local function memberName(m, off)
    local name, _, _, link = SocialQueueUtil_GetRelationshipInfo(m.guid, nil, m.clubId)
    name = name or UNKNOWNOBJECT
    m.link = link or m.link
    if off then return ink("OFF", name) end
    local _, token = GetPlayerInfoByGUID(m.guid)
    token = plain(token)
    return Win.Parts.Hex({ Style.ClassTextColor(token) }) .. name .. "|r"
end

function QuickJoin.Names(g)
    local out = {}
    for i, m in ipairs(g.members) do out[i] = memberName(m, m.gone or not g.canJoin) end
    return table.concat(out, ", ")
end

function QuickJoin.Queues(g)
    local out = {}
    for i, q in ipairs(g.queues) do
        if i == QuickJoin.QUEUES and i < #g.queues then
            out[i] = ink(g.canJoin and "LABEL" or "OFF", "+" .. (#g.queues - i + 1))
            break
        end
        local name = q.name or UNKNOWNOBJECT
        if q.queueData and q.queueData.queueType == "lfglist" then name = string.format(LFG_LIST_IN_QUOTES or "\"%s\"", name) end
        out[i] = ink((q.gone or not g.canJoin) and "OFF" or "LABEL", name)
    end
    return table.concat(out, ", ")
end

local function rolesText(tank, healer, damage)
    return (tank and W().RoleText("TANK") or "") .. (healer and W().RoleText("HEALER") or "") .. (damage and W().RoleText("DAMAGER") or "")
end

-- The game's hover (SocialQueueUtil_SetTooltip): the queues, the open roles, and
-- whether you're let in without a question. A premade shows its whole listing.
function QuickJoin.Tip(owner, g)
    local tip = GameTooltip
    local first = g and g.queues[1]
    if not (tip and first) then return end
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    local T = DUI.Tips
    T.Clear()
    local premade = first.queueData.queueType == "lfglist"
    local open, auto = g.canJoin, false
    local tank, healer, damage
    if premade then
        tank, healer, damage = first.needTank, first.needHealer, first.needDamage
        open = open and C_LFGList.HasSearchResultInfo(first.queueData.lfgListID) == true
        if open then
            auto = first.isAutoAccept
            LFGListUtil_SetSearchEntryTooltip(tip, first.queueData.lfgListID, LFG_LIST_UTIL_SUPPRESS_AUTO_ACCEPT_LINE)
            T.Gap()
        else
            T.Title(QuickJoin.Names(g))
        end
    else
        T.Title(QuickJoin.Names(g))
        T.Text(SOCIAL_QUEUE_QUEUED_FOR or L["Queued for:"], Style.INK.LABEL)
        for _, q in ipairs(g.queues) do
            T.Text("- " .. (q.name or UNKNOWNOBJECT), (q.gone or not g.canJoin) and Style.INK.OFF or Style.INK.TEXT)
            if not q.gone then
                auto = auto or (q.isAutoAccept and g.knowsLeader)
                tank, healer, damage = tank or q.needTank, healer or q.needHealer, damage or q.needDamage
            end
        end
    end
    if not open then
        T.Text(LFG_LIST_ENTRY_DELISTED or L["This group is no longer listed."], Style.INK.BAD)
    else
        if not premade then T.Gap() end
        local icons = rolesText(tank, healer, damage)
        if icons ~= "" then T.Line(QUICK_JOIN_TOOLTIP_AVAILABLE_ROLES or L["Open roles"], icons)
        else T.Text(QUICK_JOIN_TOOLTIP_NO_AVAILABLE_ROLES or L["No open roles."], Style.INK.LABEL) end
        if auto then T.Text(QUICK_JOIN_IS_AUTO_ACCEPT_TOOLTIP or L["You will join this group right away."], Style.INK.GOOD) end
    end
    T.Flush(tip)
    tip:Show()
end

-- On a friend's hover: the group they're queued with, its open roles and who else is in it.
QuickJoin.ALSO = 5
function QuickJoin.AddTo(T, guid, friend)
    local g = { guid = guid, members = {}, queues = {} }
    update(g)
    T.Gap()
    T.Text(SOCIAL_QUEUE_QUEUED_FOR or L["Queued for:"], Style.INK.LABEL)
    local tank, healer, damage
    for _, q in ipairs(g.queues) do
        T.Text("- " .. (q.name or UNKNOWNOBJECT), Style.INK.TEXT)
        tank, healer, damage = tank or q.needTank, healer or q.needHealer, damage or q.needDamage
    end
    local icons = rolesText(tank, healer, damage)
    if icons ~= "" then T.Line(QUICK_JOIN_TOOLTIP_AVAILABLE_ROLES or L["Open roles"], icons) end
    local names, more = {}, 0
    for _, m in ipairs(g.members) do
        if m.guid ~= friend then
            if #names < QuickJoin.ALSO then names[#names + 1] = memberName(m) else more = more + 1 end
        end
    end
    if #names > 0 then
        T.Text(SOCIAL_QUEUE_ALSO_IN_GROUP or L["Also in the group:"], Style.INK.LABEL)
        T.Text(table.concat(names, ", "))
        if more > 0 then T.Text(string.format(SOCIAL_QUEUE_AND_MORE or L["and %d more"], more), Style.INK.LABEL) end
    end
end

-- Right-click: whisper anyone in the group.
function QuickJoin.Menu(owner, g)
    local keys, values, whisper = {}, {}, {}
    for i, m in ipairs(g.members) do
        local name, _, relationship = SocialQueueUtil_GetRelationshipInfo(m.guid, nil, m.clubId)
        local info = relationship == "bnfriend" and C_BattleNet.GetAccountInfoByGUID(m.guid) or nil
        if name and name ~= UNKNOWNOBJECT then
            local key = "m" .. i
            keys[#keys + 1] = key
            values[key] = string.format(L["Whisper %s"], name)
            whisper[key] = info and { bn = info.bnetAccountID, name = info.accountName } or { name = name }
        end
    end
    if #keys == 0 then return end
    W().OpenMenu(owner, keys, values, nil, function(k) DUI.Pad.Whisper(whisper[k]) end, nil, { atCursor = true, whisper = whisper })
end

-- Joining

-- Roles you may pick for this group: your class's, and off where it needs none.
local function roleChoice(g)
    local canTank, canHeal, canHurt = C_LFGList.GetAvailableRoles()
    local tank, healer, damage = true, true, true
    if not QuickJoin.Premade(g) then _, _, tank, healer, damage = SQ().GetGroupInfo(g.guid) end
    local _, wasTank, wasHealer, wasDamage = GetLFGRoles()
    local out = { can = { TANK = canTank == true, HEALER = canHeal == true, DAMAGER = canHurt == true },
        need = { TANK = tank == true, HEALER = healer == true, DAMAGER = damage == true },
        on = { TANK = wasTank == true, HEALER = wasHealer == true, DAMAGER = wasDamage == true } }
    local only, picked
    for _, r in ipairs(QuickJoin.ROLES) do
        out.on[r] = out.on[r] and out.can[r] and out.need[r]
        picked = picked or out.on[r]
        if out.can[r] and out.need[r] then only = only or r end
    end
    if only and not picked then out.on[only] = true end
    return out
end

local function roleWord(role)
    return role == "TANK" and (TANK or L["Tank"]) or role == "HEALER" and (HEALER or L["Healer"]) or DAMAGER or L["Damage@@role"]
end

-- The role buttons under the question, in the Listing page's look. The last picked one
-- can't be let go: there's no joining as nothing.
local function paintRoles(holder, pick)
    if not holder.duiRoles then
        holder.duiRoles = {}
        for i, role in ipairs(QuickJoin.ROLES) do
            local b = W().Button(holder, roleWord(role), QuickJoin.ROLE_BUTTON)
            b.icon = W().Role(b, QuickJoin.ROLE_ICON)
            b.icon:SetPoint("LEFT", b, "LEFT", W().CHIP_PAD, 0)
            b.text:ClearAllPoints()
            b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
            b:SetMotionScriptsWhileDisabled(true)
            b:HookScript("OnEnter", function(self)
                if self.off then W().Tooltip(self, roleWord(role), QUICK_JOIN_ROLE_NOT_NEEDED or L["This group doesn't need that role."]) end
            end)
            b:HookScript("OnLeave", function() W().HideTooltip() end)
            holder.duiRoles[i] = b
        end
    end
    local left
    for i, role in ipairs(QuickJoin.ROLES) do
        local b = holder.duiRoles[i]
        b:SetShown(pick.can[role])
        if pick.can[role] then
            b.icon.Set(role, not pick.need[role])
            b.FitWidth(0)
            b:SetWidth(b:GetWidth() + QuickJoin.ROLE_ICON + 6 - 10)
            b:ClearAllPoints()
            if left then b:SetPoint("LEFT", left, "RIGHT", 6, 0) else b:SetPoint("LEFT", holder, "LEFT", 0, 0) end
            b.SetOff(not pick.need[role])
            b.SetActive(pick.on[role])
            b:SetScript("OnClick", function()
                local others
                for _, r in ipairs(QuickJoin.ROLES) do others = others or (r ~= role and pick.on[r]) end
                if pick.on[role] and not others then return end
                pick.on[role] = not pick.on[role]
                b.SetActive(pick.on[role])
            end)
            left = b
        end
    end
    -- The box is shared: anything another question draws there is its own.
    holder.duiRolesShown = true
end

local function hideRoles(holder)
    for _, b in ipairs(holder.duiRoles or {}) do b:Hide() end
end

function QuickJoin.CanJoin(g)
    return g ~= nil and g.canJoin and not IsInGroup(LE_PARTY_CATEGORY_HOME)
end

function QuickJoin.JoinWord(g)
    local first = g.queues[1]
    if first and first.queueData.queueType == "lfglist" then return SIGN_UP or L["Sign Up"] end
    return JOIN or L["Join"]
end

function QuickJoin.Join(g)
    if not QuickJoin.CanJoin(g) then return end
    -- The group finder's card has the note to the leader and all there is to know.
    local premade, Finder = QuickJoin.Premade(g), DUI.Lfg and DUI.Lfg.Retail
    if premade and Finder and Finder.ShowGroup(premade.queueData.lfgListID) then return end
    local pick = roleChoice(g)
    local text = string.format(L["Join %s as:"], QuickJoin.Names(g))
    if not premade and WillAcceptInviteRemoveQueues() then
        text = text .. "\n" .. ink("WARN", ACCEPTING_INVITE_WILL_REMOVE_QUEUE or L["Joining takes you out of the queues you are in."])
    end
    W().Ask({ key = "quickjoin", title = QUICK_JOIN or L["Quick Join"], text = text, yes = QuickJoin.JoinWord(g), no = CANCEL or L["Cancel"],
        preview = { height = QuickJoin.ROLE_BUTTON, show = function(h) paintRoles(h, pick) end, hide = hideRoles },
        onYes = function() QuickJoin.Send(g, pick.on) end })
end

-- Runs in the click on the question's button.
function QuickJoin.Send(g, on)
    local premade = QuickJoin.Premade(g)
    if premade then
        SetLFGRoles((GetLFGRoles()), on.TANK == true, on.HEALER == true, on.DAMAGER == true)
        C_LFGList.ApplyToGroup(premade.queueData.lfgListID, on.TANK == true, on.HEALER == true, on.DAMAGER == true)
        return
    end
    if not SQ().RequestToJoin(g.guid, on.TANK == true, on.HEALER == true, on.DAMAGER == true) and UIErrorsFrame then
        UIErrorsFrame:AddMessage(QUICK_JOIN_FAILED or L["That group can't be joined."], 1, 0.1, 0.1)
    end
end

-- The page

local function makeRow(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.hi = b:CreateTexture(nil, "BACKGROUND")
    b.hi:SetTexture(Win.Parts.WHITE)
    DUI.Palette.Paint(b.hi, "SetVertexColor", Win.Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.join = W().Button(b, JOIN or L["Join"], QuickJoin.BUTTON)
    b.join:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.join:SetMotionScriptsWhileDisabled(true)
    b.join:HookScript("OnEnter", function(self)
        Win.Parts.Light(b.hi, true)
        if self.off and b.group and b.group.canJoin then
            W().Tooltip(self, self.text:GetText(), QUICK_JOIN_ALREADY_IN_PARTY or L["You are already in a group."])
        end
    end)
    b.join:HookScript("OnLeave", function() Win.Parts.Light(b.hi, b:IsMouseOver() == true); W().HideTooltip() end)
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -QuickJoin.PAD)
    b.name:SetPoint("RIGHT", b.join, "LEFT", -10, 0)
    b.name:SetWordWrap(true)
    Style.InkText(b.name, "VALUE")
    b.sub = Style.Text(b, Style.SIZE.small, "LEFT")
    b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -QuickJoin.LINE)
    b.sub:SetPoint("RIGHT", b.join, "LEFT", -10, 0)
    b.sub:SetWordWrap(true)
    Style.InkText(b.sub, "LABEL")
    b:SetScript("OnEnter", function(self)
        Win.Parts.Light(self.hi, true)
        if self.group then QuickJoin.Tip(self, self.group) end
    end)
    b:SetScript("OnLeave", function(self)
        Win.Parts.Light(self.hi, false)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" and self.group then QuickJoin.Menu(self, self.group) end
    end)
    return b
end

-- Every name and queue is there to read, so a long row grows by whole lines.
local function height(b)
    local h = 2 * QuickJoin.PAD + QuickJoin.LINE
    for _, fs in ipairs({ b.name, b.sub }) do
        local t = fs:GetStringHeight()
        h = h + (type(t) == "number" and not issecretvalue(t) and math.ceil(t) or 14)
    end
    return math.max(QuickJoin.ROW, h)
end

function QuickJoin.Render(keep)
    local page = QuickJoin.page
    if not (page and page:IsShown()) then return end
    local s = page.stack
    local at = keep and s:Scrolled()
    s:Begin()
    for _, g in ipairs(QuickJoin.list) do
        local b = s:Piece("group", makeRow, QuickJoin.ROW, 2)
        b.group = g
        b.join.text:SetText(QuickJoin.JoinWord(g))
        b.join.FitWidth(64)
        b.join.SetOff(not QuickJoin.CanJoin(g))
        b.join:SetScript("OnClick", function() QuickJoin.Join(g) end)
        b.name:SetText(QuickJoin.Names(g))
        b.sub:SetText(QuickJoin.Queues(g))
        s:Grow(b, height(b))
        Win.Parts.Light(b.hi, b:IsMouseOver() == true, true)
        if GameTooltip and GameTooltip:IsOwned(b) then QuickJoin.Tip(b, g) end
    end
    page.pieces = s:End()
    if at then s:ScrollTo(at) end
    page.note:SetShown(#QuickJoin.list == 0)
end

function QuickJoin.Build(page)
    QuickJoin.page = page
    page.stack = Win.Parts.Stack(page, { top = QuickJoin.TOP, bottom = 12 })
    page.note = Style.Text(page, Style.SIZE.body, "CENTER")
    page.note:SetPoint("LEFT", page, "LEFT", 40, 0)
    page.note:SetPoint("RIGHT", page, "RIGHT", -40, 0)
    page.note:SetText(L["No groups yet. Friends and guildmates in a queue show here."])
    Style.InkText(page.note, "LABEL")
    page.note:Hide()
end

-- The game points this tab out the first time there's a choice of groups. Here it
-- lights up once, and opening it counts as seen.
local function seen() return GetCVarBitfield("closedInfoFrames", LE_FRAME_TUTORIAL_FRIENDS_LIST_QUICK_JOIN) == true end
function QuickJoin.PointOut(tab, n)
    if QuickJoin.pointed or not tab or n < 2 or seen() then return end
    QuickJoin.pointed = true
    tab.Glow()
end

function QuickJoin.Clicked()
    if not seen() then SetCVarBitfield("closedInfoFrames", LE_FRAME_TUTORIAL_FRIENDS_LIST_QUICK_JOIN, true) end
end

function QuickJoin.Fill()
    QuickJoin.Read()
    QuickJoin.Render()
end

function QuickJoin.Pieces(page)
    local out = {}
    for i, p in ipairs(page.pieces or {}) do
        if i > 12 then break end
        out[i] = p
    end
    return out
end

-- Asked for by the window as it's built. Closed, only the next opening reads the list.
function QuickJoin.Listen()
    local function open() return QuickJoin.page ~= nil and QuickJoin.page:IsVisible() end
    DUI.RegisterEvent("SOCIAL_QUEUE_UPDATE", function(_, guid)
        if open() and guid then QuickJoin.Changed(guid) end
        ns.Window.Refresh("quickjoin")
    end)
    -- A premade listing changed: the group that carries it (clientID is the listing's id).
    DUI.RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED", function(_, id)
        if not open() then return end
        for _, g in ipairs(QuickJoin.list) do
            local q = QuickJoin.Premade(g)
            if q and q.queueData.lfgListID == id then update(g); ns.Window.Refresh("quickjoin") end
        end
    end)
    DUI.RegisterEvent("PVP_BRAWL_INFO_UPDATED", function()
        if not open() then return end
        for _, g in ipairs(QuickJoin.list) do update(g) end
        ns.Window.Refresh("quickjoin")
    end)
    -- A guild member's name can come later than their group.
    for _, e in ipairs({ "GROUP_JOINED", "GROUP_LEFT", "GUILD_ROSTER_UPDATE" }) do
        DUI.RegisterEvent(e, function() ns.Window.Refresh("quickjoin") end)
    end
end
