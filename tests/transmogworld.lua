-- Retail's transmog window: its outfit list, the Show Equipped Gear button and the
-- two choices over the appearances. The outfit rows run the game's own
-- Blizzard_TransmogTemplates.lua; the frames are laid out as its XML has them.
local stub = require("stub")
local Blizz = require("blizzard")

local TW = { viewed = 1, active = nil, locked = nil, event = false }

local function tex(f, key, atlas, layer, size, hidden)
    local t = f:CreateTexture(nil, layer or "BACKGROUND")
    if atlas then t:SetAtlas(atlas) end
    if size then t:SetSize(size[1], size[2]); t:SetPoint("CENTER", f, "CENTER", 0, 0) else t:SetAllPoints(f) end
    if hidden then t:Hide() end
    if key then f[key] = t end
    return t
end

local function text(f, key, words, x)
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("LEFT", f, "LEFT", x or 0, 0)
    fs:SetText(words)
    fs:SetTextColor(1, 0.82, 0)
    -- The client takes the color of a font object given to a text.
    function fs:SetFontObject(o)
        self.__fontObject = o
        if o == "GameFontHighlight" then self:SetTextColor(1, 1, 1) else self:SetTextColor(1, 0.82, 0) end
    end
    f[key] = fs
    return fs
end

local function button(parent, key, w, h, normal)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    if normal then
        local face, hover = tex(b, "NormalTexture", normal), tex(b, "HighlightTexture", normal, "HIGHLIGHT")
        b.GetNormalTexture = function() return face end
        b.GetHighlightTexture = function() return hover end
    end
    if key then parent[key] = b end
    return b
end

local function overlayLocked(f)
    local o = CreateFrame("Frame", nil, f)
    o:SetSize(36, 36); o:SetPoint("CENTER", f, "CENTER", 0, 0); o:Hide()
    o.ShowAutoCastEnabled = function() end
    f.OverlayLocked = o
end

-- TransmogOutfitEntryTemplate
local function entry(parent, data)
    local e = CreateFrame("Frame", nil, parent)
    e:SetSize(270, 45)
    for k, v in pairs(TW.game.G.TransmogOutfitEntryMixin) do e[k] = v end
    e.GetElementData = function() return data end
    local icon = button(e, "OutfitIcon", 45, 45)
    icon:SetPoint("LEFT", e, "LEFT", 5, 0)
    tex(icon, "Icon", nil, "BACKGROUND", { 36, 36 })
    tex(icon, "Border", "transmog-outfit-spellframe", "BACKGROUND", { 45, 45 })
    tex(icon, "OverlayActive", "transmog-outfit-spellframe-active", "OVERLAY", { 45, 45 }, true)
    icon.Cooldown = CreateFrame("Cooldown", nil, icon)
    overlayLocked(icon)
    local hover = tex(icon, "HighlightTexture", "transmog-outfit-spellframe", "HIGHLIGHT")
    icon.GetHighlightTexture = function() return hover end
    local b = button(e, "OutfitButton", 208, 43, "transmog-outfit-card")
    b:SetPoint("LEFT", icon, "RIGHT", 3, 0)
    tex(b, "Selected", "transmog-outfit-card-selected", "OVERLAY", nil, true)
    tex(b, "SelectedPurple", "transmog-outfit-card-selected-purple", "OVERLAY"):SetAlpha(0)
    tex(b, "Glow", "transmog-outfit-card-lineGlw", "OVERLAY", { 215, 50 }):SetAlpha(0)
    tex(b, "GlowPurple", "transmog-outfit-card-lineGlw-purple", "OVERLAY", { 215, 50 }):SetAlpha(0)
    local words = CreateFrame("Frame", nil, b)
    words:SetSize(188, 43); words:SetPoint("LEFT", b, "LEFT", 12, 0)
    words.Layout = function() end
    b.TextContent = words
    text(words, "Name", data.name)
    text(words, "SituationInfo", "")
    TW.game.Run(function() e:OnLoad(); e:Init(data) end)
    return e
end

-- DisplayTypeButtonTemplate and TransmogWardrobeItemsMixin's SetDisplayTypeButtonState.
local function choice(parent, key, words, x)
    local b = button(parent, key, 188, 36, "common-button-tertiary-normal")
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -80)
    tex(b, "StateTexture", "common-button-tertiary-depressed-normal-purple", "OVERLAY", nil, true)
    text(b, "Text", words, 30)
    local i = CreateFrame("Frame", nil, b)
    i:SetSize(40, 40); i:SetPoint("LEFT", b, "LEFT", -15, 1)
    tex(i, "Icon", "transmog-appearance-unassigned-head", "ARTWORK")
    tex(i, "Border", "transmog-appearance-circframe", "OVERLAY")
    b.IconFrame = i
    return b
end

function TW.Choose(b)
    for _, c in ipairs({ TW.unassigned, TW.equipped }) do
        local on = c == b
        c:GetNormalTexture():SetAtlas(on and "common-button-tertiary-depressed-normal" or "common-button-tertiary-normal")
        c.Text:SetFontObject(on and "GameFontHighlight" or "GameFontNormal")
        c.StateTexture:SetShown(on)
        c:SetEnabled(not on)
    end
