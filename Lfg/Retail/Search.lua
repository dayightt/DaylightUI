-- The search box of retail's Find a group pages. The words have to be typed into the
-- game's own box: C_LFGList.Search reads them there, and an addon can't put text in it.
-- So the page borrows that box, dresses it, and gives it back when it closes.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Style, W = DUI.Style, DUI.Widgets
local Parts = DUI.Win.Parts
local Retail = ns.Retail
local ask, plain = ns.Data.Ask, ns.Data.Plain

local Search = { MAX = 6, ROW = 24 }
Retail.Search = Search

-- A box of the game's on loan. spec: get() (the game's frame), edit(frame) (its edit
-- box, the frame itself without one), scripts (what the edit box does meanwhile; its own
-- scripts read the game's window around it), frame (the same for
-- the frame around it), after (what follows its own scripts), insets { left, top, right, bottom }.
-- Returns { Give, Back, On, Box }.
function Retail.Lend(holder, spec)
    local lent, home = {}, nil
    function lent.On() return home ~= nil end
    function lent.Box()
        local f = spec.get()
        return type(f) == "table" and (spec.edit and spec.edit(f) or f) or nil
    end
    function lent.Give()
        if home then return true end
        local f, e = spec.get(), lent.Box()
        if not e or (InCombatLockdown() and f:IsProtected()) then return false end
        home = { frame = f, parent = f:GetParent(), points = {}, w = f:GetWidth(), h = f:GetHeight(), shown = f:IsShown(), art = {}, scripts = {}, outer = {} }
        for i = 1, f:GetNumPoints() do home.points[i] = { f:GetPoint(i) } end
        -- Before the move, which runs its OnShow: the game's reads the window around it.
        for name, fn in pairs(spec.scripts or {}) do
            home.scripts[name] = e:GetScript(name) or false
            e:SetScript(name, fn)
        end
        for name, fn in pairs(spec.frame or {}) do
            home.outer[name] = f:GetScript(name) or false
            f:SetScript(name, fn)
        end
        local i = spec.insets
        f:SetParent(holder)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", holder, "TOPLEFT", i[1], -i[2])
        f:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -i[3], i[4])
        f:Show()
        -- Its art and hint go see-through; the holder draws the box.
        for _, from in ipairs(e == f and { f } or { f, e }) do
            for _, r in ipairs({ from:GetRegions() }) do
                if r:GetObjectType() == "Texture" or r == from.Instructions then
                    home.art[r] = r:GetAlpha()
                    r:SetAlpha(0)
                end
            end
        end
        for name, fn in pairs(spec.after or {}) do
            local was = e:GetScript(name)
            home.scripts[name] = was or false
            e:SetScript(name, function(...)
                if was then was(...) end
                fn(...)
            end)
        end
        if spec.given then spec.given(e, home) end
        return true
    end
    function lent.Back()
        if not home then return end
        local f, e = home.frame, lent.Box()
        if InCombatLockdown() and f:IsProtected() then return DUI.AfterCombat(function() if not holder:IsVisible() then lent.Back() end end, "lfg:lent") end
        e:ClearFocus()
        for name, fn in pairs(home.scripts) do e:SetScript(name, fn or nil) end
        for name, fn in pairs(home.outer) do f:SetScript(name, fn or nil) end
        f:SetParent(home.parent)
        f:ClearAllPoints()
        for _, p in ipairs(home.points) do f:SetPoint(unpack(p)) end
        f:SetSize(home.w, home.h)
        f:SetShown(home.shown)
        for r, a in pairs(home.art) do r:SetAlpha(a) end
        if spec.taken then spec.taken(e, home) end
        home = nil
    end
    return lent
end

