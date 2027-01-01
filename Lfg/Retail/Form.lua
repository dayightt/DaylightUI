-- The My group page of retail's group finder: the form that lists a group of your own,
-- with the card beside it showing what others will see. Post.lua holds the rules. The
-- name and the details are typed in the game's own two boxes, on loan here, since only
-- those reach the server.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Style, W = DUI.Style, DUI.Widgets
local Win = DUI.Win
local Parts = Win.Parts
local Retail = ns.Retail
local Data, Groups, Post, Card, Find = Retail.Data, Retail.Groups, Retail.Post, Retail.Card, Retail.Find
local ask, plain = ns.Data.Ask, ns.Data.Plain

local Form = { ROWS = 9, FIELD = 96 }
Retail.Form = Form

local LINE, GAP, ROW = 30, 9, 33
-- From the top of the page to each heading.
local WHAT, STYLE, WORDS, WHO = 48, 129, 210, 346
local NAME_H, NOTE_H, FOOT = 30, 58, 13

local function shown()
    local f = Retail.frame
    local page = f and f.pages.group
    return page and page:IsVisible() and page or nil
end

-- A heading over a part of the form: words left, a word right, a line under them.
local function heading(page, text, y)
    local h = Style.Text(page.form, Parts.HEAD, "LEFT")
    h:SetPoint("TOPLEFT", page.form, "TOPLEFT", 0, -y)
    h:SetText(Style.Upper(text))
    h.right = Style.Text(page.form, Style.SIZE.small, "RIGHT")
    h.right:SetPoint("TOPRIGHT", page.form, "TOPRIGHT", 0, -y)
    Style.InkText(h.right, "LABEL")
    h.rule = Parts.Rule(page.form)
    h.rule:SetPoint("TOPLEFT", page.form, "TOPLEFT", 0, -y - 18)
    h.rule:SetPoint("TOPRIGHT", page.form, "TOPRIGHT", 0, -y - 18)
    page.heads[#page.heads + 1] = h
    return h
end

-- The authenticator the game asks for is set up on its web page.
function Form.AskAuth()
    if ask("IsPlayerAuthenticatedForLFG") ~= false then return end
    W.Ask({ key = "lfg:auth", text = GROUP_FINDER_AUTHENTICATOR_POPUP_DESC or L["Typing your own name and details needs an authenticator on your account."],
        yes = ACTIVATE or L["Set it up"], no = CANCEL or L["Cancel"], onYes = function() DUI.SafeCall(LoadURLIndex, 41) end })
end

-- The two boxes ------------------------------------------------------------------------

local function typed(page) return function() if page.live then Form.Check(page) end end end

-- Tab goes round the boxes that show and take text.
local function step(page, from)
    local list, at = {}, 0
    local function add(e) if e and e:IsVisible() and e:IsEnabled() then list[#list + 1] = e; if e == from then at = #list end end end
    add(page.name.lent.On() and page.name.lent.Box())
    add(page.note.lent.On() and page.note.lent.Box())
    for _, key in ipairs({ "item", "pvpItem", "key", "pvp" }) do add(page.fields[key].box) end
    if #list > 1 then list[(at - 1 + (IsShiftKeyDown() and -1 or 1)) % #list + 1]:SetFocus() end
end

-- The holder of one of them: its hint, and a lock when the account can't type there.
local function textBox(page, h, spec)
    local lent
    local box = Retail.Holder(page.form, h, function() return lent end)
    box.hint:SetPoint("LEFT", box, "LEFT", 10, 0)
    box.hint:SetPoint("RIGHT", box, "RIGHT", -28, 0)
    box.lock = W.Icon(box, "ui-lock.png", 12, Style.INK.OFF)
    box.lock:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box.lock:Hide()
    local function over(on)
        box.Ease()
        if on and box.locked then W.Tooltip(box, spec.title(), Post.LockWords(box.locked)) else W.HideTooltip() end
    end
    local function press()
        if box.locked then Form.AskAuth() elseif lent.On() and lent.Box():IsEnabled() then lent.Box():SetFocus() end
    end
    box:SetScript("OnMouseDown", press)
    box:SetScript("OnEnter", function() over(true) end)
    box:SetScript("OnLeave", function() over(false) end)
    local mouse = { OnEnter = function() over(true) end, OnLeave = function() over(false) end, OnMouseDown = press, OnShow = function() end }
    local scripts = { OnEnterPressed = function(e) e:ClearFocus() end, OnEscapePressed = function(e) e:ClearFocus() end, OnTabPressed = function(e) step(page, e) end,
        OnEditFocusGained = function() box.Ease() end, OnEditFocusLost = function() box.Ease() end }
    local changed = typed(page)
    local after
    if spec.frame then after = { OnTextChanged = changed }
    else
        scripts.OnTextChanged = changed
        for name, fn in pairs(mouse) do scripts[name] = fn end
    end
    lent = Retail.Lend(box, { insets = spec.insets, get = spec.get, edit = spec.edit, scripts = scripts, after = after, frame = spec.frame and mouse or nil,
        given = function(e, home)
            local f = home.frame
            home.lock = f.LockButton and f.LockButton:IsShown()
            if f.LockButton then f.LockButton:Hide() end
            home.bar, home.width, home.on = f.ScrollBar and f.ScrollBar:GetAlpha(), e:GetWidth(), e:IsEnabled()
            if home.bar then f.ScrollBar:SetAlpha(0) end
            Style.DressText(e, Style.SIZE.body)
        end,
        taken = function(e, home)
            local f = home.frame
            if f.LockButton then f.LockButton:SetShown(home.lock == true) end
            if home.bar then f.ScrollBar:SetAlpha(home.bar); e:SetWidth(home.width) end
            e:SetEnabled(home.on == true)
        end })
    box.lent = lent
    -- text: what is in it, hint: its words while empty, off: it can't be typed in.
    function box.Say(text, hint, off, locked)
        local e = lent.On() and lent.Box()
        box.locked = locked
        box.lock:SetShown(locked ~= nil)
        box.hint:SetText(e and hint or L["The game's text box is busy."])
        box.hint:SetShown(not e or text == "")
        if not e then return end
        if off and e:HasFocus() then e:ClearFocus() end
        if e:IsEnabled() == (off == true) then e:SetEnabled(not off) end
        Style.InkText(e, off and "OFF" or "VALUE")
    end
    return box
end

-- Who can sign up -----------------------------------------------------------------------

local FIELD = {
    item = { number = true, label = function() return L["Item level at least"] end, name = function() return LFG_LIST_ITEM_LEVEL_REQ or L["Item level"] end },
    pvpItem = { number = true, label = function() return L["PvP item level at least"] end, name = function() return LFG_LIST_ITEM_LEVEL_PVP or L["PvP item level"] end },
    key = { number = true, label = function() return L["Mythic+ rating at least"] end, name = function() return GROUP_FINDER_MYTHIC_RATING_REQ_LABEL or L["Mythic+ rating"] end },
    pvp = { number = true, label = function() return L["PvP rating at least"] end, name = function() return GROUP_FINDER_PVP_RATING_REQ_LABEL or L["PvP rating"] end },
    voice = { label = function() return LFG_LIST_VOICE_CHAT or L["Voice chat"] end },
    private = { label = function() return L["Friends and guild only"] end, tip = function() return LFG_LIST_PRIVATE_TOOLTIP or L["Only friends and guild members of your group see it."] end },
    same = { label = function() return string.format(LFG_LIST_CROSS_FACTION or L["%s only"], (select(2, UnitFactionGroup("player"))) or UnitFactionGroup("player") or "") end,
        tip = function()
            local side = select(2, UnitFactionGroup("player")) or UnitFactionGroup("player") or ""
            if Post.Faction() == "forced" then return string.format(LFG_LIST_CROSS_FACTION_DISABLE_TOOLTIP or L["This one only takes players of one faction."], side) end
            return string.format(LFG_LIST_CROSS_FACTION_TOOLTIP or L["Only players of your faction can sign up."], side)
        end },
}

local function suggested()
    local info = Post.Info()
    local n = info and info.ilvlSuggestion or 0
    return n > 0 and n or nil
end

local function voiceWord(mode) return type(LFGVoiceChatUtil) == "table" and LFGVoiceChatUtil.GetVoiceModeLabel(mode) or L["Voice chat"] end
-- The game keeps a kind's name and its words in one text, a blank line between them.
local function voiceTip(owner, mode)
    local V = Enum.LFGEntryVoiceMode or { Legacy = 1, Discord = 2 }
    local text = mode == V.Discord and OPTION_TOOLTIP_VOICE_CHAT_SERVICE_DISCORD or mode == V.Legacy and OPTION_TOOLTIP_VOICE_CHAT_SERVICE_LEGACY
    if not text then return W.HideTooltip() end
    local title, body = string.match(text, "^(.-)\n\n(.*)$")
    W.Tooltip(owner, title or voiceWord(mode), body or text)
end

local function flip(page, key)
    local r = page.fields[key]
    if key == "voice" then Post.voice = not Post.voice
    elseif key == "private" then Post.private = not Post.private
    elseif key == "same" then
        if Post.Faction() ~= "free" then return end
        Post.same = not Post.same
    elseif r.ticked then
        r.ticked = false
        r.box:ClearFocus()
        r.box:SetText("")
    else
        r.ticked = true
        r.box:SetFocus()
    end
    DUI.Sound.Play("click")
    Form.Check(page)
end

local function makeField(page, key)
    local def = FIELD[key]
    local r = CreateFrame("Button", nil, page.form)
    r:SetHeight(LINE)
    r.hi = r:CreateTexture(nil, "BACKGROUND")
    r.hi:SetTexture(Parts.WHITE)
    r.hi:SetAllPoints(r)
    DUI.Palette.Paint(r.hi, "SetVertexColor", Parts.HI, Parts.HI[4] or 1)
    r.hi:Hide()
    r.tick = W.Tick(r)
    r.tick:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.warn = W.Icon(r, "ui-stop.png", 14, Style.INK.WARN)
    r.warn:SetPoint("CENTER", r.tick, "CENTER", 0, 0)
    r.warn:Hide()
    r.label = Style.Text(r, Style.SIZE.body, "LEFT")
    r.label:SetPoint("LEFT", r, "LEFT", 22, 0)
    r.label:SetWordWrap(false)
    if def.number then
        r.box = W.Input(page.form, { numeric = true, maxLetters = 5, onChange = function(text, user)
            Post.need[key] = text
            if user then r.ticked = text ~= "" end
            if page.live then Form.Check(page) end
        end })
        r.box:SetPoint("LEFT", r, "RIGHT", 8, 0)
        r.box:SetScript("OnTabPressed", function() step(page, r.box) end)
        r.box:HookScript("OnEditFocusLost", function(e)
            if e:GetText() == "" and r.ticked then
                r.ticked = false
                if page.live then Form.Check(page) end
            end
        end)
    elseif key == "voice" then
        r.menu = W.MenuButton(page.form, "", LINE - 2)
        r.menu:HookScript("OnEnter", function(b) voiceTip(b, Post.kind) end)
        r.menu:HookScript("OnLeave", function() W.HideTooltip() end)
        r.menu:SetScript("OnClick", function(b)
            local kinds, names = Post.VoiceKinds(), {}
            for _, k in ipairs(kinds) do names[k] = voiceWord(k) end
            W.OpenMenu(b, kinds, names, Post.kind, function(k)
                W.HideTooltip()
                Post.kind = k
                Form.Check(page)
            end, nil, { onHover = function(k) voiceTip(b, k) end })
        end)
    end
    r:SetScript("OnClick", function() flip(page, key) end)
    r:SetScript("OnEnter", function()
        Parts.Light(r.hi, true)
        if r.why then return W.Tooltip(r, def.name(), r.why) end
        local ilvl = (key == "item" or key == "pvpItem") and suggested()
        if ilvl then return W.Tooltip(r, def.name(), string.format(LFG_LIST_RECOMMENDED_ILVL or L["%d is recommended"], ilvl)) end
        if def.tip then W.Tooltip(r, def.label(), def.tip()) end
    end)
    r:SetScript("OnLeave", function() Parts.Light(r.hi, false); W.HideTooltip() end)
    return r
end

local function on(key, r)
    if key == "voice" then return Post.voice end
    if key == "private" then return Post.private end
    if key == "same" then return Post.same end
    return r.ticked or (Post.need[key] or "") ~= ""
end

-- Two columns, filled across.
local function layFields(page, wide)
    local column = math.floor((wide - 34) / 2)
    local field = column >= 260 and Form.FIELD or 70
    local at = {}
    for i, key in ipairs(Post.Fields()) do at[key] = i end
    for key, r in pairs(page.fields) do
        local i = at[key]
        r:SetShown(i ~= nil)
        local side = r.box or r.menu
        if side then side:SetShown(i ~= nil) end
        if i then
            local extra = side and field or 0
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", page.form, "TOPLEFT", (i - 1) % 2 * (column + 34), -WHO - 23 - math.floor((i - 1) / 2) * ROW)
            r:SetWidth(column - (side and extra + 8 or 0))
            r.label:SetWidth(column - (side and extra + 8 or 0) - 22)
            r.label:SetText(FIELD[key].label())
            r.column = column
            if r.menu then
                r.menu:ClearAllPoints()
                r.menu:SetPoint("RIGHT", r, "LEFT", column, 0)
            elseif r.box then side:SetWidth(extra) end
        end
    end
end

-- The picker for long lists: a box to type in and everything that matches.
local function buildPicker(page)
    local p = CreateFrame("Frame", nil, page)
    p:SetAllPoints(page.form)
    p:SetFrameLevel(page.form:GetFrameLevel() + 40)
    p:EnableMouse(true)
    p:Hide()
    p.shade = p:CreateTexture(nil, "BACKGROUND")
    p.shade:SetTexture(Parts.WHITE)
    p.shade:SetAllPoints(p)
    DUI.Palette.Paint(p.shade, "SetVertexColor", Style.BACKGROUND, 0.85)
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOP", p, "TOP", 0, -WHAT)
    box:SetPoint("BOTTOM", p, "BOTTOM", 0, FOOT)
    box:SetWidth(420)
    Style.Shell(box, { bgAlpha = 1 })
    p.box = box
    local function accept()
        local id = p.at
        p.Shut()
        if id then Post.Select(id, true) end
        Form.Fill(page)
    end
    p.input = W.Input(box, { search = true, hint = SEARCH or L["Search"], onChange = function() if p:IsShown() then p.Draw() end end })
    p.input:SetPoint("TOPLEFT", box, "TOPLEFT", Parts.EDGE, -14)
    p.input:SetPoint("TOPRIGHT", box, "TOPRIGHT", -Parts.EDGE, -14)
    p.input:SetScript("OnEnterPressed", function() DUI.Sound.Play("click"); accept() end)
    p.input:SetScript("OnEscapePressed", function(e)
        if e:GetText() ~= "" then e:SetText("") else p.Shut() end
    end)
    p.list = Parts.Table(box, { head = {}, top = 54 - W.COLUMN_H, bottom = 56, rowHeight = { act = 28 },
        make = { act = function(b)
            b.text = Style.Text(b, Style.SIZE.body, "LEFT")
            b.text:SetPoint("LEFT", b, "LEFT", 10, 0)
            b.text:SetPoint("RIGHT", b, "RIGHT", -10, 0)
            b.text:SetWordWrap(false)
        end },
        fill = { act = function(b, d) b.text:SetText(d.name); Style.InkText(b.text, "VALUE") end },
        onEnter = function(b, d) if b.text:IsTruncated() then W.NameTip(b, d.name) end end,
        onLeave = function() W.HideTooltip() end,
        onClick = function(_, d) p.at = d.id; p.Mark() end })
    p.list.head:Hide()
    p.none = Style.Text(box, Style.SIZE.body, "CENTER")
    p.none:SetPoint("CENTER", box, "CENTER", 0, 0)
    Style.InkText(p.none, "LABEL")
    p.yes = W.Button(box, LFG_LIST_SELECT or L["Select"], LINE)
    Parts.Tone(p.yes, "main")
    p.yes.FitWidth(90)
    p.yes:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -Parts.EDGE, 14)
    p.yes:SetScript("OnClick", accept)
    p.no = W.Button(box, CANCEL or L["Cancel"], LINE)
    p.no.FitWidth(80)
    p.no:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", Parts.EDGE, 14)
    p.no:SetScript("OnClick", function() p.Shut() end)
    function p.Mark()
        local row
        for i, d in ipairs(p.list.rows) do if d.id == p.at then row = i end end
        p.list:Pick(row)
        p.yes.SetOff(p.at == nil)
    end
    function p.Draw()
        local rows, kept = {}, false
        for i, m in ipairs(Post.Search(p.group, p.input:GetText())) do
            rows[i] = { kind = "act", id = m.id, name = m.name }
            kept = kept or m.id == p.at
        end
        if not kept then p.at = rows[1] and rows[1].id end
        p.list:SetRows(rows)
        p.none:SetShown(#rows == 0)
        p.none:SetText(L["No activities match."])
        p.Mark()
    end
    function p.Open(group)
        p.group, p.at = group, nil
        p.input:SetText("")
        W.EaseShown(p, true)
        p:Show()
        p.Draw()
        p.input:SetFocus()
    end
    function p.Shut()
        p.input:ClearFocus()
        W.EaseShown(p, false)
    end
    return p
end

-- The menus over it ------------------------------------------------------------------------

local function openViews(page, b)
    local keys, names, by = {}, {}, {}
    for i, v in ipairs(Post.Views()) do keys[i], names[v.key], by[v.key] = v.key, v.name, v end
    W.OpenMenu(b, keys, names, Post.view and Post.view.key, function(key)
        if Post.view and key == Post.view.key then return end
        Post.Open(by[key], true)
        page.fresh = true
        Form.Fill(page)
    end)
end

local function openList(page, b, things, more, current, group)
    local keys, names, by = {}, {}, {}
    for i, t in ipairs(things) do
        local key = (t.group and "g" or "a") .. (t.group or t.act)
        keys[i], names[key], by[key] = key, t.name, t
    end
    if more then keys[#keys + 1], names.more = "more", LFG_LIST_MORE or L["More..."] end
    W.OpenMenu(b, keys, names, current, function(key)
        if key == "more" then return page.picker.Open(group) end
        local t = by[key]
        if t.group then Post.SelectGroup(t.group, true) else Post.Select(t.act, true) end
        Form.Fill(page)
    end)
end

local function levelName(act)
    local info = Groups.Activity(act)
    return info and (info.shortName or info.fullName) or ""
end

local function build(page)
    page.heads, page.fields, page.styles = {}, {}, {}
    page.form = CreateFrame("Frame", nil, page)
    page.form:SetPoint("TOPLEFT", page, "TOPLEFT", Parts.EDGE, 0)
    page.form:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -(Card.W + Win.RAIL_INSET + Parts.EDGE), 0)
    local form = page.form
    page.title = Style.Text(form, Style.SIZE.head, "LEFT")
    page.title:SetPoint("TOPLEFT", form, "TOPLEFT", 0, -14)
    Style.InkText(page.title, "VALUE")

    heading(page, L["What"], WHAT)
    page.view = W.MenuButton(form, "", LINE)
    page.view:SetPoint("TOPLEFT", form, "TOPLEFT", 0, -WHAT - 28)
    page.view:SetScript("OnClick", function(b) openViews(page, b) end)
    page.level = W.MenuButton(form, "", LINE)
    page.level:SetPoint("TOPRIGHT", form, "TOPRIGHT", 0, -WHAT - 28)
    page.level:SetScript("OnClick", function(b)
        local acts, more = Post.Levels()
        local things = {}
        for i, id in ipairs(acts) do things[i] = { act = id, name = levelName(id) } end
        openList(page, b, things, more, "a" .. Post.act, Post.group)
    end)
    page.thing = W.MenuButton(form, "", LINE)
    page.thing:SetScript("OnClick", function(b)
        local things, more = Post.Things()
        openList(page, b, things, more, (Post.group or 0) ~= 0 and "g" .. Post.group or "a" .. Post.act)
    end)
    page.thing.text:SetPoint("RIGHT", page.thing, "RIGHT", -26, 0)
    page.thing.text:SetWordWrap(false)

    page.how = heading(page, L["How you play"], STYLE)
    page.how.right:SetText(L["Has to be picked"])
    for i, id in ipairs(ns.Data.PLAYSTYLES) do
        local b = W.Button(form, ns.Data.PlaystyleWord(id), LINE)
        b:SetScript("OnClick", function()
            Post.PickStyle(id)
            Form.Check(page)
        end)
        page.styles[i] = b
    end

    heading(page, L["Name and details"], WORDS)
    page.name = textBox(page, NAME_H, { title = function() return LFG_LIST_TITLE or L["Name@@thing"] end, insets = { 10, 1, 28, 1 },
        get = function() local f = Post.Creation(); return f and f.Name end })
    page.name:SetPoint("TOPLEFT", form, "TOPLEFT", 0, -WORDS - 28)
    page.name:SetPoint("TOPRIGHT", form, "TOPRIGHT", 0, -WORDS - 28)
    page.note = textBox(page, NOTE_H, { title = function() return LFG_LIST_DETAILS or L["Details"] end, insets = { 10, 9, 28, 7 }, frame = true,
        get = function() local d = _G.LFGListCreationDescription; return type(d) == "table" and d.EditBox and d or nil end,
        edit = function(f) return f.EditBox end })
    page.note:SetPoint("TOPLEFT", page.name, "BOTTOMLEFT", 0, -7)
    page.note:SetPoint("TOPRIGHT", page.name, "BOTTOMRIGHT", 0, -7)
    page.note.hint:ClearAllPoints()
    page.note.hint:SetPoint("TOPLEFT", page.note, "TOPLEFT", 10, -9)
    page.note.hint:SetPoint("RIGHT", page.note, "RIGHT", -28, 0)

    heading(page, L["Who can sign up"], WHO)
    for key in pairs(FIELD) do page.fields[key] = makeField(page, key) end

    page.back = W.Button(form, CANCEL or L["Cancel"], LINE)
    page.back.FitWidth(63)
    page.back:SetPoint("BOTTOMLEFT", form, "BOTTOMLEFT", 0, FOOT)
    page.back:SetScript("OnClick", function() Form.Leave() end)
    page.go = W.Button(form, "", LINE)
    Parts.Tone(page.go, "main")
    page.go:SetPoint("BOTTOMRIGHT", form, "BOTTOMRIGHT", 0, FOOT)
    page.go:SetScript("OnClick", function()
        Post.Send()
        Form.Fill(page)
    end)
    page.why = Style.Text(form, Style.SIZE.small, "RIGHT")
    page.why:SetPoint("RIGHT", page.go, "LEFT", -12, 0)
    page.why:SetPoint("LEFT", page.back, "RIGHT", 12, 0)
    page.why:SetMaxLines(2)
    page.auth = W.Link(form)
    page.auth.SetLabel(L["Add an authenticator"])
    page.auth:SetPoint("BOTTOMRIGHT", page.go, "TOPRIGHT", 0, 8)
    page.auth:SetScript("OnClick", Form.AskAuth)
    page.flag = CreateFrame("Frame", nil, form)
    page.flag:EnableMouse(true)
    page.flag:SetSize(260, 16)
    page.flag:SetPoint("BOTTOMLEFT", page.back, "TOPLEFT", 0, 10)
    page.flag.text = Style.Text(page.flag, Style.SIZE.small, "LEFT")
    page.flag.text:SetPoint("LEFT", page.flag, "LEFT", 0, 0)
    page.flag.text:SetText(MYTHIC_PLUS_DESERTER_FLAGGED_SHORT or L["You left a key early."])
    Style.InkText(page.flag.text, "BAD")
    page.flag:SetScript("OnEnter", function(b)
        W.Tooltip(b, MYTHIC_PLUS_DESERTER_FLAGGED or L["You left a key early."], MYTHIC_PLUS_DESERTER_GROUPS_AFFECTED or L["Other groups can see it for a while."])
    end)
    page.flag:SetScript("OnLeave", function() W.HideTooltip() end)

    page.picker = buildPicker(page)

    -- While the server makes the group: over the form.
    page.over = CreateFrame("Frame", nil, page)
    page.over:SetAllPoints(form)
    page.over:SetFrameLevel(form:GetFrameLevel() + 60)
    page.over:EnableMouse(true)
    page.over.title = Style.Text(page.over, Style.SIZE.title, "CENTER")
    page.over.title:SetPoint("CENTER", page.over, "CENTER", 0, 0)
    page.over.title:SetText(LFG_LIST_CREATING_ENTRY or L["Listing your group"])
    Style.InkText(page.over.title, "VALUE")

    -- What others will see. It has no button of its own: the form's lists the group.
    page.card = Card.New(page, {})
    local c = page.card
    c.go:Hide()
    c.reason:Hide()
    c.holder:ClearAllPoints()
    c.holder:SetPoint("TOPLEFT", c.art, "BOTTOMLEFT", 0, 0)
    c.holder:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 6)

    page.mine = Retail.Applicants.New(page)
    page.mine:Hide()

    page:HookScript("OnHide", function()
        page.live, page.on = nil, nil
        page.picker.Shut()
        page.picker:Hide()
        page.name.lent.Back()
        page.note.lent.Back()
        -- Left without a choice about the hidden words: the game asks again, so this does.
        if Post.edit then Post.edit = nil; Form.AskHidden() end
    end)
end

-- Drawing ----------------------------------------------------------------------------------

local function makeMe(parent)
    local b = CreateFrame("Frame", nil, parent)
    Parts.ItemIcon(b, 32)
    b.edge:SetPoint("LEFT", b, "LEFT", 0, 0)
    Parts.FitItemIcon(b)
    DUI.Palette.Paint(b.edge, "SetVertexColor", Style.BAND, 1)
    b.name = Style.Text(b, Style.SIZE.head, "LEFT")
    b.name:SetPoint("BOTTOMLEFT", b.edge, "RIGHT", 10, 1)
    b.name:SetPoint("BOTTOMRIGHT", b, "RIGHT", 0, 1)
    b.name:SetWordWrap(false)
    b.sub = Style.Text(b, Style.SIZE.small, "LEFT")
    b.sub:SetPoint("TOPLEFT", b.edge, "RIGHT", 10, -3)
    b.sub:SetPoint("TOPRIGHT", b, "RIGHT", 0, -3)
    b.sub:SetWordWrap(false)
    return b
end

local function fillCard(page)
    local c, info = page.card, Post.Info()
    local name = Post.Name()
    if Post.owed or name == nil or name == "" then name = info and info.fullName or "" end
    local art, part = Find.Cover(info)
    c.Cover(art, name, L["How others see it"], part)
    local body = c.body
    body:Begin()
    local me = body:Piece("me", makeMe, 46, 4, "me")
    Find.Square(me.icon, info, Post.view and Post.view.category)
    me.name:SetText(name)
    Style.InkText(me.name, "VALUE")
    local you = Find.Hex(Style.ClassTextColor((select(2, UnitClass("player"))))) .. (YOU or L["You"]) .. "|r"
    local word, ink = ns.Data.PlaystyleWord(Post.style), ns.Data.PlaystyleInk(Post.style)
    me.sub:SetText(you .. (word and "  ·  " .. (ink and Parts.Hex(ink) .. word .. "|r" or word) or ""))
    Style.InkText(me.sub, "LABEL")
    local details = Post.Details()
    if details and string.find(details, "%S") then body:Text('"' .. details .. '"', { color = Style.INK.VALUE, gap = 6 }) end
    for _, key in ipairs(Post.Fields()) do
        local r = page.fields[key]
        local n = tonumber(Post.need[key] or "")
        if r.box and n and n > 0 then
            c.Line(key == "item" and L["Item level"] or key == "pvpItem" and L["PvP item level"] or key == "pvp" and L["PvP rating"] or L["Rating"], n .. "+", r.why and "BAD" or nil)
        elseif key == "voice" and Post.voice then c.Line(VOICE_CHAT or L["Voice"], voiceWord(Post.kind))
        elseif key == "private" and Post.private then c.Line(L["Seen by"], L["Friends and guild"])
        elseif key == "same" and Post.same then c.Line(L["Only for"], select(2, UnitFactionGroup("player")) or UnitFactionGroup("player")) end
    end
    local counts, n = Post.Counts()
    local most = info and info.maxNumPlayers or 0
    body:Section(L["Your group"] .. "  " .. (most > 0 and n .. " / " .. most or n))
    local p = body:Piece("places", Find.MakePlaces, 34, 6, "places")
    Find.FillPlaces(p, { info = info, counts = counts, numMembers = n })
    body:End()
end

-- What typing or a tick changes: the ticks, the reason, the button and the card.
function Form.Check(page)
    local lock = Post.Locked()
    local quest = Post.QuestWords()
    local name, details = Post.Name(), Post.Details()
    page.name.Say(name, lock and Post.LockWords(lock, true) or Post.owed and L["Named after your pick"] or LFG_LIST_ENTER_NAME or L["Name your group"], lock ~= nil or quest ~= nil, lock)
    page.note.Say(details, lock and Post.LockWords(lock, true) or quest or DESCRIPTION_OF_YOUR_GROUP or L["Details (optional)"], lock ~= nil, lock)

    for i, b in ipairs(page.styles) do b.SetActive(ns.Data.PLAYSTYLES[i] == Post.style) end
    page.how.right:SetShown(Post.style == nil)
    for key, r in pairs(page.fields) do
        r.why = r.box and Post.Refused(key) or nil
        r.tick.SetOn(on(key, r), page.fresh)
        r.tick:SetShown(r.why == nil)
        r.warn:SetShown(r.why ~= nil)
        local forced = key == "same" and Post.Faction() == "forced"
        r.tick:SetAlpha(forced and 0.5 or 1)
        Style.InkText(r.label, forced and "OFF" or "TEXT")
        if r.menu then
            -- Its words are often longer than a number: the menu grows, the label is short.
            r.menu.SetLabel(voiceWord(Post.kind), page.field)
            if r.column then
                local w = r.column - r.menu:GetWidth() - 8
                r:SetWidth(w)
                r.label:SetWidth(w - 22)
            end
            r.menu.SetOff(not Post.voice)
        end
    end

    local why, auth = Post.Why()
    page.go.SetOff(why ~= nil or Post.waiting == true)
    page.why:SetText(why or Post.failed and L["The group couldn't be listed. Try again."] or "")
    Style.InkText(page.why, Post.failed and not why and "BAD" or "WARN")
    page.auth:SetShown(auth == true)
    page.flag:SetShown(Post.Leaver())
    fillCard(page)
end

local function lay(page)
    local wide = (page:GetWidth() or 0) + Win.GoalGrowth(page) - Card.W - Win.RAIL_INSET - 2 * Parts.EDGE
    if wide < 200 then wide = 640 end
    page.field = math.floor((wide - 34) / 2) >= 260 and Form.FIELD or 70
    local each = (wide - 3 * GAP) / 4
    for i, b in ipairs(page.styles) do
        b:SetWidth(each)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", page.form, "TOPLEFT", (i - 1) * (each + GAP), -STYLE - 28)
    end
    local e = page.note.lent.On() and page.note.lent.Box()
    if e then e:SetWidth(wide - 38) end
    layFields(page, wide)

    local category = Post.Category()
    local info = Post.Info()
    local choose = info ~= nil and not category.autoChooseActivity
    local group = choose and ask("GetActivityGroupInfo", Post.group or 0) or nil
    page.view.SetLabel(Post.view and Post.view.name or "", 80)
    page.thing:SetShown(choose)
    page.level:SetShown(group ~= nil)
    if group then page.level.SetLabel(levelName(Post.act), 80) end
    page.thing.SetLabel(choose and (group or levelName(Post.act)) or "")
    page.thing:ClearAllPoints()
    page.thing:SetPoint("TOPLEFT", page.view, "TOPRIGHT", GAP, 0)
    if group then page.thing:SetPoint("RIGHT", page.level, "LEFT", -GAP, 0) else page.thing:SetPoint("RIGHT", page.form, "RIGHT", 0, 0) end
    -- A listed group stays what it is.
    for _, b in ipairs({ page.view, page.thing, page.level }) do b.SetOff(Post.edit ~= nil) end
end

-- A listed group shows who signs up instead (Applicants.lua).
local function swap(page, ours)
    page.form:SetShown(ours)
    page.card:SetShown(ours)
    page.mine:SetShown(not ours)
end

local function fillOver(page)
    local wait = Post.waiting == true
    page.over:SetShown(wait)
    page.form:SetAlpha(wait and 0.25 or 1)
end

function Form.Fill(page)
    local listed = Data.Listed()
    page.live = nil
    local ours = not listed or Post.edit ~= nil
    if ours and not page.on and not Post.edit then
        Post.Open(Form.want, Retail.clicked == true)
        page.fresh = true
    end
    Form.want = nil
    page.on = ours and Post.view ~= nil or nil   -- nothing to list yet: it opens again once there is
    swap(page, ours)
    if ours then
        page.name.lent.Give()
        page.note.lent.Give()
        if page.fresh then
            for key, r in pairs(page.fields) do
                if r.box then
                    r.ticked = nil
                    r.box:SetText(Post.need[key] or "")
                end
            end
        end
    else
        page.name.lent.Back()
        page.note.lent.Back()
        page.picker.Shut()
    end
    if not ours then
        page.over:Hide()
        return Retail.Applicants.Fill(page.mine)
    end
    page.title:SetText(Post.edit and L["Change your group"] or START_A_GROUP or L["Start a group"])
    page.go.text:SetText(Post.edit and (DONE_EDITING or L["Done"]) or LIST_GROUP or L["List group"])
    page.go.FitWidth(77)
    for _, h in ipairs(page.heads) do Style.InkText(h, "pop") end
    lay(page)
    if Post.waiting then
        for _, b in ipairs({ page.name, page.note }) do if b.lent.On() then b.lent.Box():ClearFocus() end end
        for _, r in pairs(page.fields) do if r.box then r.box:ClearFocus() end end
    end
    Form.Check(page)
    fillOver(page)
    page.fresh = nil
    page.live = true
end

-- Ways in and out --------------------------------------------------------------------------

-- From a click: "Start your own group" on a page of groups. A quest's or a scenario's is
-- listed there and then.
function Form.Start(view)
    if Data.Listed() then return Retail.ShowPage("group", true) end
    if Post.auto and Groups.WhyStart() == nil then
        Post.SendAuto()
        return Retail.ShowPage("group", true)
    end
    Form.want = view
    Retail.ShowPage("group", true)
    local page = shown()
    local e = page and page.name.lent.On() and page.name.lent.Box()
    if e and e:IsEnabled() then e:SetFocus() end
end

function Form.Edit()
    if not Data.Listed() or not Post.Edit() then return end
    if W.Asking() and W.Asking().key == "lfg:hidden" then W.CloseAsk() end
    local page = shown()
    if page then page.fresh = true end
    if Retail.page ~= "group" or not page then Retail.ShowPage("group") else Form.Fill(page) end
end

function Form.Leave()
    if Post.edit then
        Post.edit = nil
        local page = shown()
        if page then Form.Fill(page) end
        return Form.AskHidden()
    end
    Retail.ShowPage(Retail.last.find or "find:" .. Data.DUNGEONS)
end

-- Words the game hid from others wait for an answer: change them, or keep them.
function Form.AskHidden()
    if not (Data.Listed() and Post.Hidden()) then return end
    -- The game's own question can still be up: one is enough.
    if type(StaticPopup_Visible) == "function" and (StaticPopup_Visible("LFG_LIST_CREATE_CENSOR_WARNING") or StaticPopup_Visible("LFG_LIST_CENSOR_WARNING")) then return end
    W.Ask({ key = "lfg:hidden", text = CENSORED_LFG_EDIT_GROUP or L["Some words of your group are hidden from others. Do you want to change them?"],
        yes = CENSORED_LFG_CREATE_GROUP_EDIT or L["Change"], no = CENSORED_LFG_CREATE_GROUP_DECLINE_EDIT or L["Keep it"],
        onYes = function()
            Retail.Show("group")
            Form.Edit()
        end, onNo = function() ask("ConfirmCensoredActiveEntry") end })
end

Retail.Pages.group = {
    build = build, fill = Form.Fill,
    badge = function() return Retail.Applicants.Badge() end,
    pieces = function(page)
        if page.mine:IsShown() then return { page.mine.strip, page.mine.table.view, page.mine.card } end
        return { page.form, page.card }
    end,
}

-- What the game says --------------------------------------------------------------------------

local again = Win.Soon(shown, Form.Fill)
local check = Win.Soon(shown, function(page) if page.live then Form.Check(page) end end)

DUI.RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE", function()
    Post.Entry()
    if not Data.Listed() and not Post.relisting and W.Asking() and W.Asking().key == "lfg:hidden" then W.CloseAsk() end
    again()
end)
DUI.RegisterEvent("LFG_LIST_ENTRY_CREATION_FAILED", function() Post.Failed(); again() end)
DUI.RegisterEvent("LFG_LIST_AVAILABILITY_UPDATE", again)
DUI.RegisterEvent("PARTY_LEADER_CHANGED", function()
    if Post.edit and not Groups.Leads() then Post.edit = nil end
    again()
end)
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "LFG_LIST_SEARCH_RESULT_UPDATED", "UPDATE_BATTLEFIELD_STATUS", "LFG_UPDATE", "LFG_ROLE_CHECK_UPDATE", "LFG_PROPOSAL_UPDATE",
    "LFG_PROPOSAL_FAILED", "LFG_PROPOSAL_SUCCEEDED", "LFG_PROPOSAL_SHOW", "LFG_QUEUE_STATUS_UPDATE", "LFG_LIST_CENSORED_ACTIVE_ENTRY_UPDATE", "PLAYER_REGEN_ENABLED",
    "PLAYER_SPECIALIZATION_CHANGED", "TRIAL_STATUS_UPDATE" }) do
    DUI.RegisterEvent(event, check)
end
