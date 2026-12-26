-- What is picked, and what the mouse is over, in retail windows whose own marks
-- the look hides. Each fake follows the game's template and changes the pick
-- the way the game's code does.
local stub = require("stub")

local ADDONS = { "Blizzard_PerksProgram", "Blizzard_StableUI", "Blizzard_GarrisonUI", "Blizzard_AccountStore",
    "Blizzard_DelvesDifficultyPicker", "Blizzard_PlayerChoice", "Blizzard_RuneforgeUI", "Blizzard_Collections",
    "Blizzard_ArchaeologyUI", "Blizzard_AuctionHouseUI" }
local YELLOW, WHITE = { 1, 0.82, 0 }, { 1, 1, 1 } -- the game's normal and highlight text
local STORE = "Interface\\Store\\Store-Main"

local function frame(kind, name, parent, w, h)
    local f = CreateFrame(kind, name, parent)
    f:SetSize(w or 300, h or 200)
    return f
end

local function window(name)
    local f = frame("Frame", name, UIParent, 700, 500)
    f:Hide()
    return f
end

local function tex(parent, key, art, hidden)
    local t = parent:CreateTexture(nil, "ARTWORK")
    if string.find(art, "\\", 1, true) then t:SetTexture(art) else t:SetAtlas(art) end
    if key then parent[key] = t end
    if hidden then t:Hide() end
    return t
end