end

function TW.Install()
    TW.viewed, TW.active, TW.locked, TW.event = 1, 2, nil, false
    TW.game = Blizz.Game()
    TW.game.Space("C_TransmogOutfitInfo", {
        GetActiveOutfitID = function() return TW.active end,
        IsLockedOutfit = function(id) return id == TW.locked end,
        InTransmogEvent = function() return TW.event end,
        GetCurrentlyViewedOutfitID = function() return TW.viewed end,
        IsEquippedGearOutfitDisplayed = function() return TW.active == nil end,
    })
    TW.game.Load("Blizzard_TransmogTemplates.lua")

    local f = CreateFrame("Frame", "TransmogFrame", UIParent)
    f:SetSize(960, 520); f:SetPoint("CENTER", UIParent, "CENTER", 0, 0); f:Hide()
    f.TitleContainer = CreateFrame("Frame", nil, f)
    text(f.TitleContainer, "TitleText", "Transmogrify")
    local help = button(f, "HelpPlateButton", 64, 64)
    help:SetPoint("TOPLEFT", f, "TOPLEFT", 38, 19)
    help.mainHelpPlateButtonTooltipText = "Help" -- MainHelpPlateButton's KeyValue
    tex(help, "I", nil, "BACKGROUND", { 46, 46 }):SetTexture("Interface\\common\\help-i")

    local list = CreateFrame("Frame", nil, f)
    list:SetSize(312, 480); list:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -21)
    f.OutfitCollection = list
    local gear = CreateFrame("Frame", nil, list)
    gear:SetSize(280, 45); gear:SetPoint("TOPLEFT", list, "TOPLEFT", 14, -44)
    list.ShowEquippedGearSpellFrame = gear
    local gb = button(gear, "Button", 45, 45)
    gb:SetPoint("LEFT", gear, "LEFT", 0, 0)
    tex(gb, "Icon", nil, "ARTWORK", { 36, 36 }):SetTexture("Interface\\Icons\\INV_Chest_Cloth_17")
    tex(gb, "BlackCover", nil, "OVERLAY", nil, true)
    tex(gb, "LockIcon", nil, "OVERLAY", nil, true)
    tex(gb, "Border", "transmog-outfit-spellframe", "OVERLAY", { 45, 45 })
    text(gear, "Label", "Clear Current Transmogrifications", 53)
    local fx = CreateFrame("Frame", nil, gear)
    fx:SetSize(36, 36); fx:SetPoint("CENTER", gb, "CENTER", 0, 0)
    tex(fx, "OverlayActive", "transmog-outfit-spellframe-active", "OVERLAY", { 45, 45 }, true)
    overlayLocked(fx)
    gear.OverlayFX = fx

    TW.data = {
        { outfitID = 1, name = "Outfit 1", icon = "Interface\\Icons\\INV_Misc_QuestionMark" },
        { outfitID = 2, name = "Outfit 2", icon = "Interface\\Icons\\INV_Misc_QuestionMark" },
        { outfitID = 3, name = "Raid night", icon = "Interface\\Icons\\INV_Misc_QuestionMark" },
    }
    local box = CreateFrame("Frame", nil, list)
    box:SetSize(270, 340); box:SetPoint("TOPLEFT", list, "TOPLEFT", 10, -104)
    box.ScrollTarget = CreateFrame("Frame", nil, box)
    box.ScrollTarget:SetAllPoints(box)
    TW.rows = {}
    for i, d in ipairs(TW.data) do
        local e = entry(box.ScrollTarget, d)
        e:SetPoint("TOPLEFT", box.ScrollTarget, "TOPLEFT", 0, -(i - 1) * 50)
        TW.rows[i] = e
    end
    function box:ForEachFrame(fn) for _, e in ipairs(TW.rows) do fn(e) end end
    list.OutfitList = CreateFrame("Frame", nil, list)
    list.OutfitList.ScrollBox = box

    local items = CreateFrame("Frame", nil, f)
    items:SetSize(600, 480); items:SetPoint("TOPLEFT", f, "TOPLEFT", 330, -21)
    f.WardrobeCollection = items
    TW.unassigned = choice(items, "DisplayTypeUnassignedButton", "Unassigned", 40)
    TW.equipped = choice(items, "DisplayTypeEquippedButton", "Use Equipped", 255)
    TW.Choose(TW.unassigned)
    TW.frame = f
    stub.loadedAddOns.Blizzard_Transmog = true
    return f
end

-- TransmogOutfitCollectionMixin: UpdateSelectedOutfit, and the list filled again.
function TW.View(id)
    TW.viewed = id
    TW.game.Run(function()
        for i, e in ipairs(TW.rows) do e:SetSelected(TW.data[i].outfitID == id) end
    end)
end
function TW.Wear(id)
    TW.active = id
    TW.game.Run(function() for i, e in ipairs(TW.rows) do e:Init(TW.data[i]) end end)
    TW.frame.OutfitCollection.ShowEquippedGearSpellFrame.OverlayFX.OverlayActive:SetShown(id == nil)
end

return TW
