-- The game windows only retail has, in the Daylight UI look. Every window is one
-- line in WINDOWS below. The kit dresses the standard parts, and the lists here
-- say which of the game's art is only a frame around things (hidden) and which is
-- a tile, a ring or a thin line (redrawn). A picture that tells you something, a
-- delve's scenery, a choice's artwork, a race's banner, stays.
--
-- Left as the game draws them, on purpose:
--   the shop, the WoW Token, checkout and the trade confirmation: sealed, no
--     addon can reach them
--   the currency transfer windows: with an addon's changes on them, the game
--     refuses the transfer
--   the group finder's applicants and search results: their rows hold values the
--     game keeps secret, and it fails to compare them once an addon has been there
--   the game's widget containers, which other parts of the game share

local _, ns = ...
local DUI = DaylightUI
if not DUI.IS_RETAIL then return end

local isSecret = DUI.IsSecret
local Engine = ns.Engine
local Style = DUI.Style

-- ---------------------------------------------------------------------
-- The game's art, told apart by name (atlas, or the file for older art).
-- Pieces of names, lower case with forward slashes.
-- ---------------------------------------------------------------------

local ART = {
    -- Marks and buttons whose names begin like the art below: left alone.
    keep = {
        "garrlanding-circleglow", "ui-frame-oribos-extrabutton", "runecarving-menu-power-border",
        "runecarving-menu-power-selected", "runecarving-menu-reagent-selected",
    },
    -- Frames, wood, parchment, filigree, shadows: hidden.
    chrome = {
        "framegeneral/", "ui-frame-", "uiframediamond", "uiframe-", "dialogframe/ui-dialogbox", "dialogframe/dialogframe-",
        "common/bluemenu", "common/common-input-border", "common/moneyframe", "common/shadowoverlay",
        "common/ui-goldborder", "common/thingold", "talentframe/talentframe-", "whoframe-columntabs", "whoframecolumntabs",
        "ui-auctionitemnameframe", "blackmarket/", "ui-character-scrollbar", "charactercreate-labelframe",
        "ui-lfg-background-questpaper", "ui-lfg-scenario-random", "classtrainer-filterborder", "ui-classtrainer-horizontalbar",
        "guildbankframe/corners", "guildbankframe/horiztile", "guildbankframe/verttile", "ui-guildbankframe-slots",
        "auctionhouse-background", "auctionhouse-itemheaderframe",
        "bank-frame-", "collections-background-shadow", "communities-widebackground", "macropopup-",
        "parchmentpopup-", "questbg-parchment", "questlog-frame", "chromietime-parchment",
        "pvpscoreboard-background", "pvpscoreboard-header-glow", "groupfinder-background", "pvpqueue-background",
        "pvpqueue-sidebar-background", "pvpqueue-conquestbar-frame", "pvpqueue-conquestbar-background",
        "pvpqueue-sidebar-honorbar-background", "challengemode-dungeoniconframe", "challengemode-rune",
        "evergreen-weeklyrewards-frame", "evergreen-weeklyrewards-header", "evergreen-weeklyrewards-divider",
        "evergreen-weeklyrewards-reward-coin-unselected", "evergreen-weeklyrewards-reward-unselected",
        "evergreen-weeklyrewards-reward-itemframe",
        "delves-companion-shadow", "delves-companion-portrait-frame", "character-panel-background",
        "itemupgrade_bottompanel", "itemupgrade_toppanel", "itemupgrade_totalcostbar",
        "transmog-outfit-", "craftingorders-header-frame", "craftingorders-categories-background", "craftingorders-noteframe",
        "professions-recrafting-panel", "professions-qualitywindow-background", "professions-background-summarylist",
        "footer-bg", "wood-topper", "gold-divide",
        "runecarving-menu-", "runecarving-background",
        "perks-list-", "perks-item-background",
        -- Housing
        "housing-basic-container", "housing-basic-panel", "housing-wood-frame", "housing-simple-wood-frame",
        "housing-woodsign", "housing-dashboard-woodsign", "housing-dashboard-filigree", "housing-dashboard-foliage",
        "housing-foliage", "housing-decorative-foliage", "housing-basic-horizontal-gradient", "housing-cornerstone-background",
        "housing-bulletinboard-list", "housing-dashboard-bg-empty", "housing-dashboard-bg-activity", "housing-floor-container-bg",
        "housefinder_header-bg", "housefinder_neighborhood-list-bg", "housefinder_button-bg", "housefinder_subtext-bg",
        "house-drawing-stone-bg", "house-chest-container-bg", "house-chest-header-bg", "house-chest-nav-bg", "house-chest-nav-top",
        "house-chest-corbel", "house-upgrade-shadow-corbel", "catalog-corbel", "catalog-list-preview-bg", "blueprints-list-preview-bg",
        "decor-abilitybar-bg", "decor-abilitybar-bookend", "radial_wheel_bg_small",
        -- Older expansions
        "garr_infobox", "garr_woodframe", "garrmission_bg-", "garrmission_topborder", "garrmission_missionparchment",
        "garrmission_parchmentheader-", "garrmission_followerpageheaderbg", "garrmission_rewardsborder", "garrmission_rewardsbg",
        "garrmission_rewardsbox_shadow", "garrmission_partybuffsbg", "garrmission_missioncoststartbuttonbg",
        "garrmission_missioncompletechancebg", "garr_mission_materialframe", "garr_costbar", "garr_townhallbanner",
        "garr_specialization_frame", "garr_buildingshadowoverlay", "garr_buildingconfirmation",
        "garrlanding-", "garlanding-", "shipmission_bg-", "shipmission_topborder", "shipmissionparchment", "shipmission_rewardsborder",
        "shipmission_rewardsbg", "shipmission_missioncoststartbuttonbg", "monuments-frame",
        "adventures-missions-", "adventures-followers-bg", "adventures-followers-frame", "adventures-combatlog-", "adventuresframe",
        "adventurers-followers-frame", "adventures_missioncoststartbuttonbg", "adventures-rewards-banner",
        "adventuremap_topborder", "legionmission-background",
        "darkwoodframe", "islands-queue-popup", "islands-queue-progressbar-frame",
        "forgeborder-", "artifacts-bg-shadow", "artifacts-headerbg", "alliedrace-unlockingframe-box", "alliedrace-unlockingframe-background",
        "alliedrace-unlockingframe-modelframe", "archeology/arch-bookitem", "heartofazeroth-list-background",
        "covenantsanctum-renown-background-shadow", "soulbinds_shadow", "soulbinds_collection_scrollbar",
        "animachannel-currencyborder", "animachannel-bar-background", "animachannel-reinforce-textshadow",
        "headhunter_lineheader", "capacitance-general-itemborder", "adventuremapquest-", "friendship-parts-divider",
        "archeology/arch-progress-bg", "forge-background", "auctionframe/ui-auctionpost", "auctionhouse-selltab", "azerite-titanbg-rank",
        "battlefieldminimap-border", "insetshadow", "mythicplus-popup-ring", "store/store-main", "battlenet-friends-main",
        "glues-characterselect-searchbar", "chatframe/ui-chatinputborder", "chatframe/chatframetab", "housing-dashboard-timertag-bg",
        "house-upgrade-reward-track-bg", "islands-queue-difficultyselector-backboard", "islands-queue-prop", "itemupgrade_slotborder",
        "transmog-locationbg", "transmog-tabs-frame", "transmog-situations-containerbg", "common-currencybox", "monuments-lockedoverlay",
        "classhall-combatally", "adventuremaplabel-large", "ui-guildbankframe-emblemborder", "ui-lfg-background-", "tabardframecustomizationframe",
        "ui-achievement-parchment", "ui-achievement-achievementbackground", "ui-achievement-statsbackground", "ui-achievement-statscomparison",
        "ui-achievement-comparisonheader", "ui-achievement-recentheader", "questframe/ui-horizontalbreak", "ui-questitemnameframe",
        "ui-character-info-title", "ui-character-info-itemlevel-bounce", "ui-scrollbar-endcap", "!ui-scrollbar-center",
        "professions-equipment-divider", "professions-specializations-background-footer", "craftingorder-remainingorders-frame",
        "professions-qualitypane-bg", "ui_bg_npcreward", "professions-slot-bg", "professions-currency-shadow",
        "activities-background", "activities-container", "encounterjournal/ui-ej-journalbg", "encounterjournal/ui-ej-cataclysm",
        "adventureguide-pane", "garrmission_locationcover", "garrmission_iconlevelbg", "shipmission_locationcover",
        "shipmission_iconlevelbg", "shipmission_namebg", "garrmission_encounterabilityborder", "garrmission_followerpartybox", "garrmission_itemframe",
        "garrmission-followeritembg", "garrmission_parchmentheaderselect", "scrappingmachine-background-slots", "talents-pvpflyout-background",
        "tokens-counterbg", "perks-frost-bg-2", "itemsocketingframe/ui-itemsockets",
        "friendship-parts-background", "paperdollinfoframe/ui-character-skills-barborder", "ui-achievement-progressbar-border",
        "challengemode-affixring", "soulbinds_collection_entry_glow",
    },
    -- Buttons drawn as one picture: a row instead, with its icon and words kept.
    tile = {
        "common/bluemenu-main", "pvpqueue-button", "groupfinder-button-cover", "garr_listbutton", "garr_listtab",
        "common-button-tertiary", "auctionhouse-nav-button", "pet-list-bg",
    },
    -- Rings around a round icon: the icon squared, in our outline.
    ring = {
        "bluemenu-ring", "honorsystem-bar-rewardborder-circle", "pvpqueue-rewardring", "footer_inactive-ring",
    },
    -- Dividers: kept, in the quiet color of our own lines.
    line = {
        "options_horizontaldivider", "activities-divider", "spec-dividerline", "ui-lfg-dividerline", "ui-lfg-separator",
        "delves-companion-divider", "housing-dashboard-divider", "catalog-main-divider", "craftingorder-divider",
        "perks-divider", "recipelist-divider", "ui-tooltipdivider", "honorsystem-prestige-rewardline", "ritual-sites-line",
        "housing-basic-vertical-divider", "house-upgrade-header-divider", "_questsharing-dialog-line", "professions-qualitypane-divider",
        "housingdashboardinitiativesdivider", "gm-bgopen-divider", "plunderstorm-glues-tutorial-line", "adventures-divider",
        "tab-divider-top", "professions-specializations-divider", "gm-bgopen-divider", "house-upgrade-header", "ui-journeys-renown-divider",
        "ui-friendsframe-onlinedivider", "transmog-tabs-header-line", "specdial_divider", "ui-hud-rotationhelper-spellbookdivider",
    },
}
local ORDER = { "keep", "tile", "ring", "line", "chrome" } -- the first list that knows the name wins

