-- The inspected player's talents on retail: class, hero and spec trees as the talents
-- window lays them out (Book/RetailPage.lua), read-only, with a search, their three
-- PvP talents and their loadout's code to copy. Talents.lua hands over here.

local _, DUI = ...
DUI.Inspect = DUI.Inspect or {}
local ns = DUI.Inspect
if not DUI.IS_RETAIL then ns.RetailTalents = false; return end   -- false, not missing: Module.lua lists it
local L = DUI.L
local Style = DUI.Style
local W = DUI.Widgets
local secret = DUI.IsSecret

local Page = {}
ns.RetailTalents = Page

Page.MARGIN = 20       -- kept free round the window on a small screen
Page.SLOTS = 3
Page.SLOT, Page.SLOT_GAP = 28, 6

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return select(2, DUI.SafeReturn(fn, ...))
end

local function book() return DUI.Book end

-- The talents window's own size, smaller where it wouldn't fit beside the stats panel.
function Page.Size()
    local R = book().RetailPage
    local f = ns.Window.frame
    local s = f and f:GetScale() or 1
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if type(sw) ~= "number" or type(sh) ~= "number" or sw <= 0 or sh <= 0 or not s or s <= 0 then return R.W, R.H end
    local k = math.min(1, (sw / s - 2 * Page.MARGIN - (f and f.sideW or 0)) / R.W, (sh / s - 2 * Page.MARGIN) / R.H)
    return math.floor(R.W * k), math.floor(R.H * k)
end

-- ---------------------------------------------------------------------
-- Their PvP talents
-- ---------------------------------------------------------------------

-- The talent in a slot (1-3) as { id, name, icon }, or nil for an empty one.
function Page.PvpTalent(i)
    local S, unit = C_SpecializationInfo, ns.Window.unit
    if not unit or type(S) ~= "table" then return nil end
    local id = call(S.GetInspectSelectedPvpTalent, unit, i)
    if secret(id) or type(id) ~= "number" or id <= 0 then return nil end
    local t = call(S.GetPvpTalentInfo, id)
    if type(t) ~= "table" then return { id = id } end
    return { id = id, name = t.name, icon = t.icon }
end

local function slotTip(b)
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if b.talent then
        GameTooltip:SetPvpTalent(b.talent.id, true)
        GameTooltip:Show()
    else
        W.Tooltip(b, PVP_TALENT_SLOT or L["PvP talent slot"], TALENT_NOT_SELECTED or L["Talent not selected."])
    end
end

-- One of their PvP talents, for this page's strip and the PvP page.
function Page.MakeSlot(strip, i, size)
    local b = CreateFrame("Button", nil, strip)
    b:SetSize(size, size)
    b.rim = b:CreateTexture(nil, "BACKGROUND")
    b.rim:SetAllPoints(b)
    b.bg = b:CreateTexture(nil, "BORDER")
    b.bg:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
    b.bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
    b.bg:SetColorTexture(Style.Warm(0.05, 0.05, 0.055, 1))
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b.bg)
    Style.CropIcon(b.icon)
    b:SetScript("OnEnter", slotTip)
    b:SetScript("OnLeave", function() W.HideTooltip(); if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnClick", function(self)
        if not (self.talent and type(IsModifiedClick) == "function" and IsModifiedClick("CHATLINK")) then return end
        local text = call(GetPvpTalentLink, self.talent.id)
        if text then DUI.InsertLink(text) end
    end)
    DUI.Pad.MakeStop(b)
    b.index = i
    return b
end

local function buildSlots(page)
    local strip = CreateFrame("Frame", nil, page)
    page.pvp = strip
    strip.label = Style.Text(strip, Style.SIZE.small, "LEFT")
    strip.label:SetPoint("LEFT", strip, "LEFT", 0, 0)
    strip.label:SetText(PVP or L["PvP"])
    Style.InkText(strip.label, "LABEL")
    strip.slots = {}
    for i = 1, Page.SLOTS do
        local b = Page.MakeSlot(strip, i, Page.SLOT)
        b:SetPoint("LEFT", i == 1 and strip.label or strip.slots[i - 1], "RIGHT", i == 1 and 10 or Page.SLOT_GAP, 0)
        strip.slots[i] = b
    end
    strip:SetSize(200, Page.SLOT)
end

function Page.FillSlots(slots)
    local T = book().Talents
    for i, b in ipairs(slots) do
        b.talent = Page.PvpTalent(i)
        b.icon:SetTexture(b.talent and b.talent.icon or nil)
        b.icon:SetShown(b.talent ~= nil)
        local c = b.talent and T.FULL or T.LOCKED
        b.rim:SetColorTexture(c[1], c[2], c[3], 1)
        b:SetAlpha(b.talent and 1 or 0.5)
        if GameTooltip and GameTooltip:IsOwned(b) then slotTip(b) end
    end
end

-- ---------------------------------------------------------------------
-- Copy, search, and the pieces of the hero panel that belong to someone else
-- ---------------------------------------------------------------------

