-- A guild member's card, beside the roster: name, level, race and class, zone,
-- rank, last online, the public and officer notes, and Whisper, Invite and Remove.
--
-- The client refuses note edits from any addon (C_GuildInfo.SetNote is
-- restricted), so a note you may change is a box that hands over to the game's
-- own guild window, where the player edits it. Rank and removal go through
-- C_GuildInfo.Promote, Demote and Uninvite, which take a name and carry no
-- restriction: a rank two steps away is reached one step per server answer.

local _, DUI = ...
local ns = DUI.Guild
local Style = DUI.Style
local L = DUI.L

local Card = {}
ns.Card = Card

Card.PAD, Card.TOP, Card.BOTTOM = 16, 14, 12
Card.GAP = 8
Card.NAME, Card.SUB = 18, 14
Card.KEY_W = 78          -- the labels' column
Card.ROW = 22            -- a label and its value (the rank menu fits it)
Card.LABEL = 16
Card.NOTE = 30
Card.BUTTON, Card.BUTTON_GAP = 24, 6
Card.DOT = 7
Card.WAIT = 5            -- seconds a rank step may go unanswered before the walk stops

local function W() return DUI.Widgets end
local function call(t, name, ...)
    local fn = type(t) == "table" and t[name]
    if type(fn) == "function" then return fn(...) end
end
local function social() return DUI.Social and DUI.Social.Data end

local function text(parent, size, role, justify)
    local fs = Style.Text(parent, size, justify or "LEFT")
    Style.InkText(fs, role)
    fs:SetWordWrap(false)
    return fs
end

-- The rank you hold (lower is higher), from the last plain read.
local function myRank()
    for _, r in ipairs(ns.Data.Members()) do if r.isSelf then return r.rankOrder end end
end

-- ---------------------------------------------------------------------
-- Rank
-- ---------------------------------------------------------------------

-- The game's rule (CommunitiesGuildMemberDetailMixin): an officer may move a
-- member between the rank under their own and the lowest.
function Card.RankRange(r)
    local rights, mine = ns.Data.Rights(), myRank()
    local max = call(_G, "GuildControlGetNumRanks")
    local at = r and r.rankOrder
    if not (at and mine and type(max) == "number") then return nil end
    local canPromote = rights.promote and at > mine + 1
    local canDemote = rights.demote and at < max and at > mine
    if not (canPromote or canDemote) then return nil end
    return rights.promote and mine + 1 or at, rights.demote and max or at
end

function Card.RankMenu(owner, r)
    local high, low = Card.RankRange(r)
    if not high then return end
    local keys, values, hints = {}, {}, {}
    for i = high, low do
        keys[#keys + 1] = i
        values[i] = call(_G, "GuildControlGetRankName", i) or tostring(i)
        -- A rank that needs an authenticator can't be given (the game grays it out).
        if r.guid and call(C_GuildInfo, "IsGuildRankAssignmentAllowed", r.guid, i) == false then hints[i] = true end
    end
    W().OpenMenu(owner, keys, values, r.rankOrder, function(i) Card.SetRank(r, i) end, nil, { hints = hints })
end

-- One step toward the walk's rank.
local function step()
    local w = Card.walk
    if not w then return end
    w.at = GetTime()
    if w.target < w.last then C_GuildInfo.Promote(w.name) else C_GuildInfo.Demote(w.name) end
end

function Card.SetRank(r, target)
    if ns.Data.Locked() or not (r and r.name and r.rankOrder) or target == r.rankOrder then return end
    Card.walk = { id = r.id, name = r.name, target = target, last = r.rankOrder }
    step()
end

-- The server answered (or something else changed): the next step once the last
-- one landed; none once the rank is reached, or when a step went unanswered.
local function walkOn(r)
    local w = Card.walk
    if not w then return end
    if not r or r.id ~= w.id or ns.Data.Locked() then Card.walk = nil; return end
    if r.rankOrder == w.target then Card.walk = nil
    elseif r.rankOrder ~= w.last then w.last = r.rankOrder; step()
    elseif GetTime() - w.at > Card.WAIT then Card.walk = nil end
end

-- ---------------------------------------------------------------------
-- The card
-- ---------------------------------------------------------------------

-- A note: a box that hands over to the game's window when you may change it,
-- plain words when you may not.
local function noteBox(f)
    local h = CreateFrame("Button", nil, f)
    h:SetHeight(Card.NOTE)
    local box = W().Input(h, { height = Card.NOTE, hint = L["None"] })
    box:SetAllPoints(h)
    box:EnableMouse(false)   -- never typed in: the client won't save it
    box:SetTextInsets(8, 22, 0, 0)
    h.box = box
    h.go = W().Icon(box, "ui-swap.png", 10, Style.INK.LABEL)   -- on the box, or the box covers it
    h.go:SetPoint("RIGHT", h, "RIGHT", -7, 0)
    h.words = text(h, Style.SIZE.body, "TEXT")
    h.words:SetPoint("TOPLEFT", h, "TOPLEFT", 0, -2)
    h.words:SetPoint("RIGHT", h, "RIGHT", 0, 0)
    h:SetScript("OnEnter", function(self)
        if not self.edit then return end
        box.Ease(box)
        W().Tooltip(self, L["Opens the game's own guild window, where notes are edited."])
    end)
    h:SetScript("OnLeave", function(self)
        box.Ease(box)
        W().HideTooltip()
    end)
    function h.Set(value, edit)
        h.value, h.edit = value or "", edit and true or nil
        box:SetShown(edit == true)
        h.go:SetShown(edit == true)
        h.words:SetShown(not edit)
        if edit then
            box:SetText(h.value)
            box:SetCursorPosition(0)
        else
            h.words:SetText(h.value ~= "" and h.value or L["None"])
            Style.InkText(h.words, h.value ~= "" and "LABEL" or "OFF")
        end
        local lend = edit and ns.Clubs.LendOn(ns.Data.ClubId()) or nil
        ns.Window.Handing(h, lend)
    end
    function h.Value() return h.value end
    return h
end

local function line(f, y, key)
    local k = text(f, Style.SIZE.small, "LABEL")
    k:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD, y - 4)
    k:SetWidth(Card.KEY_W - 4)
    k:SetText(key)
    local v = text(f, Style.SIZE.body, "VALUE")
    v:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD + Card.KEY_W, y - 4)
    v:SetPoint("RIGHT", f, "RIGHT", -Card.PAD, 0)
    return k, v
