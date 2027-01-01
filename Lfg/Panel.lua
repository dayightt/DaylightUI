-- Find a group's filters, in a panel beside the list: the slot the group card uses, so
-- the window makes the same room for it. Picking a row puts the card in its place;
-- closing the card brings the panel back.
--
-- Three parts, top to bottom: the groups (roles they still need or have, classes
-- they have or not), the players listed alone (roles, level, class), then the rest
-- (playstyle, languages, saved sets, Role Check, text added to the whispers).
-- Every change narrows the list at once (Filters.Changed); a language pick lights
-- Refresh, since only the server can answer it.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Panel = {}
ns.Panel = Panel

Panel.PAD = 12          -- inside the panel, as the card's
Panel.ROW = 24          -- a row of controls (W.CHIP_HEIGHT)
Panel.GAP = 6           -- between rows
Panel.SQUARE = 24       -- a role square
Panel.SQUARE_GAP = 3
Panel.LABEL_GAP = 6     -- from a control to its label
Panel.BOX = 36          -- a level box
Panel.REST = 2          -- s between Role Checks (LFG Forever's)
Panel.FILL = { 1, 1, 1, 0.035 }   -- the card's

local function W() return DUI.Widgets end
local function Card() return DUI.Social.Detail end
local function F() return ns.Filters end

local WHITE = "Interface\\Buttons\\WHITE8X8"

local function label(parent, text)
    local fs = Style.Text(parent, Style.SIZE.small, "LEFT")
    fs:SetWordWrap(false)
    fs:SetText(text)
    Style.InkText(fs, "LABEL")
    return fs
end

local function textW(fs, fallback)
    local w = fs:GetStringWidth()
    return (type(w) == "number" and w > 0) and math.ceil(w) or fallback
end

local function roleWord(role) return ns.Listing.ROLE_WORD[role]() end

-- A role square: a button with the role's badge, lit while its filter is on.
local function square(parent, role, tip, onClick)
    local b = W().Button(parent, "", Panel.ROW)
    b:SetSize(Panel.SQUARE, Panel.ROW)
    b.icon = W().Role(b, W().ROLE)
    b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.icon.Set(role)
    b.role = role
    b:SetScript("OnClick", function() onClick(role) end)
    b:HookScript("OnEnter", function(self) W().Tooltip(self, roleWord(role), tip(role)) end)
    b:HookScript("OnLeave", function() W().HideTooltip() end)
    return b
end

-- A row of squares from x, then its label: returns the x after the label.
local function squares(holder, list, x, text)
    for _, b in ipairs(list) do
        b:ClearAllPoints()
        b:SetPoint("LEFT", holder, "LEFT", x, 0)
        x = x + Panel.SQUARE + Panel.SQUARE_GAP
    end
    x = x - Panel.SQUARE_GAP + Panel.LABEL_GAP
    text:ClearAllPoints()
    text:SetPoint("LEFT", holder, "LEFT", x, 0)
    return x + textW(text, 30)
end

-- Words for the class menu buttons

local function classWord(c) return ns.Rows.ClassWord(c) end

local function groupClassText(set, none, one, many)
    local picked = F().Picked(set)
    if #picked == 0 then return none end
    if #picked == 1 then return string.format(one, classWord(picked[1])) end
    return string.format(many, #picked)
end

local function playerClassText()
    local s, list = F().state, F().Classes()
    local n, only = 0, nil
    for _, c in ipairs(list) do if s.classes[c] then n, only = n + 1, c end end
    if n == #list then return string.format(L["All %d"], n) end
    if n == 0 then return NONE or L["None"] end
    if n == 1 then return classWord(only) end
    return string.format(L["%d of %d"], n, #list)
end

local function languageText()
    local offered = F().Offered()
    local locked = F().Locked(offered)
    local n, only = 0, nil
    for _, code in ipairs(offered) do if F().LanguageOn(code, locked) then n, only = n + 1, code end end
    if n == 1 then return F().LanguageName(only) end
    if n == 0 or n == #offered then return ALL or L["All"] end
    return string.format(L["%d selected"], n)
end

-- Menus

local function classMenu(owner, key)
    local list = F().Classes()
    local keys, values = { "all", "none" }, { all = ALL or L["All"], none = NONE or L["None@@clear all"] }
    for _, c in ipairs(list) do
        keys[#keys + 1] = c
        values[c] = ns.Rows.Named(classWord(c), c)
    end
    local set = F().state[key]
    W().OpenMenu(owner, keys, values, nil, function(k)
        if k == "all" or k == "none" then
            for _, c in ipairs(list) do set[c] = (k == "all") or nil end
            if key == "classes" then for _, c in ipairs(list) do set[c] = k == "all" end end
        elseif key == "classes" then
            set[k] = not set[k]
        else
            set[k] = (not set[k]) or nil
        end
        F().Changed()
    end, 180, { keepOpen = true, checked = function(k)
        if k == "all" or k == "none" then return false end
        return set[k] == true
    end })
end

-- A locked language's row says why it can't be unticked. Hover only: a click goes
-- through to the row.
local lockTip
local function lockOver(row, key)
    local locked = key and Panel.lockedNow and Panel.lockedNow[key]
    if not lockTip then
        lockTip = CreateFrame("Frame", nil, row)
        lockTip:EnableMouse(true)
        lockTip:SetScript("OnEnter", function(self)
            W().Tooltip(self, self.name or "", L["Your game's language is always searched."])
        end)
        lockTip:SetScript("OnLeave", function() W().HideTooltip() end)
        lockTip:SetMouseClickEnabled(false)   -- after the scripts: setting them turns clicks back on
    end
    if not key then
        if lockTip.row == row then lockTip:Hide(); lockTip.row = nil end
        return
    end
    if locked then
        lockTip:SetParent(row)
        lockTip:SetAllPoints(row)
        lockTip:SetFrameLevel(row:GetFrameLevel() + 2)
        lockTip.name, lockTip.row = F().LanguageName(key), row
        lockTip:Show()
    elseif lockTip.row == row then
        lockTip:Hide()
        lockTip.row = nil
    end
end

function Panel.LanguageMenu(owner)
    local offered = F().Offered()
    local locked = F().Locked(offered)
    Panel.lockedNow = locked
    local keys, values, hints = { "all", "none" }, { all = ALL or L["All"], none = NONE or L["None@@clear all"] }, {}
    if #offered == 0 then
        keys[#keys + 1] = "empty"
        values.empty = L["No languages to pick."]
        hints.empty, hints.all, hints.none = true, true, true
    end
    -- Your own (locked) first, then the rest by name.
    local first, rest = {}, {}
    for _, code in ipairs(offered) do table.insert(locked[code] and first or rest, code) end
    local function byName(a, b) return F().LanguageName(a):lower() < F().LanguageName(b):lower() end
    table.sort(first, byName)
    table.sort(rest, byName)
    for _, list in ipairs({ first, rest }) do
        for _, code in ipairs(list) do
            keys[#keys + 1] = code
            values[code] = F().LanguageName(code)
            if locked[code] then hints[code] = true end
        end
    end
    W().OpenMenu(owner, keys, values, nil, function(k)
        if k == "all" then F().SetAllLanguages(true)
        elseif k == "none" then F().SetAllLanguages(false)
        else F().SetLanguage(k, not F().LanguageOn(k, locked)) end
    end, 180, { keepOpen = true, hints = hints, over = lockOver,
        checked = function(k)
            if k == "all" or k == "none" or k == "empty" then return false end
            return F().LanguageOn(k, locked)
        end })
end

-- Saved sets: a click applies one (no search), the x on a row deletes it at once.
local setDelete
local function deleteOver(row, key)
    if not setDelete then
        setDelete = W().Close(row, function(self)
            local name = self.setName
            if not name then return end
            F().DeleteSet(name)
            DUI.Print(string.format(L["Group finder: set \"%s\" deleted."], (name:gsub("|", "||"))))
            Panel.Paint()
            if #F().Sets() == 0 then W().CloseMenu() else Panel.SetsMenu(Panel.ctl.saved) end
        end, 16, 8)
        DUI.Pad.KeepStop(setDelete)
    end
    if not key then
        if setDelete.row == row then setDelete:Hide(); setDelete.row = nil end
        return
    end
    setDelete:SetParent(row)
    setDelete:ClearAllPoints()
    setDelete:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    setDelete:SetFrameLevel(row:GetFrameLevel() + 2)
    setDelete.setName, setDelete.row = key, row
    setDelete:Show()
end

function Panel.SetsMenu(owner)
    local list = F().Sets()
    if #list == 0 then return W().CloseMenu() end
    local keys, values = {}, {}
    for _, e in ipairs(list) do
        keys[#keys + 1] = e.name
        values[e.name] = (e.name:gsub("|", "||"))
    end
    -- The x shows on the row under the mouse only. A row filled for another choice
    -- (scrolled, or another menu) loses it.
    local rowFor = {}
    W().OpenMenu(owner, keys, values, F().applied, function(k)
        if F().ApplySet(k) then
            DUI.Print(string.format(L["Group finder: set \"%s\" applied."], (k:gsub("|", "||"))))
        end
    end, 180, {
        over = function(row, key)
            deleteOver(row, nil)
            for k, r in pairs(rowFor) do if r == row then rowFor[k] = nil end end
            if key ~= nil then rowFor[key] = row end
        end,
        onHover = function(k) if rowFor[k] then deleteOver(rowFor[k], k) end end,
    })
end

-- Save: a name in Daylight UI's own box. A name already used asks before it
-- overwrites; one that can't be saved says why and asks again.
-- book: another window's sets (Filters.BOOK), then painted() draws that window.
function Panel.AskName(initial, why, book, painted)
    local text = why and (why .. "\n\n" .. L["Name this set of filters:"]) or L["Name this set of filters:"]
    W().Prompt(text, initial or "", function(name)
        local problem = F().NameProblem(name, book)
        if problem then return Panel.AskName(name, F().ProblemText(problem), book, painted) end
        local function save()
            local done = F().SaveSet(name, book)
            local shownName = (string.match(name, "^%s*(.-)%s*$"):gsub("|", "||"))
            if done == "overwritten" then DUI.Print(string.format(L["Group finder: set \"%s\" overwritten."], shownName))
            elseif done then DUI.Print(string.format(L["Group finder: set \"%s\" saved."], shownName)) end
            if painted then painted() else Panel.Paint() end
        end
        if F().Exists(string.match(name, "^%s*(.-)%s*$"), book) then
            W().Ask({ key = "lfgSetOverwrite",
                text = string.format(L["You already have a set named \"%s\". It will be overwritten."], (name:gsub("|", "||"))),
                yes = L["Save"], no = CANCEL or L["Cancel"], onYes = save })
        else
            save()
        end
    end, { empty = true })
end

-- Role Check

-- Leader or assistant of a group, as the game's own button asks. A secret answer
-- counts as yes: the server refuses a wrong one, and a leader must never be shut out.
function Panel.CanRoleCheck()
    local inGroup = IsInGroup and IsInGroup()
    if DUI.IsSecret(inGroup) then return true end
    if not inGroup then return false end
    local lead = UnitIsGroupLeader and UnitIsGroupLeader("player")
    local assist = UnitIsGroupAssistant and UnitIsGroupAssistant("player")
    if DUI.IsSecret(lead) or DUI.IsSecret(assist) then return true end
    return lead == true or assist == true
end

function Panel.RoleCheck()
    if Panel.resting or not Panel.CanRoleCheck() then return false end
    if type(InitiateRolePoll) == "function" then DUI.SafeCall(InitiateRolePoll) end
    Panel.resting = true
    Panel.PaintRoleCheck()
    C_Timer.After(Panel.REST, function()
        Panel.resting = nil
        Panel.PaintRoleCheck()
    end)
    return true
end

function Panel.PaintRoleCheck()
    local b = Panel.ctl and Panel.ctl.roleCheck
    if b then b.SetOff(Panel.resting == true or not Panel.CanRoleCheck()) end
end

-- Building

local function holder(parent)
    local h = CreateFrame("Frame", nil, parent)
    h:SetHeight(Panel.ROW)
    return h
end

local function menuButton(parent, onClick)
    local b = W().MenuButton(parent, "", Panel.ROW)
    b:SetScript("OnClick", function(self)
        if W().menuOwner == self then return W().CloseMenu() end
        onClick(self)
    end)
    return b
end

local function needTip(role)
    return L["Groups with a place still open for this role."]
end
local function hasTip(role) return L["Groups that already have one."] end
local function playerTip(role) return L["Players listed alone who can play this role."] end

local function flip(key, role)
    local t = F().state[key]
    t[role] = not t[role]
    F().Changed()
end

local function build(page)
    local p = CreateFrame("Frame", nil, page)
    p:SetWidth(Card().W)
    p:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Card().EDGE, -Card().TOP)
    p:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -Card().EDGE, Card().REST)
    p:SetAlpha(0)
    p:Hide()
    p.fill = p:CreateTexture(nil, "BACKGROUND")
    p.fill:SetTexture(WHITE)
    p.fill:SetAllPoints(p)
    DUI.Palette.Paint(p.fill, "SetVertexColor", Panel.FILL, Panel.FILL[4])
    -- The faint rule down its left edge sets it apart from the list.
    p.rule = Win.Parts.Rule(p, true)
    p.rule:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    p.rule:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
    Panel.frame = p
    local s = Win.Parts.Stack(p, { side = Panel.PAD, top = Panel.PAD, bottom = Panel.PAD })
    s.wide = Card().W - 2 * Panel.PAD
    Panel.stack = s
    local parent = s.child
    local c = { need = {}, has = {}, roles = {}, styles = {} }
    Panel.ctl = c
    local rows = {}
    Panel.rows = rows

    -- Groups: need / have
    do local h = holder(parent)
    for _, role in ipairs(F().ROLES) do c.need[role] = square(h, role, needTip, function(r) flip("need", r) end) end
    for _, role in ipairs(F().HAS) do c.has[role] = square(h, role, hasTip, function(r) flip("has", r) end) end
    h.needText = label(h, L["need"])
    h.hasText = label(h, L["have"])
    function h.Layout()
        local x = squares(h, { c.need.TANK, c.need.HEALER, c.need.DAMAGER }, 0, h.needText)
        squares(h, { c.has.TANK, c.has.HEALER }, x + 2 * Panel.LABEL_GAP, h.hasText)
        return Panel.ROW
    end
    rows.groupRoles = h end

    -- Groups: without / only with these classes, one button each, full width
    for _, key in ipairs({ "without", "with" }) do
        local hk = holder(parent)
        c[key] = menuButton(hk, function(b) classMenu(b, key) end)
        c[key]:SetPoint("LEFT", hk, "LEFT", 0, 0)
        function hk.Layout(w) c[key]:SetWidth(w); return Panel.ROW end
        rows[key] = hk
    end
    c.without:HookScript("OnEnter", function(self) W().Tooltip(self, L["Without..."], L["Hide groups with a player of these classes."]) end)
    c.with:HookScript("OnEnter", function(self) W().Tooltip(self, L["Only with..."], L["Show only groups with a player of each of these classes."]) end)
    for _, key in ipairs({ "without", "with" }) do c[key]:HookScript("OnLeave", function() W().HideTooltip() end) end

    -- Players: roles, then the level range
    do local h = holder(parent)
    for _, role in ipairs(F().ROLES) do c.roles[role] = square(h, role, playerTip, function(r) flip("roles", r) end) end
    h.levelText = label(h, LEVEL or L["Level"])
    local function levels(fix)
        local lo, hi = tonumber(c.lo:GetText()), tonumber(c.hi:GetText())
        F().SetLevels(lo, hi, fix)
    end
    for _, key in ipairs({ "lo", "hi" }) do
        local e = W().Input(h, { numeric = true, maxLetters = 3, justify = "CENTER", height = Panel.ROW,
            onChange = function(_, user) if user then levels(false) end end })
        e:SetWidth(Panel.BOX)
        e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); levels(true) end)
        e:HookScript("OnEditFocusLost", function() levels(true) end)
        c[key] = e
    end
    h.dash = label(h, "-")
    function h.Layout()
        local x = squares(h, { c.roles.TANK, c.roles.HEALER, c.roles.DAMAGER }, 0, h.levelText)
        c.lo:ClearAllPoints()
        c.lo:SetPoint("LEFT", h, "LEFT", x + Panel.LABEL_GAP, 0)
        h.dash:ClearAllPoints()
        h.dash:SetPoint("LEFT", c.lo, "RIGHT", 4, 0)
        c.hi:ClearAllPoints()
        c.hi:SetPoint("LEFT", h.dash, "RIGHT", 4, 0)
        return Panel.ROW
    end
    rows.players = h end

    -- Players: classes
    do local h = holder(parent)
    h.text = label(h, CLASS or L["Classes"])
    h.text:SetText(L["Classes"])
    c.classes = menuButton(h, function(b) classMenu(b, "classes") end)
    function h.Layout(w)
        h.text:ClearAllPoints()
        h.text:SetPoint("LEFT", h, "LEFT", 0, 0)
        local x = textW(h.text, 50) + Panel.LABEL_GAP
        c.classes:ClearAllPoints()
        c.classes:SetPoint("LEFT", h, "LEFT", x, 0)
        c.classes:SetWidth(w - x)
        return Panel.ROW
    end
    rows.classes = h end

    -- More: playstyle, one button each, several can be on; a row wraps when full
    do local h = holder(parent)
    for _, id in ipairs(F().STYLES) do
        local b = W().Button(h, ns.Data.PlaystyleWord(id) or "", W().CHIP_HEIGHT)
        b:SetScript("OnClick", function() flip("styles", id) end)
        c.styles[id] = b
    end
    function h.Layout(w)
        local x, y = 0, 0
        for _, id in ipairs(F().STYLES) do
            local b = c.styles[id]
            b.FitWidth(0)
            local bw = b:GetWidth()
            if x > 0 and x + bw > w then x, y = 0, y + W().CHIP_HEIGHT + Panel.GAP end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", h, "TOPLEFT", x, -y)
            x = x + bw + W().CHIP_GAP
        end
        return y + W().CHIP_HEIGHT
    end
    rows.styles = h end

    -- More: languages
    do local h = holder(parent)
    h.text = label(h, LANGUAGES_LABEL or L["Languages"])
    c.lang = menuButton(h, Panel.LanguageMenu)
    function h.Layout(w)
        h.text:ClearAllPoints()
        h.text:SetPoint("LEFT", h, "LEFT", 0, 0)
        local x = textW(h.text, 70) + Panel.LABEL_GAP
        c.lang:ClearAllPoints()
        c.lang:SetPoint("LEFT", h, "LEFT", x, 0)
        c.lang:SetWidth(w - x)
        return Panel.ROW
    end
    rows.lang = h end

    -- More: saved sets, Save, Reset
    do local h = holder(parent)
    h.text = label(h, L["Saved"])
    c.saved = menuButton(h, Panel.SetsMenu)
    c.save = W().Link(h, Style.SIZE.small)
    c.save.SetLabel(L["Save"])
    c.save:SetScript("OnClick", function() Panel.AskName() end)
    c.save:HookScript("OnEnter", function(self) W().Tooltip(self, L["Save"], L["Keep these filters as a set you can pick again, on every character."]) end)
    c.save:HookScript("OnLeave", function() W().HideTooltip() end)
    c.reset = W().Link(h, Style.SIZE.small)
    c.reset.SetLabel(RESET or L["Reset"])
    c.reset:SetScript("OnClick", function() F().Reset() end)
    c.reset:HookScript("OnEnter", function(self) W().Tooltip(self, RESET or L["Reset"], L["Every filter back to showing everyone."]) end)
    c.reset:HookScript("OnLeave", function() W().HideTooltip() end)
    function h.Layout(w)
        h.text:ClearAllPoints()
        h.text:SetPoint("LEFT", h, "LEFT", 0, 0)
        c.reset:ClearAllPoints()
        c.reset:SetPoint("RIGHT", h, "RIGHT", 0, 0)
        c.save:ClearAllPoints()
        c.save:SetPoint("RIGHT", c.reset, "LEFT", -10, 0)
        local x = textW(h.text, 40) + Panel.LABEL_GAP
        local right = textW(c.save.text or c.save:GetFontString(), 30) + textW(c.reset.text or c.reset:GetFontString(), 34) + 10 + Panel.LABEL_GAP
        c.saved:ClearAllPoints()
        c.saved:SetPoint("LEFT", h, "LEFT", x, 0)
        c.saved:SetWidth(math.max(60, w - x - right))
        return Panel.ROW
    end
    rows.saved = h end

    -- More: Role Check
    do local h = holder(parent)
    c.roleCheck = W().Button(h, ROLE_POLL or L["Role Check"], Panel.ROW)
    c.roleCheck.FitWidth(0)
    c.roleCheck:SetPoint("LEFT", h, "LEFT", 0, 0)
    c.roleCheck:SetMotionScriptsWhileDisabled(true)
    c.roleCheck:SetScript("OnClick", function() Panel.RoleCheck() end)
    c.roleCheck:HookScript("OnEnter", function(self)
        if Panel.CanRoleCheck() then return end
        W().Tooltip(self, ROLE_POLL or L["Role Check"], ERR_LFG_ROLE_CHECK_ONLY_LEADER or L["Only the group leader or an assistant can start a role check."])
    end)
    c.roleCheck:HookScript("OnLeave", function() W().HideTooltip() end)
    function h.Layout() return Panel.ROW end
    rows.roleCheck = h end

    -- More: text added to the end of the next whispers (this session only)
    do local h = holder(parent)
    local function addBox(kind, hint, sentence, example)
        local e = W().Input(h, { hint = hint, maxLetters = F().ADD, height = Panel.ROW,
            onChange = function(text, user) if user then F().SetAdd(kind, text) end end })
        e:HookScript("OnEnter", function(self)
            local message = kind == "ask" and ns.Say.AskMessage() or ns.Say.InviteMessage()
            W().Tooltip(self, hint, sentence .. "\n\n" .. string.format(L["For example: \"%s\""], F().Join(message, example)))
        end)
        e:HookScript("OnLeave", function() W().HideTooltip() end)
        return e
    end
    c.addAsk = addBox("ask", L["Add to Ask to Join whisper"], L["Added to the end of your Ask to Join whisper, until you reload."], L["Just need reels"])
    c.addInvite = addBox("invite", L["Add to Invite whisper"], L["Added to the end of your Invite whisper, until you reload."], L["Lava skip"])
    function h.Layout(w)
        c.addAsk:ClearAllPoints()
        c.addAsk:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
        c.addAsk:SetWidth(w)
        c.addInvite:ClearAllPoints()
        c.addInvite:SetPoint("TOPLEFT", h, "TOPLEFT", 0, -(Panel.ROW + Panel.GAP))
        c.addInvite:SetWidth(w)
        return 2 * Panel.ROW + Panel.GAP
    end
    rows.adds = h end

    for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ROLES_ASSIGNED" }) do
        DUI.RegisterEvent(e, function() Panel.PaintRoleCheck() end)
    end
    return p
end

function Panel.Build(page)
    if not F().loaded then F().Load() end
    Panel.page = page
    build(page)
end

-- Lays the panel out and paints every control from the filters.
function Panel.Paint()
    local p = Panel.frame
    if not p then return end
    local c, s, st = Panel.ctl, Panel.stack, F().state
    for _, role in ipairs(F().ROLES) do
        c.need[role].SetActive(st.need[role] == true)
        c.roles[role].SetActive(st.roles[role] == true)
    end
    for _, role in ipairs(F().HAS) do c.has[role].SetActive(st.has[role] == true) end
    c.without.SetLabel(groupClassText(st.without, L["Without..."], L["Without %s"], L["Without %d classes"]))
    c.with.SetLabel(groupClassText(st.with, L["Only with..."], L["Only with %s"], L["Only with %d classes"]))
    c.classes.SetLabel(playerClassText())
    for _, id in ipairs(F().STYLES) do c.styles[id].SetActive(st.styles[id] == true) end
    c.lang.SetLabel(languageText())
    local sets = F().Sets()
    c.saved.SetLabel(#sets == 0 and L["None yet"] or (F().applied and (F().applied:gsub("|", "||"))) or L["Pick a set"])
    c.saved.SetOff(#sets == 0)
    -- The boxes show the filters unless the player is typing in them.
    for _, key in ipairs({ "lo", "hi" }) do
        local v = key == "lo" and st.levels.min or st.levels.max
        local want = v > 0 and tostring(v) or ""
        if not c[key]:HasFocus() and c[key]:GetText() ~= want then c[key]:SetText(want) end
    end
    for kind, e in pairs({ ask = c.addAsk, invite = c.addInvite }) do
        local want = F().add[kind] or ""
        if not e:HasFocus() and e:GetText() ~= want then e:SetText(want) end
    end
    Panel.PaintRoleCheck()
    if not p:IsShown() then return end
    local at = s:Scrolled()
    local w = s:Width()
    s:Begin()
    local function piece(kind)
        local h = Panel.rows[kind]
        local height = h.Layout(w)
        s:Piece(kind, function() return h end, height, Panel.GAP, kind)
    end
    s:Section(L["Groups that"])
    piece("groupRoles")
    piece("without")
    piece("with")
    s:Section(L["Players"])
    piece("players")
    piece("classes")
    s:Section(L["More"])
    piece("styles")
    piece("lang")
    piece("saved")
    piece("roleCheck")
    piece("adds")
    Panel.pieces = s:End()
    s:ScrollTo(at)
end

-- Opening and closing

-- wanted: the player opened it (Filters). It shows while wanted and no card covers it.
Panel.wanted = false
Panel.slide = 0   -- how far the list's edge has moved over for it, 0 to 1

function Panel.IsOpen() return Panel.wanted == true end

-- The list's edge keeps to whichever of the card and the panel takes the most room.
local function fit()
    local B = ns.Browse
    local d = B.page and B.page.detail
    B.Fit(B.page, math.max(Panel.slide, d and d.slide or 0))
end

local function slide(to)
    local M = DUI.Motion
    local function step(v) Panel.slide = v; fit() end
    local function done() C_Timer.After(0, function() ns.Browse.Render(nil, true) end) end
    if M then M.Tween(Panel, Panel.slide, to, M.NORMAL, step, done) else step(to); done() end
end

local function fade(on)
    local p = Panel.frame
    local M = DUI.Motion
    if on then
        p:Show()
        Panel.Paint()
    end
    local function done() if not on and not Panel.Showing() then p:Hide() end end
    if M then M.Tween(p, p:GetAlpha(), on and 1 or 0, M.NORMAL, function(a) p:SetAlpha(a) end, done)
    else p:SetAlpha(on and 1 or 0); done() end
end

-- Showing: wanted, and the card not open over it.
function Panel.Showing()
    local d = ns.Browse.page and ns.Browse.page.detail
    return Panel.wanted and not (d and d:IsOpen())
end

function Panel.Open()
    if Panel.wanted or not Panel.frame then return end
    Panel.wanted = true
    local d = ns.Browse.page.detail
    if d:IsOpen() then
        -- The card makes way: the room stays, the panel takes the slot.
        ns.Browse.open = nil
        ns.Browse.PaintDetail()
    end
    fade(true)
    slide(1)
    ns.Window.SetSide("find", true)
    ns.Browse.PaintChips()
end

function Panel.Close()
    if not Panel.wanted then return end
    Panel.wanted = false
    fade(false)
    slide(0)
    local d = ns.Browse.page.detail
    ns.Window.SetSide("find", d:IsOpen())
    ns.Browse.PaintChips()
end

function Panel.Toggle()
    local d = ns.Browse.page and ns.Browse.page.detail
    if Panel.wanted and not (d and d:IsOpen()) then Panel.Close() else
        if Panel.wanted then
            -- Wanted but covered by the card: the card goes, the panel comes back.
            ns.Browse.open = nil
            ns.Browse.PaintDetail()
            return
        end
        Panel.Open()
    end
end

-- The card opened or closed over the panel's slot.
function Panel.Covered(cardOpen)
    if not (Panel.frame and Panel.wanted) then return end
    fade(not cardOpen)
end

-- The window's room on the right: the card's or the panel's.
function Panel.Side(cardOpen)
    ns.Window.SetSide("find", cardOpen or Panel.wanted)
end
