-- The picked achievement, beside the list: its icon, whose it is and its points, what it
-- asks, the reward (a click previews it), its steps or the stages of its chain, who in
-- the guild earned it, and the buttons: Track, Link and a menu.

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements
local L = DUI.L
local Style = DUI.Style
local Win = DUI.Win

local Detail = {}
ns.Detail = Detail

Detail.W = 296
Detail.LEFT, Detail.TOP = 14, 12
Detail.ICON, Detail.REWARD_ICON = 52, 36
Detail.STEP, Detail.DOT = 19, 7
Detail.BUTTON = 28
Detail.STAGE = 38

local function W() return DUI.Widgets end
local function Rows() return ns.Rows end

local function sub(a)
    local own
    if a.guild then own = GUILD or L["Guild"]
    elseif ns.Data.AccountWide(a) then own = L["Whole warband"]
    else own = L["This character"] end
    local points = ns.Data.ChainPoints(a)
    if points <= 0 then return own end
    return own .. "  ·  " .. string.format(L["%s points"], Rows().Pop(points))
end

-- The name, its icon and whose it is.
local function makeHead(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.art = Rows().Icon(b, Detail.ICON)
    b.art:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.name = Style.Text(b, Style.SIZE.head, "LEFT")
    b.name:SetPoint("LEFT", b.art, "RIGHT", 10, 8)
    b.name:SetWordWrap(true)
    b.name:SetMaxLines(2)
    b.sub = Style.Text(b, Style.SIZE.small, "LEFT")
    b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
    b.sub:SetWordWrap(false)
    Style.InkText(b.sub, "LABEL")
    -- The guild's tabard on one it earned.
    b.tabard = CreateFrame("Frame", nil, b)
    b.tabard:SetSize(26, 26)
    b.tabard:SetPoint("BOTTOMRIGHT", b.art, "BOTTOMRIGHT", 6, -6)
    b.cloth = b.tabard:CreateTexture(nil, "ARTWORK")
    b.cloth:SetAllPoints(b.tabard)
    b.emblem = b.tabard:CreateTexture(nil, "OVERLAY")
    return b
end

local function makeReward(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    Style.Shell(b, { borderPx = 1, flat = true, noBevel = true, cornerPx = 0, shadowPx = 0, shadowAlpha = 0, bgAlpha = 0.27 })
    b.hi = Rows().Fill(b, "BACKGROUND", Win.Parts.HI, 2)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    Win.Parts.ItemIcon(b, Detail.REWARD_ICON)
    b.edge:SetPoint("LEFT", b, "LEFT", 8, 0)
    b.lead = Style.Text(b, Style.SIZE.small, "LEFT")
    b.lead:SetWordWrap(false)
    Style.InkText(b.lead, "LABEL")
    b.name = Style.Text(b, Style.SIZE.body, "LEFT")
    b.name:SetWordWrap(true)
    b.name:SetMaxLines(2)
    b:SetScript("OnEnter", function(self)
        if self.r and self.r.item then
            Win.Parts.Light(self.hi, true)
            Win.Parts.TryOnCursor(self)
            self.Tip(self)
        end
    end)
    b.Tip = Win.Parts.ItemTip(function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.r.item)
        GameTooltip:Show()
        return self.r.link
    end)
    b:SetScript("OnLeave", function(self)
        Win.Parts.Light(self.hi, false)
        Win.Parts.TryOnLeave(self)
        self.UpdateTooltip = nil
        W().HideTooltip()
    end)
    b:SetScript("OnClick", function(self) Detail.Preview(self.r) end)
    return b
end

function Detail.CanPreview(r)
    if not (r and r.item) then return false end
    local look = ns.Data.api("C_Item", "IsDressableItemByID")
    if look and ns.Data.call(look, r.item) then return true end
    return ns.Data.call(ns.Data.api("C_MountJournal", "GetMountFromItem"), r.item) ~= nil
        or ns.Data.call(ns.Data.api("C_PetJournal", "GetPetInfoByItemID"), r.item) ~= nil
end

-- A click: the usual key clicks on an item, else how it looks on you.
function Detail.Preview(r)
    if not (r and r.link) then return end
    if IsModifiedClick() and Win.Parts.ItemClick(r.link) then return end
    if not Detail.CanPreview(r) or type(DressUpLink) ~= "function" then return end
    if DUI.Sound then DUI.Sound.Play("click") end
    -- A closed dressing room can't open in a fight.
    if InCombatLockdown() and not Win.Parts.DressingRoomOpen() then
        return DUI.AfterCombat(function() DUI.SafeCall(DressUpLink, r.link) end, "dressUp")
    end
    DUI.SafeCall(DressUpLink, r.link)
end

local function makeBar(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.bar = W().Bar(b, 4)
    b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.bar:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    return b
end

-- A step: its dot, its words, a bar when it counts. One that is an achievement goes there.
local function makeStep(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    b.hi = Rows().Fill(b, "BACKGROUND", Win.Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetTexture(DUI.MEDIA .. "shape-circle.png")
    b.dot:SetSize(Detail.DOT, Detail.DOT)
    b.dot:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -6)
    b.text = Style.Text(b, Style.SIZE.small, "LEFT")
    b.text:SetPoint("TOPLEFT", b, "TOPLEFT", Detail.DOT + 7, -3)
    b.text:SetWordWrap(true)
    b.count = Style.Text(b, Style.SIZE.small, "RIGHT")
    b.count:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, -3)
    b.bar = W().Bar(b, 3)
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", Detail.DOT + 7, 3)
    b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 3)
    b:SetScript("OnEnter", function(self)
        if not self.meta then return end
        Win.Parts.Light(self.hi, true)
        Rows().Tip(self, self.meta)
    end)
    b:SetScript("OnLeave", function(self)
        Win.Parts.Light(self.hi, false)
        W().HideTooltip()
    end)
    b:SetScript("OnClick", function(self)
        if not self.meta or Rows().Modified(self.meta.id) then return end
        if DUI.Sound then DUI.Sound.Play("click") end
        self.view.Jump(self.meta.id)
    end)
    return b
end

-- One stage of a finished chain: icon, name, points; its hover says the rest.
local function makeStage(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp")
    b.hi = Rows().Fill(b, "BACKGROUND", Win.Parts.HI)
    b.hi:SetAllPoints(b)
    b.hi:Hide()
    b.art = Rows().Icon(b, 28)
    b.art:SetPoint("LEFT", b, "LEFT", 1, 0)
    b.points = Style.Text(b, Style.SIZE.body, "RIGHT")
    b.points:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.name = Style.Text(b, Style.SIZE.small, "LEFT")
    b.name:SetPoint("LEFT", b.art, "RIGHT", 10, 0)
    b.name:SetPoint("RIGHT", b.points, "LEFT", -8, 0)
    b.name:SetWordWrap(false)
    b:SetScript("OnEnter", function(self)
        Win.Parts.Light(self.hi, true)
        Rows().Tip(self, self.a, true)
    end)
    b:SetScript("OnLeave", function(self)
        Win.Parts.Light(self.hi, false)
        W().HideTooltip()
    end)
    b:SetScript("OnClick", function(self) Rows().Modified(self.a.id) end)
    return b
end

local function makeBack(parent)
    local b = CreateFrame("Frame", nil, parent)
    b.link = W().Link(b, Style.SIZE.small)
    b.link:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.link:SetScript("OnClick", function() b.view.Back() end)
    return b
end

-- The column on page, for view (its Jump and Back). d.Fill(achievement | nil, keep)
function Detail.New(page, view)
    local d = CreateFrame("Frame", nil, page)
    d:SetWidth(Detail.W)
    d:SetPoint("TOPRIGHT", page, "TOPRIGHT", -Win.EDGE, 0)
    d:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -Win.EDGE, 0)
    d.rule = Win.Parts.Rule(d, true)
    d.rule:SetPoint("TOPLEFT", d, "TOPLEFT", 0, 0)
    d.rule:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 0, 14)
    local body = CreateFrame("Frame", nil, d)
    body:SetPoint("TOPLEFT", d, "TOPLEFT", Detail.LEFT, 0)
    body:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", 0, 0)
    d.stack = Win.Parts.Stack(body, { side = 0, top = Detail.TOP, bottom = 14 + Detail.BUTTON + 10 })
    d.stack.wide = Detail.W - Detail.LEFT

    d.more = W().Button(d, "", Detail.BUTTON)
    d.more.text:SetText("•••")
    d.more:SetSize(42, Detail.BUTTON)
    d.more:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", 0, 14)
    d.more:SetScript("OnClick", function(self) if d.a then Rows().Menu(self, d.a) end end)
    d.link = W().Button(d, L["Link"], Detail.BUTTON)
    d.link:SetWidth(50)
    d.link:SetPoint("RIGHT", d.more, "LEFT", -10, 0)
    d.link:SetScript("OnClick", function(self) if d.a then ns.Data.Share(d.a.id, self) end end)
    d.track = W().Button(d, "", Detail.BUTTON)
    d.track:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", Detail.LEFT, 14)
    d.track:SetPoint("RIGHT", d.link, "LEFT", -10, 0)
    d.track:SetScript("OnClick", function() if d.a and not d.track.off then ns.Data.ToggleTracked(d.a.id) end end)
    d.track:HookScript("OnEnter", function(self)
        if self.off or not d.a then return end
        W().Tooltip(self, self.text:GetText(), ns.Data.Tracked(d.a.id) and (UNTRACK_ACHIEVEMENT_TOOLTIP or L["Take it off your tracker."])
            or TRACK_ACHIEVEMENT_TOOLTIP or L["Show its steps on your tracker."])
    end)
    d.track:HookScript("OnLeave", function() W().HideTooltip() end)

    function d.Buttons()
        local a = d.a
        for _, b in ipairs({ d.track, d.link, d.more }) do b:SetShown(a ~= nil) end
        if not a then return end
        local on, can = ns.Data.Tracked(a.id), ns.Data.Trackable(a)
        DUI.Motion.Swap(d.track.text, on and L["Stop tracking"] or a.done and not can and L["Earned"] or L["Track"])
        Win.Parts.Tone(d.track, not on and can and "main" or nil)
        d.track.SetOff(not (can or on))
        d.track:SetShown(ns.Data.CanTrack())
    end

    local function steps(s, a)
        local list = ns.Data.Steps(a.id)
        local rep, met = nil, nil
        if not a.done then rep, met = ns.Data.GuildRep(a.id) end
        if rep then s:Text(rep, { size = Style.SIZE.small, color = met and Style.INK.GOOD or Style.INK.BAD, gap = 10 }) end
        if #list == 0 then return end
        local done = 0
        for _, st in ipairs(list) do if st.done then done = done + 1 end end
        local one = #list == 1 and list[1]
        local value = Rows().Pop(done) .. " / " .. #list
        if one and one.need then value = one.words or (Rows().Pop(ns.Data.Big(one.have)) .. " / " .. ns.Data.Big(one.need)) end
        s:Section(L["Steps"], { value = value })
        if #list > 1 then
            local bar = s:Piece("bar", makeBar, 4, 8, "bar").bar
            W().BarAccent(bar)
            Style.SetBarValue(bar, done / #list, d.barFor ~= a.id)
        end
        d.barFor = a.id
        for i, st in ipairs(list) do
            local b = s:Piece("step", makeStep, Detail.STEP, i == 1 and 8 or 0, "step:" .. a.id .. ":" .. i)
            b.view, b.meta = view, st.meta
            b:EnableMouse(st.meta ~= nil)
            local c = st.done and Style.INK.GOOD or Style.INK.LABEL
            DUI.Palette.Paint(b.dot, "SetVertexColor", st.done and Style.INK.GOOD or Style.BAND_LIT, 1)
            DUI.Palette.Paint(b.text, "SetTextColor", c, 1)
            DUI.Palette.Paint(b.count, "SetTextColor", c, 1)
            local count = st.need and (st.words or (ns.Data.Big(st.have) .. " / " .. ns.Data.Big(st.need))) or ""
            -- A counted step without words of its own has only its count.
            local words = st.text ~= "" and st.text or count
            b.count:SetText(words ~= count and count or "")
            local cw = b.count:GetStringWidth()
            cw = words ~= count and count ~= "" and type(cw) == "number" and cw + 8 or 0
            b.text:SetWidth(s:Width() - Detail.DOT - 7 - cw)
            b.text:SetText(words)
            local h = b.text:GetStringHeight()
            h = math.max(Detail.STEP, (type(h) == "number" and math.ceil(h) or 13) + 6)
            b.bar:SetShown(st.need ~= nil)
            if st.need then
                h = h + 5
                W().BarAccent(b.bar)
                Style.SetBarValue(b.bar, st.have / st.need, b.barFor ~= a.id)
            end
            b.barFor = a.id
            s:Grow(b, h)
        end
    end

    local function stages(s, list)
        s:Section(L["Stages"], { value = Rows().Pop(#list) })
        for i, a in ipairs(list) do
            local b = s:Piece("stage", makeStage, Detail.STAGE, i == 1 and 6 or 0, "stage:" .. a.id)
            b.a = a
            b.art.Set(a.icon, true)
            b.name:SetText(a.name)
            b.points:SetText(a.points > 0 and Rows().Pop(a.points) or "")
        end
    end

    function d.Fill(a, keep)
        local same = a and d.a and d.a.id == a.id
        d.a = a
        d.Buttons()
        local s = d.stack
        local at = keep and same and s:Scrolled()
        s:Begin()
        if not a then return s:End() end
        if view.Before() then
            local b = s:Piece("back", makeBack, 20, 0, "back")
            b.view = view
            b.link.SetLabel(string.format(L["< Back to %s"], view.Before()))
        end
        local h = s:Piece("head", makeHead, Detail.ICON + 2, 6, "head")
        h.art.Set(a.icon, true)
        h.name:SetWidth(s:Width() - Detail.ICON - 11)
        h.sub:SetWidth(s:Width() - Detail.ICON - 11)
        h.name:SetText(a.name)
        h.sub:SetText(sub(a))
        h.tabard:SetShown(a.guild and a.done)
        if a.guild and a.done then DUI.Guild.Window.Tabard(h.cloth, h.emblem) end
        if a.text ~= "" then s:Text(a.text, { gap = 10 }) end
        local date = a.done and ns.Data.Date(a)
        if date then s:Text(string.format(L["Earned %s"], date), { size = Style.SIZE.small, color = Style.INK.GOOD, gap = 6 }) end
        if a.done and not a.mine and not a.guild and type(a.by) == "string" and a.by ~= "" then
            s:Text(string.format(L["Earned by %s, not by this character"], a.by), { size = Style.SIZE.small, color = Style.INK.LABEL, gap = 4 })
        end
        local r = ns.Data.Reward(a)
        if r then
            local b = s:Piece("reward", makeReward, Detail.REWARD_ICON + 16, 10, "reward")
            b.r = r
            b.edge:SetShown(r.item ~= nil)
            b.well:SetShown(r.item ~= nil)
            b.icon:SetShown(r.item ~= nil)
            local x = r.item and Detail.REWARD_ICON + 20 or 12
            b.name:ClearAllPoints()
            b.name:SetPoint("TOPLEFT", b, "LEFT", x, 1)
            b.name:SetPoint("RIGHT", b, "RIGHT", -8, 0)
            b.lead:ClearAllPoints()
            b.lead:SetPoint("BOTTOMLEFT", b, "LEFT", x, 3)
            b.lead:SetText(Detail.CanPreview(r) and L["Reward  ·  click to preview"] or r.tag)
            b.name:SetText(r.name or r.words)
            if r.item then
                Win.Parts.FitItemIcon(b)
                b.name:SetTextColor(Win.Parts.SetItemIcon(b, r.icon, r.quality))
            else Style.InkText(b.name, "WARN") end
            d.waits = r.item and not r.name and r.item or nil
        else
            d.waits = nil
        end
        local list = ns.Data.Stages(a)
        if list then stages(s, list) else steps(s, a) end
        local names = ns.Data.Members(a)
        if names then
            s:Section(GUILD_ACHIEVEMENT_EARNED_BY or L["Earned by"], { value = Rows().Pop(#names) })
            s:Text(table.concat(names, ", "), { size = Style.SIZE.small, color = Style.INK.LABEL, gap = 8 })
        end
        s:End()
        if at then s:ScrollTo(at) end
    end
    return d
end