local kindOf = {} -- art name -> its list's name, or false
local function artKind(name)
    local k = kindOf[name]
    if k ~= nil then return k end
    k = false
    local n = string.gsub(string.lower(name), "\\", "/")
    for _, list in ipairs(ORDER) do
        for _, piece in ipairs(ART[list]) do
            if string.find(n, piece, 1, true) then k = list; break end
        end
        if k then break end
    end
    if k == "keep" then k = false end
    kindOf[name] = k
    return k
end

-- What a texture is drawn from: its atlas, or its file for art without one.
local function artOf(tex)
    local name = tex.GetAtlas and tex:GetAtlas()
    if type(name) == "string" and not isSecret(name) and name ~= "" then return name end
    name = tex.GetTextureFilePath and tex:GetTextureFilePath()
    if type(name) ~= "string" then name = tex.GetTexture and tex:GetTexture() end
    if type(name) == "string" and not isSecret(name) then return name end
end

local function kindOfTexture(tex)
    local name = artOf(tex)
    return name and artKind(name) or nil
end
Engine.RetailArt = { Lists = ART, Kind = artKind }

-- ---------------------------------------------------------------------
-- Parts the kit has no shape for
-- ---------------------------------------------------------------------

local function first(f, ...)
    for i = 1, select("#", ...) do
        local x = f[select(i, ...)]
        if ns.Kit.Kind(x) == "Texture" then return x end
    end
end

local ROUND_CROP = 0.15 -- enough to turn a round portrait into a full square

-- An icon in a ring: squared, with the outline every icon has.
local ringed = setmetatable({}, { __mode = "k" })
local function squareIcon(Kit, f, ring)
    Kit.Hide(ring)
    if ringed[f] then return end
    local icon = first(f, "Icon", "icon", "texture")
    if not icon or icon == ring then return end
    ringed[f] = true
    local mask = f.CircleMask or f.Mask or f.IconMask
    if type(mask) == "table" and icon.RemoveMaskTexture then DUI.SafeCall(icon.RemoveMaskTexture, icon, mask) end
    Kit.KeepCrop(icon, ROUND_CROP)
    Kit.Outline(icon, 0, "outline", true)
end

-- The left menu's buttons (dungeons, PvP) show the pick only by which part of
-- their picture they draw.
local PICKED_FROM, PICKED_TO = 0.58, 0.63 -- 0.592 picked, 0.672 grayed out, 0.752 at rest
local function pickedByPicture(f)
    local bg = first(f, "bg", "Background")
    if not bg or not bg.GetTexCoord then return false end
    local _, top = bg:GetTexCoord()
    return type(top) == "number" and not isSecret(top) and top > PICKED_FROM and top < PICKED_TO
end

local function tile(Kit, f)
    local keep = {}
    for _, r in ipairs({ f:GetRegions() }) do
        if Kit.Kind(r) == "Texture" then
            local k = kindOfTexture(r)
            if k == nil or k == false or k == "line" then keep[r] = true end
        end
    end
    local selected = first(f, "SelectedTexture", "selectedTexture", "Selected", "SelectedBG", "StateTexture")
    if selected then keep[selected] = nil end
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        local t = f[get] and f[get](f)
        if t then keep[t] = nil end
    end
    Kit.Row(f, keep, selected or pickedByPicture)
    Kit.InkGameText(f)