-- Their loadout as the game writes it. The clipboard itself is closed to addons,
-- so the code sits selected in a box.
function Page.Copy()
    local unit = ns.Window.unit
    local text = unit and type(C_Traits) == "table" and call(C_Traits.GenerateInspectImportString, unit) or nil
    if secret(text) or type(text) ~= "string" or text == "" then return end
    W.Ask({ key = "inspectLoadout", text = L["Press Ctrl+C to copy their loadout"], yes = CLOSE or L["Close"], no = false,
        input = { initial = text, locked = true } })
end

function Page.Search(page, text)
    local R, T = book().RetailPage, book().Talents
    local want = type(text) == "string" and text ~= "" and string.lower(text) or nil
    for _, box in ipairs(page.trees) do
        for _, b in ipairs(box.tiles) do
            if b.node then
                local hit = want and R.Matches(b.node, want)
                b.hit = hit or nil
                b.dim = (want and not hit) or nil
                T.PaintTile(b)
            end
        end
    end
end

local function heroTip(b)
    local data = b.theirs
    for _, hero in ipairs(data and data.heroes or {}) do
        if hero.active then
            local Tips = DUI.Tips
            GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
            Tips.Clear()
            Tips.Title(hero.name)
            if type(hero.desc) == "string" and hero.desc ~= "" then Tips.Text(hero.desc) end
            Tips.Flush(GameTooltip)
            GameTooltip:Show()
        end
    end
end

-- The layout draws the player's own class icon and a hero button that opens the
-- player's own picker: here both are the inspected player's, and nothing opens.
local function makeTheirs(page, data, token)
    for _, box in ipairs(page.trees) do
        if box:IsShown() and box.tree and box.tree.kind == "class" then
            local file, l, r, t, b
            if token and DUI.ClassIcon then file, l, r, t, b = DUI.ClassIcon(token) end
            if not file and token then file = DUI.MEDIA .. "class\\" .. string.lower(token) .. ".tga" end
            box.icon:SetShown(file ~= nil)
            if file then
                box.icon:SetTexture(file)
                box.icon:SetTexCoord(l or 0, r or 1, t or 0, b or 1)
            end
        end
        local b = box.hero and box.hero.button
        if b then
            b.theirs = data
            if not b.quiet then
                b.quiet = true
                b:SetScript("OnClick", nil)
                b:SetScript("OnEnter", heroTip)
                b:SetScript("OnLeave", function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
            end
        end
    end
end

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

function Page.Build(page)
    local T = book().Talents
    local foot = CreateFrame("Frame", nil, page)
    page.foot = foot
    foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", T.EDGE + 4, 12)
    foot:SetSize(600, 28)
    foot.line = DUI.Win.Parts.Rule(foot)
    foot.line:SetPoint("TOPLEFT", foot, "TOPLEFT", -4, 10)
    foot.line:SetPoint("TOPRIGHT", foot, "TOPRIGHT", 4, 10)
    page.split:SetParent(foot)
    page.split:ClearAllPoints()
    page.split:SetPoint("LEFT", foot, "LEFT", 0, 0)
    page.copy = W.Button(foot, TALENT_FRAME_INSPECT_COPY_BUTTON_TEXT or L["Copy loadout code"], 28)
    page.copy:SetPoint("RIGHT", foot, "RIGHT", 4, 0)
    page.copy:SetScript("OnClick", Page.Copy)
    page.search = W.Input(page, { height = 24, search = true, hint = SEARCH or L["Search"],
        onChange = function(text) Page.Search(page, text) end })
    page.search:SetWidth(180)
    page.search:SetPoint("TOPRIGHT", page, "TOPRIGHT", -T.EDGE, -10)
    buildSlots(page)
    page.pvp:SetPoint("TOPLEFT", page, "TOPLEFT", T.EDGE + 4, -10)
end

function Page.ShowTools(page, on)
    for _, f in ipairs({ page.foot, page.search, page.pvp }) do f:SetShown(on) end
end

-- Lays out and draws their trees. The points line is Talents.lua's.
function Page.Draw(page, data, token)
    local T, R = book().Talents, book().RetailPage
    for i = 1, #data.trees do
        local box = page.trees[i]
        if not box then
            box = T.MakeTree(page)
            box.grid.straight = true
            page.trees[i] = box
        end
        box.readOnly, box.token = true, token
    end
    local w, h = Page.Size()
    R.Layout(page, data, w, h)
    makeTheirs(page, data, token)
    Page.FillSlots(page.pvp.slots)
    page.copy.FitWidth()
    Page.ShowTools(page, true)
    Page.Search(page, page.search:GetText() or "")
    R.Filled()
end

function Page.Fill(page) Page.FillSlots(page.pvp.slots) end

function Page.Pieces(page)
    local out = { page.pvp, page.search }
    for _, box in ipairs(page.trees) do if box:IsShown() then out[#out + 1] = box end end
    out[#out + 1] = page.foot
    return out
end
