-- A fake Hekili Forever (0.12.1) for the Hekili skin. It builds displays the
-- way the real one does, field for field where the skin reads them:
-- Hekili:CreateDisplay(id) makes HekiliDisplay<id> and runs its style's Build,
-- which leaves the buttons in d.Buttons. Classic (UI/Styles/Classic.lua
-- CreateButton): Hekili_<id>_B<i>, Texture on all of the button, a Cooldown on
-- all of it, a BackdropTemplate border shown again on every build, text set
-- with SetFont. Timeline (UI/Styles/Timeline.lua newCell, Build): cells
-- Hekili_<id>_TL<i>, a Border texture, the now cell round (Mask), its geometry
-- in d.styleFrames.timeline, Clear hides every piece and sets T.cleared.
--
--     local HW = require("hekiliworld")
--     HW.Install({ main = "classic" })   -- inside stub.Load's before, or after
--     HW.Publish("main", 136048)         -- a new top pick

local stub = require("stub")

local HW = {}

local SLOTS = 5

local function font(fs, size)
    fs:SetFont("Fonts\\FRIZQT__.TTF", size, "OUTLINE")
end

local function classicButton(d, id, i)
    local name = "Hekili_" .. id .. "_B" .. i
    local b = _G[name] or CreateFrame("Button", name, d)
    b:SetSize(50, 50)
    b:ClearAllPoints()
    b:SetPoint("LEFT", d, "LEFT", (i - 1) * 55, 0)
    if not b.Texture then
        b.Texture = b:CreateTexture(nil, "ARTWORK")
        b.Texture:SetTexture(136048)
        b.Texture:SetAllPoints(b)
    end
    for _, k in ipairs({ "Caption", "Label", "Keybinding", "Targets", "DelayText" }) do
        b[k] = b[k] or b:CreateFontString(name .. "_" .. k, "OVERLAY")
        font(b[k], 12)
    end
    b.Keybinding:SetText(i == 1 and "Q" or "E")
    if not b.Cooldown then
        b.Cooldown = CreateFrame("Cooldown", name .. "_Cooldown", b, "CooldownFrameTemplate")
    end
    b.Cooldown:ClearAllPoints()
    b.Cooldown:SetAllPoints(b)
    b.Cooldown:SetFrameLevel(b:GetFrameLevel() + 1)
    b.Backdrop = b.Backdrop or CreateFrame("Frame", name .. "_Backdrop", b)
    b.Backdrop:SetAllPoints(b)
    b.Backdrop:SetAlpha(1)
    b.Backdrop:Show()
    return b
end

local function timelineCell(d, T, id, i)
    local name = "Hekili_" .. id .. "_TL" .. i
    local b = CreateFrame("Button", name, d)
    b.Border = b:CreateTexture(nil, "BACKGROUND")
    b.Texture = b:CreateTexture(nil, "ARTWORK")
    b.Texture:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.Texture:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    b.Texture:SetTexture(136048)
    if i == 1 then
        b.Mask = b:CreateMaskTexture()
        b.Mask:SetAllPoints(b)
        b.Texture:AddMaskTexture(b.Mask)
        b.Ring = b:CreateTexture(nil, "BACKGROUND", nil, 1)
        b.round = true
    end
    if i <= 2 then
        b.Cooldown = CreateFrame("Cooldown", name .. "_Cooldown", b, "CooldownFrameTemplate")
        b.Cooldown:SetAllPoints(b)
    end
    b.Eta = b:CreateFontString(name .. "_ETA", "OVERLAY")
    b.Keybinding = b:CreateFontString(name .. "_KB", "OVERLAY")
    b.Caption = b:CreateFontString(name .. "_Caption", "OVERLAY")
    font(b.Eta, 16)
    font(b.Keybinding, 12)
    font(b.Caption, 12)
    T.widgets[#T.widgets + 1] = b
    return b
end

local function buildTimeline(d, id)
    local T = d.styleFrames.timeline
    if not T then
        T = { widgets = {}, cells = {}, ticks = {}, d = d }
        d.styleFrames.timeline = T
        for i = 1, SLOTS do T.cells[i] = timelineCell(d, T, id, i) end
        T.base = d:CreateTexture(nil, "ARTWORK")
        for k = 1, 31 do T.ticks[k] = d:CreateTexture(nil, "ARTWORK") end
    end
    local tl = HW.conf(id).timeline
    T.s, T.pt, T.sx = 1, "TOPLEFT", 1
    local nextX = tl.nowSize + tl.gap
    T.laneX0 = nextX + tl.nextSize + tl.gap + tl.laneIconSize / 2
    T.laneLength = tl.horizon * tl.pxPerSec
    T.laneTop = (math.max(tl.nowSize, tl.nextSize, tl.laneHeight) - tl.laneHeight) / 2
    d:SetSize(T.laneX0 + T.laneLength + tl.laneIconSize / 2, tl.laneHeight)
    for i, b in ipairs(T.cells) do
        local size = i == 1 and tl.nowSize or (i == 2 and tl.nextSize or tl.laneIconSize)
        b:SetSize(size, size)
        b.Border:SetPoint("TOPLEFT", b, "TOPLEFT", -1, 1)
        b.Border:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 1, -1)
        b.Border:SetShown(true)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", d, "TOPLEFT", i == 1 and 0 or (i == 2 and nextX or T.laneX0 + (i - 3) * 30), 0)
    end
    T.base:SetColorTexture(1, 1, 1, 1)
    for _, t in ipairs(T.ticks) do t:SetColorTexture(1, 1, 1, 1) end
    T.cleared = false
    return T.cells