end

function Card.Build(page)
    if Card.frame then return Card.frame end
    local Win = DUI.Win
    local f = CreateFrame("Frame", nil, page)
    Card.frame = f
    f:SetWidth(ns.Window.SIDE)
    f:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, 0)
    f:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    f:SetAlpha(0)
    f:Hide()
    f.rule = Win.Parts.Rule(f, true)
    f.rule:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -Card.TOP)
    f.rule:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, Card.BOTTOM)

    local y = -Card.TOP
    f.name = text(f, Style.SIZE.head, "VALUE")
    f.name:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD, y)
    f.name:SetPoint("RIGHT", f, "RIGHT", -Card.PAD, 0)
    y = y - Card.NAME
    f.sub = text(f, Style.SIZE.small, "LABEL")
    f.sub:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD, y)
    f.sub:SetPoint("RIGHT", f, "RIGHT", -Card.PAD, 0)
    y = y - Card.SUB - Card.GAP

    local _
    _, f.zone = line(f, y, ZONE or L["Zone"])
    f.dot = f:CreateTexture(nil, "ARTWORK")
    f.dot:SetTexture(DUI.MEDIA .. "shape-circle.png")
    f.dot:SetSize(Card.DOT, Card.DOT)
    f.dot:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD + Card.KEY_W, y - 8)
    f.zone:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD + Card.KEY_W + Card.DOT + 6, y - 4)
    y = y - Card.ROW
    f.rankKey, f.rank = line(f, y, RANK or L["Rank"])
    f.rankMenu = W().MenuButton(f, "", Card.ROW)
    f.rankMenu:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD + Card.KEY_W - 2, y + 1)
    f.rankMenu:SetScript("OnClick", function(b) Card.RankMenu(b, Card.r) end)
    y = y - Card.ROW
    _, f.online = line(f, y, L["Last online"])
    y = y - Card.ROW - 2

    f.split = Win.Parts.Rule(f)
    f.split:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD, y)
    f.split:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Card.PAD, y)
    y = y - Card.GAP

    f.noteLabel = text(f, Style.SIZE.small, "LABEL")
    f.noteLabel:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD, y)
    f.noteLabel:SetText(L["Public note"])
    f.noteHint = text(f, Style.SIZE.tiny, "OFF", "RIGHT")
    f.noteHint:SetPoint("TOPRIGHT", f, "TOPRIGHT", -Card.PAD, y - 1)
    f.noteHint:SetText(L["opens the game's window"])
    y = y - Card.LABEL
    f.note = noteBox(f)
    f.note:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD, y)
    f.note:SetPoint("RIGHT", f, "RIGHT", -Card.PAD, 0)
    y = y - Card.NOTE - Card.GAP
    f.officerLabel = text(f, Style.SIZE.small, "LABEL")
    f.officerLabel:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD, y)
    f.officerLabel:SetText(L["Officer note"])
    y = y - Card.LABEL
    f.officer = noteBox(f)
    f.officer:SetPoint("TOPLEFT", f, "TOPLEFT", Card.PAD, y)
    f.officer:SetPoint("RIGHT", f, "RIGHT", -Card.PAD, 0)

    -- Buttons along the bottom: Whisper and Invite side by side, Remove under them.
    local half = (ns.Window.SIDE - 2 * Card.PAD - Card.BUTTON_GAP) / 2
    f.remove = W().Button(f, "", Card.BUTTON)
    f.remove:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", Card.PAD, Card.BOTTOM)
    f.remove:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -Card.PAD, Card.BOTTOM)
    Win.Parts.Tone(f.remove, "no")
    W().Confirm(f.remove, L["Remove from guild"], function() return Card.Remove() end)
    f.whisper = W().Button(f, WHISPER or L["Whisper"], Card.BUTTON)
    f.whisper:SetWidth(half)
    f.whisper:SetPoint("BOTTOMLEFT", f.remove, "TOPLEFT", 0, Card.BUTTON_GAP)
    f.whisper:SetScript("OnClick", function()
        local S = social()
        if S and Card.r and Card.r.name then S.Whisper(Card.r.name) end
    end)
    f.invite = W().Button(f, "", Card.BUTTON)
    f.invite:SetWidth(half)
    f.invite:SetPoint("BOTTOMRIGHT", f.remove, "TOPRIGHT", 0, Card.BUTTON_GAP)
    f.invite:SetScript("OnClick", function() if Card.r then ns.Menus.InviteMember(Card.r) end end)
    return f