local function words(parent, key, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetText(text)
    fs:SetTextColor(unpack(YELLOW))
    parent[key] = fs
    return fs
end

local function art(b, normal, highlight)
    local n = b:CreateTexture(nil, "BACKGROUND"); n:SetAtlas(normal); n:SetSize(b:GetWidth(), b:GetHeight())
    b.GetNormalTexture = function() return n end
    if highlight then
        local h = b:CreateTexture(nil, "HIGHLIGHT"); h:SetAtlas(highlight)
        b.GetHighlightTexture = function() return h end
    end
    return b
end

local function pass(SK)
    stub.RunOnUpdate(SK.Kit.quietPoller, 0.02); stub.RunTimers()
    for _ = 1, 10 do stub.RunOnUpdate(SK.Kit.walker, 0.02) end
    stub.RunTimers()
end
local function tick(SK) stub.RunOnUpdate(SK.Kit.quietPoller, 0.02); stub.RunTimers() end

-- bare: a whole-screen page, with no window drawn around it.
local function open(build, bare)
    local w
    stub.Load({ game = "retail", skins = true, before = function()
        for _, addon in ipairs(ADDONS) do stub.loadedAddOns[addon] = true end
        w = build()
    end })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    for _, addon in ipairs(ADDONS) do stub.FireEvent("ADDON_LOADED", addon) end
    stub.RunTimers()
    w:Show()
    pass(stub.skins)
    if not bare then T.truthy(stub.skins.Kit.ShellOf(w), "the window is dressed") end
    return stub.skins
end

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function lit(SK, b)
    local r = SK.Kit.RowOf(b)
    T.truthy(r, "dressed as a row")
    return r ~= nil and r.picked == true
end
local function over(SK, b) return SK.Kit.RowOf(b) ~= nil and SK.Kit.RowOf(b).wash ~= nil end

T.test("retail picks: the Trading Post item you look at, and the one under the mouse", function()
    local rows = {}
    local SK = open(function()
        local w = window("PerksProgramFrame")
        for i = 1, 2 do
            local b = frame("Button", nil, w, 340, 48)
            b.ArtContainer = frame("Frame", nil, b, 340, 48)
            tex(b.ArtContainer, "SelectedTexture", "perks-list-active", i ~= 1)
            tex(b.ArtContainer, "HighlightTexture", "perks-list-hover", true)
            b.ContentsContainer = frame("Frame", nil, b, 340, 48)
            tex(b.ContentsContainer, "Icon", "some-item")
            words(b.ContentsContainer, "Label", "Item " .. i)
            -- PerksProgramProductButtonMixin
            function b:SetSelected(on)
                self.ContentsContainer.Label:SetTextColor(unpack(on and WHITE or YELLOW))
                self.ArtContainer.SelectedTexture:SetShown(on)
                self.isSelected = on
            end
            b:SetScript("OnEnter", function(self) self.ContentsContainer.Label:SetTextColor(1, 1, 1) end)
            b:SetScript("OnLeave", function(self)
                if not self.isSelected then self.ContentsContainer.Label:SetTextColor(unpack(YELLOW)) end
            end)
            rows[i] = b
        end
        rows[1].isSelected = true
        return w
    end, true)
    T.truthy(lit(SK, rows[1]), "the first one"); T.falsy(lit(SK, rows[2]))
    T.truthy(over(SK, rows[2]), "answers the mouse")
    rows[1]:SetSelected(false); rows[2]:SetSelected(true); tick(SK)
    T.falsy(lit(SK, rows[1])); T.truthy(lit(SK, rows[2]), "the light follows a click")
    local LABEL = DaylightUI.Style.INK.LABEL
    T.near(select(3, rows[1].ContentsContainer.Label:GetTextColor()), LABEL[3], 0.01, "the old name is tan, not yellow")
    rows[1]:GetScript("OnEnter")(rows[1]); rows[1]:GetScript("OnLeave")(rows[1])
    T.near(select(3, rows[1].ContentsContainer.Label:GetTextColor()), LABEL[3], 0.01, "and after the mouse leaves")
    T.eq(rows[1].ContentsContainer.Icon:GetAlpha(), 1, "the icon stays")
    clean()
end)

T.test("retail picks: the stable's list lights the pet you look at", function()
    local pets = {}
    local SK = open(function()
        local w = window("StableFrame")
        for i = 1, 2 do
            local b = frame("Button", nil, w, 260, 56)
            tex(b, "Background", "pet-list-bg-ferocity-default")
            tex(b, "Selected", "pet-list-bg-ferocity-active", i ~= 1)
            words(b, "Name", "Pet " .. i)
            b.Portrait = frame("Frame", nil, b, 60, 60)
            tex(b.Portrait, "Icon", "a-pet"); tex(b.Portrait, "Border", "pet-list_default-ring")
            pets[i] = b
        end
        return w
    end)
    T.truthy(lit(SK, pets[1])); T.falsy(lit(SK, pets[2])); T.truthy(over(SK, pets[2]))
    T.eq(pets[1].Portrait.Border:GetAlpha(), 1, "its ring stays")
    pets[1].Selected:Hide(); pets[2].Selected:Show(); tick(SK)
    T.falsy(lit(SK, pets[1])); T.truthy(lit(SK, pets[2]))
    clean()
end)

T.test("retail picks: the garrison report's two tabs show which list is open", function()
    local a, b
    local SK = open(function()
        local w = window("GarrisonLandingPage")
        w.Report = frame("Frame", nil, w, 600, 400)
        for i, key in ipairs({ "InProgress", "Available" }) do
            local t = art(frame("Button", nil, w.Report, 205, i == 1 and 36 or 30),
                i == 1 and "GarrLanding-TopTabSelected" or "GarrLanding-TopTabUnselected", "GarrLanding-TopTabHighlight")
            words(t, "Text", key); t:SetFontString(t.Text)
            w.Report[key] = t
        end
        a, b = w.Report.InProgress, w.Report.Available
        return w
    end)
    local TabOf = SK.Kit.TabOf
    T.truthy(TabOf(a) and TabOf(b), "dressed as tabs")
    T.truthy(TabOf(a).picked); T.falsy(TabOf(b).picked)
    -- GarrisonLandingPageReport_SetTab
    a:GetNormalTexture():SetAtlas("GarrLanding-TopTabUnselected"); a:GetHighlightTexture():SetAlpha(1)
    b:GetNormalTexture():SetAtlas("GarrLanding-TopTabSelected"); b:GetHighlightTexture():SetAlpha(0)
    tick(SK)
    T.falsy(TabOf(a).picked); T.truthy(TabOf(b).picked, "the light follows a click")
    T.truthy(SK.Kit.Erased(a:GetHighlightTexture()), "the game's hover art doesn't come back")
    clean()
end)

T.test("retail picks: the architect's table lights its open tab and the picked building", function()
    local tabs, rows = {}, {}
    local SK = open(function()
        local w = window("GarrisonBuildingFrame")
        for i = 1, 2 do
            tabs[i] = art(frame("Button", nil, w, 91, 50), i == 1 and "Garr_ListTab-Select" or "Garr_ListTab", "Garr_ListTab-Highlight")
            words(tabs[i], "Text", "Size " .. i)
            local b = frame("Button", nil, w, 260, 50)
            tex(b, "BG", "Garr_ListButton"); tex(b, "SelectedBG", "Garr_ListButton-Selection", i ~= 1)
            tex(b, "Icon", "a-building"); words(b, "Name", "Building " .. i)
            rows[i] = b
        end
        return w
    end)
    local TabOf = SK.Kit.TabOf
    T.truthy(TabOf(tabs[1]) and TabOf(tabs[1]).picked, "the open tab"); T.falsy(TabOf(tabs[2]) and TabOf(tabs[2]).picked)
    T.truthy(lit(SK, rows[1])); T.falsy(lit(SK, rows[2]))
    tabs[1]:GetNormalTexture():SetAtlas("Garr_ListTab"); tabs[2]:GetNormalTexture():SetAtlas("Garr_ListTab-Select")
    rows[1].SelectedBG:Hide(); rows[2].SelectedBG:Show(); tick(SK)
    T.falsy(TabOf(tabs[1]).picked); T.truthy(TabOf(tabs[2]).picked)
    T.falsy(lit(SK, rows[1])); T.truthy(lit(SK, rows[2]))
    clean()
end)

T.test("retail picks: the Plunderstorm store's open category, and the tick on what you own", function()
    local rows, box, card = {}, nil, nil
    local SK = open(function()
        local w = window("AccountStoreFrame")
        box = frame("Frame", nil, w, 180, 300)
        box.SelectionHighlight = frame("Frame", nil, box, 162, 34); tex(box.SelectionHighlight, "Highlight", STORE)
        local target = frame("Frame", nil, box, 180, 300)
        for i = 1, 2 do
            local b = frame("Button", nil, target, 174, 38)
            tex(b, "Category", STORE); tex(b, "Icon", "a-category"); tex(b, "IconFrame", "category-icon-ring")
            words(b, "Text", "Category " .. i)
            rows[i] = b
        end
        -- AccountStoreCategoryListMixin:SetRowSelectedState moves one highlight about.
        box.SelectionHighlight:SetPoint("CENTER", rows[1], "CENTER", 0, 2)
        card = frame("Button", nil, w, 292, 209)
        card.OwnedCheckmark = frame("Frame", nil, card, 27, 27); tex(card.OwnedCheckmark, "OwnedCheckmark", STORE)
        return w
    end)
    T.truthy(lit(SK, rows[1])); T.falsy(lit(SK, rows[2])); T.truthy(over(SK, rows[2]))
    T.eq(box.SelectionHighlight.Highlight:GetAlpha(), 0, "the game's own mark is gone")
    box.SelectionHighlight:SetPoint("CENTER", rows[2], "CENTER", 0, 2); tick(SK)
    T.falsy(lit(SK, rows[1])); T.truthy(lit(SK, rows[2]))
    box.SelectionHighlight:Hide(); tick(SK)
    T.falsy(lit(SK, rows[2]))
    T.eq(card.OwnedCheckmark.OwnedCheckmark:GetAlpha(), 1, "the tick shows")
    clean()
end)

T.test("retail picks: buttons that are only a picture are never hidden", function()
    local rewards, preview
    open(function()
        local w = window("DelvesDifficultyPickerFrame")
        rewards = art(frame("Button", nil, w, 49, 48), "lair-button-reward")
        preview = art(frame("Button", nil, w, 30, 30), "UI-Frame-Oribos-ExtraButton")
        return w
    end)
    T.eq(rewards:GetNormalTexture():GetAlpha(), 1, "a delve's rewards"); T.eq(preview:GetNormalTexture():GetAlpha(), 1, "a covenant's preview")
    clean()
end)

T.test("retail picks: Runeforge powers and reagents keep their ring and mark", function()
    local power, reagent
    open(function()
        local w = window("RuneforgeFrame")
        power = frame("Button", nil, w, 72, 72)
        tex(power, "Border", "runecarving-menu-power-border"); tex(power, "SelectedTexture", "runecarving-menu-power-selected")
        reagent = frame("Button", nil, w, 40, 40)
        tex(reagent, "StateTexture", "runecarving-menu-reagent-selected")
        return w
    end)
    T.eq(power.Border:GetAlpha(), 1); T.eq(power.SelectedTexture:GetAlpha(), 1); T.eq(reagent.StateTexture:GetAlpha(), 1)
    clean()
end)

-- MainHelpPlateButton: a 64 wide button over the corner where the title now is.
local function help(parent, point, x, y)
    local b = frame("Button", nil, parent, 64, 64)
    b.mainHelpPlateButtonTooltipText = "Help"
    b:SetPoint(point, parent, point, x, y)
    return b
end

local function titled(name, title)
    local w = window(name)
    w.TitleContainer = frame("Frame", nil, w, 600, 20)
    words(w.TitleContainer, "TitleText", title)
    return w
end

T.test("retail picks: help buttons sit after the title in every window, on a page too", function()
    local w, page, mine, right
    local SK = open(function()
        w = titled("CollectionsJournal", "Pets")
        page = frame("Frame", nil, w, 700, 500)
        mine = help(page, "TOPLEFT", 39, 20)
        right = help(page, "TOPRIGHT", 5, 8)
        return w
    end)
    local K = SK.Kit
    local function at()
        local point, rel, relPoint, x, y = mine:GetPoint(1)
        T.eq(mine:GetNumPoints(), 1); T.eq(point, "CENTER"); T.eq(rel, w); T.eq(relPoint, "TOPLEFT"); T.eq(y, -K.HELP_DOWN)
        T.eq(x, K.TITLE_X + w.TitleContainer.TitleText:GetStringWidth() + K.HELP_GAP, "right after the words")
    end
    at()
    T.eq((right:GetPoint(1)), "TOPRIGHT", "one that was never in the way stays")
    -- The window's title changes with the tab.
    w.TitleContainer.TitleText:SetText("A Much Longer Title")
    page:Hide(); tick(SK); page:Show(); pass(SK); pass(SK)
    at()
    clean()
end)