end

local function buildClassic(d, id)
    d.styleFrames.classic = d.styleFrames.classic or {}
    local list = {}
    for i = 1, HW.conf(id).numIcons do
        local b = classicButton(d, id, i)
        d.styleFrames.classic[i] = b
        list[i] = b
    end
    d:SetSize(#list * 55, 50)
    return list
end

function HW.conf(id)
    return _G.Hekili.DB.profile.displays[id]
end

-- styles: display id -> "classic" | "timeline"
function HW.Install(styles)
    stub.installedAddOns.Hekili = true
    stub.loadedAddOns.Hekili = true
    local displays = {}
    for id, style in pairs(styles or { main = "classic" }) do
        displays[id] = { style = style, numIcons = 4, timeline = {
            nowSize = 48, nextSize = 48, gap = 12, laneIconSize = 20, laneHeight = 56, horizon = 10, pxPerSec = 24,
        } }
    end
    local H = { DB = { profile = { displays = displays } }, built = 0 }
    _G.Hekili = H
    function H:CreateDisplay(id)
        local conf = self.DB.profile.displays[id]
        local d = _G["HekiliDisplay" .. id] or CreateFrame("Frame", "HekiliDisplay" .. id, UIParent)
        d.id = id
        d:SetPoint("CENTER")
        d.styleFrames = d.styleFrames or {}
        if d.style and d.style ~= conf.style then HW.Clear(id) end
        d.style = conf.style
        d.Buttons = conf.style == "timeline" and buildTimeline(d, id) or buildClassic(d, id)
        for _, b in ipairs(d.Buttons) do b:Show() end
        self.built = self.built + 1
    end
    function H:BuildUI()
        local f = _G.HekiliNotification or CreateFrame("Frame", "HekiliNotification", UIParent)
        f.Text = f.Text or f:CreateFontString("HekiliNotificationText", "OVERLAY")
        font(f.Text, 20)
        for id in pairs(self.DB.profile.displays) do self:CreateDisplay(id) end
    end
    H:BuildUI()
    stub.FireEvent("ADDON_LOADED", "Hekili")
    stub.RunTimers()
    return H
end

-- What the style's Clear does: its pieces hide (a blank publish, a style switch).
function HW.Clear(id)
    local d = _G["HekiliDisplay" .. id]
    if d.style == "timeline" then
        local T = d.styleFrames.timeline
        for _, w in ipairs(T.widgets) do w:Hide() end
        T.cleared = true
    else
        for _, b in ipairs(d.styleFrames.classic or {}) do b:Hide() end
    end
end

-- A publish: the top pick's icon changes (Draw's SetRecTexture), the timeline shows again.
function HW.Publish(id, texture)
    local d = _G["HekiliDisplay" .. id]
    if d.style == "timeline" then
        local T = d.styleFrames.timeline
        for _, w in ipairs(T.widgets) do w:Show() end
        T.cleared = false
    end
    d.Buttons[1].Texture:SetTexture(texture)
end

return HW