end

-- Whisper and invite reach someone in the game itself: not offline, not on the
-- phone app, not chatting from outside the game, never yourself.
function Card.Reachable(r) return ns.Menus.Reachable(r) and not r.remote end

-- Remove: they must rank below you, and you must have the right.
function Card.CanRemove(r)
    local mine = myRank()
    return ns.Data.Rights().remove and r ~= nil and not r.isSelf and r.rankOrder ~= nil and mine ~= nil and r.rankOrder > mine
end

function Card.Remove()
    local r = Card.r
    if not (r and r.name and Card.CanRemove(r)) or ns.Data.Locked() then return end
    C_GuildInfo.Uninvite(r.name)
    ns.Roster.Pick(r)   -- the same member again: the card closes
    return true
end

function Card.Fill(r)
    local f = Card.frame
    if not (f and r) then return end
    local rights = ns.Data.Rights()
    f.name:SetText(r.name or "")
    f.name:SetTextColor(Style.ClassTextColor(r.class))
    local level = r.level or 0
    if r.race and r.className then f.sub:SetText(string.format(L["Level %d %s %s"], level, r.race, r.className))
    elseif r.className then f.sub:SetText(string.format(L["Level %d %s"], level, r.className))
    else f.sub:SetText(string.format(L["Level %d"], level)) end
    f.zone:SetText(r.online and (r.presence == "mobile" and ns.Roster.Where(r) or r.zone) or "")
    f.dot:SetVertexColor(unpack(ns.Roster.DotColor(r)))
    f.dot:SetShown(r.online == true)
    f.zone:SetPoint("TOPLEFT", f.dot, "TOPRIGHT", r.online and 6 or -Card.DOT, 4)
    f.online:SetText(r.online and (GUILD_ONLINE_LABEL or L["Online"]) or ns.Roster.Ago(r))
    Style.InkText(f.online, r.online and "GOOD" or "VALUE")
    local menu = Card.RankRange(r) ~= nil
    f.rankMenu:SetShown(menu)
    f.rank:SetShown(not menu)
    f.rank:SetText(r.rank or "")
    if menu then f.rankMenu.SetLabel(r.rank or "") end
    local editNote = r.isSelf or rights.editNote
    f.note.Set(r.note, editNote)
    f.noteHint:SetShown(editNote == true)
    local seeOfficer = rights.viewOfficer == true
    f.officerLabel:SetShown(seeOfficer)
    f.officer:SetShown(seeOfficer)
    if seeOfficer then f.officer.Set(r.officerNote, rights.editOfficer) else ns.Window.Handing(f.officer, nil) end
    local reach = Card.Reachable(r)
    f.whisper.SetOff(not reach)
    local kind = ns.Menus.InviteKind(r)
    local word = kind == "SUGGEST_INVITE" and SUGGEST_INVITE or kind == "REQUEST_INVITE" and REQUEST_INVITE or PARTY_INVITE
    f.invite.text:SetText(word or L["Invite"])
    f.invite.SetOff(not reach)
    f.remove.SetOff(not Card.CanRemove(r))
end

-- r nil closes the card.
function Card.Show(r)
    local f = Card.frame
    if not f then return end
    local M = DUI.Motion
    if not r then
        Card.r, Card.walk = nil, nil
        if f.remove.Disarm then f.remove.Disarm() end
        ns.Window.Handing(f.note, nil)
        ns.Window.Handing(f.officer, nil)
        if not f:IsShown() then return end
        local function done() if not Card.r then f:Hide() end end
        if M then M.Tween(f, f:GetAlpha(), 0, M.FAST, function(a) f:SetAlpha(a) end, done) else f:SetAlpha(0); done() end
        return
    end
    if Card.r and Card.r.id ~= r.id then
        Card.walk = nil
        if f.remove.Disarm then f.remove.Disarm() end
    end
    Card.r = r
    Card.Fill(r)
    f:Show()
    if M then M.Tween(f, f:GetAlpha(), 1, M.NORMAL, function(a) f:SetAlpha(a) end) else f:SetAlpha(1) end
end

-- A roster update: the card follows the member, or closes when they're gone
-- (removed, or you left the guild).
function Card.Refresh()
    if not Card.r then return end
    local r = ns.Roster.Picked()
    if not r then return ns.Roster.Clear() end
    Card.r = r
    walkOn(r)
    Card.Fill(r)
end