end

-- The transmog window's outfits. The card lights for the outfit you look at, the
-- icon for the one you wear. The game's own cards end a save at full view, so they
-- are erased. Its two glows stay: they flash when an outfit is saved or new.
local outfits = setmetatable({}, { __mode = "k" }) -- an outfit's card -> true

local function outfitCard(Kit, f)
    outfits[f] = true
    local keep = {}
    for _, key in ipairs({ "Glow", "GlowPurple" }) do if f[key] then keep[f[key]] = true end end
    Kit.Row(f, keep, f.Selected)
    Kit.RowOf(f).words = f.TextContent
    Kit.Erase(f.Selected)
    Kit.Erase(f.SelectedPurple)
end

-- The event's own outfit has a card of its own (Trial of Style). Rows are reused, so
-- this is read again on every pass.
local function outfitEdge(Kit, f)
    local normal = f:GetNormalTexture()
    local art = Kit.Kind(normal) == "Texture" and artOf(normal)
    local event = art and string.find(string.lower(art), "outfit-card-tofs", 1, true)
    Kit.RowOf(f).normal = event and Style.INK.MONEY or Kit.ROW_BORDER
    Kit.RepaintRow(f)
end

local function outfitIcon(Kit, f, worn)
    local keep = { [f.Icon] = true }
    for _, key in ipairs({ "BlackCover", "LockIcon" }) do if f[key] then keep[f[key]] = true end end
    Style.CropIcon(f.Icon)
    Kit.Row(f, keep, worn, Kit.Outline(f.Icon, 0, "outline", true))
    -- The button is bigger than its icon: keep the light inside the outline.
    local r = Kit.RowOf(f)
    for _, light in ipairs({ r.fill, r.wash }) do
        light:ClearAllPoints()
        light:SetAllPoints(f.Icon)
    end
end

-- Its active mark sits on a frame beside the button for your own gear.
local function wornMark(Kit, f)
    if Kit.Kind(f.Icon) ~= "Texture" then return end
    if Kit.Kind(f.OverlayActive) == "Texture" then return f.OverlayActive end
    local parent = f.GetParent and f:GetParent()
    local fx = type(parent) == "table" and parent.Button == f and parent.OverlayFX
    if type(fx) == "table" and Kit.Kind(fx.OverlayActive) == "Texture" then return fx.OverlayActive end
end

-- The Trading Post's items: their marks and words sit on two frames inside the button.
local function product(Kit, f)
    local words = f.ContentsContainer
    Kit.Row(f, nil, f.ArtContainer.SelectedTexture)
    Kit.RowOf(f).words = words
    Kit.InkGameText(words)
    -- The game gives the name its yellow back when the mouse leaves.
    f:HookScript("OnLeave", function() Kit.InkGameText(words) end)
end

-- The Plunderstorm store has one highlight that it moves onto the open category.
local function pickedCategory(f)
    local target = f:GetParent()
    local list = target and target:GetParent()
    local mark = type(list) == "table" and list.SelectionHighlight
    if type(mark) ~= "table" or not mark:IsShown() then return false end
    local _, on = mark:GetPoint(1)
    return on == f
end

-- Tabs that show the open one only by the picture they draw.
local function pickedByArt(f)
    local art = artOf(f:GetNormalTexture())
    art = art and string.lower(art) or ""
    return string.find(art, "toptabselected", 1, true) ~= nil or string.find(art, "listtab-select", 1, true) ~= nil
end

local LIST_TAB_WORDS = 28 -- the architect's tabs run under the list: keeps the line above it
local function artTab(Kit, f, art)
    -- The game sets the highlight's alpha on every click.
    Kit.Erase(f:GetHighlightTexture())
    if f.Text and string.find(art, "garr_listtab", 1, true) then f.Text:SetHeight(LIST_TAB_WORDS) end
    Kit.Tab(f, pickedByArt)
end