-- What the holder of a borrowed box looks like: a text box of Daylight UI's.
function Retail.Holder(parent, h, lent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetHeight(h)
    b.HasFocus = function() local e = lent().Box(); return e ~= nil and e:HasFocus() end
    W.InputLook(b)
    b:EnableMouse(true)
    b:SetScript("OnMouseDown", function() local e = lent().On() and lent().Box(); if e then e:SetFocus() end end)
    b:SetScript("OnEnter", function() b.Ease() end)
    b:SetScript("OnLeave", function() b.Ease() end)
    b.hint = Style.Text(b, Style.SIZE.body, "LEFT")
    b.hint:SetWordWrap(false)
    Style.InkText(b.hint, "LABEL")
    return b
end

-- The words in the game's search box, wherever it is.
local function searchBox()
    local g = _G.LFGListFrame
    return type(g) == "table" and type(g.SearchPanel) == "table" and g.SearchPanel.SearchBox or nil
end
function Search.Text()
    local e = searchBox()
    return e and plain(e:GetText()) or ""
end

-- Suggestions ------------------------------------------------------------------------

-- Activities matching the words, the best first: the highest level, then the closest to
-- your item level, then by name.
local function byFit(mine)
    return function(a, b)
        local x, y = a.info, b.info
        if x.minLevel ~= y.minLevel then return x.minLevel > y.minLevel end
        if x.ilvlSuggestion ~= y.ilvlSuggestion then
            local fx, fy = x.ilvlSuggestion <= mine, y.ilvlSuggestion <= mine
            if fx ~= fy then return fx end
            return math.abs(x.ilvlSuggestion - mine) < math.abs(y.ilvlSuggestion - mine)
        end
        if x.fullName ~= y.fullName then return x.fullName < y.fullName end
        return a.id < b.id
    end
end

function Search.List(category, group, filters, text)
    local out = {}
    for _, id in ipairs(ask("GetAvailableActivities", category, group, filters, text) or {}) do
        local info = Retail.Groups.Activity(id)
        if info then out[#out + 1] = { id = id, info = info, name = plain(ask("GetActivityFullName", id)) or info.fullName } end
    end
    local mine = type(GetAverageItemLevel) == "function" and plain((GetAverageItemLevel())) or 0
    table.sort(out, byFit(mine))
    return out
end
function Search.Matches(view, text)
    if text == "" then return {} end
    return Search.List(view.category, nil, view.filters, text)
end

-- The game explains "+10-12" once, to players who run keys.
local function tutorialBit()
    local bit = LE_FRAME_TUTORIAL_KEY_RANGE_GROUP_FINDER
    if not (bit and KEY_RANGE_GROUP_FINDER_HELPTIP and GetCVarBitfield) or GetCVarBitfield("closedInfoFrames", bit) ~= false then return nil end
    local score = C_ChallengeMode and C_ChallengeMode.GetOverallDungeonScore and plain(C_ChallengeMode.GetOverallDungeonScore())
    return type(score) == "number" and score >= 100 and bit or nil
end

local function makeList(box, pickOne)
    local list = CreateFrame("Frame", nil, box)
    list:SetFrameLevel(box:GetFrameLevel() + 30)
    list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -3)
    list:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -3)
    list:EnableMouse(true)
    Style.Shell(list)
    list.rows = {}
    for i = 1, Search.MAX do
        local r = CreateFrame("Button", nil, list)
        r:SetHeight(Search.ROW)
        r:SetPoint("TOPLEFT", list, "TOPLEFT", 1, -4 - (i - 1) * Search.ROW)
        r:SetPoint("TOPRIGHT", list, "TOPRIGHT", -1, -4 - (i - 1) * Search.ROW)
        r.hi = r:CreateTexture(nil, "BACKGROUND")
        r.hi:SetTexture(Parts.WHITE)
        r.hi:SetAllPoints(r)
        DUI.Palette.Paint(r.hi, "SetVertexColor", Parts.HI, Parts.HI[4] or 1)
        r.hi:Hide()
        r.text = Style.Text(r, Style.SIZE.body, "LEFT")
        r.text:SetPoint("LEFT", r, "LEFT", 12, 0)
        r.text:SetPoint("RIGHT", r, "RIGHT", -12, 0)
        r.text:SetWordWrap(false)
        -- On the press: the box loses the keyboard on the same one.
        r:RegisterForClicks("LeftButtonDown")
        r:SetScript("OnClick", function() if r.id then DUI.Sound.Play("click"); pickOne(r.id) end end)
        r:SetScript("OnEnter", function() if r.id then list.lit = r.id; list.Paint() end end)
        list.rows[i] = r
    end
    list.tip = Style.Text(list, Style.SIZE.small, "LEFT")
    list.tip:SetPoint("TOPLEFT", list, "TOPLEFT", 12, -9)
    list.tip:SetPoint("RIGHT", list, "RIGHT", -12, 0)
    Style.InkText(list.tip, "TEXT")
    list:Hide()
    function list.Paint()
        for _, r in ipairs(list.rows) do Parts.Light(r.hi, r.id ~= nil and r.id == list.lit) end
    end
    return list
end