-- A box of text you type in (notes, a listing's description): nine loose pieces.
local NINE = { "TopLeftTex", "TopRightTex", "TopTex", "BottomLeftTex", "BottomRightTex", "BottomTex", "LeftTex", "RightTex", "MiddleTex" }
local function textBox(Kit, f)
    for _, key in ipairs(NINE) do Kit.Hide(f[key]) end
    if not Kit.ShellOf(f) then Kit.Shell(f, "input") end
end

local function tint(tex)
    if tex.SetDesaturated then tex:SetDesaturated(true) end
    DUI.Palette.Paint(tex, "SetVertexColor", Style.NEUTRAL, 1)
end

-- The game's silver buttons are cut in nine.
local SILVER = { "TopLeft", "TopMiddle", "TopRight", "MiddleLeft", "MiddleMiddle", "MiddleRight", "BottomLeft", "BottomMiddle", "BottomRight" }

local seen = {}
-- Hides a frame's own chrome. True when it had any.
local function hideChrome(Kit, f)
    local regions, n = Kit.ListIn(seen, 2, f:GetRegions())
    local had = false
    for i = 1, n do
        if Kit.Kind(regions[i]) == "Texture" and kindOfTexture(regions[i]) == "chrome" then
            Kit.Hide(regions[i])
            had = true
        end
    end
    return had
end

local function box(Kit, f)
    -- The quick results under a search box.
    local results = f.searchPreviewContainer or f.SearchPreviewContainer
    if type(results) == "table" and results.GetRegions and not Kit.ShellOf(results) then
        Kit.Strip(results)
        Kit.Shell(results, "window")
    end
    -- A box with its border in the usual three pieces is the kit's.
    if Kit.Kind(f.Left) == "Texture" or type(f.searchIcon) == "table" then return false end
    if not hideChrome(Kit, f) and not Kit.ShellOf(f) then return false end
    if not Kit.ShellOf(f) then Kit.Shell(f, "input") end
    return true
end

local function pickedMission(f) return f.SelectedMid:IsShown() == true end

-- Asked before the kit looks at a frame, for parts it would take for something
-- else (a button drawn as one picture passes for a plain text button).
local function before(f)
    local Kit = ns.Kit
    local t = Kit.Kind(f)
    if t == "EditBox" then return box(Kit, f) end
    if Kit.Kind(f.gold) == "EditBox" and Kit.Kind(f.copper) == "EditBox" then
        for _, coin in ipairs(Kit.COINS) do
            if Kit.Kind(f[coin]) == "EditBox" then hideChrome(Kit, f[coin]) end
        end
        return false
    end
    if t == "StatusBar" and type(f.Reward) == "table" and Kit.Kind(f.Reward.Ring) == "Texture" then
        squareIcon(Kit, f.Reward, f.Reward.Ring) -- a finished bar's reward, at its end
        return false
    end
    if t ~= "Button" and t ~= "CheckButton" then return false end
    if Kit.Kind(f.SelectedMid) == "Texture" and Kit.Kind(f.SelectedLeft) == "Texture" then
        for _, key in ipairs({ "SelectedLeft", "SelectedMid", "SelectedRight" }) do Kit.Hide(f[key]) end
        hideChrome(Kit, f)
        Kit.Tab(f, pickedMission)
        return true
    end
    if Kit.Kind(f.TopLeft) == "Texture" and Kit.Kind(f.MiddleMiddle) == "Texture" and f.GetFontString and f:GetFontString() then
        for _, key in ipairs(SILVER) do Kit.Hide(f[key]) end
        Kit.Button(f)
        return true
    end
    if Kit.Kind(f.SelectedPurple) == "Texture" then outfitCard(Kit, f); return "open" end
    if type(f.ArtContainer) == "table" and type(f.ContentsContainer) == "table"
        and Kit.Kind(f.ArtContainer.SelectedTexture) == "Texture" then
        product(Kit, f)
        return "open"
    end
    if Kit.Kind(f.Category) == "Texture" and Kit.Kind(f.IconFrame) == "Texture" then
        Kit.Row(f, { [f.IconFrame] = true, [f.Icon or f.IconFrame] = true }, pickedCategory)
        Kit.InkGameText(f)
        return true
    end
    local worn = wornMark(Kit, f)
    if worn then outfitIcon(Kit, f, worn); return "open" end
    local normal = f.GetNormalTexture and f:GetNormalTexture()
    local art = Kit.Kind(normal) == "Texture" and artOf(normal)
    if art then
        art = string.lower(art)
        if string.find(art, "garrlanding-toptab", 1, true) or string.find(art, "garr_listtab", 1, true) then
            artTab(Kit, f, art)
            return true
        end
        if string.find(art, "redbutton-exit", 1, true) then Kit.Close(f); return true end
        if string.find(art, "ui-spellbookicon-prevpage", 1, true) then Kit.PageButton(f, "left"); return true end
        if string.find(art, "ui-spellbookicon-nextpage", 1, true) then Kit.PageButton(f, "right"); return true end
    end
    local regions, n = Kit.ListIn(seen, 1, f:GetRegions())
    for i = 1, n do
        local k = Kit.Kind(regions[i]) == "Texture" and kindOfTexture(regions[i])
        if k == "tile" then tile(Kit, f); return "open" end
        if k == "ring" then squareIcon(Kit, f, regions[i]); return "open" end
    end
    return false
end

-- A box that opens inside a window (a season notice, a dialog over a list) draws
-- its background with art hidden above, so it gets one of its own. The game keeps
-- that art on the box, or on a border frame inside it.
local BACKS = { "parchmentpopup-background", "dialogframe/ui-dialogbox-background", "framegeneral/ui-background-rock" }
local NOTICE = BACKS[1]
local INNER = { "Border", "BG" }
local BORDERS = { "Border", "BG", "BorderFrame" }

local function backOf(f)
    local tex = first(f, "Background", "Bg")
    local art = tex and artOf(tex)
    if not art then return end
    art = string.gsub(string.lower(art), "\\", "/")
    for _, back in ipairs(BACKS) do
        if string.find(art, back, 1, true) then return back end
    end
end

-- A border belongs to the frame it goes around. Over a map or an item's picture
-- a background on it would hide what is under it.
local function isBorder(f)
    local parent = f.GetParent and f:GetParent()
    if type(parent) ~= "table" then return false end
    for _, key in ipairs(BORDERS) do
        if parent[key] == f then return true end
    end
    return false
end

local function backBox(Kit, f)
    if Kit.ShellOf(f) or isBorder(f) then return end
    local back = backOf(f)
    for _, key in ipairs(INNER) do
        if not back and Kit.Kind(f[key]) == "Frame" then back = backOf(f[key]) end
    end
    if not back then return end
    -- A notice lies over a page full of words: solid, or both are hard to read.
    Kit.Shell(f, "window", { quiet = true, bgAlpha = back == NOTICE and 1 or nil })
end

-- Runs on every frame the kit walks through in a retail window.
local each
do
    local lists, level = {}, 0
    function each(f)
        local Kit = ns.Kit
        if not f.GetRegions then return end
        if Kit.Kind(f.TopLeftTex) == "Texture" and Kit.Kind(f.MiddleTex) == "Texture" then return textBox(Kit, f) end
        level = level + 1
        local regions, n = Kit.ListIn(lists, level, f:GetRegions())
        local button = Kit.Kind(f) == "Button" or Kit.Kind(f) == "CheckButton"
        local isRing
        for i = 1, n do
            local r = regions[i]
            if Kit.Kind(r) == "Texture" then
                local k = kindOfTexture(r)
                if k == "chrome" then
                    -- The store's "you own this" tick is cut from its frame art.
                    if r ~= f.OwnedCheckmark then Kit.Hide(r) end
                elseif k == "line" then
                    tint(r)
                elseif k == "ring" then
                    isRing = r
                elseif k == "tile" then
                    if not button then Kit.Hide(r) end
                end
            end
        end
        level = level - 1
        -- A sign hung over the window's edge, with a title on it: a plate of its own.
        if Kit.Kind(f.WoodSign) == "Texture" and not Kit.ShellOf(f) then Kit.Shell(f, "control") end
        if isRing then squareIcon(Kit, f, isRing) end
        if outfits[f] then outfitEdge(Kit, f) end
        backBox(Kit, f)
    end
end

-- A widget container belongs to the game's shared widget system: not entered.
local function isWidgets(f) return type(f.RegisterForWidgetSet) == "function" end

local DEPTH = 12 -- retail's pages sit deeper than the kit's usual walk

-- A help button hung over the window's top left corner, where the title now is.
-- A page can hold it, so it's placed on the window the title belongs to.
local function helpButton(def, f)
    if type(f.mainHelpPlateButtonTooltipText) ~= "string" or f:GetPoint(1) ~= "TOPLEFT" then return false end
    if type(def.window) == "table" and def.window.noBackground then return false end
    ns.Kit.HelpButton(f, Engine.Find(def.inside or def.frame))
    return true
end

-- The engine asks these for every window on retail, the ones Forever has too.
function Engine.WalkOpts(def, opts)
    opts.leave = isWidgets
    opts.before = function(f) return helpButton(def, f) or before(f) end
    opts.depth = opts.depth or DEPTH
    local was = opts.each
    opts.each = was and function(f) was(f); each(f) end or each
end

-- ---------------------------------------------------------------------
-- What some windows need on top
-- ---------------------------------------------------------------------

-- A dialog's border is a frame of its own, and its header a second one.
local function dialog(Kit, f)
    for _, key in ipairs({ "Border", "BG" }) do
        local b = f[key]
        if Kit.Kind(b) == "Frame" then
            Kit.Strip(b)
            Kit.Hide(b.NineSlice)
        end
    end
    if Kit.Kind(f.Header) == "Frame" then Kit.Strip(f.Header) end
end

-- The dungeons and raids window's own pieces around its pages.
local function groupFinder(Kit, f)
    if type(f.shadows) == "table" then Kit.Strip(f.shadows) end
end

local VAULT_ROWS = { "RaidFrame", "MythicFrame", "PVPFrame", "WorldFrame" }

-- The Great Vault: the row pictures stay (they say what the row is for), each in
-- our outline, and each reward is a row that lights in the accent when picked.
local function vaultReward(Kit, a)
    if type(a) ~= "table" or not a.GetRegions then return end
    if type(a.UnselectedFrame) == "table" then Kit.Strip(a.UnselectedFrame) end
    tile(Kit, a)
    Kit.Hide(a.Background)
    Kit.Hide(a.Border)
    if type(a.ItemFrame) == "table" then each(a.ItemFrame) end
end

local vaultHooked = false
local function vault(Kit, f, again)
    if type(f.BorderContainer) == "table" then Kit.Strip(f.BorderContainer) end
    for _, key in ipairs(VAULT_ROWS) do
        local row = f[key]
        if type(row) == "table" then
            Kit.Hide(row.Border)
            if not Kit.ShellOf(row) then Kit.Shell(row, "outline") end
        end
    end
    for _, a in ipairs(type(f.Activities) == "table" and f.Activities or {}) do vaultReward(Kit, a) end
    local rewards = type(f.ConcessionsFrame) == "table" and f.ConcessionsFrame.Rewards
    for _, a in ipairs(type(rewards) == "table" and { rewards:GetChildren() } or {}) do vaultReward(Kit, a) end
    if type(f.SelectRewardButton) == "table" then
        each(f.SelectRewardButton)
        Kit.Button(f.SelectRewardButton)
    end
    if vaultHooked or not again then return end
    vaultHooked = true
    DUI.RegisterEvent("WEEKLY_REWARDS_UPDATE", function() if f:IsShown() then again() end end)
end

-- The settings window: only what is around the settings. The settings' own rows
-- stay the game's, some of them can't be changed again once an addon was there.
local function settings(Kit, f)
    Kit.Close(f.ClosePanelButton)
    Kit.EditBox(f.SearchBox)
    for _, key in ipairs({ "ApplyButton", "CloseButton" }) do Kit.Button(f[key]) end
    for _, key in ipairs({ "GameTab", "AddOnsTab" }) do
        if type(f[key]) == "table" then Kit.Tab(f[key]) end
    end
    local categories = type(f.CategoryList) == "table" and f.CategoryList
    if categories then Kit.ScrollBar(categories.ScrollBar) end
    local list = type(f.Container) == "table" and f.Container.SettingsList
    if type(list) == "table" then Kit.ScrollBar(list.ScrollBar) end
end

-- The hunter's stable: the pet's picture stays, its loose frames go.
local function stable(Kit, f)
    local scene = f.PetModelScene
    if type(scene) == "table" then
        if type(scene.Inset) == "table" then Kit.Strip(scene.Inset) end
        if type(scene.PetModelSceneShadow) == "table" then Kit.Strip(scene.PetModelSceneShadow) end
        local controls = scene.ControlFrame
        for _, key in ipairs(type(controls) == "table" and { "zoomInButton", "zoomOutButton", "rotateLeftButton", "rotateRightButton", "resetButton" } or {}) do
            Kit.IconButton(controls[key])
        end
    end
end

-- A quest session's questions: one box each.
local function questSession(Kit, f)
    for _, box in ipairs(type(f.SessionManagementDialogs) == "table" and f.SessionManagementDialogs or {}) do
        Kit.Panel(box)
        dialog(Kit, box)
    end
end

-- The queue's own pop-ups hang under one frame that draws nothing.
local function queueReady(Kit)
    for _, name in ipairs({ "LFGDungeonReadyDialog", "LFGDungeonReadyStatus" }) do
        local box = _G[name]
        if type(box) == "table" then
            local art = {}
            if Kit.Kind(box.background) == "Texture" then art.keep = { "background" } end
            Kit.Panel(box, art)
            dialog(Kit, box)
        end
    end
end

-- The party pose screens (islands, warfronts): the scene stays.
local function pose(Kit, f)
    if type(f.OverlayElements) == "table" then Kit.Strip(f.OverlayElements) end
    if type(f.ModelScene) == "table" then each(f.ModelScene) end
end

-- Pages of the older missions windows share one wooden border.
local function garrison(Kit, f)
    if type(f.GarrCorners) == "table" then Kit.Strip(f.GarrCorners) end
    if type(f.BorderFrame) == "table" then Kit.Strip(f.BorderFrame) end
    if type(f.OverlayElements) == "table" then Kit.Strip(f.OverlayElements) end
end

-- ---------------------------------------------------------------------
-- The windows
--   switch   its line in SWITCHES
--   keep     the window's own pictures that stay
--   bare     no window around it: a whole-screen page, or a holder of boxes
--   drag     it has the usual title row, so it drags by it (WindowMove.lua)
--   the rest as in Engine.Window
-- ---------------------------------------------------------------------

local SKIP_LFG = { "LFGListFrame.ApplicationViewer", "LFGListFrame.SearchPanel.ScrollBox" }

-- The old friends window while Daylight UI's social window stands in for it.
local function socialCovered()
    local S = DUI.Social and DUI.Social.Window
    return type(S) == "table" and type(S.Covers) == "function" and S.Kind() == "friends" and S.Covers() == true
end

local WINDOWS = {
    -- Finding a group
    { "PVEFrame", "pve", after = groupFinder, auto = { skip = SKIP_LFG } },
    { "PVPUIFrame", "pve", addon = "Blizzard_PVPUI", inside = "PVEFrame", bare = true, auto = { bars = true } },
    { "ChallengesFrame", "pve", addon = "Blizzard_ChallengesUI", inside = "PVEFrame", bare = true },
    { "ChallengesKeystoneFrame", "pve", addon = "Blizzard_ChallengesUI", keep = { "KeystoneSlotGlow", "SlotBG" } },
    { "LFGListApplicationDialog", "queue", dialog = true },
    { "LFGListInviteDialog", "queue", dialog = true },
    { "LFGInvitePopup", "queue", dialog = true },
    { "LFGReadyCheckPopup", "queue", dialog = true },
    { "LFGDungeonReadyPopup", "queue", bare = true, after = queueReady },
    { "PVPReadyDialog", "queue", dialog = true, keep = { "background" } },
    { "PVPReadyPopup", "queue", dialog = true },
    { "PVPFramePopup", "queue", dialog = true },
    { "PVPRoleCheckPopup", "queue", dialog = true },
    { "PlunderstormFramePopup", "queue", dialog = true },
    { "QueueStatusFrame", "queue", bare = true, after = function(Kit, f) Kit.Panel(f) end }, -- the list on the minimap eye
    { "QuickJoinRoleSelectionFrame", "queue", dialog = true },
    -- Things to do at the top level
    { "WeeklyRewardsFrame", "vault", addon = "Blizzard_WeeklyRewards", after = vault },
    { "WeeklyRewardExpirationWarningDialog", "vault", addon = "Blizzard_WeeklyRewards", dialog = true },
    { "DelvesDifficultyPickerFrame", "delves", addon = "Blizzard_DelvesDifficultyPicker", dialog = true, keep = { "Background" } },
    { "DelvesCompanionConfigurationFrame", "delves", addon = "Blizzard_DelvesCompanionConfiguration", dialog = true, keep = { "Background" } },
    { "DelvesCompanionAbilityListFrame", "delves", drag = true, addon = "Blizzard_DelvesCompanionConfiguration" },
    { "PlayerChoiceFrame", "choice", addon = "Blizzard_PlayerChoice" },
    { "GenericTraitFrame", "choice", addon = "Blizzard_GenericTraitUI", keep = { "Background" } },
    { "DeathRecapFrame", "deathrecap", addon = "Blizzard_DeathRecap" },
    { "PVPMatchScoreboard", "scoreboard" },
    { "PVPMatchResults", "scoreboard" },
    -- Items and crafting
    { "ItemInteractionFrame", "catalyst", drag = true, addon = "Blizzard_ItemInteractionUI" },
    { "TransmogFrame", "transmog", drag = true, addon = "Blizzard_Transmog" },
    { "BankFrame", "bank", drag = true },
    { "BankCleanUpConfirmationPopup", "bank", dialog = true },
    { "BlackMarketFrame", "blackmarket", drag = true, addon = "Blizzard_BlackMarketUI" },
    { "ProfessionsCustomerOrdersFrame", "craftorders", drag = true, addon = "Blizzard_ProfessionsCustomerOrders" },
    { "InspectRecipeFrame", "craftorders", drag = true, addon = "Blizzard_Professions" },
    { "AuctionHouseMultisellProgressFrame", "auction", addon = "Blizzard_AuctionHouseUI", bare = true, auto = { bars = true } },
    { "TokenFramePopup", "currency", addon = "Blizzard_TokenUI", dialog = true, auto = { skip = { ".CurrencyTransferToggleButton" } } },
    { "StableFrame", "stable", drag = true, addon = "Blizzard_StableUI", after = stable },
    -- People
    { "FriendsFrame", "friends", drag = true, skip = socialCovered },
    { "FriendsFriendsFrame", "friends", dialog = true },
    { "AddFriendFrame", "friends", addon = "Blizzard_AddFriend", dialog = true },
    { "BattleNetInviteFrame", "friends", addon = "Blizzard_AddFriend", dialog = true },
    { "RaidInfoFrame", "friends", dialog = true },
    { "RecruitAFriendRewardsFrame", "friends", dialog = true },
    { "RecruitAFriendRecruitmentFrame", "friends", dialog = true },
    { "GuildInviteFrame", "guild", dialog = true },
    { "GuildControlUI", "guild", addon = "Blizzard_GuildControlUI", dialog = true },
    { "GuildRenameFrame", "guild", drag = true, addon = "Blizzard_GuildRename" },
    { "CommunitiesAvatarPickerDialog", "guild", addon = "Blizzard_Communities", dialog = true },
    { "CommunitiesSettingsDialog", "guild", addon = "Blizzard_Communities", dialog = true },
    { "CommunitiesTicketManagerDialog", "guild", addon = "Blizzard_Communities", dialog = true },
    { "ChannelFrame", "channels", drag = true, addon = "Blizzard_Channels" },
    { "CreateChannelPopup", "channels", addon = "Blizzard_Channels", dialog = true },
    { "ReportFrame", "help", dialog = true },
    { "ReportCheatingDialog", "help", dialog = true },
    { "HelpFrame", "help", drag = true },
    { "BehavioralMessagingDetails", "help", addon = "Blizzard_BehavioralMessaging", dialog = true },
    -- Quests and maps
    { "QuestLogPopupDetailFrame", "quest", drag = true, light = 6 },
    { "QuestSessionManager", "quest", bare = true, auto = { depth = 4 }, after = questSession },
    { "AdventureMapQuestChoiceDialog", "quest", addon = "Blizzard_AdventureMap", light = 5 },
    { "BattlefieldMapFrame", "battlemap", addon = "Blizzard_BattlefieldMap", window = { noBackground = true, ownFade = true }, auto = { skip = { ".ScrollContainer" }, depth = 3 }, after = garrison },
    -- The game's own setup
    { "SettingsPanel", "settings", auto = false, after = settings },
    { "EditModeManagerFrame", "editmode", dialog = true },
    { "EditModeSystemSettingsDialog", "editmode", dialog = true },
    { "EditModeLayoutDialog", "editmode", dialog = true },
    { "EditModeImportLayoutDialog", "editmode", dialog = true },
    { "EditModeUnsavedChangesDialog", "editmode", dialog = true },
    { "CooldownViewerSettings", "cooldowns", drag = true, addon = "Blizzard_CooldownViewer" },
    { "CooldownViewerLayoutDialog", "cooldowns", addon = "Blizzard_CooldownViewer", dialog = true },
    { "CooldownViewerImportLayoutDialog", "cooldowns", addon = "Blizzard_CooldownViewer", dialog = true },
    { "CooldownViewerSettingsEditAlert", "cooldowns", addon = "Blizzard_CooldownViewer", dialog = true },
    { "QuickKeybindFrame", "keybinds", dialog = true },
    { "ClickBindingFrame", "keybinds", drag = true, addon = "Blizzard_ClickBindingUI" },
    { "ChatConfigFrame", "chatsettings", dialog = true },
    { "ColorPickerFrame", "colorpicker", dialog = true },
    { "MacroPopupFrame", "iconpickers", addon = "Blizzard_MacroUI", dialog = true },
    { "GearManagerPopupFrame", "iconpickers", dialog = true },
    { "GuildBankPopupFrame", "iconpickers", addon = "Blizzard_GuildBankUI", dialog = true },
    { "ClassTalentLoadoutCreateDialog", "spellbook", addon = "Blizzard_PlayerSpells", dialog = true },
    { "ClassTalentLoadoutEditDialog", "spellbook", addon = "Blizzard_PlayerSpells", dialog = true },
    { "ClassTalentLoadoutImportDialog", "spellbook", addon = "Blizzard_PlayerSpells", dialog = true },
    { "HeroTalentsSelectionDialog", "spellbook", addon = "Blizzard_PlayerSpells", keep = { "Background" } },
    { "ScriptErrorsFrame", "help" },
    { "SplashFrame", "splash", keep = { "LeftTexture", "RightTexture", "BottomLeftTexture" } },
    { "GuideFrame", "splash", addon = "Blizzard_NewPlayerExperienceGuide" },
    { "NamePlatesTutorial", "splash" },
    { "PingSystemTutorial", "splash" },
    { "ModelPreviewFrame", "dressup" },
    { "PhotoSharingFrame", "help", addon = "Blizzard_PhotoSharing" },
    { "SubscriptionInterstitialFrame", "splash", addon = "Blizzard_SubscriptionInterstitialUI", keep = { "Background" } },
    { "StopwatchFrame", "clock", addon = "Blizzard_TimeManager" },
    -- Whole-screen pages: their panels and buttons, never the scene
    { "PerksProgramFrame", "tradingpost", addon = "Blizzard_PerksProgram", bare = true },
    { "AccountStoreFrame", "tradingpost", drag = true, addon = "Blizzard_AccountStore" },
    { "BarberShopFrame", "barber", addon = "Blizzard_BarbershopUI", bare = true },
    -- Housing
    { "HousingDashboardFrame", "housing", addon = "Blizzard_HousingDashboard" },
    { "HouseFinderFrame", "housing", addon = "Blizzard_HousingHouseFinder" },
    { "HouseListFrame", "housing", addon = "Blizzard_HouseList" },
    { "HousingHouseSettingsFrame", "housing", addon = "Blizzard_HousingHouseSettings" },
    { "AbandonHouseConfirmationDialog", "housing", addon = "Blizzard_HousingHouseSettings", dialog = true },
    { "HousingBulletinBoardFrame", "housing", addon = "Blizzard_HousingBulletinBoard" },
    { "HousingInviteResidentFrame", "housing", addon = "Blizzard_HousingBulletinBoard" },
    { "NeighborhoodChangeNameDialog", "housing", addon = "Blizzard_HousingBulletinBoard", dialog = true },
    { "HousingCharterFrame", "housing", addon = "Blizzard_HousingCharter" },
    { "HousingCharterRequestSignatureDialog", "housing", addon = "Blizzard_HousingCharter", dialog = true },
    { "HousingCornerstoneFrame", "housing", addon = "Blizzard_HousingCornerstone" },
    { "HousingCornerstonePurchaseFrame", "housing", addon = "Blizzard_HousingCornerstone" },
    { "HousingCornerstoneVisitorFrame", "housing", addon = "Blizzard_HousingCornerstone" },
    { "HousingCornerstoneHouseInfoFrame", "housing", addon = "Blizzard_HousingCornerstone" },
    { "BuyHouseConfirmationDialog", "housing", addon = "Blizzard_HousingCornerstone", dialog = true },
    { "MoveHouseConfirmationDialog", "housing", addon = "Blizzard_HousingCornerstone", dialog = true },
    { "ImportHouseConfirmationDialog", "housing", addon = "Blizzard_HousingCornerstone", dialog = true },
    { "HousingCreateNeighborhoodCharterFrame", "housing", addon = "Blizzard_HousingCreateNeighborhood" },
    { "HousingCreateGuildNeighborhoodFrame", "housing", addon = "Blizzard_HousingCreateNeighborhood" },
    { "HousingCreateCharterNeighborhoodConfirmationFrame", "housing", addon = "Blizzard_HousingCreateNeighborhood" },
    { "HousingModelPreviewFrame", "housing", drag = true, addon = "Blizzard_HousingModelPreview" },
    { "HousingBlueprintContentListFrame", "housing", addon = "Blizzard_HousingBlueprint" },
    { "HousingBlueprintExportFrame", "housing", addon = "Blizzard_HousingBlueprint" },
    { "HousingBlueprintImportFrame", "housing", addon = "Blizzard_HousingBlueprint" },
    { "HousingBlueprintRenameFrame", "housing", addon = "Blizzard_HousingBlueprint" },
    { "HouseEditorFrame", "housing", addon = "Blizzard_HouseEditor", bare = true },
    -- Older expansions
    { "GarrisonLandingPage", "garrison", addon = "Blizzard_GarrisonUI", light = 8 },
    { "ExpansionLandingPage", "garrison", addon = "Blizzard_ExpansionLandingPage", light = 8 },
    { "GarrisonMissionFrame", "garrison", addon = "Blizzard_GarrisonUI", after = garrison },
    { "GarrisonShipyardFrame", "garrison", addon = "Blizzard_GarrisonUI", after = garrison },
    { "GarrisonBuildingFrame", "garrison", addon = "Blizzard_GarrisonUI", after = garrison },
    { "GarrisonCapacitiveDisplayFrame", "garrison", drag = true, addon = "Blizzard_GarrisonUI" },
    { "GarrisonMonumentFrame", "garrison", addon = "Blizzard_GarrisonUI" },
    { "GarrisonRecruiterFrame", "garrison", drag = true, addon = "Blizzard_GarrisonUI" },
    { "GarrisonRecruitSelectFrame", "garrison", addon = "Blizzard_GarrisonUI", after = garrison },
    { "OrderHallMissionFrame", "garrison", addon = "Blizzard_GarrisonUI", after = garrison },
    { "OrderHallTalentFrame", "garrison", drag = true, addon = "Blizzard_OrderHallUI", keep = { "Background" }, after = garrison },
    { "BFAMissionFrame", "garrison", addon = "Blizzard_GarrisonUI", after = garrison },
    { "CovenantMissionFrame", "garrison", addon = "Blizzard_GarrisonUI", after = garrison },
    { "CovenantSanctumFrame", "covenant", addon = "Blizzard_CovenantSanctum" },
    { "CovenantRenownFrame", "covenant", addon = "Blizzard_CovenantRenown", keep = { "Background" } },
    { "CovenantPreviewFrame", "covenant", addon = "Blizzard_CovenantPreviewUI", keep = { "Background" }, after = garrison },
    { "SoulbindViewer", "covenant", addon = "Blizzard_Soulbinds", keep = { "Background", "Background2" } },
    { "AnimaDiversionFrame", "covenant", addon = "Blizzard_AnimaDiversionUI", window = { noBackground = true, ownFade = true }, after = garrison },
    { "TorghastLevelPickerFrame", "covenant", addon = "Blizzard_TorghastLevelPicker", keep = { "Background" } },
    { "RuneforgeFrame", "covenant", addon = "Blizzard_RuneforgeUI" },
    { "ArtifactFrame", "legends", addon = "Blizzard_ArtifactUI", after = garrison },
    { "RemixArtifactFrame", "legends", addon = "Blizzard_RemixArtifactUI", keep = { "Background" } },
    { "ObliterumForgeFrame", "legends", drag = true, addon = "Blizzard_ObliterumUI" },
    { "ContributionCollectionFrame", "legends", addon = "Blizzard_Contribution" },
    { "AzeriteEmpoweredItemUI", "legends", addon = "Blizzard_AzeriteUI", after = garrison },
    { "AzeriteEssenceUI", "legends", drag = true, addon = "Blizzard_AzeriteEssenceUI", keep = { "OrbBackground", "OrbGlass", "OrbShadow", "OrbRing" } },
    { "AzeriteRespecFrame", "legends", drag = true, addon = "Blizzard_AzeriteRespecUI" },
    { "IslandsQueueFrame", "oldevents", addon = "Blizzard_IslandsQueueUI" },
    { "IslandsPartyPoseFrame", "oldevents", addon = "Blizzard_IslandsPartyPoseUI", after = pose },
    { "WarfrontsPartyPoseFrame", "oldevents", addon = "Blizzard_WarfrontsPartyPoseUI", after = pose },
    { "MatchCelebrationPartyPoseFrame", "oldevents", addon = "Blizzard_MatchCelebrationPartyPoseUI", after = pose },
    { "ArchaeologyFrame", "archaeology", drag = true, addon = "Blizzard_ArchaeologyUI", light = 8 },
    { "ChromieTimeFrame", "chromie", addon = "Blizzard_ChromieTimeUI", light = 6 },
    { "AlliedRacesFrame", "alliedraces", drag = true, addon = "Blizzard_AlliedRacesUI", keep = { "Banner" }, light = 6 },
}

-- ---------------------------------------------------------------------
-- One switch per kind of window. A window whose switch Forever has too (the
-- stable, the quest window...) joins that one.
-- ---------------------------------------------------------------------

local SWITCHES = {
    { key = "pve", card = "windows", label = "Dungeons & Raids window" },
    { key = "vault", card = "windows", label = "Great Vault" },
    { key = "delves", card = "windows", label = "Delves windows" },
    { key = "choice", card = "windows", label = "Choice and trait windows" },
    { key = "scoreboard", card = "windows", label = "PvP scoreboard" },
    { key = "catalyst", card = "windows", label = "Catalyst window" },
    { key = "transmog", card = "windows", label = "Transmog window" },
    { key = "bank", card = "replaced", label = "Game's bank" },
    { key = "blackmarket", card = "windows", label = "Black market" },
    { key = "craftorders", card = "windows", label = "Crafting orders" },
    { key = "channels", card = "windows", label = "Chat channels window" },
    { key = "tradingpost", card = "windows", label = "Trading Post" },
    { key = "barber", card = "windows", label = "Barber shop" },
    { key = "housing", card = "windows", label = "Housing windows" },
    { key = "garrison", card = "windows", label = "Garrison and mission tables" },
    { key = "covenant", card = "windows", label = "Covenant windows" },
    { key = "legends", card = "windows", label = "Artifact and Azerite windows" },
    { key = "oldevents", card = "windows", label = "Island and warfront windows" },
    { key = "archaeology", card = "windows", label = "Archaeology" },
    { key = "chromie", card = "windows", label = "Chromie Time" },
    { key = "alliedraces", card = "windows", label = "Allied races" },
    { key = "battlemap", card = "windows", label = "Battlefield map border" },
    { key = "talkinghead", card = "popups", label = "Talking head", skins = { "talkinghead" } }, -- Packs/TalkingHead.lua
    { key = "housingtoast", card = "popups", label = "Housing notices", skins = { "housingtoast" } },
    { key = "queue", card = "popups", label = "Queue and invite pop-ups" },
    { key = "deathrecap", card = "popups", label = "Death recap" },
    { key = "currency", card = "popups", label = "Currency options" },
    { key = "settings", card = "popups", label = "Settings window" },
    { key = "editmode", card = "popups", label = "Edit Mode windows" },
    { key = "cooldowns", card = "popups", label = "Cooldown settings" },
    { key = "keybinds", card = "popups", label = "Key and click binding windows" },
    { key = "chatsettings", card = "popups", label = "Chat settings" },
    { key = "colorpicker", card = "popups", label = "Color picker" },
    { key = "iconpickers", card = "popups", label = "Icon pickers" },
    { key = "help", card = "popups", label = "Help and report windows" },
    { key = "splash", card = "popups", label = "News and guide windows" },
}
local switchOf = {}
for _, s in ipairs(ns.SWITCHES) do switchOf[s.key] = s end
for _, s in ipairs(SWITCHES) do
    s.skins = s.skins or {}
    for _, key in ipairs(s.skins) do ns.SWITCH_OF[key] = s.key end
    switchOf[s.key] = s
    ns.SWITCHES[#ns.SWITCHES + 1] = s
    ns.DEFAULTS.windows[s.key] = true
end

Engine.DRAG = {} -- the windows WindowMove.lua lets the player drag

for _, w in ipairs(WINDOWS) do
    local name, switch = w[1], w[2]
    if w.drag then Engine.DRAG[#Engine.DRAG + 1] = name end
    local key = "retail:" .. name
    local list = switchOf[switch].skins
    list[#list + 1] = key
    ns.SWITCH_OF[key] = switch
    local window = w.window
    if w.bare then window = false elseif window == nil then window = { keep = w.keep } end
    local after = w.after
    Engine.Window({ key = key, pack = "retail", addon = w.addon, frame = name, inside = w.inside,
        window = window, auto = w.auto, light = w.light, watch = true, quiet = true, skip = w.skip,
        after = function(Kit, f, again)
            if w.dialog then dialog(Kit, f) end
            if after then after(Kit, f, again) end
        end })
end

-- ---------------------------------------------------------------------
-- The housing toasts: "You Collected" (decor, rooms, fixtures) and a finished
-- endeavor task. The game animates its light rays and sparkles on every toast, so
-- they are erased for good, not faded.
-- ---------------------------------------------------------------------

local HOUSING_BOX = { left = 26, right = 26, top = 16, bottom = 14 } -- in from the toast's edges

local function housingToast(Kit, f, label, name)
    local SIZE, INK = Style.SIZE, Style.INK
    local keep, new = {}, not ns.ToastBox.boxes[f]
    for _, key in ipairs({ "Icon", "Banner", "Checkmark" }) do
        if f[key] then keep[f[key]] = true end
    end
    ns.ToastBox.Dress(Kit, f, HOUSING_BOX, keep)
    if new and f.Icon then
        Style.CropIcon(f.Icon)
        Kit.Outline(f.Icon, DUI.Pixel.Px(f, Kit.LOOK.outline.borderPx), "outline")
    end
    Kit.Font(label, SIZE.small, INK.LABEL)
    Kit.Font(name, SIZE.body, INK.VALUE)
end

Engine.Register({ key = "housingtoast", pack = "retail", apply = function(Kit)
    if type(_G.AlertFrame_ShowNewAlert) ~= "function" then return end
    hooksecurefunc("AlertFrame_ShowNewAlert", function(f)
        if type(f) ~= "table" or f.queue == nil then return end
        if f.queue == _G.HousingItemEarnedAlertFrameSystem then
            DUI.SafeCall(housingToast, Kit, f, f.CollectedLabel, f.DecorName)
        elseif f.queue == _G.InitiativeTaskCompleteAlertFrameSystem then
            DUI.SafeCall(housingToast, Kit, f, f.CompletedLabel, f.TaskName)
        end
    end)
end })