-- spec: view() (the search the page is on), go() (search). Returns the box: Fill() lends
-- the game's box and sets the hint, Back() returns it, Text().
function Search.New(page, spec)
    local box, lent, list
    local function text()
        local e = lent.On() and lent.Box()
        local t = e and plain(e:GetText())
        return type(t) == "string" and t or ""
    end
    local function hide()
        list.lit = nil
        W.EaseShown(list, false)
    end
    local function draw()
        local e, view, words = lent.Box(), spec.view(), text()
        box.hint:SetShown(words == "")
        box.clear:SetShown(words ~= "")
        local focus = lent.On() and e:HasFocus() and view ~= nil
        local found = focus and Search.Matches(view, words) or {}
        local bit = focus and words == "" and tutorialBit()
        list.tip:SetShown(bit ~= nil and bit ~= false)
        if #found == 0 and not bit then return hide() end
        local n, kept = math.min(#found, Search.MAX), false
        for i, r in ipairs(list.rows) do
            local m = i <= n and found[i] or nil
            local more = m and i == n and #found > n
            r.id = m and not more and m.id or nil
            kept = kept or r.id ~= nil and r.id == list.lit
            r.text:SetText(more and string.format(LFG_LIST_AND_MORE or L["and %d more"], #found - n + 1) or m and m.name or "")
            Style.InkText(r.text, more and "LABEL" or "VALUE")
            r:SetShown(m ~= nil)
        end
        if not kept then list.lit = nil end
        if bit then
            list.tip:SetText(KEY_RANGE_GROUP_FINDER_HELPTIP)
            list:SetHeight(math.ceil(list.tip:GetStringHeight() or 14) + 18)
        else list:SetHeight(n * Search.ROW + 8) end
        list.Paint()
        W.EaseShown(list, true)
    end
    local function step(by)
        local ids, at = {}, nil
        for _, r in ipairs(list.rows) do
            if list:IsShown() and r.id then ids[#ids + 1] = r.id; if r.id == list.lit then at = #ids end end
        end
        if #ids == 0 then return end
        list.lit = ids[at and (at - 1 + by) % #ids + 1 or by > 0 and 1 or #ids]
        list.Paint()
    end
    local function go(id)
        if id then ask("SetSearchToActivity", id) end
        spec.go()
        lent.Box():ClearFocus()
        hide()
    end
    box = Retail.Holder(page, W.INPUT_H, function() return lent end)
    list = makeList(box, go)
    lent = Retail.Lend(box, { insets = { 28, 1, 26, 1 },
        get = searchBox,
        given = function(e, home)
            home.clear = e.clearButton and e.clearButton:IsShown()
            if e.clearButton then e.clearButton:Hide() end
            Style.DressText(e, Style.SIZE.body)
        end,
        taken = function(e, home) if e.clearButton then e.clearButton:SetShown(home.clear == true) end end,
        scripts = {
            OnEnterPressed = function() go(list:IsShown() and list.lit or nil) end,
            OnEscapePressed = function(e) e:ClearFocus() end,
            OnTabPressed = function() step(IsShiftKeyDown() and -1 or 1) end,
            OnArrowPressed = function(_, key) if key == "UP" then step(-1) elseif key == "DOWN" then step(1) end end,
            OnTextChanged = draw,
            OnEditFocusGained = function() box.Ease(); draw() end,
            OnEditFocusLost = function()
                box.Ease()
                local bit = list.tip:IsShown() and tutorialBit()
                if bit and SetCVarBitfield then SetCVarBitfield("closedInfoFrames", bit, true) end
                -- A click on a suggestion takes the keyboard first.
                C_Timer.After(0.1, function() local e = lent.Box(); if not (e and e:HasFocus()) then hide() end end)
            end,
        } })
    box.icon = W.Icon(box, "ui-search.png", 13, Style.INK.LABEL)
    box.icon:SetPoint("LEFT", box, "LEFT", 9, 0)
    box.hint:SetPoint("LEFT", box, "LEFT", 30, 0)
    box.hint:SetPoint("RIGHT", box, "RIGHT", -28, 0)
    box.clear = W.Close(box, function()
        ask("ClearSearchTextFields")
        lent.Box():ClearFocus()
        spec.go()
        draw()
    end, 18, 10)
    box.clear:SetPoint("RIGHT", box, "RIGHT", -4, 0)
    box.clear:Hide()
    box.lent, box.list, box.Text = lent, list, text

    function box.Fill()
        local ok = lent.Give()
        local view = spec.view()
        local info = view and ask("GetLfgCategoryInfo", view.category)
        local hint = type(info) == "table" and plain(info.searchPromptOverride) or L["Search these groups"]
        box.hint:SetText(ok and hint or L["The game's search box is busy."])
        draw()
    end
    function box.Back() hide(); lent.Back(); box.Rest() end
    return box
end
